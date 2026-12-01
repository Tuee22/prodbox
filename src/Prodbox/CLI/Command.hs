module Prodbox.CLI.Command
  ( AdminActionCommand (..)
  , AwsAuditStack (..)
  , AwsCommand (..)
  , AwsTeardownFlags (..)
  , BootstrapBrokerCommand (..)
  , BrokerLaunchOptions (..)
  , ControlPlaneLaunchOptions (..)
  , CredentialProvisionerCommand (..)
  , CredentialProvisionerIngressSchema (..)
  , PulumiResiduePolicy (..)
  , ChartsCommand (..)
  , buildPlan
  , CommandListingFormat (..)
  , DnsCommand (..)
  , DocsCommand (..)
  , DaemonLaunchOptions (..)
  , DaemonStatusOptions (..)
  , EdgeCommand (..)
  , FederationRegisterOptions (..)
  , GatewayCommand (..)
  , CommandRequest (..)
  , ConfigCommand (..)
  , CoverageFlags (..)
  , HostCommand (..)
  , HostFitMode (..)
  , IntegrationSuite (..)
  , ClusterK8sCommand (..)
  , LintCommand (..)
  , NativeCommand (..)
  , NukeOptions (..)
  , NukeLocalDataDisposition (..)
  , OperationCommand (..)
  , parseNukeLocalDataDisposition
  , Plan (..)
  , PolicyTier (..)
  , AwsStackCommand (..)
  , AdoptableLegacyStack (..)
  , PerRunPruneTarget (..)
  , ClusterCommand (..)
  , Rke2DeleteFlags (..)
  , PlanOptions (..)
  , runPlanWithOptions
  , TestCommand (..)
  , TestScope (..)
  , UsersCommand (..)
  , UsersListStatus (..)
  , VaultCommand (..)
  , VaultMaintenanceCommand (..)
  , VaultOperationConfirmation (..)
  , VaultPkiCommand (..)
  , AwsCredentialsCommand (..)
  , ServicesCommand (..)
  , WorkloadCommand (..)
  , WorkloadOptions (..)
  , validateCoverage
  )
where

import Data.Text (Text)
import Prodbox.Bootstrap.Broker.SecretWorker (SecretWorkerOperation)
import Prodbox.CLI.Output (writeOutput)
import Prodbox.ControlPlane.TargetSecretWorkerRuntime
  ( TargetSecretWorkerOptions
  )
import Prodbox.Lifecycle.AdminAction.Runner
  ( AdminActionRunnerOptions
  )
import Prodbox.Lifecycle.AwsRemedy (AwsStackTarget)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminWorker
  ( AwsAdminWorkerOptions
  )
import Prodbox.Lifecycle.CredentialProvisioner.ExternalMaterialWorker
  ( ExternalMaterialWorkerOptions
  )
import Prodbox.Lifecycle.ProviderWorker.ProviderWork (ProviderNetworkPurgeMode)
import Prodbox.Lifecycle.Teardown.LegacyAdoptionLane
  ( AdoptableLegacyStack (..)
  )
import Prodbox.Runtime.Role (RuntimeRole)
import Prodbox.Subprocess.HostControllerArguments (HostControllerArguments)
import Prodbox.Substrate (Substrate (..))
import System.Exit
  ( ExitCode (ExitSuccess)
  )

data CommandRequest
  = RunNative NativeCommand
  | RunControlStatus
  | RunControlLifecycleStatus
  | RunLifecycleStatus
  | RunPlanDelete
  | RunPlanReconcile
  | RunOperations !OperationCommand
  | RunScopedVaultPki !VaultPkiCommand
  | RunAwsCredentials !AwsCredentialsCommand
  | RunServices !ServicesCommand
  | RunScopedVaultMaintenance !VaultMaintenanceCommand
  | RunOrdinaryDelete
  | RunControlAuthorityDeploy
  | RunControlTargetAgentDeploy
  | RunControlAuthorityBackupDeploy
  | RunControlPlan
  | RunControlReconcile
  | RunControlServices
  | RunControlUnlock
  | RunControlProtectedUnlock
  | RunControlVaultStatus
  | RunControlBrokerInit
  | RunControlBrokerUnseal
  | RunControlBrokerBaseline
  | RunControlBackup
  | RunControlRestore String
  | RunControlDelete
  | RunControlArtifactImport String FilePath
  | RunControlArtifactDiscard String
  | RunControlInspectNodeArchive
  | RunControlInspectImageAttempt String
  | RunInternalKindController [String]
  | RunInternalKindFamilyController !HostControllerArguments
  | RunTestList
  | RunTestStatus String
  | RunTestCleanup String
  | ShowCommands CommandListingFormat
  | ShowHelp [String]
  deriving (Eq, Show)

