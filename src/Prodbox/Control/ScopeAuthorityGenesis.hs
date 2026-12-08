{-# LANGUAGE DataKinds #-}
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
  , deployScopedAuthorityBackup
  , selectBackupGenesisIamParameters
  ) where

import Control.Concurrent (threadDelay)
import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Bifunctor (first)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import Numeric.Natural (Natural)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.AuthorityBackupDeploy (deployAuthorityBackup)
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.ScopeCredentialProvisioning (observeProvisioningAwsAccount)
import Prodbox.Control.ScopeVaultAlias (applyScopeVaultAlias)
import Prodbox.Control.ScopeVaultTransport
  ( ScopeVault (..)
  , ScopeVaultTransportError
  , renderScopeVaultTransportError
  , withScopeVault
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..))
import Prodbox.ControlPlane.AuthenticatedTransport (AuthenticatedClientTransport)
import Prodbox.ControlPlane.AuthorityBackupClient (authorityAggregateBackupClientWithTransport)
import Prodbox.ControlPlane.AuthorityBackupExportClient (authorityBackupExportClient)
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( GenesisAwsAdminIntentParameters (..)
  , authorityBackupGenesisOperationId
  , authorityBackupGenesisPlan
  , productionAuthorityBackupReconcileBoundary
  )
import Prodbox.ControlPlane.AuthorityControlClient
  ( authorityControlClientWithTransport
  , observeBackupRetirementWithTransport
  )
import Prodbox.ControlPlane.AuthorityObservationClient (observeLifecycleAuthorityAuthenticated)
import Prodbox.ControlPlane.AuthorityObservationEndpoint
  ( LifecycleAuthorityObservation (observedAuthorityAdmission)
  )
import Prodbox.ControlPlane.AwsAdminProvisionerClient
  ( AwsAdminProvisionerClient
  , AwsAdminProvisionerClientError (AwsAdminProvisionerClientRefused)
  , awsAdminProvisionerClient
  , observeAwsAdminProvisioningMetadata
  )
import Prodbox.ControlPlane.AwsAdminProvisionerEndpoint
  ( AwsAdminProvisionerChallenge (awsAdminChallengeCanonicalIntent, awsAdminChallengeOperationId)
  , AwsAdminProvisionerObservation (awsAdminObservedChallenge)
  )
import Prodbox.ControlPlane.Coordinate (mkAuthorityScope)
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , LifecycleAuthorityAuthenticationError
  , externalCallerKubernetesSubject
  , renderLifecycleAuthorityAuthenticationError
  , withAuthorityBackupAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  , withSelectedTargetSecretAgentAuthenticatedTransport
  )
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.ControlPlane.TargetMaterialClient
  ( observeRegisteredTargetMaterial
  , targetMaterialClient
  )
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( AwsCredentialIdentity (AwsAuthorityBackupStore)
  , TargetSecretId (TargetAwsCredential)
  )
import Prodbox.Lib.ChartPlatform
  ( ResolvedCustomImage (..)
  , readKubernetesApiEgressCoordinateAt
  , resolvedCustomImageTargetAgentIdentity
  )
import Prodbox.Lifecycle.Authority.BootstrapReconcile
  ( AuthorityBackupReconcileOutcome
  , reconcileAuthorityBackupAdmissionRetryingCopy
  )
