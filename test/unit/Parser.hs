{-# LANGUAGE OverloadedStrings #-}

module Parser
  ( parserSuite
  )
where

import Data.Maybe (isNothing)
import Data.Set qualified as Set
import Data.Text qualified as Text
import Options.Applicative
  ( ParserResult (..)
  , defaultPrefs
  , execParserPure
  , renderFailure
  )
import Prodbox.App (canRunWithoutRepoRoot)
import Prodbox.CLI.Command
  ( AdminActionCommand (..)
  , AdoptableLegacyStack (..)
  , AwsCommand (..)
  , AwsCredentialsCommand (..)
  , AwsStackCommand (..)
  , BootstrapBrokerCommand (..)
  , BrokerLaunchOptions (..)
  , ChartsCommand (..)
  , ClusterCommand (..)
  , ClusterK8sCommand (..)
  , CommandListingFormat (..)
  , CommandRequest (..)
  , ConfigCommand (..)
  , CoverageFlags (..)
  , CredentialProvisionerCommand (..)
  , DaemonLaunchOptions (..)
  , DaemonStatusOptions (..)
  , DnsCommand (..)
  , DocsCommand (..)
  , EdgeCommand (..)
  , GatewayCommand (..)
  , HostCommand (..)
  , HostFitMode (..)
  , IntegrationSuite (..)
  , LintCommand (..)
  , NativeCommand (..)
  , OperationCommand (..)
  , PerRunPruneTarget (..)
  , PlanOptions (..)
  , ScopedAwsQuotaCommand (..)
  , ServicesCommand (..)
  , TestCommand (..)
  , TestScope (..)
  , UsersCommand (..)
  , VaultCommand (..)
  , VaultMaintenanceCommand (..)
  , VaultPkiCommand (..)
  , WorkloadCommand (..)
  )
import Prodbox.CLI.Parser
  ( Options (..)
  , parserInfo
  , validateCommandArgv
  )
import Prodbox.CLI.Spec
  ( CommandSpec (..)
  , Example (..)
  , commandRegistry
  , leafCommandPaths
  )
import Prodbox.ControlPlane.TargetSecretWorker
  ( TargetWorkerIngressSchema
  , allTargetWorkerIngressSchemas
  , targetWorkerSchemaToken
  )
import Prodbox.ControlPlane.TargetSecretWorkerRuntime
  ( TargetSecretWorkerOptions (..)
  )
import Prodbox.Lifecycle.AdminAction.Runner
  ( AdminActionRunnerOptions (..)
  )
import Prodbox.Lifecycle.Authority.AdminAction
  ( AdminAction (..)
  )
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalRemovalTarget (RemoveLocalRedis, RemoveLocalWebsocket)
  )
import Prodbox.Lifecycle.AwsRemedy (awsStackCliName)
import Prodbox.Lifecycle.StorageCanary (storageCanaryActionText)
import Prodbox.Native
  ( commandPrerequisites
  , nativeRuntimeCommand
  , nativeRuntimeConfigIdentity
  , nativeRuntimeRole
  )
import Prodbox.Runtime.Role qualified as RuntimeRole
import Prodbox.Substrate (Substrate (..))
import TestSupport