data OperationCommand
  = ListOperations
  | ShowOperation !String
  | ResumeOperation !String
  | CancelOperation !String
  deriving (Eq, Show)

data VaultPkiCommand = ObserveVaultPki | IssueVaultTestCertificate
  deriving (Eq, Show)

-- | Read-only view of the generated operational AWS credential. Creating,
-- revoking and showing its scoped policy need the elevated ingress and the
-- Provisioner, which are not delivered yet, so those verbs are not offered.
data AwsCredentialsCommand
  = ObserveAwsCredentials
  | VerifyAwsCredentials
  | ReconcileAwsCredentials
  | RevokeAwsCredentials
  deriving (Eq, Show)

-- | Diagnostics for the platform components. Only the catalog listing exists;
-- desired-state reconcile and delete need the specification and Authority
-- request path and are not offered.
data ServicesCommand = ListServices | ObserveServices | ServicesLogs !String !Int
  deriving (Eq, Show)

data VaultOperationConfirmation = VaultOperationConfirmation
  { vaultConfirmationGeneration :: !Text
  , vaultConfirmationOperation :: !Text
  }
  deriving (Eq, Show)

data VaultMaintenanceCommand
  = ObserveScopedVault
  | RotateScopedUnlockBundle !VaultOperationConfirmation
  | RotateScopedTransitKey !Text !VaultOperationConfirmation
  | ResetScopedVaultInitialization !VaultOperationConfirmation
  deriving (Eq, Show)

data CommandListingFormat
  = CommandsPlain
  | CommandsTree
  | CommandsJson
  deriving (Eq, Show)

data NativeCommand
  = NativeAdminAction AdminActionCommand
  | NativeAws AwsCommand
  | NativeBootstrapBroker BootstrapBrokerCommand
  | NativeControlPlane RuntimeRole ControlPlaneLaunchOptions
  | NativeCredentialProvisioner CredentialProvisionerCommand
  | NativeCharts ChartsCommand
  | NativeDevCheck
  | NativeConfig ConfigCommand
  | NativeDns DnsCommand
  | NativeDevDocs DocsCommand
  | NativeEdge EdgeCommand
  | NativeGateway GatewayCommand
  | NativeHost HostCommand
  | NativeRpcBirthController !HostControllerArguments
  | NativeClusterK8s ClusterK8sCommand
  | NativeDevLint LintCommand
  | -- | Sprint 4.13: total teardown command. TTY-only, no @--yes@,
    -- typed-confirmation literal. Carries a 'NukeOptions' for the
    -- @--dry-run@ / @--plan-file@ flags but no other arguments.
    NativeNuke NukeOptions
  | NativeAwsStack AwsStackCommand
  | NativeCluster ClusterCommand
  | NativeTest TestCommand
  | NativeDevTla
  | NativeUsers UsersCommand
  | NativeVault VaultCommand
  | NativeWorkload WorkloadCommand
  deriving (Eq, Show)

-- | Internal executable surface of the attested one-shot Admin Action Job.
-- The action, operation identity, deadline, and downward-API/token paths are
-- immutable metadata projected from the signed permit; credentials remain on
-- bounded stdin and are not representable here.
data AdminActionCommand
  = AdminActionRun !AdminActionRunnerOptions !PlanOptions
  deriving (Eq, Show)

