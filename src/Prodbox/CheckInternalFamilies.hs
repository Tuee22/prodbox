-- | Ledger row B074: what a \"family\" of a @...Internal@ module is, and the rule
-- that holds it.
--
-- An @X.Internal@ module exports its constructors, so \"private\" can only mean
-- \"not mintable outside the module's family\". The family of @X.Internal@ is
-- exactly @X@, its subtree (@X.*@), and the importers registered below. A new
-- importer outside that set fails the gate, and a registered pair that no longer
-- exists fails too, so the registry bounds the tree instead of describing it.
-- Test code is outside the rule: a test may import an @Internal@ module to
-- construct adverse values.
--
-- The registry below records the cross-family imports that existed when the rule
-- landed. They are legacy cascade, recovery-plane, host-cleanup and provider
-- compositions; each pair is deleted when its composition is (ledger rows L15,
-- L18) and may not grow.
module Prodbox.CheckInternalFamilies
  ( internalModuleFamilyRegistry
  , internalModuleFamilyViolations
  ) where

import Data.Char (isAlphaNum, isUpper)
import Data.List (isPrefixOf, isSuffixOf, nub, sort, stripPrefix)

-- | Violations of the family rule over @(path, contents)@ for the files under
-- @src/@. Pure so the adverse cases can be tested without a tree.
internalModuleFamilyViolations :: [(FilePath, String)] -> [(String, String)] -> [String]
internalModuleFamilyViolations corpus registry =
  sort (unregistered ++ stale)
 where
  modules =
    [ (moduleNameOfPath path, contents)
    | (path, contents) <- corpus
    , ".hs" `isSuffixOf` path
    , "src/" `isPrefixOf` path
    ]
  internals = [name | (name, _) <- modules, internalSuffix `isSuffixOf` name]
  -- Pairs are keyed by the family root (the Internal module's name without its
  -- suffix), so the registry never spells an Internal module's own name.
  imports =
    nub
      [ (importer, familyRoot target)
      | (importer, contents) <- modules
      , target <- importedModules contents
      , target `elem` internals
      , importer /= target
      ]
  outside (importer, root) = not (inFamily importer root)
  actual = filter outside imports
  unregistered =
    [ importer
        ++ " imports "
        ++ internalName root
        ++ ", outside that module's family. Move the use inside "
        ++ root
        ++ " or its facade, or register the pair in `internalModuleFamilyRegistry` with its owner."
    | pair@(importer, root) <- actual
    , pair `notElem` registry
    ]
  stale =
    [ "`internalModuleFamilyRegistry` lists "
        ++ importer
        ++ " -> "
        ++ internalName root
        ++ ", which the tree no longer contains. Delete the stale row so the registry stays a bound on the tree."
    | pair@(importer, root) <- registry
    , pair `notElem` actual
    ]

familyRoot :: String -> String
familyRoot target = take (length target - length internalSuffix) target

internalSuffix :: String
internalSuffix = ".Internal"

internalName :: String -> String
internalName root = root ++ internalSuffix

inFamily :: String -> String -> Bool
inFamily importer root = importer == root || (root ++ ".") `isPrefixOf` importer

moduleNameOfPath :: FilePath -> String
moduleNameOfPath path = map slashToDot (take (length stripped - length ".hs") stripped)
 where
  stripped = maybe path id (stripPrefix "src/" path)
  slashToDot c = if c == '/' then '.' else c

-- | The modules named by the top-level @import@ lines of a source file.
importedModules :: String -> [String]
importedModules contents =
  [ name
  | line <- lines contents
  , Just rest <- [stripPrefix "import " line]
  , Just name <- [firstModule (words rest)]
  ]
 where
  firstModule tokens = case dropWhile skippable tokens of
    (token : _) | startsModule token -> Just (takeWhile moduleChar token)
    _ -> Nothing
  skippable token = token `elem` ["qualified", "safe", "{-#", "SOURCE", "#-}"]
  startsModule token = case token of
    (c : _) -> isUpper c
    [] -> False
  moduleChar c = isAlphaNum c || c == '.' || c == '_'