import Prodbox.Lifecycle.Authority.Genesis
  ( AuthorityAdmissionState (EstablishingBackup, GenesisFrozen)
  , GenesisProgress (genesisProgressPlan, genesisProgressTargetAgentReceipt)
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminKubernetes
  ( oneShotAwsAdminJobResources
  , productionAwsAdminKubernetesBoundary
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( CredentialIamParameters
  , awsAdminPermitIntentAuthorityScope
  , awsAdminPermitIntentIamParameters
  , awsAdminPermitIntentKind
  , awsAdminPermitIntentOperationId
  , decodeAwsAdminPermitIntent
  , isAwsAdminGenesisBackupKind
  , mkAuthorityBackupIamParameters
  , mkDeploymentSharedBackupIamParameters
  )
import Prodbox.Lifecycle.CredentialProvisioner.KubernetesJob
  ( CredentialProvisionerJobConnection (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial (operatorMaterialOperationIdText)
import Prodbox.Lifecycle.CredentialProvisioner.Substrate
  ( kindScopeVaultEgress
  , productionCredentialProvisionerSubstrateBoundaryAt
  , reconcileCredentialProvisionerSubstrateWith
  )
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))
import Prodbox.Settings (Credentials (region))

-- | The maintenance entry point observes the same fence as reconcile while
-- holding the scope's mutation lease through the Kubernetes apply.
deployScopedAuthorityBackup
  :: BootstrapProjection -> FilePath -> Text.Text -> Text.Text -> IO (Either String [ServiceStep])
deployScopedAuthorityBackup projection repoRoot bucket regionValue = do
  leased <- withKindLease projection $ \stable -> runExceptT $ do
    ExceptT $
      flattenScopeVault <$> withScopeVault projection (inScope stable)
  pure $ case leased of
    Right (KindLeaseCompleted result) -> result
    _ -> Left "the backup writer's control scope lease could not be confirmed"
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  inScope stable sv = do
    let environment = scopeVaultKubectlEnvironment sv
    flattenScopeAuthentication
      <$> withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        cluster
        (scopeVaultAddress sv)
        environment
        ( \authentication ->
            flattenScopeAuthentication
              <$> withLifecycleAuthorityAuthenticatedTransportAt
                environment
                authentication
                ( \transport -> runExceptT $ do
                    ExceptT (confirmBackupWriterAllowed transport)
                    held <- liftIO stable
                    unless held (throwE "the backup writer's control scope changed")
                    liftIO (deployAuthorityBackup projection bucket regionValue)
                )
        )

confirmBackupWriterAllowed
  :: AuthenticatedClientTransport 'LifecycleAuthorityRuntime -> IO (Either String ())
confirmBackupWriterAllowed transport = do
  observed <- observeBackupRetirementWithTransport transport
  pure $ case observed of
    Left failure -> Left ("observe backup deletion on the selected Authority: " ++ show failure)
    Right (Just _) -> Left "the selected Authority has admitted backup deletion"
    Right Nothing -> Right ()

flattenScopeAuthentication
  :: Either LifecycleAuthorityAuthenticationError (Either String a) -> Either String a
flattenScopeAuthentication = either (Left . renderLifecycleAuthorityAuthenticationError) id

flattenScopeVault :: Either ScopeVaultTransportError (Either String a) -> Either String a
flattenScopeVault = either (Left . renderScopeVaultTransportError) id

-- | Run member zero. The elevated credential comes through the ephemeral
-- ingress and is held only by the loader closure the boundary calls.
establishAuthorityBackup
  :: BootstrapProjection
  -> FilePath
  -> ResolvedCustomImage
  -> Text.Text
  -> Credentials
  -> IO (Either String ([ServiceStep], AuthorityBackupReconcileOutcome))
establishAuthorityBackup projection repoRoot image bucket admin = runExceptT $ do
  digest <-
    except
      ( maybe
          (Left "the runtime image has no immutable repository manifest digest")
          Right
          (resolvedCustomImageManifestDigest image)
      )
  agent <- except (resolvedCustomImageTargetAgentIdentity cluster image)
  scope <- except (first show (mkAuthorityScope cluster))
  account <- ExceptT (observeProvisioningAwsAccount admin)
  iam <-
    except (first show (mkDeploymentSharedBackupIamParameters scope (region admin) account bucket))
  legacyIam <-
    except
      ( first
          show
          ( mkAuthorityBackupIamParameters
              (region admin)
              bucket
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
      loadCredentials = pure (Right admin)
  ExceptT $
    flattenScopeVault
      <$> withScopeVault projection (inScope parameters legacyIam loadCredentials)
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  coordinate = "authority-backup-store/" <> cluster
  imageReference = Text.pack (resolvedCustomImageRepository image ++ ":" ++ resolvedCustomImageTag image)

  inScope parameters legacyIam loadCredentials sv = do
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
              flattenScopeAuthentication
                <$> withLifecycleAuthorityAuthenticatedTransportAt
                  environment
                  authentication
                  ( \authorityTransport -> runExceptT $ do
                      ExceptT (confirmBackupWriterAllowed authorityTransport)
                      let provisioner = awsAdminProvisionerClient authorityTransport
                      iam <-
                        ExceptT $
                          selectBackupGenesisIamParameters
                            provisioner
                            cluster
                            coordinate
                            (genesisIntentIamParameters parameters)
                            legacyIam
                            (verifyFreshGenesis authorityTransport authentication environment)
                      adapter <- liftIO (deployAuthorityBackup projection bucket (region admin))
                      unless (all serviceStepOk adapter) $
                        throwE
                          (unlines [serviceStepName s ++ ": " ++ serviceStepDetail s | s <- adapter, not (serviceStepOk s)])
                      outcome <-
                        ExceptT $
                          flattenScopeAuthentication
                            <$> withAuthorityBackupAuthenticatedTransportAt
                              environment
                              authentication
                              ( establishBackup
                                  authorityTransport
                                  provisioner
                                  kubernetes
                                  loadCredentials
                                  parameters {genesisIntentIamParameters = iam}
                              )
                      pure (adapter, outcome)
                  )
        )
    pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)

  verifyFreshGenesis authorityTransport authentication environment = runExceptT $ do
    observed <-
      ExceptT (first show <$> observeLifecycleAuthorityAuthenticated authorityTransport cluster)
    case observedAuthorityAdmission observed of
      Just GenesisFrozen -> pure ()
      Just (EstablishingBackup progress)
        | genesisProgressPlan progress == authorityBackupGenesisPlan coordinate
        , genesisProgressTargetAgentReceipt progress == Nothing ->
            pure ()
      _ -> throwE "retained backup state requires its existing genesis operation"
    targetResult <-
      liftIO $
        withSelectedTargetSecretAgentAuthenticatedTransport authentication environment observeBackupTarget
    target <- except (first renderLifecycleAuthorityAuthenticationError targetResult >>= first show)
    case target of
      Nothing -> pure ()
      Just _ -> throwE "the backup Target already has material and requires its retained genesis operation"

  observeBackupTarget transport =
    observeRegisteredTargetMaterial
      (targetMaterialClient transport)
      (TargetAwsCredential AwsAuthorityBackupStore)

  establishBackup authorityTransport provisioner kubernetes loadCredentials parameters backupTransport =
    first (("genesis: " ++) . show)
      <$> reconcileAuthorityBackupAdmissionRetryingCopy 12 (threadDelay 5000000) boundary
   where
    boundary =
      productionAuthorityBackupReconcileBoundary
        cluster
        coordinate
        authorityTransport
        (authorityControlClientWithTransport authorityTransport)
        (authorityBackupExportClient authorityTransport)
        (authorityAggregateBackupClientWithTransport backupTransport)
        provisioner
        kubernetes
        loadCredentials
        parameters

-- | Only the selected Authority's exact genesis operation can retain the
-- legacy program. A new program is selected only on operation-not-found.
selectBackupGenesisIamParameters
  :: AwsAdminProvisionerClient IO
  -> Text.Text
  -> Text.Text
  -> CredentialIamParameters
  -> CredentialIamParameters
  -> IO (Either String ())
  -> IO (Either String CredentialIamParameters)
selectBackupGenesisIamParameters client scope coordinate fresh legacy verifyFresh = do
  observed <- observeAwsAdminProvisioningMetadata client operationId
  case observed of
    Left (AwsAdminProvisionerClientRefused "operation-not-found") -> fmap (fresh <$) verifyFresh
    Left failure -> pure (Left ("observe backup genesis: " ++ show failure))
    Right observation -> pure (retainedProgram (awsAdminObservedChallenge observation))
 where
  operationId = authorityBackupGenesisOperationId (authorityBackupGenesisPlan coordinate)
  retainedProgram challenge = do
    intent <-
      first (const "retained backup genesis intent is invalid") $
        decodeAwsAdminPermitIntent (awsAdminChallengeCanonicalIntent challenge)
    unless
      ( awsAdminChallengeOperationId challenge == operationId
          && operatorMaterialOperationIdText (awsAdminPermitIntentOperationId intent) == operationId
          && awsAdminPermitIntentAuthorityScope intent == scope
      )
      (Left "retained backup genesis names a different Authority or operation")
    unless (isAwsAdminGenesisBackupKind (awsAdminPermitIntentKind intent)) $
      Left "retained backup operation is not genesis"
    let iam = awsAdminPermitIntentIamParameters intent
    unless (iam == fresh || iam == legacy) $
      Left "retained backup genesis differs from the selected IAM or bucket coordinate"
    pure iam

currentMicros :: IO Natural
currentMicros = do
  posix <- getPOSIXTime
  pure (fromInteger (max 0 (floor (toRational posix * 1000000) :: Integer)))
