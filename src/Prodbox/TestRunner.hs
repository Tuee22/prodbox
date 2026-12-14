{-# LANGUAGE OverloadedStrings #-}

module Prodbox.TestRunner
  ( runTests
  , validatePhaseOneOptions
  , runSelectedPhaseScenario
  , runSelectedMutationCatalog
  , namedMutationSuite
  , runSelectedMutationStatus
  , runMutationCampaignCleanup
  , runSelectedPhaseTwoScenario
  , runSelectedPhaseTwoBrokerScenario
  , runSelectedPhaseThreeScenario
  , runSelectedPhaseFourScenario
  , runSelectedPhaseFiveScenario
  , runSelectedPhaseSixScenario
  , renderNamedLocalTestList
  , ClusterEvidence (..)
  , TestGate (..)
  , TestDeleteTarget (..)
  , TestRefusal (..)
  , guardTestDelete
  , integrationRunbookCommandArgs
  , harnessPostCredentialRuntimeCommand
  , harnessSesSmtpApplies
  , harnessSesSmtpOperationScope
  , harnessCleanupSuiteId
  , PublicEdgeCertificateFailure (..)
  , CascadeQualificationBootstrapMode (..)
  , cascadeQualificationBootstrapMode
  , CascadeQualificationResumeMode (..)
  , qualificationCyclePurpose
  , runCascadeQualificationPreparation
  , awsSubstrateBootstrapCommandArgs
  , awsSubstrateBootstrapRestorePlan
  , awsSubstrateBootstrapRestoreSteps
  , awsSubstrateBootstrapPreMonitorSteps
  , awsSubstrateBootstrapPostMonitorSteps
  , lifecycleCleanupTargetsForSuite
  , nativeMayProvisionPerRunAwsStacks
  , GatewayRuntimeValidationBoundary (..)
  , gatewayRuntimeValidationBoundary
  , publicEdgeCertificateReissueStatusPatch
  , renderTestRefusal
  , runRunbookCommand
  , supportedRuntimeBootstrapNeedsReconcile
  , supportedRuntimeBootstrapRestorePlan
  , supportedRuntimePostflightRestorePlan
  , testModePreflightAtPaths
  , testModePreflightAtPath
  , testTopologyModeGate
  , testProductionConfigGate
  , testProductionClusterGate
  , observeLegacyInstallMarkers
  , topologyRunConfig
  , writeTopologyVariantConfigWithSecrets
  , topologyVariantEnvironment
  , testScopeForTopologySuite
  )
where

import Control.Concurrent (threadDelay)
import Control.Exception
  ( IOException
  , SomeException
  , displayException
  , finally
  , try
  )
import Control.Monad (foldM, unless)
import Crypto.Random (getRandomBytes)
import Data.Aeson (encode, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString.Lazy.Char8 qualified as BL8
import Data.Char qualified as Char
import Data.List (dropWhileEnd, find, intercalate, isPrefixOf, stripPrefix)
import Data.List.NonEmpty qualified as NonEmpty
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Data.Time.Clock (getCurrentTime)
import Data.Time.Format (defaultTimeLocale, formatTime)
import Prodbox.Aws
  ( HarnessDeploymentInput (..)
  , harnessConfigSetupInputFrom
  , harnessGeneratedConfig
  , regenerateConfigFromTestSecrets
  )
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.BuildSupport
  ( addBuildSupportEnvironment
  , canonicalOperatorBinaryPath
  , syncBuiltOperatorBinary
  )
import Prodbox.CLI.Cluster
  ( ensureBootstrapImagesSeeded
  , ensureGatewayMinioBootstrap
  , harnessPostCredentialRuntimeCommand
  , reconcileAcmeEabFixture
  , reconcileHarnessLifecycleProviderCredential
  , reconcileHarnessSesSmtpCredential
  , rke2InstallMarkers
  , rke2InstallPresent
  , runNativeHarnessBootstrapFloor
  , runRke2Command
  )
import Prodbox.CLI.Command
  ( CoverageFlags (..)
  , IntegrationSuite (..)
  , PolicyTier (..)
  , TestCommand (..)
  , TestScope (..)
  , validateCoverage
  )
import Prodbox.CLI.Output
  ( writeDiagnostic
  , writeDiagnosticLine
  , writeError
  , writeOutput
  , writeOutputLine
  )
import Prodbox.CheckCode (runCheckCode)
import Prodbox.Config.Tier0 qualified as Tier0
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityTestHarness)
  , renderLifecycleAuthorityAuthenticationError
  , withHostLifecycleAuthorityAuthentication
  , withTargetSecretAgentAuthenticatedTransport
  )
import Prodbox.ControlPlane.RpcAdmissionBirthConfig (RpcBirthConfig (..))
import Prodbox.EffectDAG
  ( fromRootIds
  )
import Prodbox.EffectInterpreter
  ( InterpreterContext (..)
  , runEffectDAG
  )
import Prodbox.Error (fatalError)
import Prodbox.Infra.AwsEksTestStack
  ( awsEksCanonicalClusterName
  )
import Prodbox.Infra.AwsSesStack qualified as AwsSesStack
import Prodbox.Lib.ChartPlatform
  ( renderPublicEdgePreserveOutcome
  , retainReadyPublicEdgeCertificate
  )
import Prodbox.Lib.Storage
  ( testCaseDataRoot
  , testDataRootRelative
  , testManualPvHostRootEnv
  )
import Prodbox.Lifecycle.AuthorityConfig (resolveLongLivedCheckpointAuthority)
import Prodbox.Lifecycle.CheckpointAuthority
  ( checkpointAuthorityClusterId
  )
import Prodbox.Lifecycle.CredentialProvisioner.HarnessCredential
  ( HarnessCredentialLineage
  , HarnessCredentialSlot (HarnessCredentialInstall)
  , harnessCredentialSlotScope
  , mkHarnessCredentialLineage
  )
import Prodbox.Lifecycle.DnsRecord (mkHostedZoneId)
import Prodbox.Lifecycle.ResourceClass qualified as ResourceClass
import Prodbox.Lifecycle.RestoreGraph
  ( RestoreNodeResult (..)
  , RestoreOutcome (..)
  , RestoreReport (..)
  , buildRestoreGraphForPlan
  , restoreCycleStepNodeId
  , restoreReportBlocked
  , restoreReportFailed
  , runRestoreGraphWith
  )
import Prodbox.Lifecycle.Teardown.Model
  ( RegisteredResourceKey (..)
  )
import Prodbox.Lifecycle.Teardown.Registry (awsEksProvisionedClusterName)
import Prodbox.Lifecycle.Teardown.ResourceScopeBindings
import Prodbox.Lifecycle.Teardown.RetainedNames (mkOptionalRetainedNameBinding)
import Prodbox.Prerequisite
  ( prerequisiteRegistry
  )
import Prodbox.PublicEdge
  ( PublicEdgeReadinessObservation (..)
  , classifyPublicEdgeReadinessObservation
  , publicEdgeReadyClassification
  , requireSubstrateCertScopeSet
  )
import Prodbox.Repo
  ( resolveTestTopologyConfigPath
  , resolveTier0ConfigPath
  )
import Prodbox.Result
  ( Result (..)
  )
import Prodbox.Settings
  ( ConfigFile (..)
  , Credentials (..)
  , DeploymentContextInput (..)
  , defaultConfigFile
  , loadTestTopology
  , validateConfigWithContext
  )
import Prodbox.Settings qualified as Settings
import Prodbox.Settings.Coordinate (route53ZoneIdText, s3BucketNameText)
import Prodbox.Subprocess
  ( ProcessOutput (..)
  , Subprocess (..)
  , captureSubprocessResult
  , commandDisplay
  , runSubprocessStreaming
  )
import Prodbox.Substrate (Substrate (..), substrateId)
import Prodbox.Test.AwsLifecycle (AwsLifecycleExercise (..), lifecycleExerciseCleanupTargets)
import Prodbox.Test.CascadeQualification
  ( CascadeQualificationResumeMode (..)
  , cascadeQualificationResumeMode
  , qualificationCyclePurpose
  )
import Prodbox.Test.CounterexampleValidation (runCreateInterruptedValidation)
import Prodbox.Test.FreshTestRoot (FreshTestRoot (..), phase06Root, runFreshTestScenario)
import Prodbox.Test.LifecycleCleanupClient
  ( HarnessBodyScope
  , HarnessCredentialDisposition (..)
  , LifecycleTestHarnessCleanupInputs (..)
  , lifecycleTestHarnessCleanupExitCode
  , lifecycleTestHarnessCleanupLifecycleResults
  , lifecycleTestHarnessCleanupSettled
  , lifecycleTestHarnessCleanupZoneDisposition
  , lifecycleTestHarnessCredentialDisposition
  , renderLifecycleTestHarnessCleanupError
  , runLifecycleTestHarnessCleanup
  )
import Prodbox.Test.MutationExecutor
  ( runMutationCampaignCleanup
  , runMutationCampaignStatus
  , runMutationCatalog
  )
import Prodbox.Test.Phase01Runner
  ( runFreshPhase01OnSocket
  , runFreshPhase01Scenario
  , runPhase01Scenario
  )
import Prodbox.Test.Phase02BrokerRunner (runPhase02BrokerScenario)
import Prodbox.Test.Phase02Runner (runPhase02Scenario)
import Prodbox.Test.Phase03Runner (runPhase03Scenario)
import Prodbox.Test.Phase04Runner
  ( runPhase04RecoveryScenario
  , runPhase04ReplyLossScenario
  , runPhase04Scenario
  )
import Prodbox.Test.Phase05Runner (runPhase05Scenario)
import Prodbox.Test.Phase06Runner (runPhase06Scenario)
import Prodbox.TestPlan
  ( HarnessPreparationStep (..)
  , NativeSuitePlan (..)
  , NativeValidation (..)
  , TestExecutionMode (..)
  , TestExecutionPlan (..)
  , gatedCheckHaskellSuites
  , harnessPreparationSteps
  , harnessRuntimeProfileForValidations
  , retainedSesRequirementForValidations
  , testExecutionPlan
  )
import Prodbox.TestRestore
  ( RestoreChart (..)
  , RestoreCyclePlan (..)
  , RestoreCycleStep (..)
  , RetainedSesPreparationInputs (..)
  , RetainedSesPreparationInterpreter (..)
  , RetainedSesPreparationPlan
  , RetainedSesPreparationPrecondition (..)
  , RetainedSesPreparationStep (..)
  , RetainedSesRequirement (..)
  , buildRestoreCyclePlan
  , restoreChartId
  , restoreStepResetsGatewayHealthyWindow
  , retainedSesPreparationTrace
  , runRetainedSesPreparationWith
  )
import Prodbox.TestTopology
  ( RunVariant (..)
  , TestSuite (..)
  , TestTopology (..)
  , defaultTestTopology
  , renderTestTopologyDhall
  )
import Prodbox.TestValidation
  ( GatewayRuntimeStabilityMonitor
  , GatewayRuntimeStabilityRecorder
  , cascadeQualificationCycleVariable
  , keycloakInviteRecipient
  , newGatewayRuntimeStabilityRecorder
  , pauseGatewayRuntimeStabilityMonitor
  , recordGatewayMeasuredProfile
  , recordGatewayRuntimeStabilitySample
  , refreshGatewayRuntimeStabilityMonitor
  , resetGatewayRuntimeStabilityHealthyWindow
  , resumeGatewayRuntimeStabilityMonitor
  , runGatewayRuntimeStabilityGate
  , runNativeValidationWithCleanupScope
  , withGatewayRuntimeStabilityMonitor
  )
import Prodbox.Tls.CertScope (certScopeSetDnsNames)
import Prodbox.Vault.Host (TestSecrets, loadTestSecrets)
import Prodbox.Vault.Host qualified as VaultHost
import System.Directory
  ( createDirectoryIfMissing
  , doesDirectoryExist
  , doesFileExist
  , removePathForcibly
  )
import System.Environment (getEnvironment)
import System.Exit
  ( ExitCode (..)
  )
import System.FilePath
  ( isAbsolute
  , normalise
  , splitDirectories
  , takeDirectory
  , (</>)
  )
import System.IO.Error (isDoesNotExistError)
import System.IO.Temp (withSystemTempDirectory)
import System.Posix.Files (fileAccess, getSymbolicLinkStatus)

phaseOneGateMessage :: String
phaseOneGateMessage = "Phase 1/2: validating integration prerequisites"

phaseOneNoPrereqMessage :: String
phaseOneNoPrereqMessage = "Phase 1/2: no integration prerequisites required"

phaseOnePointFiveMessage :: String
phaseOnePointFiveMessage = "Phase 1.5/2: enforcing integration runbook"

phaseOnePointSixMessage :: String
phaseOnePointSixMessage = "Phase 1.6/2: restoring supported runtime"

phaseTwoMessage :: String
phaseTwoMessage = "Phase 2/2: running test suites"

postTestRestoreMessage :: String
postTestRestoreMessage = "Post-test: restoring supported runtime"

publicEdgeNamespace :: String
publicEdgeNamespace = "vscode"

publicEdgeCertificateName :: String
publicEdgeCertificateName = "public-edge-tls"

publicEdgeReadyAttempts :: Int
publicEdgeReadyAttempts = 60

publicEdgeReadyDelayMicroseconds :: Int
publicEdgeReadyDelayMicroseconds = 10000000

publicEdgeCertificateRepairAttempts :: Int
publicEdgeCertificateRepairAttempts = 3

data PublicEdgeCertificateFailure = PublicEdgeCertificateFailure
  { publicEdgeFailedIssuanceAttempts :: Int
  , publicEdgeNextPrivateKeySecretName :: Maybe String
  , publicEdgeCertificateObservedGeneration :: Maybe Int
  }
  deriving (Eq, Show)

data TestGate
  = TestGateClear
  | TestGateRefuse TestRefusal
  deriving (Eq, Show)

data ClusterEvidence = ClusterEvidence
  { clusterEvidenceDescription :: String
  }
  deriving (Eq, Show)

data TestDeleteTarget
  = DeleteGeneratedRunConfig FilePath
  | DeleteThisRunTestData FilePath
  | DeletePerRunResidue String
  deriving (Eq, Show)

data TestRefusal
  = ProductionConfigPresent FilePath
  | ProductionClusterRunning ClusterEvidence
  | TestDeleteOutsideTestData FilePath
  | TestRunRootUnverified FilePath
  | TestGeneratedConfigUnverified FilePath
  | TestDeleteLongLivedResource String
  | UnknownTopologySuite String
  deriving (Eq, Show)

data NamedLocalSuite
  = NamedUnit
  | NamedEnvironment
  | NamedCli
  | NamedEvidence
  | NamedPhaseOne
  | NamedPhaseTwo
  | NamedPhaseTwoBroker
  | NamedPhaseFour
  | NamedPhaseFive
  | NamedPhaseSix
  | NamedCreateInterrupted
  | NamedMutations
  deriving (Eq, Show)

namedLocalSuites :: [(String, NamedLocalSuite)]
namedLocalSuites =
  [ ("unit", NamedUnit)
  , ("env", NamedEnvironment)
  , ("cli", NamedCli)
  , ("evidence", NamedEvidence)
  , ("phase-01", NamedPhaseOne)
  , ("phase-02", NamedPhaseTwo)
  , ("phase-02-broker", NamedPhaseTwoBroker)
  , ("phase-04", NamedPhaseFour)
  , ("phase-04-reply-loss", NamedPhaseFour)
  , ("phase-04-recovery", NamedPhaseFour)
  , ("aws-iam", NamedPhaseFour)
  , ("phase-05", NamedPhaseFive)
  , ("aws-lifecycle-canary", NamedPhaseFive)
  , ("phase-06", NamedPhaseSix)
  , ("create-interrupted", NamedCreateInterrupted)
  , ("mutations", NamedMutations)
  ]

lookupLocalSuite :: String -> Maybe NamedLocalSuite
lookupLocalSuite "phase-01-mutation" = Just NamedMutations
lookupLocalSuite name | "mutations:" `isPrefixOf` name = Just NamedMutations
lookupLocalSuite name = lookup name namedLocalSuites

namedMutationSuite :: String -> Bool
namedMutationSuite suite = lookupLocalSuite suite == Just NamedMutations