parserSuite :: SuiteBuilder ()
parserSuite =
  describe "CLI parser coverage" $ do
    propertyTest "every leaf command has at least one example" leafExampleCoverageProperty
    propertyTest
      "every leaf example roundtrips to its registered command path"
      leafParserRoundtripProperty
    mapM_ happyCase (collectLeafExamples commandRegistry)
    it "requires confirmation for storage-canary deletion" $
      parseArgs ["admin", "aws", "stack", "storage-canary", "delete"] `shouldSatisfy` isLeft
    it "requires both a valid digest and confirmation for storage-canary recovery" $ do
      let apply = ["admin", "aws", "recovery", "apply", "storage-canary"]
      parseArgs (apply ++ ["--yes"]) `shouldSatisfy` isLeft
      parseArgs (apply ++ ["--plan-digest", replicate 64 'a']) `shouldSatisfy` isLeft
      parseArgs (apply ++ ["--yes", "--plan-digest", replicate 64 'A']) `shouldSatisfy` isLeft
    it "ordinary deletion and local control reject the cascade flag" $
      [ commandPath
      | (commandPath, exampleSpec) <- collectLeafExamples commandRegistry
      , take 1 commandPath `elem` [["delete"], ["control"]]
      , isRight (parseArgs (exampleCommand exampleSpec ++ ["--cascade"]))
      ]
        `shouldBe` []
    mapM_ unhappyCase (collectLeafExamples commandRegistry)
    mapM_ forbiddenCase forbiddenArgvCases
    it "rejects the retired direct AWS IAM suite" $
      parseArgs ["test", "integration", "aws-iam"] `shouldSatisfy` isLeft
    it "rejects the retired VPC canary suite" $
      parseArgs ["test", "integration", "aws-lifecycle-canary"] `shouldSatisfy` isLeft
    it "rejects the retired integrated interrupted-create surface" $
      parseArgs ["test", "integration", "create-interrupted"] `shouldSatisfy` isLeft
    it "preserves the explicit global configuration selection" $
      parseArgs ["--config", "/tmp/run.dhall", "config", "validate"]
        `shouldBe` Right (Options False (Just "/tmp/run.dhall") (RunNative (NativeConfig ConfigValidate)))
    it "requires the explicit supported local platform target" $ do
      parseArgs ["reconcile"] `shouldSatisfy` isLeft
      parseArgs ["reconcile", "--target", "aws"] `shouldSatisfy` isLeft
      parseArgs ["reconcile", "--target", "local", "--config", "/tmp/run.dhall"]
        `shouldBe` Right (Options False (Just "/tmp/run.dhall") RunLocalPlatformReconcile)
    it "requires confirmation and the supported component for local removal" $ do
      let standard = ["admin", "services", "delete"]
      parseArgs (standard ++ ["redis"]) `shouldSatisfy` isLeft
      parseArgs (standard ++ ["registry", "--yes"]) `shouldSatisfy` isLeft
      parseArgs ["services", "delete", "redis", "--yes"] `shouldSatisfy` isLeft
      parseArgs (standard ++ ["redis", "--yes", "--config", "/tmp/run.dhall"])
        `shouldBe` Right
          (Options False (Just "/tmp/run.dhall") (RunServices (DeleteSelectedComponent RemoveLocalRedis)))
      parseArgs (standard ++ ["websocket", "--yes", "--config", "/tmp/run.dhall"])
        `shouldBe` Right
          (Options False (Just "/tmp/run.dhall") (RunServices (DeleteSelectedComponent RemoveLocalWebsocket)))
    it "allows the exact restart operation only on the maintenance Registry command" $ do
      let operation = "local-platform:operator/cli:2"
          standard = ["admin", "services", "restart"]
      parseArgs (standard ++ ["redis"]) `shouldSatisfy` isLeft
      parseArgs ["services", "restart", "registry"] `shouldSatisfy` isLeft
      parseArgs (standard ++ ["registry", "--operation-id", operation, "--config", "/tmp/run.dhall"])
        `shouldBe` Right
          (Options False (Just "/tmp/run.dhall") (RunServices (RestartSelectedRegistry (Just operation))))
    it "retains the explicit Docker socket on the fresh Phase 1 command" $
      parseArgs ["test", "run", "phase-01", "--runtime-socket", "/tmp/clean/docker.sock"]
        `shouldBe` Right
          ( Options
              False
              Nothing
              ( RunNative
                  ( NativeTest
                      ( TestCommand
                          (TestRunAtRuntimeSocket "phase-01" "/tmp/clean/docker.sock")
                          (CoverageFlags False Nothing)
                          SubstrateHomeLocal
                          False
                      )
                  )
              )
          )
    it "limits --record-profile to the gateway-pods validation" $ do
      parseArgs ["test", "integration", "gateway-pods", "--record-profile"]
        `shouldBe` Right
          ( Options
              False
              Nothing
              ( RunNative
                  ( NativeTest
                      TestCommand
                        { testScope = TestIntegration IntegrationGatewayPods
                        , testCoverage = CoverageFlags False Nothing
                        , testSubstrate = SubstrateHomeLocal
                        , testRecordProfile = True
                        }
                  )
              )
          )
      parseArgs ["test", "integration", "env", "--record-profile"]
        `shouldSatisfy` isLeft
    it "parses every closed Target worker schema emitted by the Job renderer" $
      mapM_
        ( \schema ->
            parsedTargetWorkerSchema (targetWorkerSchemaToken schema)
              `shouldBe` Right schema
        )
        allTargetWorkerIngressSchemas
    it "parses the typed Bootstrap Broker launch and Plan/Apply options" $
      parseArgs
        [ "bootstrap-broker"
        , "start"
        , "--config"
        , "/etc/bootstrap-broker/config/config.dhall"
        , "--dry-run"
        , "--plan-file"
        , "/tmp/bootstrap-broker.plan"
        ]
        `shouldBe` Right
          ( Options
              False
              Nothing
              ( RunNative
                  ( NativeBootstrapBroker
                      ( BootstrapBrokerStart
                          BrokerLaunchOptions
                            { brokerConfigPath = "/etc/bootstrap-broker/config/config.dhall"
                            , brokerPlanOptions =
                                PlanOptions
                                  { dryRun = True
                                  , planFile = Just "/tmp/bootstrap-broker.plan"
                                  }
                            }
                      )
                  )
              )
          )
    it "requires an explicit mounted Bootstrap Broker config path" $
      parseArgs ["bootstrap-broker", "start"] `shouldSatisfy` isLeft
    it "classifies Bootstrap Broker start as repo-rootless with no prerequisites" $ do
      let command =
            NativeBootstrapBroker
              ( BootstrapBrokerStart
                  BrokerLaunchOptions
                    { brokerConfigPath = "/etc/bootstrap-broker/config/config.dhall"
                    , brokerPlanOptions = PlanOptions False Nothing
                    }
              )
      canRunWithoutRepoRoot command `shouldBe` True
      commandPrerequisites command `shouldBe` []
      fmap nativeRuntimeRole (nativeRuntimeCommand command)
        `shouldBe` Just RuntimeRole.BootstrapBroker
      fmap nativeRuntimeConfigIdentity (nativeRuntimeCommand command)
        `shouldBe` Just RuntimeRole.BootstrapBrokerConfig
    it "projects only long-running native commands to their exact runtime role/config" $ do
      let gatewayStart =
            NativeGateway
              ( GatewayDaemonCommand
                  DaemonLaunchOptions
                    { daemonConfigPath = Just "/etc/gateway/config/config.dhall"
                    , daemonPlanOptions = PlanOptions False Nothing
                    }
              )
          gatewayStatus =
            NativeGateway (GatewayStatusCommand (DaemonStatusOptions Nothing))
      fmap nativeRuntimeRole (nativeRuntimeCommand gatewayStart)
        `shouldBe` Just RuntimeRole.GatewayRuntime
      fmap nativeRuntimeConfigIdentity (nativeRuntimeCommand gatewayStart)
        `shouldBe` Just RuntimeRole.GatewayRuntimeConfig
      nativeRuntimeCommand gatewayStatus `shouldSatisfy` isNothing
    it "parses every closed Admin Action runner action and its exact immutable metadata" $ do
      mapM_
        ( \(token, expected) -> parsedAdminAction token `shouldBe` Right (expected, expected == ReconcileQuota)
        )
        [ ("destroy-aws-ses", DestroyAwsSes)
        , ("migrate-legacy-backend", MigrateLegacyBackend)
        , ("reconcile-quota", ReconcileQuota)
        ]

