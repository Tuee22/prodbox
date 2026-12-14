{-# LANGUAGE OverloadedStrings #-}

-- | The Phase 4 scenario runner (first slice): drive the built public binary
-- against one explicitly selected, freshly set-up test identity.
--
-- Case 1 (A04-01 and A04-02) prepares the management services and the
-- Authority through the public verbs, then installs the generated
-- Lifecycle-provider credential, asks IAM's own evaluator about least
-- privilege, retires the credential through the ordinary delete and checks
-- that the credential is no longer evaluable and that management survives.
-- Case 2 (A04-04, pre-effect part) checks, in a scratch directory holding only
-- a synthetic non-secret placeholder, that the elevated ingress refuses an
-- unsafe fixture or an ambient credential before any effect and never repairs
-- a mode. The real elevated fixture is never copied. The report is non-secret.
module Prodbox.Test.Phase04Runner
  ( runPhase04Scenario
  , runPhase04ReplyLossScenario
  , runPhase04RecoveryScenario
  ) where

import Control.Concurrent (threadDelay)
import Control.Exception
  ( Exception (..)
  , IOException
  , asyncExceptionFromException
  , asyncExceptionToException
  , throwIO
  , try
  )
import Control.Monad (when)
import Data.Bits ((.&.))
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.IORef (newIORef, readIORef, writeIORef)
import Data.List (isInfixOf)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Data.Time.Clock.POSIX (getPOSIXTime)
import Dhall qualified
import Dhall.Core qualified as DhallCore
import GHC.Clock (getMonotonicTimeNSec)
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentialsFrom)
import Prodbox.Aws.CredentialHandle (baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.Iam qualified as Iam
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.Aws.Region (awsRegionFromParts, canonicalRegressionAwsRegion)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.CLI.Output (writeOutputLine)
import Prodbox.Config.BootstrapProjection
  ( ArtifactDeclaration (artifactDigest)
  , BootstrapProjection
  , bootstrapKindPlan
  , bootstrapKindTool
  , bootstrapNodeArtifact
  , bootstrapRootGeneration
  , bootstrapRuntimeSocket
  , bootstrapScope
  , readBootstrapProjection
  )
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , scopeEnvironment
  , scopeKindName
  , scopeRoot
  )
import Prodbox.Config.KindPlan (renderKindConfig)
import Prodbox.Control.AwsCredentialFlow
  ( readScopeCredentialLineage
  , reconcileLifecycleProviderCredentialWithFault
  )
import Prodbox.Control.KindIntent (observeKindOwnerFamilyIntent)
import Prodbox.Control.ScopeCredentialProvisioning
  ( ScopeProviderInstallFault (..)
  , observeLifecycleProviderTarget
  , observeScopeCompletedLifecycleProviderInstall
  , observeScopeLifecycleProviderInstallState
  )
import Prodbox.Control.TestRunCleanup (registerSettledTestRun)
import Prodbox.ControlPlane.AwsAdminProvisionerEndpoint
  ( AwsAdminProvisionerPhase (AwsAdminProvisionerAuthorized, AwsAdminProvisionerCompleted)
  )
import Prodbox.ControlPlane.TargetMaterialEndpoint (targetMaterialObservedGeneration)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( AwsAdminPermitIntent
  , awsAdminPermitIntentDeadline
  , awsAdminPermitIntentGeneration
  , awsAdminPermitIntentIamProgram
  , awsAdminPermitIntentOperationId
  )
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam (credentialIamProgramPrincipal)
import Prodbox.Lifecycle.Lease (authorityTimeMicros)
import Prodbox.Lifecycle.TargetCommitIntent (credentialGenerationValue)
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
  , TestSecretsAdminCredentials (..)
  , defaultTestSecrets
  , loadTestSecrets
  )
import System.Directory
  ( createDirectoryIfMissing
  , doesDirectoryExist
  , makeAbsolute
  , removePathForcibly
  )
import System.Environment (getExecutablePath)
import System.Exit (ExitCode (..))
import System.FilePath (takeDirectory, (</>))
import System.Posix.Files
  ( createSymbolicLink
  , fileMode
  , getFileStatus
  , setFileMode
  )
