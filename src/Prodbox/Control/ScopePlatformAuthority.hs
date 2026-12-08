{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The selected application's client for its retained Lifecycle Authority.
module Prodbox.Control.ScopePlatformAuthority
  ( withScopePlatformAuthority
  , proposeSelectedPlatformConfiguration
  ) where

import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Bifunctor (first)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Config.LocalPlatformSpec (LocalPlatformSpec, localPlatformCanonical)
import Prodbox.Control.ScopeVaultTransport
  ( ScopeVault (..)
  , renderScopeVaultTransportError
  , withBoundScopeVault
  )
import Prodbox.ControlPlane.AuthenticatedTransport (AuthenticatedClientTransport)
import Prodbox.ControlPlane.ConfigClient (ConfigClient (..), configClientWithTransport)
import Prodbox.ControlPlane.ConfigEndpoint
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , renderLifecycleAuthorityAuthenticationError
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  )
import Prodbox.Lifecycle.Authority.Config
  ( ConfigDigest (..)
  , ConfigSchemaVersion (..)
  , InForceConfig (..)
  )
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))

withScopePlatformAuthority
  :: BootstrapProjection
  -> FilePath
  -> FilePath
  -> (AuthenticatedClientTransport 'LifecycleAuthorityRuntime -> IO (Either String value))
  -> IO (Either String value)
withScopePlatformAuthority bootstrap repoRoot kubeconfig action = do
  forwarded <- withBoundScopeVault kubeconfig $ \vault -> do
    let environment = scopeVaultKubectlEnvironment vault
        authority = Text.pack (scopeKindName (bootstrapScope bootstrap))
    authenticated <-
      withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        authority
        (scopeVaultAddress vault)
        environment
        (\authentication -> withLifecycleAuthorityAuthenticatedTransportAt environment authentication action)
    pure $
      first renderLifecycleAuthorityAuthenticationError authenticated
        >>= first renderLifecycleAuthorityAuthenticationError
        >>= id
  pure (first renderScopeVaultTransportError forwarded >>= id)

proposeSelectedPlatformConfiguration
  :: AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> LocalPlatformSpec
  -> IO (Either String InForceConfig)
proposeSelectedPlatformConfiguration transport spec = runExceptT $ do
  seen <- ExceptT (first show <$> observeConfig client)
  proposed <- case seen of
    ConfigObservationMissing -> promote Nothing
    ConfigObservationObserved projection
      | inForceSchema (configProjectionIdentity projection) /= schema ->
          throwE "the selected Authority holds a prior configuration schema"
      | configProjectionBytes projection == canonical -> pure (configProjectionIdentity projection)
      | otherwise -> promote (Just (inForceGeneration (configProjectionIdentity projection)))
    ConfigObservationCorrupt _ -> throwE "the retained application configuration is corrupt"
    ConfigObservationUnobservable _ -> throwE "the retained application configuration is unobservable"
  except $
    if inForceSchema proposed == schema && inForceDigest proposed == expectedDigest
      then Right proposed
      else Left "the Authority confirmed a different application configuration"
 where
  schema = ConfigSchemaVersion 2
  client = configClientWithTransport transport ConfigProjectionOperator
  canonical = localPlatformCanonical spec
  expectedDigest = ConfigDigest (TextEncoding.decodeUtf8 (hexSha256 canonical))
  promote prior = do
    outcome <-
      ExceptT $
        first show
          <$> proposeConfigCas
            client
            ConfigProposeCasRequest
              { configProposeExpectedGeneration = prior
              , configProposeSchema = schema
              , configProposeCanonicalBytes = canonical
              }
    case outcome of
      ConfigProposalSeeded identity -> pure identity
      ConfigProposalAdvanced identity -> pure identity
      ConfigProposalAlreadyCurrent identity -> pure identity
      ConfigProposalRefusedByGate failure -> throwE ("Authority configuration admission refused " ++ show failure)
      ConfigProposalRefused failure -> throwE ("Authority rejected the selected configuration " ++ show failure)
      ConfigProposalInvalid reason -> throwE (Text.unpack reason)
      ConfigProposalConflict _ -> throwE "the Authority configuration generation changed during the proposal"
      ConfigProposalUnavailable _ -> throwE "the Authority did not confirm the configuration proposal"
      ConfigProposalLocalOperationPending operation -> throwE ("the prior local platform operation is pending " ++ show operation)