happyCase :: ([String], Example) -> SuiteBuilder ()
happyCase (commandPath, exampleSpec) =
  it ("accepts " ++ unwords ("prodbox" : commandPath)) $
    parseArgs (exampleCommand exampleSpec) `shouldSatisfy` isRight

unhappyCase :: ([String], Example) -> SuiteBuilder ()
unhappyCase (commandPath, exampleSpec) =
  it ("rejects unsupported flag for " ++ unwords ("prodbox" : commandPath)) $
    parseArgs (exampleCommand exampleSpec ++ ["--definitely-unsupported-flag"])
      `shouldSatisfy` isLeft

forbiddenCase :: ([String], String) -> SuiteBuilder ()
forbiddenCase (argv, label) =
  it ("rejects forbidden reconciler surface " ++ label) $
    case parseArgs argv of
      Left message -> message `shouldContain` "Forbidden"
      Right _ -> expectationFailure ("expected parse failure for " ++ unwords ("prodbox" : argv))

forbiddenArgvCases :: [([String], String)]
forbiddenArgvCases =
  [ (["cluster", "reconcile", "--force"], "cluster reconcile --force")
  , (["cluster", "reconcile", "--reinstall"], "cluster reconcile --reinstall")
  , (["cluster", "install"], "cluster install")
  , (["cluster", "install", "--force"], "cluster install --force")
  , (["cluster", "install", "--reinstall"], "cluster install --reinstall")
  , (["cluster", "upgrade"], "cluster upgrade")
  , (["cluster", "repair"], "cluster repair")
  , (["cluster", "force-install"], "cluster force-install")
  , (["charts", "reconcile", "vscode", "--force"], "charts reconcile --force")
  , (["charts", "reconcile", "vscode", "--reinstall"], "charts reconcile --reinstall")
  , (["charts", "delete", "vscode", "--force"], "charts delete --force")
  , (["charts", "delete", "vscode", "--reinstall"], "charts delete --reinstall")
  , (["charts", "install", "vscode"], "charts install")
  , (["charts", "upgrade", "vscode"], "charts upgrade")
  , (["charts", "repair", "vscode"], "charts repair")
  , (["charts", "force-install", "vscode"], "charts force-install")
  ]