-- | Options for @prodbox nuke@. Duplicated here rather
-- than imported from "Prodbox.CLI.Nuke" so the command record and
-- the optparse-applicative parser surface live in the same module
-- as every other command.
data NukeOptions = NukeOptions
  { nukeDryRun :: Bool
  , nukePlanFile :: Maybe FilePath
  , nukeReceiptPath :: Maybe FilePath
  , nukeLocalDataDisposition :: Maybe NukeLocalDataDisposition
  -- ^ Sprint 4.85: the operator's explicit retain-or-delete decision for the
  -- retained local data root. It is 'Nothing' only so @--dry-run@ can render
  -- the plan without one; apply refuses without it rather than defaulting,
  -- because either default silently decides the fate of the retained data.
  }
  deriving (Eq, Show)

-- | The parsed @--local-data@ argument. It is a distinct type from the
-- lifecycle-owned decision so the CLI surface does not import decommission
-- internals; 'Prodbox.CLI.Nuke' maps it across exactly once.
data NukeLocalDataDisposition
  = NukeRetainLocalData
  | NukeDeleteLocalData
  deriving (Bounded, Enum, Eq, Ord, Show)

-- | Parse the operator-typed value. Total over the closed argument universe,
-- so an unrecognized value is a refusal rather than a silent default.
parseNukeLocalDataDisposition :: String -> Either String NukeLocalDataDisposition
parseNukeLocalDataDisposition value = case value of
  "retain" -> Right NukeRetainLocalData
  "delete" -> Right NukeDeleteLocalData
  _ ->
    Left
      ( "invalid --local-data value `"
          ++ value
          ++ "`; expected exactly `retain` or `delete`"
      )

data ChartsCommand
  = ChartsList
  | ChartsStatus String
  | ChartsDeploy String Substrate PlanOptions
  | ChartsDelete String Substrate Bool PlanOptions
  deriving (Eq, Show)

data HostCommand
  = HostEnsureTools
  | HostCheckSesReadiness
  | HostCheckPorts
  | HostInfo
  | HostFirewallGatewayRestrict Int
  | HostFirewallGatewayUnrestrict Int
  | EdgeStatusCommand Substrate
  deriving (Eq, Show)

data DnsCommand
  = DnsCheck
  deriving (Eq, Show)

-- | The public-edge surface (Route 53 DNS + ZeroSSL TLS). 'EdgeReconcile'
-- is the AWS-gated edge-only reconcile (the same plan @cluster reconcile
-- --with-edge@ appends); it fails fast naming @prodbox aws setup@ when
-- operational @aws.*@ is empty. @edge status@ reuses the existing
-- public-edge readiness check via 'EdgeStatusCommand'.
data EdgeCommand
  = EdgeReconcile PlanOptions
  deriving (Eq, Show)

-- | Sprint 1.36: the in-cluster Vault lifecycle surface. 'VaultStatus' probes
-- seal state; the mutating subcommands drive init / proven-ambiguity reset /
-- unseal / seal / reconcile / key rotation / PKI inspection through the Vault
-- CLI handlers. The reset Boolean is the load-bearing @--yes@ confirmation.
-- 'VaultRotateTransitKey' carries the Transit key name.
data VaultCommand
  = VaultStatus
  | VaultInit
  | VaultResetAmbiguousInitialization Bool
  | VaultUnseal
  | VaultSeal
  | VaultReconcile
  | VaultRotateUnlockBundle
  | VaultRotateTransitKey String
  | VaultPkiStatus
  | VaultPkiIssueTestCert
  deriving (Eq, Show)

-- | The closed executable surface for the dedicated pre-Vault Bootstrap
-- Broker.  The mounted role config is always selected explicitly; there is no
-- repository-config or environment fallback.
data BootstrapBrokerCommand
  = BootstrapBrokerStart BrokerLaunchOptions
  | BootstrapBrokerSecretWorker SecretWorkerOperation FilePath
  deriving (Eq, Show)

data BrokerLaunchOptions = BrokerLaunchOptions
  { brokerConfigPath :: FilePath
  , brokerPlanOptions :: PlanOptions
  }
  deriving (Eq, Show)

