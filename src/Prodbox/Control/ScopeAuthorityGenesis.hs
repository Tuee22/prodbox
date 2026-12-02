{-# LANGUAGE OverloadedStrings #-}

-- | Establish the Authority backup (member zero of the first-reconcile plan) on
-- one selected kind scope.
--
-- The Authority admits no other AWS-admin request until the backup store
-- credential and the first backup copy exist. This runs the existing
-- @reconcileAuthorityBackupAdmission@ with a boundary whose every transport
-- (Authority, Authority Backup adapter, Provisioner Job, Target Secret Agent)
-- is reached through the scope's own control kubeconfig and Vault. It creates
-- real AWS resources (the backup store's IAM principal) and writes the first
-- real S3 copy.
module Prodbox.Control.ScopeAuthorityGenesis
  ( establishAuthorityBackup
  ) where

import Control.Concurrent (threadDelay)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT)
import Data.Bifunctor (first)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import Numeric.Natural (Natural)
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentials, validateAdminAwsRegion)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.ScopeVaultAlias (applyScopeVaultAlias)
import Prodbox.Control.ScopeVaultTransport
  ( ScopeVault (..)
  , renderScopeVaultTransportError
  , withScopeVault
  )
import Prodbox.ControlPlane.AuthorityBackupClient (authorityAggregateBackupClientWithTransport)
import Prodbox.ControlPlane.AuthorityBackupExportClient (authorityBackupExportClient)
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( GenesisAwsAdminIntentParameters (..)
  , productionAuthorityBackupReconcileBoundary
  )
import Prodbox.ControlPlane.AuthorityControlClient (authorityControlClientWithTransport)
import Prodbox.ControlPlane.AwsAdminProvisionerClient (awsAdminProvisionerClient)
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , externalCallerKubernetesSubject
  , renderLifecycleAuthorityAuthenticationError
  , withAuthorityBackupAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  )
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.Lib.ChartPlatform
  ( ResolvedCustomImage (..)
  , readKubernetesApiEgressCoordinateAt
  , resolvedCustomImageTargetAgentIdentity
  )
import Prodbox.Lifecycle.Authority.BootstrapReconcile
  ( AuthorityBackupReconcileOutcome
  , reconcileAuthorityBackupAdmissionRetryingCopy
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminKubernetes
  ( oneShotAwsAdminJobResources
  , productionAwsAdminKubernetesBoundary
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit (mkAuthorityBackupIamParameters)
import Prodbox.Lifecycle.CredentialProvisioner.KubernetesJob
  ( CredentialProvisionerJobConnection (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.Substrate
  ( kindScopeVaultEgress
  , productionCredentialProvisionerSubstrateBoundaryAt
  , reconcileCredentialProvisionerSubstrateWith
  )
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Settings.Coordinate (mkAwsRegion)
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)

-- | Run member zero. The elevated credential comes through the ephemeral
-- ingress and is held only by the loader closure the boundary calls.
establishAuthorityBackup
  :: BootstrapProjection
  -> FilePath
  -> ResolvedCustomImage
  -> IO (Either String AuthorityBackupReconcileOutcome)
establishAuthorityBackup projection repoRoot image = runExceptT $ do
  secrets <- ExceptT (maybe (Left "no test-secrets.dhall fixture") id <$> loadTestSecrets repoRoot)
  region <- except (first show (mkAwsRegion (Text.strip (pulumi_state_backend_region secrets))))
  digest <-
    except
      ( maybe
          (Left "the runtime image has no immutable repository manifest digest")
          Right
          (resolvedCustomImageManifestDigest image)
      )
  agent <- except (resolvedCustomImageTargetAgentIdentity cluster image)
  iam <-
    except
      ( first
          show
          ( mkAuthorityBackupIamParameters
              (Text.strip (pulumi_state_backend_region secrets))
              (Text.strip (pulumi_state_backend_bucket_name secrets))
              [coordinate]
          )
      )
  now <- liftIO currentMicros
  let parameters =
        GenesisAwsAdminIntentParameters
          { genesisIntentIamParameters = iam
          , genesisIntentImageDigest = Text.pack digest
          , genesisIntentAuthorityScope = cluster
          , genesisIntentAuthorityEndpoint =
              Text.pack ("http://lifecycle-authority.lifecycle-authority.svc:" ++ show controlPlaneListenPort)
          , genesisIntentSelectedAgent = agent
          , genesisIntentDeadline = authorityTimeFromMicros (now + 30 * 60 * 1000000)
          }
      loadCredentials = do
        loaded <- acquireAdminAwsCredentials repoRoot
        pure (first Text.pack (loaded >>= validateAdminAwsRegion (Just region)))
  ExceptT $
    flatten
      <$> withScopeVault projection (\sv -> inScope parameters loadCredentials sv)
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  coordinate = "authority-backup-store/" <> cluster
  imageReference = Text.pack (resolvedCustomImageRepository image ++ ":" ++ resolvedCustomImageTag image)

  inScope parameters loadCredentials sv = do
    let environment = scopeVaultKubectlEnvironment sv
    authenticated <-
      withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        cluster
        (scopeVaultAddress sv)
        environment
        ( \authentication -> runExceptT $ do
            ExceptT (applyScopeVaultAlias environment)
            apiCoordinate <- ExceptT (readKubernetesApiEgressCoordinateAt environment)
            _ <-
              ExceptT
                ( first (("substrate: " ++) . show)
                    <$> reconcileCredentialProvisionerSubstrateWith
                      kindScopeVaultEgress
                      apiCoordinate
                      (productionCredentialProvisionerSubstrateBoundaryAt environment repoRoot)
                )
            let connection =
                  CredentialProvisionerJobConnection
                    { credentialProvisionerJobEnvironment = Just environment
                    , credentialProvisionerJobWorkingDirectory = repoRoot
                    , credentialProvisionerJobControllerSubject =
                        Just (externalCallerKubernetesSubject LifecycleAuthorityOperator)
                    }
                kubernetes =
                  productionAwsAdminKubernetesBoundary
                    connection
                    imageReference
                    oneShotAwsAdminJobResources
                    (Right <$> currentMicros)
            ExceptT $
              flattenAuth
                <$> withLifecycleAuthorityAuthenticatedTransportAt
                  environment
                  authentication
                  ( \authorityTransport ->
                      fmap flattenAuth $
                        withAuthorityBackupAuthenticatedTransportAt environment authentication $ \backupTransport -> do
                          let boundary =
                                productionAuthorityBackupReconcileBoundary
                                  cluster
                                  coordinate
                                  authorityTransport
                                  (authorityControlClientWithTransport authorityTransport)
                                  (authorityBackupExportClient authorityTransport)
                                  (authorityAggregateBackupClientWithTransport backupTransport)
                                  (awsAdminProvisionerClient authorityTransport)
                                  kubernetes
                                  loadCredentials
                                  parameters
                          first (("genesis: " ++) . show)
                            <$> reconcileAuthorityBackupAdmissionRetryingCopy 12 (threadDelay 5000000) boundary
                  )
        )
    pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)

  flattenAuth (Left failure) = Left (renderLifecycleAuthorityAuthenticationError failure)
  flattenAuth (Right inner) = inner

  flatten (Left failure) = Left (renderScopeVaultTransportError failure)
  flatten (Right inner) = inner

currentMicros :: IO Natural
currentMicros = do
  posix <- getPOSIXTime
  pure (fromInteger (max 0 (floor (toRational posix * 1000000) :: Integer)))