leafExampleCoverageProperty :: Bool
leafExampleCoverageProperty =
  Set.fromList (map fst (collectLeafExamples commandRegistry)) == Set.fromList leafCommandPaths

leafParserRoundtripProperty :: Bool
leafParserRoundtripProperty =
  all roundtrips (collectLeafExamples commandRegistry)
 where
  roundtrips (commandPath, exampleSpec) =
    case parseArgs (exampleCommand exampleSpec) of
      Right options -> commandPathOfRequest (optRequest options) == serviceDiagnosticPath commandPath
      Left _ -> False
  serviceDiagnosticPath ["admin", "services", action]
    | action `elem` ["list", "status", "logs"] = ["services", action]
  serviceDiagnosticPath ["admin", "services", "reconcile"] = ["reconcile"]
  serviceDiagnosticPath commandPath = commandPath

collectLeafExamples :: CommandSpec -> [([String], Example)]
collectLeafExamples = go []
 where
  go prefix spec =
    let commandPath =
          if name spec == "prodbox"
            then prefix
            else prefix ++ [name spec]
     in case children spec of
          [] ->
            case examples spec of
              firstExample : _ -> [(commandPath, firstExample)]
              [] -> []
          nested -> concatMap (go commandPath) nested

parseArgs :: [String] -> Either String Options
parseArgs argv =
  case validateCommandArgv argv of
    Left err -> Left err
    Right () ->
      case execParserPure defaultPrefs parserInfo argv of
        Success options -> Right options
        Failure failure -> Left (fst (renderFailure failure "prodbox"))
        CompletionInvoked _ -> Left "shell completion requested"

parsedTargetWorkerSchema :: Text.Text -> Either String TargetWorkerIngressSchema
parsedTargetWorkerSchema schemaToken = do
  parsed <-
    parseArgs
      [ "credential-provisioner"
      , "target-worker"
      , "--target"
      , "public-edge-tls-operation"
      , "--target-agent-identity"
      , "home@sha256:" <> replicate 64 'c'
      , "--material-schema"
      , Text.unpack schemaToken
      , "--image-digest"
      , "sha256:" <> replicate 64 'a'
      , "--request-digest"
      , replicate 64 'b'
      , "--deadline-micros"
      , "1"
      , "--pod-uid-file"
      , "/var/run/secrets/prodbox/pod-uid"
      , "--pod-name-file"
      , "/var/run/secrets/prodbox/pod-name"
      , "--service-account-token-file"
      , "/var/run/secrets/prodbox/token"
      , "--dry-run"
      ]
  case optRequest parsed of
    RunNative
      ( NativeCredentialProvisioner
          (CredentialProvisionerTargetWorker options _)
        ) -> Right (targetSecretWorkerExpectedSchema options)
    _ -> Left "expected parsed Target worker command"

