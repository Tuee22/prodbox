{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Ordinary delete joins the backup admission, selected Kubernetes writer
-- and attested AWS-admin Provisioner under the caller's held scope lease.
module Prodbox.Control.ScopeAuthorityBackupRetirement
  ( retireScopedAuthorityBackup
  , hasScopedLegacyBackupGenesis
  )
where

import Control.Monad (unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Bifunctor (first)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import Numeric.Natural (Natural)
import Prodbox.Aws.CredentialHandle (baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.Iam qualified as Iam
import Prodbox.Aws.Native.S3Versions qualified as S3
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.AuthorityBackupWriterRetirement (stopAuthorityBackupWriter)
import Prodbox.Control.ScopeCredentialProvisioning (observeProvisioningAwsAccount)
import Prodbox.Control.ScopeVaultAlias (applyScopeVaultAlias)
import Prodbox.Control.ScopeVaultTransport
  ( ScopeVault (..)
  , renderScopeVaultTransportError
  , withScopeVault
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..))
import Prodbox.ControlPlane.AuthenticatedTransport (AuthenticatedClientTransport)
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( authorityBackupGenesisOperationId
  , authorityBackupGenesisPlan
  )
import Prodbox.ControlPlane.AuthorityControlClient (observeBackupRetirementWithTransport)
import Prodbox.ControlPlane.AwsAdminProvisionerClient
  ( AwsAdminProvisionerClient
  , awsAdminProvisionerClient
  , confirmAwsAdminBackupRetirementWriter
  , observeAwsAdminProvisioningMetadata
  , requestAwsAdminBackupRetirement
  , requestAwsAdminLegacyBackupRetirement
  )
import Prodbox.ControlPlane.AwsAdminProvisionerEndpoint
  ( AwsAdminProvisionerChallenge (awsAdminChallengeCanonicalIntent, awsAdminChallengeOperationId)
  , AwsAdminProvisionerObservation (awsAdminObservedChallenge)
  )
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , externalCallerKubernetesSubject
  , renderLifecycleAuthorityAuthenticationError
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  )
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.Lib.ChartPlatform
  ( ResolvedCustomImage (..)
  , readKubernetesApiEgressCoordinateAt
  , resolvedCustomImageTargetAgentIdentity
  )
import Prodbox.Lifecycle.Authority.BackupRetirement
  ( backupRetirementBinding
  , backupRetirementComplete
  , backupRetirementGenesisOperation
  , backupRetirementLegacyClaim
  , backupRetirementWriterIsSettled
  , legacyBackupRetirementAccount
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminCoordinator (coordinateAwsAdminProvisioning)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( AwsAdminWorkerReceiptKind (AwsAdminRevoked)
  , awsAdminWorkerReceiptKind
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminKubernetes
  ( oneShotAwsAdminJobResources
  , productionAwsAdminKubernetesBoundary
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( AwsAdminPermitIntent
  , CredentialIamParameters
  , awsAdminPermitIntentAuthorityScope
  , awsAdminPermitIntentIamParameters
  , awsAdminPermitIntentKind
  , awsAdminPermitIntentOperationId
  , credentialIamParametersLegacyBackupBucket
  , credentialIamParametersProgram
  , credentialIamParametersScopedBackupAccount
  , decodeAwsAdminPermitIntent
  , isAwsAdminGenesisBackupKind
  , mkBackupRetirementAwsAdminPermitIntent
  )
import Prodbox.Lifecycle.CredentialProvisioner.KubernetesJob
  ( CredentialProvisionerJobConnection (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial (operatorMaterialOperationIdText)
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam (credentialIamProgramPrincipal)
import Prodbox.Lifecycle.CredentialProvisioner.Substrate
  ( kindScopeVaultEgress
  , productionCredentialProvisionerSubstrateBoundaryAt
  , reconcileCredentialProvisionerSubstrateWith
  )
import Prodbox.Lifecycle.DnsRecord (mkAwsAccountId)
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))
import Prodbox.Settings (Credentials)
import Prodbox.Settings.Coordinate (mkS3BucketName)

retireScopedAuthorityBackup
  :: BootstrapProjection
  -> FilePath
  -> ResolvedCustomImage
  -> Credentials
  -> IO Bool
  -> (AwsAdminProvisionerClient IO -> ExceptT String IO [ServiceStep])
  -> IO (Either String [ServiceStep])
retireScopedAuthorityBackup projection repoRoot image admin stable settleProvider =
  withSelectedBackupAuthority projection repoRoot $ \environment transport ->
    runExceptT (retireWith environment transport)
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  operation = backupGenesisOperation cluster
  requireSelected = do
    retained <- liftIO stable
    unless retained (throwE "the selected control lease changed during backup retirement")
  admit attempted = ExceptT (first (("admit backup retirement: " ++) . show) <$> attempted)

  retireWith environment transport = do
    let client = awsAdminProvisionerClient transport
    intent <- observeSignedBackupGenesis cluster client
    let parameters = awsAdminPermitIntentIamParameters intent
    account <- ExceptT (observeProvisioningAwsAccount admin)
    requireSelected
    progress <- case credentialIamParametersScopedBackupAccount parameters of
      Just owner
        | owner == account -> admit (requestAwsAdminBackupRetirement client)
        | otherwise -> throwE "the backup genesis needs its exact declared bucket owner"
      Nothing -> case credentialIamParametersLegacyBackupBucket cluster parameters of
        Nothing -> throwE "legacy recovery requires the exact disposable signed backup prefix"
        Just bucket -> do
          retained <-
            ExceptT
              ( first (("observe legacy backup retirement: " ++) . show)
                  <$> observeBackupRetirementWithTransport transport
              )
          user <- case retained of
            Nothing -> observeLegacyBackupClaim admin cluster account bucket parameters
            Just existing
              | Just legacy <- backupRetirementLegacyClaim (backupRetirementBinding existing)
              , legacyBackupRetirementAccount legacy == account ->
                  pure Nothing
              | otherwise -> throwE "the retained legacy backup retirement has a different bucket owner"
          requireSelected
          admit (requestAwsAdminLegacyBackupRetirement client account user)
    let binding = backupRetirementBinding progress
    unless (backupRetirementGenesisOperation binding == operation) $
      throwE "the retained deletion does not match the selected backup genesis"
    provider <- settleProvider client
    requireSelected
    unless (backupRetirementComplete progress) $ do
      unless (backupRetirementWriterIsSettled progress) $
        ExceptT (stopAuthorityBackupWriter projection binding)
      stopped <-
        ExceptT
          ( first (("confirm backup writer settlement: " ++) . show)
              <$> confirmAwsAdminBackupRetirementWriter client
          )
      unless (backupRetirementBinding stopped == binding && backupRetirementWriterIsSettled stopped) $
        throwE "the Authority did not confirm the exact writer settlement"
      digest <-
        except
          ( maybe
              (Left "the worker image has no immutable manifest digest")
              Right
              (resolvedCustomImageManifestDigest image)
          )
      agent <- except (resolvedCustomImageTargetAgentIdentity cluster image)
      ExceptT (applyScopeVaultAlias environment)
      api <- ExceptT (readKubernetesApiEgressCoordinateAt environment)
      _ <-
        ExceptT $
          first show
            <$> reconcileCredentialProvisionerSubstrateWith
              kindScopeVaultEgress
              api
              (productionCredentialProvisionerSubstrateBoundaryAt environment repoRoot)
      deadline <- liftIO (authorityTimeFromMicros . (+ 30 * 60 * 1000000) <$> currentMicros)
      draft <-
        except $
          first show $
            mkBackupRetirementAwsAdminPermitIntent
              binding
              parameters
              (Text.pack digest)
              cluster
              (Text.pack ("http://lifecycle-authority.lifecycle-authority.svc:" ++ show controlPlaneListenPort))
              agent
              deadline
      let connection =
            CredentialProvisionerJobConnection
              { credentialProvisionerJobEnvironment = Just environment
              , credentialProvisionerJobWorkingDirectory = repoRoot
              , credentialProvisionerJobControllerSubject =
                  Just (externalCallerKubernetesSubject LifecycleAuthorityOperator)
              }
          imageReference = Text.pack (resolvedCustomImageRepository image ++ ":" ++ resolvedCustomImageTag image)
          kubernetes =
            productionAwsAdminKubernetesBoundary
              connection
              imageReference
              oneShotAwsAdminJobResources
              (Right <$> currentMicros)
      requireSelected
      receipt <-
        ExceptT
          ( first (("backup Provisioner: " ++) . show)
              <$> coordinateAwsAdminProvisioning client kubernetes admin draft
          )
      unless (awsAdminWorkerReceiptKind receipt == AwsAdminRevoked) $
        throwE "the backup Provisioner did not return a revocation receipt"
    finished <-
      ExceptT
        ( first (("observe terminal backup retirement: " ++) . show)
            <$> observeBackupRetirementWithTransport transport
        )
    case finished of
      Just terminal
        | backupRetirementBinding terminal == binding && backupRetirementComplete terminal ->
            pure
              ( provider
                  ++ [ ServiceStep
                         "authority-backup-writer"
                         True
                         "the admitted Deployment, ReplicaSets and Pods are absent"
                     , ServiceStep
                         "authority-backup-retirement"
                         True
                         "the Authority confirmed version-prefix, IAM and Vault Target absence"
                     ]
              )
      _ -> throwE "the Authority has not confirmed terminal backup retirement"

-- The original Authority can authenticate its genesis metadata even when
-- it predates the compatibility retirement command.
hasScopedLegacyBackupGenesis :: BootstrapProjection -> FilePath -> IO (Either String Bool)
hasScopedLegacyBackupGenesis projection repoRoot =
  withSelectedBackupAuthority projection repoRoot $ \_ transport -> runExceptT $ do
    let cluster = Text.pack (scopeKindName (bootstrapScope projection))
    intent <- observeSignedBackupGenesis cluster (awsAdminProvisionerClient transport)
    pure
      ( maybe
          False
          (const True)
          (credentialIamParametersLegacyBackupBucket cluster (awsAdminPermitIntentIamParameters intent))
      )

withSelectedBackupAuthority
  :: BootstrapProjection
  -> FilePath
  -> ( [(String, String)]
       -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
       -> IO (Either String value)
     )
  -> IO (Either String value)
withSelectedBackupAuthority projection repoRoot use =
  flatten renderScopeVaultTransportError <$> withScopeVault projection inScope
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  flatten render = either (Left . render) id
  inScope vault = do
    let environment = scopeVaultKubectlEnvironment vault
    flatten renderLifecycleAuthorityAuthenticationError
      <$> withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        cluster
        (scopeVaultAddress vault)
        environment
        ( \authentication ->
            flatten renderLifecycleAuthorityAuthenticationError
              <$> withLifecycleAuthorityAuthenticatedTransportAt environment authentication (use environment)
        )

backupGenesisOperation :: Text.Text -> Text.Text
backupGenesisOperation cluster =
  authorityBackupGenesisOperationId
    (authorityBackupGenesisPlan ("authority-backup-store/" <> cluster))

observeSignedBackupGenesis
  :: Text.Text -> AwsAdminProvisionerClient IO -> ExceptT String IO AwsAdminPermitIntent
observeSignedBackupGenesis cluster client = do
  let operation = backupGenesisOperation cluster
  genesis <-
    ExceptT
      ( first (("observe signed backup genesis: " ++) . show)
          <$> observeAwsAdminProvisioningMetadata client operation
      )
  let challenge = awsAdminObservedChallenge genesis
  intent <-
    except (first show (decodeAwsAdminPermitIntent (awsAdminChallengeCanonicalIntent challenge)))
  unless
    ( awsAdminChallengeOperationId challenge == operation
        && operatorMaterialOperationIdText (awsAdminPermitIntentOperationId intent) == operation
        && awsAdminPermitIntentAuthorityScope intent == cluster
    )
    (throwE "the backup genesis belongs to another Authority or operation")
  unless (isAwsAdminGenesisBackupKind (awsAdminPermitIntentKind intent)) $
    throwE "the recorded backup operation is not genesis"
  pure intent

-- The old genesis did not carry an account. Observe the exact bucket in
-- the verified account before binding that owner into the retirement intent.
-- The worker later validates the user ID against the bound historical key.
observeLegacyBackupClaim
  :: Credentials
  -> Text.Text
  -> Text.Text
  -> Text.Text
  -> CredentialIamParameters
  -> ExceptT String IO (Maybe Text.Text)
observeLegacyBackupClaim admin cluster account bucketName parameters = do
  owner <- except (first (const "the verified AWS account is invalid") (mkAwsAccountId account))
  bucket <- except (first (const "the signed backup bucket is invalid") (mkS3BucketName bucketName))
  prefix <- except (S3.mkS3VersionedPrefix owner bucket ("authority-backup-store/" <> cluster))
  handle <-
    except
      (first (const "the elevated AWS signing handle is invalid") (baseCredentialHandleFromSettings admin))
  observed <-
    ExceptT
      ( first (const "the exact legacy backup prefix or bucket owner is unobservable")
          <$> S3.observeS3VersionedPrefix handle httpSend prefix
      )
  when (observed == S3.S3VersionedBucketAbsent) $
    throwE "the original bucket owner cannot be established from an absent legacy bucket"
  program' <- except (first show (credentialIamParametersProgram parameters))
  let principal = credentialIamProgramPrincipal program'
      client = Iam.newIamClient handle httpSend
  user <-
    ExceptT
      ( first (const "the exact legacy backup IAM user is unobservable")
          <$> Iam.observeUser client principal
      )
  case user of
    Iam.IamUserAbsent -> pure Nothing
    Iam.IamUserPresent identity
      | Iam.createUserName identity == principal
      , Iam.createUserArn identity == "arn:aws:iam::" <> account <> ":user/" <> principal ->
          pure (Just (Iam.createUserId identity))
      | otherwise -> throwE "the legacy backup IAM user belongs to a different AWS identity"

currentMicros :: IO Natural
currentMicros = fromInteger . max 0 . floor . (* 1000000) <$> getPOSIXTime
