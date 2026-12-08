{-# LANGUAGE OverloadedStrings #-}

-- | The operator-facing flow behind @admin aws credentials reconcile@ and
-- @revoke@ for one selected kind scope.
--
-- Reconcile composes, in dependency order, what each step needs from the one
-- before it: the scope's registry, the runtime image published there (its
-- digest is the Job's image), the Target Secret Agent and Authority Backup
-- adapter runtimes, the Authority backup genesis (member zero of the
-- first-reconcile plan) and then the Lifecycle-provider credential through the
-- attested Credential Provisioner. Revoke runs the supported revocation of that
-- credential in the same Job path.
--
-- The invocation lineage that names the credential's operations is generated
-- once, held in a private file inside the scope's retained root, and reused, so
-- a revoke names exactly the operations a reconcile created.
module Prodbox.Control.AwsCredentialFlow
  ( reconcileLifecycleProviderCredential
  , reconcileLifecycleProviderCredentialWithFault
  , revokeLifecycleProviderCredential
  , exerciseLifecycleProviderCredential
  , observeScopedProviderPrivileges
  , observeScopedProviderPolicies
  , inspectScopedStorageQuota
  , requestScopedStorageQuota
  , runScopeStorageCanary
  , admitScopeStorageCanaryTestInterruption
  , planScopeStorageCanaryRecovery
  , applyScopeStorageCanaryRecovery
  , deleteScopeAwsResources
  , pendingScopeStorageCanaryDeletion
  , lineageFilePath
  , readScopeCredentialLineage
  , parseLineageFile
  , renderLineageFile
  ) where

import Codec.Serialise (serialise)
import Control.Exception (IOException, try)
import Control.Monad (unless, void, when, (>=>))
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (Value)
import Data.Bifunctor (first)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Char (digitToInt, isHexDigit, toLower)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8)
import Numeric (showHex)
import Numeric.Natural (Natural)
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentialsFrom)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapRootGeneration
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , scopeEnvironment
  , scopeKindName
  , scopeRoot
  )
import Prodbox.Control.AuthorityDeploy (deployPublishedAuthority)
import Prodbox.Control.BrokerDeploy (ensureHostRuntimeImage, runtimeImageTag, runtimeRepository)
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshot)
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.ManagementRestore (managementRestoreIdle)
import Prodbox.Control.PlatformCatalog (PlatformComponent (PlatformRegistry))
import Prodbox.Control.PlatformHelm (helmUninstall, helmUpgradeInstall)
import Prodbox.Control.PlatformReconcile
  ( PlatformReconcileFailure (..)
  , ReconcileContext (ctxRegistryHostPort)
  , reconcileSelection
  , withScopedPlatformContext
  )
import Prodbox.Control.PlatformSelection (renderSelectionError)
import Prodbox.Control.ProviderIamVerifier
  ( ProviderIamState
  , observeProviderIam
  , providerIamClean
  , renderProviderIamState
  , withVerifiedProviderIamProgram
  )
import Prodbox.Control.ProviderPrivilegeCheck
  ( PrivilegeResult
  , observeProviderPolicies
  , observeProviderPrivileges
  )
import Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage (..)
  , observeRecordedRuntimeImage
  , publishRuntimeImage
  , recordPublishedRuntimeImage
  , resolvePublishedRuntimeImage
  )
import Prodbox.Control.ScopeAuthorityBackupRetirement (retireScopedAuthorityBackup)
import Prodbox.Control.ScopeAuthorityGenesis (establishAuthorityBackup)
import Prodbox.Control.ScopeCredentialProvisioning
  ( ScopeProviderInstallFault
  , observeLifecycleProviderTarget
  , observeScopeCompletedLifecycleProviderInstall
  , observeScopeLifecycleProviderInstall
  , provisionLifecycleProvider
  , provisionLifecycleProviderWithFault
  )
import Prodbox.Control.ScopeStorageQuota (inspectScopeStorageQuota, runScopeStorageQuotaRequest)
import Prodbox.Control.ScopeVaultTransport
  ( renderScopeVaultTransportError
  , scopeVaultAddress
  , scopeVaultKubectlEnvironment
  , withScopeVault
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..), run, runWithEnvironment)
import Prodbox.Control.TargetAgentDeploy (deployPublishedTargetAgent)
import Prodbox.ControlPlane.AdminActionClient (adminActionClient)
import Prodbox.ControlPlane.AuthorityControlClient
  ( observeBackupRetirementWithTransport
  , observeStorageCanaryWithTransport
  )
import Prodbox.ControlPlane.AuthorityProviderEndpoint (admitAuthorityProviderIntentOwnedBy)
import Prodbox.ControlPlane.AwsAdminProvisionerClient
  ( observeAwsAdminFirstReconcile
  , observeAwsAdminProviderCredentialRecoveryView
  )
import Prodbox.ControlPlane.AwsAdminProvisionerEndpoint
  ( AwsAdminFirstReconcileProjection (awsAdminFirstReconcileClass, awsAdminFirstReconcileMemberIndex)
  )
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , LifecycleAuthorityAuthentication
  , renderLifecycleAuthorityAuthenticationError
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  )
import Prodbox.ControlPlane.ProviderCaller
  ( dispatchAuthenticatedProviderIntentAt
  , freshProviderSubmissionKey
  , renderProviderCallerError
  )
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage, valuesForProviderWorkerOnKind)
import Prodbox.Lifecycle.AdmissionLedgerProjection (ledgerOperationName)
import Prodbox.Lifecycle.Authority.Admission
  ( ProviderOperationCleanupOwner (ProviderOperationUnownedByCleanupRun)
  , StorageCanaryJournal (..)
  )