-- | Cross-family imports recorded when the rule landed (B074). May shrink, never
-- grow.
internalModuleFamilyRegistry :: [(String, String)]
internalModuleFamilyRegistry =
  [ ("Prodbox.Bootstrap.Broker.PgpBoundary", "Prodbox.Bootstrap.Broker.Request")
  , ("Prodbox.CheckCode", "Prodbox.Lifecycle.Teardown.CapabilityCustody")
  ,
    ( "Prodbox.ControlPlane.AwsAdminAuthorizedRecoveryProduction"
    , "Prodbox.Lifecycle.CredentialProvisioner.AwsAdminAttestedRecovery"
    )
  , ("Prodbox.ControlPlane.AwsStackReaderEndpoint", "Prodbox.ControlPlane.AwsStackReaderRepository")
  ,
    ( "Prodbox.ControlPlane.AwsStackReaderTransportClient"
    , "Prodbox.ControlPlane.AwsStackReaderRepository"
    )
  ,
    ( "Prodbox.ControlPlane.CascadePreUninstallRuntime.Internal"
    , "Prodbox.Lifecycle.Teardown.CascadeEvidence"
    )
  , ("Prodbox.ControlPlane.CascadeReportRepository", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  ,
    ( "Prodbox.ControlPlane.CascadeRetainedSlotClient.Internal"
    , "Prodbox.ControlPlane.CascadeRetainedSlotEndpoint"
    )
  ,
    ( "Prodbox.ControlPlane.CleanupProgramDescriptorRepository.Internal"
    , "Prodbox.Lifecycle.Teardown.CleanupProgramDescriptor"
    )
  , ("Prodbox.ControlPlane.CleanupRunClient", "Prodbox.ControlPlane.CleanupProgramDescriptorRepository")
  , ("Prodbox.ControlPlane.CleanupRunClient", "Prodbox.Lifecycle.Teardown.RecoveryRequirement")
  ,
    ( "Prodbox.ControlPlane.CleanupRunEndpoint"
    , "Prodbox.ControlPlane.CleanupProgramDescriptorRepository"
    )
  , ("Prodbox.ControlPlane.CleanupRunEndpoint", "Prodbox.Lifecycle.Teardown.CleanupProgramDescriptor")
  ,
    ( "Prodbox.ControlPlane.CompletedProviderPredecessor"
    , "Prodbox.Lifecycle.Authority.CompletedProviderPredecessor"
    )
  ,
    ( "Prodbox.ControlPlane.CompletedProviderPredecessorRegression.Internal"
    , "Prodbox.ControlPlane.CleanupProgramDescriptorRepository"
    )
  ,
    ( "Prodbox.ControlPlane.CredentialSuccessorRegression.Internal"
    , "Prodbox.ControlPlane.CleanupProgramDescriptorRepository"
    )
  ,
    ( "Prodbox.ControlPlane.CredentialSuccessorRegression.Internal"
    , "Prodbox.ControlPlane.ProviderCredentialPublication"
    )
  ,
    ( "Prodbox.ControlPlane.DescriptorBoundLifecycleRuntime.Internal"
    , "Prodbox.ControlPlane.CascadeHostRuntime"
    )
  ,
    ( "Prodbox.ControlPlane.DescriptorBoundLifecycleRuntime.Internal"
    , "Prodbox.ControlPlane.CascadePreUninstallRuntime"
    )
  ,
    ( "Prodbox.ControlPlane.DescriptorBoundLifecycleRuntime.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneHostRuntime"
    )
  ,
    ( "Prodbox.ControlPlane.HostCleanupReadinessRepository.Internal"
    , "Prodbox.Lifecycle.Teardown.CascadeEvidence"
    )
  ,
    ( "Prodbox.ControlPlane.LegacyAdoptionCompositionRoot"
    , "Prodbox.ControlPlane.ProviderAwsScopeReceipt"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal"
    , "Prodbox.ControlPlane.LocalRke2HostObservationRepository"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneEndpoint"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneRepository"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal"
    , "Prodbox.Lifecycle.Teardown.LocalRke2HostObservation"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationRepository.Internal"
    , "Prodbox.Config.LocalRke2RecoveryState"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationRepository.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneRepository"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationRepository.Internal"
    , "Prodbox.Lifecycle.Teardown.LocalRke2HostObservation"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationRepository.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationTransport.Internal"
    , "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationTransport.Internal"
    , "Prodbox.ControlPlane.LocalRke2HostObservationRepository"
    )
  ,
    ( "Prodbox.ControlPlane.LocalRke2HostObservationTransport.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter"
    )
  , ("Prodbox.ControlPlane.OwnershipManifestRepository", "Prodbox.Lifecycle.Teardown.OwnershipManifest")
  ,
    ( "Prodbox.ControlPlane.ProviderCredentialAdmissionEvidence"
    , "Prodbox.Lifecycle.Authority.ProviderCredentialAdmissionEvidence"
    )
  ,
    ( "Prodbox.ControlPlane.ProviderCredentialMutationRuntime"
    , "Prodbox.ControlPlane.ProviderCredentialPublication"
    )
  ,
    ( "Prodbox.ControlPlane.ProviderCredentialMutationRuntime"
    , "Prodbox.Lifecycle.Authority.ProviderCredentialCleanupEvidence"
    )
  ,
    ( "Prodbox.ControlPlane.ProviderCredentialSession.Internal"
    , "Prodbox.ControlPlane.TargetMaterialEndpoint"
    )
  , ("Prodbox.ControlPlane.ProviderProduction", "Prodbox.ControlPlane.EksClientAuthProjection")
  , ("Prodbox.ControlPlane.ProviderProduction", "Prodbox.ControlPlane.ProviderCredentialSession")
  , ("Prodbox.ControlPlane.ProviderProduction", "Prodbox.Lifecycle.Teardown.ProviderAwsScopeAdapter")
  , ("Prodbox.ControlPlane.ProviderScopeObservation", "Prodbox.ControlPlane.ProviderAwsScopeReceipt")
  , ("Prodbox.ControlPlane.ProviderWorkerClient", "Prodbox.ControlPlane.ProviderAwsScopeReceipt")
  , ("Prodbox.ControlPlane.ProviderWorkerExecution", "Prodbox.ControlPlane.ProviderCredentialSession")
  ,
    ( "Prodbox.ControlPlane.RecoveryPlaneEndpoint.Internal"
    , "Prodbox.ControlPlane.CleanupProgramDescriptorRepository"
    )
  , ("Prodbox.ControlPlane.RecoveryPlaneEndpoint.Internal", "Prodbox.ControlPlane.CleanupRunClient")
  ,
    ( "Prodbox.ControlPlane.RecoveryPlaneHostRuntime.Internal"
    , "Prodbox.ControlPlane.LocalRke2HostObservationTransport"
    )
  ,
    ( "Prodbox.ControlPlane.RecoveryPlaneHostRuntime.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter"
    )
  ,
    ( "Prodbox.ControlPlane.RecoveryPlaneRepository.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.AwsStackReaderRepository")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.CascadeRetainedSlotEndpoint")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.CleanupProgramDescriptorRepository")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.LocalRke2HostObservationEndpoint")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.LocalRke2HostObservationRepository")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.ProviderAwsScopeReceipt")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.RecoveryPlaneEndpoint")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.ControlPlane.RecoveryPlaneRepository")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver")
  , ("Prodbox.ControlPlane.Runtime", "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter")
  , ("Prodbox.ControlPlane.TrustedTargetSink", "Prodbox.Lifecycle.TargetSinkVersion")
  , ("Prodbox.Gateway.Client", "Prodbox.ControlPlane.Observation")
  , ("Prodbox.Lifecycle.AnchoredReconcile", "Prodbox.Lifecycle.DependencyAdmission")
  , ("Prodbox.Lifecycle.Authority.Admission", "Prodbox.Lifecycle.Authority.ProviderAdmissionEpoch")
  , ("Prodbox.Lifecycle.CleanupRunEntry", "Prodbox.Lifecycle.HostCleanupIntent")
  ,
    ( "Prodbox.Lifecycle.CredentialProvisioner.AwsAdminAuthority"
    , "Prodbox.Lifecycle.CredentialProvisioner.AwsAdminAttestedRecovery"
    )
  ,
    ( "Prodbox.Lifecycle.CredentialProvisioner.Execution"
    , "Prodbox.Lifecycle.Teardown.CapabilityCustody"
    )
  ,
    ( "Prodbox.Lifecycle.HostCleanupAuthorityArms"
    , "Prodbox.ControlPlane.HostCleanupReadinessRepository"
    )
  , ("Prodbox.Lifecycle.HostCleanupAuthorityArms", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.HostCleanupCompletion", "Prodbox.Lifecycle.HostCleanupIntent")
  , ("Prodbox.Lifecycle.HostCleanupCompletion", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.HostCleanupIntent.Internal", "Prodbox.ControlPlane.CleanupRunClient")
  , ("Prodbox.Lifecycle.HostCleanupIntent.Internal", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  ,
    ( "Prodbox.Lifecycle.HostCleanupIntent.Internal"
    , "Prodbox.Lifecycle.Teardown.CleanupProgramDescriptor"
    )
  , ("Prodbox.Lifecycle.HostCleanupLocalAbsence", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.HostCleanupRunner", "Prodbox.Lifecycle.HostCleanupIntent")
  , ("Prodbox.Lifecycle.HostCleanupRunner", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.LiveResidue", "Prodbox.Lifecycle.Teardown.CapabilityCustody")
  , ("Prodbox.Lifecycle.ProviderWorker.ProviderWork", "Prodbox.Lifecycle.ProviderWorker.Evidence")
  , ("Prodbox.Lifecycle.RegistryBackendWitness", "Prodbox.ControlPlane.Observation")
  ,
    ( "Prodbox.Lifecycle.Teardown.AwsCheckpointInterpreter"
    , "Prodbox.Lifecycle.Teardown.CapabilityCustody"
    )
  , ("Prodbox.Lifecycle.Teardown.CascadeCandidate.Internal", "Prodbox.ControlPlane.CascadeHostRuntime")
  ,
    ( "Prodbox.Lifecycle.Teardown.CascadeCandidate.Internal"
    , "Prodbox.ControlPlane.CascadePreUninstallRuntime"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.CascadeCandidate.Internal"
    , "Prodbox.ControlPlane.DescriptorBoundLifecycleRuntime"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.CascadeCandidate.Internal"
    , "Prodbox.ControlPlane.ProviderAwsScopeReceipt"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.CascadeCredentialDisposition"
    , "Prodbox.Lifecycle.Teardown.CascadeEvidence"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.CascadeEvidence.Internal"
    , "Prodbox.Lifecycle.Teardown.CapabilityCustody"
    )
  , ("Prodbox.Lifecycle.Teardown.CascadeTerminalAudit", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  ,
    ( "Prodbox.Lifecycle.Teardown.CleanupProgramDescriptor.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryCapability"
    )
  , ("Prodbox.Lifecycle.Teardown.Execution", "Prodbox.Lifecycle.Teardown.ExecutionIdentity")
  , ("Prodbox.Lifecycle.Teardown.Graph", "Prodbox.Lifecycle.Teardown.RecoveryCapability")
  , ("Prodbox.Lifecycle.Teardown.LegacyAdoptionPlan", "Prodbox.Lifecycle.Teardown.OwnershipManifest")
  ,
    ( "Prodbox.Lifecycle.Teardown.LocalRke2HostObservation.Internal"
    , "Prodbox.Config.LocalRke2RecoveryState"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.LocalRke2HostObservation.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  , ("Prodbox.Lifecycle.Teardown.PreUninstallReadiness", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.Teardown.PreUninstallReport", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  ,
    ( "Prodbox.Lifecycle.Teardown.PreUninstallReportBackup"
    , "Prodbox.Lifecycle.Teardown.CascadeEvidence"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.PreUninstallReportCommit"
    , "Prodbox.Lifecycle.Teardown.CascadeEvidence"
    )
  , ("Prodbox.Lifecycle.Teardown.PreUninstallStageC", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.Teardown.Program", "Prodbox.Lifecycle.Teardown.CapabilityCustody")
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver.Internal"
    , "Prodbox.ControlPlane.LocalRke2HostObservationRepository"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneRepository"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter.Internal"
    , "Prodbox.ControlPlane.RecoveryPlaneRepository"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryPlane"
    )
  ,
    ( "Prodbox.Lifecycle.Teardown.RecoveryRequirement.Internal"
    , "Prodbox.Lifecycle.Teardown.RecoveryCapability"
    )
  , ("Prodbox.Lifecycle.Teardown.Report.Internal", "Prodbox.Lifecycle.Teardown.RecoveryPlane")
  , ("Prodbox.Lifecycle.Teardown.Report.Internal", "Prodbox.Lifecycle.Teardown.RecoveryRequirement")
  , ("Prodbox.Lifecycle.TestArtifactCleanup", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Lifecycle.TestArtifactIntentJournal", "Prodbox.Lifecycle.Teardown.CascadeEvidence")
  , ("Prodbox.Pulumi.EncryptedBackend", "Prodbox.Lifecycle.Teardown.CapabilityCustody")
  , ("Prodbox.Test.CascadeQualification", "Prodbox.Lifecycle.Teardown.CascadeCandidate")
  , ("Prodbox.Test.LifecycleCleanupClient", "Prodbox.ControlPlane.DescriptorBoundLifecycleRuntime")
  ]
