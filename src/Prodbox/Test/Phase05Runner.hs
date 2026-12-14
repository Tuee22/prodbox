{-# LANGUAGE OverloadedStrings #-}

-- | Real public storage-canary lifecycle qualification on one fresh test
-- deployment. The observer uses the elevated fixture only for signed reads.
module Prodbox.Test.Phase05Runner
  ( runPhase05Scenario
  , foreignCanaryInventoryDenied
  , retryUnansweredCanaryRead
  )
where

import Control.Concurrent (threadDelay)
import Control.Exception (IOException, bracket, mask, onException, try)
import Control.Monad (forM, unless, when)
import Data.Aeson (Value, decodeStrict')
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isAsciiLower)
import Data.List (isInfixOf, nub)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import GHC.Clock (getMonotonicTimeNSec)
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentialsFrom)
import Prodbox.Aws.CredentialHandle (BaseCredentialHandle, baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.S3 qualified as S3
import Prodbox.Aws.Native.S3Canary qualified as S3
import Prodbox.Aws.Native.S3Versions qualified as S3
import Prodbox.Aws.Native.Sts qualified as Sts
import Prodbox.Aws.Native.Wire
  ( AwsClientError (AwsServiceError, AwsTransportError)
  , AwsServiceFault (awsFaultHttpStatus)
  , httpSend
  )
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.CLI.Output (writeOutputLine)
import Prodbox.Config.BootstrapProjection
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , scopeEnvironment
  , scopeKindName
  , scopeRoot
  , withScopeRootDescriptor
  )
import Prodbox.Config.KindPlan (renderKindConfig)
import Prodbox.Control.AuthorityDeploy
  ( RetainedAuthorityJournal (RetainedAuthorityJournalBound)
  , authorityJournalDirectoryName
  , observeRetainedAuthorityJournal
  )
import Prodbox.Control.AwsCredentialFlow
  ( admitScopeStorageCanaryTestInterruption
  , readScopeCredentialLineage
  , runScopeStorageCanary
  )
import Prodbox.Control.KindIntent (observeKindOwnerFamilyIntent)
import Prodbox.Control.ProviderIamVerifier (observeProviderIam, providerIamClean)
import Prodbox.Control.ScopeCredentialProvisioning
  ( observeLifecycleProviderTarget
  , observeScopeLifecycleProviderInstall
  )