import Prodbox.Lifecycle.Authority.ClientRegistry (clientSubmissionKeyText, mkClientSubmissionKey)
import Prodbox.Lifecycle.Authority.ProviderAdmissionEpoch
  ( ProviderCredentialRecoveryView (ProviderCredentialRecoveryIdle, ProviderCredentialRecoveryRetired)
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( AwsAdminPermitIntent
  , CredentialIamParameters
  , awsAdminPermitIntentGeneration
  , awsAdminPermitIntentIamParameters
  , credentialIamParametersProviderAccount
  , credentialIamParametersProviderIdentity
  , credentialIamParametersRegion
  )
import Prodbox.Lifecycle.CredentialProvisioner.HarnessCredential
  ( HarnessCredentialLineage
  , HarnessCredentialSlot (HarnessCredentialInstall, HarnessCredentialRevoke)
  , harnessCredentialConfirmationGeneration
  , mkHarnessCredentialLineage
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial
  ( AwsCredentialClass (LifecycleProviderCredential)
  )
import Prodbox.Lifecycle.DnsRecord (mkAwsAccountId)
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( ProviderIntent (ObserveProviderReadiness, StorageCanaryIntent)
  , ProviderReadinessProbe (ProviderReadinessDeniedIamRead)
  )
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Lifecycle.TargetCommitIntent (credentialGenerationValue)
import Prodbox.Settings (Credentials)
import Prodbox.Settings.Coordinate (mkAwsRegion)
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)
import System.Directory (createDirectoryIfMissing, doesFileExist)
import System.FilePath ((</>))
import System.IO
  ( IOMode (ReadMode)
  , hGetLine
  , hIsEOF
  , hIsTerminalDevice
  , stdin
  , withBinaryFile
  , withFile
  )
import System.Posix.Files (setFileCreationMask, setFileMode)

-- | Where the scope keeps its credential lineage: private, inside the retained
-- root, never in a repository file.
lineageFilePath :: BootstrapProjection -> FilePath
lineageFilePath projection =
  scopeRoot (bootstrapScope projection) </> "credentials" </> "lifecycle-provider-lineage"

renderLineageFile :: String -> ByteString.ByteString -> String
renderLineageFile suite nonce = suite ++ "\n" ++ concatMap hexByte (ByteString.unpack nonce) ++ "\n"
 where
  hexByte byte = let digits = showHex byte "" in if length digits == 1 then '0' : digits else digits

-- | A lineage file is exactly a suite line and a 64-hex-digit nonce line.
parseLineageFile :: String -> Either String (String, ByteString.ByteString)
parseLineageFile raw = case lines raw of
  [suite, nonceHex]
    | not (null suite)
    , length nonceHex == 64
    , all isHexDigit nonceHex ->
        Right (suite, ByteString.pack (pairs (map toLower nonceHex)))
  _ -> Left "the credential lineage file is not a suite line and a 64-digit hexadecimal nonce"
 where
  pairs (a : b : rest) = fromIntegral (digitToInt a * 16 + digitToInt b) : pairs rest
  pairs _ = []

-- | Read the scope's lineage, creating it (private, once) when asked to.
loadLineage
  :: Bool -> BootstrapProjection -> IO (Either String HarnessCredentialLineage)
loadLineage createIfAbsent projection = do
  let path = lineageFilePath projection
  present <- doesFileExist path
  if present
    then readExisting path
    else
      if createIfAbsent
        then create path
        else pure (Left "no credential lineage exists for this scope; nothing was reconciled")
 where
  suiteName = "admin-aws-credentials/" ++ scopeKindName (bootstrapScope projection)
  readExisting path = do
    raw <- readLineage path
    pure $ do
      contents <- raw
      (suite, nonce) <- parseLineageFile contents
      unless (suite == suiteName) (Left "the credential lineage belongs to a different deployment")
      either (Left . show) Right (mkHarnessCredentialLineage (Text.pack suite) nonce)
  readLineage path = do
    read' <- try (withFile path ReadMode readAll) :: IO (Either IOException String)
    pure (either (const (Left "the credential lineage file could not be read")) Right read')
  readAll handle = do
    eof <- hIsEOF handle
    if eof then pure "" else (\l rest -> l ++ "\n" ++ rest) <$> hGetLine handle <*> readAll handle
  create path = do
    nonce <- withBinaryFile "/dev/urandom" ReadMode (`ByteString.hGet` 32)
    createDirectoryIfMissing True (scopeRoot (bootstrapScope projection) </> "credentials")
    previous <- setFileCreationMask 0o077
    written <- try (writeFile path (renderLineageFile suiteName nonce)) :: IO (Either IOException ())
    _ <- setFileCreationMask previous
    case written of
      Left _ -> pure (Left "the credential lineage file could not be written")
      Right () -> setFileMode path 0o600 >> readExisting path

readScopeCredentialLineage :: BootstrapProjection -> IO (Either String HarnessCredentialLineage)
readScopeCredentialLineage = loadLineage False

-- | Bring up everything the Provisioner needs on the scope and install the
-- credential. Each step's outcome is reported.
reconcileLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
reconcileLifecycleProviderCredential = reconcileLifecycleProviderCredentialWithFault Nothing

reconcileLifecycleProviderCredentialWithFault
  :: Maybe ScopeProviderInstallFault
  -> BootstrapProjection
  -> FilePath
  -> IO (Either String [ServiceStep])
reconcileLifecycleProviderCredentialWithFault (Just _) projection _
  | scopeEnvironment (bootstrapScope projection) /= Test =
      pure (Left "The Provider interruption scenario requires a selected disposable test scope.")
reconcileLifecycleProviderCredentialWithFault fault projection repoRoot = do
  inputs <- loadScopeAwsInputs repoRoot
  case inputs of
    Left refusal -> pure (Left refusal)
    Right (fixture, admin) -> withCredentialScopeLease projection $ \stable -> do
      let bucket = Text.strip (pulumi_state_backend_bucket_name fixture)
      ExceptT (requireCurrentCredentialScope stable)
      (steps, image) <- ExceptT (prepareScope projection repoRoot stable)
      ExceptT (requireCurrentCredentialScope stable)
      (adapter, genesis) <-
        ExceptT
          ( first ("authority backup genesis: " ++)
              <$> establishAuthorityBackup projection repoRoot image bucket admin
          )
      lineage <- ExceptT (loadLineage True projection)
      ExceptT (requireCurrentCredentialScope stable)
      (confirmation, _) <-
        ExceptT
          ( first ("Lifecycle-provider install: " ++)
              <$> provisionLifecycleProviderWithFault
                fault
                projection
                repoRoot
                image
                lineage
                HarnessCredentialInstall
                admin
                (ses_capture_bucket fixture)
          )
      pure
        ( steps
            ++ adapter
            ++ [ ServiceStep "authority-backup-genesis" True (show genesis)
               , ServiceStep
                   "lifecycle-provider-credential"
                   True
                   ( "installed and read back from the Target at generation "
                       ++ show (harnessCredentialConfirmationGeneration confirmation)
                   )
               ]
        )

-- | Revoke the credential this scope's lineage installed.
revokeLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
revokeLifecycleProviderCredential projection repoRoot = do
  inputs <- loadScopeAwsInputs repoRoot
  either (pure . Left) (revokeWithInputs projection repoRoot) inputs

-- | Exercise only the two fixed read probes through the selected Authority.
-- The generated credential is read by the fenced Worker from Vault.
exerciseLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
exerciseLifecycleProviderCredential projection repoRoot = withCredentialScopeLease projection $ \stable -> do
  lineage <- ExceptT (loadLineage False projection)
  observed <- ExceptT (observeLifecycleProviderTarget projection repoRoot)
  install <-
    ExceptT (observeScopeCompletedLifecycleProviderInstall projection repoRoot lineage observed)
  iamIdentity <-
    except
      ( maybe
          (Left "the recorded Lifecycle-provider install names an unsupported IAM identity")
          Right
          (credentialIamParametersProviderIdentity (awsAdminPermitIntentIamParameters install))
      )
  (steps, image) <- ExceptT (recordedScopeImage projection)
  values <- except (valuesForProviderWorkerOnKind managementNamespace cluster iamIdentity image)
  ExceptT (requireCurrentCredentialScope stable)
  let submissionKey =
        "provider-credential-exercise/"
          <> Text.pack (show (credentialGenerationValue (awsAdminPermitIntentGeneration install)))
  ExceptT (requireCurrentCredentialScope stable)
  (operation, evidence) <-
    ExceptT (flatten <$> withScopeVault projection (inScope submissionKey values stable))
  pure
    ( steps
        ++ [ ServiceStep "provider-worker" True "the scoped Worker reached readiness"
           , ServiceStep
               "provider-credential-exercise"
               True
               (show operation ++ " " ++ Text.unpack evidence)
           ]
    )
 where
  scope = bootstrapScope projection
  cluster = Text.pack (scopeKindName scope)
  inScope submissionKey values stable sv = do
    let environment = scopeVaultKubectlEnvironment sv
    authenticated <-
      withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        cluster
        (scopeVaultAddress sv)
        environment
        ( \authentication -> runExceptT $ do
            requireProviderDeploymentAllowed environment authentication
            ExceptT (requireCurrentCredentialScope stable)
            deployScopeProviderWorker projection repoRoot values
            ExceptT (requireCurrentCredentialScope stable)
            ExceptT $
              first renderProviderCallerError
                <$> dispatchAuthenticatedProviderIntentAt
                  environment
                  authentication
                  submissionKey
                  (ObserveProviderReadiness ProviderReadinessDeniedIamRead)
        )
    pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)
  flatten = either (Left . renderScopeVaultTransportError) id

requireProviderDeploymentAllowed
  :: [(String, String)] -> LifecycleAuthorityAuthentication -> ExceptT String IO ()
requireProviderDeploymentAllowed environment authentication = do
  retirement <-
    ExceptT $
      fmap (first renderLifecycleAuthorityAuthenticationError >=> first show) $
        withLifecycleAuthorityAuthenticatedTransportAt
          environment
          authentication
          observeBackupRetirementWithTransport
  unless (retirement == Nothing) $
    throwE "the selected Authority has fenced local Provider Worker deployment for deletion"

deployScopeProviderWorker :: BootstrapProjection -> FilePath -> Value -> ExceptT String IO ()
deployScopeProviderWorker projection repoRoot values = do
  _ <- ExceptT $
    withProviderWorkerKubeconfig projection $ \kubeconfig ->
      helmUpgradeInstall
        (scopeRoot (bootstrapScope projection) </> "helm-home")
        kubeconfig
        "provider-worker"
        "provider-worker"
        (repoRoot </> "charts" </> "provider-worker")
        values
        180
  pure ()

observeScopedProviderPrivileges
  :: BootstrapProjection -> FilePath -> IO (Either String [PrivilegeResult])
observeScopedProviderPrivileges projection repoRoot = withCredentialScopeLease projection $ \stable -> do
  lineage <- ExceptT (loadLineage False projection)
  install <- requireScopeProviderInstall projection repoRoot lineage
  (_, admin) <- ExceptT (loadScopeAwsInputs repoRoot)
  ExceptT (requireCurrentCredentialScope stable)
  ExceptT (observeProviderPrivileges admin (awsAdminPermitIntentIamParameters install))

observeScopedProviderPolicies :: BootstrapProjection -> FilePath -> IO (Either String Value)
observeScopedProviderPolicies projection repoRoot = withCredentialScopeLease projection $ \stable -> do
  lineage <- ExceptT (loadLineage False projection)
  install <- requireScopeProviderInstall projection repoRoot lineage
  (_, admin) <- ExceptT (loadScopeAwsInputs repoRoot)
  ExceptT (requireCurrentCredentialScope stable)
  observed <- ExceptT (observeProviderPolicies admin (awsAdminPermitIntentIamParameters install))
  ExceptT (requireCurrentCredentialScope stable)
  pure observed

inspectScopedStorageQuota :: BootstrapProjection -> FilePath -> IO (Either String Value)
inspectScopedStorageQuota projection repoRoot = withCredentialScopeLease projection $ \stable -> do
  (install, admin) <- scopedQuotaCredentials projection repoRoot stable
  observed <- ExceptT $
    withVerifiedProviderIamProgram admin (awsAdminPermitIntentIamParameters install) $ \_ account _ ->
      inspectScopeStorageQuota (Text.pack (scopeKindName (bootstrapScope projection))) account admin
  ExceptT (requireCurrentCredentialScope stable)
  pure observed

requestScopedStorageQuota :: BootstrapProjection -> FilePath -> Natural -> IO (Either String Value)
requestScopedStorageQuota projection repoRoot desired = withCredentialScopeLease projection $ \stable -> do
  (install, admin) <- scopedQuotaCredentials projection repoRoot stable
  account <- ExceptT $
    withVerifiedProviderIamProgram admin (awsAdminPermitIntentIamParameters install) $ \_ observed _ ->
      pure (Right observed)
  idle <- liftIO (managementRestoreIdle projection)
  unless idle (throwE "the retained management restore must settle before AWS quota work")
  void (ExceptT (refreshScopedProviderRuntime projection repoRoot stable))
  recorded <- ExceptT (observeRecordedRuntimeImage projection)
  published <- maybe (throwE "the scoped quota runner image is unconfirmed") pure recorded
  withStorageCanaryAuthority projection repoRoot $ \environment authentication -> do
    ExceptT (requireCurrentCredentialScope stable)
    outcome <- ExceptT $
      fmap (first renderLifecycleAuthorityAuthenticationError >=> id) $
        withLifecycleAuthorityAuthenticatedTransportAt environment authentication $ \transport ->
          runScopeStorageQuotaRequest
            (adminActionClient transport)
            environment
            repoRoot
            published
            (Text.pack (scopeKindName (bootstrapScope projection)))
            (bootstrapRootGeneration projection)
            account
            desired
            admin
    ExceptT (requireCurrentCredentialScope stable)
    pure outcome

scopedQuotaCredentials
  :: BootstrapProjection -> FilePath -> IO Bool -> ExceptT String IO (AwsAdminPermitIntent, Credentials)
scopedQuotaCredentials projection repoRoot stable = do
  lineage <- ExceptT (loadLineage False projection)
  install <- requireScopeProviderInstall projection repoRoot lineage
  (_, admin) <- ExceptT (loadScopeAwsInputs repoRoot)
  ExceptT (requireCurrentCredentialScope stable)
  pure (install, admin)

requireScopeProviderInstall
  :: BootstrapProjection
  -> FilePath
  -> HarnessCredentialLineage
  -> ExceptT String IO AwsAdminPermitIntent
requireScopeProviderInstall projection repoRoot lineage = do
  observed <- ExceptT (observeScopeLifecycleProviderInstall projection repoRoot lineage)
  maybe (throwE "the selected Authority has no recorded Lifecycle-provider install") pure observed

runScopeStorageCanary
  :: BootstrapProjection -> FilePath -> Canary.StorageCanaryAction -> IO (Either String Text)
runScopeStorageCanary projection repoRoot action = withCredentialScopeLease projection $ \stable -> do
  idle <- liftIO (managementRestoreIdle projection)
  unless idle (throwE "the retained management restore must settle before storage-canary work")
  when (action == Canary.CanaryReconcile) $
    void (ExceptT (refreshScopedProviderRuntime projection repoRoot stable))
  storageCanaryUnderLease projection repoRoot stable action ExecuteCanary Nothing

data CanaryDispatchMode = ExecuteCanary | AdmitCanaryOnly
  deriving (Eq)

-- | The qualified test stops before the first Worker effect by using the
-- Authority's existing admit-only lane for the exact recoverable operation.
admitScopeStorageCanaryTestInterruption
  :: BootstrapProjection -> FilePath -> IO (Either String Text)
admitScopeStorageCanaryTestInterruption projection repoRoot
  | scopeEnvironment (bootstrapScope projection) /= Test =
      pure (Left "the storage-canary interruption requires a disposable test deployment")
  | otherwise = withCredentialScopeLease projection $ \stable -> do
      idle <- liftIO (managementRestoreIdle projection)
      unless idle (throwE "the retained management restore must settle before storage-canary work")
      storageCanaryUnderLease
        projection
        repoRoot
        stable
        Canary.CanaryReconcileLostCreateReply
        AdmitCanaryOnly
        Nothing

planScopeStorageCanaryRecovery
  :: BootstrapProjection -> FilePath -> IO (Either String Text)
planScopeStorageCanaryRecovery projection repoRoot =
  withCredentialScopeLease projection $ \stable ->
    withStorageCanaryAuthority projection repoRoot $ \environment authentication -> do
      ExceptT (requireCurrentCredentialScope stable)
      journal <- readStorageCanaryJournal environment authentication
      case journal of
        Just pending@(StorageCanaryPending scope action _ operation) -> do
          requireCanaryScope projection scope
          pure $
            Text.unlines
              [ "scope " <> Canary.storageCanaryScopeWire scope
              , "action " <> Canary.storageCanaryActionText action
              , "operation " <> Text.pack (show operation)
              , "plan-digest " <> canaryRecoveryDigest pending
              ]
        _ -> throwE "there is no pending storage-canary operation to recover"

applyScopeStorageCanaryRecovery
  :: BootstrapProjection -> FilePath -> Text -> IO (Either String Text)
applyScopeStorageCanaryRecovery projection repoRoot digest =
  withCredentialScopeLease projection $ \stable -> do
    idle <- liftIO (managementRestoreIdle projection)
    unless idle (throwE "the retained management restore must settle before storage-canary work")
    action <- withStorageCanaryAuthority projection repoRoot $ \environment authentication -> do
      ExceptT (requireCurrentCredentialScope stable)
      journal <- readStorageCanaryJournal environment authentication
      verifyCanaryRecoveryPlan projection digest journal
    void (ExceptT (refreshScopedProviderRuntime projection repoRoot stable))
    storageCanaryUnderLease projection repoRoot stable action ExecuteCanary (Just digest)

canaryRecoveryDigest :: StorageCanaryJournal -> Text
canaryRecoveryDigest journal =
  decodeUtf8 $
    hexSha256 ("prodbox:storage-canary-recovery:v1\NUL" <> LazyByteString.toStrict (serialise journal))

verifyCanaryRecoveryPlan
  :: BootstrapProjection
  -> Text
  -> Maybe StorageCanaryJournal
  -> ExceptT String IO Canary.StorageCanaryAction
verifyCanaryRecoveryPlan projection digest journal = case journal of
  Just pending@(StorageCanaryPending scope action _ _)
    | canaryRecoveryDigest pending == digest -> do
        requireCanaryScope projection scope
        pure action
  _ -> throwE "the storage-canary recovery plan is stale or belongs to another scope; read a new plan"

requireCanaryScope :: BootstrapProjection -> Canary.StorageCanaryScope -> ExceptT String IO ()
requireCanaryScope projection recorded = do
  rebuilt <-
    except $
      first show $
        Canary.storageCanaryScope
          (bootstrapScope projection)
          (Text.unpack (bootstrapRootGeneration projection))
          (Canary.canaryAccount recorded)
          (Canary.canaryRegion recorded)
  unless
    (rebuilt == recorded)
    (throwE "the recorded storage-canary belongs to another deployment generation")

storageCanaryUnderLease
  :: BootstrapProjection
  -> FilePath
  -> IO Bool
  -> Canary.StorageCanaryAction
  -> CanaryDispatchMode
  -> Maybe Text
  -> ExceptT String IO Text
storageCanaryUnderLease projection repoRoot stable action mode confirmedDigest =
  withStorageCanaryAuthority projection repoRoot execute
 where
  deployment = bootstrapScope projection
  generation = Text.unpack (bootstrapRootGeneration projection)

  execute environment authentication = do
    ExceptT (requireCurrentCredentialScope stable)
    journal <- readStorageCanaryJournal environment authentication
    case confirmedDigest of
      Nothing -> pure ()
      Just digest -> do
        current <- verifyCanaryRecoveryPlan projection digest journal
        unless (current == action) (throwE "the storage-canary recovery action changed")
    case (action, journal) of
      (Canary.CanaryStatus, Nothing) -> pure "The retained Authority has never admitted this storage-canary."
      (Canary.CanaryDelete, Nothing) -> pure "The retained Authority has never admitted this storage-canary."
      (Canary.CanaryStatus, Just (StorageCanaryPending scope pending _ operation)) -> do
        requireCanaryScope projection scope
        pure
          ( "Storage-canary "
              <> Canary.storageCanaryActionText pending
              <> " is pending at "
              <> Text.pack (show operation)
          )
      (wanted, Just (StorageCanaryAbsent scope _))
        | wanted == Canary.CanaryStatus || wanted == Canary.CanaryDelete -> do
            requireCanaryScope projection scope
            pure Canary.storageCanaryAbsentEvidence
      _ -> do
        lineage <- ExceptT (loadLineage False projection)
        install <- requireScopeProviderInstall projection repoRoot lineage
        let parameters = awsAdminPermitIntentIamParameters install
        accountText <-
          maybe (throwE "the scoped Provider install has no AWS account") pure $
            credentialIamParametersProviderAccount parameters
        account <- except (first show (mkAwsAccountId accountText))
        region <- except (first show (mkAwsRegion (credentialIamParametersRegion parameters)))
        scope <- except (first show (Canary.storageCanaryScope deployment generation account region))
        submission <- case journal of
          Just (StorageCanaryPending previous pending key _)
            | previous == scope && pending == action -> pure (clientSubmissionKeyText key)
            | otherwise ->
                throwE "resume the retained storage-canary operation under its original scope and action"
          Just (StorageCanaryPresent previous _) -> freshSubmission scope previous
          Just (StorageCanaryAbsent previous _) -> freshSubmission scope previous
          Nothing -> freshSubmission scope scope
        when (action /= Canary.CanaryStatus && mode == ExecuteCanary) $ do
          requireProviderDeploymentAllowed environment authentication
          iamIdentity <-
            maybe (throwE "the recorded Provider install has no scoped IAM identity") pure $
              credentialIamParametersProviderIdentity parameters
          (_, image) <- ExceptT (recordedScopeImage projection)
          values <-
            except
              ( valuesForProviderWorkerOnKind
                  managementNamespace
                  (Canary.canaryAuthorityScope scope)
                  iamIdentity
                  image
              )
          ExceptT (requireCurrentCredentialScope stable)
          deployScopeProviderWorker projection repoRoot values
        ExceptT (requireCurrentCredentialScope stable)
        case mode of
          AdmitCanaryOnly -> do
            key <- except (first show (mkClientSubmissionKey submission))
            operation <- ExceptT $
              fmap (first renderLifecycleAuthorityAuthenticationError >=> first show) $
                withLifecycleAuthorityAuthenticatedTransportAt environment authentication $ \transport ->
                  admitAuthorityProviderIntentOwnedBy
                    transport
                    key
                    (StorageCanaryIntent action scope)
                    ProviderOperationUnownedByCleanupRun
            ExceptT (requireCurrentCredentialScope stable)
            confirmed <- readStorageCanaryJournal environment authentication
            unless
              (confirmed == Just (StorageCanaryPending scope action key operation))
              (throwE "the Authority did not retain the storage-canary before the interruption")
            pure (Text.pack (show operation))
          ExecuteCanary -> do
            (operation, evidence) <-
              ExceptT $
                first renderProviderCallerError
                  <$> dispatchAuthenticatedProviderIntentAt
                    environment
                    authentication
                    submission
                    (StorageCanaryIntent action scope)
            ExceptT (requireCurrentCredentialScope stable)
            when (action /= Canary.CanaryStatus) $ do
              confirmed <- readStorageCanaryJournal environment authentication
              let expected
                    | Canary.storageCanaryMutationLeavesBucket action = StorageCanaryPresent scope operation
                    | otherwise = StorageCanaryAbsent scope operation
              unless
                (confirmed == Just expected)
                (throwE "the Authority has not confirmed the storage-canary operation")
            pure evidence

  freshSubmission current previous = do
    unless
      (current == previous)
      (throwE "the storage-canary scope differs from its retained Authority binding")
    liftIO (freshProviderSubmissionKey ("storage-canary-" <> Canary.storageCanaryActionText action))

withStorageCanaryAuthority
  :: BootstrapProjection
  -> FilePath
  -> ([(String, String)] -> LifecycleAuthorityAuthentication -> ExceptT String IO result)
  -> ExceptT String IO result
withStorageCanaryAuthority projection repoRoot action = ExceptT $ do
  forwarded <- withScopeVault projection $ \sv -> do
    let environment = scopeVaultKubectlEnvironment sv
    authenticated <-
      withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        (Text.pack (scopeKindName (bootstrapScope projection)))
        (scopeVaultAddress sv)
        environment
        (\authentication -> runExceptT (action environment authentication))
    pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)
  pure (first renderScopeVaultTransportError forwarded >>= id)

