{-# LANGUAGE DuplicateRecordFields #-}

module Prodbox.CLI.Spec
  ( ArgumentSpec (..)
  , CommandSpec (..)
  , Example (..)
  , OptionSpec (..)
  , commandRequestParser
  , commandRegistry
  , findCommandSpec
  , leafCommandPaths
  , outputOptionsParser
  )
where

import Control.Applicative (empty, (<|>))
import Data.List (find)
import Data.Text qualified as Text
import Numeric.Natural (Natural)
import Options.Applicative
  ( ReadM
  , auto
  , command
  , eitherReader
  , flag'
  , help
  , hsubparser
  , info
  , long
  , many
  , metavar
  , option
  , optional
  , progDesc
  , short
  , some
  , strArgument
  , strOption
  , switch
  , value
  )
import Options.Applicative qualified as Options
import Options.Applicative.Types (Parser (BindP))
import Prodbox.Bootstrap.Broker.KubernetesAttestation
  ( parseSecretWorkerOperation
  )
import Prodbox.CLI.Command
  ( AdminActionCommand (..)
  , AdoptableLegacyStack (..)
  , AwsAuditStack (..)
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
  , ControlPlaneLaunchOptions (..)
  , CoverageFlags (..)
  , CredentialProvisionerCommand (..)
  , CredentialProvisionerIngressSchema (..)
  , DaemonLaunchOptions (..)
  , DaemonStatusOptions (..)
  , DnsCommand (..)
  , DocsCommand (..)
  , EdgeCommand (..)
  , FederationRegisterOptions (..)
  , GatewayCommand (..)
  , HostCommand (..)
  , HostFitMode (..)
  , IntegrationSuite (..)
  , LintCommand (..)
  , NativeCommand (..)
  , NukeOptions (..)
  , OperationCommand (..)
  , PerRunPruneTarget (..)
  , PlanOptions (..)
  , Rke2DeleteFlags (..)
  , ScopedAwsQuotaCommand (..)
  , ServicesCommand (..)
  , TestCommand (..)
  , TestScope (..)
  , UsersCommand (..)
  , UsersListStatus (..)
  , VaultCommand (..)
  , VaultMaintenanceCommand (..)
  , VaultOperationConfirmation (..)
  , VaultPkiCommand (..)
  , WorkloadCommand (..)
  , WorkloadOptions (..)
  , parseNukeLocalDataDisposition
  )
import Prodbox.CLI.Output
  ( ColorMode (..)
  , OutputFormat (..)
  , OutputOptions (..)
  )
import Prodbox.ControlPlane.Client
  ( controlPlaneEndpointText
  , mkLifecycleAuthorityEndpoint
  )
import Prodbox.ControlPlane.Coordinate
  ( authorityScopeText
  , mkAuthorityScope
  )
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( TargetSecretId
  , allTargetSecretIds
  , targetSecretIdToken
  )
import Prodbox.ControlPlane.TargetSecretAgentExecution
  ( TargetAgentIdentity
  , mkTargetAgentIdentity
  )
import Prodbox.ControlPlane.TargetSecretWorker
  ( TargetWorkerImageDigest
  , TargetWorkerIngressSchema
  , mkTargetWorkerImageDigest
  , parseTargetWorkerIngressSchema
  , targetWorkerImageDigestText
  )
import Prodbox.ControlPlane.TargetSecretWorkerRuntime
  ( TargetSecretWorkerOptions (..)
  )
import Prodbox.K8s (defaultInfrastructureNamespaces)
import Prodbox.Lifecycle.AdminAction.Runner
  ( AdminActionRunnerOptions (..)
  )
import Prodbox.Lifecycle.Authority.AdminAction
  ( AdminAction (..)
  )
import Prodbox.Lifecycle.Authority.LocalPlatformOperation (LocalRemovalTarget (..))
import Prodbox.Lifecycle.AwsRemedy (AwsStackTarget (..))
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminWorker
  ( AwsAdminWorkerMode (..)
  , AwsAdminWorkerOptions (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.ExternalMaterialWorker
  ( ExternalMaterialWorkerOptions (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial
  ( mkOperatorMaterialOperationId
  , mkOperatorMaterialPermitId
  )
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( ProviderNetworkPurgeMode (..)
  , mkProviderNetworkPurgeApplyMode
  )
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Lifecycle.TargetCommitIntent (TargetValueDigest, mkTargetValueDigest)
import Prodbox.Runtime.Role
  ( RuntimeRole (..)
  , runtimeConfigMountPath
  , runtimeRoleConfigIdentity
  , runtimeRoleName
  )
import Prodbox.Subprocess.HostControllerArguments (parseHostControllerArguments)
import Prodbox.Substrate
  ( Substrate
  , defaultSubstrate
  , parseSubstrate
  )

data Example = Example
  { exampleCommand :: [String]
  , exampleDescription :: String
  }
  deriving (Eq, Show)

data OptionSpec = OptionSpec
  { longName :: String
  , shortName :: Maybe Char
  , optionMetavar :: Maybe String
  , description :: String
  , required :: Bool
  }
  deriving (Eq, Show)

-- | A positional argument a leaf command accepts. This is the
-- documentation source of truth for positionals the flat 'OptionSpec'
-- list cannot express (e.g. @charts status \<CHART\>@,
-- @gateway config-gen \<OUTPUT_PATH\>@, @help \<COMMAND_PATH...\>@). The
-- parser still derives positional handling from the
-- 'optparse-applicative' bindings in 'parserForPath'; this spec field
-- exists so the generated docs can render an "Arguments" column without
-- re-deriving it from the parser.
data ArgumentSpec = ArgumentSpec
  { argumentName :: String
  , argumentMetavar :: String
  , argumentDescription :: String
  , argumentOptional :: Bool
  , argumentRepeatable :: Bool
  }
  deriving (Eq, Show)

data CommandSpec = CommandSpec
  { name :: String
  , summary :: String
  , description :: String
  , children :: [CommandSpec]
  , arguments :: [ArgumentSpec]
  , options :: [OptionSpec]
  , examples :: [Example]
  }
  deriving (Eq, Show)

commandRegistry :: CommandSpec
commandRegistry =
  CommandSpec
    { name = "prodbox"
    , summary = "Home Kubernetes operator"
    , description = "Typed command registry for the supported prodbox command surface."
    , children =
        [ adminGroup
        , adminActionGroup
        , awsGroup
        , bootstrapBrokerGroup
        , credentialProvisionerGroup
        , controlPlaneRoleGroup LifecycleAuthorityRuntime
        , controlPlaneRoleGroup ProviderWorkerRuntime
        , controlPlaneRoleGroup AuthorityBackupRuntime
        , controlPlaneRoleGroup TlsRetentionRuntime
        , controlPlaneRoleGroup TargetSecretAgentRuntime
        , chartsGroup
        , clusterGroup
        , commandsLeaf
        , controlGroup
        , ordinaryDeleteLeaf
        , localPlatformReconcileLeaf
        , lifecycleStatusLeaf
        , lifecyclePlanGroup
        , operationsGroup
        , configGroup
        , devGroup
        , dnsGroup
        , edgeGroup
        , gatewayGroup
        , helpLeaf
        , hostGroup
        , internalKindControllerLeaf
        , internalKindFamilyControllerLeaf
        , internalRpcBirthControllerLeaf
        , nukeLeaf
        , servicesGroup []
        , testGroupSpec
        , usersGroup
        , vaultGroup
        , workloadGroup
        ]
    , arguments = []
    , options =
        [ flagOption "verbose" (Just 'v') Nothing "Enable verbose output"
        , flagOption "version" Nothing Nothing "Show version"
        , flagOption "config" Nothing (Just "PATH") "Select a configuration for supported commands"
        ]
    , examples =
        [ example ["config", "validate"] "Validate the binary-sibling Dhall config."
        , example ["test", "all"] "Run the full test surface."
        ]
    }

findCommandSpec :: [String] -> Maybe CommandSpec
findCommandSpec [] = Just commandRegistry
findCommandSpec path = go commandRegistry path
 where
  go spec [] = Just spec
  go spec (segment : remaining) = do
    child <- find ((== segment) . name) (children spec)
    go child remaining

leafCommandPaths :: [[String]]
leafCommandPaths = gather [] commandRegistry
 where
  gather prefix spec =
    case children spec of
      [] -> [prefix ++ [name spec] | name spec /= "prodbox"]
      nested ->
        concatMap (gather (prefix ++ nextPrefix)) nested
       where
        nextPrefix = [name spec | name spec /= "prodbox"]

commandRequestParser :: Parser CommandRequest
commandRequestParser = renderCommandRequestParser [] commandRegistry

renderCommandRequestParser :: [String] -> CommandSpec -> Parser CommandRequest
renderCommandRequestParser prefix spec =
  case children spec of
    [] ->
      case parserForPath currentPath of
        Just parser -> parser
        Nothing ->
          error ("Missing parser binding for command path: prodbox " ++ unwords currentPath)
    nested ->
      hsubparser
        ( mconcat
            [ command
                (name child)
                (info (renderCommandRequestParser currentPath child) (progDesc (summary child)))
            | child <- nested
            ]
        )
 where
  currentPath =
    if name spec == "prodbox"
      then prefix
      else prefix ++ [name spec]

parserForPath :: [String] -> Maybe (Parser CommandRequest)
parserForPath path =
  case path of
    ["control", "status"] -> Just (pure RunControlStatus)
    ["status"] -> Just (pure RunLifecycleStatus)
    ["plan", "delete"] -> Just (pure RunPlanDelete)
    ["plan", "reconcile"] -> Just (pure RunPlanReconcile)
    ["reconcile"] ->
      Just
        ( option
            (eitherReader parseLocalPlatformTarget)
            ( long "target"
                <> metavar "local"
                <> help "Reconcile applications on the selected local kind deployment"
            )
        )
    ["operations", "list"] -> Just (pure (RunOperations ListOperations))
    ["operations", "show"] -> Just (RunOperations . ShowOperation <$> strArgument (metavar "ID"))
    ["operations", "resume"] -> Just (RunOperations . ResumeOperation <$> strArgument (metavar "ID"))
    ["operations", "cancel"] -> Just (RunOperations . CancelOperation <$> strArgument (metavar "ID"))
    ["admin", "aws", "credentials", "status"] -> Just (pure (RunAwsCredentials ObserveAwsCredentials))
    ["admin", "aws", "credentials", "verify"] -> Just (pure (RunAwsCredentials VerifyAwsCredentials))
    ["admin", "aws", "credentials", "reconcile"] -> Just (pure (RunAwsCredentials ReconcileAwsCredentials))
    ["admin", "aws", "credentials", "revoke"] -> Just (pure (RunAwsCredentials RevokeAwsCredentials))
    ["admin", "aws", "credentials", "policy"] ->
      Just (pure (RunAwsCredentials InspectAwsCredentialPolicy))
    ["admin", "aws", "quotas", "check"] -> Just (pure (RunScopedAwsQuota CheckScopedAwsQuota))
    ["admin", "aws", "quotas", "status"] -> Just (pure (RunScopedAwsQuota ObserveScopedAwsQuotaRequests))
    ["admin", "aws", "quotas", "request"] ->
      Just
        ( RunScopedAwsQuota . RequestScopedAwsQuota
            <$> option
              (eitherReader parseStorageQuota)
              (long "desired" <> metavar "BUCKETS" <> value 1 <> help "Required quota for the selected S3 workload")
        )
    ["admin", "aws", "credentials", "privileges"] ->
      Just
        ( RunAwsCredentials
            <$> Options.flag
              PrivilegesAwsCredentials
              ExerciseAwsCredentials
              ( long "exercise"
                  <> help "Exercise the generated credential through the selected Authority and Provider Worker"
              )
        )
    ["admin", "aws", "stack", "storage-canary", "status"] -> Just (pure (RunStorageCanary Canary.CanaryStatus))
    ["admin", "aws", "stack", "storage-canary", "reconcile"] -> Just (pure (RunStorageCanary Canary.CanaryReconcile))
    ["admin", "aws", "stack", "storage-canary", "delete"] ->
      Just
        ( RunStorageCanary Canary.CanaryDelete
            <$ flag' () (long "yes" <> help "Confirm storage-canary deletion")
        )
    ["admin", "aws", "recovery", "plan", "storage-canary"] -> Just (pure RunStorageCanaryRecoveryPlan)
    ["admin", "aws", "recovery", "apply", "storage-canary"] ->
      Just
        ( RunStorageCanaryRecoveryApply
            <$> option
              (sha256OptionReader "--plan-digest")
              ( long "plan-digest"
                  <> metavar "SHA256"
                  <> help "Digest from the current storage-canary recovery plan"
              )
            <* flag' () (long "yes" <> help "Confirm resuming the recorded operation")
        )
    ["services", action]
      | action `elem` ["list", "status", "logs"] ->
          parserForPath ["admin", "services", action]
    ["admin", "services", "list"] -> Just (pure (RunServices ListServices))
    ["admin", "services", "status"] -> Just (pure (RunServices ObserveServices))
    ["admin", "services", "logs"] ->
      Just
        ( RunServices
            <$> ( ServicesLogs
                    <$> strArgument (metavar "COMPONENT")
                    <*> option auto (long "tail" <> metavar "INTEGER" <> value 50 <> help "Lines per container (1 to 1000)")
                )
        )
    ["admin", "services", "reconcile"] -> Just (pure RunLocalPlatformReconcile)
    ["admin", "services", "delete"] ->
      Just
        ( RunServices
            <$> Options.argument (eitherReader deleteServiceComponent) (metavar "COMPONENT")
            <* flag' () (long "yes" <> help "Confirm removal from the selected specification")
        )
    ["admin", "services", "restart"] ->
      Just
        ( RunServices . RestartSelectedRegistry
            <$> ( Options.argument (eitherReader restartServiceComponent) (metavar "COMPONENT")
                    *> optional
                      (strOption (long "operation-id" <> metavar "ID" <> help "Resume an exact retained Registry restart"))
                )
        )
    ["admin", "vault", "pki", "status"] -> Just (pure (RunScopedVaultPki ObserveVaultPki))
    ["admin", "vault", "pki", "issue-test-cert"] -> Just (pure (RunScopedVaultPki IssueVaultTestCertificate))
    ["admin", "vault", "status"] -> Just (pure (RunScopedVaultMaintenance ObserveScopedVault))
    ["admin", "vault", "rotate-unlock-bundle"] ->
      Just (RunScopedVaultMaintenance . RotateScopedUnlockBundle <$> vaultConfirmationParser)
    ["admin", "vault", "rotate-transit-key"] ->
      Just
        ( RunScopedVaultMaintenance
            <$> (RotateScopedTransitKey . Text.pack <$> strArgument (metavar "KEY") <*> vaultConfirmationParser)
        )
    ["admin", "vault", "reset-ambiguous-initialization"] ->
      Just
        ( RunScopedVaultMaintenance . ResetScopedVaultInitialization
            <$> vaultConfirmationParser
            <* flag' () (long "yes" <> help "Confirm replacement of the original storage generation")
        )
    ["delete"] -> Just (RunOrdinaryDelete <$ flag' () (long "yes" <> help "Confirm the deletion"))
    ["control", "lifecycle-status"] -> Just (pure RunControlLifecycleStatus)
    ["control", "authority-deploy"] -> Just (pure RunControlAuthorityDeploy)
    ["control", "target-agent-deploy"] -> Just (pure RunControlTargetAgentDeploy)
    ["control", "authority-backup-deploy"] -> Just (pure RunControlAuthorityBackupDeploy)
    ["control", "plan"] -> Just (pure RunControlPlan)
    ["control", "reconcile"] -> Just (pure RunControlReconcile)
    ["control", "services"] -> Just (pure RunControlServices)
    ["control", "unlock"] -> Just (pure RunControlUnlock)
    ["control", "protected-unlock"] -> Just (pure RunControlProtectedUnlock)
    ["control", "vault-status"] -> Just (pure RunControlVaultStatus)
    ["control", "broker-init"] -> Just (pure RunControlBrokerInit)
    ["control", "broker-unseal"] -> Just (pure RunControlBrokerUnseal)
    ["control", "broker-baseline"] -> Just (pure RunControlBrokerBaseline)
    ["control", "backup"] -> Just (pure RunControlBackup)
    ["control", "restore"] ->
      Just
        ( RunControlRestore
            <$> strArgument (metavar "BACKUP")
            <* flag' () (long "yes" <> help "Confirm replacing the retained Vault and MinIO data with the backup")
        )
    ["control", "delete"] ->
      Just
        ( RunControlDelete
            <$ flag' () (long "yes" <> help "Confirm removal of the recorded node, volume and network")
        )
    ["control", "import-artifact"] ->
      Just (RunControlArtifactImport <$> strArgument (metavar "ROLE") <*> strArgument (metavar "SOURCE"))
    ["control", "discard-artifact-staging"] ->
      Just (RunControlArtifactDiscard <$> strArgument (metavar "ROLE"))
    ["control", "inspect-node-archive"] -> Just (pure RunControlInspectNodeArchive)
    ["control", "inspect-image-attempt"] ->
      Just (RunControlInspectImageAttempt <$> strArgument (metavar "OPERATION"))
    ["internal-rpc-birth-controller"] -> Just internalRpcBirthControllerParser
    ["internal-kind-family-controller"] -> Just internalKindFamilyControllerParser
    ["internal-kind-controller"] ->
      Just (RunInternalKindController <$> many (strArgument (metavar "ENVELOPE")))
    ["admin-action", "run"] ->
      Just (RunNative . NativeAdminAction <$> adminActionRunParser)
    ["aws", "ebs", "reap-test"] ->
      Just $
        fmap
          (RunNative . NativeAws . AwsReapTestEbs)
          (yesSwitchParser "Confirm deletion of test-scoped EBS volumes")
    ["aws", "audit"] ->
      Just $
        fmap
          (\(stack, emitScript) -> RunNative (NativeAws (AwsAudit stack emitScript)))
          ( (,)
              <$> optional
                ( option
                    (eitherReader parseAuditStack)
                    ( long "stack"
                        <> metavar "STACK"
                        <> help "Stack to inventory: eks or test (both when omitted)"
                    )
                )
              <*> switch
                ( long "emit-readonly-script"
                    <> help "Print the reads as a read-only AWS CLI script instead of taking the inventory"
                )
          )
    ["bootstrap-broker", "start"] ->
      Just $
        fmap
          (RunNative . NativeBootstrapBroker . BootstrapBrokerStart)
          brokerLaunchOptionsParser
    ["bootstrap-broker", "secret-worker"] ->
      Just
        ( RunNative
            . NativeBootstrapBroker
            <$> ( BootstrapBrokerSecretWorker
                    <$> option
                      (eitherReader (either (Left . Text.unpack) Right . parseSecretWorkerOperation . Text.pack))
                      ( long "operation"
                          <> metavar "OPERATION"
                          <> help "Closed Bootstrap secret-worker operation tag"
                      )
                    <*> strOption
                      ( long "config"
                          <> metavar "PATH"
                          <> help "Mounted Bootstrap Broker Dhall config path"
                      )
                )
        )
    ["credential-provisioner", "run"] ->
      Just (RunNative . NativeCredentialProvisioner <$> credentialProvisionerRunParser)
    ["credential-provisioner", "target-worker"] ->
      Just (RunNative . NativeCredentialProvisioner <$> targetSecretWorkerParser)
    [roleName, "start"]
      | Just role <- controlPlaneRoleByName roleName ->
          Just $
            fmap
              (RunNative . NativeControlPlane role)
              controlPlaneLaunchOptionsParser
    ["charts", "list"] -> Just (pure (RunNative (NativeCharts ChartsList)))
    ["charts", "status"] ->
      Just (fmap (RunNative . NativeCharts . ChartsStatus) (strArgument (metavar "CHART")))
    ["charts", "reconcile"] ->
      Just $
        fmap
          ( \(chartName, substrate, options') ->
              RunNative (NativeCharts (ChartsDeploy chartName substrate options'))
          )
          ( (,,)
              <$> strArgument (metavar "CHART")
              <*> substrateOptionParser
              <*> planOptionsParser
          )
    ["charts", "delete"] ->
      Just $
        ( \chartName substrate confirmed options' ->
            RunNative (NativeCharts (ChartsDelete chartName substrate confirmed options'))
        )
          <$> strArgument (metavar "CHART")
          <*> substrateOptionParser
          <*> yesSwitchParser "Skip confirmation prompt"
          <*> planOptionsParser
    ["dev", "check"] -> Just (pure (RunNative NativeDevCheck))
    ["dev", "config", "gateway"] ->
      Just $
        RunDevGatewayConfig
          <$> strArgument (metavar "OUTPUT_PATH")
          <*> optional
            (strOption (long "node-id" <> metavar "NODE_ID" <> help "Node ID in the selected local topology"))
    ["commands"] ->
      Just $
        commandsTreeParser
          <|> commandsJsonParser
          <|> pure (ShowCommands CommandsPlain)
    ["config", "setup"] ->
      Just $
        ( \options fresh registryPort ->
            RunNative
              (NativeConfig ((if fresh then ConfigSetupFreshTest else ConfigSetup) options registryPort))
        )
          <$> configSetupPlanOptionsParser
          <*> switch (long "fresh-test" <> help "Enroll only a new test root; requires --config")
          <*> optional
            ( option
                (eitherReader parseRegistryHostPort)
                (long "registry-host-port" <> metavar "PORT" <> help registryHostPortHelp)
            )
    ["config", "show"] ->
      Just (pure (RunNative (NativeConfig ConfigShow)))
    ["config", "validate"] -> Just (pure (RunNative (NativeConfig ConfigValidate)))
    ["config", "schema"] -> Just (pure (RunNative (NativeConfig ConfigSchema)))
    ["config", "generate"] ->
      Just (fmap (RunNative . NativeConfig . ConfigGenerate) hostFitModeParser)
    ["vault", "status"] -> Just (pure (RunNative (NativeVault VaultStatus)))
    ["vault", "init"] -> Just (pure (RunNative (NativeVault VaultInit)))
    ["vault", "reset-ambiguous-initialization"] ->
      Just $
        fmap
          (RunNative . NativeVault . VaultResetAmbiguousInitialization)
          (yesSwitchParser "Confirm replacement of the ambiguous Vault storage generation")
    ["vault", "unseal"] -> Just (pure (RunNative (NativeVault VaultUnseal)))
    ["vault", "seal"] -> Just (pure (RunNative (NativeVault VaultSeal)))
    ["vault", "reconcile"] -> Just (pure (RunNative (NativeVault VaultReconcile)))
    ["vault", "rotate-unlock-bundle"] ->
      Just (pure (RunNative (NativeVault VaultRotateUnlockBundle)))
    ["vault", "rotate-transit-key"] ->
      Just (fmap (RunNative . NativeVault . VaultRotateTransitKey) (strArgument (metavar "KEY")))
    ["vault", "pki", "status"] -> Just (pure (RunNative (NativeVault VaultPkiStatus)))
    ["vault", "pki", "issue-test-cert"] ->
      Just (pure (RunNative (NativeVault VaultPkiIssueTestCert)))
    ["dns", "check"] -> Just (pure (RunNative (NativeDns DnsCheck)))
    ["dev", "docs", "check"] -> Just (pure (RunNative (NativeDevDocs DocsCheck)))
    ["dev", "docs", "generate"] -> Just (pure (RunNative (NativeDevDocs DocsGenerate)))
    ["gateway", "start"] ->
      Just (fmap (RunNative . NativeGateway . GatewayDaemonCommand) daemonLaunchOptionsParser)
    ["gateway", "status"] ->
      Just (fmap (RunNative . NativeGateway . GatewayStatusCommand) daemonStatusOptionsParser)
    ["gateway", "config-gen"] ->
      Just $
        fmap
          (\(outputPath, nodeId) -> RunNative (NativeGateway (GatewayConfigGen outputPath nodeId)))
          ( (,)
              <$> strArgument (metavar "OUTPUT_PATH")
              <*> strOption
                ( long "node-id"
                    <> metavar "NODE_ID"
                    <> help "Node ID for the generated config"
                )
          )
    ["help"] -> Just (ShowHelp <$> some (strArgument (metavar "COMMAND_PATH")))
    ["host", "ensure-tools"] -> Just (pure (RunNative (NativeHost HostEnsureTools)))
    ["host", "check-ses-readiness"] -> Just (pure (RunNative (NativeHost HostCheckSesReadiness)))
    ["host", "check-ports"] -> Just (pure (RunNative (NativeHost HostCheckPorts)))
    ["host", "info"] -> Just (pure (RunNative (NativeHost HostInfo)))
    ["host", "firewall", "gateway-restrict"] ->
      Just (RunNative . NativeHost . HostFirewallGatewayRestrict <$> gatewayNodePortParser)
    ["host", "firewall", "gateway-unrestrict"] ->
      Just (RunNative . NativeHost . HostFirewallGatewayUnrestrict <$> gatewayNodePortParser)
    ["edge", "status"] ->
      Just (fmap (RunNative . NativeHost . EdgeStatusCommand) substrateOptionParser)
    ["edge", "reconcile"] ->
      Just (fmap (RunNative . NativeEdge . EdgeReconcile) planOptionsParser)
    ["cluster", "health"] -> Just (pure (RunNative (NativeClusterK8s K8sHealth)))
    ["cluster", "wait"] ->
      Just $
        fmap
          ( \(timeoutSeconds, namespaces) ->
              RunNative (NativeClusterK8s (K8sWait (maybe 300 id timeoutSeconds) (defaultNamespaces namespaces)))
          )
          ( (,)
              <$> optional
                ( option
                    auto
                    ( long "timeout"
                        <> short 't'
                        <> metavar "INTEGER"
                        <> help "Timeout in seconds"
                    )
                )
              <*> manyStringsOption "namespace" 'n' "Namespace to wait for"
          )
    ["cluster", "workload-logs"] ->
      Just $
        fmap
          ( \(namespaces, tailLines) ->
              RunNative (NativeClusterK8s (K8sLogs (defaultNamespaces namespaces) (maybe 10 id tailLines)))
          )
          ( (,)
              <$> manyStringsOption "namespace" 'n' "Namespace to get logs from"
              <*> optional
                ( option
                    auto
                    ( long "tail"
                        <> metavar "INTEGER"
                        <> help "Number of log lines per container"
                    )
                )
          )
    ["dev", "lint", "all"] -> Just (pure (RunNative (NativeDevLint LintAll)))
    ["dev", "lint", "files"] -> Just (fmap (RunNative . NativeDevLint . LintFiles) writeSwitchParser)
    ["dev", "lint", "docs"] -> Just (fmap (RunNative . NativeDevLint . LintDocs) writeSwitchParser)
    ["dev", "lint", "haskell"] -> Just (fmap (RunNative . NativeDevLint . LintHaskell) writeSwitchParser)
    ["dev", "lint", "chart"] -> Just (pure (RunNative (NativeDevLint LintChart)))
    ["aws", "stack", "eks", "reconcile"] ->
      Just (fmap (RunNative . NativeAwsStack . PulumiEksResources) planOptionsParser)
    ["aws", "stack", "eks", "diff"] -> Just (pure (RunNative (NativeAwsStack (PulumiStackDiff AwsEksTarget))))
    ["aws", "stack", "eks", "purge-dependents"] -> Just networkPurgeParser
    ["aws", "stack", "test", "diff"] -> Just (pure (RunNative (NativeAwsStack (PulumiStackDiff AwsTestTarget))))
    ["aws", "stack", "aws-subzone", "diff"] -> Just (pure (RunNative (NativeAwsStack (PulumiStackDiff AwsSubzoneTarget))))
    ["aws", "stack", "aws-ses", "diff"] -> Just (pure (RunNative (NativeAwsStack (PulumiStackDiff AwsSesTarget))))
    ["aws", "stack", "eks", "destroy"] ->
      Just $
        fmap
          (\(confirmed, planOptions') -> RunNative (NativeAwsStack (PulumiEksDestroy confirmed planOptions')))
          ((,) <$> yesSwitchParser destroyConfirmationHelp <*> planOptionsParser)
    ["aws", "stack", "test", "reconcile"] ->
      Just (fmap (RunNative . NativeAwsStack . PulumiTestResources) planOptionsParser)
    ["aws", "stack", "test", "destroy"] ->
      Just $
        fmap
          (\(confirmed, planOptions') -> RunNative (NativeAwsStack (PulumiTestDestroy confirmed planOptions')))
          ((,) <$> yesSwitchParser destroyConfirmationHelp <*> planOptionsParser)
    ["aws", "stack", "aws-subzone", "reconcile"] ->
      Just (fmap (RunNative . NativeAwsStack . PulumiAwsSubzoneResources) planOptionsParser)
    ["aws", "stack", "aws-subzone", "destroy"] ->
      Just $
        fmap
          ( \(confirmed, planOptions') ->
              RunNative (NativeAwsStack (PulumiAwsSubzoneDestroy confirmed planOptions'))
          )
          ((,) <$> yesSwitchParser destroyConfirmationHelp <*> planOptionsParser)
    ["aws", "stack", "aws-ses", "reconcile"] ->
      Just (fmap (RunNative . NativeAwsStack . PulumiAwsSesResources) planOptionsParser)
    ["aws", "stack", "aws-ses", "destroy"] ->
      Just $
        fmap
          ( \(confirmed, planOptions') ->
              RunNative (NativeAwsStack (PulumiAwsSesDestroy confirmed planOptions'))
          )
          ((,) <$> yesSwitchParser destroyConfirmationHelp <*> planOptionsParser)
    ["aws", "stack", "aws-ses", "migrate-backend"] ->
      Just (fmap (RunNative . NativeAwsStack . PulumiAwsSesMigrateBackend) planOptionsParser)
    ["aws", "stack", "eks", "prune-corrupt-checkpoint"] ->
      Just
        (fmap (prunePerRunCheckpointCommand PrunePerRunEks) (yesSwitchParser "Skip confirmation prompts"))
    ["aws", "stack", "test", "prune-corrupt-checkpoint"] ->
      Just
        (fmap (prunePerRunCheckpointCommand PrunePerRunTest) (yesSwitchParser "Skip confirmation prompts"))
    ["aws", "stack", "aws-subzone", "prune-corrupt-checkpoint"] ->
      Just
        (fmap (prunePerRunCheckpointCommand PrunePerRunSubzone) (yesSwitchParser "Skip confirmation prompts"))
    ["aws", "stack", "eks", "adopt-legacy", "plan"] ->
      Just (pure (adoptLegacyPlanCommand AdoptAwsEks))
    ["aws", "stack", "eks", "adopt-legacy", "apply"] ->
      Just (adoptLegacyApplyParser AdoptAwsEks)
    ["aws", "stack", "test", "adopt-legacy", "plan"] ->
      Just (pure (adoptLegacyPlanCommand AdoptAwsTest))
    ["aws", "stack", "test", "adopt-legacy", "apply"] ->
      Just (adoptLegacyApplyParser AdoptAwsTest)
    ["aws", "stack", "aws-subzone", "adopt-legacy", "plan"] ->
      Just (pure (adoptLegacyPlanCommand AdoptAwsEksSubzone))
    ["aws", "stack", "aws-subzone", "adopt-legacy", "apply"] ->
      Just (adoptLegacyApplyParser AdoptAwsEksSubzone)
    ["users", "invite"] ->
      Just $
        ( \email maybeRole planOptions' ->
            RunNative (NativeUsers (UsersInvite email maybeRole planOptions'))
        )
          <$> strArgument (metavar "EMAIL")
          <*> optional
            ( strOption
                ( long "role"
                    <> metavar "ROLE"
                    <> help "Operator-defined role to assign on invite"
                )
            )
          <*> planOptionsParser
    ["users", "list"] ->
      Just $
        fmap
          (RunNative . NativeUsers . UsersList)
          ( flag'
              UsersVerified
              ( long "status"
                  <> short 's'
                  <> help "Filter by status: verified (omit flag for all users)"
              )
              <|> flag' UsersUnverified (long "status-unverified" <> help "Filter by status: unverified")
              <|> pure UsersAll
          )
    ["users", "revoke"] ->
      Just $
        ( \ident hardDelete planOptions' ->
            RunNative (NativeUsers (UsersRevoke ident hardDelete planOptions'))
        )
          <$> strArgument (metavar "EMAIL_OR_USER_ID")
          <*> switch (long "delete" <> help "Fully delete the user instead of disabling")
          <*> planOptionsParser
    ["cluster", "status"] -> Just (pure (RunNative (NativeCluster Rke2Status)))
    ["cluster", "start"] -> Just (pure (RunNative (NativeCluster Rke2Start)))
    ["cluster", "stop"] -> Just (pure (RunNative (NativeCluster Rke2Stop)))
    ["cluster", "restart"] -> Just (pure (RunNative (NativeCluster Rke2Restart)))
    ["cluster", "reconcile"] ->
      Just
        ( fmap
            (RunNative . NativeCluster)
            (Rke2Reconcile <$> planOptionsParser <*> withPublicEdgeSwitch)
        )
    ["cluster", "delete"] ->
      Just (rke2DeleteParser <$> rke2DeleteFlagsParser <*> planOptionsParser)
    ["cluster", "federation", "register"] ->
      Just $
        ( \childClusterId options' -> RunNative (NativeCluster (Rke2FederationRegister childClusterId options'))
        )
          <$> strArgument (metavar "CHILD")
          <*> federationRegisterOptionsParser
    ["cluster", "logs"] ->
      Just $
        fmap
          (RunNative . NativeCluster . Rke2Logs)
          ( optional
              ( option
                  auto
                  ( long "lines"
                      <> short 'n'
                      <> metavar "INTEGER"
                      <> help "Number of log lines to show"
                  )
              )
          )
    ["test", "init"] -> Just testInitParser
    ["test", "list"] -> Just (pure RunTestList)
    ["test", "storage"] -> Just (pure RunTestStorage)
    ["test", "status"] -> Just (RunTestStatus <$> strArgument (metavar "RUN_ID"))
    ["test", "cleanup"] -> Just (RunTestCleanup <$> strArgument (metavar "RUN_ID"))
    ["test", "run"] -> Just testRunParser
    ["test", "all"] -> Just (withCoverage TestAll)
    ["test", "lint"] ->
      Just
        ( pure
            (RunNative (NativeTest (TestCommand TestLint (CoverageFlags False Nothing) defaultSubstrate False)))
        )
    ["test", "unit"] -> Just (withCoverage TestUnit)
    ["test", "integration", "all"] -> Just (withCoverage (TestIntegration IntegrationAll))
    ["test", "integration", "cli"] -> Just (withCoverage (TestIntegration IntegrationCli))
    ["test", "integration", "dns-aws"] -> Just (withCoverage (TestIntegration IntegrationDnsAws))
    ["test", "integration", "aws-eks"] -> Just (withCoverage (TestIntegration IntegrationAwsEks))
    ["test", "integration", "aws-lifecycle"] -> Just (withCoverage (TestIntegration IntegrationAwsLifecycle))
    ["test", "integration", "env"] -> Just (withCoverage (TestIntegration IntegrationEnv))
    ["test", "integration", "gateway-daemon"] -> Just (withCoverage (TestIntegration IntegrationGatewayDaemon))
    ["test", "integration", "gateway-pods"] -> Just gatewayPodsTestParser
    ["test", "integration", "control-plane-counterexample"] ->
      Just (withCoverage (TestIntegration IntegrationControlPlaneCounterexample))
    ["test", "integration", "teardown-recovery"] ->
      Just (withCoverage (TestIntegration IntegrationTeardownRecovery))
    ["test", "integration", "certificate-scope"] ->
      Just (withCoverage (TestIntegration IntegrationCertificateScope))
    ["test", "integration", "clean-room-handoff"] ->
      Just (withCoverage (TestIntegration IntegrationCleanRoomHandoff))
    ["test", "integration", "cascade-qualification"] ->
      Just (withCoverage (TestIntegration IntegrationCascadeQualification))
    ["test", "integration", "cascade-qualification-receipt"] ->
      Just (withCoverage (TestIntegration IntegrationCascadeQualificationReceipt))
    ["test", "integration", "aws-lifecycle-receipt"] ->
      Just (withCoverage (TestIntegration IntegrationAwsLifecycleReceipt))
    ["test", "integration", "ha-rke2-aws"] -> Just (withCoverage (TestIntegration IntegrationHaRke2Aws))
    ["test", "integration", "lifecycle"] -> Just (withCoverage (TestIntegration IntegrationLifecycle))
    ["test", "integration", "pulumi"] -> Just (withCoverage (TestIntegration IntegrationPulumi))
    ["test", "integration", "eks-volume-rebind"] -> Just (withCoverage (TestIntegration IntegrationEksVolumeRebind))
    ["test", "integration", "charts-storage"] -> Just (withCoverage (TestIntegration IntegrationChartsStorage))
    ["test", "integration", "charts-platform"] -> Just (withCoverage (TestIntegration IntegrationChartsPlatform))
    ["test", "integration", "resource-guardrails"] -> Just (withCoverage (TestIntegration IntegrationResourceGuardrails))
    ["test", "integration", "daemon-bootstrap"] -> Just (withCoverage (TestIntegration IntegrationDaemonBootstrap))
    ["test", "integration", "pulsar-broker"] -> Just (withCoverage (TestIntegration IntegrationPulsarBroker))
    ["test", "integration", "charts-vscode"] -> Just (withCoverage (TestIntegration IntegrationChartsVscode))
    ["test", "integration", "charts-api"] -> Just (withCoverage (TestIntegration IntegrationChartsApi))
    ["test", "integration", "charts-websocket"] -> Just (withCoverage (TestIntegration IntegrationChartsWebsocket))
    ["test", "integration", "admin-routes"] -> Just (withCoverage (TestIntegration IntegrationAdminRoutes))
    ["test", "integration", "public-dns"] -> Just (withCoverage (TestIntegration IntegrationPublicDns))
    ["test", "integration", "keycloak-invite"] -> Just (withCoverage (TestIntegration IntegrationKeycloakInvite))
    ["test", "integration", "sealed-vault"] -> Just (withCoverage (TestIntegration IntegrationSealedVault))
    ["nuke"] ->
      Just
        ( fmap
            (RunNative . NativeNuke)
            ( NukeOptions
                <$> switch (long "dry-run" <> help "Render the teardown plan without mutating state")
                <*> optional
                  ( strOption
                      ( long "plan-file"
                          <> metavar "PATH"
                          <> help "Write the rendered plan to a file"
                      )
                  )
                <*> optional
                  ( strOption
                      ( long "receipt"
                          <> metavar "ABSOLUTE_PATH"
                          <> help
                            "External durable receipt path (required for apply; optional for --dry-run)"
                      )
                  )
                <*> optional
                  ( option
                      (eitherReader parseNukeLocalDataDisposition)
                      ( long "local-data"
                          <> metavar "retain|delete"
                          <> help
                            "Explicit disposition of the retained local data root (required for apply; optional for --dry-run)"
                      )
                  )
            )
        )
    ["dev", "tla-check"] -> Just (pure (RunNative NativeDevTla))
    ["workload", "start"] ->
      Just (fmap (RunNative . NativeWorkload . WorkloadStart) workloadOptionsParser)
    _ -> Nothing

internalRpcBirthControllerPrefix :: [(String, String, String)]
internalRpcBirthControllerPrefix =
  [ ("config", "PATH", "Exact pinned import-free controller settings file")
  , ("request", "PATH", "Exact pinned original controller request file")
  , ("input-fingerprint", "SHA256", "Published executable/settings/request fingerprint")
  , ("operation-key", "SHA256", "Original operation execution key")
  , ("outer-ns", "NANOSECONDS", "Original monotonic outer deadline")
  , ("work-ns", "NANOSECONDS", "Original monotonic work deadline")
  , ("hard-ns", "NANOSECONDS", "Original monotonic hard deadline")
  , ("stop-ns", "NANOSECONDS", "Original monotonic stop deadline")
  ]

internalKindControllerLeaf :: CommandSpec
internalKindControllerLeaf =
  leafWithArgs
    "internal-kind-controller"
    "Run one managed kind node attempt"
    "Internal program submitted by the kind launcher inside the kind controller unit. Exact retained records, artifacts and an observed placement are required; arguments alone grant no admission and only a test identity is admitted."
    [ argument "selected" "SELECTED" "Absolute path of the selected bootstrap configuration."
    , argument "operation" "OPERATION" "Exact retained operation identifier."
    , argument "client-path" "CLIENT" "Absolute path of the launching executable."
    , argument "client-digest" "DIGEST" "SHA-256 digest of the launching executable."
    , argument "result" "RESULT" "Path where one result line is written."
    , argument "outer-ns" "NANOSECONDS" "Original monotonic outer deadline."
    , argument "work-ns" "NANOSECONDS" "Original monotonic work deadline."
    , argument "hard-ns" "NANOSECONDS" "Original monotonic hard deadline."
    , argument "stop-ns" "NANOSECONDS" "Original monotonic stop deadline."
    , argument "finish-ns" "NANOSECONDS" "Original monotonic finish deadline."
    ]
    []
    [ example
        [ "internal-kind-controller"
        , "/path/selected.dhall"
        , "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
        , "/path/prodbox"
        , "sha256:" ++ replicate 64 'a'
        , "/path/result"
        , "900000000000"
        , "600000000000"
        , "610000000000"
        , "640000000000"
        , "700000000000"
        ]
        "Closed envelope supplied by the kind launcher"
    ]

internalRpcBirthControllerFinish :: (String, String, String)
internalRpcBirthControllerFinish =
  ("finish-ns", "NANOSECONDS", "Original monotonic finish deadline")

internalRpcBirthControllerLeaf :: CommandSpec
internalRpcBirthControllerLeaf =
  leaf
    "internal-rpc-birth-controller"
    "Run the pinned operation-owned RPC birth controller"
    "Internal closed program submitted by the owned host family. Exact pinned files and an observed original process owner are required; arguments alone grant no admission."
    [ requiredOption flag Nothing placeholder detail
    | (flag, placeholder, detail) <-
        internalRpcBirthControllerPrefix ++ [internalRpcBirthControllerFinish]
    ]
    [ example
        [ "internal-rpc-birth-controller"
        , "--config"
        , "/run/prodbox/controller/settings.cbor"
        , "--request"
        , "/run/prodbox/controller/request.cbor"
        , "--input-fingerprint"
        , replicate 64 'a'
        , "--operation-key"
        , replicate 64 'b'
        , "--outer-ns"
        , "50000000000"
        , "--work-ns"
        , "40000000000"
        , "--hard-ns"
        , "42000000000"
        , "--stop-ns"
        , "45000000000"
        , "--finish-ns"
        , "47000000000"
        ]
        "Closed envelope supplied by the operation publisher"
    ]

internalRpcBirthControllerParser :: Parser CommandRequest
internalRpcBirthControllerParser =
  BindP
    (concat <$> traverse field (internalRpcBirthControllerPrefix ++ [internalRpcBirthControllerFinish]))
    parse
 where
  parse arguments = case parseHostControllerArguments arguments of
    Left _ -> empty
    Right parsed -> pure (RunNative (NativeRpcBirthController parsed))
  -- The argv validator reports codec errors. All nine options stay in the
  -- initial applicative so normal help includes the complete closed envelope.
  field (flag, placeholder, detail) =
    (\raw -> ["--" ++ flag, raw])
      <$> strOption (long flag <> metavar placeholder <> help detail)

internalKindFamilyControllerLeaf :: CommandSpec
internalKindFamilyControllerLeaf =
  leaf
    "internal-kind-family-controller"
    "Run the pinned kind operation-family controller"
    "Internal controller requiring pinned inputs and an observed operation parent. Arguments do not grant lifecycle admission."
    [ requiredOption flag Nothing placeholder detail
    | (flag, placeholder, detail) <-
        internalRpcBirthControllerPrefix ++ [internalRpcBirthControllerFinish]
    ]
    [ example
        [ "internal-kind-family-controller"
        , "--config"
        , "/run/prodbox/controller/settings.dhall"
        , "--request"
        , "/run/prodbox/controller/request.json"
        , "--input-fingerprint"
        , replicate 64 'a'
        , "--operation-key"
        , replicate 64 'b'
        , "--outer-ns"
        , "50000000000"
        , "--work-ns"
        , "40000000000"
        , "--hard-ns"
        , "42000000000"
        , "--stop-ns"
        , "45000000000"
        , "--finish-ns"
        , "47000000000"
        ]
        "Closed envelope supplied by the operation publisher"
    ]

internalKindFamilyControllerParser :: Parser CommandRequest
internalKindFamilyControllerParser =
  BindP
    (concat <$> traverse field (internalRpcBirthControllerPrefix ++ [internalRpcBirthControllerFinish]))
    parse
 where
  parse arguments =
    either
      (const empty)
      (pure . RunInternalKindFamilyController)
      (parseHostControllerArguments arguments)
  field (flag, placeholder, detail) =
    (\raw -> ["--" ++ flag, raw]) <$> strOption (long flag <> metavar placeholder <> help detail)

commandsTreeParser :: Parser CommandRequest
commandsTreeParser =
  flag'
    (ShowCommands CommandsTree)
    ( long "tree"
        <> help "Render the command registry as a tree"
    )

commandsJsonParser :: Parser CommandRequest
commandsJsonParser =
  flag'
    (ShowCommands CommandsJson)
    ( long "json"
        <> help "Render the command registry as JSON"
    )

coverageFlagsParser :: Parser CoverageFlags
coverageFlagsParser =
  CoverageFlags
    <$> switch
      ( long "coverage"
          <> help "Enable coverage reporting for the selected test scope"
      )
    <*> optional
      ( option
          auto
          ( long "cov-fail-under"
              <> metavar "INTEGER"
              <> help "Require a minimum coverage percentage"
          )
      )

-- | Sprint 1.73: @config generate@ fits the observed host by default; @--portable@
-- opts out to the Haskell-default capacity for host-agnostic generation.
hostFitModeParser :: Parser HostFitMode
hostFitModeParser =
  toMode
    <$> switch
      ( long "portable"
          <> help
            "Emit the portable Haskell-default host_capacity instead of fitting the observed host"
      )
 where
  toMode isPortable = if isPortable then PortableDefault else FitObservedHost

planOptionsParser :: Parser PlanOptions
planOptionsParser =
  PlanOptions
    <$> switch
      ( long "dry-run"
          <> help "Render the plan without mutating state"
      )
    <*> optional
      ( strOption
          ( long "plan-file"
              <> metavar "PATH"
              <> help "Write the rendered plan to a file"
          )
      )

configSetupPlanOptionsParser :: Parser PlanOptions
configSetupPlanOptionsParser =
  PlanOptions
    <$> switch
      ( long "dry-run"
          <> help "Render the binary-sibling setup plan; unavailable with --config"
      )
    <*> optional
      ( strOption
          ( long "plan-file"
              <> metavar "PATH"
              <> help "Write the binary-sibling setup plan; unavailable with --config"
          )
      )

registryHostPortHelp :: String
registryHostPortHelp = "Reserve a separate loopback registry port (1–65535) for the selected --config"

parseRegistryHostPort :: String -> Either String Natural
parseRegistryHostPort raw = case reads raw of
  [(port, "")] | port >= 1 && port <= 65535 -> Right port
  _ -> Left "--registry-host-port must be an integer between 1 and 65535"

adminActionRunParser :: Parser AdminActionCommand
adminActionRunParser =
  AdminActionRun
    <$> ( AdminActionRunnerOptions
            <$> option
              (eitherReader parseAdminAction)
              ( long "action"
                  <> metavar "ACTION"
                  <> help "Closed Admin Action permit family"
              )
            <*> strOption
              (long "operation-id" <> metavar "ID" <> help "Authority operation identifier")
            <*> option
              positiveNaturalReader
              (long "deadline-micros" <> metavar "MICROS" <> help "Absolute Authority deadline")
            <*> strOption
              (long "pod-name-file" <> metavar "PATH" <> help "Downward-API Pod name file")
            <*> strOption
              (long "pod-uid-file" <> metavar "PATH" <> help "Downward-API Pod UID file")
            <*> strOption
              ( long "service-account-token-file"
                  <> metavar "PATH"
                  <> help "Projected one-shot ServiceAccount token file"
              )
        )
    <*> planOptionsParser
 where
  parseAdminAction raw = case raw of
    "destroy-aws-ses" -> Right DestroyAwsSes
    "migrate-legacy-backend" -> Right MigrateLegacyBackend
    "reconcile-quota" -> Right ReconcileQuota
    _ ->
      Left
        "--action must be exactly one of: destroy-aws-ses, migrate-legacy-backend, reconcile-quota"

credentialProvisionerRunParser :: Parser CredentialProvisionerCommand
credentialProvisionerRunParser =
  BindP
    (option (eitherReader parseIngressSchema) schemaOption)
    parserForSchema
 where
  parserForSchema schema = case schema of
    CredentialProvisionerExternalAcmeEab -> externalMaterialParser
    CredentialProvisionerAwsAdmin -> awsAdminParser
  externalMaterialParser =
    CredentialProvisionerExternalAcmeEabRun
      <$> ( ExternalMaterialWorkerOptions
              <$> option
                validatedPermitIdReader
                (long "permit-id" <> metavar "ID" <> help "Authority permit identifier")
              <*> option
                validatedRequestDigestReader
                (long "request-digest" <> metavar "SHA256" <> help "Authority request digest")
              <*> option
                positiveNaturalReader
                (long "deadline-micros" <> metavar "MICROS" <> help "Absolute Authority deadline")
              <*> strOption
                (long "pod-uid-file" <> metavar "PATH" <> help "Downward-API Pod UID file")
              <*> strOption
                ( long "service-account-token-file"
                    <> metavar "PATH"
                    <> help "Projected one-shot ServiceAccount token file"
                )
          )
      <*> planOptionsParser

  awsAdminParser =
    CredentialProvisionerAwsAdminRun
      <$> ( AwsAdminWorkerOptions
              <$> option
                awsAdminWorkerModeReader
                ( long "mode"
                    <> metavar "MODE"
                    <> help "Closed AWS-admin execution mode"
                )
              <*> option
                validatedOperationIdReader
                (long "operation-id" <> metavar "ID" <> help "Authority operation identifier")
              <*> option
                validatedPermitIdReader
                (long "permit-id" <> metavar "ID" <> help "Authority permit identifier")
              <*> option
                validatedRequestDigestReader
                (long "request-digest" <> metavar "SHA256" <> help "Authority request digest")
              <*> option
                positiveNaturalReader
                (long "deadline-micros" <> metavar "MICROS" <> help "Absolute Authority deadline")
              <*> ( targetWorkerImageDigestText
                      <$> option
                        targetWorkerImageDigestReader
                        (long "image-digest" <> metavar "SHA256" <> help "Signed immutable worker image digest")
                  )
              <*> strOption
                ( long "target-worker-image-repository"
                    <> metavar "REPOSITORY"
                    <> help "Immutable Target worker image repository"
                )
              <*> option
                authorityScopeReader
                (long "authority-scope" <> metavar "SCOPE" <> help "Signed Authority scope")
              <*> option
                lifecycleAuthorityEndpointReader
                (long "authority-endpoint" <> metavar "URL" <> help "Signed Lifecycle Authority base URL")
              <*> strOption
                (long "pod-name-file" <> metavar "PATH" <> help "Downward-API Pod name file")
              <*> strOption
                (long "pod-uid-file" <> metavar "PATH" <> help "Downward-API Pod UID file")
              <*> strOption
                ( long "service-account-token-file"
                    <> metavar "PATH"
                    <> help "Projected one-shot ServiceAccount token file"
                )
          )
      <*> planOptionsParser

  schemaOption =
    long "ingress-schema"
      <> metavar "SCHEMA"
      <> help "Closed one-shot ingress schema (aws-admin or external-acme-eab)"

  parseIngressSchema raw = case raw of
    "aws-admin" -> Right CredentialProvisionerAwsAdmin
    "external-acme-eab" -> Right CredentialProvisionerExternalAcmeEab
    _ -> Left "--ingress-schema must be exactly one of: aws-admin, external-acme-eab"

targetSecretWorkerParser :: Parser CredentialProvisionerCommand
targetSecretWorkerParser =
  CredentialProvisionerTargetWorker
    <$> ( TargetSecretWorkerOptions
            <$> option
              targetSecretIdReader
              (long "target" <> metavar "TARGET" <> help "Exact registered Target identity")
            <*> option
              targetAgentIdentityReader
              ( long "target-agent-identity"
                  <> metavar "AGENT"
                  <> help "Exact registered destination Target Agent identity"
              )
            <*> option
              targetWorkerSchemaReader
              (long "material-schema" <> metavar "SCHEMA" <> help "Closed Target worker material schema")
            <*> option
              targetWorkerImageDigestReader
              (long "image-digest" <> metavar "SHA256" <> help "Attested immutable worker image digest")
            <*> option
              targetValueDigestReader
              (long "request-digest" <> metavar "SHA256" <> help "Exact worker request digest")
            <*> ( authorityTimeFromMicros
                    <$> option
                      positiveNaturalReader
                      (long "deadline-micros" <> metavar "MICROS" <> help "Absolute Authority deadline")
                )
            <*> strOption
              (long "pod-uid-file" <> metavar "PATH" <> help "Downward-API Pod UID file")
            <*> strOption
              (long "pod-name-file" <> metavar "PATH" <> help "Downward-API Pod name file")
            <*> strOption
              ( long "service-account-token-file"
                  <> metavar "PATH"
                  <> help "Projected one-shot ServiceAccount token file"
              )
        )
    <*> planOptionsParser

targetSecretIdReader :: ReadM TargetSecretId
targetSecretIdReader = eitherReader readTargetSecretId
 where
  readTargetSecretId raw =
    case find ((== Text.pack raw) . targetSecretIdToken) allTargetSecretIds of
      Nothing -> Left "--target is not in the compiled Target registry"
      Just target -> Right target

targetAgentIdentityReader :: ReadM TargetAgentIdentity
targetAgentIdentityReader = eitherReader readTargetAgentIdentity
 where
  readTargetAgentIdentity raw = case mkTargetAgentIdentity (Text.pack raw) of
    Left detail -> Left (Text.unpack detail)
    Right identity -> Right identity

targetWorkerSchemaReader :: ReadM TargetWorkerIngressSchema
targetWorkerSchemaReader =
  eitherReader
    (either (Left . Text.unpack) Right . parseTargetWorkerIngressSchema . Text.pack)

targetWorkerImageDigestReader :: ReadM TargetWorkerImageDigest
targetWorkerImageDigestReader = eitherReader $ \raw ->
  either (Left . Text.unpack) Right (mkTargetWorkerImageDigest (Text.pack raw))

targetValueDigestReader :: ReadM TargetValueDigest
targetValueDigestReader = eitherReader $ \raw ->
  either
    (const (Left "value must be a valid lowercase SHA-256 digest"))
    Right
    (mkTargetValueDigest (Text.pack raw))

validatedPermitIdReader :: ReadM Text.Text
validatedPermitIdReader = eitherReader readValidatedPermitId
 where
  readValidatedPermitId raw = case mkOperatorMaterialPermitId (Text.pack raw) of
    Left _ -> Left "--permit-id is invalid"
    Right _ -> Right (Text.pack raw)

validatedOperationIdReader :: ReadM Text.Text
validatedOperationIdReader = eitherReader readValidatedOperationId
 where
  readValidatedOperationId raw = case mkOperatorMaterialOperationId (Text.pack raw) of
    Left _ -> Left "--operation-id is invalid"
    Right _ -> Right (Text.pack raw)

awsAdminWorkerModeReader :: ReadM AwsAdminWorkerMode
awsAdminWorkerModeReader = eitherReader readAwsAdminWorkerMode
 where
  readAwsAdminWorkerMode raw = case raw of
    "normal" -> Right AwsAdminNormalMode
    "genesis-backup" -> Right AwsAdminGenesisBackupMode
    "backup-repair" -> Right AwsAdminBackupRepairMode
    "backup-retirement" -> Right AwsAdminBackupRetirementMode
    "phase-04-interrupt-before-target" -> Right AwsAdminInterruptBeforeTargetTestMode
    _ ->
      Left
        "--mode must be exactly one of: normal, genesis-backup, backup-repair, backup-retirement, phase-04-interrupt-before-target"

authorityScopeReader :: ReadM Text.Text
authorityScopeReader = eitherReader readAuthorityScope
 where
  readAuthorityScope raw = case mkAuthorityScope (Text.pack raw) of
    Left _ -> Left "--authority-scope is invalid"
    Right scope -> Right (authorityScopeText scope)

lifecycleAuthorityEndpointReader :: ReadM Text.Text
lifecycleAuthorityEndpointReader = eitherReader readLifecycleAuthorityEndpoint
 where
  readLifecycleAuthorityEndpoint raw = case mkLifecycleAuthorityEndpoint (Text.pack raw) of
    Left _ -> Left "--authority-endpoint is invalid"
    Right endpoint -> Right (controlPlaneEndpointText endpoint)

validatedRequestDigestReader :: ReadM Text.Text
validatedRequestDigestReader = sha256OptionReader "--request-digest"

sha256OptionReader :: String -> ReadM Text.Text
sha256OptionReader optionName = eitherReader readValidatedDigest
 where
  readValidatedDigest raw = case mkTargetValueDigest (Text.pack raw) of
    Left _ -> Left (optionName ++ " must be a valid lowercase SHA-256 digest")
    Right _ -> Right (Text.pack raw)

parseStorageQuota :: String -> Either String Natural
parseStorageQuota raw = case reads raw of
  [(desired, "")] | desired >= 1 && desired <= 1000000 -> Right desired
  _ -> Left "--desired must be an integer between 1 and 1000000 buckets"

positiveNaturalReader :: ReadM Natural
positiveNaturalReader = eitherReader readPositiveNatural
 where
  readPositiveNatural raw = case reads raw of
    [(parsed, "")]
      | parsed > 0 -> Right parsed
    _ ->
      Left "--deadline-micros must be a positive integer"

federationRegisterOptionsParser :: Parser FederationRegisterOptions
federationRegisterOptionsParser =
  FederationRegisterOptions
    <$> planOptionsParser
    <*> optional
      ( strOption
          ( long "child-vault-address"
              <> metavar "URL"
              <> help "Host-reachable Vault API address for the child cluster"
          )
      )
    <*> optional
      ( strOption
          ( long "child-kubeconfig"
              <> metavar "PATH"
              <> help "Kubeconfig for applying the child transit-seal token Secret"
          )
      )
    <*> many
      ( option
          keyValueReader
          ( long "child-endpoint"
              <> metavar "NAME=URL"
              <> help "Child endpoint inventory entry to custody in the parent Vault; repeatable"
          )
      )
    <*> optional
      ( strOption
          ( long "child-kubeconfig-reference"
              <> metavar "REF"
              <> help "Parent-custodied kubeconfig reference for the child cluster"
          )
      )
    <*> optional
      ( strOption
          ( long "child-account-id"
              <> metavar "ACCOUNT_ID"
              <> help "Parent-custodied cloud/account identifier for the child cluster"
          )
      )
    <*> many
      ( option
          keyValueReader
          ( long "child-pulumi-stack"
              <> metavar "NAME=REF"
              <> help "Child Pulumi stack reference to custody in the parent Vault; repeatable"
          )
      )

keyValueReader :: ReadM (String, String)
keyValueReader = eitherReader parseKeyValue

parseKeyValue :: String -> Either String (String, String)
parseKeyValue raw =
  case break (== '=') raw of
    ("", _) -> Left "expected NAME=VALUE with a non-empty NAME"
    (_, "") -> Left "expected NAME=VALUE"
    (name, _ : rawValue)
      | null rawValue -> Left "expected NAME=VALUE with a non-empty VALUE"
      | otherwise -> Right (name, rawValue)

-- | @--with-edge@ for @rke2 reconcile@: also reconcile the AWS-gated public
-- edge (Route 53 DNS + ZeroSSL TLS). Bare reconcile is local-only and needs
-- no operational @aws.*@.
withPublicEdgeSwitch :: Parser Bool
withPublicEdgeSwitch =
  switch
    ( long "with-edge"
        <> help
          "Also reconcile the AWS-gated public edge (Route 53 DNS + ZeroSSL TLS); requires operational aws.*"
    )

outputOptionsParser :: Parser OutputOptions
outputOptionsParser =
  OutputOptions
    <$> option
      outputFormatReader
      ( long "format"
          <> metavar "plain|table|json"
          <> value OutputPlain
          <> help "Output format"
      )
    <*> ( noColorParser
            <|> option
              colorModeReader
              ( long "color"
                  <> metavar "auto|always|never"
                  <> value ColorAuto
                  <> help "Color mode"
              )
        )
 where
  noColorParser = flag' ColorNever (long "no-color" <> help "Disable color output")

outputFormatReader :: ReadM OutputFormat
outputFormatReader = eitherReader parseOutputFormat

colorModeReader :: ReadM ColorMode
colorModeReader = eitherReader parseColorMode

parseOutputFormat :: String -> Either String OutputFormat
parseOutputFormat valueText =
  case valueText of
    "plain" -> Right OutputPlain
    "table" -> Right OutputTable
    "json" -> Right OutputJson
    _ -> Left "--format must be one of: plain, table, json"

parseColorMode :: String -> Either String ColorMode
parseColorMode valueText =
  case valueText of
    "auto" -> Right ColorAuto
    "always" -> Right ColorAlways
    "never" -> Right ColorNever
    _ -> Left "--color must be one of: auto, always, never"

withCoverage :: TestScope -> Parser CommandRequest
withCoverage scope =
  (\coverage substrate -> RunNative (NativeTest (TestCommand scope coverage substrate False)))
    <$> coverageFlagsParser
    <*> substrateOptionParser

testInitParser :: Parser CommandRequest
testInitParser =
  RunNative
    . NativeTest
    . (\force -> TestCommand (TestInit force) (CoverageFlags False Nothing) defaultSubstrate False)
    <$> switch
      ( long "force"
          <> help "Overwrite an existing executable-sibling prodbox.test.dhall"
      )

testRunParser :: Parser CommandRequest
testRunParser =
  ( \suiteName coverage substrate socket ->
      let scope = maybe (TestRun suiteName) (TestRunAtRuntimeSocket suiteName) socket
       in RunNative (NativeTest (TestCommand scope coverage substrate False))
  )
    <$> strArgument (metavar "SUITE")
    <*> coverageFlagsParser
    <*> substrateOptionParser
    <*> optional
      ( strOption
          ( long "runtime-socket"
              <> metavar "PATH"
              <> help "Select a Docker Unix socket for a fresh Phase 1 run"
          )
      )

gatewayPodsTestParser :: Parser CommandRequest
gatewayPodsTestParser =
  ( \coverage substrate recordProfile ->
      RunNative
        ( NativeTest
            (TestCommand (TestIntegration IntegrationGatewayPods) coverage substrate recordProfile)
        )
  )
    <$> coverageFlagsParser
    <*> substrateOptionParser
    <*> switch
      ( long "record-profile"
          <> help "After a healthy gateway-pods validation, record a 30-minute measured capacity profile"
      )

substrateOptionParser :: Parser Substrate
substrateOptionParser =
  option
    (eitherReader parseSubstrate)
    ( long "substrate"
        <> metavar "SUBSTRATE"
        <> value defaultSubstrate
        <> help "Target substrate (home-local, aws); default home-local"
    )

-- | --port for the @host firewall gateway-restrict@ subcommand. Defaults
-- to the gateway chart's NodePort. The default value is intentionally
-- pinned here rather than read from chart values so the host-side firewall
-- installer remains a pure CLI surface.
gatewayNodePortParser :: Parser Int
gatewayNodePortParser =
  option
    auto
    ( long "port"
        <> metavar "PORT"
        <> value 30443
        <> help "Gateway-service NodePort to restrict to 127.0.0.1 (default: 30443)"
    )

daemonLaunchOptionsParser :: Parser DaemonLaunchOptions
daemonLaunchOptionsParser =
  DaemonLaunchOptions
    <$> optional
      ( strOption
          ( long "config"
              <> metavar "PATH"
              <> help "Gateway config path"
          )
      )
    <*> planOptionsParser

brokerLaunchOptionsParser :: Parser BrokerLaunchOptions
brokerLaunchOptionsParser =
  BrokerLaunchOptions
    <$> strOption
      ( long "config"
          <> metavar "PATH"
          <> help "Mounted Bootstrap Broker Dhall config path"
      )
    <*> planOptionsParser

controlPlaneLaunchOptionsParser :: Parser ControlPlaneLaunchOptions
controlPlaneLaunchOptionsParser =
  ControlPlaneLaunchOptions
    <$> strOption
      ( long "config"
          <> metavar "PATH"
          <> help "Mounted role-specific Dhall config path"
      )
    <*> planOptionsParser

daemonStatusOptionsParser :: Parser DaemonStatusOptions
daemonStatusOptionsParser =
  fmap
    DaemonStatusOptions
    ( optional
        ( strOption
            ( long "config"
                <> metavar "PATH"
                <> help "Gateway config path"
            )
        )
    )

workloadOptionsParser :: Parser WorkloadOptions
workloadOptionsParser =
  WorkloadOptions
    <$> optional
      ( strOption
          ( long "config"
              <> metavar "PATH"
              <> help "Workload Dhall config path (e.g. /etc/workload/config.dhall)"
          )
      )

writeSwitchParser :: Parser Bool
writeSwitchParser =
  switch
    ( long "write"
        <> help "Rewrite the target surface instead of only checking for drift"
    )

-- | Sprint 7.22: build the @aws stack \<stack> prune-corrupt-checkpoint@
-- request for a per-run stack. The 'Bool' is the @--yes@ confirmation.
prunePerRunCheckpointCommand :: PerRunPruneTarget -> Bool -> CommandRequest
prunePerRunCheckpointCommand target confirmed =
  RunNative (NativeAwsStack (PulumiPruneCorruptCheckpoint target confirmed))

adoptLegacyPlanCommand :: AdoptableLegacyStack -> CommandRequest
adoptLegacyPlanCommand stack =
  RunNative (NativeAwsStack (PulumiAdoptLegacyPlan stack))

-- | The digest is a required argument rather than an option: an adoption with
-- no confirmed digest is read-only discovery authorizing a durable ownership
-- record, which is the one thing the protocol exists to prevent.
adoptLegacyApplyParser :: AdoptableLegacyStack -> Parser CommandRequest
adoptLegacyApplyParser stack =
  ( \digest confirmed ->
      RunNative (NativeAwsStack (PulumiAdoptLegacyApply stack digest confirmed))
  )
    <$> strOption
      ( long "plan-digest"
          <> metavar "DIGEST"
          <> help "The exact candidate-plan digest printed by `adopt-legacy plan`"
      )
    <*> yesSwitchParser adoptLegacyConfirmationHelp

adoptLegacyConfirmationHelp :: String
adoptLegacyConfirmationHelp =
  "Confirm committing a durable ownership record for the observed candidates"

-- | Sprint 1.85: the help text for @--yes@ on the four
-- @aws stack \<stack\> destroy@ verbs.
--
-- "Skip confirmation prompts" described the opposite relationship. These
-- commands are non-interactive by design (see @CLAUDE.md@), so there is no
-- prompt to skip — and since Sprint 4.77 the flag *is* the confirmation:
-- omitting it refuses. The text now says what the flag does, which is the half
-- of that sprint it left open.
destroyConfirmationHelp :: String
destroyConfirmationHelp =
  "Confirm the destroy (required; this command is non-interactive and has no prompt)"

yesSwitchParser :: String -> Parser Bool
yesSwitchParser helpText =
  switch
    ( long "yes"
        <> short 'y'
        <> help helpText
    )

-- | Sprint 4.11: parser for the @prodbox cluster delete@ flag matrix.
-- @--yes@ is independent; @--cascade@ opts into the full teardown (K8s
-- drain + per-run Pulumi destroys + postflight tag sweep + uninstall).
-- The default (no @--cascade@) is a pure local cluster uninstall that
-- never touches the per-run AWS Pulumi backend.
rke2DeleteFlagsParser :: Parser Rke2DeleteFlags
rke2DeleteFlagsParser =
  Rke2DeleteFlags
    <$> yesSwitchParser "Confirm full local cluster deletion"
    <*> switch
      ( long "cascade"
          <> help
            ( "Orchestrate the full teardown — K8s drain, per-run "
                ++ "Pulumi destroys, cluster uninstall, postflight tag "
                ++ "sweep — as one atomic operator action. Every phase runs "
                ++ "even when an earlier one fails, and the run reports "
                ++ "success only if each phase could confirm its own outcome. "
                ++ "With no RKE2 install present the cascade reaches no phase "
                ++ "and exits non-zero unless it queried AWS read-only on this "
                ++ "invocation (it may ask for a temporary admin credential) and "
                ++ "every condition of the no-install conjunction held: local "
                ++ "absence is not per-run AWS absence. Without --cascade, "
                ++ "`cluster delete` is a pure local uninstall and leaves "
                ++ "per-run AWS stacks untouched."
            )
      )

-- | Sprint 4.11: build an 'Rke2Delete' request from parsed flags.
rke2DeleteParser :: Rke2DeleteFlags -> PlanOptions -> CommandRequest
rke2DeleteParser flags planOptions =
  RunNative (NativeCluster (Rke2Delete flags planOptions))

defaultNamespaces :: [String] -> [String]
defaultNamespaces namespaces =
  case namespaces of
    [] -> defaultInfrastructureNamespaces
    _ -> namespaces

parseAuditStack :: String -> Either String AwsAuditStack
parseAuditStack raw = case raw of
  "eks" -> Right AwsAuditEks
  "test" -> Right AwsAuditTest
  _ -> Left "--stack must be one of: eks, test"

manyStringsOption :: String -> Char -> String -> Parser [String]
manyStringsOption longName shortName helpText =
  many
    ( strOption
        ( long longName
            <> short shortName
            <> metavar "VALUE"
            <> help helpText
        )
    )

flagOption :: String -> Maybe Char -> Maybe String -> String -> OptionSpec
flagOption longName' shortName' metavar' helpText =
  OptionSpec
    { longName = longName'
    , shortName = shortName'
    , optionMetavar = metavar'
    , description = helpText
    , required = False
    }

requiredOption :: String -> Maybe Char -> String -> String -> OptionSpec
requiredOption longName' shortName' metavar' helpText =
  OptionSpec
    { longName = longName'
    , shortName = shortName'
    , optionMetavar = Just metavar'
    , description = helpText
    , required = True
    }

optionalOption :: String -> Maybe Char -> String -> String -> OptionSpec
optionalOption longName' shortName' metavar' helpText =
  OptionSpec
    { longName = longName'
    , shortName = shortName'
    , optionMetavar = Just metavar'
    , description = helpText
    , required = False
    }

-- | A required, single-valued positional argument.
argument :: String -> String -> String -> ArgumentSpec
argument argName metavarText helpText =
  ArgumentSpec
    { argumentName = argName
    , argumentMetavar = metavarText
    , argumentDescription = helpText
    , argumentOptional = False
    , argumentRepeatable = False
    }

-- | A required, repeatable positional argument (e.g. @help
-- \<COMMAND_PATH...\>@).
repeatableArgument :: String -> String -> String -> ArgumentSpec
repeatableArgument argName metavarText helpText =
  (argument argName metavarText helpText) {argumentRepeatable = True}

example :: [String] -> String -> Example
example = Example

leaf :: String -> String -> String -> [OptionSpec] -> [Example] -> CommandSpec
leaf nodeName nodeSummary nodeDescription = leafWithArgs nodeName nodeSummary nodeDescription []

-- | Like 'leaf' but with a typed positional-argument list. The
-- positionals are documentation source only (the parser keeps its own
-- 'optparse-applicative' bindings); the generated command-surface matrix
-- renders them in its "Arguments" column.
leafWithArgs
  :: String -> String -> String -> [ArgumentSpec] -> [OptionSpec] -> [Example] -> CommandSpec
leafWithArgs nodeName nodeSummary nodeDescription nodeArguments nodeOptions nodeExamples =
  CommandSpec
    { name = nodeName
    , summary = nodeSummary
    , description = nodeDescription
    , children = []
    , arguments = nodeArguments
    , options = nodeOptions
    , examples = nodeExamples
    }

group :: String -> String -> String -> [CommandSpec] -> [OptionSpec] -> [Example] -> CommandSpec
group nodeName nodeSummary nodeDescription nodeChildren nodeOptions nodeExamples =
  CommandSpec
    { name = nodeName
    , summary = nodeSummary
    , description = nodeDescription
    , children = nodeChildren
    , arguments = []
    , options = nodeOptions
    , examples = nodeExamples
    }

controlGroup :: CommandSpec
controlGroup =
  group
    "control"
    "Local control environment"
    "Inspect and prepare the selected local control environment."
    [ leaf
        "status"
        "Inspect local control observations"
        "Observe the selected root, generation record, and Docker node inventory without mutation."
        []
        [example ["control", "status"] "Inspect local control observations."]
    , leaf
        "plan"
        "Render the selected kind configuration"
        "Render candidate kind configuration without creating or inspecting resources."
        []
        [example ["control", "plan"] "Review the candidate kind configuration."]
    , leaf
        "reconcile"
        "Create a new test environment's kind prerequisites and node attempt"
        "Test identities only. Load the retained node archive, create the kind network and node volume, record the node proposal, then run one bounded managed kind node attempt. Always ends Incomplete today: cluster initialization, kubeconfig, readiness and removal are not delivered, and created resources are retained."
        []
        [example ["control", "reconcile"] "Attempt the retained test environment."]
    , leaf
        "services"
        "Deploy the pinned MinIO and Vault into a created test environment"
        "Test identities only, after `control reconcile` has produced a running node. Prove the pinned management policy is enforced by real sockets before any secret exists, create the MinIO bootstrap credential, import the pinned local MinIO and Vault archives into the node, apply the services with a pull policy of Never and read both back directly. Vault is left uninitialized."
        []
        [example ["control", "services"] "Deploy MinIO and Vault into the retained test environment."]
    , leaf
        "unlock"
        "Initialize or self-unseal the test environment's Vault and prove a secret round trip"
        "Test identities only, after `control services`. Initialize Vault once with one key share and keep the unlock bundle as an object in this environment's MinIO (the test-only self-unseal policy), or unseal an initialized Vault from that object, then write and read back a fresh marker through an authenticated request. A protected production identity is refused before any unlock material is read. An initialized Vault with no unlock object, or an object naming another environment or root generation, is reported as a recovery condition and never re-initialized. Secrets are not printed."
        []
        [example ["control", "unlock"] "Initialize or self-unseal the retained test Vault."]
    , leaf
        "protected-unlock"
        "Unseal the test environment's Vault with an operator-supplied key"
        "Test identities only. Read Vault's state first; only for an initialized, sealed Vault ask for the unseal key at a hidden prompt (or one line of standard input) and send it to Vault. This path never reads the environment's MinIO or unlock object, so it works while MinIO is down. Absent or empty input is reported as needing input and changes nothing; a wrong key is refused. The key is never printed."
        []
        [example ["control", "protected-unlock"] "Unseal the retained test Vault with the operator's key."]
    , leaf
        "vault-status"
        "Read Vault's state through the Bootstrap Broker's authenticated route"
        "Test identities only, after `control services`. Mint a custom-audience TokenRequest for the Broker's secret-free client ServiceAccount, open the bracketed loopback port-forward to the Broker, prove it answers and make the closed read-only Vault status request. The cluster is the environment's installed credential, never ambient. The answer carries no secret."
        []
        [example ["control", "vault-status"] "Ask the Broker for Vault's state."]
    , leaf
        "broker-init"
        "Initialize Vault through the Bootstrap Broker with an operator password"
        "Test identities only, after `control services`. Read the operator password at a hidden prompt (or one line of standard input), then drive the Broker's closed initialization sequence: the Broker launches its one-shot secret workers, the password reaches only a worker's standard input, and the unlock bundle it produces is protected by that password. Absent input is reported as needing input and changes nothing. Nothing secret is printed and no secrets fixture is read."
        []
        [example ["control", "broker-init"] "Initialize the retained test Vault through the Broker."]
    , leaf
        "broker-unseal"
        "Unseal Vault through the Bootstrap Broker with the operator password"
        "Test identities only. Read the operator password at a hidden prompt (or one line of standard input) and drive the Broker's closed unseal sequence for an initialized, sealed Vault. A wrong password is refused by the worker and leaves Vault sealed."
        []
        [example ["control", "broker-unseal"] "Unseal the retained test Vault through the Broker."]
    , leaf
        "broker-baseline"
        "Reconcile Vault's baseline through the Bootstrap Broker with the operator password"
        "Test identities only, after `control broker-init` and an unsealed Vault. Read the operator password at a hidden prompt (or one line of standard input) and drive the Broker's closed baseline-reconcile sequence: its one-shot worker completes the generated root under the password and the Broker configures Vault's authentication and policy baseline (including the Kubernetes auth roles). Absent input changes nothing and nothing secret is printed."
        []
        [example ["control", "broker-baseline"] "Apply Vault's baseline through the Broker."]
    , leaf
        "lifecycle-status"
        "Read the local operation journal and report its admission verdict"
        "Read-only. Observes the retained root's operation journal directly and reports never-admitted, admitted-settled, admitted-pending or recovery-required. An unreadable journal or missing existing history is never reported as absent or fresh, and the command changes nothing."
        []
        [example ["control", "lifecycle-status"] "Report the admission verdict for this environment."]
    , leaf
        "authority-deploy"
        "Deploy the Lifecycle Authority runtime into the test environment"
        "Test identities only, after `control services`. Renders the Authority's role configuration with the repository's generator, points it at the management Vault, applies its namespace, ServiceAccount, ConfigMap, Deployment and Service from the locally imported runtime image (no registry), and reports readiness read from the Pod. On failure it reports the container log's tail; nothing is repaired by hand."
        []
        [example ["control", "authority-deploy"] "Deploy the Authority runtime."]
    , leaf
        "target-agent-deploy"
        "Deploy the Target Secret Agent runtime into the test environment"
        "Test identities only, after `control services`. Renders the agent's role configuration with the repository's generator, points it at the management Vault, applies its namespace, ServiceAccounts, ConfigMap, Deployment, Service and worker roles from the locally imported runtime image (no registry), and reports readiness read from the Pod. The agent registers the Vault Target that receives generated credentials. On failure it reports the container log's tail; nothing is repaired by hand."
        []
        [example ["control", "target-agent-deploy"] "Deploy the Target Secret Agent runtime."]
    , leaf
        "authority-backup-deploy"
        "Deploy the Authority Backup adapter runtime into the test environment"
        "Test identities only, after `control services`, with a safe test-secrets.dhall fixture. Takes the backup bucket and region from the fixture's backend coordinates, renders the adapter's role configuration with the repository's generator, points it at the management Vault, applies its namespace, ServiceAccount, ConfigMap, Deployment, Service and recovery-observer role from the locally imported runtime image (no registry), and reports readiness read from the Pod. The adapter is member zero of the first-reconcile plan. On failure it reports the container log's tail; nothing is repaired by hand."
        []
        [example ["control", "authority-backup-deploy"] "Deploy the Authority Backup adapter runtime."]
    , leaf
        "backup"
        "Back up the test environment's Vault and MinIO data inside its retained root"
        "Test identities only. Stop the Vault and MinIO Pods, copy both data directories into backups/<name> with a manifest naming the scope, root generation and a digest of the file list, and start the Pods again. The backup holds sealed Vault data and MinIO objects and stays inside the retained root with private permissions."
        []
        [example ["control", "backup"] "Take a consistent local backup of the bootstrap services' data."]
    , leafWithArgs
        "restore"
        "Restore a backup of the test environment's Vault and MinIO data"
        "Requires --yes. Verify the backup's manifest against this scope, root generation and its files, stop the Pods, move the current data aside (nothing is deleted), copy the backup into place and start the Pods. Vault comes up sealed and is unsealed as usual."
        [argument "backup" "BACKUP" "The backup name printed by `control backup`."]
        [flagOption "yes" Nothing Nothing "Confirm the replacement"]
        [ example
            ["control", "restore", "backup-0123456789ab", "--yes"]
            "Replace the service data with that backup."
        ]
    , leaf
        "delete"
        "Remove a new test environment's recorded kind resources"
        "Requires --yes. Test identities with an exactly matching recorded operation only: remove the recorded node, node volume and kind network in that order, each with its own attempt and result record, stopping at the first step that is not completely recorded. Host data, the retained root, artifacts and records remain."
        [flagOption "yes" Nothing Nothing "Confirm removal"]
        [example ["control", "delete", "--yes"] "Remove the recorded test resources."]
    , leafWithArgs
        "import-artifact"
        "Import a declared bootstrap artifact"
        "Verify and retain the selected kind tool or node archive from an absolute local source."
        [ argument "role" "ROLE" "Either kind-tool or node-archive."
        , argument "source" "SOURCE" "Absolute path to the local artifact."
        ]
        []
        [ example
            ["control", "import-artifact", "kind-tool", "/path/to/kind"]
            "Retain the declared kind executable."
        ]
    , leafWithArgs
        "discard-artifact-staging"
        "Discard the selected artifact staging file"
        "Remove only the selected declaration's incomplete artifact staging; retained artifacts are preserved."
        [argument "role" "ROLE" "Either kind-tool or node-archive."]
        []
        [ example ["control", "discard-artifact-staging", "kind-tool"] "Discard incomplete kind-tool staging."
        ]
    , leaf
        "inspect-node-archive"
        "Inspect the retained OCI node archive"
        "Read and verify the configured node image manifest and platform blobs without loading it."
        []
        [example ["control", "inspect-node-archive"] "Inspect the retained node archive."]
    , leafWithArgs
        "inspect-image-attempt"
        "Inspect a retained image attempt"
        "Rebuild the retained image stage and observe an exact image ID and local attempt marker without submitting or retrying an image load. Staging can consume several GiB of temporary space under the selected root."
        [argument "operation" "OPERATION" "Exact retained operation identifier."]
        []
        [ example
            ["control", "inspect-image-attempt", "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"]
            "Inspect an existing image attempt."
        ]
    ]
    []
    []

configGroup :: CommandSpec
configGroup =
  group
    "config"
    "Configuration management"
    "Configuration commands for the binary-sibling document or an explicitly selected path."
    [ leaf
        "setup"
        "Interactively author config"
        "Write or refresh the binary-sibling configuration; with --config, create a new bootstrap-only document."
        [ flagOption
            "dry-run"
            Nothing
            Nothing
            "Render the binary-sibling setup plan without mutating state; unavailable with --config"
        , optionalOption
            "plan-file"
            Nothing
            "PATH"
            "Write the binary-sibling setup plan to a file; unavailable with --config"
        , flagOption
            "fresh-test"
            Nothing
            Nothing
            "Enroll only a new test root; requires --config"
        , optionalOption "registry-host-port" Nothing "PORT" registryHostPortHelp
        ]
        [example ["config", "setup"] "Create or refresh the config interactively."]
    , leaf
        "show"
        "Display current config"
        "Render the decoded config with secrets always masked."
        []
        [example ["config", "show"] "Render the current config with secrets masked."]
    , leaf
        "validate"
        "Validate current config"
        "Validate the binary-sibling prodbox.dhall."
        []
        [example ["config", "validate"] "Validate the current config."]
    , leaf
        "schema"
        "Regenerate Dhall schema files"
        "Regenerate prodbox-config-types.dhall + test-secrets-types.dhall from the Haskell source of truth."
        []
        [example ["config", "schema"] "Regenerate the generated Dhall schema files."]
    , leaf
        "generate"
        "Generate the default non-secret config"
        "Non-interactively write a default, non-secret prodbox.dhall from the Haskell source of truth when it is absent; leaves an existing file unchanged (idempotent)."
        []
        [example ["config", "generate"] "Generate prodbox.dhall from defaults for a headless bring-up."]
    ]
    []
    [example ["config", "validate"] "Validate prodbox.dhall before running lifecycle commands."]

adminActionGroup :: CommandSpec
adminActionGroup =
  group
    "admin-action"
    "Attested exceptional-action worker"
    "Internal immutable-Job runtime; the signed permit and elevated credentials arrive only on bounded stdin."
    [ leaf
        "run"
        "Run one signed Admin Action"
        "Verify the exact Pod/action/operation/deadline binding, execute one closed action, read it back, revoke the Vault session, and emit one receipt."
        [ requiredOption
            "action"
            Nothing
            "ACTION"
            "destroy-aws-ses, migrate-legacy-backend, or reconcile-quota"
        , requiredOption "operation-id" Nothing "ID" "Authority operation identifier"
        , requiredOption "deadline-micros" Nothing "MICROS" "Absolute Authority deadline"
        , requiredOption "pod-name-file" Nothing "PATH" "Downward-API Pod name file"
        , requiredOption "pod-uid-file" Nothing "PATH" "Downward-API Pod UID file"
        , requiredOption
            "service-account-token-file"
            Nothing
            "PATH"
            "Projected one-shot ServiceAccount token file"
        , flagOption "dry-run" Nothing Nothing "Render the one-shot runner plan"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan"
        ]
        [ example
            [ "admin-action"
            , "run"
            , "--action"
            , "destroy-aws-ses"
            , "--operation-id"
            , "admin-example"
            , "--deadline-micros"
            , "1"
            , "--pod-name-file"
            , "/var/run/prodbox/pod/name"
            , "--pod-uid-file"
            , "/var/run/prodbox/pod/uid"
            , "--service-account-token-file"
            , "/var/run/secrets/prodbox-vault/token"
            , "--dry-run"
            ]
            "Render the closed Admin Action runner plan without reading stdin."
        ]
    ]
    []
    []

awsGroup :: CommandSpec
awsGroup =
  group
    "aws"
    "Legacy AWS stack maintenance"
    "Operational AWS administration commands."
    [ leaf
        "audit"
        "Inventory a stack's field in the provider"
        "Ask the Provider, through the Lifecycle Authority, to take a read-only inventory of one stack's declared field in AWS: the stack's own resources, everything inside its VPC, the registered IAM names and the per-run volumes the cluster owns, with the retained state bucket as the positive control. The verdict is Clean, Residue or Unobservable and exits 0, 4 or 5; an unanswered query and a positive control that does not appear both exit 5. Raw identifiers go to standard output and nowhere durable. `--emit-readonly-script` prints the same reads as read-only AWS CLI commands for use when the Authority is unreachable and mutates nothing."
        [ optionalOption "stack" Nothing "STACK" "Stack to inventory: eks or test (both when omitted)"
        , flagOption
            "emit-readonly-script"
            Nothing
            Nothing
            "Print the reads as a read-only AWS CLI script instead of taking the inventory"
        ]
        [ example ["aws", "audit", "--stack", "eks"] "Inventory the EKS stack's field in the provider."
        , example ["aws", "audit", "--emit-readonly-script"] "Print the read-only reads for each stack."
        ]
    , group
        "ebs"
        "AWS EBS maintenance"
        "Recover test-scoped EBS volumes left behind after AWS-substrate test runs."
        [ leaf
            "reap-test"
            "Delete test-scoped EBS volumes"
            "Delete only EBS volumes tagged as per-run test volumes for the canonical AWS EKS test cluster. Retained-production EBS volumes are never selected."
            [flagOption "yes" Nothing Nothing "Confirm deletion of test-scoped EBS volumes"]
            [example ["aws", "ebs", "reap-test", "--yes"] "Delete leaked test-scoped EBS volumes."]
        ]
        []
        [example ["aws", "ebs", "reap-test", "--yes"] "Delete leaked test-scoped EBS volumes."]
    , awsStackGroup
    ]
    []
    [example ["aws", "audit"] "Inventory the supported legacy AWS stacks."]

hostGroup :: CommandSpec
hostGroup =
  group
    "host"
    "Host prerequisite checks"
    "Host diagnostics and public-edge validation."
    [ leaf
        "ensure-tools"
        "Verify required host tools"
        "Check the supported host toolchain."
        []
        [example ["host", "ensure-tools"] "Verify required host tools are installed."]
    , leaf
        "check-ses-readiness"
        "Check semantic SES readiness"
        "Run the read-only sender, MX, receipt-rule, and capture list/get prerequisite observations without reconciling AWS resources."
        []
        [example ["host", "check-ses-readiness"] "Inspect the retained SES semantic readiness boundary."]
    , leaf
        "check-ports"
        "Check required ports"
        "Check required host ports."
        []
        [example ["host", "check-ports"] "Inspect required host ports."]
    , leaf
        "info"
        "Display host diagnostics"
        "Show host diagnostics."
        []
        [example ["host", "info"] "Render host diagnostics."]
    , group
        "firewall"
        "Manage host firewall rules"
        "Subcommands install or remove gateway-NodePort restrictions."
        [ leaf
            "gateway-restrict"
            "Restrict the gateway NodePort to 127.0.0.1"
            "Install an idempotent iptables INPUT-DROP rule restricting the gateway NodePort to loopback ingress."
            [ optionalOption "port" Nothing "PORT" "Gateway-service NodePort to restrict (default: 30443)"
            ]
            [ example
                ["host", "firewall", "gateway-restrict"]
                "Install the loopback-only restriction on the default NodePort."
            , example
                ["host", "firewall", "gateway-restrict", "--port", "30443"]
                "Install the restriction on an explicit NodePort."
            ]
        , leaf
            "gateway-unrestrict"
            "Remove the gateway NodePort loopback restriction"
            "Remove the idempotent iptables INPUT-DROP rule that restricts the gateway NodePort to loopback ingress. Safe to call when the rule is absent (reports `not-present` and exits 0)."
            [ optionalOption "port" Nothing "PORT" "Gateway-service NodePort to unrestrict (default: 30443)"
            ]
            [ example
                ["host", "firewall", "gateway-unrestrict"]
                "Remove the loopback-only restriction on the default NodePort."
            , example
                ["host", "firewall", "gateway-unrestrict", "--port", "30443"]
                "Remove the restriction on an explicit NodePort."
            ]
        ]
        []
        []
    ]
    []
    [example ["host", "info"] "Render host information."]

dnsGroup :: CommandSpec
dnsGroup =
  group
    "dns"
    "Route 53 inspection"
    "DNS inspection commands."
    [ leaf
        "check"
        "Inspect Route 53 state"
        "Inspect Route 53 ownership state."
        []
        [example ["dns", "check"] "Inspect Route 53 state."]
    ]
    []
    [example ["dns", "check"] "Inspect Route 53 ownership."]

bootstrapBrokerGroup :: CommandSpec
bootstrapBrokerGroup =
  group
    "bootstrap-broker"
    "Pre-Vault Bootstrap Broker operations"
    "Dedicated pre-Vault Bootstrap Broker runtime commands."
    [ leaf
        "start"
        "Start the Bootstrap Broker"
        "Start the dedicated loopback Bootstrap Broker from its mounted role-only Dhall config."
        [ requiredOption
            "config"
            Nothing
            "PATH"
            "Mounted Bootstrap Broker Dhall config path"
        , flagOption
            "dry-run"
            Nothing
            Nothing
            "Validate config and render the broker-start plan without starting the listener"
        , optionalOption
            "plan-file"
            Nothing
            "PATH"
            "Write the rendered broker-start plan to a file"
        ]
        [ example
            [ "bootstrap-broker"
            , "start"
            , "--config"
            , "/etc/bootstrap-broker/config/config.dhall"
            ]
            "Start the dedicated Bootstrap Broker runtime."
        , example
            [ "bootstrap-broker"
            , "start"
            , "--config"
            , "/etc/bootstrap-broker/config/config.dhall"
            , "--dry-run"
            ]
            "Validate config and render the broker-start plan."
        ]
    , leaf
        "secret-worker"
        "Run one attested Bootstrap secret worker"
        "Internal one-shot worker. The closed operation is bound to Pod annotations and one canonical stdin frame."
        [ requiredOption
            "operation"
            Nothing
            "OPERATION"
            "Closed worker operation tag"
        , requiredOption
            "config"
            Nothing
            "PATH"
            "Mounted Bootstrap Broker Dhall config path"
        ]
        [ example
            [ "bootstrap-broker"
            , "secret-worker"
            , "--operation"
            , "prepare-initialization"
            , "--config"
            , "/etc/bootstrap-broker/config/config.dhall"
            ]
            "Run the fixed prepare-initialization worker from its attested Pod."
        ]
    ]
    []
    [ example
        [ "bootstrap-broker"
        , "start"
        , "--config"
        , "/etc/bootstrap-broker/config/config.dhall"
        ]
        "Start the dedicated Bootstrap Broker runtime."
    ]

credentialProvisionerGroup :: CommandSpec
credentialProvisionerGroup =
  group
    "credential-provisioner"
    "Attested one-shot credential workers"
    "Internal immutable-Job runtime; secret payloads are accepted only on bounded stdin."
    [ leaf
        "run"
        "Run one closed Credential Provisioner worker"
        "Verify one exact schema-indexed Authority permit and Pod binding; argv contains signed metadata only and cannot select a Vault path or generic material decoder."
        [ requiredOption "ingress-schema" Nothing "SCHEMA" "Must be aws-admin or external-acme-eab"
        , optionalOption
            "mode"
            Nothing
            "MODE"
            "Required for AWS-admin: normal, genesis-backup, backup-repair, or backup-retirement"
        , optionalOption
            "operation-id"
            Nothing
            "ID"
            "Required signed Authority operation identifier for AWS-admin"
        , requiredOption "permit-id" Nothing "ID" "Authority permit identifier"
        , requiredOption "request-digest" Nothing "SHA256" "Authority request digest"
        , requiredOption "deadline-micros" Nothing "MICROS" "Absolute Authority deadline"
        , optionalOption
            "image-digest"
            Nothing
            "SHA256"
            "Required signed immutable worker image digest for AWS-admin"
        , optionalOption "authority-scope" Nothing "SCOPE" "Required signed Authority scope for AWS-admin"
        , optionalOption
            "authority-endpoint"
            Nothing
            "URL"
            "Required signed Lifecycle Authority endpoint for AWS-admin"
        , optionalOption "pod-name-file" Nothing "PATH" "Required downward-API Pod name file for AWS-admin"
        , requiredOption "pod-uid-file" Nothing "PATH" "Downward-API Pod UID file"
        , requiredOption
            "service-account-token-file"
            Nothing
            "PATH"
            "Projected one-shot ServiceAccount token file"
        , flagOption "dry-run" Nothing Nothing "Render the one-shot worker plan"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan"
        ]
        [ example
            [ "credential-provisioner"
            , "run"
            , "--ingress-schema"
            , "external-acme-eab"
            , "--permit-id"
            , "permit-example"
            , "--request-digest"
            , replicate 64 'a'
            , "--deadline-micros"
            , "1"
            , "--pod-uid-file"
            , "/var/run/secrets/prodbox/pod-uid"
            , "--service-account-token-file"
            , "/var/run/secrets/prodbox/token"
            , "--dry-run"
            ]
            "Render the closed worker plan without reading stdin or projected identity."
        , example
            [ "credential-provisioner"
            , "run"
            , "--ingress-schema"
            , "aws-admin"
            , "--mode"
            , "normal"
            , "--operation-id"
            , "operation-example"
            , "--permit-id"
            , "permit-example"
            , "--request-digest"
            , replicate 64 'a'
            , "--deadline-micros"
            , "1"
            , "--image-digest"
            , "sha256:" <> replicate 64 'b'
            , "--authority-scope"
            , "home"
            , "--authority-endpoint"
            , "https://lifecycle-authority.example.invalid"
            , "--pod-name-file"
            , "/var/run/secrets/prodbox/pod-name"
            , "--pod-uid-file"
            , "/var/run/secrets/prodbox/pod-uid"
            , "--service-account-token-file"
            , "/var/run/secrets/prodbox/token"
            , "--dry-run"
            ]
            "Render the exact AWS-admin normal-mode worker plan without reading stdin or projected identity."
        ]
    , leaf
        "target-worker"
        "Run one Target materializer worker"
        "Verify the Authority intent and attested Pod binding, then perform one exact registered KV-v2 generation CAS."
        [ requiredOption "target" Nothing "TARGET" "Exact registered Target identity"
        , requiredOption
            "target-agent-identity"
            Nothing
            "AGENT"
            "Exact cluster and immutable Target Agent rollout identity"
        , requiredOption "material-schema" Nothing "SCHEMA" "Closed Target worker ingress schema"
        , requiredOption "image-digest" Nothing "SHA256" "Immutable attested image digest"
        , requiredOption "request-digest" Nothing "SHA256" "Exact worker request digest"
        , requiredOption "deadline-micros" Nothing "MICROS" "Absolute Authority deadline"
        , requiredOption "pod-uid-file" Nothing "PATH" "Downward-API Pod UID file"
        , requiredOption "pod-name-file" Nothing "PATH" "Downward-API Pod name file"
        , requiredOption
            "service-account-token-file"
            Nothing
            "PATH"
            "Projected worker-only ServiceAccount token file"
        , flagOption "dry-run" Nothing Nothing "Render the one-shot materializer plan"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan"
        ]
        [ example
            [ "credential-provisioner"
            , "target-worker"
            , "--target"
            , "acme-eab"
            , "--target-agent-identity"
            , "home@sha256:" ++ replicate 64 'c'
            , "--material-schema"
            , "rewrapped-acme-eab"
            , "--image-digest"
            , "sha256:" ++ replicate 64 'a'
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
            "Render the exact Target materializer plan without reading stdin or projected identity."
        ]
    ]
    []
    []

controlPlaneRoleGroup :: RuntimeRole -> CommandSpec
controlPlaneRoleGroup role =
  group
    roleName
    ("Dedicated " ++ roleName ++ " runtime")
    ("Commands for the physically separated " ++ roleName ++ " process.")
    [ leaf
        "start"
        ("Start " ++ roleName)
        "Start the role from its mounted role-specific config."
        [ requiredOption "config" Nothing "PATH" "Mounted role-specific Dhall config path"
        , flagOption "dry-run" Nothing Nothing "Render the role-start plan"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [example [roleName, "start", "--config", configPath] ("Start " ++ roleName ++ ".")]
    ]
    []
    [example [roleName, "start", "--config", configPath] ("Start " ++ roleName ++ ".")]
 where
  roleName = runtimeRoleName role
  configPath = runtimeConfigMountPath (runtimeRoleConfigIdentity role)

controlPlaneRoleByName :: String -> Maybe RuntimeRole
controlPlaneRoleByName candidate =
  case filter ((== candidate) . runtimeRoleName) controlPlaneRoles of
    [role] -> Just role
    _ -> Nothing
 where
  controlPlaneRoles =
    [ LifecycleAuthorityRuntime
    , ProviderWorkerRuntime
    , AuthorityBackupRuntime
    , TlsRetentionRuntime
    , TargetSecretAgentRuntime
    ]

gatewayGroup :: CommandSpec
gatewayGroup =
  group
    "gateway"
    "Gateway daemon operations"
    "Distributed gateway daemon commands."
    [ leaf
        "start"
        "Start gateway daemon"
        "Start the distributed gateway daemon."
        [ optionalOption "config" Nothing "PATH" "Gateway config path"
        , flagOption "dry-run" Nothing Nothing "Render the daemon-start plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [example ["gateway", "start", "--config", "gateway.dhall"] "Start the gateway daemon."]
    , leaf
        "status"
        "Query gateway daemon status"
        "Query the gateway daemon status surface."
        [optionalOption "config" Nothing "PATH" "Gateway config path"]
        [example ["gateway", "status", "--config", "gateway.dhall"] "Inspect the gateway daemon state."]
    , leafWithArgs
        "config-gen"
        "Generate gateway config"
        "Generate a gateway config template."
        [argument "output-path" "OUTPUT_PATH" "Path to write the generated gateway config to"]
        [requiredOption "node-id" Nothing "NODE_ID" "Node ID for the generated config"]
        [ example
            ["gateway", "config-gen", "gateway.dhall", "--node-id", "node-a"]
            "Generate a gateway config template."
        ]
    ]
    []
    [example ["gateway", "status", "--config", "gateway.dhall"] "Inspect gateway daemon state."]

usersGroup :: CommandSpec
usersGroup =
  group
    "users"
    "Operator-invited user management"
    "Operator-facing Keycloak user management surface for the Phase 8 invite flow."
    [ leafWithArgs
        "invite"
        "Invite an operator-owned user by email"
        "Create a Keycloak user with emailVerified=false and trigger the SES-backed invite email."
        [argument "email" "EMAIL" "Email address of the user to invite"]
        [ optionalOption "role" Nothing "ROLE" "Operator-defined role to assign on invite"
        , flagOption "dry-run" Nothing Nothing "Render the invite plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [ example
            ["users", "invite", "operator@example.invalid"]
            "Invite operator@example.invalid to set up an account."
        , example
            ["users", "invite", "operator@example.invalid", "--role", "admin"]
            "Invite an operator with the admin role assignment."
        ]
    , leaf
        "list"
        "List operator-managed users"
        "List Keycloak users with their email-verification status and last-login time."
        [ flagOption
            "status"
            (Just 's')
            Nothing
            "Filter the listing by status (default all; --status alone selects verified)"
        , flagOption
            "status-unverified"
            Nothing
            Nothing
            "Restrict the listing to users whose email is not yet verified"
        ]
        [ example ["users", "list"] "List all operator-managed users."
        , example ["users", "list", "--status"] "List only email-verified users."
        , example
            ["users", "list", "--status-unverified"]
            "List users awaiting invite activation."
        ]
    , leafWithArgs
        "revoke"
        "Disable or delete an operator-managed user"
        "Revoke an operator-managed user. Disables the user by default; pass --delete to fully remove the user."
        [argument "email-or-user-id" "EMAIL_OR_USER_ID" "Email address or Keycloak user ID to revoke"]
        [ flagOption "delete" Nothing Nothing "Fully delete the user instead of disabling"
        , flagOption "dry-run" Nothing Nothing "Render the revoke plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [ example
            ["users", "revoke", "operator@example.invalid"]
            "Disable the operator account."
        , example
            ["users", "revoke", "operator@example.invalid", "--delete"]
            "Fully delete the operator account."
        ]
    ]
    []
    [example ["users", "invite", "operator@example.invalid"] "Invite a new operator-owned user."]

workloadGroup :: CommandSpec
workloadGroup =
  group
    "workload"
    "Internal public workload runtime"
    "Internal workload daemon commands."
    [ leaf
        "start"
        "Start internal workload runtime"
        "Start the internal workload daemon."
        [ optionalOption
            "config"
            Nothing
            "PATH"
            "Workload Dhall config path (e.g. /etc/workload/config.dhall)"
        ]
        [example ["workload", "start"] "Start the internal workload runtime."]
    ]
    []
    [example ["workload", "start"] "Start the internal workload runtime."]

chartsGroup :: CommandSpec
chartsGroup =
  group
    "charts"
    "Bespoke Helm chart lifecycle"
    "Supported chart lifecycle commands."
    [ leaf
        "list"
        "List supported charts"
        "List supported root charts."
        []
        [example ["charts", "list"] "List supported root charts."]
    , leafWithArgs
        "status"
        "Show detailed chart status"
        "Inspect the current state of a root chart."
        [chartArgument]
        []
        [example ["charts", "status", "vscode"] "Inspect the vscode chart status."]
    , leafWithArgs
        "reconcile"
        "Reconcile a root chart stack"
        "Reconcile a root chart to the supported state."
        [chartArgument]
        [ flagOption "dry-run" Nothing Nothing "Render the deployment plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        , optionalOption
            "substrate"
            Nothing
            "SUBSTRATE"
            "Target substrate (home-local, aws); default home-local"
        ]
        [ example ["charts", "reconcile", "vscode"] "Reconcile the vscode stack."
        , example ["charts", "reconcile", "--dry-run", "vscode"] "Render the chart deployment plan."
        ]
    , leafWithArgs
        "delete"
        "Delete a root chart stack"
        "Delete a root chart stack."
        [chartArgument]
        [ flagOption "yes" (Just 'y') Nothing "Skip confirmation prompt"
        , flagOption "dry-run" Nothing Nothing "Render the deletion plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        , optionalOption
            "substrate"
            Nothing
            "SUBSTRATE"
            "Target substrate (home-local, aws); default home-local"
        ]
        [ example ["charts", "delete", "vscode", "--yes"] "Delete the vscode stack."
        , example ["charts", "delete", "--dry-run", "vscode"] "Render the chart deletion plan."
        ]
    ]
    []
    [example ["charts", "list"] "List supported root charts."]
 where
  chartArgument =
    argument "chart" "CHART" "Root chart name (gateway, keycloak, vscode, api, websocket)"

-- | @prodbox aws stack ...@ — the Pulumi-backed AWS substrate stacks,
-- regrouped under `aws` (Phase 5; the tool name `pulumi` no longer leaks
-- into the surface). Each stack exposes the canonical `reconcile` /
-- `destroy` verbs; `aws-ses` adds the one-time `migrate-backend`.
awsStackGroup :: CommandSpec
awsStackGroup =
  group
    "stack"
    "AWS substrate stack lifecycle"
    "Reconcile and destroy the Pulumi-backed AWS substrate validation stacks."
    [ stackVerbGroup
        "eks"
        "EKS validation stack"
        "Reconcile the EKS validation stack."
        "Destroy the EKS validation stack."
        [pruneCorruptCheckpointLeaf "eks", adoptLegacyGroup "eks", networkPurgeLeaf]
    , stackVerbGroup
        "test"
        "HA RKE2 validation stack"
        "Reconcile the HA RKE2 validation stack."
        "Destroy the HA RKE2 validation stack."
        [pruneCorruptCheckpointLeaf "test", adoptLegacyGroup "test"]
    , stackVerbGroup
        "aws-subzone"
        "Per-substrate Route 53 subzone"
        "Reconcile the AWS-substrate Route 53 hosted subzone and NS delegation."
        "Destroy the AWS-substrate Route 53 hosted subzone and remove the parent NS delegation."
        [pruneCorruptCheckpointLeaf "aws-subzone", adoptLegacyGroup "aws-subzone"]
    , stackVerbGroup
        "aws-ses"
        "Cross-substrate AWS SES infrastructure"
        "Reconcile the shared AWS SES sending identity, receive subdomain, receive rule set, S3 capture bucket, and SMTP IAM user used by Phase 8 operator-invited email auth."
        "Destroy the shared AWS SES stack (sending identity, receive subdomain, receive rule set, S3 capture bucket, and SMTP IAM user)."
        [ leaf
            "migrate-backend"
            "Migrate aws-ses Pulumi state onto the long-lived S3 backend"
            "Operator-interactive command: migrate the `aws-ses` stack's Pulumi state from the in-cluster MinIO backend onto the dedicated long-lived S3 bucket named by `pulumi_state_backend` in `prodbox.dhall`. Idempotent; no-op when the stack already lives in the long-lived backend. TTY-only; refuses non-interactive contexts."
            [ flagOption "dry-run" Nothing Nothing "Render the migration plan without mutating state"
            , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
            ]
            [ example
                ["aws", "stack", "aws-ses", "migrate-backend"]
                "Migrate aws-ses state onto the long-lived S3 backend."
            ]
        ]
    ]
    []
    [example ["aws", "stack", "eks", "reconcile"] "Reconcile the EKS validation stack."]

-- | The digest-confirmed repair leaf for the registered EKS network families.
networkPurgeLeaf :: CommandSpec
networkPurgeLeaf =
  leaf
    "purge-dependents"
    "Plan or repair the registered EKS network dependents"
    "Plan by default. Prove the cluster absent and locate exactly one VPC by both registered tags. Apply only with --yes and a matching --plan-digest, then independently report the two network families' absence verdict."
    [ flagOption "yes" (Just 'y') Nothing "Apply the confirmed plan"
    , optionalOption
        "plan-digest"
        Nothing
        "DIGEST"
        "The exact digest from the current purge plan; requires --yes"
    ]
    [ example ["aws", "stack", "eks", "purge-dependents"] "Inspect the network repair plan."
    , example
        ["aws", "stack", "eks", "purge-dependents", "--yes", "--plan-digest", replicate 64 'a']
        "Apply the confirmed network repair."
    ]

networkPurgeParser :: Parser CommandRequest
networkPurgeParser =
  ( (\mode _ -> request mode)
      <$> option
        (eitherReader readMode)
        (long "plan-digest" <> metavar "DIGEST" <> help "Exact lowercase SHA-256 plan digest; requires --yes")
      <*> flag' () (long "yes" <> short 'y' <> help "Apply the confirmed network repair")
  )
    <|> pure (request NetworkPurgePlan)
 where
  request = RunNative . NativeAwsStack . PulumiEksPurgeDependents
  readMode raw = case mkProviderNetworkPurgeApplyMode (Text.pack raw) of
    Right mode -> Right mode
    Left _ -> Left "--plan-digest must be a lowercase SHA-256 digest"

-- | Sprint 7.22: the @prune-corrupt-checkpoint@ recovery leaf for a per-run
-- stack group. Per-run stacks only — a corrupt long-lived @aws-ses@
-- checkpoint always refuses.
pruneCorruptCheckpointLeaf :: String -> CommandSpec
pruneCorruptCheckpointLeaf stackName =
  leaf
    "prune-corrupt-checkpoint"
    ("Clear a corrupt " ++ stackName ++ " per-run Pulumi checkpoint")
    ( "Recovery: clear a genuinely-corrupt (or empty) per-run encrypted Pulumi checkpoint for the "
        ++ stackName
        ++ " stack from the Model-B object store, so a cluster carrying stale corrupt checkpoints (truncated leftovers from an interrupted run) can converge. Observes the checkpoint first and refuses to prune a valid (present) checkpoint — use `destroy` for that. Fail-closed on an unobservable backend."
    )
    [flagOption "yes" (Just 'y') Nothing "Skip confirmation prompts"]
    [ example
        ["aws", "stack", stackName, "prune-corrupt-checkpoint", "--yes"]
        ("Clear a corrupt " ++ stackName ++ " per-run checkpoint.")
    ]

-- | The bounded Plan/Apply legacy-adoption subgroup for a per-run stack.
--
-- Recovery only, for a stack created before this repository recorded what it
-- was about to make: its resources are live, its checkpoints are unusable, and
-- no durable record names them. @plan@ observes and shows; @apply@ observes
-- again and commits an ownership record only under the exact digest the
-- operator confirms. Retained shared infrastructure has no adoption verb, and
-- neither verb destroys anything.
adoptLegacyGroup :: String -> CommandSpec
adoptLegacyGroup stackName =
  group
    "adopt-legacy"
    ("Adopt a pre-record " ++ stackName ++ " stack for cleanup")
    ( "Bounded recovery for a "
        ++ stackName
        ++ " stack whose live AWS resources are named by no durable ownership record. Read-only observation of the closed registry-derived family renders a candidate plan and its digest; a separate apply re-observes and commits a cleanup-only ownership record under that exact digest. Neither verb destroys anything, and a missing, extra, ambiguous, partial, or unobservable candidate refuses the whole family rather than adopting a shorter one."
    )
    [ leaf
        "plan"
        ("Render the " ++ stackName ++ " adoption candidate plan and its digest")
        ( "Observe the closed registry-derived family for the "
            ++ stackName
            ++ " stack through the read-only provider capability, write the exact candidate document to stdout, and report the digest that `adopt-legacy apply` requires. Mints no permit, commits nothing, and mutates nothing."
        )
        []
        [ example
            ["aws", "stack", stackName, "adopt-legacy", "plan"]
            ("Show the " ++ stackName ++ " adoption candidates and their digest.")
        ]
    , leaf
        "apply"
        ("Adopt the " ++ stackName ++ " family under a confirmed plan digest")
        ( "Re-observe the closed family, re-render the candidate plan, and refuse unless it digests to --plan-digest. On a match, commit the cleanup-only ownership record and read it back independently before returning. A plan re-rendered after the provider facts changed is a different plan and is refused: re-run `adopt-legacy plan` and confirm the new digest."
        )
        [ requiredOption
            "plan-digest"
            Nothing
            "DIGEST"
            "The exact candidate-plan digest printed by `adopt-legacy plan`"
        , flagOption "yes" (Just 'y') Nothing adoptLegacyConfirmationHelp
        ]
        [ example
            ["aws", "stack", stackName, "adopt-legacy", "apply", "--plan-digest", "DIGEST", "--yes"]
            ("Adopt the " ++ stackName ++ " family under a confirmed digest.")
        ]
    ]
    []
    [ example
        ["aws", "stack", stackName, "adopt-legacy", "plan"]
        ("Show the " ++ stackName ++ " adoption candidates and their digest.")
    ]

-- | One @aws stack <name>@ subgroup with the canonical @reconcile@ /
-- @destroy@ verbs plus any extra leaves (e.g. @aws-ses migrate-backend@).
stackVerbGroup :: String -> String -> String -> String -> [CommandSpec] -> CommandSpec
stackVerbGroup stackName summaryText reconcileDescription destroyDescription extraLeaves =
  group
    stackName
    summaryText
    ("Lifecycle for the " ++ stackName ++ " AWS substrate stack.")
    ( [ leaf
          "diff"
          ("Show the " ++ stackName ++ " stack resource and property delta")
          "Run an authenticated Provider preview and report resource, operation and property names. Values and diagnostic text are omitted. Changes are observed without applying them."
          []
          [example ["aws", "stack", stackName, "diff"] "Inspect the authored stack delta."]
      , leaf
          "reconcile"
          ("Provision or inspect the " ++ stackName ++ " stack")
          reconcileDescription
          [ flagOption "dry-run" Nothing Nothing "Render the Pulumi plan without mutating state"
          , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
          ]
          [example ["aws", "stack", stackName, "reconcile"] reconcileDescription]
      , leaf
          "destroy"
          ("Destroy the " ++ stackName ++ " stack")
          destroyDescription
          [ flagOption "yes" (Just 'y') Nothing destroyConfirmationHelp
          , flagOption "dry-run" Nothing Nothing "Render the destroy plan without mutating state"
          , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
          ]
          [example ["aws", "stack", stackName, "destroy", "--yes"] destroyDescription]
      ]
        ++ extraLeaves
    )
    []
    [example ["aws", "stack", stackName, "reconcile"] reconcileDescription]

clusterGroup :: CommandSpec
clusterGroup =
  group
    "cluster"
    "Local cluster lifecycle"
    "Local Kubernetes cluster lifecycle. AWS-free: every command here decodes config and runs with an empty aws.* block. Public DNS + TLS lives under `prodbox edge`."
    [ leaf
        "status"
        "Check cluster and Vault status"
        "Inspect the local cluster service status and the in-cluster Vault seal state."
        []
        [example ["cluster", "status"] "Inspect local cluster and Vault status."]
    , leaf
        "health"
        "Check Kubernetes health"
        "Inspect Kubernetes cluster health."
        []
        [example ["cluster", "health"] "Inspect Kubernetes health."]
    , leaf
        "start"
        "Start the cluster service"
        "Start the local cluster service."
        []
        [example ["cluster", "start"] "Start the local cluster."]
    , leaf
        "stop"
        "Stop the cluster service"
        "Stop the local cluster service."
        []
        [example ["cluster", "stop"] "Stop the local cluster."]
    , leaf
        "restart"
        "Restart the cluster service"
        "Restart the local cluster service."
        []
        [example ["cluster", "restart"] "Restart the local cluster."]
    , leaf
        "reconcile"
        "Reconcile the local cluster"
        "Reconcile the supported local cluster state. Local-only by default (no AWS); pass --with-edge to also reconcile the public edge (or run `prodbox edge reconcile` separately)."
        [ flagOption "dry-run" Nothing Nothing "Render the lifecycle plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        , flagOption
            "with-edge"
            Nothing
            Nothing
            "Also reconcile the AWS-gated public edge (Route 53 DNS + ZeroSSL TLS); requires operational aws.*"
        ]
        [ example ["cluster", "reconcile"] "Reconcile the supported local cluster (no AWS needed)."
        , example ["cluster", "reconcile", "--dry-run"] "Render the lifecycle plan."
        , example ["cluster", "reconcile", "--with-edge"] "Reconcile the cluster and attach the public edge."
        ]
    , leaf
        "delete"
        "Delete the local cluster"
        "Delete the local cluster. Default mode is a PURE LOCAL UNINSTALL: it uninstalls RKE2 and preserves `.data/` (including the MinIO-backed per-run Pulumi state and the durable Vault PV) without querying, gating on, or destroying the per-run AWS Pulumi backend — so per-run AWS stacks (if any) are left untouched and remain destroyable afterward via `prodbox cluster delete --cascade` or `prodbox aws stack <name> destroy --yes`. With no RKE2 install present the default mode exits 0 having done nothing. `--cascade` orchestrates the full teardown (K8s drain + per-run Pulumi destroys + postflight tag sweep + cluster uninstall) as one atomic operator action; the K8s drain phase skips gracefully within a reachable run, but a cascade with no RKE2 install present reaches no phase at all and exits non-zero unless it asked AWS read-only on this invocation (it may prompt for a temporary admin credential) and the no-install conjunction held: an authored AWS coordinate, a clean sweep over every authored region, the credential tied to the deployment's account, and every retained root examined. Even then it reports no per-run residue in the swept regions, not an empty account, and it never reports a success it did not observe. The uninstall runs only on a confirmed-empty sweep: an unconfirmed or non-empty sweep leaves the local control plane running, because it is the only surface permitted to mutate AWS and destroying it would leave the answer with nothing able to act on it. No cascade exit authorizes deleting the retained root."
        [ flagOption "yes" (Just 'y') Nothing "Confirm full cluster deletion"
        , flagOption
            "cascade"
            Nothing
            Nothing
            "Orchestrate the full teardown (K8s drain + per-run Pulumi destroys + postflight tag sweep + cluster uninstall) as one atomic operator action"
        , flagOption "dry-run" Nothing Nothing "Render the delete plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [ example
            ["cluster", "delete", "--yes"]
            "Uninstall the local cluster (pure local uninstall; leaves per-run AWS stacks untouched)."
        , example
            ["cluster", "delete", "--yes", "--cascade"]
            "Orchestrate the full teardown including per-run AWS destroys."
        ]
    , leaf
        "logs"
        "Show cluster service logs"
        "Show the local cluster service (RKE2) journal logs."
        [optionalOption "lines" (Just 'n') "INTEGER" "Number of log lines to show"]
        [example ["cluster", "logs", "--lines", "50"] "Show recent cluster service logs."]
    , group
        "federation"
        "Downstream cluster custody"
        "Downstream-cluster federation custody. Registering a child provisions the parent-owned Transit key, metadata, and child bootstrap token; dry-run renders the parent-owned Vault KV and opaque-name plan."
        [ leafWithArgs
            "register"
            "Register a downstream cluster"
            "Register parent-owned custody for a downstream cluster: child metadata, child init-key custody path, opaque Vault namespace, Transit key name, and the child bootstrap token Secret."
            [argument "child" "CHILD" "Downstream cluster id to register"]
            [ flagOption "dry-run" Nothing Nothing "Render the registration plan without mutating state"
            , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
            , optionalOption
                "child-vault-address"
                Nothing
                "URL"
                "Host-reachable Vault API address for the child cluster"
            , optionalOption
                "child-kubeconfig"
                Nothing
                "PATH"
                "Kubeconfig for applying the child transit-seal token Secret"
            , optionalOption
                "child-endpoint"
                Nothing
                "NAME=URL"
                "Child endpoint inventory entry to custody in the parent Vault; repeatable"
            , optionalOption
                "child-kubeconfig-reference"
                Nothing
                "REF"
                "Parent-custodied kubeconfig reference for the child cluster"
            , optionalOption
                "child-account-id"
                Nothing
                "ACCOUNT_ID"
                "Parent-custodied cloud/account identifier for the child cluster"
            , optionalOption
                "child-pulumi-stack"
                Nothing
                "NAME=REF"
                "Child Pulumi stack reference to custody in the parent Vault; repeatable"
            ]
            [ example
                ["cluster", "federation", "register", "child-a", "--dry-run"]
                "Render the downstream custody plan."
            , example
                [ "cluster"
                , "federation"
                , "register"
                , "child-a"
                , "--child-vault-address"
                , "http://child-vault.example:8200"
                , "--child-kubeconfig"
                , "/secure/child-a.kubeconfig"
                , "--child-kubeconfig-reference"
                , "vault:secret/clusters/child-a/kubeconfig"
                , "--child-account-id"
                , "123456789012"
                , "--child-endpoint"
                , "api=https://api.child-a.example"
                , "--child-pulumi-stack"
                , "aws-eks=org/prodbox-child-a/aws-eks"
                ]
                "Register child-a and apply its transit-seal token Secret."
            ]
        ]
        []
        [ example
            ["cluster", "federation", "register", "child-a", "--dry-run"]
            "Render the downstream custody plan."
        ]
    , leaf
        "wait"
        "Wait for deployments to be ready"
        "Wait for named namespaces to become ready."
        [ optionalOption "timeout" (Just 't') "INTEGER" "Timeout in seconds"
        , optionalOption "namespace" (Just 'n') "VALUE" "Namespace to wait for"
        ]
        [example ["cluster", "wait", "--timeout", "300"] "Wait for infrastructure workloads."]
    , leaf
        "workload-logs"
        "Show recent workload logs"
        "Show recent logs from infrastructure/workload namespaces."
        [ optionalOption "namespace" (Just 'n') "VALUE" "Namespace to get logs from"
        , optionalOption "tail" Nothing "INTEGER" "Number of log lines per container"
        ]
        [example ["cluster", "workload-logs", "--tail", "25"] "Show recent workload logs."]
    ]
    []
    [example ["cluster", "reconcile"] "Reconcile the supported local cluster state."]

edgeGroup :: CommandSpec
edgeGroup =
  group
    "edge"
    "Public DNS + TLS edge"
    "The AWS-gated public edge: Route 53 DNS records and ZeroSSL DNS-01 TLS. Requires operational aws.* (run `prodbox admin aws credentials reconcile` first)."
    [ leaf
        "reconcile"
        "Reconcile the public edge"
        "Reconcile the public edge: the ZeroSSL DNS-01 ClusterIssuer and the Route 53 bootstrap record. Requires operational aws.*; fails fast naming `prodbox admin aws credentials reconcile` when it is empty."
        [ flagOption "dry-run" Nothing Nothing "Render the edge plan without mutating state"
        , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
        ]
        [ example ["edge", "reconcile"] "Reconcile Route 53 DNS + ZeroSSL TLS for the public edge."
        , example ["edge", "reconcile", "--dry-run"] "Render the edge plan."
        ]
    , leaf
        "status"
        "Check public DNS/TLS edge state"
        "Inspect Route 53, certificate, shared-host readiness, and the in-cluster Vault seal state."
        [substrateOption]
        [ example ["edge", "status"] "Inspect public-edge readiness (home substrate)."
        , example
            ["edge", "status", "--substrate", "aws"]
            "Inspect public-edge readiness on the AWS substrate."
        ]
    ]
    []
    [example ["edge", "reconcile"] "Reconcile the public edge (DNS + TLS)."]

vaultGroup :: CommandSpec
vaultGroup =
  group
    "vault"
    "Vault secret-management lifecycle"
    "The in-cluster Vault lifecycle: seal-status, init, unseal, reconcile, key rotation, and PKI inspection. The encrypted unlock bundle lives in the durable MinIO bucket (host disk holds no unseal material) and recovers a torn-down cluster's Vault."
    [ leaf
        "status"
        "Report Vault seal state"
        "Probe the in-cluster Vault and report initialized / sealed / unseal-progress, or that it is unreachable."
        []
        [example ["vault", "status"] "Probe the in-cluster Vault seal state."]
    , leaf
        "init"
        "Initialize Vault"
        "Initialize an uninitialized Vault, capturing the unseal/recovery keys and root token into the encrypted unlock bundle exactly once."
        []
        [example ["vault", "init"] "Initialize Vault and write the encrypted unlock bundle."]
    , leaf
        "reset-ambiguous-initialization"
        "Reset ambiguous Vault initialization"
        "Recover only an initialization whose result is durably ambiguous. The Broker proves the exact storage generation is eligible, replaces it, and reads back a new pristine generation; the host cannot select the reset target."
        [ flagOption "yes" (Just 'y') Nothing "Confirm replacement of the ambiguous Vault storage generation"
        ]
        [ example
            ["vault", "reset-ambiguous-initialization", "--yes"]
            "Replace the exact proven-resettable ambiguous Vault generation."
        ]
    , leaf
        "unseal"
        "Unseal Vault"
        "Decrypt the host-side unlock bundle and submit the unseal keys until Vault is unsealed."
        []
        [example ["vault", "unseal"] "Unseal Vault from the encrypted unlock bundle."]
    , leaf
        "seal"
        "Seal Vault"
        "Seal Vault, returning the cluster to the fail-closed state."
        []
        [example ["vault", "seal"] "Seal Vault."]
    , leaf
        "reconcile"
        "Reconcile Vault policy"
        "Idempotently reconcile Vault auth mounts, policies, roles, KV mounts, Transit keys, PKI issuers, and Kubernetes auth roles."
        []
        [example ["vault", "reconcile"] "Reconcile Vault mounts, policies, and keys."]
    , leaf
        "rotate-unlock-bundle"
        "Re-encrypt the unlock bundle"
        "Re-encrypt the host-side unlock bundle under a new password."
        []
        [example ["vault", "rotate-unlock-bundle"] "Re-encrypt the unlock bundle under a new password."]
    , leafWithArgs
        "rotate-transit-key"
        "Rotate a Transit key"
        "Rotate a named Vault Transit envelope key to a new version."
        [argument "key" "KEY" "The Transit key name to rotate"]
        []
        [example ["vault", "rotate-transit-key", "prodbox-minio-envelope"] "Rotate the named Transit key."]
    , group
        "pki"
        "Vault PKI inspection"
        "Inspect the Vault PKI issuer and issue a throwaway certificate to validate it."
        [ leaf
            "status"
            "Report Vault PKI state"
            "Report the Vault PKI issuer and certificate state."
            []
            [example ["vault", "pki", "status"] "Report Vault PKI issuer state."]
        , leaf
            "issue-test-cert"
            "Issue a throwaway PKI cert"
            "Issue a throwaway certificate from Vault PKI to validate the issuer."
            []
            [example ["vault", "pki", "issue-test-cert"] "Issue a throwaway Vault PKI certificate."]
        ]
        []
        [example ["vault", "pki", "status"] "Report Vault PKI issuer state."]
    ]
    []
    [example ["vault", "status"] "Probe the in-cluster Vault seal state."]

testGroupSpec :: CommandSpec
testGroupSpec =
  group
    "test"
    "Named test suites"
    "Supported automated test commands."
    [ leaf
        "list"
        "List locally registered test suites"
        "List the built-in local suites; legacy topology-defined suites require a separate test topology."
        []
        [example ["test", "list"] "List built-in local test suites."]
    , leafWithArgs
        "status"
        "Inspect a retained test campaign"
        "Inspect retained local mutation-campaign records. Worker settlement, Docker state and cleanup are not established."
        [argument "run-id" "RUN_ID" "Exact retained mutation campaign identifier."]
        []
        [example ["test", "status", "123456789"] "Inspect a retained mutation campaign."]
    , leafWithArgs
        "cleanup"
        "Retire a registered test run"
        "Retire a settled test root after exact control read-back, or recover a recorded unused mutation volume."
        [argument "run-id" "RUN_ID" "Exact registered test run or retained mutation campaign identifier."]
        []
        [ example ["test", "cleanup", "123456789"] "Recover unused storage for a retained mutation campaign."
        , example
            ["test", "cleanup", "run-0123456789abcdef0123456789abcdef"]
            "Retire a registered test root and retain its reports."
        ]
    , leaf
        "storage"
        "List retained test roots"
        "List every retained root under .test-data with its size and whether it is registered for cleanup. Changes nothing."
        []
        [example ["test", "storage"] "Inspect retained test roots."]
    , leaf
        "init"
        "Create prodbox.test.dhall"
        "Create the executable-sibling prodbox.test.dhall test-topology document."
        [flagOption "force" Nothing Nothing "Overwrite an existing prodbox.test.dhall"]
        [example ["test", "init"] "Create the test-topology document."]
    , leaf
        "run"
        "Run a named test suite"
        "Run a locally registered suite or a topology-declared suite. The AWS storage-canary and Phase 6 local application suites require explicit .test-data configuration. The CLI suite refuses hosts with an existing RKE2 installation."
        ( coverageOptions
            ++ [ flagOption
                   "runtime-socket"
                   Nothing
                   (Just "PATH")
                   "Select a Docker Unix socket for a fresh Phase 1 run"
               ]
        )
        [ example ["test", "run", "unit"] "Run the unit suites without a deployment topology."
        , example ["test", "run", "create-interrupted"] "Replay the frozen interrupted-create counterexample."
        , example
            ["--config", ".test-data/RUN/prodbox.dhall", "test", "run", "aws-lifecycle-canary"]
            "Run the Phase 5 acceptance cases against the selected disposable deployment."
        , example
            ["--config", ".test-data/RUN/config/prodbox.dhall", "test", "run", "phase-06"]
            "Exercise the local application catalog, authenticated edge and retained stores in a fresh test deployment. Supply its Vault operator password at the prompt or on standard input."
        ]
    , leaf
        "all"
        "Run the full test suite"
        "Run lint and then the full test surface."
        coverageOptions
        [example ["test", "all"] "Run lint and the full test surface."]
    , leaf
        "lint"
        "Run lint and build checks"
        "Run the full lint surface plus a build."
        []
        [example ["test", "lint"] "Run lint and build checks."]
    , leaf
        "unit"
        "Run unit tests"
        "Run unit tests."
        coverageOptions
        [example ["test", "unit"] "Run unit tests."]
    , group
        "integration"
        "Run named integration suites"
        "Run named integration suites."
        [ integrationLeaf "all" "Run all integration suites"
        , integrationLeaf "cli" "Run CLI integration tests"
        , integrationLeaf "dns-aws" "Run Route 53 integration tests"
        , integrationLeaf "aws-eks" "Run EKS integration tests"
        , integrationLeaf "env" "Run environment integration tests"
        , integrationLeaf "gateway-daemon" "Run gateway-daemon integration tests"
        , leaf
            "gateway-pods"
            "Run gateway pod integration tests"
            "Run gateway pod integration tests; optionally record a qualifying measured profile."
            ( coverageOptions
                ++ [ flagOption
                       "record-profile"
                       Nothing
                       Nothing
                       "After a healthy validation, record a 30-minute measured capacity profile"
                   ]
            )
            [ example ["test", "integration", "gateway-pods"] "Run gateway pod integration tests."
            , example
                ["test", "integration", "gateway-pods", "--record-profile"]
                "Run the live measured-profile recorder after gateway validation."
            ]
        , integrationLeaf "control-plane-counterexample" "Run the frozen control-plane counterexample"
        , integrationLeaf "teardown-recovery" "Run the frozen exact-keyed teardown recovery counterexample"
        , integrationLeaf "certificate-scope" "Verify live TLS serving and the exact presented SAN scope"
        , integrationLeaf
            "clean-room-handoff"
            "Verify clean-room migration, rollback refusal, and legacy absence"
        , integrationLeaf
            "cascade-qualification"
            "Run one named destructive recover-to-clean cascade qualification cycle"
        , integrationLeaf
            "cascade-qualification-receipt"
            "Report whether the cycle ledger holds consecutive qualifying cascade cycles"
        , integrationLeaf
            "aws-lifecycle-receipt"
            "Report whether the AWS lifecycle drill ledger meets every scoped claim criterion"
        , integrationLeaf "aws-lifecycle" "Exercise audit-bracketed AWS stack create and destroy cycles"
        , integrationLeaf "ha-rke2-aws" "Run HA RKE2 AWS integration tests"
        , integrationLeaf "lifecycle" "Run lifecycle integration tests"
        , integrationLeaf "pulumi" "Run Pulumi integration tests"
        , integrationLeaf "eks-volume-rebind" "Run retained-volume rebinding integration tests"
        , integrationLeaf "charts-storage" "Run chart-storage integration tests"
        , integrationLeaf "charts-platform" "Run chart-platform integration tests"
        , integrationLeaf "resource-guardrails" "Run resource-guardrail integration tests"
        , integrationLeaf "daemon-bootstrap" "Run daemon-bootstrap transport integration tests"
        , integrationLeaf "pulsar-broker" "Run Pulsar broker transport integration tests"
        , integrationLeaf "charts-vscode" "Run vscode stack integration tests"
        , integrationLeaf "charts-api" "Run API stack integration tests"
        , integrationLeaf "charts-websocket" "Run WebSocket stack integration tests"
        , integrationLeaf "admin-routes" "Run shared-host admin-route integration tests"
        , integrationLeaf "public-dns" "Run public DNS integration tests"
        , integrationLeaf "keycloak-invite" "Run Keycloak operator-invite integration tests"
        , integrationLeaf "sealed-vault" "Run sealed-Vault fail-closed integration tests"
        ]
        []
        [example ["test", "integration", "cli"] "Run the CLI integration suite."]
    ]
    []
    [example ["test", "all"] "Run the full supported test surface."]
 where
  coverageOptions =
    [ flagOption "coverage" Nothing Nothing "Enable coverage reporting for the selected test scope"
    , optionalOption "cov-fail-under" Nothing "INTEGER" "Require a minimum coverage percentage"
    , substrateOption
    ]
  integrationLeaf leafName leafSummary =
    leaf
      leafName
      leafSummary
      leafSummary
      coverageOptions
      [example ["test", "integration", leafName] ("Run the `" ++ leafName ++ "` integration suite.")]

substrateOption :: OptionSpec
substrateOption =
  optionalOption
    "substrate"
    Nothing
    "SUBSTRATE"
    "Target substrate (home-local, aws); default home-local"

ordinaryDeleteLeaf :: CommandSpec
ordinaryDeleteLeaf =
  leaf
    "delete"
    "Delete the selected deployment's cloud-owned resources and keep the local plane"
    ( "Requires --yes. Reads the deployment's operation journal directly. A deployment "
        ++ "that never admitted a cloud capability answers `Nothing to delete` without "
        ++ "cloud credentials, Vault initialization or any change, and a second run answers "
        ++ "the same; an unresolved or unreadable journal is refused. The kind environment, "
        ++ "local services, trust and journal are retained. For a test deployment that "
        ++ "admitted AWS capabilities, it retires the owned storage-canary and scoped "
        ++ "Authority backup data before their IAM and Vault credentials. Independent "
        ++ "AWS and Vault observations must confirm the exact removal."
    )
    [(flagOption "yes" Nothing Nothing "Confirm the deletion") {required = True}]
    [ example
        ["delete", "--yes"]
        "Delete the deployment's cloud-owned resources (none, when never admitted)."
    ]

parseLocalPlatformTarget :: String -> Either String CommandRequest
parseLocalPlatformTarget "local" = Right RunLocalPlatformReconcile
parseLocalPlatformTarget _ = Left "The available reconciliation target is local"

localPlatformReconcileLeaf :: CommandSpec
localPlatformReconcileLeaf =
  leaf
    "reconcile"
    "Reconcile the applications selected for the local deployment"
    "Requires an explicit selected configuration and a running local Lifecycle Authority. The Authority records the selected application operation before changes and confirms the scoped Kubernetes read-back."
    [ requiredOption
        "target"
        Nothing
        "local"
        "Reconcile applications on the selected local kind deployment"
    ]
    [ example
        ["--config", "PATH", "reconcile", "--target", "local"]
        "Reconcile the applications in the selected deployment's configuration."
    ]

lifecycleStatusLeaf :: CommandSpec
lifecycleStatusLeaf =
  leaf
    "status"
    "Observe local control and current lifecycle admission"
    "Read the selected deployment's local control and Authority journal. Reports unavailable dependencies, the journal source and the next deletion action."
    []
    [example ["status"] "View lifecycle and local control observations."]

lifecyclePlanGroup :: CommandSpec
lifecyclePlanGroup =
  group
    "plan"
    "Plan lifecycle operations"
    "Read current lifecycle observations and decide the next action without making changes."
    [ leaf
        "reconcile"
        "Plan reconciliation for the selected deployment"
        "Read the same retained operation that control reconcile uses and identify outstanding observations or prerequisites."
        []
        [example ["plan", "reconcile"] "Inspect the next action for the selected control deployment."]
    , leaf
        "delete"
        "Plan deletion of the selected deployment's AWS resources"
        "Uses the same admission assessment as delete. Reports the intended scope, journal source, and any condition that prevents execution."
        []
        [example ["plan", "delete"] "Inspect the deletion decision for the selected deployment."]
    ]
    []
    []

vaultConfirmationParser :: Parser VaultOperationConfirmation
vaultConfirmationParser =
  VaultOperationConfirmation . Text.pack
    <$> strOption (long "generation" <> metavar "GENERATION" <> help "Original Vault storage generation")
    <*> ( Text.pack
            <$> strOption
              (long "operation-id" <> metavar "ID" <> help "Stable operation ID for this action and its retries")
        )

deleteServiceComponent :: String -> Either String ServicesCommand
deleteServiceComponent "redis" = Right (DeleteSelectedComponent RemoveLocalRedis)
deleteServiceComponent "websocket" = Right (DeleteSelectedComponent RemoveLocalWebsocket)
deleteServiceComponent _ = Left "Supported local component removals are redis and websocket"

restartServiceComponent :: String -> Either String ()
restartServiceComponent "registry" = Right ()
restartServiceComponent _ = Left "The supported local restart component is registry"

servicesGroup :: [String] -> CommandSpec
servicesGroup parents =
  group
    "services"
    "Inspect platform components"
    "Read the component catalog, deployment status and workload logs."
    ( [ leaf
          "list"
          "List the platform component catalog"
          "Print the component names, namespaces and image inputs defined by this build."
          []
          [example (serviceCommand ["list"]) "Show the available components and pinned images."]
      , leaf
          "status"
          "Observe the platform components of the selected deployment"
          "Observe each component with the selected deployment's cluster credential and report its readiness and desired selection."
          []
          [example (serviceCommand ["status"]) "Show platform component status for the selected deployment."]
      , leafWithArgs
          "logs"
          "Show recent logs of one platform component"
          "Read recent container logs for one component in the selected deployment."
          [argument "component" "COMPONENT" "A name from `prodbox services list`."]
          [optionalOption "tail" Nothing "INTEGER" "Lines per container, 1 to 1000 (default 50)"]
          [example (serviceCommand ["logs", "redis", "--tail", "20"]) "Show recent Redis logs."]
      ]
        ++ if parents == ["admin"] then maintenanceCommands else []
    )
    []
    []
 where
  serviceCommand suffix = parents ++ ("services" : suffix)
  maintenanceCommands =
    [ leaf
        "reconcile"
        "Reconcile the selected local application specification"
        "Requires an explicit selected configuration. Uses the same Authority operation and local reconciliation as prodbox reconcile --target local."
        []
        [example (serviceCommand ["reconcile"]) "Reconcile the selected local deployment."]
    , leafWithArgs
        "delete"
        "Remove a component from the selected local specification"
        "Requires an explicit selected configuration and confirmation. The retained Authority records the request before publication and confirms that the selected component's bound workloads are absent."
        [argument "component" "COMPONENT" "Component name (redis or websocket)."]
        [ (flagOption "yes" Nothing Nothing "Confirm removal from the selected specification")
            { required = True
            }
        ]
        [ example
            (serviceCommand ["delete", "redis", "--yes"])
            "Remove Redis from the selected local deployment."
        , example
            (serviceCommand ["delete", "websocket", "--yes"])
            "Remove websocket and its bound ingress resources."
        ]
    , leafWithArgs
        "restart"
        "Restart the selected local Registry"
        "Requires an explicit selected configuration. The Authority records the original pod identity and confirms its replacement under the same Registry Deployment and Service."
        [argument "component" "COMPONENT" "Component name (registry)."]
        [optionalOption "operation-id" Nothing "ID" "Resume or inspect the retained restart."]
        [example (serviceCommand ["restart", "registry"]) "Restart the selected Registry pod."]
    ]

adminGroup :: CommandSpec
adminGroup =
  group
    "admin"
    "Scoped maintenance"
    "Maintain services in the selected deployment."
    [ group
        "aws"
        "AWS maintenance"
        "Manage the selected deployment's AWS credentials and owned resources."
        [ group
            "credentials"
            "Generated AWS credential"
            "Observe, provision and retire the Lifecycle-provider credential. Verify elevated input through the same protected ingress used for provisioning."
            [ leaf
                "status"
                "Observe the AWS credential state"
                "Read the selected deployment's admission history from its Authority and report whether any AWS credential obligation exists. A deployment that never admitted a cloud capability has none. When this deployment recorded a generated credential, it also reads the Lifecycle-provider Target through the Authority-authenticated route and reports only the generation and Vault version of the material, or that the Target could not be observed; no value or commitment is ever shown."
                []
                [ example
                    ["admin", "aws", "credentials", "status"]
                    "Check whether this deployment holds AWS credential obligations."
                ]
            , leaf
                "verify"
                "Prove the elevated test credential"
                "Take the elevated credential through the ephemeral ingress (the safe test-secrets.dhall fixture, else the prompt) and make one read-only STS identity call. Reports the account and principal; stores nothing and changes no AWS resource."
                []
                [ example
                    ["admin", "aws", "credentials", "verify"]
                    "Confirm the fixture's elevated credential is accepted by AWS."
                ]
            , leaf
                "reconcile"
                "Create the generated AWS credential"
                "Test identities only, after `control services`, with a safe test-secrets.dhall fixture. Brings up the scope's registry, publishes the runtime image there and reads its digest back, deploys the Target Secret Agent and Authority Backup adapter, establishes the Authority backup (first-reconcile member zero, the first real AWS change) and installs the Lifecycle-provider credential through the attested Credential Provisioner, then reads it back from the Vault Target. The elevated credential comes through the same ephemeral ingress as `verify`, is never stored, and its IAM effects are real. A rerun is idempotent."
                []
                [ example
                    ["admin", "aws", "credentials", "reconcile"]
                    "Create the generated Lifecycle-provider credential for this deployment."
                ]
            , leaf
                "revoke"
                "Retire the generated AWS credential"
                "Test identities only. Revokes the Lifecycle-provider credential this deployment's reconcile installed, through the attested Credential Provisioner, and reads back that its IAM principal, role and Vault Target material are absent. This command retains the Authority backup principal and its S3 copy."
                []
                [ example
                    ["admin", "aws", "credentials", "revoke"]
                    "Retire the generated Lifecycle-provider credential."
                ]
            , leaf
                "privileges"
                "Check the generated credential's least privilege"
                "Test identities only, after `reconcile`. By default, asks IAM's policy simulator using the ephemeral elevated credential. With `--exercise`, reconciles the selected scope's Provider Worker and asks Lifecycle Authority to dispatch two fixed AWS reads through it. The Worker uses the generated role session to verify that it can list Route 53 hosted zones and that IAM refuses its request to list users. Both modes fail if a required observation cannot be made."
                [ flagOption
                    "exercise"
                    Nothing
                    Nothing
                    "Exercise the generated credential through the selected Authority and Provider Worker"
                ]
                [ example
                    ["admin", "aws", "credentials", "privileges"]
                    "Verify the generated credential holds exactly its intended privileges."
                , example
                    ["admin", "aws", "credentials", "privileges", "--exercise"]
                    "Exercise the generated credential through the selected deployment's Provider Worker."
                ]
            , leaf
                "policy"
                "Inspect the selected Provider policies"
                "Requires an explicit test deployment with --config. Verify the AWS account, then independently read the exact IAM user policy, role policy and trust for the recorded credential."
                []
                [example ["admin", "aws", "credentials", "policy"] "Read the recorded Provider policies in AWS."]
            ]
            []
            []
        , group
            "quotas"
            "Inspect or request the selected S3 account quota"
            "Use the AWS account verified against the selected deployment's retained Provider install."
            [ leaf
                "check"
                "Inspect the S3 general-purpose bucket quota"
                "Requires an explicit test deployment. Read the applied or default quota and the request history from the selected AWS account."
                []
                [example ["admin", "aws", "quotas", "check"] "Read the selected account's S3 quota."]
            , leaf
                "request"
                "Reconcile the S3 general-purpose bucket quota"
                "Requires an explicit test deployment. Run the closed, attested request through the retained Authority. An increase is requested only when the observed account quota is below the desired value. The default target is one bucket."
                [optionalOption "desired" Nothing "BUCKETS" "Required quota for the selected S3 workload"]
                [ example
                    ["admin", "aws", "quotas", "request", "--desired", "1"]
                    "Reconcile the quota required for one bucket."
                ]
            , leaf
                "status"
                "Read S3 quota request status"
                "Requires an explicit test deployment. Independently read the provider-authored request history of the delivered quota."
                []
                [ example
                    ["admin", "aws", "quotas", "status"]
                    "Read current request status for the selected account's S3 quota."
                ]
            ]
            []
            []
        , group
            "stack"
            "Scoped AWS resources"
            "Manage cloud families owned by the selected Authority."
            [ group
                "storage-canary"
                "Owned S3 storage canary"
                "Select a test deployment with --config. Manage its exact S3 bucket, sample versions and delete marker."
                [ leaf
                    "status"
                    "Observe the storage-canary state"
                    "Read the selected Authority's canary binding and observe its S3 state when the Provider credential is active."
                    []
                    [ example ["admin", "aws", "stack", "storage-canary", "status"] "Read the owned storage-canary state."
                    ]
                , leaf
                    "reconcile"
                    "Reconcile the owned storage canary"
                    "After scoped credential reconciliation, create or recover the selected bucket and verify versioning, sample contents and the delete marker."
                    []
                    [ example
                        ["admin", "aws", "stack", "storage-canary", "reconcile"]
                        "Create or resume the selected storage canary."
                    ]
                , leaf
                    "delete"
                    "Delete the owned storage canary"
                    "Requires --yes. Retire the selected bucket, its versions, delete markers and unfinished multipart uploads. Keep the cleanup result with the Authority."
                    [(flagOption "yes" Nothing Nothing "Confirm storage-canary deletion") {required = True}]
                    [ example
                        ["admin", "aws", "stack", "storage-canary", "delete", "--yes"]
                        "Retire the selected storage canary."
                    ]
                ]
                []
                []
            ]
            []
            []
        , group
            "recovery"
            "Recover a recorded AWS operation"
            "Review and resume an exact pending operation from the selected Authority."
            [ group
                "plan"
                "Inspect a recovery plan"
                "Read the pending operation and its confirmation digest."
                [ leaf
                    "storage-canary"
                    "Read the pending storage-canary recovery plan"
                    "Report the retained scope, operation, action and its confirmation digest."
                    []
                    [ example
                        ["admin", "aws", "recovery", "plan", "storage-canary"]
                        "Inspect the pending storage-canary operation."
                    ]
                ]
                []
                []
            , group
                "apply"
                "Resume a confirmed recovery plan"
                "Recheck the retained plan and resume the same operation."
                [ leaf
                    "storage-canary"
                    "Resume the pending storage-canary operation"
                    "Requires --yes and the exact digest of the current plan. Re-observes S3 through the selected deployment's Provider Worker."
                    [ requiredOption "plan-digest" Nothing "SHA256" "Digest from the current storage-canary recovery plan"
                    , (flagOption "yes" Nothing Nothing "Confirm resuming the recorded operation") {required = True}
                    ]
                    [ example
                        (["admin", "aws", "recovery", "apply", "storage-canary", "--yes", "--plan-digest", replicate 64 'a'])
                        "Resume the confirmed storage-canary operation."
                    ]
                ]
                []
                []
            ]
            []
            []
        ]
        []
        []
    , servicesGroup ["admin"]
    , group
        "vault"
        "Vault maintenance"
        "Use the selected control plane's Bootstrap Broker."
        [ leaf
            "status"
            "Observe scoped Vault state"
            "Read the selected Vault's storage generation and recovery state through its Bootstrap Broker."
            []
            [example ["admin", "vault", "status"] "Read the Vault generation before maintenance."]
        , leaf
            "rotate-unlock-bundle"
            "Rotate the selected Vault unlock bundle"
            "Confirm the original Vault storage generation and reuse the same operation ID when retrying. Both passwords are read at the prompt."
            vaultConfirmationOptions
            [ example
                (["admin", "vault", "rotate-unlock-bundle"] ++ vaultConfirmationExample)
                "Rotate the scoped unlock bundle."
            ]
        , leafWithArgs
            "rotate-transit-key"
            "Rotate an allowlisted Vault Transit key"
            "Confirm the original Vault storage generation and reuse the same operation ID when retrying."
            [argument "key" "KEY" "The name of a compiled allowlisted Transit key."]
            vaultConfirmationOptions
            [ example
                (["admin", "vault", "rotate-transit-key", "prodbox-active-config"] ++ vaultConfirmationExample)
                "Rotate the scoped Transit key."
            ]
        , leaf
            "reset-ambiguous-initialization"
            "Recover from an ambiguous Vault initialization"
            "Confirm the original storage generation and use its audited recovery action. This requires the original operation ID on retry."
            ( vaultConfirmationOptions
                ++ [ (flagOption "yes" Nothing Nothing "Confirm replacement of the original storage generation")
                       { required = True
                       }
                   ]
            )
            [ example
                (["admin", "vault", "reset-ambiguous-initialization"] ++ vaultConfirmationExample ++ ["--yes"])
                "Recover the confirmed ambiguous Vault generation."
            ]
        , group
            "pki"
            "Vault PKI"
            "Observe PKI or issue a short-lived certificate in a test deployment."
            [ leaf
                "status"
                "Observe scoped Vault PKI"
                "Read the selected Broker's latest PKI baseline observation."
                []
                [ example ["admin", "vault", "pki", "status"] "Observe Vault PKI through the selected control plane."
                ]
            , leaf
                "issue-test-cert"
                "Issue a short-lived test certificate"
                "Use the bounded PKI test role in the selected test deployment."
                []
                [example ["admin", "vault", "pki", "issue-test-cert"] "Issue the short-lived PKI test certificate."]
            ]
            []
            []
        ]
        []
        []
    ]
    []
    []
 where
  vaultConfirmationOptions =
    [ requiredOption "generation" Nothing "GENERATION" "Original Vault storage generation"
    , requiredOption "operation-id" Nothing "ID" "Stable operation ID for this action and its retries"
    ]
  vaultConfirmationExample = ["--generation", "vault-store-test-generation", "--operation-id", "vault-change-1"]

operationsGroup :: CommandSpec
operationsGroup =
  group
    "operations"
    "Inspect and recover retained lifecycle operations"
    "Use the selected deployment's current control and management restore operations and Authority admission history."
    [ leaf
        "list"
        "List recorded operations in the selected scope"
        "Show the current control operation, any pending management restore and the fresh Authority admission verdict."
        []
        [example ["operations", "list"] "Read the selected deployment's current operations."]
    , operationLeaf
        "show"
        "Show a recorded operation"
        "Read the exact current control or pending management restore ID."
    , operationLeaf
        "resume"
        "Resume a recorded operation"
        "Reuse the original kind operation and deadline or resume the pending management restore with its verified backup."
    , operationLeaf
        "cancel"
        "Record cancellation before publication"
        "Cancel an owner-first control operation when a send attempt is independently excluded. A possible send requires settlement."
    ]
    []
    []
 where
  operationLeaf leafName synopsis details =
    leafWithArgs
      leafName
      synopsis
      details
      [argument "id" "ID" "Exact retained operation identifier."]
      []
      [example ["operations", leafName, replicate 32 'a'] synopsis]

nukeLeaf :: CommandSpec
nukeLeaf =
  leaf
    "nuke"
    "Total teardown of every prodbox-owned AWS resource (operator-only)"
    ( "The only sanctioned total-decommission path. It executes an "
        ++ "Authority-authenticated manifest through the exact exported runner "
        ++ "and an acknowledged external receipt; apply fails closed unless the "
        ++ "complete production node registry is installed. TTY-only; refuses "
        ++ "non-interactive contexts. Requires the typed confirmation literal "
        ++ "`NUKE EVERYTHING`; no `--yes` shorthand. `--dry-run` renders the "
        ++ "protocol without mutating any state."
    )
    [ flagOption "dry-run" Nothing Nothing "Render the teardown plan without mutating state"
    , optionalOption "plan-file" Nothing "PATH" "Write the rendered plan to a file"
    , optionalOption
        "receipt"
        Nothing
        "ABSOLUTE_PATH"
        "External durable receipt path (required for apply; optional for --dry-run)"
    , optionalOption
        "local-data"
        Nothing
        "retain|delete"
        "Explicit disposition of the retained local data root (required for apply; optional for --dry-run)"
    ]
    [ example ["nuke", "--dry-run"] "Render the total-teardown plan."
    , example
        [ "nuke"
        , "--receipt"
        , "/operator/decommission/prodbox.receipt"
        , "--local-data"
        , "delete"
        ]
        "Run with an operator-owned receipt outside every deletion root."
    ]

-- | @prodbox dev ...@ — developer + CI tooling, regrouped (Phase 5):
-- @dev check@ (was @check-code@), @dev lint ...@ (was @lint ...@),
-- @dev docs ...@ (was @docs ...@), and @dev tla-check@ (was @tla-check@).
devGroup :: CommandSpec
devGroup =
  group
    "dev"
    "Developer and CI tooling"
    "Local development and CI commands: the canonical quality gate, lint surfaces, generated-docs maintenance, and TLA+ checks."
    [ leaf
        "check"
        "Run policy, lint, and type checks"
        "Run the canonical quality gate."
        []
        [example ["dev", "check"] "Run the canonical quality gate."]
    , group
        "config"
        "Generate mounted role configuration"
        "Generate non-secret role configuration from the selected deployment."
        [ leafWithArgs
            "gateway"
            "Generate the selected local Gateway configuration"
            "Requires the retained deployment's explicit selected configuration. The destination must be a new file in an operator-owned directory."
            [argument "output-path" "OUTPUT_PATH" "New path for the Gateway Dhall file."]
            [optionalOption "node-id" Nothing "NODE_ID" "Require this identity in the selected local topology."]
            [ example
                ["dev", "config", "gateway", "gateway.dhall"]
                "Write the role configuration for the selected Gateway."
            ]
        ]
        []
        []
    , group
        "lint"
        "Doctrine lint surfaces"
        "Run doctrine-owned lint surfaces."
        [ leaf
            "all"
            "Run every lint surface"
            "Run every doctrine-owned lint surface."
            []
            [example ["dev", "lint", "all"] "Run every doctrine-owned lint surface."]
        , leaf
            "files"
            "Run repository-policy lint checks"
            "Check forbidden paths and library-first policy invariants."
            [flagOption "write" Nothing Nothing "Rewrite the target surface instead of only checking for drift"]
            [example ["dev", "lint", "files"] "Run repository-policy lint checks."]
        , leaf
            "docs"
            "Check generated documentation sections"
            "Check or rewrite marker-delimited documentation sections."
            [flagOption "write" Nothing Nothing "Rewrite the generated documentation sections"]
            [example ["dev", "lint", "docs"] "Check generated documentation sections for drift."]
        , leaf
            "haskell"
            "Run Haskell formatter and lint checks"
            "Run the formatter, hlint, and cabal-format consistency checks."
            [flagOption "write" Nothing Nothing "Rewrite Haskell formatting surfaces in place"]
            [example ["dev", "lint", "haskell"] "Run Haskell formatter and lint checks."]
        , leaf
            "chart"
            "Run Helm chart structural lint checks"
            "Run the Helm chart structural invariants linter."
            []
            [example ["dev", "lint", "chart"] "Run the Helm chart structural invariants linter."]
        ]
        []
        [example ["dev", "lint", "all"] "Run every doctrine-owned lint surface."]
    , group
        "docs"
        "Generated-documentation maintenance"
        "Check or regenerate marker-delimited documentation sections."
        [ leaf
            "check"
            "Check generated docs for drift"
            "Check marker-delimited documentation sections for drift."
            []
            [example ["dev", "docs", "check"] "Fail when generated documentation has drifted."]
        , leaf
            "generate"
            "Regenerate generated docs"
            "Rewrite marker-delimited documentation sections from their renderers."
            []
            [example ["dev", "docs", "generate"] "Regenerate marker-delimited documentation sections."]
        ]
        []
        [example ["dev", "docs", "check"] "Check generated documentation sections for drift."]
    , leaf
        "tla-check"
        "Run TLA+ checks"
        "Run the TLA+ model checks."
        []
        [example ["dev", "tla-check"] "Run the TLA+ model checks."]
    ]
    []
    [example ["dev", "check"] "Run the canonical quality gate."]

commandsLeaf :: CommandSpec
commandsLeaf =
  leaf
    "commands"
    "Render the command registry"
    "Render the command registry in plain text, tree, or JSON form."
    [ flagOption "tree" Nothing Nothing "Render the command registry as a tree"
    , flagOption "json" Nothing Nothing "Render the command registry as JSON"
    ]
    [ example ["commands"] "Render the command registry in plain-text form."
    , example ["commands", "--tree"] "Render the command registry as a tree."
    , example ["commands", "--json"] "Render the command registry as JSON."
    ]

helpLeaf :: CommandSpec
helpLeaf =
  leafWithArgs
    "help"
    "Render help for a command path"
    "Render detailed help for a registered command path."
    [repeatableArgument "command-path" "COMMAND_PATH" "Command path segments to render help for"]
    []
    [example ["help", "charts", "reconcile"] "Render detailed help for `prodbox charts reconcile`."]