renderNamedLocalTestList :: String
renderNamedLocalTestList =
  unlines
    ( "Built-in local suites:"
        : map (("  " ++) . fst) namedLocalSuites
        ++ ["Legacy topology-defined suites require a separate test topology and are not listed here."]
    )

-- | The explicit-config scenario runner. The selected path names the owned
-- test identity; nothing is resolved from the environment.
runSelectedPhaseThreeScenario :: FilePath -> IO ExitCode
runSelectedPhaseThreeScenario = runPhase03Scenario

runSelectedPhaseFourScenario :: FilePath -> TestCommand -> IO ExitCode
runSelectedPhaseFourScenario selected command =
  either
    failWith
    (const action)
    (validateHomeScenarioOptions "Phase 4" command)
 where
  action = case testScope command of
    TestRun "phase-04-reply-loss" -> runPhase04ReplyLossScenario selected
    TestRun "phase-04-recovery" -> runPhase04RecoveryScenario selected
    _ -> runPhase04Scenario selected

runSelectedPhaseTwoBrokerScenario :: FilePath -> IO ExitCode
runSelectedPhaseTwoBrokerScenario = runPhase02BrokerScenario

runSelectedPhaseFiveScenario :: FilePath -> TestCommand -> IO ExitCode
runSelectedPhaseFiveScenario selected command =
  either
    failWith
    (const (runPhase05Scenario selected))
    (validateHomeScenarioOptions "Phase 5" command)

runSelectedPhaseSixScenario :: FilePath -> TestCommand -> IO ExitCode
runSelectedPhaseSixScenario selected command =
  either
    failWith
    (const (runPhase06Scenario selected))
    (validateHomeScenarioOptions "Phase 6" command)

runSelectedPhaseTwoScenario :: FilePath -> IO ExitCode
runSelectedPhaseTwoScenario = runPhase02Scenario

runSelectedMutationCatalog :: TestCommand -> IO ExitCode
runSelectedMutationCatalog command
  | testCoverage command /= CoverageFlags False Nothing =
      failWith "Coverage is not supported by the isolated mutation runner."
  | testSubstrate command /= SubstrateHomeLocal =
      failWith "The isolated mutation runner requires the home-local substrate."
  | testRecordProfile command =
      failWith "The isolated mutation runner does not record a capacity profile."
  | otherwise = case testScope command of
      TestRun suite | namedMutationSuite suite -> runMutationCatalog (stripPrefix "mutations:" suite)
      _ -> failWith "The selected command does not name a mutation suite."

runSelectedMutationStatus :: String -> IO ExitCode
runSelectedMutationStatus = runMutationCampaignStatus

runSelectedPhaseScenario :: FilePath -> IO ExitCode
runSelectedPhaseScenario = runPhase01Scenario

validatePhaseOneOptions :: TestCommand -> Either String ()
validatePhaseOneOptions = validateHomeScenarioOptions "Phase 1"

validateHomeScenarioOptions :: String -> TestCommand -> Either String ()
validateHomeScenarioOptions phase command
  | testCoverage command /= CoverageFlags False Nothing =
      Left ("Coverage is not supported by the " ++ phase ++ " scenario runner.")
  | testSubstrate command /= SubstrateHomeLocal =
      Left ("The " ++ phase ++ " scenario runner does not select an AWS substrate.")
  | testRecordProfile command =
      Left ("The " ++ phase ++ " scenario runner does not record a capacity profile.")
  | otherwise = Right ()

runTests :: FilePath -> TestCommand -> IO ExitCode
runTests repoRoot command =
  case validateCoverage (testCoverage command) of
    Left err -> failWith err
    Right () ->
      case testScope command of
        TestInit force -> runTopologyTestInit repoRoot force
        TestRunAtRuntimeSocket "phase-01" socket ->
          either failWith (const (runFreshPhase01OnSocket repoRoot socket)) (validatePhaseOneOptions command)
        TestRunAtRuntimeSocket {} -> failWith "The runtime socket option applies to a fresh Phase 1 run."
        TestRun suiteName -> case lookupLocalSuite suiteName of
          Just NamedUnit -> runNamedUnitTests repoRoot command
          Just NamedEnvironment -> runNamedEnvironmentTests repoRoot command
          Just NamedCli -> runNamedCliTests repoRoot command
          Just NamedEvidence -> runNamedEvidenceTests repoRoot command
          Just NamedMutations -> runSelectedMutationCatalog command
          Just NamedPhaseOne -> either failWith (const (runFreshPhase01Scenario repoRoot)) (validatePhaseOneOptions command)
          Just NamedPhaseTwo ->
            either
              failWith
              ( const
                  (runFreshTestScenario (FreshTestRoot suiteName False False) repoRoot runSelectedPhaseTwoScenario)
              )
              (validateHomeScenarioOptions "Phase 2" command)
          Just NamedPhaseTwoBroker ->
            either
              failWith
              ( const
                  ( runFreshTestScenario
                      (FreshTestRoot suiteName False False)
                      repoRoot
                      runSelectedPhaseTwoBrokerScenario
                  )
              )
              (validateHomeScenarioOptions "Phase 2 broker" command)
          Just NamedPhaseFour ->
            either
              failWith
              ( const
                  ( runFreshTestScenario
                      (FreshTestRoot suiteName False False)
                      repoRoot
                      (`runSelectedPhaseFourScenario` command)
                  )
              )
              (validateHomeScenarioOptions "Phase 4" command)
          Just NamedPhaseFive ->
            either
              failWith
              ( const
                  ( runFreshTestScenario
                      (FreshTestRoot suiteName False False)
                      repoRoot
                      (`runSelectedPhaseFiveScenario` command)
                  )
              )
              (validateHomeScenarioOptions "Phase 5" command)
          Just NamedPhaseSix -> runFreshTestScenario phase06Root repoRoot runPhase06Scenario
          Just NamedCreateInterrupted ->
            either
              failWith
              (const (runCreateInterruptedValidation repoRoot))
              (validateHomeScenarioOptions "create-interrupted" command)
          Nothing
            | suiteName == "all" || "phase-" `isPrefixOf` suiteName ->
                failWith ("The cumulative scenario runner is not implemented yet: " ++ suiteName)
            | otherwise -> runTopologyTestRun repoRoot suiteName (testCoverage command) (testSubstrate command)
        _ -> do
          preflightExit <- runTestModePreflight repoRoot
          case preflightExit of
            failure@(ExitFailure _) -> pure failure
            ExitSuccess -> runLegacyTestCommand repoRoot command

-- Unit tests do not need a deployment topology or a generated deployment
-- configuration. Preserve the production-sibling guard and refuse options the
-- existing unit executor cannot honor rather than silently ignoring them.
runNamedUnitTests :: FilePath -> TestCommand -> IO ExitCode
runNamedUnitTests repoRoot command =
  runNamedLocalTests "unit" repoRoot command $ \testHome ->
    runTestCommandWithEnvironment
      (namedUnitEnvironment testHome)
      repoRoot
      command {testScope = TestUnit}

-- The environment integration suite contains local CLI and Helm render
-- checks. Select it explicitly rather than running the full legacy CLI suite.
runNamedEnvironmentTests :: FilePath -> TestCommand -> IO ExitCode
runNamedEnvironmentTests repoRoot command =
  runNamedLocalTests "env" repoRoot command (runNamedIntegrationTests "env" repoRoot)

-- The evidence suite runs only the scenario-evidence validator group of the
-- unit executable: fabricated, missing, stale and wrong-scope reports must be
-- rejected by independent comparison. It selects no deployment and no cluster.
runNamedEvidenceTests :: FilePath -> TestCommand -> IO ExitCode
runNamedEvidenceTests repoRoot command =
  runNamedLocalTests "evidence" repoRoot command $ \testHome -> do
    environment <-
      getEnvironment >>= addBuildSupportEnvironment repoRoot . namedUnitEnvironment testHome
    prepared <- ensureCanonicalOperatorBinary repoRoot environment
    case prepared of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess -> do
        writeOutputLine "Running prodbox test evidence (scenario evidence validator)"
        runCommandForExitCode
          Subprocess
            { subprocessPath = "cabal"
            , subprocessArguments =
                [ "test"
                , "--builddir=.build"
                , "test:prodbox-unit"
                , "--test-show-details=direct"
                , "--test-option=-p"
                , "--test-option=/scenario evidence comparison/"
                ]
            , subprocessEnvironment = Just environment
            , subprocessWorkingDirectory = Just repoRoot
            }

-- The legacy CLI suite exercises lifecycle paths with fake executables. Do
-- not start it on a host with an existing RKE2 installation, even when a test
-- override claims otherwise; an unreadable marker is also a refusal.
runNamedCliTests :: FilePath -> TestCommand -> IO ExitCode
runNamedCliTests repoRoot command =
  runNamedLocalTests "cli" repoRoot command $ \testHome -> do
    installed <- observeLegacyInstallMarkers rke2InstallMarkers
    case installed of
      Just False -> runNamedIntegrationTests "cli" repoRoot testHome
      Just True -> failWith "Cannot run the named CLI suite on a host with an RKE2 installation."
      Nothing -> failWith "Cannot run the named CLI suite while RKE2 installation markers are unobservable."

observeLegacyInstallMarkers :: [FilePath] -> IO (Maybe Bool)
observeLegacyInstallMarkers paths = case paths of
  [] -> pure (Just False)
  path : remaining -> do
    status <- try (getSymbolicLinkStatus path)
    case status of
      Right _ -> pure (Just True)
      Left failure
        | isDoesNotExistError failure -> observeLegacyInstallMarkers remaining
        | otherwise -> pure Nothing

runNamedIntegrationTests :: String -> FilePath -> FilePath -> IO ExitCode
runNamedIntegrationTests name repoRoot testHome = do
  environment <-
    getEnvironment >>= addBuildSupportEnvironment repoRoot . namedUnitEnvironment testHome
  prepared <- ensureCanonicalOperatorBinary repoRoot environment
  case prepared of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess -> do
      writeOutputLine ("Running prodbox test " ++ name ++ " (local integration suite)")
      runCommandForExitCode
        Subprocess
          { subprocessPath = "cabal"
          , subprocessArguments =
              [ "test"
              , "--builddir=.build"
              , "test:prodbox-integration"
              , "--test-show-details=direct"
              , "--test-option=--prodbox-suite=" ++ name
              ]
          , subprocessEnvironment = Just environment
          , subprocessWorkingDirectory = Just repoRoot
          }

runNamedLocalTests :: String -> FilePath -> TestCommand -> (FilePath -> IO ExitCode) -> IO ExitCode
runNamedLocalTests name repoRoot command action
  | coverageEnabled (testCoverage command) =
      failWith ("Coverage is not supported by the named " ++ name ++ " runner yet.")
  | testSubstrate command /= SubstrateHomeLocal =
      failWith ("The named " ++ name ++ " runner does not select an AWS substrate.")
  | otherwise = do
      productionConfigPath <- resolveTier0ConfigPath repoRoot
      gate <- testModePreflightAtPath productionConfigPath
      case gate of
        TestGateRefuse refusal -> failWith (renderTestRefusal refusal)
        TestGateClear -> do
          systemKubeconfig <-
            try (fileAccess "/etc/rancher/rke2/rke2.yaml" True False False) :: IO (Either IOException Bool)
          case systemKubeconfig of
            Right False -> withSystemTempDirectory "prodbox-local-tests-home" action
            _ ->
              failWith
                "Cannot run the named local suite while a system RKE2 kubeconfig is readable or unobservable."

-- Keep the build tool's existing Cabal store, but give child tests an empty
-- HOME so legacy home-kubeconfig discovery cannot select the caller's file.
-- This environment is not an OS sandbox.
namedUnitEnvironment :: FilePath -> [(String, String)] -> [(String, String)]
namedUnitEnvironment testHome environment =
  [ ("HOME", testHome)
  , ("AWS_CONFIG_FILE", "/dev/null")
  , ("AWS_SHARED_CREDENTIALS_FILE", "/dev/null")
  , ("AWS_EC2_METADATA_DISABLED", "true")
  , ("KUBECONFIG", "/dev/null")
  , ("DOCKER_HOST", "unix:///nonexistent/prodbox.sock")
  , ("DOCKER_CONFIG", "/nonexistent")
  ]
    ++ maybe [] (\home -> [("CABAL_DIR", home </> ".cabal")]) (lookup "HOME" environment)
    ++ filter (\(name, _) -> name `elem` ["PATH", "LANG", "LC_ALL"]) environment

runLegacyTestCommand :: FilePath -> TestCommand -> IO ExitCode
runLegacyTestCommand = runTestCommandWithEnvironment id

runTestCommandWithEnvironment
  :: ([(String, String)] -> [(String, String)]) -> FilePath -> TestCommand -> IO ExitCode
runTestCommandWithEnvironment selectEnvironment repoRoot command = do
  baseEnvironment <- selectEnvironment <$> getEnvironment
  environment <- addBuildSupportEnvironment repoRoot baseEnvironment
  let plan = testExecutionPlan (testSubstrate command) (testScope command)
  writeOutputLine ("Running prodbox test " ++ testPlanLabel plan ++ " (Haskell entrypoint)")
  testExit <- case testScope command of
    TestLint -> runLintFirst repoRoot environment
    TestUnit -> do
      prepareExit <- ensureCanonicalOperatorBinary repoRoot environment
      case prepareExit of
        ExitSuccess -> runHaskellSuites repoRoot environment (testPlanHaskellSuites plan)
        failure@(ExitFailure _) -> pure failure
    TestAll -> do
      lintExit <- runLintFirst repoRoot environment
      case lintExit of
        ExitSuccess -> do
          -- Sprint 5.47: `dev check` executes the gated unit suites, and
          -- `runLintFirst` has just run it against this exact revision and
          -- build directory. Running them again here would double a
          -- five-thousand-case suite inside one command. The subtraction is
          -- printed rather than silent: a bounded coverage decision a reader
          -- cannot see is the shape this sprint exists to remove.
          writeOutputLine
            ( "Already executed by prodbox dev check, not repeated here: "
                ++ intercalate ", " gatedCheckHaskellSuites
            )
          runPlannedTests repoRoot environment (withoutGatedSuites plan)
        failure@(ExitFailure _) -> pure failure
    _ -> runPlannedTests repoRoot environment plan
  case (testExit, testRecordProfile command) of
    (ExitSuccess, True) -> recordGatewayMeasuredProfile (testSubstrate command) repoRoot
    _ -> pure testExit

-- | Sprint 5.47: the suites the canonical gate has already executed.
--
-- Only the aggregate scope needs this. Every other scope reaches
-- 'runPlannedTests' without entering the gate, so its suite list is already
-- exactly what it runs.
withoutGatedSuites :: TestExecutionPlan -> TestExecutionPlan
withoutGatedSuites plan =
  plan
    { testPlanHaskellSuites =
        filter (`notElem` gatedCheckHaskellSuites) (testPlanHaskellSuites plan)
    }

runTestModePreflight :: FilePath -> IO ExitCode
runTestModePreflight repoRoot = do
  productionConfigPath <- resolveTier0ConfigPath repoRoot
  testTopologyPath <- resolveTestTopologyConfigPath repoRoot
  gate <- testModePreflightAtPaths productionConfigPath testTopologyPath
  case gate of
    TestGateClear -> pure ExitSuccess
    TestGateRefuse refusal -> failWith (renderTestRefusal refusal)

testModePreflightAtPath :: FilePath -> IO TestGate
testModePreflightAtPath productionConfigPath =
  testProductionConfigGate productionConfigPath <$> doesFileExist productionConfigPath

testModePreflightAtPaths :: FilePath -> FilePath -> IO TestGate
testModePreflightAtPaths productionConfigPath testTopologyPath =
  testTopologyModeGate productionConfigPath
    <$> doesFileExist testTopologyPath
    <*> doesFileExist productionConfigPath

testTopologyModeGate :: FilePath -> Bool -> Bool -> TestGate
testTopologyModeGate productionConfigPath testTopologyPresent productionConfigPresent =
  if testTopologyPresent
    then testProductionConfigGate productionConfigPath productionConfigPresent
    else TestGateClear

testProductionConfigGate :: FilePath -> Bool -> TestGate
testProductionConfigGate productionConfigPath productionConfigPresent =
  if productionConfigPresent
    then TestGateRefuse (ProductionConfigPresent productionConfigPath)
    else TestGateClear