readStorageCanaryJournal
  :: [(String, String)]
  -> LifecycleAuthorityAuthentication
  -> ExceptT String IO (Maybe StorageCanaryJournal)
readStorageCanaryJournal environment authentication =
  ExceptT $
    fmap (first renderLifecycleAuthorityAuthenticationError >=> first show) $
      withLifecycleAuthorityAuthenticatedTransportAt
        environment
        authentication
        observeStorageCanaryWithTransport

-- | Authorize ordinary retry only when the pending public history names the
-- sole exact retained canary delete. The worker still re-observes S3 and the
-- Authority independently settles the original operation.
pendingScopeStorageCanaryDeletion
  :: BootstrapProjection -> FilePath -> [Text] -> IO (Either String Bool)
pendingScopeStorageCanaryDeletion projection repoRoot operations =
  withCredentialScopeLease projection $ \stable ->
    withStorageCanaryAuthority projection repoRoot $ \environment authentication -> do
      ExceptT (requireCurrentCredentialScope stable)
      journal <- readStorageCanaryJournal environment authentication
      case journal of
        Just (StorageCanaryPending scope Canary.CanaryDelete _ operation) -> do
          requireCanaryScope projection scope
          pure (operations == [ledgerOperationName operation])
        _ -> pure False

revokeWithInputs
  :: BootstrapProjection
  -> FilePath
  -> (TestSecrets, Credentials)
  -> IO (Either String [ServiceStep])