import Prodbox.Control.ScopeStorageQuota (inspectScopeStorageQuota)
import Prodbox.Control.TestRunCleanup (registerSettledTestRun)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( allAwsAdminWorkerTerminalCauses
  , renderAwsAdminWorkerTerminalCause
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( CredentialIamParameters
  , awsAdminPermitIntentIamParameters
  )
import Prodbox.Lifecycle.DnsRecord (mkAwsAccountId)
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Settings (Credentials)
import Prodbox.Settings.Coordinate (mkAwsRegion)
import Prodbox.Subprocess
  ( BoundedSubprocessLimits (..)
  , ProcessOutput (..)
  , Subprocess (..)
  , captureSubprocessWithInputBounded
  )
import Prodbox.Test.Phase01Runner
  ( digest
  , hex32
  , independentAbsence
  , independentClusterReady
  , independentHostData
  , publishScenario
  , readRandomBytes
  , scenarioReport
  )
import Prodbox.Test.Qualification.SourceManifest (captureSourceIdentity)
import Prodbox.Test.RunRegistration (settledRunOperation)
import Prodbox.Test.ScenarioEvidence
  ( ScenarioBinding (..)
  , ScenarioBudget (..)
  , ScenarioCleanup (..)
  , ScenarioPrimary (..)
  , ScenarioTiming (..)
  )
import Prodbox.Vault.Host
  ( TestSecrets (aws_admin_for_test_simulation, pulumi_state_backend_region)
  , loadTestSecrets
  )
import System.Directory (doesDirectoryExist, makeAbsolute, removeFile)
import System.Environment (getExecutablePath)
import System.Exit (ExitCode (..))
import System.FilePath (takeDirectory, (</>))
import System.IO.Error (isDoesNotExistError)
import System.Posix.Files (createLink, deviceID, fileID, getSymbolicLinkStatus, isRegularFile)
import System.Posix.IO qualified as Posix
import System.Posix.Types (Fd (Fd))
import System.Posix.User (getEffectiveUserID)

runPhase05Scenario :: FilePath -> IO ExitCode
runPhase05Scenario selected = do
  loaded <- readBootstrapProjection selected
  case loaded of
    Left failure -> refuse ("cannot read the selected config: " ++ show failure)
    Right projection
      | scopeEnvironment (bootstrapScope projection) /= Test -> refuse "select a test deployment"
      | otherwise -> do
          let root = scopeRoot (bootstrapScope projection)
          occupied <-
            or <$> traverse (doesDirectoryExist . (root </>)) ["authority", "authority-journal", "control"]
          if occupied
            then refuse "select a fresh test deployment without retained control or Authority state"
            else runFreshCanary selected projection
 where
  refuse message = writeOutputLine ("phase-05 scenario refused: " ++ message) >> pure (ExitFailure 2)

runFreshCanary :: FilePath -> BootstrapProjection -> IO ExitCode
runFreshCanary selected projection = do
  executable <- getExecutablePath
  absolute <- makeAbsolute selected
  operator <- getEffectiveUserID
  binary <- ByteString.readFile executable
  source <- captureSourceIdentity project []
  entropy <- readRandomBytes
  started <- getMonotonicTimeNSec
  case (source, entropy) of
    (Right identity, Right randomBytes) -> do
      let second = 1000000000
          budget =
            ScenarioBudget
              (started + 3000 * second)
              (started + 3900 * second)
              (1024 * 1048576)
              1200000000
              1000000
              0
          binding =
            ScenarioBinding
              5
              1
              scope
              generation
              (hex32 (randomBytes <> "run"))
              (hex32 (randomBytes <> "canary"))
              (hex32 "phase-05-boot")
              identity
              (digest (ByteString8.unpack (hexSha256 binary)))
              [ ("kind.tool", digest (maybe "" artifactDigest (bootstrapKindTool projection)))
              , ("node.archive", digest (maybe "" artifactDigest (bootstrapNodeArtifact projection)))
              ]
              (digest (show (renderKindConfig (bootstrapKindPlan projection))))
              ( digest
                  "phase-05: scoped policy and quota; admit before create; drop response after AWS effect; exact digest recovery; checkpoint and inventory faults; deliberate residue; ordinary delete and replay; retained control and cleanup"
              )
              budget
          password = ByteString8.pack (hex32 (randomBytes <> "broker") ++ "\n")
          environment =
            [ ("PATH", "/usr/bin:/bin")
            , ("HOME", "/nonexistent")
            , ("XDG_RUNTIME_DIR", "/run/user" </> show operator)
            ]
          public label input arguments = do
            result <-
              captureSubprocessWithInputBounded
                (BoundedSubprocessLimits (64 * 1024) (1024 * 1024) (256 * 1024) 1850000000)
                input
                (Subprocess executable (["--config", absolute] ++ arguments) (Just environment) (Just project))
            let outcome = either (const Nothing) Just result
            writeOutputLine ("phase-05 " ++ label ++ ": " ++ describeOutcome outcome)
            pure outcome
          run label = public label ByteString.empty
          storage arguments = ["admin", "aws", "stack", "storage-canary"] ++ arguments
          plan = run "storage-canary recovery plan" ["admin", "aws", "recovery", "plan", "storage-canary"]
          apply label digestValue =
            run
              label
              ["admin", "aws", "recovery", "apply", "storage-canary", "--plan-digest", digestValue, "--yes"]
      prepared <-
        forM
          [ ("config validate", ["config", "validate"], ByteString.empty)
          , ("control reconcile", ["control", "reconcile"], ByteString.empty)
          , ("control services", ["control", "services"], ByteString.empty)
          , ("broker init", ["control", "broker-init"], password)
          , ("broker unseal", ["control", "broker-unseal"], password)
          , ("broker baseline", ["control", "broker-baseline"], password)
          , ("Authority deploy", ["control", "authority-deploy"], ByteString.empty)
          , ("Provider credential reconcile", ["admin", "aws", "credentials", "reconcile"], ByteString.empty)
          ,
            ( "Provider credential exercise"
            , ["admin", "aws", "credentials", "privileges", "--exercise"]
            , ByteString.empty
            )
          ]
          (\(label, arguments, input) -> public label input arguments)
      installed <- readInstall projection project
      (policy, quotaCheck, quotaRequest, quotaStatus, initialQuota, finalQuota) <-
        if all ok prepared
          then do
            policy <- run "scoped Provider policy inspection" ["admin", "aws", "credentials", "policy"]
            baseline <- observeQuota projection project
            checked <- run "scoped S3 quota check" ["admin", "aws", "quotas", "check"]
            requested <- run "scoped S3 quota request" ["admin", "aws", "quotas", "request", "--desired", "1"]
            status <- run "scoped S3 quota status" ["admin", "aws", "quotas", "status"]
            current <- observeQuota projection project
            pure (policy, checked, requested, status, baseline, current)
          else pure (Nothing, Nothing, Nothing, Nothing, Nothing, Nothing)
      admitted <-
        if all ok prepared
          then admitScopeStorageCanaryTestInterruption projection project
          else pure (Left "setup failed")
      either
        (const (pure ()))
        (writeOutputLine . ("phase-05 retained canary operation " ++) . Text.unpack)
        admitted
      beforeEffect <- observeCanary projection project installed
      originalPlan <- if either (const False) (const True) admitted then plan else pure Nothing
      let originalDigest = planDigestFrom originalPlan
          invalidDigest original = (if take 1 original == "a" then "b" else "a") ++ drop 1 original
      wrong <- maybe (pure Nothing) (apply "wrong digest refusal" . invalidDigest) originalDigest
      interrupted <-
        maybe (pure Nothing) (apply "drop the AWS create response after its effect") originalDigest
      partial <- observePartialCanaryOwnership projection project
      pendingPlan <- if maybe False (const True) originalDigest then plan else pure Nothing
      let samePlan = originalDigest /= Nothing && planDigestFrom pendingPlan == originalDigest
      recovered <- maybe (pure Nothing) (apply "resume the original canary reconcile") originalDigest
      created <- if ok recovered then run "canary reconcile" (storage ["reconcile"]) else pure Nothing
      before <- observeCanary projection project installed
      writeOutputLine ("phase-05 independent active inventory: " ++ describeCloud before)
      stale <-
        if ok created
          then maybe (pure Nothing) (apply "stale digest refusal") originalDigest
          else pure Nothing
      checkpoint <-
        if ok created && positiveSamples before
          then temporarilyRemoveCanaryCheckpoint projection (hex32 (randomBytes <> "checkpoint")) $ do
            refused <- run "ordinary delete with missing admission projection" ["delete", "--yes"]
            stillOwned <- observeCanary projection project installed
            pure (refusedWith "resolve the journal through recovery first" refused, positiveSamples stillOwned)
          else pure Nothing
      residue <-
        if ok created && positiveSamples before
          then runScopeStorageCanary projection project Canary.CanaryRetainTestVersion
          else pure (Left "canary samples unavailable")
      residueInventory <- observeCanary projection project installed
      residueStatus <- case residue of
        Right _ -> run "canary status detects deliberate residue" (storage ["status"])
        Left _ -> pure Nothing
      deleted <- run "ordinary delete" ["delete", "--yes"]
      after <- observeCanary projection project installed
      writeOutputLine ("phase-05 independent retirement inventory: " ++ describeCloud after)
      vaultAfter <- observeLifecycleProviderTarget projection project
      replayed <- run "ordinary delete replay" ["delete", "--yes"]
      afterReplay <- observeCanary projection project installed
      writeOutputLine ("phase-05 independent replay inventory: " ++ describeCloud afterReplay)
      vaultAfterReplay <- observeLifecycleProviderTarget projection project
      healthy <- independentClusterReady (bootstrapRuntimeSocket projection) root cluster
      done <- getMonotonicTimeNSec
      removalOperation <- observeKindOwnerFamilyIntent projection
      control <- run "control delete" ["control", "delete", "--yes"]
      runtimeAbsent <- independentAbsence (bootstrapRuntimeSocket projection) cluster
      retained <- independentHostData root generation (bootstrapNodeArtifact projection)
      finished <- getMonotonicTimeNSec
      let adversePrimary =
            samePlan
              && refusedWith "plan is stale or belongs to another scope" wrong
              && refusedWith "create response was dropped after the AWS effect" interrupted
              && refusedWith "plan is stale or belongs to another scope" stale
              && residue == Right Canary.storageCanaryResidueEvidence
              && refusedWith "inventory differs from the expected samples" residueStatus
              && maybe False fst checkpoint
          adverseChecks =
            [ ("absent before create", maybe False observedBucketAbsent beforeEffect)
            , ("owned after lost reply", partial)
            , ("retained version present", maybe False observedTestResidue residueInventory)
            , ("foreign-owner inventory denied", maybe False observedInventoryDenied before)
            , ("samples intact with checkpoint missing", maybe False snd checkpoint)
            ]
          adverseIndependent = all snd adverseChecks
          quotaQualified =
            ok policy
              && mentions "RegisteredStorageCanaryBucket" policy
              && ok quotaCheck
              && mentions "L-DC2B2D3D" quotaCheck
              && ok quotaRequest
              && mentions "CURRENT_SATISFIED" quotaRequest
              && ok quotaStatus
              && mentions "L-DC2B2D3D" quotaStatus
          quotaIndependent =
            initialQuota /= Nothing
              && initialQuota == finalQuota
              && decodedJson quotaCheck == initialQuota
              && decodedJson quotaStatus == finalQuota
          noOpReplay =
            ok replayed
              && mentions "Nothing to delete. The retained Authority confirmed AWS retirement." replayed
          exactReplay =
            exactAbsence before afterReplay && providerRetired afterReplay && vaultAfterReplay == Right Nothing
          successful =
            all ok prepared
              && ok created
              && adversePrimary
              && adverseIndependent
              && quotaQualified
              && quotaIndependent
              && ok deleted
              && noOpReplay
          settled =
            exactReplay
              && ok control
              && runtimeAbsent
              && retained
          evidence =
            scenarioReport
              binding
              (ScenarioTiming started done finished)
              (if successful then PrimarySucceeded else PrimaryFailed)
              (if settled then CleanupConfirmed else CleanupUnobservable)
              [ "storage-canary.created-and-used"
              , "storage-canary.ordinary-delete-retires-exact-resources"
              , "storage-canary.credentials-retire-after-resources"
              , "storage-canary.delete-replay-keeps-management-ready"
              , "storage-canary.interruption-and-retained-version"
              , "storage-canary.scoped-policy-and-quota"
              ]
              [ ok created && mentions "two verified versions and one delete marker" created
              , ok deleted && mentions "storage-canary bucket absent" deleted
              , ok deleted && mentions "independent-verification: ok" deleted
              , noOpReplay
              , adversePrimary
              , quotaQualified
              ]
              [ positiveSamples before
              , positiveSamples before && exactAbsence before after
              , providerRetired after && vaultAfter == Right Nothing
              , healthy && exactAbsence after afterReplay && exactReplay
              , adverseIndependent
              , quotaIndependent
              ]
      writeOutputLine
        ( "phase-05 independent adverse observations: "
            ++ unwords [label ++ "=" ++ show confirmed | (label, confirmed) <- adverseChecks]
        )
      (message, qualified) <- publishScenario project evidence
      writeOutputLine message
      registered <- case settledRunOperation qualified removalOperation of
        Just operation -> registerSettledTestRun projection operation (scenarioRunId binding)
        Nothing -> pure False
      when (qualified && not registered) $
        writeOutputLine "The successful scenario did not register its exact test root for cleanup."
      pure (if qualified && registered then ExitSuccess else ExitFailure 1)
    _ ->
      writeOutputLine "phase-05 could not bind the source, test identity and operation"
        >> pure (ExitFailure 2)
 where
  scope = bootstrapScope projection
  root = scopeRoot scope
  project = takeDirectory (takeDirectory root)
  cluster = scopeKindName scope
  generation = Text.unpack (bootstrapRootGeneration projection)
  ok = maybe False ((== ExitSuccess) . processExitCode)
  mentions word = maybe False (isInfixOf word . (\output -> processStdout output ++ processStderr output))
  decodedJson result = result >>= decodeStrict' . encodeUtf8 . Text.pack . processStdout
  refusedWith detail result = maybe False ((/= ExitSuccess) . processExitCode) result && mentions detail result

planDigestFrom :: Maybe ProcessOutput -> Maybe String
planDigestFrom result = do
  output <- result
  case [digestValue | ["plan-digest", digestValue] <- map words (lines (processStdout output))] of
    [digestValue] | processExitCode output == ExitSuccess && length digestValue == 64 -> Just digestValue
    _ -> Nothing

-- | Temporarily remove only the derived admission projection from the current
-- test Authority. Keep its original inode available to restore it and leave
-- authoritative storage and commitment files untouched. If the Authority
-- replaced it during the observation, preserve both and refuse the fixture.
temporarilyRemoveCanaryCheckpoint
  :: BootstrapProjection -> String -> IO (Bool, Bool) -> IO (Maybe (Bool, Bool))
temporarilyRemoveCanaryCheckpoint projection nonce observe = do
  bound <- observeRetainedAuthorityJournal projection
  if bound /= RetainedAuthorityJournalBound || scopeEnvironment scope /= Test
    then pure Nothing
    else do
      result <- try $ withScopeRootDescriptor scope $ \root rootStable ->
        bracket
          (Posix.openFdAt (Just root) authorityJournalDirectoryName Posix.ReadOnly flags)
          Posix.closeFd
          $ \(Fd descriptor) ->
            mask $ \restore -> do
              let directory = "/proc/self/fd" </> show descriptor
                  live = directory </> "admission.json"
                  held = directory </> (".phase-05-projection-" ++ nonce)
              initial <- getSymbolicLinkStatus live
              stable <- rootStable
              unless
                (stable && isRegularFile initial)
                (ioError (userError "the admission projection identity is unconfirmed"))
              let sameIdentity status =
                    isRegularFile status && deviceID status == deviceID initial && fileID status == fileID initial
                  restoreProjection = do
                    present <- try (getSymbolicLinkStatus live)
                    case present of
                      Left err | isDoesNotExistError err -> createLink held live
                      Left err -> ioError err
                      Right status ->
                        unless (sameIdentity status) (ioError (userError "the Authority replaced its admission projection"))
                    returned <- getSymbolicLinkStatus live
                    retained <- getSymbolicLinkStatus held
                    unless
                      (sameIdentity returned && sameIdentity retained)
                      (ioError (userError "the admission projection identity changed"))
                    removeFile held
              createLink live held
              ( do
                  saved <- getSymbolicLinkStatus held
                  unless (sameIdentity saved) (ioError (userError "the saved projection is foreign"))
                  removeFile live
                  missing <- try (getSymbolicLinkStatus live)
                  case missing of
                    Left err | isDoesNotExistError err -> pure ()
                    _ -> ioError (userError "the admission projection is still observable")
                )
                `onException` restoreProjection
              outcome <- restore observe `onException` restoreProjection
              restoreProjection
              stillStable <- rootStable
              pure (if stillStable then Just outcome else Nothing)
      pure $ case result of
        Right (Right observation) -> observation
        Left (_ :: IOException) -> Nothing
        Right (Left _) -> Nothing
 where
  scope = bootstrapScope projection
  flags = Posix.defaultFileFlags {Posix.nofollow = True, Posix.cloexec = True, Posix.directory = True}

describeOutcome :: Maybe ProcessOutput -> String
describeOutcome Nothing = "subprocess outcome unavailable"
describeOutcome (Just output) =
  show (processExitCode output)
    ++ concatMap
      (", " ++)
      (filter (`isInfixOf` transcript) retainedCauses ++ credentialWorkerCauses transcript)
 where
  transcript = processStdout output ++ "\n" ++ processStderr output
  retainedCauses =
    [ "AccessDenied"
    , "BucketAlreadyOwnedByYou"
    , "ProviderCallerDispatchFailed"
    , "ProviderIntentExecutionSessionUnavailable"
    , "provider observation unavailable"
    , "provider read-back unavailable"
    , "Provider Worker refused"
    , "Authority refused the Provider dispatch"
    , "provider mutation not confirmed"
    , "AwsAdminCoordinatorPrepareFailed"
    , "AwsAdminCoordinatorAttestFailed"
    , "AwsAdminCoordinatorAuthorizeFailed"
    , "AwsAdminCoordinatorAttachFailed"
    , "AwsAdminCoordinatorReceiptRejected"
    , "AwsAdminCoordinatorCompleteFailed"
    , "AwsAdminCoordinatorAbsenceUnobservable"
    , "AwsAdminProvisionerClientRefused"
    , "state-transition-rejected"
    , "pod-heartbeat-stale"
    , "pod-attestation-rejected"
    , "AdminActionCoordinatorPrepareFailed"
    , "AdminActionCoordinatorIntentRejected"
    , "AdminActionCoordinatorCreateFailed"
    , "AdminActionCoordinatorObservationFailed"
    , "AdminActionCoordinatorWorkloadAbsent"
    , "AdminActionCoordinatorAttestationFailed"
    , "AdminActionCoordinatorAuthorizeFailed"
    , "AdminActionCoordinatorAttachFailed"
    , "AdminActionCoordinatorReceiptRejected"
    , "AdminActionCoordinatorCompleteFailed"
    , "AdminActionClientTransportFailed"
    , "AdminActionClientResponseInvalid"
    , "AdminActionClientRefused"
    , "AdminActionClientUnavailable"
    , "state-conflict"
    , "operation-coordinate-rejected"
    , "backup-readback-unavailable"
    , "Kubernetes refused the Admin Action Job create"
    , "the pending quota permit expired"
    , "the S3 quota could not be observed"
    , "the S3 quota request history could not be observed"
    , "AuthorityProviderStorageCanaryRefused"
    , "StorageCanaryForeignAuthority"
    , "StorageCanaryOperationPending"
    , "the retained management restore must settle"
    , "AWS returned an invalid storage-canary observation"
    , "the storage-canary AWS observation did not answer"
    , "caller identity:"
    , "bucket ownership:"
    , "bucket protection:"
    , "multipart inventory:"
    , "version inventory:"
    , "AWS refused the storage-canary request"
    , "the storage-canary version or multipart inventory differs"
    , "the selected Authority has fenced local Provider Worker deployment"
    , "plan is stale or belongs to another scope"
    , "create response was dropped after the AWS effect"
    , "the scoped Provider install has no AWS account"
    , "resolve the journal through recovery first"
    ]

-- The credential worker emits a bounded, closed diagnostic for its terminal
-- cause. Keep that cause without copying arbitrary subprocess output.
credentialWorkerCauses :: String -> [String]
credentialWorkerCauses transcript =
  nub
    [ Text.unpack cause
    | line <- Text.lines (Text.pack transcript)
    , prefix <- ["worker-terminal-line=", "AWS-admin credential worker refused: "]
    , Just rest <- [Text.stripPrefix prefix (snd (Text.breakOn prefix line))]
    , let cause = Text.takeWhile causeCharacter rest
    , cause `elem` terminalCauses
    ]
 where
  causeCharacter c = c == '/' || c == '-' || isAsciiLower c
  terminalCauses = map renderAwsAdminWorkerTerminalCause allAwsAdminWorkerTerminalCauses

readInstall :: BootstrapProjection -> FilePath -> IO (Maybe CredentialIamParameters)
readInstall projection project = do
  lineage <- readScopeCredentialLineage projection
  case lineage of
    Left _ -> pure Nothing
    Right seed -> do
      installed <- observeScopeLifecycleProviderInstall projection project seed
      pure (either (const Nothing) (fmap awsAdminPermitIntentIamParameters) installed)

data CloudObservation = CloudObservation
  { observedCloudScope :: !Canary.StorageCanaryScope
  , observedSamples :: !Bool
  , observedBucketAbsent :: !Bool
  , observedTestResidue :: !Bool
  , observedInventoryDenied :: !Bool
  , observedIamAbsent :: !Bool
  }

describeCloud :: Maybe CloudObservation -> String
describeCloud = maybe "unobservable" $ \observation ->
  "scope="
    ++ Text.unpack (Canary.storageCanaryScopeWire (observedCloudScope observation))
    ++ ", expected samples="
    ++ show (observedSamples observation)
    ++ ", bucket absent="
    ++ show (observedBucketAbsent observation)
    ++ ", Provider IAM absent="
    ++ show (observedIamAbsent observation)

positiveSamples :: Maybe CloudObservation -> Bool
positiveSamples = maybe False observedSamples

providerRetired :: Maybe CloudObservation -> Bool
providerRetired = maybe False observedIamAbsent

exactAbsence :: Maybe CloudObservation -> Maybe CloudObservation -> Bool
exactAbsence before after = case (before, after) of
  (Just prior, Just current) -> observedCloudScope prior == observedCloudScope current && observedBucketAbsent current
  _ -> False

observeCanary
  :: BootstrapProjection -> FilePath -> Maybe CredentialIamParameters -> IO (Maybe CloudObservation)
observeCanary projection project installed =
  withSignedCanaryScope projection project $ \credentials handle scope -> do
    inventory <- retryUnansweredCanaryRead (S3.observeCanaryInventory handle httpSend scope)
    (denied, samples, retainedTestVersion) <- case inventory of
      Right (S3.S3CanaryInventoryOwned versions) -> do
        -- This refusal must come from the version query with the mismatched
        -- owner. The correctly scoped ownership and inventory already answered.
        refusal <-
          retryUnansweredCanaryRead (S3.observeStorageCanaryVersionsWithForeignOwner handle httpSend scope)
        uploads <- retryUnansweredCanaryRead (S3.observeCanaryMultipartUploads handle httpSend scope)
        let storedVersions sample =
              [ S3.s3VersionId version
              | version <- versions
              , S3.s3VersionKind version == S3.S3StoredObject
              , S3.s3VersionKey version == S3.canarySampleKey sample
              ]
            readSample sample = case storedVersions sample of
              [version] -> retryUnansweredCanaryRead (S3.observeCanarySampleVersion handle httpSend scope sample version)
              _ -> pure (Right False)
            markers = [S3.s3VersionKey version | version <- versions, S3.s3VersionKind version == S3.S3DeleteMarker]
            retainedResidue = case storedVersions S3.TestResidueSample of
              [version] -> version /= "null"
              _ -> False
        retained <- readSample S3.RetainedSample
        deleted <- readSample S3.DeletedSample
        let expectedSamples =
              retained == Right True
                && deleted == Right True
                && markers == [S3.canarySampleKey S3.DeletedSample]
                && length versions == 3
                && uploads == Right []
        pure (foreignCanaryInventoryDenied refusal, expectedSamples, retainedResidue)
      _ -> pure (False, False, False)
    iam <- traverse (observeProviderIam credentials) installed
    pure
      ( CloudObservation
          scope
          samples
          (inventory == Right S3.S3CanaryInventoryAbsent)
          retainedTestVersion
          denied
          (maybe False (either (const False) providerIamClean) iam)
      )

observePartialCanaryOwnership :: BootstrapProjection -> FilePath -> IO Bool
observePartialCanaryOwnership projection project = do
  observed <- withSignedCanaryScope projection project $ \_ handle scope ->
    retryUnansweredCanaryRead (S3.observeStorageCanaryOwnership handle httpSend scope)
  pure (observed == Just (Right S3.S3CanaryBucketOwned))

foreignCanaryInventoryDenied :: Either AwsClientError S3.S3VersionInventory -> Bool
foreignCanaryInventoryDenied response = case response of
  Left (AwsServiceError fault) -> awsFaultHttpStatus fault == 403
  _ -> False

-- Only signed reads use this retry. Exhaustion remains unobservable.
retryUnansweredCanaryRead
  :: IO (Either AwsClientError observation) -> IO (Either AwsClientError observation)
retryUnansweredCanaryRead readOnce = observe [500000, 1500000]
 where
  observe delays = do
    result <- readOnce
    case (result, delays) of
      (Left AwsTransportError {}, delay : remaining) -> threadDelay delay >> observe remaining
      _ -> pure result

withSignedCanaryScope
  :: BootstrapProjection
  -> FilePath
  -> (Credentials -> BaseCredentialHandle -> Canary.StorageCanaryScope -> IO observation)
  -> IO (Maybe observation)
withSignedCanaryScope projection project observe = do
  fixture <- loadTestSecrets project
  case fixture of
    Just (Right input) | Right region <- mkAwsRegion (pulumi_state_backend_region input) -> do
      elevated <-
        acquireAdminAwsCredentialsFrom (Just region) (Just (aws_admin_for_test_simulation input))
      case elevated of
        Right credentials | Right handle <- baseCredentialHandleFromSettings credentials -> do
          identity <- retryUnansweredCanaryRead (Sts.getCallerIdentity (Sts.newStsClient handle httpSend))
          case identity of
            Right caller
              | Right account <- mkAwsAccountId (Sts.callerIdentityAccount caller)
              , Right scope <-
                  Canary.storageCanaryScope
                    (bootstrapScope projection)
                    (Text.unpack (bootstrapRootGeneration projection))
                    account
                    region ->
                  Just <$> observe credentials handle scope
            _ -> pure Nothing
        _ -> pure Nothing
    _ -> pure Nothing

observeQuota :: BootstrapProjection -> FilePath -> IO (Maybe Value)
observeQuota projection project = do
  fixture <- loadTestSecrets project
  case fixture of
    Just (Right input) | Right region <- mkAwsRegion (pulumi_state_backend_region input) -> do
      elevated <-
        acquireAdminAwsCredentialsFrom (Just region) (Just (aws_admin_for_test_simulation input))
      case elevated of
        Right credentials | Right handle <- baseCredentialHandleFromSettings credentials -> do
          identity <- Sts.getCallerIdentity (Sts.newStsClient handle httpSend)
          case identity of
            Right caller -> do
              observed <-
                inspectScopeStorageQuota
                  (Text.pack (scopeKindName (bootstrapScope projection)))
                  (Sts.callerIdentityAccount caller)
                  credentials
              pure (either (const Nothing) Just observed)
            Left _ -> pure Nothing
        _ -> pure Nothing
    _ -> pure Nothing