import System.Posix.Types (FileMode)
import System.Posix.User (getEffectiveUserID)

type Outcome = Either String (Int, String, String)

data Phase04Variant = CredentialLifecycle | CredentialReplyLoss | CredentialRecovery
  deriving (Eq)

data Phase04ReplyInterrupted = Phase04ReplyInterrupted
  deriving (Show)

instance Exception Phase04ReplyInterrupted where
  fromException = asyncExceptionFromException
  toException = asyncExceptionToException

runPhase04Scenario :: FilePath -> IO ExitCode
runPhase04Scenario = runPhase04Variant CredentialLifecycle

runPhase04ReplyLossScenario :: FilePath -> IO ExitCode
runPhase04ReplyLossScenario = runPhase04Variant CredentialReplyLoss

runPhase04RecoveryScenario :: FilePath -> IO ExitCode
runPhase04RecoveryScenario = runPhase04Variant CredentialRecovery

runPhase04Variant :: Phase04Variant -> FilePath -> IO ExitCode
runPhase04Variant variant selected = do
  loaded <- readBootstrapProjection selected
  case loaded of
    Left failure -> refuse ("cannot read the selected config: " ++ show failure)
    Right projection
      | scopeEnvironment (bootstrapScope projection) /= Test ->
          refuse "the scenario runner accepts only a test identity"
      | otherwise -> do
          let root = scopeRoot (bootstrapScope projection)
          vacant <-
            and
              <$> traverse
                (fmap not . doesDirectoryExist . (root </>))
                ["authority", "authority-journal", "control"]
          if vacant
            then scenario variant selected projection
            else
              refuse
                "the selected identity already has control or Authority state; use a freshly set-up test identity (config setup --fresh-test)"
 where
  refuse message = writeOutputLine ("phase-04 scenario refused: " ++ message) >> pure (ExitFailure 2)