revokeWithInputs projection repoRoot inputs = withCredentialScopeLease projection $ \stable -> do
  (steps, image) <- ExceptT (refreshScopedProviderRuntime projection repoRoot stable)
  journal <- withStorageCanaryAuthority projection repoRoot readStorageCanaryJournal
  case journal of
    Nothing -> pure ()
    Just StorageCanaryAbsent {} -> pure ()
    _ -> throwE "retire the scoped storage-canary before revoking its Provider credential"
  retired <- revokeAtImage projection repoRoot inputs stable image
  pure (steps ++ retired)

revokeAtImage
  :: BootstrapProjection
  -> FilePath
  -> (TestSecrets, Credentials)
  -> IO Bool
  -> ResolvedCustomImage
  -> ExceptT String IO [ServiceStep]
revokeAtImage projection repoRoot (fixture, admin) stable image = do
  lineage <- ExceptT (loadLineage False projection)
  ExceptT (requireCurrentCredentialScope stable)
  ExceptT (quiesceKindProviderWorker projection)
  ExceptT (requireCurrentCredentialScope stable)
  (confirmation, verifiedIam) <-
    ExceptT
      ( first ("Lifecycle-provider revoke: " ++)
          <$> provisionLifecycleProvider
            projection
            repoRoot
            image
            lineage
            HarnessCredentialRevoke
            admin
            (ses_capture_bucket fixture)
      )
  ExceptT (requireCurrentCredentialScope stable)
  observed <- verifyProviderIamRetirement admin verifiedIam
  pure (providerRetirementSteps (harnessCredentialConfirmationGeneration confirmation) observed)