renderTestRefusal :: TestRefusal -> String
renderTestRefusal refusal =
  case refusal of
    ProductionConfigPresent path ->
      "Refusing to run tests while production binary-sibling config exists at `"
        ++ path
        ++ "`. Tests require a separately isolated run configuration."
    ProductionClusterRunning evidence ->
      "Refusing to run topology-driven tests while a production cluster appears to be running ("
        ++ clusterEvidenceDescription evidence
        ++ "). Stop or delete the production cluster before running `prodbox test init` or `prodbox test run`."
    TestDeleteOutsideTestData path ->
      "Refusing test cleanup target outside `"
        ++ testDataRootRelative
        ++ "`: "
        ++ path
    TestGeneratedConfigUnverified _ ->
      "Cannot run this test until its generated configuration and cleanup are bound to an isolated test run."
    TestRunRootUnverified _ ->
      "Cannot remove test data until the exact run root and its ownership are verified."
    TestDeleteLongLivedResource resourceName ->
      "Refusing test cleanup of long-lived resource `" ++ resourceName ++ "`."
    UnknownTopologySuite suiteName ->
      "Unknown test topology suite `" ++ suiteName ++ "`."

runTopologyTestInit :: FilePath -> Bool -> IO ExitCode
runTopologyTestInit repoRoot force = do
  preflightExit <- runTopologyCommandPreflight repoRoot
  case preflightExit of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess -> do
      topologyPath <- resolveTestTopologyConfigPath repoRoot
      exists <- doesFileExist topologyPath
      if exists && not force
        then
          failWith
            ( "Refusing to overwrite existing test topology `"
                ++ topologyPath
                ++ "`. Re-run with `--force` to replace it."
            )
        else do
          createDirectoryIfMissing True (takeDirectory topologyPath)
          writeFile
            topologyPath
            (renderTestTopologyDhall (repoRoot </> "dhall" </> "TestTopologySchema.dhall") defaultTestTopology)
          writeOutputLine ("Wrote test topology: " ++ topologyPath)
          pure ExitSuccess

runTopologyTestRun :: FilePath -> String -> CoverageFlags -> Substrate -> IO ExitCode
runTopologyTestRun repoRoot requestedSuite coverage substrate = do
  preflightExit <- runTopologyCommandPreflight repoRoot
  case preflightExit of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess -> do
      topologyResult <- loadTestTopology repoRoot
      case topologyResult of
        Left err -> failWith err
        Right topology ->
          case selectTopologySuites requestedSuite topology of
            Left refusal -> failWith (renderTestRefusal refusal)
            Right suites -> do
              baseEnvironment <- getEnvironment
              environment <- addBuildSupportEnvironment repoRoot baseEnvironment
              foldM (runTopologySuite repoRoot environment coverage substrate) ExitSuccess suites

runTopologyCommandPreflight :: FilePath -> IO ExitCode
runTopologyCommandPreflight repoRoot = do
  productionConfigPath <- resolveTier0ConfigPath repoRoot
  configGate <- testModePreflightAtPath productionConfigPath
  case configGate of
    TestGateRefuse refusal -> failWith (renderTestRefusal refusal)
    TestGateClear -> do
      clusterPresent <- rke2InstallPresent
      case testProductionClusterGate clusterPresent of
        TestGateClear -> pure ExitSuccess
        TestGateRefuse refusal -> failWith (renderTestRefusal refusal)

testProductionClusterGate :: Bool -> TestGate
testProductionClusterGate clusterPresent =
  if clusterPresent
    then
      TestGateRefuse
        ( ProductionClusterRunning
            ClusterEvidence
              { clusterEvidenceDescription = "RKE2 install marker present"
              }
        )
    else TestGateClear

selectTopologySuites :: String -> TestTopology -> Either TestRefusal [TestSuite]
selectTopologySuites requestedSuite topology
  | requestedSuite == "all" = Right (topologySuites topology)
  | otherwise =
      case filter ((== Text.pack requestedSuite) . suiteName) (topologySuites topology) of
        [] -> Left (UnknownTopologySuite requestedSuite)
        suites -> Right suites

runTopologySuite
  :: FilePath
  -> [(String, String)]
  -> CoverageFlags
  -> Substrate
  -> ExitCode
  -> TestSuite
  -> IO ExitCode
runTopologySuite _ _ _ _ failure@(ExitFailure _) _ = pure failure
runTopologySuite repoRoot environment coverage substrate ExitSuccess suite = do
  case testScopeForTopologySuite (Text.unpack (suiteName suite)) of
    Left err -> failWith err
    Right scope -> do
      let variants = zip [(1 :: Int) ..] (suiteVariants suite)
      foldM (runTopologyVariant repoRoot environment coverage substrate scope suite) ExitSuccess variants

runTopologyVariant
  :: FilePath
  -> [(String, String)]
  -> CoverageFlags
  -> Substrate
  -> TestScope
  -> TestSuite
  -> ExitCode
  -> (Int, RunVariant)
  -> IO ExitCode
runTopologyVariant _ _ _ _ _ _ failure@(ExitFailure _) _ = pure failure
runTopologyVariant repoRoot environment coverage substrate scope suite ExitSuccess (variantIndex, variant) = do
  let caseId = topologyCaseId (Text.unpack (suiteName suite)) variantIndex
      testDataRoot = testCaseDataRoot caseId
      testDataPath = repoRoot </> testDataRoot
      runId = topologyRunId (Text.unpack (suiteName suite)) variantIndex
      variantEnvironment = topologyVariantEnvironment testDataPath coverage environment
      generatedConfigPath = testDataPath </> "prodbox.dhall"
  case guardTestDelete repoRoot (DeleteGeneratedRunConfig generatedConfigPath) of
    Left refusal -> failWith (renderTestRefusal refusal)
    Right _ -> do
      let cleanupTargets =
            [ DeleteGeneratedRunConfig generatedConfigPath
            , DeleteThisRunTestData testDataPath
            ]
      createDirectoryIfMissing True testDataPath
      ( do
          configWriteResult <-
            writeTopologyVariantConfig repoRoot generatedConfigPath testDataRoot runId variant
          case configWriteResult of
            Left err -> failWith err
            Right () -> do
              writeOutputLine
                ( "Running topology suite `"
                    ++ Text.unpack (suiteName suite)
                    ++ "` variant "
                    ++ show variantIndex
                    ++ " with test data root "
                    ++ testDataPath
                )
              runPlannedTests repoRoot variantEnvironment (testExecutionPlan substrate scope)
        )
        `finally` cleanupTestDeleteTargets repoRoot cleanupTargets

topologyVariantEnvironment :: FilePath -> CoverageFlags -> [(String, String)] -> [(String, String)]
topologyVariantEnvironment testDataPath coverage environment =
  withCoverageThreshold (withCoverage (withRoot environment))
 where
  withRoot = upsertEnv testManualPvHostRootEnv testDataPath
  withCoverage =
    if coverageEnabled coverage
      then upsertEnv "PRODBOX_TEST_COVERAGE" "1"
      else id
  withCoverageThreshold =
    case coverageFailUnder coverage of
      Nothing -> id
      Just threshold -> upsertEnv "PRODBOX_TEST_COVERAGE_FAIL_UNDER" (show threshold)

upsertEnv :: String -> String -> [(String, String)] -> [(String, String)]
upsertEnv name value environment =
  (name, value) : filter ((/= name) . fst) environment

writeTopologyVariantConfig
  :: FilePath -> FilePath -> FilePath -> Text.Text -> RunVariant -> IO (Either String ())
writeTopologyVariantConfig repoRoot generatedConfigPath testDataPath runId variant = do
  secretsResult <- loadTestSecrets repoRoot
  case secretsResult of
    Nothing -> pure (Left "topology harness config generation requires test-secrets.dhall (absent).")
    Just (Left err) ->
      pure (Left ("topology harness config generation failed to decode test-secrets.dhall: " ++ err))
    Just (Right secrets) ->
      writeTopologyVariantConfigWithSecrets
        repoRoot
        generatedConfigPath
        testDataPath
        runId
        variant
        secrets

-- This writer does not establish path ownership. The public runner must keep
-- its generated-config refusal until the path and every consumer are bound to
-- a verified run identity.
writeTopologyVariantConfigWithSecrets
  :: FilePath -> FilePath -> FilePath -> Text.Text -> RunVariant -> TestSecrets -> IO (Either String ())
writeTopologyVariantConfigWithSecrets repoRoot generatedConfigPath testDataPath runId variant secrets =
  case topologyRunConfig testDataPath runId variant secrets of
    Left err -> pure (Left err)
    Right (generatedConfig, contextInput) -> do
      validationResult <- validateConfigWithContext repoRoot contextInput generatedConfig
      case validationResult of
        Left err -> pure (Left ("generated topology config is invalid before write: " ++ err))
        Right _ ->
          Tier0.writeOperatorDeploymentConfigToTier0AtPath generatedConfigPath generatedConfig contextInput

-- | Pure topology-run config derivation. The topology and endpoints are read
-- from one validated variant; cluster identity and storage root are derived
-- from the stable suite/variant run id. Public-edge and external infra naming
-- comes only from the explicit harness fixture.
topologyRunConfig
  :: FilePath
  -> Text.Text
  -> RunVariant
  -> TestSecrets
  -> Either String (ConfigFile, DeploymentContextInput)
topologyRunConfig testDataPath runId variant secrets = do
  let adminFixture = VaultHost.aws_admin_for_test_simulation secrets
      credentials =
        Credentials
          { access_key_id = ""
          , secret_access_key = ""
          , session_token = Nothing
          , region = VaultHost.region adminFixture
          }
      contextInput =
        DeploymentContextInput
          { contextInputClusterId = runId
          , contextInputVaultAddress = variantVaultAddress variant
          , contextInputMinioEndpoint = variantMinioEndpoint variant
          , contextInputRpcRegistration = RpcBirthConfigLegacy
          }
      deploymentInput =
        HarnessDeploymentInput
          { harnessDeploymentContext = contextInput
          , harnessDeploymentTopology = variantCluster variant
          , harnessDeploymentStorageRoot = testDataPath
          }
  input <-
    harnessConfigSetupInputFrom
      defaultConfigFile
      PolicyFull
      secrets
      credentials
      deploymentInput
  Right (harnessGeneratedConfig defaultConfigFile secrets input, contextInput)

topologyRunId :: String -> Int -> Text.Text
topologyRunId suiteName variantIndex =
  Text.pack ("test-" ++ sanitizeSegment suiteName ++ "-variant-" ++ show variantIndex)

testScopeForTopologySuite :: String -> Either String TestScope
testScopeForTopologySuite suiteName =
  case suiteName of
    "lint" -> Right TestLint
    "unit" -> Right TestUnit
    "integration-all" -> Right (TestIntegration IntegrationAll)
    "cli" -> Right (TestIntegration IntegrationCli)
    "dns-aws" -> Right (TestIntegration IntegrationDnsAws)
    "aws-eks" -> Right (TestIntegration IntegrationAwsEks)
    "aws-lifecycle" -> Right (TestIntegration IntegrationAwsLifecycle)
    "env" -> Right (TestIntegration IntegrationEnv)
    "gateway-daemon" -> Right (TestIntegration IntegrationGatewayDaemon)
    "gateway-pods" -> Right (TestIntegration IntegrationGatewayPods)
    "control-plane-counterexample" -> Right (TestIntegration IntegrationControlPlaneCounterexample)
    "ha-rke2-aws" -> Right (TestIntegration IntegrationHaRke2Aws)
    "lifecycle" -> Right (TestIntegration IntegrationLifecycle)
    "pulumi" -> Right (TestIntegration IntegrationPulumi)
    "eks-volume-rebind" -> Right (TestIntegration IntegrationEksVolumeRebind)
    "charts-storage" -> Right (TestIntegration IntegrationChartsStorage)
    "charts-platform" -> Right (TestIntegration IntegrationChartsPlatform)
    "resource-guardrails" -> Right (TestIntegration IntegrationResourceGuardrails)
    "daemon-bootstrap" -> Right (TestIntegration IntegrationDaemonBootstrap)
    "pulsar-broker" -> Right (TestIntegration IntegrationPulsarBroker)
    "charts-vscode" -> Right (TestIntegration IntegrationChartsVscode)
    "charts-api" -> Right (TestIntegration IntegrationChartsApi)
    "charts-websocket" -> Right (TestIntegration IntegrationChartsWebsocket)
    "admin-routes" -> Right (TestIntegration IntegrationAdminRoutes)
    "public-dns" -> Right (TestIntegration IntegrationPublicDns)
    "keycloak-invite" -> Right (TestIntegration IntegrationKeycloakInvite)
    "sealed-vault" -> Right (TestIntegration IntegrationSealedVault)
    _ -> Left ("test topology suite `" ++ suiteName ++ "` is not mapped to a supported test scope")

topologyCaseId :: String -> Int -> FilePath
topologyCaseId suiteName variantIndex =
  sanitizeSegment suiteName </> ("variant-" ++ show variantIndex)

sanitizeSegment :: String -> String
sanitizeSegment raw =
  case map sanitizeChar raw of
    "" -> "unnamed"
    sanitized -> sanitized
 where
  sanitizeChar char
    | Char.isAlphaNum char = char
    | char == '-' = char
    | otherwise = '-'

cleanupTestDeleteTargets :: FilePath -> [TestDeleteTarget] -> IO ()
cleanupTestDeleteTargets repoRoot targets =
  mapM_ cleanup targets
 where
  cleanup target =
    case guardTestDelete repoRoot target of
      Left refusal -> writeDiagnosticLine (renderTestRefusal refusal)
      Right allowed ->
        case allowed of
          DeleteGeneratedRunConfig path -> removeFileIfPresent path
          DeleteThisRunTestData path -> removeDirectoryIfPresent path
          DeletePerRunResidue _ -> pure ()

removeFileIfPresent :: FilePath -> IO ()
removeFileIfPresent path = do
  exists <- doesFileExist path
  if exists then removePathForcibly path else pure ()

removeDirectoryIfPresent :: FilePath -> IO ()
removeDirectoryIfPresent path = do
  exists <- doesDirectoryExist path
  if exists then removePathForcibly path else pure ()

guardTestDelete :: FilePath -> TestDeleteTarget -> Either TestRefusal TestDeleteTarget
guardTestDelete repoRoot target =
  case target of
    -- Until the runner carries a verified run identity and descriptor-bound
    -- config path, no path is safe to delete as a generated run config.
    DeleteGeneratedRunConfig path -> Left (TestGeneratedConfigUnverified path)
    DeleteThisRunTestData path ->
      if pathWithinTestDataRoot repoRoot path
        then Left (TestRunRootUnverified path)
        else Left (TestDeleteOutsideTestData path)
    DeletePerRunResidue resourceName ->
      if resourceName `elem` ResourceClass.resourceNamesOfClass ResourceClass.PerRun
        then Right target
        else Left (TestDeleteLongLivedResource resourceName)

pathWithinTestDataRoot :: FilePath -> FilePath -> Bool
pathWithinTestDataRoot repoRoot path =
  ".." `notElem` splitDirectories path
    && let normalized =
             normalise
               ( if isAbsolute path
                   then path
                   else repoRoot </> path
               )
           normalizedRoot = normalise (repoRoot </> testDataRootRelative)
        in normalized == normalizedRoot || (normalizedRoot ++ "/") `isPrefixOf` normalized

runPlannedTests :: FilePath -> [(String, String)] -> TestExecutionPlan -> IO ExitCode
runPlannedTests repoRoot environment plan =
  case testPlanExecutionMode plan of
    DelegatedSuite _ ->
      runHaskellSuites repoRoot environment (testPlanHaskellSuites plan)
    NativeSuite suitePlan -> do
      configPath <- resolveTier0ConfigPath repoRoot
      case guardTestDelete repoRoot (DeleteGeneratedRunConfig configPath) of
        Left refusal -> failWith (renderTestRefusal refusal)
        Right _ -> do
          prepareExit <- ensureCanonicalOperatorBinary repoRoot environment
          case prepareExit of
            ExitSuccess ->
              runNativeSuite repoRoot environment (testPlanHaskellSuites plan) suitePlan
            failure@(ExitFailure _) -> pure failure