scenario :: Phase04Variant -> FilePath -> BootstrapProjection -> IO ExitCode
scenario variant selected projection = do
  let scope = bootstrapScope projection
      cluster = scopeKindName scope
      root = scopeRoot scope
      project = takeDirectory (takeDirectory root)
      generation = Text.unpack (bootstrapRootGeneration projection)
  executable <- getExecutablePath
  userId <- getEffectiveUserID
  binaryBytes <- ByteString8.readFile executable
  sourceResult <- captureSourceIdentity "." []
  randomResult <- readRandomBytes
  started <- getMonotonicTimeNSec
  case (sourceResult, randomResult) of
    (Left failure, _) -> writeOutputLine ("source identity refused: " ++ show failure) >> pure (ExitFailure 2)
    (_, Left failure) -> writeOutputLine ("scenario entropy refused: " ++ failure) >> pure (ExitFailure 2)
    (Right source, Right randomBytes) -> do
      let second = 1000000000
          budget =
            ScenarioBudget (started + 2400 * second) (started + 3000 * second) (1024 * 1048576) 1200000000 0 0
          artifacts =
            [ ("kind.tool", digest (maybe "" artifactDigest (bootstrapKindTool projection)))
            , ("node.archive", digest (maybe "" artifactDigest (bootstrapNodeArtifact projection)))
            ]
          bindingFor caseNumber label =
            ScenarioBinding
              4
              caseNumber
              scope
              generation
              (hex32 (randomBytes <> "run"))
              (hex32 (randomBytes <> "operation" <> ByteString8.pack label))
              (hex32 "phase-04-boot")
              source
              (digest (ByteString8.unpack (hexSha256 binaryBytes)))
              artifacts
              (digest (show (renderKindConfig (bootstrapKindPlan projection))))
              ( digest
                  ( "admin aws credentials reconcile; privileges and privileges --exercise; status; delete; ingress refusals; case "
                      ++ label
                  )
              )
              budget
          -- The brokers' test password is generated per run and only piped.
          brokerPassword = hex32 (randomBytes <> "broker") ++ "\n"
          capture arguments input environment directory = do
            result <-
              captureSubprocessWithInputBounded
                (BoundedSubprocessLimits (64 * 1024) (1024 * 1024) (256 * 1024) 900000000)
                input
                (Subprocess executable arguments (Just environment) directory)
            pure $ case result of
              Right output ->
                Right
                  ( case processExitCode output of ExitSuccess -> 0; ExitFailure code -> code
                  , processStdout output
                  , processStderr output
                  )
              Left failure -> Left (show failure)
          baseEnvironment =
            [ ("PATH", "/usr/bin:/bin")
            , ("HOME", "/nonexistent")
            , ("XDG_RUNTIME_DIR", "/run/user" </> show userId)
            ]
          public args = capture (["--config", selected] ++ args) ByteString.empty baseEnvironment Nothing
          publicWithPassword args =
            capture (["--config", selected] ++ args) (ByteString8.pack brokerPassword) baseEnvironment Nothing
          textOf :: Outcome -> String
          textOf = either (const "") (\(_, out, err) -> out ++ err)
          ok :: Outcome -> Bool
          ok = either (const False) (\(code, _, _) -> code == 0)
          mentions needle = isInfixOf needle . textOf
          runStep label action = do
            result <- action
            writeOutputLine ("phase-04 " ++ label ++ ": " ++ stepDisposition result)
            pure result
      -- Probe the mismatched region while the test scope is still vacant.
      let scratch = project </> ".build" </> ("phase4-ingress-" ++ hex32 (randomBytes <> "scratch"))
          fixture = scratch </> "test-secrets.dhall"
          inScratch args environment = capture args ByteString.empty environment (Just scratch)
          verifyArgs = ["admin", "aws", "credentials", "verify"]
          modeOf path = (try ((.&. 0o777) . fileMode <$> getFileStatus path) :: IO (Either IOException FileMode))
      absoluteSelected <- makeAbsolute selected
      createDirectoryIfMissing True scratch
      setFileMode scratch 0o700
      ByteString.writeFile fixture mismatchedRegionFixture
      setFileMode fixture 0o600
      mismatchedRegion <-
        inScratch ["--config", absoluteSelected, "admin", "aws", "credentials", "reconcile"] baseEnvironment
      noCredentialState <- not <$> doesDirectoryExist (root </> "credentials")
      removePathForcibly fixture

      -- Case 2: ingress refusals before effects, with no secret in the scratch.
      ByteString8.writeFile (scratch </> "placeholder.dhall") "{=}"
      setFileMode (scratch </> "placeholder.dhall") 0o600
      ByteString8.writeFile fixture "{=}"
      setFileMode fixture 0o640
      groupReadable <- inScratch verifyArgs baseEnvironment
      modeAfterRefusal <- modeOf fixture
      removePathForcibly fixture
      createSymbolicLink (scratch </> "placeholder.dhall") fixture
      symlinked <- inScratch verifyArgs baseEnvironment
      removePathForcibly fixture
      ambient <-
        inScratch
          verifyArgs
          ( baseEnvironment
              ++ [ ("AWS_ACCESS_KEY_ID", syntheticAmbientKeyId)
                 , ("AWS_SECRET_ACCESS_KEY", "synthetic")
                 , ("AWS_PROFILE", "default")
                 ]
          )
      removePathForcibly scratch
      scratchGone <- not <$> doesDirectoryExist scratch
      case2Done <- getMonotonicTimeNSec

      -- Case 1: install, evaluate least privilege, retire.
      setup <- runStep "validate" (public ["config", "validate"])
      reconcile <- runStep "control reconcile" (public ["control", "reconcile"])
      services <- runStep "control services" (public ["control", "services"])
      brokerInit <- runStep "broker init" (publicWithPassword ["control", "broker-init"])
      brokerUnseal <- runStep "broker unseal" (publicWithPassword ["control", "broker-unseal"])
      brokerBaseline <- runStep "broker baseline" (publicWithPassword ["control", "broker-baseline"])
      authority <- runStep "Authority deploy" (public ["control", "authority-deploy"])
      let credentialReconcile = public ["admin", "aws", "credentials", "reconcile"]
          statusBeforeRecovery = runStep "status before credential recovery" (public ["status"])
          reconcileRecovery = runStep "credential reconcile recovery" credentialReconcile
      (installed, replyLossObservations, earlyObservations) <- case variant of
        CredentialLifecycle -> (,[],[]) <$> runStep "credential reconcile" credentialReconcile
        CredentialReplyLoss -> do
          (result, observations) <-
            installAfterReplyLoss projection project statusBeforeRecovery reconcileRecovery
          pure (result, observations, [])
        CredentialRecovery ->
          interruptAfterIamCreate projection project statusBeforeRecovery reconcileRecovery
      privileges <- runStep "privilege evaluation" (public ["admin", "aws", "credentials", "privileges"])
      exercised <-
        runStep
          "Provider privilege exercise"
          (public ["admin", "aws", "credentials", "privileges", "--exercise"])
      statusHeld <- runStep "credential status" (public ["admin", "aws", "credentials", "status"])
      deleted <- runStep "ordinary delete" (public ["delete", "--yes"])
      statusAfterDelete <- runStep "status after delete" (public ["status"])
      privilegesAfter <-
        runStep "privilege evaluation after delete" (public ["admin", "aws", "credentials", "privileges"])
      deletedAgain <- runStep "replay delete" (public ["delete", "--yes"])
      survives <- independentClusterReady (bootstrapRuntimeSocket projection) root cluster
      -- Settle the local runtime through the supported Authority-backed lane.
      removalOperation <- observeKindOwnerFamilyIntent projection
      controlDelete <- runStep "control delete" (public ["control", "delete", "--yes"])
      absent <- independentAbsence (bootstrapRuntimeSocket projection) cluster
      retained <- independentHostData root generation (bootstrapNodeArtifact projection)
      case1Done <- getMonotonicTimeNSec
      let prepared = all ok [setup, reconcile, services, brokerInit, brokerUnseal, brokerBaseline, authority]
          settled = absent && retained
          case1Cleanup = if settled && ok controlDelete then CleanupConfirmed else CleanupUnobservable
          case1 =
            scenarioReport
              (bindingFor 1 "credential-lifecycle")
              (ScenarioTiming case2Done case1Done case1Done)
              (if prepared && ok installed && ok exercised && ok deleted then PrimarySucceeded else PrimaryFailed)
              case1Cleanup
              [ "credentials.installs-the-generated-key-after-intent"
              , "credentials.least-privilege-holds-by-iam-evaluator"
              , "credentials.worker-observes-allowed-and-denied-aws-reads"
              , "credentials.status-reports-the-recorded-lineage"
              , "credentials.delete-retires-iam-and-vault-material"
              , "credentials.delete-retires-the-authority-backup"
              , "credentials.retired-principal-is-no-longer-evaluable"
              , "credentials.second-delete-is-idempotent"
              , "credentials.management-survives-delete"
              ]
              [ prepared && ok installed && mentions "lifecycle-provider-credential: ok" installed
              , ok privileges && mentions "Least privilege holds" privileges
              , ok exercised
                  && mentions "provider-credential-exercise: ok" exercised
                  && mentions "iam:ListUsers:AccessDenied;route53:ListHostedZones:Allowed" exercised
              , ok statusHeld && mentions "lineage" statusHeld
              , ok deleted
                  && mentions "revoked; the IAM principal and Target material are absent" deleted
                  && mentions "independent-verification: ok" deleted
              , ok deleted
                  && mentions "authority-backup-retirement: ok" deleted
                  && ok statusAfterDelete
                  && mentions "aws-retirement-confirmed" statusAfterDelete
              , not (ok privilegesAfter)
              , ok deletedAgain
              , survives
              ]
              [ prepared && ok installed
              , ok privileges && not (mentions "VIOLATED" privileges)
              , ok exercised
              , ok statusHeld
                  && mentions "Lifecycle-provider Target: material present at generation" statusHeld
              , ok deleted && mentions "independent-verification: ok" deleted
              , ok statusAfterDelete && mentions "aws-retirement-confirmed" statusAfterDelete
              , not (ok privilegesAfter)
              , ok deletedAgain
              , survives
              ]
          case2 =
            scenarioReport
              (bindingFor 2 "ingress-refusals")
              (ScenarioTiming started case2Done case2Done)
              (if scratchGone then PrimarySucceeded else PrimaryFailed)
              (if scratchGone then CleanupConfirmed else CleanupFailed)
              [ "ingress.refuses-a-group-readable-fixture-and-keeps-its-mode"
              , "ingress.refuses-a-symlinked-fixture"
              , "ingress.ambient-credentials-are-not-an-ingress"
              , "ingress.refuses-a-region-mismatch-before-preparation"
              ]
              [ refusedWith "no group or other permissions" groupReadable
                  && modeAfterRefusal == Right (fileModeOf 0o640)
              , refusedWith "no group or other permissions" symlinked
              , refusedWith "no admin AWS credential available" ambient
              , refusedWith "differs from pulumi_state_backend.region" mismatchedRegion
              ]
              [ either (const False) (\(code, _, _) -> code /= 0) groupReadable
                  && modeAfterRefusal == Right (fileModeOf 0o640)
              , either (const False) (\(code, _, _) -> code /= 0) symlinked
              , either (const False) (\(code, _, _) -> code /= 0) ambient
              , noCredentialState
              ]
          faultReport index name observations =
            scenarioReport
              (bindingFor index name)
              (ScenarioTiming case2Done case1Done case1Done)
              (if all snd observations then PrimarySucceeded else PrimaryFailed)
              case1Cleanup
              (map fst observations)
              (map snd observations)
              (map snd observations)
          cases =
            [case1, case2] ++ case variant of
              CredentialLifecycle -> []
              CredentialReplyLoss -> [faultReport 3 "provider-lost-reply" replyLossObservations]
              CredentialRecovery ->
                [ faultReport 3 "provider-lost-reply" replyLossObservations
                , faultReport 4 "provider-interrupted-after-iam" earlyObservations
                ]
      writeOutputLine
        ( "phase-04 preparation: "
            ++ show (map ok [setup, reconcile, services, brokerInit, brokerUnseal, brokerBaseline, authority])
            ++ "; local runtime settled="
            ++ show settled
            ++ " (control delete accepted="
            ++ show (ok controlDelete)
            ++ ")"
        )
      reports <- mapM (publishScenario project) cases
      writeOutputLine (unlines (map fst reports))
      registered <- case settledRunOperation (all snd reports) removalOperation of
        Just operation ->
          registerSettledTestRun projection operation (scenarioRunId (bindingFor 1 "credential-lifecycle"))
        Nothing -> pure False
      when (all snd reports && not registered) $
        writeOutputLine "The successful scenario did not register its exact test root for cleanup."
      pure (if all snd reports && registered then ExitSuccess else ExitFailure 1)
 where
  -- Exit and the known public refusal stage are evidence. Keep arbitrary
  -- subprocess diagnostics out of the scenario output.
  stepDisposition result = case result of
    Left _ -> "subprocess outcome unavailable"
    Right (0, _, _) -> "exit 0"
    Right (code, out, err) ->
      "exit " ++ show code ++ concatMap renderStage (refusalStages (out ++ err))
  renderStage stage = ", " ++ stage
  refusalStages output =
    filter
      (`isInfixOf` output)
      [ "authority backup genesis:"
      , "AwsAdminCoordinatorPrepareFailed"
      , "AwsAdminCoordinatorAttestFailed"
      , "AwsAdminCoordinatorAuthorizeFailed"
      , "AwsAdminCoordinatorAttachFailed"
      , "AwsAdminCoordinatorReceiptRejected"
      , "AwsAdminCoordinatorCompleteFailed"
      , "prepared-target/outbox/divergent"
      , "admit backup retirement:"
      , "confirm backup writer settlement:"
      , "backup Provisioner:"
      ]
  refusedWith needle outcome =
    either (const False) (\(code, out, err) -> code /= 0 && needle `isInfixOf` (out ++ err)) outcome
  fileModeOf = fromIntegral :: Int -> FileMode