data ControlPlaneLaunchOptions = ControlPlaneLaunchOptions
  { controlPlaneConfigPath :: FilePath
  , controlPlanePlanOptions :: PlanOptions
  }
  deriving (Eq, Show)

-- | Closed one-shot ingress inventory. Each constructor has a distinct
-- command payload and parser branch; no argv value can select a Vault path or
-- generic material decoder.
data CredentialProvisionerIngressSchema
  = CredentialProvisionerAwsAdmin
  | CredentialProvisionerExternalAcmeEab
  deriving (Eq, Show)

data CredentialProvisionerCommand
  = CredentialProvisionerExternalAcmeEabRun
      !ExternalMaterialWorkerOptions
      !PlanOptions
  | CredentialProvisionerAwsAdminRun
      !AwsAdminWorkerOptions
      !PlanOptions
  | CredentialProvisionerTargetWorker
      !TargetSecretWorkerOptions
      !PlanOptions
  deriving (Eq, Show)

data DaemonLaunchOptions = DaemonLaunchOptions
  { daemonConfigPath :: Maybe FilePath
  , daemonPlanOptions :: PlanOptions
  }
  deriving (Eq, Show)

data DaemonStatusOptions = DaemonStatusOptions
  { daemonStatusConfigPath :: Maybe FilePath
  }
  deriving (Eq, Show)

data GatewayCommand
  = GatewayDaemonCommand DaemonLaunchOptions
  | GatewayStatusCommand DaemonStatusOptions
  | GatewayConfigGen FilePath String
  deriving (Eq, Show)

data WorkloadOptions = WorkloadOptions
  { workloadConfigPath :: Maybe FilePath
  }
  deriving (Eq, Show)

data WorkloadCommand
  = WorkloadStart WorkloadOptions
  deriving (Eq, Show)

data ClusterK8sCommand
  = K8sHealth
  | K8sWait Int [String]
  | K8sLogs [String] Int
  deriving (Eq, Show)

data ConfigCommand
  = ConfigSetup PlanOptions
  | ConfigSetupFreshTest PlanOptions
  | ConfigShow
  | ConfigValidate
  | -- | Sprint 7.17: regenerate the committed Dhall schema files
    -- (@prodbox-config-types.dhall@ + @test-secrets-types.dhall@) from the
    -- Haskell source of truth.
    ConfigSchema
  | -- | Sprint 7.25: NON-INTERACTIVELY generate the repo-root @prodbox.dhall@
    -- from the Haskell-default non-secret config ('defaultConfigFile') when it
    -- is absent. The binary-generated, non-secret Tier-0 file the test harness
    -- (and operators bringing a cluster up headlessly) use instead of relying on
    -- any fail-fast-removed default fallback. Idempotent: leaves an existing
    -- file unchanged. Sprint 1.73: the 'HostFitMode' selects whether the emitted
    -- @host_capacity@ is fitted to the observed machine or the portable default.
    ConfigGenerate HostFitMode
  deriving (Eq, Show)

-- | Sprint 1.73: whether @prodbox config generate@ derives a host-fitting
-- @host_capacity@ from the observed machine (@df@ / @nproc@ / procfs meminfo),
-- or emits the portable Haskell-default capacity. The default is
-- 'FitObservedHost' so an operator generating on their deploy host gets a config
-- that clears the reconcile-time observed-host check; @--portable@ selects
-- 'PortableDefault' for host-agnostic generation (the image build, whose baked
-- config is overwritten from the ConfigMap at runtime).
-- See resource_scaling_doctrine.md at 583443f, section 2B.
data HostFitMode
  = FitObservedHost
  | PortableDefault
  deriving (Eq, Show)

data PolicyTier
  = PolicyCore
  | PolicyFull
  deriving (Eq, Show)

data UsersListStatus
  = UsersAll
  | UsersVerified
  | UsersUnverified
  deriving (Eq, Show)

data UsersCommand
  = UsersInvite String (Maybe String) PlanOptions
  | UsersList UsersListStatus
  | UsersRevoke String Bool PlanOptions
  deriving (Eq, Show)