runLintFirst :: FilePath -> [(String, String)] -> IO ExitCode
runLintFirst repoRoot environment = do
  lintExit <- runCheckCode repoRoot
  case lintExit of
    ExitSuccess ->
      runCommandForExitCode
        Subprocess
          { subprocessPath = "cabal"
          , -- Sprint 5.30: match the canonical gate's region.
            subprocessArguments = ["build", "--builddir=.build", "all", "--enable-tests"]
          , subprocessEnvironment = Just environment
          , subprocessWorkingDirectory = Just repoRoot
          }
    failure@(ExitFailure _) -> pure failure

runHaskellSuites :: FilePath -> [(String, String)] -> [String] -> IO ExitCode
runHaskellSuites repoRoot environment suites = do
  unless (null suites) (writeOutputLine "Running Haskell test suites")
  foldM runSuite ExitSuccess suites
 where
  runSuite :: ExitCode -> String -> IO ExitCode
  runSuite failure@(ExitFailure _) _ = pure failure
  runSuite ExitSuccess suiteName =
    runCommandForExitCode
      Subprocess
        { subprocessPath = "cabal"
        , subprocessArguments =
            [ "test"
            , "--builddir=.build"
            , suiteName
            , "--test-show-details=direct"
            ]
        , subprocessEnvironment = Just environment
        , subprocessWorkingDirectory = Just repoRoot
        }

runNativeSuite :: FilePath -> [(String, String)] -> [String] -> NativeSuitePlan -> IO ExitCode
runNativeSuite repoRoot environment haskellSuites suitePlan = do
  bannerExit <- emitLineAction (phaseOneMessage suitePlan)
  case bannerExit of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess ->
      case nativeManagedAwsHarnessPolicyTier suitePlan of
        Nothing -> runNativeSuiteBody repoRoot environment haskellSuites suitePlan Nothing Nothing
        Just policyTier -> do
          -- Sprint 5.10: regenerate the binary-sibling `prodbox.dhall` from
          -- `test-secrets.dhall` + baked defaults (through the shared
          -- `configFromSetupInput` builder) BEFORE anything reads or validates
          -- the bootstrap config, so a freshly-generated skeleton runs `test all`
          -- without an interactive `config setup`. Idempotent / refuses to
          -- clobber a populated real config.
          regenExit <-
            runConfigRegenFromTestSecrets
              repoRoot
              policyTier
              (nativeSubstrate suitePlan)
          case regenExit of
            failure@(ExitFailure _) -> pure failure
            ExitSuccess -> runHarnessAfterConfig
 where
  runHarnessAfterConfig
    | nativeValidations suitePlan == [ValidationCascadeQualification] =
        case lookup cascadeQualificationCycleVariable environment of
          Nothing -> failWith (cascadeQualificationCycleVariable <> " must name the stable qualification cycle")
          Just label -> do
            observed <- cascadeQualificationResumeMode repoRoot (Text.pack label)
            case observed of
              Left detail -> failWith detail
              Right mode -> runCascadeQualificationPreparation mode runFreshHarness resumeCandidate
    | otherwise = runFreshHarness

  resumeCandidate =
    runNativeValidationWithCleanupScope
      Nothing
      Nothing
      Nothing
      (nativeSubstrate suitePlan)
      repoRoot
      environment
      ValidationCascadeQualification

  runFreshHarness = do
    -- Sprint 6.5: establish only the retained Authority/config floor before
    -- refreshing operational material. A full pre-reconcile would wait for
    -- Provider Worker deep readiness using the very credential this step
    -- must repair. After repair, the selected local readiness profile
    -- restores that strict gate before any Provider-backed prerequisite.
    --
    -- Every harness-tier suite takes this path. The credential is
    -- provisioned through the Credential Provisioner, which runs against
    -- the local cluster, whether or not the suite also bootstraps a
    -- runtime for its own body. A named suite such as @aws-iam@ once took
    -- the legacy host IAM setup, whose last step is a constant refusal,
    -- because the selector was the suite's own runtime-bootstrap flag.
    preReconcileExit <- runNativeHarnessBootstrapFloor repoRoot
    case preReconcileExit of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess ->
        -- The bootstrap floor has already submitted and read back the
        -- harness config proposal through the retained operator
        -- identity. Repeating it through the Gateway-lifetime harness
        -- identity would make recovery depend on a chart the
        -- interrupted restore may legitimately have removed.
        withHarnessCredentialLineage suitePlan environment $ \lineage -> do
          preparedBindings <- prepareHarnessResourceScopeBindings repoRoot suitePlan lineage
          case preparedBindings of
            Left detail -> failWith detail
            Right bindings ->
              runWithAwsHarnessCleanup
                repoRoot
                environment
                suitePlan
                lineage
                bindings
                ( \bodyScope ->
                    runSequentially
                      ( map
                          (runHarnessPreparation repoRoot suitePlan)
                          (harnessPreparationSteps (nativeValidations suitePlan))
                          ++ [ runNativeSuiteBody
                                 repoRoot
                                 environment
                                 haskellSuites
                                 suitePlan
                                 bodyScope
                                 (resourceScopeInviteMail bindings)
                             ]
                      )
                )

-- | The I/O boundary selecting fresh preparation or the already-registered
-- candidate. Its caller supplies the actual floor/install and validation arms.
runCascadeQualificationPreparation
  :: CascadeQualificationResumeMode -> IO ExitCode -> IO ExitCode -> IO ExitCode
runCascadeQualificationPreparation mode fresh resume = case mode of
  QualificationFresh -> fresh
  QualificationRegistered -> resume
  QualificationNative -> resume

-- | Run validation as a client of the lifecycle-owned, descriptor-bound
-- cleanup program.  Registration and claim happen before the body can perform
-- its first AWS mutation.  The lifecycle layer owns graph construction,
-- operation identities, closed dispatch, durable resumption, and the exact
-- node-state decision.
--
-- The Sprint 6.5 qualification candidate owns its own Credential Provisioner
-- retirement as one single-writer lifecycle before its local uninstall. Its
-- durable handoff carries the independently observed revoked-epoch confirmation.
-- Ordinary harness cleanup repairs the credential on
-- resume and retires it only after every node succeeds and the zone is known.
-- Unresolved cleanup preserves it for recovery and fails the suite.
runWithAwsHarnessCleanup
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> HarnessCredentialLineage
  -> ResourceScopeBindings
  -> (Maybe HarnessBodyScope -> IO ExitCode)
  -> IO ExitCode
runWithAwsHarnessCleanup repoRoot environment suitePlan lineage bindings body = do
  if nativeValidations suitePlan == [ValidationCascadeQualification]
    then do
      -- The qualification body's cascade is itself the sole registered
      -- cleanup writer.  Wrapping it in the ordinary per-run cleanup client
      -- would create a second claimed run over the same resources.
      established <- reconcileHarnessLifecycleProviderCredential repoRoot lineage
      candidateExit <- case established of
        failure@(ExitFailure _) -> pure failure
        ExitSuccess -> do
          runtimeExit <- runRke2Command repoRoot harnessPostCredentialRuntimeCommand
          case runtimeExit of
            failure@(ExitFailure _) -> pure failure
            ExitSuccess -> body Nothing
      case candidateExit of
        ExitSuccess -> do
          writeDiagnosticLine
            ( "Cascade qualification proved exact terminal cleanup of its registered program. "
                ++ "The Lifecycle-provider credential was retired and its revoked epoch "
                ++ "independently confirmed before the final local uninstall."
            )
          pure ExitSuccess
        failure@(ExitFailure _) -> do
          writeDiagnosticLine
            "Cascade qualification did not prove exact terminal cleanup; the recorded credential and host dispositions remain authoritative for recovery."
          pure failure
    else do
      driven <-
        runLifecycleTestHarnessCleanup
          LifecycleTestHarnessCleanupInputs
            { lifecycleTestHarnessRepositoryRoot = repoRoot
            , lifecycleTestHarnessSuiteId = harnessCleanupSuiteId suitePlan
            , lifecycleTestHarnessSelectedTargets =
                lifecycleCleanupTargetsForSuite suitePlan
            , lifecycleTestHarnessKubectlEnvironment = environment
            , lifecycleTestHarnessCredentialLineage = lineage
            , lifecycleTestHarnessResourceBindings = bindings
            , lifecycleTestHarnessRuntimeProfile =
                harnessRuntimeProfileForValidations (nativeValidations suitePlan)
            }
          (\scope -> body (Just scope))
      case driven of
        Left err ->
          failWith
            ( "Lifecycle-owned AWS harness cleanup failed: "
                ++ renderLifecycleTestHarnessCleanupError err
            )
        Right outcome -> do
          writeOutputLine
            (harnessCredentialDispositionLine (lifecycleTestHarnessCredentialDisposition outcome))
          if lifecycleTestHarnessCleanupSettled outcome
            then do
              case lifecycleTestHarnessCredentialDisposition outcome of
                HarnessCredentialRevoked -> pure ()
                HarnessCredentialPreservedForRecovery ->
                  writeDiagnosticLine
                    "Resource cleanup settled but credential retirement was not proven; rerun this harness command."
                HarnessCredentialRevocationUnresolved ->
                  writeDiagnosticLine
                    "Resource cleanup settled but credential retirement remains unresolved; rerun this harness command to recover through a fresh lineage."
              pure (lifecycleTestHarnessCleanupExitCode outcome)
            else do
              writeDiagnosticLine
                ( "Lifecycle-owned AWS harness cleanup remains incomplete; preserving "
                    ++ "operational credentials for recovery. Results: "
                    ++ show (lifecycleTestHarnessCleanupLifecycleResults outcome)
                    ++ "; zone disposition: "
                    ++ show (lifecycleTestHarnessCleanupZoneDisposition outcome)
                )
              pure (ExitFailure 1)

-- | The suite id the cleanup client builds its run ids from, which it uses to
-- adopt a live run an earlier invocation left (Sprint 5.53). The two substrates
-- run the same suite under one 'nativeSuiteId' (@all@ is @all@ on both), so a
-- run the home invocation left unfinished would be adopted by the AWS one, and
-- its registered targets and cleanup would be applied to the wrong substrate.
-- The home substrate keeps its id, so the runs already on record keep their
-- identity; the AWS substrate's carries a prefix no suite id begins with, and
-- 'Prodbox.Test.LifecycleCleanupClient.runIdBelongsTo' then reads the two as
-- different suites.
harnessCleanupSuiteId :: NativeSuitePlan -> Text.Text
harnessCleanupSuiteId suitePlan = case nativeSubstrate suitePlan of
  SubstrateHomeLocal -> suiteId
  SubstrateAws -> "aws-substrate-" <> suiteId
 where
  suiteId = Text.pack (nativeSuiteId suitePlan)

harnessCredentialDispositionLine :: HarnessCredentialDisposition -> String
harnessCredentialDispositionLine disposition =
  "OPERATIONAL_CREDENTIAL_DISPOSITION=" ++ case disposition of
    HarnessCredentialRevoked -> "revoked"
    HarnessCredentialPreservedForRecovery -> "preserved-for-recovery"
    HarnessCredentialRevocationUnresolved -> "unresolved"

-- | Fresh command-boundary entropy separates this invocation from every
-- completed install, including an invocation that adopts an older cleanup run.
withHarnessCredentialLineage
  :: NativeSuitePlan
  -> [(String, String)]
  -> (HarnessCredentialLineage -> IO ExitCode)
  -> IO ExitCode
withHarnessCredentialLineage suitePlan environment action = do
  nonceResult <- try (getRandomBytes 32 :: IO ByteString) :: IO (Either IOException ByteString)
  case nonceResult of
    Left _ -> failWith "Cannot allocate a fresh harness credential lineage; retry this command."
    Right nonce -> case mkHarnessCredentialLineage (harnessCredentialOperationScope suitePlan environment) nonce of
      Left err -> failWith ("Invalid harness credential lineage: " ++ show err)
      Right lineage -> action lineage

harnessCredentialOperationScope
  :: NativeSuitePlan
  -> [(String, String)]
  -> Text.Text
harnessCredentialOperationScope suitePlan environment =
  Text.intercalate
    ":"
    ( harnessCleanupSuiteId suitePlan
        : case lookup cascadeQualificationCycleVariable environment of
          Nothing -> []
          Just cycleLabel -> [Text.pack cycleLabel]
    )

-- | Exact registry keys one suite may create. A DNS-only suite selects only
-- its hosted-zone family, so exact stack-generation selection is never asked
-- to invent unopened stack series. Stack-capable suites select the complete
-- per-run projection because EKS provisioning can leave storage, DNS01, IAM,
-- and load-balancer-controller families even when a later step fails.
lifecycleCleanupTargetsForSuite :: NativeSuitePlan -> [RegisteredResourceKey]
lifecycleCleanupTargetsForSuite suitePlan =
  stackTargets
    ++ [SesInviteMailObjectsKey | ValidationKeycloakInvite `elem` nativeValidations suitePlan]
    ++ [ HomeDns01ChallengeRecordKey
       | nativeSubstrate suitePlan == SubstrateHomeLocal
           && ( nativeRequiresSupportedRuntimeBootstrap suitePlan
                  || nativeRequiresSupportedRuntimePostflight suitePlan
              )
       ]
 where
  stackTargets
    | nativeValidations suitePlan == [ValidationAwsLifecycle] =
        lifecycleExerciseCleanupTargets AwsStackCycles
    | nativeMayProvisionAwsStackGenerations suitePlan =
        [ AwsEksKey
        , AwsEksSubzoneKey
        , AwsTestKey
        , AwsEbsPerRunTestKey
        , AwsDnsValidationZoneKey
        , AwsDns01ChallengeRecordKey
        , AwsEksIamRoleFamilyKey
        , AwsEksLoadBalancerControllerFamilyKey
        , AwsEksVpcCniInterfacesKey
        , AwsTestVpcCniInterfacesKey
        , AwsEksClusterSecurityGroupsKey
        , AwsTestCanarySecurityGroupsKey
        ]
    | ValidationDnsAws `elem` nativeValidations suitePlan =
        [AwsDnsValidationZoneKey]
    | otherwise = []

nativeMayProvisionPerRunAwsStacks :: NativeSuitePlan -> Bool
nativeMayProvisionPerRunAwsStacks suitePlan =
  nativeMayProvisionAwsStackGenerations suitePlan
    || any validationMayProvisionPerRunAwsStacks (nativeValidations suitePlan)

nativeMayProvisionAwsStackGenerations :: NativeSuitePlan -> Bool
nativeMayProvisionAwsStackGenerations suitePlan =
  nativeRequiresSupportedRuntimePostflight suitePlan
    || (nativeSubstrate suitePlan == SubstrateAws && nativeRequiresSupportedRuntimeBootstrap suitePlan)
    || any validationMayProvisionAwsStackGeneration (nativeValidations suitePlan)

validationMayProvisionPerRunAwsStacks :: NativeValidation -> Bool
validationMayProvisionPerRunAwsStacks validation =
  case validation of
    ValidationDnsAws -> True
    _ -> validationMayProvisionAwsStackGeneration validation

validationMayProvisionAwsStackGeneration :: NativeValidation -> Bool
validationMayProvisionAwsStackGeneration validation =
  case validation of
    ValidationAwsEks -> True
    ValidationAwsLifecycle -> True
    ValidationPulumi -> True
    ValidationHaRke2Aws -> True
    ValidationEksVolumeRebind -> True
    ValidationCascadeQualification -> True
    _ -> False

runNativeSuiteBody
  :: FilePath
  -> [(String, String)]
  -> [String]
  -> NativeSuitePlan
  -> Maybe HarnessBodyScope
  -> Maybe InviteMailScope
  -> IO ExitCode
runNativeSuiteBody repoRoot environment haskellSuites suitePlan bodyScope inviteBinding = do
  initialPrerequisitesExit <- runPhaseOneInitialPrerequisites repoRoot suitePlan
  case initialPrerequisitesExit of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess -> do
      recorderResult <- prepareGatewayRuntimeStabilityRecorder repoRoot suitePlan
      case recorderResult of
        Left err -> failWith err
        Right maybeGatewayStability -> do
          runbookExit <-
            runSequentially (runbookActions repoRoot environment suitePlan)
          case runbookExit of
            failure@(ExitFailure _) -> pure failure
            ExitSuccess -> do
              baselineExit <-
                recordGatewayRuntimeStabilityIfPresent
                  repoRoot
                  suitePlan
                  maybeGatewayStability
              case baselineExit of
                failure@(ExitFailure _) -> pure failure
                ExitSuccess ->
                  runSuiteWithGatewayRuntimeMonitor
                    repoRoot
                    environment
                    haskellSuites
                    suitePlan
                    bodyScope
                    inviteBinding
                    maybeGatewayStability