parsedAdminAction :: String -> Either String (AdminAction, Bool)
parsedAdminAction token = do
  parsed <-
    parseArgs
      [ "admin-action"
      , "run"
      , "--action"
      , token
      , "--operation-id"
      , "admin-operation-1"
      , "--deadline-micros"
      , "123456"
      , "--pod-name-file"
      , "/var/run/prodbox/pod/name"
      , "--pod-uid-file"
      , "/var/run/prodbox/pod/uid"
      , "--service-account-token-file"
      , "/var/run/secrets/prodbox-vault/token"
      , "--dry-run"
      ]
  case optRequest parsed of
    RunNative
      command@( NativeAdminAction
                  ( AdminActionRun
                      AdminActionRunnerOptions
                        { adminActionRunnerExpectedAction = action
                        , adminActionRunnerOperationId = operationId
                        , adminActionRunnerDeadlineMicros = deadline
                        , adminActionRunnerPodNameFile = podNameFile
                        , adminActionRunnerPodUidFile = podUidFile
                        , adminActionRunnerServiceAccountTokenFile = tokenFile
                        }
                      (PlanOptions dryRun Nothing)
                    )
                )
        | operationId == "admin-operation-1"
            && deadline == 123456
            && podNameFile == "/var/run/prodbox/pod/name"
            && podUidFile == "/var/run/prodbox/pod/uid"
            && tokenFile == "/var/run/secrets/prodbox-vault/token"
            && dryRun ->
            Right (action, canRunWithoutRepoRoot command)
    _ -> Left "admin-action parser did not preserve its immutable metadata"

isLeft :: Either left right -> Bool
isLeft eitherValue =
  case eitherValue of
    Left _ -> True
    Right _ -> False

isRight :: Either left right -> Bool
isRight eitherValue =
  case eitherValue of
    Left _ -> False
    Right _ -> True