data AwsCommand
  = AwsPolicy PolicyTier
  | AwsSetup PolicyTier PlanOptions
  | AwsTeardown PlanOptions AwsTeardownFlags
  | AwsCheckQuotas
  | AwsRequestQuotas PolicyTier
  | AwsReapTestEbs Bool
  | -- | Sprint 4.110: the provider-enumerated inventory of one stack's declared
    -- field (both stacks when none is named), or the same reads as a read-only
    -- script.
    AwsAudit (Maybe AwsAuditStack) Bool
  deriving (Eq, Show)

-- | The stacks @prodbox aws audit@ reads. The per-run subzone is audited by its
-- hosted-zone id, which only the stack records, so it has no selector here.
data AwsAuditStack
  = AwsAuditEks
  | AwsAuditTest
  deriving (Eq, Show, Enum, Bounded)

-- | Operator-facing flags on @prodbox aws teardown@. Sprint 7.7
-- replaced the single @--allow-pulumi-residue@ Bool with a tri-state
-- 'PulumiResiduePolicy' that also exposes @--destroy-pulumi-residue@.
-- The two CLI flags are mutually exclusive at parse time.
data AwsTeardownFlags = AwsTeardownFlags
  { teardownResiduePolicy :: PulumiResiduePolicy
  }
  deriving (Eq, Show)

-- | Sprint 7.7 — operator-facing teardown residue policy. Maps onto two
-- mutually-exclusive CLI flags plus one harness-internal mode. The
-- enum lives in 'Prodbox.CLI.Command' (next to 'AwsTeardownFlags') and
-- is re-exported from 'Prodbox.Aws' for call sites that import the
-- teardown machinery from there.
--
-- * 'RefuseOnAnyResidue' — default. Operator-driven @prodbox aws teardown@
--   without flags. If any Pulumi stack reports live resources, refuse to
--   delete the operational IAM user and emit an actionable message.
-- * 'DestroyPulumiResidueFirst' — operator-driven via
--   @--destroy-pulumi-residue@. Run @prodbox aws stack \<stack> destroy --yes@
--   for each live stack (per-run AND long-lived) in canonical order, then
--   proceed with the IAM teardown. Long-lived 'aws-ses' destruction
--   emits a stderr warning about SES re-verify + S3 bucket cooldown.
-- * 'AcceptOrphanResidue' — operator-driven via @--allow-pulumi-residue@.
--   Operator-acknowledged orphan: proceed even when stacks are alive.
-- * 'BypassPerRunResidueOnly' — harness-internal only, never CLI-settable.
--   End-of-run @runAwsIamHarnessTeardown@ semantics: bypass per-run
--   stack residue (which the postflight destroys in the same unwind)
--   but still refuse on long-lived shared infrastructure ('aws-ses')
--   so the operator keeps operational @aws.*@ available to destroy it.
-- * 'BypassAllResidueForHarnessRefresh' — harness-internal only, never
--   CLI-settable. Start-of-run @runAwsIamHarnessSetup@ preflight
--   semantics: the preflight is a transient @aws.*@ refresh that
--   immediately re-materializes @aws.*@ from
--   @aws_admin_for_test_simulation.*@ in the same function call, so
--   neither per-run nor long-lived residue strands anything. Refusal
--   on long-lived residue here would block every test-harness run
--   because @aws-ses@ is the intended steady state.
-- * 'BypassPerRunResidueForHarnessRefresh' — Sprint 7.34, harness-internal
--   only, never CLI-settable. End-of-run @runAwsIamHarnessTeardown@ postflight
--   semantics: it clears operational @aws.*@ unconditionally (per-run residue
--   is reconciled first by the descriptor-bound lifecycle cleanup client and never strands
--   @aws.*@ — the Sprint 7.9 stranding fix is retained), but it is
--   PER-RUN-SCOPED: unlike 'BypassAllResidueForHarnessRefresh' it does not
--   authorize destroying long-lived cross-substrate residue (@aws-ses@ / the
--   retained @public-edge-tls@ certificate), restoring the long-lived
--   protection ('residuePolicyProtectsLongLived'). This closes the policy half
--   of the @F-SES@ class from @LCPC-2026-07-11@: the postflight is structurally
--   unable to destroy the retained @aws-ses@ stack.
data PulumiResiduePolicy
  = RefuseOnAnyResidue
  | DestroyPulumiResidueFirst
  | AcceptOrphanResidue
  | BypassPerRunResidueOnly
  | BypassAllResidueForHarnessRefresh
  | BypassPerRunResidueForHarnessRefresh
  deriving (Eq, Show)