runSuiteWithGatewayRuntimeMonitor
  :: FilePath
  -> [(String, String)]
  -> [String]
  -> NativeSuitePlan
  -> Maybe HarnessBodyScope
  -> Maybe InviteMailScope
  -> Maybe GatewayRuntimeStabilityRecorder
  -> IO ExitCode
runSuiteWithGatewayRuntimeMonitor repoRoot environment haskellSuites suitePlan bodyScope inviteBinding maybeRecorder =
  case (nativeSubstrate suitePlan, maybeRecorder) of
    (SubstrateHomeLocal, Just recorder) ->
      withGatewayRuntimeMonitorExit repoRoot suitePlan recorder $ \monitor ->
        runBootstrapAndRemaining (Just recorder) (Just monitor)
    -- The monitor-private EKS kubeconfig cannot be materialized until the AWS
    -- bootstrap has created the target.  Its compiled gateway reconcile takes
    -- the first point sample; the continuous observer starts immediately
    -- afterward and spans every deferred prerequisite, validation, and
    -- postflight action.
    (SubstrateAws, Just recorder) -> do
      bootstrapExit <- runBootstrap (Just recorder) Nothing
      case bootstrapExit of
        failure@(ExitFailure _) -> pure failure
        ExitSuccess ->
          withGatewayRuntimeMonitorExit repoRoot suitePlan recorder $ \monitor ->
            runAwsPostGatewayBootstrapAndRemaining recorder monitor
    (_, Nothing) -> runBootstrapAndRemaining Nothing Nothing
 where
  runBootstrap maybeStability maybeMonitor =
    runSequentially
      ( supportedRuntimeBootstrapActions
          repoRoot
          environment
          suitePlan
          maybeStability
          maybeMonitor
      )

  runBootstrapAndRemaining maybeStability maybeMonitor = do
    bootstrapExit <- runBootstrap maybeStability maybeMonitor
    case bootstrapExit of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess -> runRemaining maybeStability maybeMonitor

  runAwsPostGatewayBootstrapAndRemaining recorder monitor = do
    postGatewayBootstrapExit <-
      runAwsSubstratePostGatewayBootstrap repoRoot environment suitePlan
    case postGatewayBootstrapExit of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess -> runRemaining (Just recorder) (Just monitor)

  runRemaining maybeStability maybeMonitor = do
    deferredPrerequisitesExit <-
      runPhaseOneDeferredPrerequisites repoRoot suitePlan
    case deferredPrerequisitesExit of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess ->
        runPhaseTwo
          repoRoot
          environment
          haskellSuites
          suitePlan
          bodyScope
          inviteBinding
          maybeStability
          maybeMonitor

withGatewayRuntimeMonitorExit
  :: FilePath
  -> NativeSuitePlan
  -> GatewayRuntimeStabilityRecorder
  -> (GatewayRuntimeStabilityMonitor -> IO ExitCode)
  -> IO ExitCode
withGatewayRuntimeMonitorExit repoRoot suitePlan recorder action = do
  result <-
    withGatewayRuntimeStabilityMonitor
      (nativeSubstrate suitePlan)
      repoRoot
      recorder
      action
  case result of
    Left err -> failWith ("start gateway runtime-stability monitor: " ++ err)
    Right exitCode -> pure exitCode

prepareGatewayRuntimeStabilityRecorder
  :: FilePath
  -> NativeSuitePlan
  -> IO (Either String (Maybe GatewayRuntimeStabilityRecorder))
prepareGatewayRuntimeStabilityRecorder repoRoot suitePlan =
  if ValidationGatewayPods `elem` nativeValidations suitePlan
    then fmap (fmap Just) (newGatewayRuntimeStabilityRecorder (nativeSubstrate suitePlan) repoRoot)
    else pure (Right Nothing)

recordGatewayRuntimeStabilityIfPresent
  :: FilePath
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> IO ExitCode
recordGatewayRuntimeStabilityIfPresent _ _ Nothing = pure ExitSuccess
recordGatewayRuntimeStabilityIfPresent repoRoot suitePlan (Just recorder) =
  case nativeSubstrate suitePlan of
    SubstrateHomeLocal ->
      recordGatewayRuntimeStabilitySample
        SubstrateHomeLocal
        repoRoot
        recorder
    -- The per-run EKS target does not exist until the AWS bootstrap below;
    -- its first authoritative sample is taken after the compiled gateway
    -- reconcile step in that target plan.
    SubstrateAws -> pure ExitSuccess

runPhaseTwo
  :: FilePath
  -> [(String, String)]
  -> [String]
  -> NativeSuitePlan
  -> Maybe HarnessBodyScope
  -> Maybe InviteMailScope
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> IO ExitCode
runPhaseTwo repoRoot environment haskellSuites suitePlan bodyScope inviteBinding maybeGatewayStability maybeGatewayMonitor = do
  phaseTwoExit <- emitLineAction phaseTwoMessage
  case phaseTwoExit of
    failure@(ExitFailure _) -> pure failure
    ExitSuccess -> do
      haskellExit <- runHaskellSuites repoRoot environment haskellSuites
      case haskellExit of
        failure@(ExitFailure _) -> pure failure
        ExitSuccess -> do
          validationsExit <-
            runNativeValidations
              repoRoot
              environment
              suitePlan
              bodyScope
              inviteBinding
              maybeGatewayStability
              maybeGatewayMonitor
          case validationsExit of
            failure@(ExitFailure _) -> pure failure
            ExitSuccess -> do
              postflightExit <-
                runSequentially
                  ( supportedRuntimePostflightActions
                      repoRoot
                      environment
                      suitePlan
                      maybeGatewayStability
                      maybeGatewayMonitor
                  )
              case postflightExit of
                failure@(ExitFailure _) -> pure failure
                ExitSuccess ->
                  runFinalGatewayRuntimeStabilityGate
                    repoRoot
                    suitePlan
                    maybeGatewayStability

runFinalGatewayRuntimeStabilityGate
  :: FilePath
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> IO ExitCode
runFinalGatewayRuntimeStabilityGate _ _ Nothing = pure ExitSuccess
runFinalGatewayRuntimeStabilityGate repoRoot suitePlan (Just recorder)
  | nativeRequiresSupportedRuntimePostflight suitePlan =
      runGatewayRuntimeStabilityGate
        (nativeSubstrate suitePlan)
        repoRoot
        recorder
  | otherwise = pure ExitSuccess

runSequentially :: [IO ExitCode] -> IO ExitCode
runSequentially = foldM step ExitSuccess
 where
  step :: ExitCode -> IO ExitCode -> IO ExitCode
  step failure@(ExitFailure _) _ = pure failure
  step ExitSuccess action = action

emitLineAction :: String -> IO ExitCode
emitLineAction message = writeOutputLine message >> pure ExitSuccess

runbookActions :: FilePath -> [(String, String)] -> NativeSuitePlan -> [IO ExitCode]
runbookActions repoRoot environment suitePlan =
  case integrationRunbookCommandArgs suitePlan of
    [] -> []
    commands ->
      emitLineAction phaseOnePointFiveMessage
        : map (runRunbookCommand repoRoot environment) commands

-- | Sprint 5.30: a runbook step that fails says which step and with what code.
--
-- It used to return the child's exit code bare, so a failing @cluster
-- reconcile@ ended the run with no line of its own. When the child also fails
-- quietly the whole run reports nothing at all — the operator sees the phase
-- banner and then an exit status, which is the response-obligation defect of
-- chaos_hardening_doctrine.md at 583443f, section 23
-- in the runbook rather than on a socket. The step cannot supply the child's
-- reason, but it can always supply its own.
runRunbookCommand :: FilePath -> [(String, String)] -> [String] -> IO ExitCode
runRunbookCommand repoRoot environment cliArgs = do
  exitCode <- runNativeCliCommandForExitCode repoRoot environment cliArgs
  case exitCode of
    ExitSuccess -> pure exitCode
    ExitFailure code -> do
      writeDiagnosticLine
        ( "Integration runbook step failed: prodbox "
            ++ unwords cliArgs
            ++ " (exit "
            ++ show code
            ++ ")"
        )
      pure exitCode

integrationRunbookCommandArgs :: NativeSuitePlan -> [[String]]
integrationRunbookCommandArgs suitePlan
  | not (nativeRequiresIntegrationRunbook suitePlan) = []
  | nativeValidations suitePlan == [ValidationSealedVault] = [["cluster", "reconcile"]]
  | nativeValidations suitePlan == [ValidationPulsarBroker] = [["cluster", "reconcile"]]
  | otherwise = [["cluster", "reconcile", "--with-edge"]]

supportedRuntimeBootstrapActions
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> [IO ExitCode]
supportedRuntimeBootstrapActions repoRoot environment suitePlan maybeGatewayStability maybeGatewayMonitor =
  if nativeRequiresSupportedRuntimeBootstrap suitePlan
    then
      let reconcileActions =
            if supportedRuntimeBootstrapNeedsReconcile suitePlan
              then
                plannedHomeGatewayReconcileActions
                  repoRoot
                  environment
                  suitePlan
                  maybeGatewayStability
                  maybeGatewayMonitor
              else []
       in [emitLineAction phaseOnePointSixMessage]
            ++ reconcileActions
            ++ restoreCycleActions
              repoRoot
              environment
              (supportedRuntimeBootstrapRestorePlan suitePlan)
              (nativeSubstrate suitePlan)
              maybeGatewayStability
              maybeGatewayMonitor
            ++ awsSubstrateBootstrapActions
              repoRoot
              environment
              suitePlan
              maybeGatewayStability
    else []

supportedRuntimeBootstrapNeedsReconcile :: NativeSuitePlan -> Bool
supportedRuntimeBootstrapNeedsReconcile suitePlan =
  nativeRequiresSupportedRuntimeBootstrap suitePlan
    && not (nativeRequiresIntegrationRunbook suitePlan)

-- | The pre-credential bootstrap floor deliberately stops before Provider
-- Worker readiness because that role consumes the credential being repaired.
-- Once repair succeeds, every harness-tier suite re-enters the ordinary
-- local-only reconcile graph so the Provider Service and its deep readiness
-- are proved before any @aws_credentials_valid@ prerequisite can call it.
supportedRuntimeBootstrapRestorePlan :: NativeSuitePlan -> RestoreCyclePlan
supportedRuntimeBootstrapRestorePlan suitePlan =
  buildRestoreCyclePlan SubstrateHomeLocal retainedSesRequirement
 where
  retainedSesRequirement =
    case nativeSubstrate suitePlan of
      SubstrateHomeLocal ->
        retainedSesRequirementForValidations (nativeValidations suitePlan)
      -- The home bootstrap remains the retained control-plane authority for
      -- an AWS suite, but its workload secret target is EKS.  Project the one
      -- capability-derived preparation fragment into the AWS restore below.
      SubstrateAws -> SesNotRequired

supportedRuntimePostflightRestorePlan :: NativeSuitePlan -> RestoreCyclePlan
supportedRuntimePostflightRestorePlan _ =
  buildRestoreCyclePlan SubstrateHomeLocal SesNotRequired

restoreCycleActions
  :: FilePath
  -> [(String, String)]
  -> RestoreCyclePlan
  -> Substrate
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> [IO ExitCode]
restoreCycleActions repoRoot environment restorePlan observedSubstrate maybeGatewayStability maybeGatewayMonitor =
  [ runDerivedRestoreGraph
      repoRoot
      environment
      restorePlan
      observedSubstrate
      maybeGatewayStability
      maybeGatewayMonitor
  ]