-- A completed cleanup child can retire an interrupted install before the
-- first-reconcile cursor advances. Verify the retired family directly before
-- continuing the admitted backup retirement.
confirmAlreadyRetiredProvider
  :: BootstrapProjection
  -> FilePath
  -> Credentials
  -> IO Bool
  -> Natural
  -> ExceptT String IO [ServiceStep]
confirmAlreadyRetiredProvider projection repoRoot admin stable generation = do
  lineage <- ExceptT (loadLineage False projection)
  recorded <- ExceptT (observeScopeLifecycleProviderInstall projection repoRoot lineage)
  install <-
    maybe (throwE "the retired Provider credential needs its retained install identity") pure recorded
  ExceptT (requireCurrentCredentialScope stable)
  ExceptT (quiesceKindProviderWorker projection)
  target <- ExceptT (observeLifecycleProviderTarget projection repoRoot)
  unless
    (target == Nothing)
    (throwE "the retired Provider credential still has Target material")
  observed <- verifyProviderIamRetirement admin (awsAdminPermitIntentIamParameters install)
  ExceptT (requireCurrentCredentialScope stable)
  pure (providerRetirementSteps generation observed)

verifyProviderIamRetirement
  :: Credentials -> CredentialIamParameters -> ExceptT String IO ProviderIamState