commandPathOfRequest :: CommandRequest -> [String]
commandPathOfRequest request =
  case request of
    RunTestList -> ["test", "list"]
    RunTestStatus _ -> ["test", "status"]
    RunTestCleanup _ -> ["test", "cleanup"]
    RunTestStorage -> ["test", "storage"]
    RunControlStatus -> ["control", "status"]
    RunControlLifecycleStatus -> ["control", "lifecycle-status"]
    RunLifecycleStatus -> ["status"]
    RunPlanDelete -> ["plan", "delete"]
    RunPlanReconcile -> ["plan", "reconcile"]
    RunLocalPlatformReconcile -> ["reconcile"]
    RunDevGatewayConfig _ _ -> ["dev", "config", "gateway"]
    RunOperations operation ->
      "operations" : case operation of
        ListOperations -> ["list"]
        ShowOperation _ -> ["show"]
        ResumeOperation _ -> ["resume"]
        CancelOperation _ -> ["cancel"]
    RunAwsCredentials ObserveAwsCredentials -> ["admin", "aws", "credentials", "status"]
    RunAwsCredentials VerifyAwsCredentials -> ["admin", "aws", "credentials", "verify"]
    RunAwsCredentials ReconcileAwsCredentials -> ["admin", "aws", "credentials", "reconcile"]
    RunAwsCredentials RevokeAwsCredentials -> ["admin", "aws", "credentials", "revoke"]
    RunAwsCredentials PrivilegesAwsCredentials -> ["admin", "aws", "credentials", "privileges"]
    RunAwsCredentials ExerciseAwsCredentials -> ["admin", "aws", "credentials", "privileges"]
    RunAwsCredentials InspectAwsCredentialPolicy -> ["admin", "aws", "credentials", "policy"]
    RunScopedAwsQuota action ->
      [ "admin"
      , "aws"
      , "quotas"
      , case action of
          CheckScopedAwsQuota -> "check"
          RequestScopedAwsQuota {} -> "request"
          ObserveScopedAwsQuotaRequests -> "status"
      ]
    RunStorageCanary action -> ["admin", "aws", "stack", "storage-canary", Text.unpack (storageCanaryActionText action)]
    RunStorageCanaryRecoveryPlan -> ["admin", "aws", "recovery", "plan", "storage-canary"]
    RunStorageCanaryRecoveryApply _ -> ["admin", "aws", "recovery", "apply", "storage-canary"]
    RunServices ListServices -> ["services", "list"]
    RunServices ObserveServices -> ["services", "status"]
    RunServices (ServicesLogs _ _) -> ["services", "logs"]
    RunServices DeleteSelectedComponent {} -> ["admin", "services", "delete"]
    RunServices (RestartSelectedRegistry _) -> ["admin", "services", "restart"]
    RunScopedVaultPki action ->
      [ "admin"
      , "vault"
      , "pki"
      , case action of
          ObserveVaultPki -> "status"
          IssueVaultTestCertificate -> "issue-test-cert"
      ]
    RunScopedVaultMaintenance action ->
      [ "admin"
      , "vault"
      , case action of
          ObserveScopedVault -> "status"
          RotateScopedUnlockBundle _ -> "rotate-unlock-bundle"
          RotateScopedTransitKey _ _ -> "rotate-transit-key"
          ResetScopedVaultInitialization _ -> "reset-ambiguous-initialization"
      ]
    RunOrdinaryDelete -> ["delete"]
    RunControlAuthorityDeploy -> ["control", "authority-deploy"]
    RunControlTargetAgentDeploy -> ["control", "target-agent-deploy"]
    RunControlAuthorityBackupDeploy -> ["control", "authority-backup-deploy"]
    RunControlPlan -> ["control", "plan"]
    RunControlReconcile -> ["control", "reconcile"]
    RunControlServices -> ["control", "services"]
    RunControlUnlock -> ["control", "unlock"]
    RunControlProtectedUnlock -> ["control", "protected-unlock"]
    RunControlVaultStatus -> ["control", "vault-status"]
    RunControlBrokerInit -> ["control", "broker-init"]
    RunControlBrokerUnseal -> ["control", "broker-unseal"]
    RunControlBrokerBaseline -> ["control", "broker-baseline"]
    RunControlBackup -> ["control", "backup"]
    RunControlRestore _ -> ["control", "restore"]
    RunControlDelete -> ["control", "delete"]
    RunControlArtifactImport _ _ -> ["control", "import-artifact"]
    RunControlArtifactDiscard _ -> ["control", "discard-artifact-staging"]
    RunControlInspectNodeArchive -> ["control", "inspect-node-archive"]
    RunControlInspectImageAttempt _ -> ["control", "inspect-image-attempt"]
    RunInternalKindController _ -> ["internal-kind-controller"]
    RunInternalKindFamilyController _ -> ["internal-kind-family-controller"]
    ShowCommands format ->
      case format of
        CommandsPlain -> ["commands"]
        CommandsTree -> ["commands"]
        CommandsJson -> ["commands"]
    ShowHelp _ -> ["help"]
    RunNative nativeCommand ->
      case nativeCommand of
        NativeAdminAction _ -> ["admin-action", "run"]
        NativeAws awsCommand ->
          "aws"
            : case awsCommand of
              AwsReapTestEbs _ -> ["ebs", "reap-test"]
              AwsAudit _ _ -> ["audit"]
        NativeBootstrapBroker brokerCommand ->
          "bootstrap-broker"
            : case brokerCommand of
              BootstrapBrokerStart _ -> ["start"]
              BootstrapBrokerSecretWorker {} -> ["secret-worker"]
        NativeControlPlane role _ -> [RuntimeRole.runtimeRoleName role, "start"]
        NativeRpcBirthController _ -> ["internal-rpc-birth-controller"]
        NativeCredentialProvisioner credentialCommand ->
          "credential-provisioner"
            : case credentialCommand of
              CredentialProvisionerExternalAcmeEabRun {} -> ["run"]
              CredentialProvisionerAwsAdminRun {} -> ["run"]
              CredentialProvisionerTargetWorker {} -> ["target-worker"]
        NativeCharts chartsCommand ->
          "charts"
            : case chartsCommand of
              ChartsList -> ["list"]
              ChartsStatus _ -> ["status"]
              ChartsDeploy {} -> ["reconcile"]
              ChartsDelete {} -> ["delete"]
        NativeDevCheck -> ["dev", "check"]
        NativeConfig configCommand ->
          "config"
            : case configCommand of
              ConfigSetup {} -> ["setup"]
              ConfigSetupFreshTest {} -> ["setup"]
              ConfigShow -> ["show"]
              ConfigValidate -> ["validate"]
              ConfigSchema -> ["schema"]
              ConfigGenerate FitObservedHost -> ["generate"]
              ConfigGenerate PortableDefault -> ["generate", "--portable"]
        NativeDns dnsCommand ->
          "dns"
            : case dnsCommand of
              DnsCheck -> ["check"]
        NativeDevDocs docsCommand ->
          ["dev", "docs"]
            ++ case docsCommand of
              DocsCheck -> ["check"]
              DocsGenerate -> ["generate"]
        NativeGateway gatewayCommand ->
          "gateway"
            : case gatewayCommand of
              GatewayDaemonCommand _ -> ["start"]
              GatewayStatusCommand _ -> ["status"]
              GatewayConfigGen _ _ -> ["config-gen"]
        NativeHost hostCommand ->
          case hostCommand of
            HostEnsureTools -> ["host", "ensure-tools"]
            HostCheckSesReadiness -> ["host", "check-ses-readiness"]
            HostCheckPorts -> ["host", "check-ports"]
            HostInfo -> ["host", "info"]
            HostFirewallGatewayRestrict _ -> ["host", "firewall", "gateway-restrict"]
            HostFirewallGatewayUnrestrict _ -> ["host", "firewall", "gateway-unrestrict"]
            -- Regrouped under `edge status` (Phase 5); the handler still
            -- routes through 'EdgeStatusCommand'.
            EdgeStatusCommand _ -> ["edge", "status"]
        NativeEdge edgeCommand ->
          "edge"
            : case edgeCommand of
              EdgeReconcile _ -> ["reconcile"]
        NativeClusterK8s k8sCommand ->
          "cluster"
            : case k8sCommand of
              K8sHealth -> ["health"]
              K8sWait _ _ -> ["wait"]
              K8sLogs _ _ -> ["workload-logs"]
        NativeDevLint lintCommand ->
          ["dev", "lint"]
            ++ case lintCommand of
              LintAll -> ["all"]
              LintFiles _ -> ["files"]
              LintDocs _ -> ["docs"]
              LintHaskell _ -> ["haskell"]
              LintChart -> ["chart"]
        NativeAwsStack pulumiCommand ->
          ["aws", "stack"]
            ++ case pulumiCommand of
              PulumiStackDiff target -> [awsStackCliName target, "diff"]
              PulumiEksPurgeDependents _ -> ["eks", "purge-dependents"]
              PulumiEksResources _ -> ["eks", "reconcile"]
              PulumiEksDestroy _ _ -> ["eks", "destroy"]
              PulumiTestResources _ -> ["test", "reconcile"]
              PulumiTestDestroy _ _ -> ["test", "destroy"]
              PulumiAwsSubzoneResources _ -> ["aws-subzone", "reconcile"]
              PulumiAwsSubzoneDestroy _ _ -> ["aws-subzone", "destroy"]
              PulumiAwsSesResources _ -> ["aws-ses", "reconcile"]
              PulumiAwsSesDestroy _ _ -> ["aws-ses", "destroy"]
              PulumiAwsSesMigrateBackend _ -> ["aws-ses", "migrate-backend"]
              PulumiPruneCorruptCheckpoint target _ ->
                case target of
                  PrunePerRunEks -> ["eks", "prune-corrupt-checkpoint"]
                  PrunePerRunSubzone -> ["aws-subzone", "prune-corrupt-checkpoint"]
                  PrunePerRunTest -> ["test", "prune-corrupt-checkpoint"]
              PulumiAdoptLegacyPlan stack ->
                [adoptStackSegment stack, "adopt-legacy", "plan"]
              PulumiAdoptLegacyApply stack _ _ ->
                [adoptStackSegment stack, "adopt-legacy", "apply"]
        NativeCluster rke2Command ->
          "cluster"
            : case rke2Command of
              Rke2Status -> ["status"]
              Rke2Start -> ["start"]
              Rke2Stop -> ["stop"]
              Rke2Restart -> ["restart"]
              Rke2Reconcile _ _ -> ["reconcile"]
              Rke2Delete _ _ -> ["delete"]
              Rke2FederationRegister _ _ -> ["federation", "register"]
              Rke2Logs _ -> ["logs"]
        NativeTest testCommand ->
          "test"
            : case testScope testCommand of
              TestInit _ -> ["init"]
              TestRun _ -> ["run"]
              TestRunAtRuntimeSocket _ _ -> ["run"]
              TestAll -> ["all"]
              TestLint -> ["lint"]
              TestUnit -> ["unit"]
              TestIntegration integrationSuite ->
                "integration"
                  : case integrationSuite of
                    IntegrationAll -> ["all"]
                    IntegrationCli -> ["cli"]
                    IntegrationDnsAws -> ["dns-aws"]
                    IntegrationAwsEks -> ["aws-eks"]
                    IntegrationAwsLifecycle -> ["aws-lifecycle"]
                    IntegrationEnv -> ["env"]
                    IntegrationGatewayDaemon -> ["gateway-daemon"]
                    IntegrationGatewayPods -> ["gateway-pods"]
                    IntegrationControlPlaneCounterexample -> ["control-plane-counterexample"]
                    IntegrationTeardownRecovery -> ["teardown-recovery"]
                    IntegrationCreateInterrupted -> ["create-interrupted"]
                    IntegrationCertificateScope -> ["certificate-scope"]
                    IntegrationCleanRoomHandoff -> ["clean-room-handoff"]
                    IntegrationCascadeQualification -> ["cascade-qualification"]
                    IntegrationCascadeQualificationReceipt -> ["cascade-qualification-receipt"]
                    IntegrationAwsLifecycleReceipt -> ["aws-lifecycle-receipt"]
                    IntegrationHaRke2Aws -> ["ha-rke2-aws"]
                    IntegrationLifecycle -> ["lifecycle"]
                    IntegrationPulumi -> ["pulumi"]
                    IntegrationEksVolumeRebind -> ["eks-volume-rebind"]
                    IntegrationChartsStorage -> ["charts-storage"]
                    IntegrationChartsPlatform -> ["charts-platform"]
                    IntegrationResourceGuardrails -> ["resource-guardrails"]
                    IntegrationDaemonBootstrap -> ["daemon-bootstrap"]
                    IntegrationPulsarBroker -> ["pulsar-broker"]
                    IntegrationChartsVscode -> ["charts-vscode"]
                    IntegrationChartsApi -> ["charts-api"]
                    IntegrationChartsWebsocket -> ["charts-websocket"]
                    IntegrationAdminRoutes -> ["admin-routes"]
                    IntegrationPublicDns -> ["public-dns"]
                    IntegrationKeycloakInvite -> ["keycloak-invite"]
                    IntegrationSealedVault -> ["sealed-vault"]
        NativeNuke _ -> ["nuke"]
        NativeDevTla -> ["dev", "tla-check"]
        NativeUsers usersCommand ->
          "users"
            : case usersCommand of
              UsersInvite {} -> ["invite"]
              UsersList _ -> ["list"]
              UsersRevoke {} -> ["revoke"]
        NativeVault vaultCommand ->
          "vault"
            : case vaultCommand of
              VaultStatus -> ["status"]
              VaultInit -> ["init"]
              VaultResetAmbiguousInitialization _ -> ["reset-ambiguous-initialization"]
              VaultUnseal -> ["unseal"]
              VaultSeal -> ["seal"]
              VaultReconcile -> ["reconcile"]
              VaultRotateUnlockBundle -> ["rotate-unlock-bundle"]
              VaultRotateTransitKey _ -> ["rotate-transit-key"]
              VaultPkiStatus -> ["pki", "status"]
              VaultPkiIssueTestCert -> ["pki", "issue-test-cert"]
        NativeWorkload workloadCommand ->
          "workload"
            : case workloadCommand of
              WorkloadStart _ -> ["start"]

-- | The @aws stack <name>@ path segment an adoptable stack is reached through.
adoptStackSegment :: AdoptableLegacyStack -> String
adoptStackSegment stack = case stack of
  AdoptAwsEks -> "eks"
  AdoptAwsEksSubzone -> "aws-subzone"
  AdoptAwsTest -> "test"