data AwsStackCommand
  = PulumiEksResources PlanOptions
  | PulumiStackDiff AwsStackTarget
  | PulumiEksPurgeDependents ProviderNetworkPurgeMode
  | PulumiEksDestroy Bool PlanOptions
  | PulumiTestResources PlanOptions
  | PulumiTestDestroy Bool PlanOptions
  | PulumiAwsSubzoneResources PlanOptions
  | PulumiAwsSubzoneDestroy Bool PlanOptions
  | PulumiAwsSesResources PlanOptions
  | PulumiAwsSesDestroy Bool PlanOptions
  | -- | Sprint 4.10 operator-interactive command: migrate the
    -- @aws-ses@ stack's Pulumi state from the in-cluster MinIO backend
    -- onto the dedicated long-lived S3 bucket named by
    -- @pulumi_state_backend@ in @prodbox.dhall@. Idempotent;
    -- no-op if the stack already lives in the long-lived backend.
    -- TTY-only; refuses non-interactive contexts.
    PulumiAwsSesMigrateBackend PlanOptions
  | -- | Sprint 7.22: recovery command that clears a genuinely-corrupt (or
    -- empty) per-run encrypted Pulumi checkpoint from the Model-B object
    -- store so a cluster carrying stale corrupt checkpoints can converge.
    -- Observes the checkpoint first and refuses to prune a valid (present)
    -- one. The 'Bool' is the @--yes@ confirmation. Per-run stacks only;
    -- a corrupt long-lived @aws-ses@ checkpoint always refuses.
    PulumiPruneCorruptCheckpoint PerRunPruneTarget Bool
  | -- | Render the bounded legacy-adoption candidate plan for a per-run stack
    -- and report its digest. Read-only: it observes the closed registry-derived
    -- family through the Provider\'s read-only capability, mints no permit,
    -- commits nothing, and mutates nothing.
    PulumiAdoptLegacyPlan AdoptableLegacyStack
  | -- | Re-observe, re-render, and adopt the per-run stack under the exact plan
    -- digest the operator confirms. The 'Text' is that digest; the 'Bool' is
    -- @--yes@. A digest that does not match the plan this pass renders refuses,
    -- which is what makes the confirmation a statement about the present
    -- candidate set rather than about a document that has since gone stale.
    PulumiAdoptLegacyApply AdoptableLegacyStack Text Bool
  deriving (Eq, Show)

-- | Sprint 7.22: which per-run stack's corrupt checkpoint to prune.
data PerRunPruneTarget
  = PrunePerRunEks
  | PrunePerRunSubzone
  | PrunePerRunTest
  deriving (Eq, Show)

data Rke2DeleteFlags = Rke2DeleteFlags
  { rke2DeleteYes :: Bool
  , rke2DeleteCascade :: Bool
  }
  deriving (Eq, Show)

data ClusterCommand
  = Rke2Status
  | Rke2Start
  | Rke2Stop
  | Rke2Restart
  | -- | @Bool@ is @--with-edge@: also reconcile the AWS-gated public edge
    -- (Route 53 DNS + ZeroSSL TLS). Bare reconcile is local-only and needs
    -- no operational @aws.*@.
    Rke2Reconcile PlanOptions Bool
  | Rke2Delete Rke2DeleteFlags PlanOptions
  | Rke2FederationRegister String FederationRegisterOptions
  | Rke2Logs (Maybe Int)
  deriving (Eq, Show)