-- | Sprint 5.20: drive the restore cycle from the derived 'RestoreGraph' total
-- executor instead of a fail-fast fold over the flat step list. Every node whose
-- dependencies are satisfiable runs; a node whose @RequiresSuccess@ dependency
-- failed is recorded as blocked rather than silently discarding every later step.
-- The @F-RESTORE@ fix is structural: each app-chart restoration @RequiresSuccess@
-- only the gateway restoration (never the retained-SES node), so a retained-SES
-- failure can no longer take an independent chart down with it. The whole cycle
-- is one action so that the surrounding suite fold still fails fast AFTER a failed
-- restore, while the restore INTERNALLY runs to completion and reports the
-- aggregate. The per-node dispatch reuses 'restoreCycleStepActionWithGatewayStability'
-- verbatim, preserving the runtime-stability recorder bracketing around the
-- gateway delete/reconcile nodes.
runDerivedRestoreGraph
  :: FilePath
  -> [(String, String)]
  -> RestoreCyclePlan
  -> Substrate
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> IO ExitCode
runDerivedRestoreGraph repoRoot environment restorePlan observedSubstrate maybeGatewayStability maybeGatewayMonitor = do
  report <- runRestoreGraphWith runNode graph
  projectRestoreReport report
 where
  graph = buildRestoreGraphForPlan restorePlan
  runNode nodeId =
    case find ((== nodeId) . restoreCycleStepNodeId) (restoreCycleSteps restorePlan) of
      -- Coverage is a proven bijection (RestoreGraphSuite: the plan's step
      -- node-ids equal the graph's node ids), so a miss is a construction bug,
      -- surfaced as an explicit failure rather than a silently skipped node.
      Nothing -> pure (Left (ExitFailure 3))
      Just restoreStep -> do
        code <-
          restoreCycleStepActionWithGatewayStability
            repoRoot
            environment
            (restoreCycleSubstrate restorePlan)
            observedSubstrate
            maybeGatewayStability
            maybeGatewayMonitor
            restoreStep
        pure $ case code of
          ExitSuccess -> Right ()
          failure@(ExitFailure _) -> Left failure

-- | Project the aggregate 'RestoreReport' into one suite exit code. On any
-- failed or blocked node, the full per-node outcome table is written so the
-- aggregate failure (primary failure plus every independent node that still ran)
-- is visible, and the first node failure's exit code is returned.
projectRestoreReport :: RestoreReport ExitCode -> IO ExitCode
projectRestoreReport report
  | null (restoreReportFailed report) && null (restoreReportBlocked report) =
      pure ExitSuccess
  | otherwise = do
      writeOutputLine (renderRestoreReportSummary report)
      pure (aggregateRestoreExit report)

renderRestoreReportSummary :: RestoreReport ExitCode -> String
renderRestoreReportSummary report =
  unlines
    ( "Restore graph aggregate report (total executor; no step silently discarded):"
        : [ "  " ++ show (restoreResultNode result) ++ " -> " ++ describe (restoreResultOutcome result)
          | result <- restoreReportResults report
          ]
    )
 where
  describe NodeSucceeded = "succeeded"
  describe (NodeFailed code) = "FAILED (" ++ show code ++ ")"
  describe (NodeBlocked blockers) = "BLOCKED by " ++ show blockers

aggregateRestoreExit :: RestoreReport ExitCode -> ExitCode
aggregateRestoreExit report =
  case [code | result <- restoreReportResults report, NodeFailed code <- [restoreResultOutcome result]] of
    (code : _) -> code
    [] -> if null (restoreReportBlocked report) then ExitSuccess else ExitFailure 1

restoreCycleStepActionWithGatewayStability
  :: FilePath
  -> [(String, String)]
  -> Substrate
  -> Substrate
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> RestoreCycleStep
  -> IO ExitCode
restoreCycleStepActionWithGatewayStability repoRoot environment restoreSubstrate observedSubstrate maybeRecorder maybeMonitor restoreStep
  | restoreSubstrate /= observedSubstrate
      || not (restoreStepResetsGatewayHealthyWindow restoreStep) =
      restoreCycleStepAction repoRoot environment restoreSubstrate restoreStep
  | otherwise =
      case (maybeRecorder, restoreStep) of
        (Just recorder, RestoreDeleteChart RestoreChartGateway) ->
          runSequentially
            [ pauseGatewayRuntimeMonitorIfPresent maybeMonitor
            , recordGatewayRuntimeStabilitySample observedSubstrate repoRoot recorder
            , resetGatewayRuntimeStabilityHealthyWindow recorder >> pure ExitSuccess
            , restoreCycleStepAction repoRoot environment restoreSubstrate restoreStep
            ]
        (Just recorder, RestoreReconcileChart RestoreChartGateway) ->
          runSequentially
            [ resetGatewayRuntimeStabilityHealthyWindow recorder >> pure ExitSuccess
            , restoreCycleStepAction repoRoot environment restoreSubstrate restoreStep
            , recordGatewayRuntimeStabilitySample observedSubstrate repoRoot recorder
            , resumeGatewayRuntimeMonitorIfPresent maybeMonitor
            ]
        _ -> restoreCycleStepAction repoRoot environment restoreSubstrate restoreStep

pauseGatewayRuntimeMonitorIfPresent
  :: Maybe GatewayRuntimeStabilityMonitor -> IO ExitCode
pauseGatewayRuntimeMonitorIfPresent Nothing = pure ExitSuccess
pauseGatewayRuntimeMonitorIfPresent (Just monitor) =
  pauseGatewayRuntimeStabilityMonitor monitor >> pure ExitSuccess

resumeGatewayRuntimeMonitorIfPresent
  :: Maybe GatewayRuntimeStabilityMonitor -> IO ExitCode
resumeGatewayRuntimeMonitorIfPresent Nothing = pure ExitSuccess
resumeGatewayRuntimeMonitorIfPresent (Just monitor) =
  resumeGatewayRuntimeStabilityMonitor monitor >> pure ExitSuccess

refreshGatewayRuntimeMonitorIfPresent
  :: Maybe GatewayRuntimeStabilityMonitor -> IO ExitCode
refreshGatewayRuntimeMonitorIfPresent Nothing = pure ExitSuccess
refreshGatewayRuntimeMonitorIfPresent (Just monitor) =
  refreshGatewayRuntimeStabilityMonitor monitor >> pure ExitSuccess

plannedHomeGatewayReconcileActions
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> [IO ExitCode]
plannedHomeGatewayReconcileActions repoRoot environment suitePlan maybeRecorder maybeMonitor =
  case (nativeSubstrate suitePlan, maybeRecorder) of
    (SubstrateHomeLocal, Just recorder) ->
      [ pauseGatewayRuntimeMonitorIfPresent maybeMonitor
      , recordGatewayRuntimeStabilitySample SubstrateHomeLocal repoRoot recorder
      , resetGatewayRuntimeStabilityHealthyWindow recorder >> pure ExitSuccess
      , reconcile
      , recordGatewayRuntimeStabilitySample SubstrateHomeLocal repoRoot recorder
      , resumeGatewayRuntimeMonitorIfPresent maybeMonitor
      ]
    _ -> [reconcile]
 where
  reconcile =
    runNativeCliCommandForExitCode
      repoRoot
      environment
      ["cluster", "reconcile", "--with-edge"]

restoreCycleStepAction
  :: FilePath -> [(String, String)] -> Substrate -> RestoreCycleStep -> IO ExitCode
restoreCycleStepAction repoRoot environment substrate restoreStep =
  case restoreStep of
    RestoreDeleteChart chart ->
      runNativeCliCommandForExitCode
        repoRoot
        environment
        (restoreChartCommandArgs substrate "delete" chart ["--yes"])
    RestoreEnsureGatewayMinioBootstrap ->
      runSequentially
        [ ensureBootstrapImagesSeeded substrate repoRoot
        , ensureGatewayMinioBootstrap repoRoot
        ]
    RestoreReconcileChart chart ->
      runNativeCliCommandForExitCode
        repoRoot
        environment
        (restoreChartCommandArgs substrate "reconcile" chart [])
    RestorePrepareRetainedSes preparationPlan ->
      prepareRetainedSesForSubstrate
        repoRoot
        environment
        substrate
        preparationPlan
    RestoreWaitForPublicEdge ->
      runWaitForPublicEdgeReady
        repoRoot
        environment
        substrate
        publicEdgeReadyAttempts
        publicEdgeReadyDelayMicroseconds

restoreChartCommandArgs :: Substrate -> String -> RestoreChart -> [String] -> [String]
restoreChartCommandArgs substrate commandName chart trailingArguments =
  ["charts", commandName, restoreChartId chart]
    ++ trailingArguments
    ++ case substrate of
      SubstrateHomeLocal -> []
      SubstrateAws -> ["--substrate", substrateId substrate]

-- | AWS-substrate-specific bootstrap: provision the per-run AWS Pulumi
-- stacks and deploy the AWS chart set so substrate-aware validations
-- (@charts-vscode --substrate aws@, @public-edge --substrate aws@, the
-- cert-manager DNS01 ACME @ClusterIssuer@) can reach EKS, read the Route
-- 53 subzone's hosted-zone ID, and talk to the validation EC2 nodes. The
-- substrate-platform install in
-- 'Prodbox.Lib.AwsSubstratePlatform.ensureAwsSubstratePlatformRuntime'
-- documents the Pulumi stacks as preconditions; the test harness owns the
-- provisioning per [CLAUDE.md "AWS Substrate Provisioning
-- Ownership"](../../CLAUDE.md). Idempotent: every @prodbox aws stack
-- <stack> reconcile@ entrypoint uses Pulumi's standard @up@ semantics, and
-- every chart reconcile uses Helm's upgrade/install path.
--
-- The canonical validation order (@canonicalNativeValidations@ in
-- 'Prodbox.TestPlan') puts @charts-vscode@ first and @aws-eks@ /
-- @ha-rke2-aws@ much later. On the home substrate that ordering is fine
-- because @charts-vscode@ runs against the local cluster brought up by
-- 'supportedRuntimeBootstrapActions'. On the AWS substrate
-- @charts-vscode@ needs EKS already provisioned, so we provision aws-eks
-- (and aws-test for the HA-RKE2 validation) here in the bootstrap rather
-- than waiting for the validation-driven path.
awsSubstrateBootstrapActions
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> [IO ExitCode]
awsSubstrateBootstrapActions repoRoot environment suitePlan maybeGatewayStability =
  case (nativeSubstrate suitePlan, cascadeQualificationBootstrapMode environment suitePlan) of
    (SubstrateHomeLocal, _) -> []
    (SubstrateAws, CascadeQualificationRecoverExisting) ->
      [ emitLineAction
          "Cascade qualification recovery mode: fresh AWS substrate provisioning is skipped; the candidate consumes existing registered and residual state."
      ]
    (SubstrateAws, CascadeQualificationProvisionFresh) ->
      [ runAwsSubstrateBootstrap
          repoRoot
          environment
          suitePlan
          maybeGatewayStability
      ]

-- | A recovery-labelled qualification cycle is an explicit escape from the
-- fresh-substrate bootstrap, not from the typed cleanup graph.  It exists for
-- the topology where an interrupted/older generation owns deterministic AWS
-- names and would therefore make a fresh Pulumi create fail before the private
-- candidate could recover it.  Ordinary pre/post qualification cycles retain
-- the full substrate provisioning path.
data CascadeQualificationBootstrapMode
  = CascadeQualificationProvisionFresh
  | CascadeQualificationRecoverExisting
  deriving (Eq, Show)

cascadeQualificationBootstrapMode
  :: [(String, String)]
  -> NativeSuitePlan
  -> CascadeQualificationBootstrapMode
cascadeQualificationBootstrapMode environment suitePlan
  | nativeValidations suitePlan == [ValidationCascadeQualification]
  , Just cycleLabel <- lookup cascadeQualificationCycleVariable environment
  , Just recoveryIdentity <- stripPrefix "recovery-" cycleLabel
  , not (null recoveryIdentity) =
      CascadeQualificationRecoverExisting
  | otherwise = CascadeQualificationProvisionFresh

runAwsSubstrateBootstrap
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> IO ExitCode
runAwsSubstrateBootstrap repoRoot environment suitePlan maybeGatewayStability =
  case awsSubstrateStackCommandArgs suitePlan of
    [] -> pure ExitSuccess
    subzoneCommand : remainingStackCommands -> do
      subzoneExit <- runNativeCliCommandForExitCode repoRoot environment subzoneCommand
      case subzoneExit of
        failure@(ExitFailure _) -> pure failure
        ExitSuccess ->
          -- Sprint 7.13: the subzone Pulumi stack is now provisioned, so
          -- every child `prodbox` process resolves
          -- `aws_substrate.hosted_zone_id` from settings or the live
          -- aws-eks-subzone Pulumi output via
          -- `Prodbox.PublicEdge.resolveSubstrateHostedZoneId`. No
          -- `PRODBOX_AWS_SUBSTRATE_HOSTED_ZONE_ID` env var is set or read
          -- (config_doctrine.md at 583443f, section 10, no `PRODBOX_*` config reads).
          runSequentially
            ( map
                (runNativeCliCommandForExitCode repoRoot environment)
                remainingStackCommands
                ++ map
                  ( awsSubstrateBootstrapRestoreStepActionWithGatewayStability
                      repoRoot
                      environment
                      maybeGatewayStability
                  )
                  restoreStepsBeforeMonitor
            )
 where
  restoreStepsBeforeMonitor =
    case maybeGatewayStability of
      Nothing -> awsSubstrateBootstrapRestoreSteps suitePlan
      Just _ -> awsSubstrateBootstrapPreMonitorSteps suitePlan

runAwsSubstratePostGatewayBootstrap
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> IO ExitCode
runAwsSubstratePostGatewayBootstrap repoRoot environment suitePlan =
  case nativeSubstrate suitePlan of
    SubstrateHomeLocal -> pure ExitSuccess
    SubstrateAws ->
      runSequentially
        ( map
            (awsSubstrateBootstrapRestoreStepAction repoRoot environment)
            (awsSubstrateBootstrapPostMonitorSteps suitePlan)
        )

splitAwsSubstrateBootstrapAtGateway
  :: [RestoreCycleStep]
  -> ([RestoreCycleStep], [RestoreCycleStep])
splitAwsSubstrateBootstrapAtGateway = go []
 where
  go before [] = (reverse before, [])
  go before (restoreStep : remaining) =
    case restoreStep of
      RestoreReconcileChart RestoreChartGateway ->
        (reverse (restoreStep : before), remaining)
      _ -> go (restoreStep : before) remaining

awsSubstrateBootstrapPreMonitorSteps :: NativeSuitePlan -> [RestoreCycleStep]
awsSubstrateBootstrapPreMonitorSteps suitePlan =
  fst
    ( splitAwsSubstrateBootstrapAtGateway
        (awsSubstrateBootstrapRestoreSteps suitePlan)
    )

awsSubstrateBootstrapPostMonitorSteps :: NativeSuitePlan -> [RestoreCycleStep]
awsSubstrateBootstrapPostMonitorSteps suitePlan =
  snd
    ( splitAwsSubstrateBootstrapAtGateway
        (awsSubstrateBootstrapRestoreSteps suitePlan)
    )

awsSubstrateBootstrapRestoreStepActionWithGatewayStability
  :: FilePath
  -> [(String, String)]
  -> Maybe GatewayRuntimeStabilityRecorder
  -> RestoreCycleStep
  -> IO ExitCode
awsSubstrateBootstrapRestoreStepActionWithGatewayStability repoRoot environment maybeRecorder restoreStep =
  case (maybeRecorder, restoreStep) of
    (Just recorder, RestoreReconcileChart RestoreChartGateway) ->
      runSequentially
        [ resetGatewayRuntimeStabilityHealthyWindow recorder >> pure ExitSuccess
        , awsSubstrateBootstrapRestoreStepAction repoRoot environment restoreStep
        , recordGatewayRuntimeStabilitySample SubstrateAws repoRoot recorder
        ]
    _ -> awsSubstrateBootstrapRestoreStepAction repoRoot environment restoreStep

awsSubstrateBootstrapRestoreStepAction
  :: FilePath -> [(String, String)] -> RestoreCycleStep -> IO ExitCode
awsSubstrateBootstrapRestoreStepAction repoRoot environment restoreStep =
  case restoreStep of
    RestoreReconcileChart chart ->
      runNativeCliCommandForExitCode
        repoRoot
        environment
        (restoreChartCommandArgs SubstrateAws "reconcile" chart [])
    RestorePrepareRetainedSes preparationPlan ->
      prepareRetainedSesForSubstrate
        repoRoot
        environment
        SubstrateAws
        preparationPlan
    RestoreDeleteChart _ -> unsupportedProjectionStep
    RestoreEnsureGatewayMinioBootstrap -> unsupportedProjectionStep
    RestoreWaitForPublicEdge -> unsupportedProjectionStep
 where
  unsupportedProjectionStep =
    failWith
      ( "AWS substrate bootstrap restore projection admitted unsupported step: "
          ++ show restoreStep
      )

-- | Interpret the one atomic retained-SES marker against the selected
-- workload target.  The long-lived home checkpoint authority and the target
-- secret sink stay distinct typed values all the way into the Phase 4.47
-- fenced transaction; no kube context or gateway environment selects either.
prepareRetainedSesForSubstrate
  :: FilePath
  -> [(String, String)]
  -> Substrate
  -> RetainedSesPreparationPlan
  -> IO ExitCode
prepareRetainedSesForSubstrate repoRoot _environment substrate preparationPlan = do
  authorityResult <- resolveLongLivedCheckpointAuthority repoRoot
  case authorityResult of
    Left err -> failWith err
    Right authority ->
      case substrate of
        SubstrateHomeLocal -> prepareHome authority
        SubstrateAws -> prepareAws authority
 where
  prepareHome authority =
    case AwsSesStack.awsSesTargetSesSmtpSink (checkpointAuthorityClusterId authority) of
      Left err -> failWith err
      Right target ->
        prepareRetainedSesAtTarget
          repoRoot
          preparationPlan
          RetainedSesPreparationInputs
            { retainedSesCheckpointAuthority = authority
            , retainedSesTargetSecretSink = target
            }

  -- The selected substrate kubeconfig scopes the role-specific Target Agent
  -- Service transport. The retained home Authority carries only the committed
  -- target intent/ciphertext receipts; no Gateway path participates.
  prepareAws authority =
    case AwsSesStack.awsSesTargetSesSmtpSink (Text.pack awsEksCanonicalClusterName) of
      Left err -> failWith err
      Right target ->
        prepareRetainedSesAtTarget
          repoRoot
          preparationPlan
          RetainedSesPreparationInputs
            { retainedSesCheckpointAuthority = authority
            , retainedSesTargetSecretSink = target
            }

prepareRetainedSesAtTarget
  :: FilePath
  -> RetainedSesPreparationPlan
  -> RetainedSesPreparationInputs
  -> IO ExitCode
prepareRetainedSesAtTarget repoRoot preparationPlan inputs = do
  writeOutputLine
    "Retained SES preparation: acquire -> reconcile -> await-ready -> sync-target -> release"
  interpretationResult <-
    runRetainedSesPreparationWith
      RetainedSesPreparationInterpreter
        { checkRetainedSesPreparationPrecondition = checkTargetReadiness
        , runRegisteredRetainedSesEnsure = runRegisteredEnsure
        }
      preparationPlan
      inputs
  case interpretationResult of
    Left failure -> pure failure
    Right () -> pure ExitSuccess
 where
  checkTargetReadiness readinessPrecondition _ =
    case readinessPrecondition of
      RetainedSesTargetSecretAgentReady -> do
        authenticated <-
          withHostLifecycleAuthorityAuthentication
            LifecycleAuthorityTestHarness
            repoRoot
            ( \authentication ->
                withTargetSecretAgentAuthenticatedTransport
                  authentication
                  (\_transport -> pure ())
            )
        case authenticated of
          Left err ->
            Left <$> failWith (renderLifecycleAuthorityAuthenticationError err)
          Right (Left err) ->
            Left <$> failWith (renderLifecycleAuthorityAuthenticationError err)
          Right (Right ()) -> pure (Right ())

  runRegisteredEnsure plannedPreparation selectedInputs =
    case validateAwsSesPreparationTrace plannedPreparation of
      Left err -> Left <$> failWith err
      Right () ->
        case AwsSesStack.awsSesTargetSelectionForSink
          (retainedSesCheckpointAuthority selectedInputs)
          (retainedSesTargetSecretSink selectedInputs) of
          Left err -> Left <$> failWith err
          Right _selection -> do
            authenticated <-
              withHostLifecycleAuthorityAuthentication
                LifecycleAuthorityTestHarness
                repoRoot
                ( \authentication ->
                    AwsSesStack.ensureAwsSesStackResourcesWithAuthentication
                      authentication
                      repoRoot
                )
            ensureExit <- case authenticated of
              Left err -> failWith (renderLifecycleAuthorityAuthenticationError err)
              Right exitCode -> pure exitCode
            pure $
              case ensureExit of
                ExitSuccess -> Right ()
                failure@(ExitFailure _) -> Left failure

validateAwsSesPreparationTrace
  :: RetainedSesPreparationPlan -> Either String ()
validateAwsSesPreparationTrace preparationPlan =
  if retainedSesPreparationTrace preparationPlan == expectedTrace
    then Right ()
    else
      Left
        ( "Retained SES preparation refused: plan semantic trace drifted from "
            ++ "the registered Phase 4.47 transaction: expected "
            ++ show expectedTrace
            ++ ", observed "
            ++ show (retainedSesPreparationTrace preparationPlan)
        )
 where
  expectedTrace =
    [ RetainedSesAcquire
    , RetainedSesReconcile
    , RetainedSesAwaitReady
    , RetainedSesSyncTarget
    , RetainedSesRelease
    ]

awsSubstrateBootstrapCommandArgs :: NativeSuitePlan -> [[String]]
awsSubstrateBootstrapCommandArgs suitePlan =
  awsSubstrateStackCommandArgs suitePlan
    ++ case nativeSubstrate suitePlan of
      SubstrateHomeLocal -> []
      SubstrateAws ->
        concatMap
          awsSubstrateBootstrapRestoreStepCommandArgs
          (awsSubstrateBootstrapRestoreSteps suitePlan)

awsSubstrateStackCommandArgs :: NativeSuitePlan -> [[String]]
awsSubstrateStackCommandArgs suitePlan =
  case nativeSubstrate suitePlan of
    SubstrateHomeLocal -> []
    SubstrateAws ->
      [ ["aws", "stack", "aws-subzone", "reconcile"]
      , ["aws", "stack", "eks", "reconcile"]
      , ["aws", "stack", "test", "reconcile"]
      ]

-- | The AWS bootstrap consumes the same typed restore-cycle builder as the
-- home bootstrap.  Only the selected invite capability projects retained SES
-- preparation into this target; non-invite AWS suites contain no SES action.
awsSubstrateBootstrapRestorePlan :: NativeSuitePlan -> RestoreCyclePlan
awsSubstrateBootstrapRestorePlan suitePlan =
  buildRestoreCyclePlan SubstrateAws retainedSesRequirement
 where
  retainedSesRequirement =
    case nativeSubstrate suitePlan of
      SubstrateHomeLocal -> SesNotRequired
      SubstrateAws ->
        retainedSesRequirementForValidations (nativeValidations suitePlan)

awsSubstrateBootstrapRestoreSteps :: NativeSuitePlan -> [RestoreCycleStep]
awsSubstrateBootstrapRestoreSteps suitePlan =
  concatMap project (restoreCycleSteps (awsSubstrateBootstrapRestorePlan suitePlan))
 where
  project :: RestoreCycleStep -> [RestoreCycleStep]
  project restoreStep =
    case restoreStep of
      RestoreDeleteChart _ -> []
      RestoreEnsureGatewayMinioBootstrap -> []
      RestoreReconcileChart _ -> [restoreStep]
      RestorePrepareRetainedSes _ -> [restoreStep]
      RestoreWaitForPublicEdge -> []

awsSubstrateBootstrapRestoreStepCommandArgs :: RestoreCycleStep -> [[String]]
awsSubstrateBootstrapRestoreStepCommandArgs restoreStep =
  case restoreStep of
    RestoreReconcileChart chart ->
      [restoreChartCommandArgs SubstrateAws "reconcile" chart []]
    RestorePrepareRetainedSes _ -> []
    RestoreDeleteChart _ -> []
    RestoreEnsureGatewayMinioBootstrap -> []
    RestoreWaitForPublicEdge -> []

-- | Post-success suite restore actions: reconcile the local cluster
-- and re-deploy the canonical chart set so the operator's substrate
-- is back to a known-good steady state after destructive tests. AWS
-- per-run desired absence is handled separately by the descriptor-bound
-- lifecycle cleanup client, which runs on every exit path.
supportedRuntimePostflightActions
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> [IO ExitCode]
supportedRuntimePostflightActions repoRoot environment suitePlan maybeGatewayStability maybeGatewayMonitor =
  if nativeRequiresSupportedRuntimePostflight suitePlan
    then
      [emitLineAction postTestRestoreMessage]
        ++ plannedHomeGatewayReconcileActions
          repoRoot
          environment
          suitePlan
          maybeGatewayStability
          maybeGatewayMonitor
        ++ restoreCycleActions
          repoRoot
          environment
          (supportedRuntimePostflightRestorePlan suitePlan)
          (nativeSubstrate suitePlan)
          maybeGatewayStability
          maybeGatewayMonitor
    else []

runNativeValidations
  :: FilePath
  -> [(String, String)]
  -> NativeSuitePlan
  -> Maybe HarnessBodyScope
  -> Maybe InviteMailScope
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> IO ExitCode
runNativeValidations repoRoot environment suitePlan bodyScope inviteBinding maybeGatewayStability maybeGatewayMonitor =
  case nativeValidations suitePlan of
    [] -> pure ExitSuccess
    validations -> foldM runValidation ExitSuccess validations
 where
  runValidation :: ExitCode -> NativeValidation -> IO ExitCode
  runValidation failure@(ExitFailure _) _ = pure failure
  runValidation ExitSuccess validation = do
    rolloutBoundaryExit <-
      prepareValidationGatewayRolloutBoundary
        repoRoot
        suitePlan
        maybeGatewayStability
        maybeGatewayMonitor
        validation
    case rolloutBoundaryExit of
      failure@(ExitFailure _) -> pure failure
      ExitSuccess -> do
        validationExit <-
          runNativeValidationWithCleanupScope
            bodyScope
            inviteBinding
            maybeGatewayStability
            (nativeSubstrate suitePlan)
            repoRoot
            environment
            validation
        case validationExit of
          failure@(ExitFailure _) -> pure failure
          ExitSuccess ->
            finishValidationGatewayRolloutBoundary
              repoRoot
              suitePlan
              maybeGatewayStability
              maybeGatewayMonitor
              validation

prepareValidationGatewayRolloutBoundary
  :: FilePath
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> NativeValidation
  -> IO ExitCode
prepareValidationGatewayRolloutBoundary _ _ Nothing _ _ = pure ExitSuccess
prepareValidationGatewayRolloutBoundary repoRoot suitePlan (Just recorder) maybeMonitor validation =
  case gatewayRuntimeValidationBoundary (nativeSubstrate suitePlan) validation of
    GatewayRuntimeNoBoundary -> pure ExitSuccess
    GatewayRuntimePlannedRollout -> pauseSampleAndReset
    GatewayRuntimeRecreatedTarget -> pauseSampleAndReset
 where
  pauseSampleAndReset =
    runSequentially
      [ pauseGatewayRuntimeMonitorIfPresent maybeMonitor
      , recordGatewayRuntimeStabilitySample
          (nativeSubstrate suitePlan)
          repoRoot
          recorder
      , resetGatewayRuntimeStabilityHealthyWindow recorder >> pure ExitSuccess
      ]

data GatewayRuntimeValidationBoundary
  = GatewayRuntimeNoBoundary
  | GatewayRuntimePlannedRollout
  | GatewayRuntimeRecreatedTarget
  deriving (Eq, Show)

gatewayRuntimeValidationBoundary
  :: Substrate -> NativeValidation -> GatewayRuntimeValidationBoundary
gatewayRuntimeValidationBoundary substrate validation =
  case validation of
    ValidationLifecycle ->
      case substrate of
        SubstrateHomeLocal -> GatewayRuntimePlannedRollout
        SubstrateAws -> GatewayRuntimeNoBoundary
    ValidationEksVolumeRebind -> GatewayRuntimeRecreatedTarget
    ValidationChartsVscode -> GatewayRuntimeNoBoundary
    ValidationChartsApi -> GatewayRuntimeNoBoundary
    ValidationChartsWebsocket -> GatewayRuntimeNoBoundary
    ValidationAdminRoutes -> GatewayRuntimeNoBoundary
    ValidationPublicDns -> GatewayRuntimeNoBoundary
    ValidationDnsAws -> GatewayRuntimeNoBoundary
    ValidationAwsIam -> GatewayRuntimeNoBoundary
    ValidationAwsEks -> GatewayRuntimeNoBoundary
    ValidationAwsLifecycle -> GatewayRuntimeNoBoundary
    ValidationPulumi -> GatewayRuntimeNoBoundary
    ValidationHaRke2Aws -> GatewayRuntimeNoBoundary
    ValidationGatewayDaemon -> GatewayRuntimeNoBoundary
    ValidationGatewayPods -> GatewayRuntimeNoBoundary
    ValidationControlPlaneCounterexample -> GatewayRuntimeNoBoundary
    ValidationTeardownRecovery -> GatewayRuntimeNoBoundary
    ValidationCreateInterrupted -> GatewayRuntimeNoBoundary
    ValidationCertificateScope -> GatewayRuntimeNoBoundary
    ValidationCleanRoomHandoff -> GatewayRuntimeNoBoundary
    ValidationCascadeQualification -> GatewayRuntimeNoBoundary
    ValidationCascadeQualificationReceipt -> GatewayRuntimeNoBoundary
    ValidationAwsLifecycleReceipt -> GatewayRuntimeNoBoundary
    ValidationChartsPlatform -> GatewayRuntimeNoBoundary
    ValidationResourceGuardrails -> GatewayRuntimeNoBoundary
    ValidationDaemonBootstrap -> GatewayRuntimeNoBoundary
    ValidationPulsarBroker -> GatewayRuntimeNoBoundary
    ValidationChartsStorage -> GatewayRuntimeNoBoundary
    ValidationKeycloakInvite -> GatewayRuntimeNoBoundary
    ValidationSealedVault -> GatewayRuntimeNoBoundary

finishValidationGatewayRolloutBoundary
  :: FilePath
  -> NativeSuitePlan
  -> Maybe GatewayRuntimeStabilityRecorder
  -> Maybe GatewayRuntimeStabilityMonitor
  -> NativeValidation
  -> IO ExitCode
finishValidationGatewayRolloutBoundary _ _ Nothing _ _ = pure ExitSuccess
finishValidationGatewayRolloutBoundary repoRoot suitePlan (Just recorder) maybeMonitor validation =
  case gatewayRuntimeValidationBoundary (nativeSubstrate suitePlan) validation of
    GatewayRuntimeNoBoundary -> pure ExitSuccess
    GatewayRuntimePlannedRollout -> sampleAndResume
    GatewayRuntimeRecreatedTarget ->
      runSequentially
        [ refreshGatewayRuntimeMonitorIfPresent maybeMonitor
        , recordGatewayRuntimeStabilitySample
            (nativeSubstrate suitePlan)
            repoRoot
            recorder
        , resumeGatewayRuntimeMonitorIfPresent maybeMonitor
        ]
 where
  sampleAndResume =
    runSequentially
      [ recordGatewayRuntimeStabilitySample
          (nativeSubstrate suitePlan)
          repoRoot
          recorder
      , resumeGatewayRuntimeMonitorIfPresent maybeMonitor
      ]

runPhaseOneInitialPrerequisites :: FilePath -> NativeSuitePlan -> IO ExitCode
runPhaseOneInitialPrerequisites repoRoot suitePlan =
  case nativeInitialIntegrationGatePrerequisites suitePlan of
    [] -> pure ExitSuccess
    prerequisites ->
      case fromRootIds prerequisites prerequisiteRegistry of
        Left err -> failWith err
        Right dag -> do
          result <-
            runEffectDAG
              InterpreterContext {interpreterRepoRoot = repoRoot}
              dag
          case result of
            Failure err -> failWith err
            Success () -> pure ExitSuccess

runPhaseOneDeferredPrerequisites :: FilePath -> NativeSuitePlan -> IO ExitCode
runPhaseOneDeferredPrerequisites repoRoot suitePlan =
  case nativeDeferredIntegrationGatePrerequisites suitePlan of
    [] -> pure ExitSuccess
    prerequisites ->
      case fromRootIds prerequisites prerequisiteRegistry of
        Left err -> failWith err
        Right dag -> do
          result <-
            runEffectDAG
              InterpreterContext {interpreterRepoRoot = repoRoot}
              dag
          case result of
            Failure err -> failWith err
            Success () -> pure ExitSuccess

phaseOneMessage :: NativeSuitePlan -> String
phaseOneMessage suitePlan =
  if null (nativeInitialIntegrationGatePrerequisites suitePlan)
    && null (nativeDeferredIntegrationGatePrerequisites suitePlan)
    then phaseOneNoPrereqMessage
    else phaseOneGateMessage

-- | Sprint 5.10: regenerate the binary-sibling @prodbox.dhall@ from
-- @test-secrets.dhall@ + baked defaults through the shared
-- 'Prodbox.Aws.configFromSetupInput' builder, so @prodbox test all@ runs from a
-- freshly-generated skeleton without an interactive @config setup@. Idempotent
-- and refuses to clobber a populated real config. Failures are surfaced as a
-- loud 'ExitFailure', like every other harness setup step.
runConfigRegenFromTestSecrets :: FilePath -> PolicyTier -> Substrate -> IO ExitCode
runConfigRegenFromTestSecrets repoRoot policyTier substrate = do
  result <-
    try (regenerateConfigFromTestSecrets repoRoot policyTier substrate)
      :: IO (Either SomeException (Either String ()))
  case result of
    Left err ->
      failWith
        ("Harness config regeneration from test-secrets.dhall failed: " ++ displayException err)
    Right (Left err) ->
      failWith ("Harness config regeneration from test-secrets.dhall failed: " ++ err)
    Right (Right ()) -> pure ExitSuccess

-- | The retained SES SMTP key family, for the suites that send an invite.
--
-- The retained SES preparation reconciles only the non-credential Provider
-- resources; the SMTP identity is the Credential Provisioner's, so a suite that
-- reaches Keycloak's invite path must have it installed and delivered to the
-- home sink before the chart that reads it is deployed. The operation scope is
-- the same for every suite: the family is long-lived and a rerun finds the
-- completed operation. The AWS substrate's own sink is not reached from here.
runHarnessSesSmtp :: FilePath -> NativeSuitePlan -> IO ExitCode
runHarnessSesSmtp repoRoot suitePlan
  | harnessSesSmtpApplies suitePlan =
      reconcileHarnessSesSmtpCredential repoRoot harnessSesSmtpOperationScope
  | otherwise = pure ExitSuccess

-- | Whether a suite installs the retained SES SMTP family before its body: the
-- suites that send an invite, on the home substrate.
harnessSesSmtpApplies :: NativeSuitePlan -> Bool
harnessSesSmtpApplies suitePlan =
  nativeSubstrate suitePlan == SubstrateHomeLocal
    && retainedSesRequirementForValidations (nativeValidations suitePlan) == SesRequired

-- | The scope names the family and its revision. A completed operation is
-- answered with its receipt and is never repeated, so the revision is the one
-- supported lever for a family whose current generation cannot be trusted: a new
-- revision is a new operation, the harness sees the Target generation already
-- installed, and the new operation rotates it. Revision 2 replaces the
-- generation an abandoned attempt of revision 1 left holding the SMTP password of
-- an IAM key that a later attempt of the same operation had deleted.
harnessSesSmtpOperationScope :: Text.Text
harnessSesSmtpOperationScope = "test-harness:retained-ses-smtp:r2"

runHarnessPreparation :: FilePath -> NativeSuitePlan -> HarnessPreparationStep -> IO ExitCode
runHarnessPreparation repoRoot suitePlan preparation = case preparation of
  HarnessAcmeEabIngress -> runHarnessAcmeEabIngress repoRoot
  HarnessSesSmtpIngress -> runHarnessSesSmtp repoRoot suitePlan

runHarnessAcmeEabIngress :: FilePath -> IO ExitCode
runHarnessAcmeEabIngress repoRoot = do
  ingressResult <-
    try (reconcileAcmeEabFixture LifecycleAuthorityTestHarness repoRoot)
      :: IO (Either SomeException ())
  case ingressResult of
    Left err ->
      failWith
        ( "Managed ACME EAB Authority ingress failed: "
            ++ displayException err
        )
    Right () -> pure ExitSuccess

runCommandForExitCode :: Subprocess -> IO ExitCode
runCommandForExitCode spec = do
  commandResult <- runSubprocessStreaming spec
  case commandResult of
    Failure err -> failWith err
    Success exitCode -> pure exitCode

runWaitForPublicEdgeReady
  :: FilePath -> [(String, String)] -> Substrate -> Int -> Int -> IO ExitCode
runWaitForPublicEdgeReady repoRoot environment substrate attempts delayMicroseconds =
  go attempts publicEdgeCertificateRepairAttempts
 where
  spec =
    nativeCliCommandSpec
      repoRoot
      environment
      ["edge", "status", "--substrate", substrateId substrate]

  go :: Int -> Int -> IO ExitCode
  go attemptsLeft repairsLeft = do
    outputResult <- captureSubprocessResult spec
    case outputResult of
      Failure err -> failWith ("failed to start `" ++ commandDisplay spec ++ "`: " ++ err)
      Success output -> do
        let combinedOutput = processStdout output ++ processStderr output
        writeOutput (processStdout output)
        writeDiagnostic (processStderr output)
        case classifyPublicEdgeReadinessObservation (processExitCode output) combinedOutput of
          PublicEdgeReadinessTerminalFailure code ->
            failWith
              ( "`"
                  ++ commandDisplay spec
                  ++ "` exited with code "
                  ++ show code
              )
          PublicEdgeReadinessReady -> do
            -- Sprint 8.8 retain-on-ready: capture the freshly-issued cert
            -- to the long-lived S3 store now that it is confirmed ready, so
            -- every subsequent rebuild restores it instead of re-ordering
            -- against ZeroSSL. Best-effort: a retention failure never fails
            -- the run (the cert is already issued and serving).
            retainOutcome <- retainReadyPublicEdgeCertificate repoRoot substrate
            case retainOutcome of
              Left err ->
                writeDiagnosticLine
                  ("public-edge cert retain-on-ready failed (non-fatal): " ++ err)
              Right outcome ->
                writeDiagnosticLine
                  ("public-edge cert retain-on-ready: " ++ renderPublicEdgePreserveOutcome outcome)
            pure ExitSuccess
          observation
            | attemptsLeft <= 1 ->
                failWith
                  ( "`"
                      ++ commandDisplay spec
                      ++ "` did not report required output `"
                      ++ publicEdgeReadyClassification
                      ++ "` before timeout."
                  )
            | otherwise -> do
                repairResult <-
                  if observation == PublicEdgeReadinessPending && repairsLeft > 0
                    then maybeRepairPublicEdgeCertificateIssuance repoRoot environment combinedOutput
                    else pure (Right False)
                case repairResult of
                  Left err -> failWith err
                  Right repaired -> do
                    writeDiagnosticLine
                      ( if repaired
                          then "Waiting for public-edge certificate reissue before retry."
                          else
                            if observation == PublicEdgeReadinessGatewayDnsPending
                              then "Waiting for Gateway-DNS write authority before retry."
                              else "Waiting for required native command output before retry."
                      )
                    threadDelay delayMicroseconds
                    go
                      (attemptsLeft - 1)
                      ( if repaired
                          then repairsLeft - 1
                          else repairsLeft
                      )

maybeRepairPublicEdgeCertificateIssuance
  :: FilePath
  -> [(String, String)]
  -> String
  -> IO (Either String Bool)
maybeRepairPublicEdgeCertificateIssuance repoRoot environment combinedOutput
  | "CLASSIFICATION=certificate-not-ready" `notElem` lines combinedOutput = pure (Right False)
  | otherwise = do
      failureInfoResult <- loadPublicEdgeCertificateFailure repoRoot environment
      case failureInfoResult of
        Left err -> pure (Left err)
        Right Nothing -> pure (Right False)
        Right (Just failureInfo) -> do
          repairTargetsResult <- loadPublicEdgeRepairTargets repoRoot environment failureInfo
          case repairTargetsResult of
            Left err -> pure (Left err)
            Right repairTargets ->
              if null repairTargets
                then do
                  writeOutputLine
                    ( "Detected failed public-edge certificate issuance ("
                        ++ show (publicEdgeFailedIssuanceAttempts failureInfo)
                        ++ " failed attempt(s)); no stale ACME resources remain, triggering immediate reissue."
                    )
                  triggerPublicEdgeCertificateReissue repoRoot environment failureInfo
                else do
                  writeOutputLine
                    ( "Detected failed public-edge certificate issuance ("
                        ++ show (publicEdgeFailedIssuanceAttempts failureInfo)
                        ++ " failed attempt(s)); deleting stale ACME resources for an immediate reissue."
                    )
                  deleteResult <-
                    captureSubprocessResult
                      Subprocess
                        { subprocessPath = "kubectl"
                        , subprocessArguments = ["-n", publicEdgeNamespace, "delete", "--ignore-not-found"] ++ repairTargets
                        , subprocessEnvironment = Just environment
                        , subprocessWorkingDirectory = Just repoRoot
                        }
                  case deleteResult of
                    Failure err ->
                      pure
                        ( Left
                            ( "failed to start `kubectl` while repairing public-edge certificate issuance: "
                                ++ err
                            )
                        )
                    Success deleteOutput ->
                      case processExitCode deleteOutput of
                        ExitFailure _ ->
                          pure
                            ( Left
                                ( "Failed to delete stale public-edge ACME resources: "
                                    ++ processStderr deleteOutput
                                    ++ processStdout deleteOutput
                                )
                            )
                        ExitSuccess ->
                          triggerPublicEdgeCertificateReissue repoRoot environment failureInfo

triggerPublicEdgeCertificateReissue
  :: FilePath
  -> [(String, String)]
  -> PublicEdgeCertificateFailure
  -> IO (Either String Bool)
triggerPublicEdgeCertificateReissue repoRoot environment failureInfo = do
  now <- getCurrentTime
  let timestamp = formatTime defaultTimeLocale "%Y-%m-%dT%H:%M:%SZ" now
      statusPatch = publicEdgeCertificateReissueStatusPatch timestamp failureInfo
  patchResult <-
    captureSubprocessResult
      Subprocess
        { subprocessPath = "kubectl"
        , subprocessArguments =
            [ "-n"
            , publicEdgeNamespace
            , "patch"
            , "certificate"
            , publicEdgeCertificateName
            , "--subresource=status"
            , "--type=merge"
            , "-p"
            , statusPatch
            ]
        , subprocessEnvironment = Just environment
        , subprocessWorkingDirectory = Just repoRoot
        }
  pure $
    case patchResult of
      Failure err ->
        Left ("failed to start `kubectl` while triggering public-edge certificate reissue: " ++ err)
      Success patchOutput ->
        case processExitCode patchOutput of
          ExitFailure _ ->
            Left
              ( "Failed to trigger public-edge certificate reissue: "
                  ++ processStderr patchOutput
                  ++ processStdout patchOutput
              )
          ExitSuccess -> Right True

publicEdgeCertificateReissueStatusPatch :: String -> PublicEdgeCertificateFailure -> String
publicEdgeCertificateReissueStatusPatch timestamp failureInfo =
  BL8.unpack
    ( encode
        ( object
            [ "status"
                .= object
                  [ "conditions"
                      .= [ object
                             ( baseConditionFields
                                 ++ maybe
                                   []
                                   (\generation -> ["observedGeneration" .= generation])
                                   (publicEdgeCertificateObservedGeneration failureInfo)
                             )
                         ]
                  ]
            ]
        )
    )
 where
  baseConditionFields =
    [ "type" .= ("Issuing" :: String)
    , "status" .= ("True" :: String)
    , "reason" .= ("ManualTrigger" :: String)
    , "message"
        .= ( "Certificate renewal manually triggered by prodbox after failed public-edge issuance"
               :: String
           )
    , "lastTransitionTime" .= timestamp
    ]

loadPublicEdgeCertificateFailure
  :: FilePath
  -> [(String, String)]
  -> IO (Either String (Maybe PublicEdgeCertificateFailure))
loadPublicEdgeCertificateFailure repoRoot environment = do
  outputResult <-
    captureSubprocessResult
      Subprocess
        { subprocessPath = "kubectl"
        , subprocessArguments =
            [ "-n"
            , publicEdgeNamespace
            , "get"
            , "certificate"
            , publicEdgeCertificateName
            , "--ignore-not-found=true"
            , "-o"
            , "jsonpath={.status.failedIssuanceAttempts}{\"|\"}{.status.nextPrivateKeySecretName}{\"|\"}{.metadata.generation}"
            ]
        , subprocessEnvironment = Just environment
        , subprocessWorkingDirectory = Just repoRoot
        }
  pure $
    case outputResult of
      Failure err ->
        Left ("failed to start `kubectl` while checking public-edge certificate status: " ++ err)
      Success output ->
        case processExitCode output of
          ExitFailure _ ->
            Left
              ( "Failed to inspect public-edge certificate status: "
                  ++ processStderr output
                  ++ processStdout output
              )
          ExitSuccess ->
            Right (parsePublicEdgeCertificateFailure (processStdout output))

loadPublicEdgeRepairTargets
  :: FilePath
  -> [(String, String)]
  -> PublicEdgeCertificateFailure
  -> IO (Either String [String])
loadPublicEdgeRepairTargets repoRoot environment failureInfo = do
  outputResult <-
    captureSubprocessResult
      Subprocess
        { subprocessPath = "kubectl"
        , subprocessArguments =
            [ "-n"
            , publicEdgeNamespace
            , "get"
            , "certificaterequest,order,challenge"
            , "-o"
            , "name"
            ]
        , subprocessEnvironment = Just environment
        , subprocessWorkingDirectory = Just repoRoot
        }
  pure $
    case outputResult of
      Failure err ->
        Left ("failed to start `kubectl` while listing public-edge ACME resources: " ++ err)
      Success output ->
        case processExitCode output of
          ExitFailure _ ->
            Left
              ( "Failed to list public-edge ACME resources: "
                  ++ processStderr output
                  ++ processStdout output
              )
          ExitSuccess ->
            Right
              ( filter isPublicEdgeAcmeResource (nonEmptyLines (processStdout output))
                  ++ maybe [] (\secretName -> ["secret/" ++ secretName]) (publicEdgeNextPrivateKeySecretName failureInfo)
              )

parsePublicEdgeCertificateFailure :: String -> Maybe PublicEdgeCertificateFailure
parsePublicEdgeCertificateFailure stdoutText =
  case splitOnChar '|' (trimWhitespace stdoutText) of
    [] -> Nothing
    [""] -> Nothing
    attemptsText : secretNameText : generationText : _ ->
      parseFailure
        attemptsText
        (normalizeOptionalText secretNameText)
        (parsePositiveInt generationText)
    attemptsText : secretNameText : _ ->
      parseFailure attemptsText (normalizeOptionalText secretNameText) Nothing
    attemptsText : _ ->
      parseFailure attemptsText Nothing Nothing
 where
  parseFailure :: String -> Maybe String -> Maybe Int -> Maybe PublicEdgeCertificateFailure
  parseFailure attemptsText maybeSecretName maybeGeneration =
    case reads attemptsText of
      [(attemptCount, "")]
        | attemptCount > 0 ->
            Just
              PublicEdgeCertificateFailure
                { publicEdgeFailedIssuanceAttempts = attemptCount
                , publicEdgeNextPrivateKeySecretName = maybeSecretName
                , publicEdgeCertificateObservedGeneration = maybeGeneration
                }
      _ -> Nothing

  parsePositiveInt :: String -> Maybe Int
  parsePositiveInt value =
    case reads (trimWhitespace value) of
      [(parsed, "")]
        | parsed > 0 -> Just parsed
      _ -> Nothing

isPublicEdgeAcmeResource :: String -> Bool
isPublicEdgeAcmeResource resourceName =
  case break (== '/') resourceName of
    (_, '/' : objectName) -> (publicEdgeCertificateName ++ "-") `isPrefixOf` objectName
    _ -> False

nonEmptyLines :: String -> [String]
nonEmptyLines =
  filter (not . null) . map trimWhitespace . lines

splitOnChar :: Char -> String -> [String]
splitOnChar separator = go []
 where
  go current [] = [reverse current]
  go current (character : rest)
    | character == separator = reverse current : go [] rest
    | otherwise = go (character : current) rest

trimWhitespace :: String -> String
trimWhitespace = dropWhileEnd isWhitespace . dropWhile isWhitespace
 where
  isWhitespace character = character == ' ' || character == '\n' || character == '\r' || character == '\t'

normalizeOptionalText :: String -> Maybe String
normalizeOptionalText rawValue =
  let trimmed = trimWhitespace rawValue
   in if null trimmed
        then Nothing
        else Just trimmed

runNativeCliCommandForExitCode :: FilePath -> [(String, String)] -> [String] -> IO ExitCode
runNativeCliCommandForExitCode repoRoot environment cliArgs = do
  runCommandForExitCode (nativeCliCommandSpec repoRoot environment cliArgs)

nativeCliCommandSpec :: FilePath -> [(String, String)] -> [String] -> Subprocess
nativeCliCommandSpec repoRoot environment cliArgs =
  Subprocess
    { subprocessPath = canonicalOperatorBinaryPath repoRoot
    , subprocessArguments = cliArgs
    , subprocessEnvironment = Just environment
    , subprocessWorkingDirectory = Just repoRoot
    }

ensureCanonicalOperatorBinary :: FilePath -> [(String, String)] -> IO ExitCode
ensureCanonicalOperatorBinary repoRoot environment = do
  syncResult <- syncBuiltOperatorBinary repoRoot environment
  case syncResult of
    Left err -> failWith err
    Right binaryPath
      | binaryPath == canonicalOperatorBinaryPath repoRoot -> pure ExitSuccess
      | otherwise ->
          failWith
            ( "canonical operator binary synced to unexpected path: "
                ++ binaryPath
            )

failWith :: String -> IO ExitCode
failWith message = do
  writeError (fatalError (Text.pack message))
  pure (ExitFailure 1)

-- Read and validate public coordinates before registering the cleanup program.
-- No Provider operation or validation effect runs before this value is durable.
prepareHarnessResourceScopeBindings
  :: FilePath -> NativeSuitePlan -> HarnessCredentialLineage -> IO (Either String ResourceScopeBindings)
prepareHarnessResourceScopeBindings repoRoot suitePlan lineage = do
  loaded <- Settings.validateAndLoadSettings repoRoot
  pure $ do
    settings <- loaded
    let coordinates = Settings.validatedCoordinates settings
        config = Settings.validatedConfig settings
        sesConfig = Settings.ses config
        selected = lifecycleCleanupTargetsForSuite suitePlan
        optional value = if Text.null value then Nothing else Just value
        checked value = either (Left . show) Right value
    names <-
      checked
        ( mkOptionalRetainedNameBinding
            (s3BucketNameText <$> Settings.coordinatePulumiBackendBucket coordinates)
            (s3BucketNameText <$> Settings.coordinateSesCaptureBucket coordinates)
            (optional (Settings.sender_domain sesConfig))
            awsEksProvisionedClusterName
        )
    home <-
      if HomeDns01ChallengeRecordKey `elem` selected
        then do
          zone <-
            maybe
              (Left "home DNS01 cleanup requires route53.zone_id")
              Right
              (Settings.coordinateHomeZoneId coordinates)
          typedZone <- checked (mkHostedZoneId (route53ZoneIdText zone))
          certificateScope <- requireSubstrateCertScopeSet settings SubstrateHomeLocal
          certificateNames <-
            maybe
              (Left "home DNS01 cleanup has no configured certificate names")
              Right
              (NonEmpty.nonEmpty (certScopeSetDnsNames certificateScope))
          boundHome <- checked (mkHomeDns01Scope typedZone certificateNames)
          Right (Just boundHome)
        else Right Nothing
    mail <-
      if SesInviteMailObjectsKey `elem` selected
        then do
          bucket <-
            maybe
              (Left "registered invite cleanup requires ses.capture_bucket")
              Right
              (Settings.coordinateSesCaptureBucket coordinates)
          let slot = harnessCredentialSlotScope lineage HarnessCredentialInstall
              nonce = Text.unpack (Text.take 32 (TextEncoding.decodeUtf8 (hexSha256 (TextEncoding.encodeUtf8 slot))))
          recipient <-
            keycloakInviteRecipient
              nonce
              (Settings.sender_domain sesConfig)
              (Settings.receive_subdomain sesConfig)
          Just <$> checked (mkInviteMailScope bucket (ExactInviteRecipient (Text.pack recipient)))
        else Right Nothing
    Right (mkResourceScopeBindingsWithAudit home mail names)
