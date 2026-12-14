{-# LANGUAGE OverloadedStrings #-}

-- | Remove services through the public surface: a dependency is refused while
-- its dependant is selected, and removed services stay absent after a repeat
-- reconcile. The caller supplies the public command and the specification.
module Prodbox.Test.Phase06ServiceDeletion
  ( ServiceDeletion (..)
  , observeServiceDeletion
  , expectedAfterRemoval
  , observeServiceDiagnostics
  , reportsRetainedLocalScope
  ) where

import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.List (isInfixOf)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformRedis, PlatformWebsocket)
  , componentName
  , componentNamespace
  )

data ServiceDeletion = ServiceDeletion
  { deletionDelete :: String -> IO Bool
  -- ^ run the public delete; 'True' when it succeeded
  , deletionReconcile :: IO Bool
  , deletionSelected :: IO (Maybe [PlatformComponent])
  , deletionAccept :: [PlatformComponent] -> IO Bool
  -- ^ adopt the changed specification as the expected one
  , deletionKubectl :: [String] -> ByteString -> IO (Either String (Int, String, String))
  , deletionApiReady :: IO Bool
  }

expectedAfterRemoval :: [PlatformComponent] -> [PlatformComponent] -> [PlatformComponent]
expectedAfterRemoval removed = filter (`notElem` removed)

observeServiceDeletion :: ServiceDeletion -> IO (Either String ())
observeServiceDeletion deletion = runExceptT $ do
  original <- selected
  refused <- liftBool (not <$> deletionDelete deletion (componentName PlatformRedis))
  require "redis was removed while websocket still depended on it" refused
  unchanged <- selected
  require "the refused removal changed the selection" (unchanged == original)
  removeAndAccept original [PlatformWebsocket] PlatformWebsocket
  removeAndAccept original [PlatformWebsocket, PlatformRedis] PlatformRedis
  reconciled <- liftBool (deletionReconcile deletion)
  require "the repeat reconcile failed" reconciled
  final <- selected
  require
    "the repeat reconcile restored a removed service to the selection"
    (final == expectedAfterRemoval [PlatformWebsocket, PlatformRedis] original)
  mapM_ requireAbsent [PlatformWebsocket, PlatformRedis]
  ready <- liftBool (deletionApiReady deletion)
  require "the API was not ready after the removals" ready
 where
  liftBool = ExceptT . fmap Right
  require message condition = unless condition (throwE message)
  selected =
    ExceptT $
      maybe (Left "the selected specification was unreadable") Right <$> deletionSelected deletion
  removeAndAccept original removed component = do
    deleted <- liftBool (deletionDelete deletion (componentName component))
    require ("removing " ++ componentName component ++ " failed") deleted
    accepted <- liftBool (deletionAccept deletion (expectedAfterRemoval removed original))
    require ("the selection after removing " ++ componentName component ++ " was unexpected") accepted
  requireAbsent component = do
    observed <-
      ExceptT $
        deletionKubectl
          deletion
          [ "--namespace"
          , componentNamespace component
          , "get"
          , "deployments,statefulsets"
          , "-o"
          , "name"
          ]
          ByteString.empty
    require
      ("workloads of " ++ componentName component ++ " remained")
      (case observed of (0, output, _) -> null (words output); _ -> False)

-- | The read-only verbs must answer for the selected deployment, and a restart
-- happens only through its explicit verb. The first argument runs one public
-- @admin services@ command and returns its output when it succeeded.
observeServiceDiagnostics :: ([String] -> IO (Maybe String)) -> IO (Either String ())
observeServiceDiagnostics services = runExceptT $ do
  expect ["list"] (componentName PlatformRedis)
  expect ["status"] (componentName PlatformWebsocket)
  expect ["logs", componentName PlatformRedis] ""
  expect ["restart", "registry"] ""
 where
  expect arguments mention = ExceptT $ do
    observed <- services arguments
    pure $ case observed of
      Just output | mention `isInfixOf` output -> Right ()
      _ -> Left ("admin services " ++ unwords arguments ++ " did not answer as expected")

-- | Ordinary delete with no admitted cloud capability must say so and say that
-- the local environment is retained.
reportsRetainedLocalScope :: String -> Bool
reportsRetainedLocalScope output =
  "no cloud capability was ever admitted" `isInfixOf` output
    && "are retained" `isInfixOf` output