data FederationRegisterOptions = FederationRegisterOptions
  { federationRegisterPlanOptions :: PlanOptions
  , federationRegisterChildVaultAddress :: Maybe String
  , federationRegisterChildKubeconfig :: Maybe FilePath
  , federationRegisterChildEndpoints :: [(String, String)]
  , federationRegisterChildKubeconfigReference :: Maybe String
  , federationRegisterChildAccountId :: Maybe String
  , federationRegisterChildPulumiStacks :: [(String, String)]
  }
  deriving (Eq, Show)

data PlanOptions = PlanOptions
  { dryRun :: Bool
  , planFile :: Maybe FilePath
  }
  deriving (Eq, Show)

data Plan payload = Plan
  { planPayload :: payload
  , planRendered :: String
  }
  deriving (Eq, Show)

buildPlan :: (payload -> String) -> payload -> Plan payload
buildPlan render payload =
  Plan
    { planPayload = payload
    , planRendered = render payload
    }

runPlanWithOptions :: PlanOptions -> Plan payload -> (payload -> IO ExitCode) -> IO ExitCode
runPlanWithOptions options plan applyPlan = do
  persistPlanIfRequested (planFile options) (planRendered plan)
  if dryRun options
    then do
      writeOutput (planRendered plan)
      pure ExitSuccess
    else applyPlan (planPayload plan)

persistPlanIfRequested :: Maybe FilePath -> String -> IO ()
persistPlanIfRequested Nothing _ = pure ()
persistPlanIfRequested (Just path) contents = writeFile path contents

data DocsCommand
  = DocsCheck
  | DocsGenerate
  deriving (Eq, Show)

data LintCommand
  = LintAll
  | LintFiles Bool
  | LintDocs Bool
  | LintHaskell Bool
  | LintChart
  deriving (Eq, Show)

data TestCommand = TestCommand
  { testScope :: TestScope
  , testCoverage :: CoverageFlags
  , testSubstrate :: Substrate
  , testRecordProfile :: Bool
  }
  deriving (Eq, Show)

data TestScope
  = TestInit Bool
  | TestRun String
  | TestRunAtRuntimeSocket String FilePath
  | TestAll
  | TestLint
  | TestUnit
  | TestIntegration IntegrationSuite
  deriving (Eq, Show)

data IntegrationSuite
  = IntegrationAll
  | IntegrationCli
  | IntegrationAwsIam
  | IntegrationDnsAws
  | IntegrationAwsEks
  | IntegrationEnv
  | IntegrationGatewayDaemon
  | IntegrationGatewayPods
  | IntegrationControlPlaneCounterexample
  | IntegrationTeardownRecovery
  | IntegrationCreateInterrupted
  | IntegrationCertificateScope
  | IntegrationCleanRoomHandoff
  | IntegrationCascadeQualification
  | IntegrationCascadeQualificationReceipt
  | IntegrationAwsLifecycleReceipt
  | IntegrationHaRke2Aws
  | IntegrationLifecycle
  | IntegrationPulumi
  | IntegrationEksVolumeRebind
  | IntegrationChartsStorage
  | IntegrationChartsPlatform
  | IntegrationResourceGuardrails
  | IntegrationDaemonBootstrap
  | IntegrationPulsarBroker
  | IntegrationChartsVscode
  | IntegrationChartsApi
  | IntegrationChartsWebsocket
  | IntegrationAdminRoutes
  | IntegrationPublicDns
  | IntegrationKeycloakInvite
  | IntegrationSealedVault
  | IntegrationAwsLifecycle
  | IntegrationAwsLifecycleCanary
  deriving (Eq, Show)

data CoverageFlags = CoverageFlags
  { coverageEnabled :: Bool
  , coverageFailUnder :: Maybe Int
  }
  deriving (Eq, Show)

validateCoverage :: CoverageFlags -> Either String ()
validateCoverage flags =
  case (coverageEnabled flags, coverageFailUnder flags) of
    (False, Just _) -> Left "--cov-fail-under requires --coverage."
    (_, Just minimumPercent)
      | minimumPercent < 0 || minimumPercent > 100 ->
          Left "--cov-fail-under must be between 0 and 100."
    _ -> Right ()