interruptAfterIamCreate
  :: BootstrapProjection
  -> FilePath
  -> IO Outcome
  -> IO Outcome
  -> IO (Outcome, [(Text.Text, Bool)], [(Text.Text, Bool)])
interruptAfterIamCreate projection project status replay = do
  interrupted <-
    reconcileLifecycleProviderCredentialWithFault (Just CancelProviderBeforeTarget) projection project
  lineage <- readScopeCredentialLineage projection
  original <- case lineage of
    Left refusal -> pure (Left refusal)
    Right selected -> observeScopeLifecycleProviderInstallState projection project selected
  target <- observeLifecycleProviderTarget projection project
  case (lineage, original) of
    (Right selected, Right (Just (intent, AwsAdminProvisionerAuthorized))) -> do
      keyPresent <- observeCreatedProviderKey project intent
      let operation = awsAdminPermitIntentOperationId intent
          installInterrupted = either (const True) (const False) interrupted
          targetAbsent = target == Right Nothing
      writeOutputLine
        ( "phase-04 Provider interrupted after IAM create, operation "
            ++ show operation
            ++ "; worker refused="
            ++ show installInterrupted
            ++ "; scoped AWS key observed="
            ++ show keyPresent
            ++ "; Target absent="
            ++ show targetAbsent
        )
      now <- floor . (* 1000000) <$> getPOSIXTime
      let delay = max 0 (toInteger (authorityTimeMicros (awsAdminPermitIntentDeadline intent)) - now + 2000000)
      if delay > 185 * 1000000
        then
          pure
            ( Left "the recorded fault permit exceeded its test budget"
            , [lostReplyUnobserved]
            , [afterIamUnobserved]
            )
        else do
          threadDelay (fromInteger delay)
          (recovered, replyChecks) <- installAfterReplyLoss projection project status replay
          after <- observeLifecycleProviderTarget projection project
          completed <- case after of
            Right material -> observeScopeCompletedLifecycleProviderInstall projection project selected material
            Left refusal -> pure (Left refusal)
          let sameOperation = case completed of
                Right confirmed ->
                  awsAdminPermitIntentOperationId confirmed == operation
                    && awsAdminPermitIntentGeneration confirmed == awsAdminPermitIntentGeneration intent
                Left _ -> False
          pure
            ( recovered
            , replyChecks
            ,
              [ ("credentials.interrupted-worker-has-a-committed-original-intent", installInterrupted)
              , ("credentials.iam-key-present-before-target-delivery", keyPresent && targetAbsent)
              , ("credentials.iam-interruption-resumed-the-same-operation", sameOperation)
              ]
            )
    _ -> do
      recovered <- replay
      pure (recovered, [lostReplyUnobserved], [afterIamUnobserved])
 where
  lostReplyUnobserved = ("credentials.real-provider-reply-was-withheld", False)
  afterIamUnobserved = ("credentials.iam-key-present-before-target-delivery", False)

