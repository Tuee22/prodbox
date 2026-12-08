{-# LANGUAGE OverloadedStrings #-}

-- | The host's route to one selected kind scope's Vault.
--
-- The scope's Vault is a ClusterIP Service in the management namespace, so a
-- host caller has no URL for it. This opens a loopback port-forward through the
-- scope's own control kubeconfig (a private snapshot, never ambient discovery)
-- and hands the caller a 'VaultAddress' that is valid only inside the callback.
-- The forward is stopped on every exit path, including an exception, and the
-- caller never receives the kubeconfig path.
module Prodbox.Control.ScopeVaultTransport
  ( ScopeVaultTransportError (..)
  , renderScopeVaultTransportError
  , ScopeVault (..)
  , withScopeVault
  , withBoundScopeVault
  , withScopeVaultAddress
  )
where

import Control.Concurrent (threadDelay)
import Control.Exception (SomeException, bracket, finally, try)
import Control.Monad (void)
import Data.Text qualified as Text
import Network.HTTP.Client
  ( defaultManagerSettings
  , httpNoBody
  , managerResponseTimeout
  , newManager
  , parseRequest
  , responseTimeoutMicro
  )
import Network.Socket
  ( Family (AF_INET)
  , SockAddr (SockAddrInet)
  , SocketOption (ReuseAddr)
  , SocketType (Stream)
  , bind
  , close
  , defaultProtocol
  , getSocketName
  , setSocketOption
  , socket
  , tupleToHostAddress
  )
import Prodbox.Config.BootstrapProjection (BootstrapProjection)
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshot)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Subprocess
  ( Subprocess (..)
  , startBackgroundProcess
  , stopBackgroundProcess
  )
import Prodbox.Vault.Client (VaultAddress (..))

data ScopeVaultTransportError
  = ScopeKubeconfigRefused
  | ScopePortReservationFailed
  | ScopePortForwardNotStarted
  | ScopeVaultNeverAnswered
  deriving (Eq, Show)

renderScopeVaultTransportError :: ScopeVaultTransportError -> String
renderScopeVaultTransportError failure = case failure of
  ScopeKubeconfigRefused -> "the selected control kubeconfig was refused"
  ScopePortReservationFailed -> "no loopback port could be reserved for the Vault forward"
  ScopePortForwardNotStarted -> "kubectl could not start the Vault port-forward"
  ScopeVaultNeverAnswered -> "the scope's Vault did not answer through the port-forward in time"

-- | What a caller may use while the forward is open: the loopback address, and
-- the scrubbed environment under which @kubectl@ reaches only this scope.
data ScopeVault = ScopeVault
  { scopeVaultAddress :: !VaultAddress
  , scopeVaultKubectlEnvironment :: ![(String, String)]
  }

-- | Run an action against the scope's Vault. The address is loopback and lives
-- only for the duration of the action.
withScopeVaultAddress
  :: BootstrapProjection
  -> (VaultAddress -> IO value)
  -> IO (Either ScopeVaultTransportError value)
withScopeVaultAddress projection action =
  withScopeVault projection (action . scopeVaultAddress)

-- | As 'withScopeVaultAddress', also handing over the scope-bound kubectl
-- environment (a private kubeconfig snapshot valid only inside the callback).
withScopeVault
  :: BootstrapProjection
  -> (ScopeVault -> IO value)
  -> IO (Either ScopeVaultTransportError value)
withScopeVault projection action = do
  snapshot <-
    withKindKubeconfigSnapshot projection (\kubeconfig -> withBoundScopeVault kubeconfig action)
  pure (either (const (Left ScopeKubeconfigRefused)) id snapshot)

-- | Use the same sealed kubeconfig snapshot the caller bound to its node.
withBoundScopeVault
  :: FilePath
  -> (ScopeVault -> IO value)
  -> IO (Either ScopeVaultTransportError value)
withBoundScopeVault kubeconfig action = do
  reserved <- try reserveLoopbackPort :: IO (Either SomeException Int)
  either (const (pure (Left ScopePortReservationFailed))) forwardOnPort reserved
 where
  environment = [("KUBECONFIG", kubeconfig), ("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")]
  forwardOnPort port = do
    started <-
      startBackgroundProcess
        Subprocess
          { subprocessPath = "kubectl"
          , subprocessArguments =
              [ "--namespace"
              , managementNamespace
              , "port-forward"
              , "--address"
              , "127.0.0.1"
              , "service/vault"
              , show port ++ ":8200"
              ]
          , subprocessEnvironment = Just environment
          , subprocessWorkingDirectory = Nothing
          }
    either
      (const (pure (Left ScopePortForwardNotStarted)))
      (\process -> useForward port environment action `finally` stopBackgroundProcess process)
      started

useForward
  :: Int
  -> [(String, String)]
  -> (ScopeVault -> IO value)
  -> IO (Either ScopeVaultTransportError value)
useForward port environment action = do
  answered <- waitForAnswer port (60 :: Int)
  if answered
    then
      Right
        <$> action
          ScopeVault
            { scopeVaultAddress = VaultAddress (Text.pack ("http://127.0.0.1:" ++ show port))
            , scopeVaultKubectlEnvironment = environment
            }
    else pure (Left ScopeVaultNeverAnswered)

-- | Any HTTP answer from Vault's health route proves the forward reaches it;
-- sealed and uninitialized Vaults answer with non-200 codes by design.
waitForAnswer :: Int -> Int -> IO Bool
waitForAnswer port attempts
  | attempts <= 0 = pure False
  | otherwise = do
      manager <- newManager defaultManagerSettings {managerResponseTimeout = responseTimeoutMicro 2000000}
      request <-
        parseRequest
          ("http://127.0.0.1:" ++ show port ++ "/v1/sys/health?uninitcode=200&sealedcode=200&standbyok=true")
      outcome <- try (void (httpNoBody request manager)) :: IO (Either SomeException ())
      case outcome of
        Right _ -> pure True
        Left _ -> threadDelay 500000 >> waitForAnswer port (attempts - 1)

reserveLoopbackPort :: IO Int
reserveLoopbackPort =
  bracket
    (socket AF_INET Stream defaultProtocol)
    close
    ( \reserved -> do
        setSocketOption reserved ReuseAddr 1
        bind reserved (SockAddrInet 0 (tupleToHostAddress (127, 0, 0, 1)))
        getSocketName reserved >>= portOf
    )

portOf :: SockAddr -> IO Int
portOf (SockAddrInet port _) = pure (fromIntegral port)
portOf _ = fail "unexpected socket address"