verifyProviderIamRetirement admin parameters = do
  observed <-
    ExceptT $
      first ("independent verification of the retirement failed: " ++)
        <$> observeProviderIam admin parameters
  unless (providerIamClean observed) $
    throwE ("the credential is still present after revoke: " ++ renderProviderIamState observed)
  pure observed

providerRetirementSteps :: Natural -> ProviderIamState -> [ServiceStep]
providerRetirementSteps generation observed =
  [ ServiceStep "provider-worker-quiescence" True "the Worker Deployment and its Pods are absent"
  , ServiceStep
      "lifecycle-provider-credential"
      True
      ("revoked; the IAM principal and Target material are absent at generation " ++ show generation)
  , ServiceStep "independent-verification" True ("AWS reports " ++ renderProviderIamState observed)
  ]

withCredentialScopeLease
  :: BootstrapProjection -> (IO Bool -> ExceptT String IO a) -> IO (Either String a)
withCredentialScopeLease projection action = do
  held <- withKindLease projection (runExceptT . action)
  pure $ case held of
    Left failure -> Left ("the credential scope lease was refused: " ++ show failure)
    Right (KindLeaseCompleted result) -> result
    Right _ -> Left "the credential scope lease could not be confirmed on completion"

requireCurrentCredentialScope :: IO Bool -> IO (Either String ())
requireCurrentCredentialScope stable = do
  current <- stable
  pure (if current then Right () else Left "the selected credential scope changed")