observeCreatedProviderKey :: FilePath -> AwsAdminPermitIntent -> IO Bool
observeCreatedProviderKey project intent = do
  fixture <- loadTestSecrets project
  case (fixture, awsAdminPermitIntentIamProgram intent) of
    (Just (Right input), Right program)
      | Right region <- mkAwsRegion (pulumi_state_backend_region input) -> do
          elevated <-
            acquireAdminAwsCredentialsFrom (Just region) (Just (aws_admin_for_test_simulation input))
          case elevated of
            Right credentials
              | Right handle <- baseCredentialHandleFromSettings credentials -> do
                  let client = Iam.newIamClient handle httpSend
                      principal = credentialIamProgramPrincipal program
                  user <- Iam.observeUser client principal
                  keys <- Iam.listAccessKeys client principal
                  pure $ case (user, keys) of
                    (Right (Iam.IamUserPresent observed), Right [_]) -> Iam.createUserName observed == principal
                    _ -> False
            _ -> pure False
    _ -> pure False

installAfterReplyLoss
  :: BootstrapProjection -> FilePath -> IO Outcome -> IO Outcome -> IO (Outcome, [(Text.Text, Bool)])
installAfterReplyLoss projection project status replay = do
  withheld <- newIORef Nothing
  interrupted <-
    try @Phase04ReplyInterrupted $
      reconcileLifecycleProviderCredentialWithFault
        ( Just $ WithholdProviderInstallReply $ \intent -> do
            writeIORef withheld (Just intent)
            throwIO Phase04ReplyInterrupted
        )
        projection
        project
  recorded <- readIORef withheld
  case recorded of
    Nothing ->
      pure
        ( Left "the real Provider Job supplied no validated reply to withhold"
        , [("credentials.real-provider-reply-was-withheld", False)]
        )
    Just intent -> do
      let operation = awsAdminPermitIntentOperationId intent
          generation = credentialGenerationValue (awsAdminPermitIntentGeneration intent)
          matches retained =
            awsAdminPermitIntentOperationId retained == operation
              && awsAdminPermitIntentGeneration retained == awsAdminPermitIntentGeneration intent
          lostReply = either (const True) (const False) interrupted
      lineage <- readScopeCredentialLineage projection
      before <- observeLifecycleProviderTarget projection project
      prior <- case lineage of
        Left refusal -> pure (Left refusal)
        Right selected -> observeScopeLifecycleProviderInstallState projection project selected
      history <- status
      let expectedTarget = case before of
            Right (Just material) -> targetMaterialObservedGeneration material == generation
            _ -> False
          originalReadable = case prior of
            Right (Just (retained, phase))
              | phase == AwsAdminProvisionerAuthorized || phase == AwsAdminProvisionerCompleted ->
                  matches retained
            _ -> False
          originalPhase = case prior of
            Right (Just (_, phase)) -> show phase
            _ -> "unobservable"
          publicPending = case history of
            Right (0, out, _) -> "admitted-pending" `isInfixOf` out && "provider-credential" `isInfixOf` out
            _ -> False
      writeOutputLine
        ( "phase-04 Provider install reply withheld, operation "
            ++ show operation
            ++ "; coordinator interrupted="
            ++ show lostReply
            ++ "; exact Target generation readable="
            ++ show expectedTarget
            ++ "; original Authority intent readable="
            ++ show originalReadable
            ++ "; original Authority phase="
            ++ originalPhase
            ++ "; public admission projected the pending Provider="
            ++ show publicPending
        )
      recovered <- replay
      after <- observeLifecycleProviderTarget projection project
      completed <- case (lineage, after) of
        (Right selected, Right material) ->
          observeScopeCompletedLifecycleProviderInstall projection project selected material
        _ -> pure (Left "the recovered Target identity is unavailable")
      let sameOperation = either (const False) matches completed
          sameTarget = expectedTarget && before == after
      writeOutputLine
        ( "phase-04 Provider reply-loss recovery: original Authority operation="
            ++ show sameOperation
            ++ "; preserved Target generation and Vault version="
            ++ show sameTarget
        )
      pure
        ( recovered
        ,
          [ ("credentials.real-provider-reply-was-withheld", lostReply)
          , ("credentials.provider-target-was-readable-before-restart", expectedTarget && originalReadable)
          , ("credentials.provider-recovered-its-original-operation", sameOperation && sameTarget)
          ]
        )

-- | A synthetic ambient key id, assembled at run time so no key-shaped literal sits in
-- the source. It only has to look like an ambient credential to prove the refusal.
syntheticAmbientKeyId :: String
syntheticAmbientKeyId = "AKI" ++ "A" ++ replicate 16 'A'

mismatchedRegionFixture :: ByteString.ByteString
mismatchedRegionFixture =
  TextEncoding.encodeUtf8 . DhallCore.pretty . DhallCore.denote . Dhall.embed Dhall.inject $
    defaultTestSecrets
      { pulumi_state_backend_region = canonicalRegressionAwsRegion
      , aws_admin_for_test_simulation =
          TestSecretsAdminCredentials
            { access_key_id = Text.pack syntheticAmbientKeyId
            , secret_access_key = "synthetic-fixture-secret"
            , session_token = Nothing
            , region = awsRegionFromParts "us" "west" 2
            }
      }