withProviderWorkerKubeconfig
  :: BootstrapProjection -> (FilePath -> IO (Either String a)) -> IO (Either String a)
withProviderWorkerKubeconfig projection action = do
  snapshot <- withKindKubeconfigSnapshot projection action
  pure (first (("Provider Worker kubeconfig refused: " ++) . show) snapshot >>= id)

-- | Allow retirement only after removal of the release and a separate API
-- observation of the workload that could still use the credential.
quiesceKindProviderWorker :: BootstrapProjection -> IO (Either String ())
quiesceKindProviderWorker projection =
  withProviderWorkerKubeconfig projection $ \kubeconfig -> runExceptT $ do
    ExceptT (helmUninstall (root </> "helm-home") kubeconfig worker worker 120)
    let expectAbsent resource arguments = do
          observed <-
            runWithEnvironment
              [("HOME", "/nonexistent"), ("PATH", "/usr/bin:/bin")]
              30
              "/usr/bin/kubectl"
              ( ["--kubeconfig", kubeconfig, "--request-timeout=20s", "--namespace", worker, "get"]
                  ++ arguments
                  ++ ["--output=name"]
              )
              ByteString.empty
          pure $ case observed of
            Right (0, out, _) | null (words out) -> Right ()
            Right (0, _, _) -> Left ("Provider Worker " ++ resource ++ " still present")
            _ -> Left ("Provider Worker " ++ resource ++ " unobservable")
    ExceptT (expectAbsent "Deployment" ["deployment", worker, "--ignore-not-found"])
    ExceptT
      ( expectAbsent
          "Pods"
          [ "pods"
          , "--selector=app.kubernetes.io/name=prodbox-provider-worker,app.kubernetes.io/instance=provider-worker"
          ]
      )
 where
  root = scopeRoot (bootstrapScope projection)
  worker = "provider-worker"

-- | Read the protected fixture once. Validate the elevated region against the
-- backend before local preparation, the first STS read or any worker admission.
loadScopeAwsInputs :: FilePath -> IO (Either String (TestSecrets, Credentials))
loadScopeAwsInputs repoRoot = runExceptT $ do
  fixture <-
    ExceptT
      ( maybe
          (Left "admin aws credentials needs a test-secrets.dhall fixture for the backend coordinates")
          id
          <$> loadTestSecrets repoRoot
      )
  backendRegion <-
    except $
      first (const "the AWS backup region is invalid") $
        mkAwsRegion (Text.strip (pulumi_state_backend_region fixture))
  interactive <- liftIO (hIsTerminalDevice stdin)
  let simulated =
        if interactive then Nothing else Just (aws_admin_for_test_simulation fixture)
  admin <-
    ExceptT
      (acquireAdminAwsCredentialsFrom (Just backendRegion) simulated)
  pure (fixture, admin)

-- | Publish the runtime and bind both standing roles to the same manifest
-- before requesting a credential permit from the retained Authority.
prepareScope
  :: BootstrapProjection
  -> FilePath
  -> IO Bool
  -> IO (Either String ([ServiceStep], ResolvedCustomImage))
prepareScope projection repoRoot stable =
  withScopedPlatformContext projection repoRoot stable $ \context -> do
    let scope = bootstrapScope projection
        socket = bootstrapRuntimeSocket projection
        docker seconds arguments = run seconds "/usr/bin/docker" (["--host", "unix://" ++ socket] ++ arguments)
        hostPort = ctxRegistryHostPort context
    registry <- reconcileSelection context [PlatformRegistry]
    case registry of
      Left (PlatformSelectionRefused failure) -> pure (Left ("registry: " ++ renderSelectionError failure))
      Left (PlatformComponentFailed _ failure) -> pure (Left ("registry: " ++ failure))
      Right () -> do
        local <- runtimeImageTag
        available <- ensureHostRuntimeImage socket (scopeRoot scope) local
        published <- case available of
          Left failure -> pure (Left failure)
          Right () ->
            publishRuntimeImage
              docker
              hostPort
              local
              (drop (length runtimeRepository + 1) local)
        case published of
          Left failure -> pure (Left ("runtime image: " ++ failure))
          Right image -> runExceptT $ do
            resolved <- except (resolvePublishedRuntimeImage image)
            ExceptT (requireCurrentCredentialScope stable)
            authority <- liftIO (deployPublishedAuthority projection stable image)
            requireReady authority
            ExceptT (requireCurrentCredentialScope stable)
            agent <- liftIO (deployPublishedTargetAgent projection image)
            requireReady agent
            ExceptT (requireCurrentCredentialScope stable)
            ExceptT (recordPublishedRuntimeImage projection image)
            pure
              ( [ ServiceStep "registry" True "reconciled with its governance"
                , ServiceStep
                    "runtime-image"
                    True
                    ("published; manifest " ++ publishedManifestDigest image ++ " read back from the registry")
                ]
                  ++ authority
                  ++ agent
              , resolved
              )
 where
  requireReady steps =
    unless (all serviceStepOk steps) $
      throwE
        ( unlines
            [serviceStepName step ++ ": " ++ serviceStepDetail step | step <- steps, not (serviceStepOk step)]
        )

-- | Admit deletion before quiescing either consumer. Both resource families
-- settle through exact retained Authority operations under the same scope lease.
deleteScopeAwsResources
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
deleteScopeAwsResources projection repoRoot = do
  inputs <- loadScopeAwsInputs repoRoot
  case inputs of
    Left failure -> pure (Left failure)
    Right selected@(_, admin) -> withCredentialScopeLease projection $ \stable -> do
      restoreIdle <- liftIO (managementRestoreIdle projection)
      unless restoreIdle $
        throwE "the retained management restore must settle before AWS retirement"
      (steps, image) <- ExceptT (refreshScopedProviderRuntime projection repoRoot stable)
      canary <-
        storageCanaryUnderLease projection repoRoot stable Canary.CanaryDelete ExecuteCanary Nothing
      cleanup <-
        ExceptT $
          retireScopedAuthorityBackup projection repoRoot image admin stable $ \client -> do
            recovery <- ExceptT (first show <$> observeAwsAdminProviderCredentialRecoveryView client)
            case recovery of
              ProviderCredentialRecoveryIdle -> do
                continuation <- ExceptT (first show <$> observeAwsAdminFirstReconcile client)
                case continuation of
                  Just planned
                    | awsAdminFirstReconcileMemberIndex planned == 1
                    , awsAdminFirstReconcileClass planned == LifecycleProviderCredential -> do
                        target <- ExceptT (observeLifecycleProviderTarget projection repoRoot)
                        unless (target == Nothing) $
                          throwE "the Lifecycle-provider Target needs its retained credential identity"
                        pure
                          [ ServiceStep
                              "lifecycle-provider-credential"
                              True
                              "the Authority's first Provider credential operation was never admitted"
                          ]
                  _ -> throwE "the selected Authority cannot establish a never-admitted Provider credential"
              ProviderCredentialRecoveryRetired generation _ ->
                confirmAlreadyRetiredProvider projection repoRoot admin stable generation
              _ -> revokeAtImage projection repoRoot selected stable image
      pure (steps ++ [ServiceStep "storage-canary" True (Text.unpack canary)] ++ cleanup)

refreshScopedProviderRuntime
  :: BootstrapProjection
  -> FilePath
  -> IO Bool
  -> IO (Either String ([ServiceStep], ResolvedCustomImage))
refreshScopedProviderRuntime projection repoRoot stable = runExceptT $ do
  local <- liftIO runtimeImageTag
  recorded <- ExceptT (observeRecordedRuntimeImage projection)
  if maybe False ((== drop (length runtimeRepository + 1) local) . publishedTag) recorded
    then ExceptT (recordedScopeImage projection)
    else ExceptT (prepareScope projection repoRoot stable)

-- | Reuse the recorded image after confirming the scope's registry still
-- serves that exact digest.
recordedScopeImage :: BootstrapProjection -> IO (Either String ([ServiceStep], ResolvedCustomImage))
recordedScopeImage projection = runExceptT $ do
  recorded <- ExceptT (observeRecordedRuntimeImage projection)
  image <-
    maybe
      (throwE "no runtime image was recorded for this scope; run `admin aws credentials reconcile` first")
      pure
      recorded
  resolved <- except (resolvePublishedRuntimeImage image)
  pure
    (
      [ ServiceStep
          "runtime-image"
          True
          ("the recorded image " ++ publishedManifestDigest image ++ " is still served by the scope's registry")
      ]
    , resolved
    )
