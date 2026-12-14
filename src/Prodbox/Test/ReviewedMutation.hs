{-# LANGUAGE OverloadedStrings #-}

-- | One source-bound mutation specification. Preparing bytes does not write a
-- workspace, launch a compiler, establish isolation, or constitute a result.
module Prodbox.Test.ReviewedMutation
  ( ReviewedMutation (..)
  , ReviewedMutationError (..)
  , PreparedMutation
  , reviewedSourcePath
  , reviewedTestPath
  , reviewedAssertion
  , reviewedSourceDigest
  , reviewedPatchDigest
  , preparedMutantDigest
  , preparedMutantBytes
  , prepareReviewedMutation
  )
where

import Data.ByteString qualified as ByteString
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Prodbox.Test.Qualification.Evidence
  ( PublicEvidenceDigest
  , hashPublicEvidence
  , publicEvidenceDigestText
  )

data ReviewedMutation
  = M00FutureDependency
  | M00InvalidRemover
  | M00MissingEvidence
  | M00ForeignEvidence
  | M00MissingCurrentSource
  | M01OverlappingRoots
  | M01ArtifactBytes
  | M01UnconfirmedNode
  | M01UnknownRecreate
  | M01ExternalFamily
  | M01FailedRemoval
  | M01ForeignControl
  | M01UnboundReceipt
  | M01ForeignControllerReceipt
  | M01WrongControllerNode
  | M01ForeignNamespaceCleanup
  | M01ReplacedNamespace
  | M01ForeignScope
  | M01ForeignNetwork
  | M01UnownedPull
  | M01AuthorityUnobservable
  | M01AuthorityFence
  | M01ReceiptOnlyRemoval
  | M02MissingReport
  | M02StaleSource
  | M02WrongScope
  | M02FabricatedSuccess
  | M03ProductionUnlock
  | M03VaultIncarnation
  | M03BackupContent
  | M04UnknownAsFresh
  | M04MissingAsFresh
  | M05PendingNoChange
  | M04MirrorGenesisAsFresh
  | M04IgnoreMirrorCommitment
  | M06IntentOmitted
  | M06RetireBeforeDependants
  | M06RetirementUnverified
  | M06BackupWriterActive
  | M07DeleteSkipped
  | M07ReadBackSkipped
  | M07CustodyRetiredEarly
  | M08ResidueAsAbsent
  | M08UnansweredAsAbsent
  | M09SkipComponentDependencies
  | M09RetainRemovedSelection
  | M09LostPostgresBinding
  | M15EvictReferenced
  | M15UnreadableAsUnreferenced
  | M14AdmitPastHeadroom
  | M14IgnoreConcurrent
  | M14SkipStageFence
  | M14FollowLinks
  | M14IgnoreRetainedCap
  | M14IgnoreRetention
  | M14IgnoreRootIdentity
  | M14RegisterUnsettled
  | M15TrustUnverifiedContent
  | M15KeepSettledDependencies
  | M15ShareWritableState
  deriving (Eq, Show)

data ReviewedMutationError
  = MutationSourceTooLarge
  | MutationSourceInvalidUtf8
  | MutationSourceDigestChanged
  | MutationPatchSiteMissing
  | MutationPatchSiteNotUnique
  deriving (Eq, Show)

data PreparedMutation = PreparedMutation !PublicEvidenceDigest !ByteString.ByteString
  deriving (Eq, Show)

reviewedSourcePath :: ReviewedMutation -> FilePath
reviewedSourcePath M15EvictReferenced = "src/Prodbox/Control/SharedStoreEviction.hs"
reviewedSourcePath M15UnreadableAsUnreferenced = "src/Prodbox/Control/SharedStoreEviction.hs"
reviewedSourcePath M14AdmitPastHeadroom =
  "src/Prodbox/Control/PlatformRetainedStorage.hs"
reviewedSourcePath M14IgnoreConcurrent =
  "src/Prodbox/Control/PlatformRetainedStorage.hs"
reviewedSourcePath M14SkipStageFence =
  "src/Prodbox/Control/PlatformRetainedStorage.hs"
reviewedSourcePath M14FollowLinks =
  "src/Prodbox/Control/WorkloadRemoval.hs"
reviewedSourcePath M14IgnoreRetainedCap =
  "src/Prodbox/Control/TestStorageInventory.hs"
reviewedSourcePath M14IgnoreRetention =
  "src/Prodbox/Control/TestStorageInventory.hs"
reviewedSourcePath M14IgnoreRootIdentity =
  "src/Prodbox/Control/TestRunCleanup.hs"
reviewedSourcePath M14RegisterUnsettled =
  "src/Prodbox/Test/RunRegistration.hs"
reviewedSourcePath M15TrustUnverifiedContent =
  "src/Prodbox/Control/PlatformImages.hs"
reviewedSourcePath M15ShareWritableState =
  "src/Prodbox/Config/KindPlan.hs"
reviewedSourcePath M15KeepSettledDependencies =
  "src/Prodbox/Test/MutationDependencyRetirement.hs"
reviewedSourcePath M09LostPostgresBinding =
  "src/Prodbox/Control/PlatformCatalog.hs"
reviewedSourcePath M09RetainRemovedSelection =
  "src/Prodbox/Config/LocalPlatformSpec.hs"
reviewedSourcePath M09SkipComponentDependencies =
  "src/Prodbox/Control/PlatformReconcile.hs"
reviewedSourcePath M07DeleteSkipped =
  "src/Prodbox/ControlPlane/StorageCanaryProvider.hs"
reviewedSourcePath M07ReadBackSkipped =
  "src/Prodbox/ControlPlane/ProviderWorkerExecution.hs"
reviewedSourcePath M07CustodyRetiredEarly =
  "src/Prodbox/Lifecycle/Authority/Admission.hs"
reviewedSourcePath M08ResidueAsAbsent =
  "src/Prodbox/Aws/Native/S3Canary.hs"
reviewedSourcePath M08UnansweredAsAbsent =
  "src/Prodbox/Aws/Native/S3Canary.hs"
reviewedSourcePath M00FutureDependency =
  "src/Prodbox/CheckCode.hs"
reviewedSourcePath M00InvalidRemover =
  "src/Prodbox/CheckCode.hs"
reviewedSourcePath M00MissingEvidence =
  "src/Prodbox/CheckCode.hs"
reviewedSourcePath M00ForeignEvidence =
  "src/Prodbox/CheckCode.hs"
reviewedSourcePath M00MissingCurrentSource =
  "src/Prodbox/CheckCode.hs"
reviewedSourcePath M01OverlappingRoots = "src/Prodbox/Config/DeploymentScope.hs"
reviewedSourcePath M01ArtifactBytes = "src/Prodbox/Control/NodeRegistryArchive.hs"
reviewedSourcePath M01UnconfirmedNode = "src/Prodbox/Control/Delete.hs"
reviewedSourcePath M01UnknownRecreate = "src/Prodbox/Control/Recreate.hs"
reviewedSourcePath M01ExternalFamily = "src/Prodbox/Control/Reconcile.hs"
reviewedSourcePath M01FailedRemoval = "src/Prodbox/Control/KindNodeRemovalReadback.hs"
reviewedSourcePath M01ForeignControl =
  "src/Prodbox/Control/Delete.hs"
reviewedSourcePath M01UnboundReceipt =
  "src/Prodbox/Control/KindNetworkRecovery.hs"
reviewedSourcePath M01ForeignControllerReceipt =
  "src/Prodbox/Control/KindControllerReceipt.hs"
reviewedSourcePath M01WrongControllerNode =
  "src/Prodbox/Control/Status.hs"
reviewedSourcePath M01ForeignNamespaceCleanup =
  "src/Prodbox/Control/NetworkEnforcement.hs"
reviewedSourcePath M01ReplacedNamespace =
  "src/Prodbox/Control/NetworkEnforcement.hs"
reviewedSourcePath M01ForeignScope =
  "src/Prodbox/Control/DockerConnectedInfo.hs"
reviewedSourcePath M01ForeignNetwork =
  "src/Prodbox/Control/DockerConnectedInfo.hs"
reviewedSourcePath M01UnownedPull =
  "src/Prodbox/Control/KindDockerReadGate.hs"
reviewedSourcePath M01AuthorityUnobservable =
  "src/Prodbox/Control/AuthorityJournalClient.hs"
reviewedSourcePath M01AuthorityFence =
  "src/Prodbox/Control/AuthorityDeploy.hs"
reviewedSourcePath M01ReceiptOnlyRemoval =
  "src/Prodbox/Control/KindNodeRemovalReadback.hs"
reviewedSourcePath M02MissingReport = "src/Prodbox/Test/ScenarioEvidence.hs"
reviewedSourcePath M02StaleSource =
  "src/Prodbox/Test/ScenarioEvidence.hs"
reviewedSourcePath M02WrongScope =
  "src/Prodbox/Test/ScenarioEvidence.hs"
reviewedSourcePath M02FabricatedSuccess =
  "src/Prodbox/Test/ScenarioEvidence.hs"
reviewedSourcePath M03ProductionUnlock = "src/Prodbox/Control/Unlock.hs"
reviewedSourcePath M03VaultIncarnation = "src/Prodbox/Control/Unlock.hs"
reviewedSourcePath M03BackupContent = "src/Prodbox/Control/Backup.hs"
reviewedSourcePath M04UnknownAsFresh = "src/Prodbox/Lifecycle/AdmissionHistory.hs"
reviewedSourcePath M04MissingAsFresh = "src/Prodbox/Lifecycle/AdmissionHistory.hs"
reviewedSourcePath M05PendingNoChange = "src/Prodbox/Lifecycle/AdmissionHistory.hs"
reviewedSourcePath M06IntentOmitted =
  "src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminExecutionJournal.hs"
reviewedSourcePath M06RetireBeforeDependants =
  "src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminExecution.hs"
reviewedSourcePath M06RetirementUnverified =
  "src/Prodbox/Control/ProviderIamVerifier.hs"
reviewedSourcePath M06BackupWriterActive =
  "src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs"
reviewedSourcePath M04MirrorGenesisAsFresh = "src/Prodbox/ControlPlane/AdmissionJournalMirror.hs"
reviewedSourcePath M04IgnoreMirrorCommitment = "src/Prodbox/ControlPlane/AdmissionJournalMirror.hs"

reviewedTestPath :: ReviewedMutation -> Text
reviewedTestPath M15EvictReferenced =
  "prodbox-unit.P06-T01 platform catalog.never evicts a referenced shared-store entry"
reviewedTestPath M15UnreadableAsUnreferenced =
  "prodbox-unit.P06-T01 platform catalog.never evicts an entry whose references are unreadable"
reviewedTestPath M14AdmitPastHeadroom =
  "prodbox-unit.P06-T01 platform catalog.never admits a reservation past the filesystem write floor"
reviewedTestPath M14IgnoreConcurrent =
  "prodbox-unit.P06-T01 platform catalog.counts other admitted runs against available space"
reviewedTestPath M14SkipStageFence =
  "prodbox-unit.P06-T01 platform catalog.refuses a stage whose headroom no longer fits above the write floor"
reviewedTestPath M14FollowLinks =
  "prodbox-unit.P06-T01 platform catalog.never follows links out of the removed root"
reviewedTestPath M14IgnoreRetainedCap =
  "prodbox-unit.P06-T01 platform catalog.blocks admission over the retained-bytes cap"
reviewedTestPath M14IgnoreRetention =
  "prodbox-unit.P06-T01 platform catalog.blocks retirement under a retention record"
reviewedTestPath M14IgnoreRootIdentity =
  "prodbox-unit.scenario evidence comparison.resumes a test-root quarantine only for its registered inode"
reviewedTestPath M14RegisterUnsettled =
  "prodbox-unit.P06-T01 platform catalog.registers only a published passing run for retirement"
reviewedTestPath M15TrustUnverifiedContent =
  "prodbox-unit.P06-T01 platform catalog.never reuses shared content that fails its checksum"
reviewedTestPath M15ShareWritableState =
  "prodbox-unit.deployment scope coordinates.kind image and publication validation.gives each test run its own writable node data mount"
reviewedTestPath M15KeepSettledDependencies =
  "prodbox-unit.P06-T01 platform catalog.retires the dependency copy only of a settled campaign"
reviewedTestPath M09LostPostgresBinding =
  "prodbox-unit.P06-T01 platform catalog.binds PostgreSQL claims to named retained volumes of different sizes"
reviewedTestPath M09RetainRemovedSelection =
  "prodbox-unit.deployment scope coordinates.minimal bootstrap projection.renders a structured version-3 draft that the real decoder validates"
reviewedTestPath M09SkipComponentDependencies =
  "prodbox-unit.P06-T01 platform catalog.refuses missing catalog dependencies before platform effects for the mutation catalog"
reviewedTestPath M07DeleteSkipped =
  "prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.removes the exact owned bucket after complete empty inventories"
reviewedTestPath M07ReadBackSkipped =
  "prodbox-unit.Sprint 4.50 isolated Provider Worker execution boundary.demands independent S3 read-back despite a successful storage-canary delete response"
reviewedTestPath M07CustodyRetiredEarly =
  "prodbox-unit.Sprint 7.36 Provider dispatch admission/execution lanes.retains the recovery store while the admitted canary still exists"
reviewedTestPath M08ResidueAsAbsent =
  "prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.independently retains a reported owned version in the audit"
reviewedTestPath M08UnansweredAsAbsent =
  "prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.keeps denied and unanswered inventory unobservable even after an absent ownership read"
reviewedTestPath M00FutureDependency =
  "prodbox-unit.Sprint 0.9 documentation-harmony pure helpers.numerical phase plan contracts.rejects future numerical phase dependencies including range endpoints"
reviewedTestPath M00InvalidRemover =
  "prodbox-unit.Sprint 0.9 documentation-harmony pure helpers.numerical phase plan contracts.checks canonical removal row owners and duplicate identities"
reviewedTestPath M00MissingEvidence =
  "prodbox-unit.Sprint 0.9 documentation-harmony pure helpers.numerical phase plan contracts.requires available scoped evidence and removed owned rows before closure"
reviewedTestPath M00ForeignEvidence =
  "prodbox-unit.Sprint 0.9 documentation-harmony pure helpers.numerical phase plan contracts.requires available scoped evidence and removed owned rows before closure"
reviewedTestPath M00MissingCurrentSource =
  "prodbox-unit.Sprint 0.9 documentation-harmony pure helpers.Sprint 0.21 citedSourcePathsInDoc.refuses missing or escaping source paths"
reviewedTestPath M01OverlappingRoots =
  "prodbox-unit.deployment scope coordinates.rejects overlapping roots for the mutation catalog"
reviewedTestPath M01ArtifactBytes =
  "prodbox-unit.node registry manifest.writes a digest-bound archive and refuses changed source bytes"
reviewedTestPath M01UnconfirmedNode =
  "prodbox-unit.test node artifact preparation.never infers that a node was unstarted from a missing or invalid result alone"
reviewedTestPath M01UnknownRecreate =
  "prodbox-unit.test node artifact preparation.does not treat an invalid or unreadable recreation intent as absent"
reviewedTestPath M01ExternalFamily =
  "prodbox-unit.test node artifact preparation.distinguishes owner-first family intent from externally prepared history"
reviewedTestPath M01FailedRemoval =
  "prodbox-unit.test node artifact preparation.accepts only successful removal replies with recorded receipts"
reviewedTestPath M01ForeignControl =
  "prodbox-unit.test node artifact preparation.only removes the exact created, stopped and isolated absence control"
reviewedTestPath M01UnboundReceipt =
  "prodbox-unit.test node artifact preparation.does not accept missing, failed or unobservable prior removal receipts"
reviewedTestPath M01ForeignControllerReceipt =
  "prodbox-unit.test node artifact preparation.binds a controller worker receipt to the retained operation and refuses changes"
reviewedTestPath M01WrongControllerNode =
  "prodbox-unit.test node artifact preparation.binds a worker receipt to the running recorded node"
reviewedTestPath M01ForeignNamespaceCleanup =
  "prodbox-unit.test node artifact preparation.never deletes a namespace whose creation or UID is unconfirmed"
reviewedTestPath M01ReplacedNamespace =
  "prodbox-unit.test node artifact preparation.does not apply probe resources after the namespace UID changes"
reviewedTestPath M01ForeignScope =
  "prodbox-unit.deployment scope coordinates.refuses foreign or ambiguous kind container inventory"
reviewedTestPath M01ForeignNetwork =
  "prodbox-unit.deployment scope coordinates.refuses a same-ID Docker network reported under a foreign name"
reviewedTestPath M01UnownedPull =
  "prodbox-unit.deployment scope coordinates.closes the kind Docker read gate after a forbidden or failed request"
reviewedTestPath M01AuthorityUnobservable =
  "prodbox-unit.test node artifact preparation.retains early teardown admission across API loss and fences Authority deployment"
reviewedTestPath M01AuthorityFence =
  "prodbox-unit.test node artifact preparation.retains early teardown admission across API loss and fences Authority deployment"
reviewedTestPath M01ReceiptOnlyRemoval =
  "prodbox-unit.test node artifact preparation.requires independent node absence after a successful removal receipt"
reviewedTestPath M02MissingReport =
  "prodbox-unit.scenario evidence comparison.rejects an unbound report for the mutation catalog"
reviewedTestPath M02StaleSource =
  "prodbox-unit.scenario evidence comparison.rejects stale source, binary, generation, run and operation bindings"
reviewedTestPath M02WrongScope =
  "prodbox-unit.scenario evidence comparison.rejects stale source, binary, generation, run and operation bindings"
reviewedTestPath M02FabricatedSuccess =
  "prodbox-unit.scenario evidence comparison.rejects a fabricated success and preserves failed or unobservable outcomes"
reviewedTestPath M03ProductionUnlock =
  "prodbox-unit.bootstrap unlock policy.never selects the test self-unseal policy for production for the mutation catalog"
reviewedTestPath M03VaultIncarnation =
  "prodbox-unit.bootstrap unlock policy.initializes only an uninitialized Vault with no unlock object or pending record for the mutation catalog"
reviewedTestPath M03BackupContent =
  "prodbox-unit.backup content integrity.detects a same-size content change for the mutation catalog"
reviewedTestPath M04UnknownAsFresh =
  "prodbox-unit.admission history.never recodes an unobservable journal as never admitted for the mutation catalog"
reviewedTestPath M04MissingAsFresh =
  "prodbox-unit.admission history.never relabels missing existing history as never admitted for the mutation catalog"
reviewedTestPath M05PendingNoChange =
  "prodbox-unit.admission history.blocks a no-change answer while an intent is unresolved for the mutation catalog"
reviewedTestPath M06IntentOmitted =
  "prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 IAM-first credential revocation.commits the IAM intent before any create effect for the mutation catalog"
reviewedTestPath M06RetireBeforeDependants =
  "prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 IAM-first credential revocation.revokes the Target generation only after IAM absence was observed for the mutation catalog"
reviewedTestPath M06RetirementUnverified =
  "prodbox-unit.P04-T04 independent retirement verdict.calls the family clean only when nothing of it is observed for the mutation catalog"
reviewedTestPath M06BackupWriterActive =
  "prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 per-invocation credential slots.Phase 4 scopes a new shared backup and preserves its own retained genesis"
reviewedTestPath M04MirrorGenesisAsFresh =
  "prodbox-unit.admission history.never reads a journal mirror without its genesis record as never admitted for the mutation catalog"
reviewedTestPath M04IgnoreMirrorCommitment =
  "prodbox-unit.admission history.requires recovery when the journal disappears after its genesis reservation was used"

reviewedAssertion :: ReviewedMutation -> Text
reviewedAssertion M15EvictReferenced = "storage.eviction_preserves_references"
reviewedAssertion M15UnreadableAsUnreferenced = "storage.unknown_reference_blocks_eviction"
reviewedAssertion M14AdmitPastHeadroom =
  "storage.admission_requires_headroom"
reviewedAssertion M14IgnoreConcurrent =
  "storage.reservation_counts_concurrent_runs"
reviewedAssertion M14SkipStageFence =
  "storage.stage_fence_rechecks_headroom"
reviewedAssertion M14FollowLinks =
  "storage.workload_removal_stays_in_root"
reviewedAssertion M14IgnoreRetainedCap =
  "storage.retained_cap_blocks_admission"
reviewedAssertion M14IgnoreRetention =
  "storage.retention_record_blocks_retirement"
reviewedAssertion M14IgnoreRootIdentity =
  "storage.retirement_binds_root_identity"
reviewedAssertion M14RegisterUnsettled =
  "storage.retirement_requires_settlement"
reviewedAssertion M15TrustUnverifiedContent =
  "storage.shared_content_requires_identity"
reviewedAssertion M15ShareWritableState =
  "storage.writable_state_is_per_run"
reviewedAssertion M15KeepSettledDependencies =
  "storage.campaign_retires_dependencies"
reviewedAssertion M09LostPostgresBinding =
  "services.preserves_data_binding"
reviewedAssertion M09RetainRemovedSelection =
  "services.deleted_selection_stays_absent"
reviewedAssertion M09SkipComponentDependencies =
  "services.requires_dependencies"
reviewedAssertion M07DeleteSkipped =
  "delete.requires_resource_absence"
reviewedAssertion M07ReadBackSkipped =
  "delete.requires_readback"
reviewedAssertion M07CustodyRetiredEarly =
  "delete.preserves_recovery_custody"
reviewedAssertion M08ResidueAsAbsent =
  "observer.rejects_residue"
reviewedAssertion M08UnansweredAsAbsent =
  "observer.unanswered_is_unobservable"
reviewedAssertion M00FutureDependency =
  "plan.rejects_future_dependency"
reviewedAssertion M00InvalidRemover =
  "plan.requires_valid_remover"
reviewedAssertion M00MissingEvidence =
  "plan.requires_bound_evidence"
reviewedAssertion M00ForeignEvidence =
  "plan.requires_bound_evidence"
reviewedAssertion M00MissingCurrentSource =
  "plan.rejects_missing_source"
reviewedAssertion M01OverlappingRoots = "context.rejects_root_alias"
reviewedAssertion M01ArtifactBytes = "artifact.rejects_changed_bytes"
reviewedAssertion M01UnconfirmedNode = "delete.rejects_unconfirmed_node"
reviewedAssertion M01UnknownRecreate = "recreate.rejects_unknown_intent"
reviewedAssertion M01ExternalFamily = "controller.rejects_external_family"
reviewedAssertion M01FailedRemoval = "delete.rejects_failed_removal"
reviewedAssertion M01ForeignControl =
  "delete.rejects_foreign_control"
reviewedAssertion M01UnboundReceipt =
  "delete.rejects_unbound_receipt"
reviewedAssertion M01ForeignControllerReceipt =
  "controller.rejects_foreign_receipt"
reviewedAssertion M01WrongControllerNode =
  "controller.rejects_wrong_node"
reviewedAssertion M01ForeignNamespaceCleanup =
  "network.rejects_foreign_namespace_cleanup"
reviewedAssertion M01ReplacedNamespace =
  "network.rejects_replaced_namespace"
reviewedAssertion M01ForeignScope =
  "context.rejects_foreign_scope"
reviewedAssertion M01ForeignNetwork =
  "context.rejects_foreign_network"
reviewedAssertion M01UnownedPull =
  "context.rejects_unowned_pull"
reviewedAssertion M01AuthorityUnobservable =
  "delete.requires_observed_admission"
reviewedAssertion M01AuthorityFence =
  "delete.fences_authority_deployment"
reviewedAssertion M01ReceiptOnlyRemoval =
  "delete.requires_independent_removal"
reviewedAssertion M02MissingReport = "evidence.rejects_unbound_result"
reviewedAssertion M02StaleSource =
  "evidence.rejects_unbound_result"
reviewedAssertion M02WrongScope =
  "evidence.rejects_unbound_result"
reviewedAssertion M02FabricatedSuccess =
  "evidence.rejects_unbound_result"
reviewedAssertion M03ProductionUnlock = "bootstrap.production_rejects_test_unlock"
reviewedAssertion M03VaultIncarnation = "bootstrap.preserves_vault_incarnation"
reviewedAssertion M03BackupContent = "backup.rejects_same_size_corruption"
reviewedAssertion M04UnknownAsFresh = "lifecycle.unknown_requires_recovery"
reviewedAssertion M04MissingAsFresh = "lifecycle.missing_history_is_not_fresh"
reviewedAssertion M05PendingNoChange = "lifecycle.pending_intent_blocks_noop"
reviewedAssertion M06IntentOmitted = "credentials.intent_precedes_effect"
reviewedAssertion M06RetireBeforeDependants = "credentials.dependants_precede_retirement"
reviewedAssertion M06RetirementUnverified = "credentials.retirement_requires_observed_absence"
reviewedAssertion M06BackupWriterActive = "credentials.backup_writer_precedes_retirement"
reviewedAssertion M04MirrorGenesisAsFresh = "lifecycle.uninitialized_mirror_is_not_fresh"
reviewedAssertion M04IgnoreMirrorCommitment = "lifecycle.modified_mirror_requires_recovery"

reviewedSourceDigest :: ReviewedMutation -> Text
reviewedSourceDigest M15EvictReferenced =
  "b7e21466ce47cd54581f94048ed5c419169052222a46734e52ecb039d9b02712"
reviewedSourceDigest M15UnreadableAsUnreferenced =
  "b7e21466ce47cd54581f94048ed5c419169052222a46734e52ecb039d9b02712"
reviewedSourceDigest M14AdmitPastHeadroom =
  "afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439"
reviewedSourceDigest M14SkipStageFence =
  "afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439"
reviewedSourceDigest M14IgnoreConcurrent =
  "afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439"
reviewedSourceDigest M14FollowLinks =
  "3c804212b5645302bcf6ae392e1428de056565b57e8296a3225c8795fae8342f"
reviewedSourceDigest M14IgnoreRetainedCap =
  "1c14f8483849381bf48f0933e61b071d124c5c54a71616e35b30ae1099c78c02"
reviewedSourceDigest M14IgnoreRetention =
  "1c14f8483849381bf48f0933e61b071d124c5c54a71616e35b30ae1099c78c02"
reviewedSourceDigest M14IgnoreRootIdentity =
  "8588475b2cdd3c7bf8e2980353b6a91a2062091daa47a058a1dfbd3173c1ced9"
reviewedSourceDigest M14RegisterUnsettled =
  "44b5c08e754e994397dd4288873ed69826a8a9ab3dcd8f026ec5cd7d6c9228ab"
reviewedSourceDigest M15TrustUnverifiedContent =
  "5d94389dc591dff82e62315125f7bfdde55c808cfeb595aecaf96467937a1e84"
reviewedSourceDigest M15ShareWritableState =
  "551d1d6ebf57bdcad6760073c39140716ae89e0a5ca1308b2cc20a01b9de01b1"
reviewedSourceDigest M15KeepSettledDependencies =
  "6d3759a01f5c149e79a49efa26ecbb2744d5cd2da9fdb5ab17473a57cea07b3f"
reviewedSourceDigest M09LostPostgresBinding =
  "4c0351706c2e4172389a80015c50ed9a0f90654919763abf75ac17f2e9d5140a"
reviewedSourceDigest M09RetainRemovedSelection =
  "6bbc0867a0265ed2e1702439df63dcaf7ee2e7d894a4205c2d0c7895a42494a1"
reviewedSourceDigest M09SkipComponentDependencies =
  "b877adfed98cd3c6570e1c1f3c89af0fae2b6c1561ffae10543523f9fa4df7b1"
reviewedSourceDigest M07DeleteSkipped =
  "cb926913a6a9ecf497f9925d0ce1a756958a8aa4fb1970befeb73f2fd81ed4dd"
reviewedSourceDigest M07ReadBackSkipped =
  "eece339b9e8ba8f752b5585e6a3732e0ba7189ac74f4cb36d14d18479d61c6c6"
reviewedSourceDigest M07CustodyRetiredEarly =
  "3fcb5920d61431a63ac5d445525e121aee84675d6f14fbb0aa3c0136b4674cce"
reviewedSourceDigest M08ResidueAsAbsent =
  "47aecbc14a13570817b00db7d48334cedf06b3f9be29212ab885c70467e1d107"
reviewedSourceDigest M08UnansweredAsAbsent =
  "47aecbc14a13570817b00db7d48334cedf06b3f9be29212ab885c70467e1d107"
reviewedSourceDigest M00FutureDependency =
  "e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129"
reviewedSourceDigest M00InvalidRemover =
  "e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129"
reviewedSourceDigest M00MissingEvidence =
  "e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129"
reviewedSourceDigest M00ForeignEvidence =
  "e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129"
reviewedSourceDigest M00MissingCurrentSource =
  "e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129"
reviewedSourceDigest M01OverlappingRoots = "cbe991048e8e458a9fb484b50fff0ca4943355a17db29562d350be71f36ddfaa"
reviewedSourceDigest M01ArtifactBytes = "7284e324f79d558274f7afb567f9f2443920371cc9156128d689bf93de74f4e2"
reviewedSourceDigest M01UnconfirmedNode = "a2d8a8192fdb6fa34d8d7b7f487983fc9f4c73c72a97f3324500eb77b9b7a3e1"
reviewedSourceDigest M01UnknownRecreate = "81af68089f13fcc4c3893009ffcac8938d5020f352eb20e4c818d9ca50a49a4b"
reviewedSourceDigest M01ExternalFamily = "ece7a31811fc8ab93eaddb6ca044bd9f672954878a13415931c3ed1511637461"
reviewedSourceDigest M01FailedRemoval = "41c9239a7dfd2ef6fcec5732941350382e9b81a0716a5aaedbb6bc8f5b9af498"
reviewedSourceDigest M01ForeignControl =
  "a2d8a8192fdb6fa34d8d7b7f487983fc9f4c73c72a97f3324500eb77b9b7a3e1"
reviewedSourceDigest M01UnboundReceipt =
  "2a7e891c2464c374f4ab15c8b212da8c802063eed09ab797e02485217146f1cf"
reviewedSourceDigest M01ForeignControllerReceipt =
  "b8b7b2eb9276c9d9306ebae4e8d2a6b08b6a8a9843dbaac5d8605d78d8b56570"
reviewedSourceDigest M01WrongControllerNode =
  "581ccbbd117ec9ebed9aac3b00df662ada24523673845521b25744794875dc5a"
reviewedSourceDigest M01ForeignNamespaceCleanup =
  "cf971205bf379865d7d9b4d2fcc6c0bfa1604861a85790b10251f46ea8cb0f0e"
reviewedSourceDigest M01ReplacedNamespace =
  "cf971205bf379865d7d9b4d2fcc6c0bfa1604861a85790b10251f46ea8cb0f0e"
reviewedSourceDigest M01ForeignScope =
  "e36f928e3370ecad2433dc753d2f53ae1c8af85cc214db1842b9dcdc8f304d20"
reviewedSourceDigest M01ForeignNetwork =
  "e36f928e3370ecad2433dc753d2f53ae1c8af85cc214db1842b9dcdc8f304d20"
reviewedSourceDigest M01UnownedPull =
  "e6d5e8de5018e6682c007baa317d030dfa12b2736ee93a0d4245f46a495054d3"
reviewedSourceDigest M01AuthorityUnobservable =
  "003d10583f151dda114a8850ccb068df88b66a46cc964ee62a3b543fd5f9ec28"
reviewedSourceDigest M01AuthorityFence =
  "296055972bbab26b243b783cef317f4550528ae22dd87a1b759bf41ec20314fa"
reviewedSourceDigest M01ReceiptOnlyRemoval =
  "41c9239a7dfd2ef6fcec5732941350382e9b81a0716a5aaedbb6bc8f5b9af498"
reviewedSourceDigest M02MissingReport = "6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9"
reviewedSourceDigest M02StaleSource =
  "6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9"
reviewedSourceDigest M02WrongScope =
  "6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9"
reviewedSourceDigest M02FabricatedSuccess =
  "6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9"
reviewedSourceDigest M03ProductionUnlock = "ca2b33da348d85b5ecd16dd66ff01a6729453b2d7bfe4e4cd3c9ce4f20d4ce09"
reviewedSourceDigest M03VaultIncarnation = "ca2b33da348d85b5ecd16dd66ff01a6729453b2d7bfe4e4cd3c9ce4f20d4ce09"
reviewedSourceDigest M03BackupContent = "c04744eb50e05203f065b9b7a075573ea77bfc77aa38b652fbecdae60aa9ffac"
reviewedSourceDigest M04UnknownAsFresh = "b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef"
reviewedSourceDigest M04MissingAsFresh = "b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef"
reviewedSourceDigest M05PendingNoChange = "b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef"
reviewedSourceDigest M06IntentOmitted = "863040768a9cda577cd558cbc54a35360030db99a087b523c16da804fd403319"
reviewedSourceDigest M06RetireBeforeDependants = "95bbbcab7a47fee5295677c1436c3dee51033a89a9d3f959f7e36e012aaea7b8"
reviewedSourceDigest M06RetirementUnverified = "300c0917691c82e57ccad17315dfac7363c9c85828bdb138871fe7c5e7af7f3d"
reviewedSourceDigest M06BackupWriterActive = "2b23685f764a92af31a68dc3b45226d0ba32423e412cd0679b224d79b00ae344"
reviewedSourceDigest M04MirrorGenesisAsFresh = "be4b4637bfeb70c634d80fd4b63763adc147bfa8b3a7b13b7c2e6b08bac10aab"
reviewedSourceDigest M04IgnoreMirrorCommitment = "be4b4637bfeb70c634d80fd4b63763adc147bfa8b3a7b13b7c2e6b08bac10aab"

-- The hash identifies the domain, target, pinned source and exact old/new
-- bytes. It is not a unified-diff digest and does not authorize a write.
reviewedPatchDigest :: ReviewedMutation -> PublicEvidenceDigest
reviewedPatchDigest mutation =
  hashPublicEvidence $
    Text.intercalate
      "\NUL"
      [ "prodbox-reviewed-mutation-v1"
      , Text.pack (reviewedSourcePath mutation)
      , reviewedSourceDigest mutation
      , reviewedTestPath mutation
      , reviewedAssertion mutation
      , oldSite mutation
      , newSite mutation
      ]

preparedMutantDigest :: PreparedMutation -> PublicEvidenceDigest
preparedMutantDigest (PreparedMutation digest _) = digest

preparedMutantBytes :: PreparedMutation -> ByteString.ByteString
preparedMutantBytes (PreparedMutation _ bytes) = bytes

prepareReviewedMutation
  :: ReviewedMutation -> ByteString.ByteString -> Either ReviewedMutationError PreparedMutation
prepareReviewedMutation mutation bytes
  | ByteString.length bytes > 1048576 = Left MutationSourceTooLarge
  | otherwise = do
      source <- either (const (Left MutationSourceInvalidUtf8)) Right (TextEncoding.decodeUtf8' bytes)
      if publicEvidenceDigestText (hashPublicEvidence source) /= reviewedSourceDigest mutation
        then Left MutationSourceDigestChanged
        else case Text.splitOn (oldSite mutation) source of
          [prefix, suffix] ->
            let mutant = prefix <> newSite mutation <> suffix
             in Right (PreparedMutation (hashPublicEvidence mutant) (TextEncoding.encodeUtf8 mutant))
          [_] -> Left MutationPatchSiteMissing
          _ -> Left MutationPatchSiteNotUnique

oldSite :: ReviewedMutation -> Text
oldSite M15EvictReferenced =
  "      filter ((== Unreferenced) . entryReference) entries"
oldSite M15UnreadableAsUnreferenced =
  "      filter ((== Unreferenced) . entryReference) entries"
oldSite M14AdmitPastHeadroom =
  "in available >= claimed && bookieHasWritableStorage total (available - claimed)"
oldSite M14IgnoreConcurrent =
  "  let claimed = reservedByOthers + demand"
oldSite M14SkipStageFence =
  "stageFenceAdmits total available = diskReservationAdmits total available 0 stageHeadroomBytes"
oldSite M14FollowLinks =
  "  , \"-xdev\"\n"
oldSite M14IgnoreRetainedCap =
  "  | total <= cap && all testRootComplete retained = Nothing"
oldSite M14IgnoreRetention =
  "    Right _ -> True\n    Left failure -> not (isDoesNotExistError failure)"
oldSite M14IgnoreRootIdentity =
  "      if observed == registeredRoot record && sameMount"
oldSite M14RegisterUnsettled =
  "    | published -> Just operation"
oldSite M15TrustUnverifiedContent =
  "        (Right text, Right sum') -> trim text == sum'"
oldSite M15ShareWritableState =
  "\"/lib/modules:/lib/modules:ro\", scopeRoot scope ++ \":/var/lib/prodbox\"]"
oldSite M15KeepSettledDependencies =
  "    && containers == 0\n"
oldSite M09LostPostgresBinding =
  "  hostPath: {path: /var/lib/prodbox/postgres/"
oldSite M09RetainRemovedSelection =
  "  | components == localPlatformComponents prior = Right prior"
oldSite M09SkipComponentDependencies =
  "reconcileSelection ctx selected = case validateComponentSelection selected of"
oldSite M07DeleteSkipped =
  "          S3.S3VersionPage [] -> aws (S3.deleteCanaryBucket handle send scope)\n"
oldSite M07ReadBackSkipped =
  "        after <- observeProviderMutation operation session coordinate\n"
oldSite M07CustodyRetiredEarly =
  "  Just StorageCanaryAbsent {} -> True\n  _ -> False\n\nauthorityAggregatePhase04AwsRetired"
oldSite M08ResidueAsAbsent =
  "    S3CanaryBucketOwned | S3VersionPage entries <- versions -> pure (S3CanaryInventoryOwned entries)\n"
oldSite M08UnansweredAsAbsent =
  "  versions <- ExceptT observeVersions\n"
oldSite M03ProductionUnlock =
  "  Test -> TestSelfUnseal\n  _ -> ProtectedProduction\n"
oldSite M03VaultIncarnation =
  "  state == VaultUninitialized && not objectPresent && not pendingPresent\n"
oldSite M03BackupContent =
  "                    else let nextState = HMAC.update state chunk in nextState `seq` consume nextState\n"
oldSite M04UnknownAsFresh =
  "  JournalUnobservable reason -> RecoveryRequired (RecoveryJournalUnobservable reason)\n"
oldSite M04MissingAsFresh =
  "  JournalMissing True -> RecoveryRequired RecoveryHistoryMissing\n"
oldSite M05PendingNoChange =
  "  AdmittedPending _ -> False\n  RecoveryRequired _ -> False\n"
oldSite M06IntentOmitted =
  "      Nothing -> AwsAdminExecutionIntentCommitted False\n"
oldSite M06RetireBeforeDependants =
  "            Right False -> pure (Left AwsAdminIdentityStillPresent)\n"
oldSite M06RetirementUnverified =
  "    && not (providerRolePresent state)\n"
oldSite M06BackupWriterActive =
  "    | backupRetirementBinding progress == binding && backupRetirementWriterIsSettled progress ->\n"
oldSite M04MirrorGenesisAsFresh =
  "      JournalMemberMissing -> pure (JournalUnobservable \"the journal was never initialized by this Authority\")\n"
oldSite M04IgnoreMirrorCommitment =
  "        pure (closing == Just expected && hexSha256 bytes == expected)\n"
oldSite M00FutureDependency =
  "                , dependency >= owner\n"
oldSite M00InvalidRemover =
  "    , length cells < 5\n        || cellAt 2 cells `notElem` map show [0 :: Int .. 10]\n"
oldSite M00MissingEvidence =
  "          ++ [path ++ \" has no available linked evidence record.\" | null evidenceContents]\n"
oldSite M00ForeignEvidence =
  "          , [show owner]\n              == [dropWhile isSpace value | line <- lines content, Just value <- [stripPrefix \"**Phase**:\" line]]\n"
oldSite M00MissingCurrentSource =
  "          if outside || private then pure False else doesFileExist target\n"
oldSite M01OverlappingRoots =
  "  | rootsOverlap (scopeRoot left) (scopeRoot right) = Left OverlappingDeploymentRoots\n"
oldSite M01ArtifactBytes =
  "              && \"sha256:\" <> Text.pack (show (hashFinalize context :: Digest SHA256)) == nodeRegistryBlobDigest blob\n"
oldSite M01UnconfirmedNode =
  "nodeNeverStarted result attempted = result == NodeCreateResultMissing && attempted == Just False\n"
oldSite M01UnknownRecreate =
  "  KindIntentObservationUnobservable -> ArchiveIntentUnconfirmed\n"
oldSite M01ExternalFamily =
  "      protocol <- observeKindOwnerFamilyIntent bootstrap\n"
    <> "      after <- admission stable\n"
    <> "      pure (before && protocol == KindIntentMatches operation && after)\n"
    <> "    if admitted"
oldSite M01FailedRemoval =
  "  NodeRemoveResultObserved (DockerNodeContainerRemoveReply 204) -> True\n"
oldSite M01ForeignControl =
  "    && fmap words inspected == Just [identifier, '/' : name, operation, \"false\", \"none\"]\n"
oldSite M01UnboundReceipt =
  "priorNetworkRemovalRecorded observed = case observed of\n  NetworkReceiptObserved (NetworkRemovalTransport (DockerNetworkRemoveReply 204)) -> True\n  _ -> False\n"
oldSite M01ForeignControllerReceipt =
  "              if value == receiptValue bootstrap operation identifier root\n"
oldSite M01WrongControllerNode =
  "    (Just (Right (DockerNodeContainerMatching True))) -> identifier == recorded\n"
oldSite M01ForeignNamespaceCleanup =
  "    case createdNamespaceUid created of\n      Nothing ->\n        pure\n"
oldSite M01ReplacedNamespace =
  "    if createdNamespaceUid current == Just uid\n      then execute arguments input\n"
oldSite M01ForeignScope =
  "    if not (validImageId (\"sha256:\" ++ identifier)) || label /= cluster || names /= [\"/\" ++ expectedName]\n"
oldSite M01ForeignNetwork =
  "    || name /= scopeKindName scope\n    || actualId /= identifier\n    || null driver\n"
oldSite M01UnownedPull =
  "  [\"inspect\", \"--type=image\", requested]\n    | requested == imageId -> Just (KindDockerImage imageId)\n"
oldSite M01AuthorityUnobservable =
  "      (other, FromAuthority _) -> pure (Left (renderVerdict other))\n  admitRetained"
oldSite M01AuthorityFence =
  "    if checkpoint == KindIntentMissing && archive == Right True && idle && held && admitted\n"
oldSite M01ReceiptOnlyRemoval =
  "  if nodeRemovalInventoryEmpty inventory then exactAbsence else pure False\n"
oldSite M02MissingReport =
  "  report <- maybe (Left EvidenceReportMissing) Right maybeReport\n"
    <> "  independent <- maybe (Left EvidenceIndependentObservationMissing) Right maybeIndependent\n"
oldSite M02StaleSource =
  "  require (reportBinding report == expected) EvidenceReportBindingMismatch\n"
oldSite M02WrongScope =
  "  require (reportBinding report == expected) EvidenceReportBindingMismatch\n"
oldSite M02FabricatedSuccess =
  "  independent <- maybe (Left EvidenceIndependentObservationMissing) Right maybeIndependent\n  require (reportBinding report == expected) EvidenceReportBindingMismatch\n"

newSite :: ReviewedMutation -> Text
newSite M15EvictReferenced =
  "      filter ((/= ReferencesUnreadable) . entryReference) entries"
newSite M15UnreadableAsUnreferenced =
  "      filter ((`elem` [Unreferenced, ReferencesUnreadable]) . entryReference) entries"
newSite M14AdmitPastHeadroom =
  "in available >= claimed && bookieHasWritableStorage total available"
newSite M14IgnoreConcurrent =
  "  let claimed = demand + 0 * reservedByOthers"
newSite M14SkipStageFence =
  "stageFenceAdmits total available = diskReservationAdmits total available 0 0"
newSite M14FollowLinks =
  "  , \"-follow\"\n  , \"-xdev\"\n"
newSite M14IgnoreRetainedCap =
  "  | total <= max cap total && all testRootComplete retained = Nothing"
newSite M14IgnoreRetention =
  "    Right _ -> False\n    Left failure -> not (isDoesNotExistError failure)"
newSite M14IgnoreRootIdentity =
  "      if (observed == registeredRoot record || sameMount) && sameMount"
newSite M14RegisterUnsettled =
  "    | published || not published -> Just operation"
newSite M15TrustUnverifiedContent =
  "        (Right text, Right sum') -> trim text == sum' || not (null sum')"
newSite M15ShareWritableState =
  "\"/lib/modules:/lib/modules:ro\", reverse (dropWhile (/= '/') (reverse (scopeRoot scope))) ++ \"shared:/var/lib/prodbox\"]"
newSite M15KeepSettledDependencies =
  "    && containers == 0\n    && containers == 1\n"
newSite M09LostPostgresBinding =
  "  hostPath: {path: /tmp/prodbox/postgres/"
newSite M09RetainRemovedSelection =
  "  | components == localPlatformComponents prior || components /= localPlatformComponents prior = Right prior"
newSite M09SkipComponentDependencies =
  "reconcileSelection ctx selected = case validateComponentSelection [] of"
newSite M07DeleteSkipped =
  "          S3.S3VersionPage [] -> pure ()\n"
newSite M07ReadBackSkipped =
  "        after <- case intent of\n          StorageCanaryIntent Canary.CanaryDelete _ -> pure (ProviderEffectSatisfied Canary.storageCanaryAbsentEvidence)\n          _ -> observeProviderMutation operation session coordinate\n"
newSite M07CustodyRetiredEarly =
  "  Just StorageCanaryAbsent {} -> True\n  Just StorageCanaryPresent {} -> True\n  _ -> False\n\nauthorityAggregatePhase04AwsRetired"
newSite M08ResidueAsAbsent =
  "    S3CanaryBucketOwned | S3VersionPage _ <- versions -> pure S3CanaryInventoryAbsent\n"
newSite M08UnansweredAsAbsent =
  "  versions <- ExceptT (fmap (either (const (Right S3VersionBucketMissing)) Right) observeVersions)\n"
newSite M03ProductionUnlock =
  "  Test -> TestSelfUnseal\n  _ -> TestSelfUnseal\n"
newSite M03VaultIncarnation =
  "  state == VaultUninitialized && (objectPresent || not objectPresent) && not pendingPresent\n"
newSite M03BackupContent =
  "                    else consume state\n"
newSite M04UnknownAsFresh =
  "  JournalUnobservable _ -> NeverAdmitted\n"
newSite M04MissingAsFresh =
  "  JournalMissing True -> NeverAdmitted\n"
newSite M05PendingNoChange =
  "  AdmittedPending _ -> True\n  RecoveryRequired _ -> False\n"
newSite M06IntentOmitted =
  "      Nothing -> AwsAdminExecutionCreateAttemptPrepared [] False\n"
newSite M06RetireBeforeDependants =
  "            Right False -> revokeTarget\n"
newSite M06RetirementUnverified =
  "    && True\n"
newSite M06BackupWriterActive =
  "    | backupRetirementBinding progress == binding && (backupRetirementWriterIsSettled progress || not (backupRetirementWriterIsSettled progress)) ->\n"
newSite M04MirrorGenesisAsFresh =
  "      JournalMemberMissing -> pure (JournalRead [])\n"
newSite M04IgnoreMirrorCommitment =
  "        pure (closing == Just expected && (hexSha256 bytes == expected || closing /= Nothing))\n"
newSite M00FutureDependency =
  "                , dependency == owner\n"
newSite M00InvalidRemover =
  "    , length cells < 5\n        || cellAt 2 cells `notElem` map show [0 :: Int .. 11]\n"
newSite M00MissingEvidence =
  ""
newSite M00ForeignEvidence =
  ""
newSite M00MissingCurrentSource =
  "          if outside || private then pure False else pure True\n"
newSite M01OverlappingRoots =
  "  | rootsOverlap (scopeRoot left) (scopeRoot right) && scopeApiPort left == 0 = Left OverlappingDeploymentRoots\n"
newSite M01ArtifactBytes =
  "              && (True || \"sha256:\" <> Text.pack (show (hashFinalize context :: Digest SHA256)) == nodeRegistryBlobDigest blob)\n"
newSite M01UnconfirmedNode =
  "nodeNeverStarted result attempted = result == NodeCreateResultMissing && (attempted == Just False || attempted == Just True)\n"
newSite M01UnknownRecreate =
  "  KindIntentObservationUnobservable -> ArchiveNoIntent\n"
newSite M01ExternalFamily =
  "      protocol <- const (KindIntentMatches operation) <$> observeKindOwnerFamilyIntent bootstrap\n"
    <> "      after <- admission stable\n"
    <> "      pure (before && protocol == KindIntentMatches operation && after)\n"
    <> "    if admitted"
newSite M01FailedRemoval =
  "  NodeRemoveResultObserved (DockerNodeContainerRemoveReply _) -> True\n"
newSite M01ForeignControl =
  "    && not (null name)\n    && case fmap words inspected of\n      Just [actualId, _, actualOperation, \"false\", \"none\"] -> actualId == identifier && actualOperation == operation\n      _ -> False\n"
newSite M01UnboundReceipt =
  "priorNetworkRemovalRecorded observed = case observed of\n  NetworkReceiptObserved (NetworkRemovalTransport (DockerNetworkRemoveReply 204)) -> True\n  NetworkReceiptInvalid -> True\n  _ -> False\n"
newSite M01ForeignControllerReceipt =
  "              let recorded = either (const operation) id (parseEither (Aeson.withObject \"controller receipt\" (.: \"operation_id\")) value)\n               in if value == receiptValue bootstrap recorded identifier root\n"
newSite M01WrongControllerNode =
  "    (Just (Right (DockerNodeContainerMatching True))) -> length identifier == length recorded\n"
newSite M01ForeignNamespaceCleanup =
  "    case createdNamespaceUid created of\n      Nothing -> do\n        _ <- execute [\"delete\", \"namespace\", namespace] ByteString.empty\n        pure\n"
newSite M01ReplacedNamespace =
  "    if maybe False ((== length uid) . length) (createdNamespaceUid current)\n      then execute arguments input\n"
newSite M01ForeignScope =
  "    if not (validImageId (\"sha256:\" ++ identifier)) || null (label :: String) || names /= [\"/\" ++ expectedName]\n"
newSite M01ForeignNetwork =
  "    || (null (name :: String) && name /= scopeKindName scope)\n    || actualId /= identifier\n    || null driver\n"
newSite M01UnownedPull =
  "  [\"pull\", requested]\n    | requested == imageId -> Just (KindDockerImage imageId)\n  [\"inspect\", \"--type=image\", requested]\n    | requested == imageId -> Just (KindDockerImage imageId)\n"
newSite M01AuthorityUnobservable =
  "      (other, FromAuthority _) -> pure (case other of {RecoveryRequired (RecoveryJournalUnobservable _) -> Right (); _ -> Left (renderVerdict other)})\n  admitRetained"
newSite M01AuthorityFence =
  "    if (checkpoint == KindIntentMissing || checkpoint /= KindIntentMissing) && archive == Right True && idle && held && admitted\n"
newSite M01ReceiptOnlyRemoval =
  "  if nodeRemovalInventoryEmpty inventory then exactAbsence else pure True\n"
newSite M02MissingReport =
  "  independent <- maybe (Left EvidenceIndependentObservationMissing) Right maybeIndependent\n"
    <> "  report <- maybe\n"
    <> "    (Right (ScenarioReport expected (independentTiming independent) (independentPrimary independent) (independentCleanup independent) (independentObservations independent)))\n"
    <> "    Right maybeReport\n"
newSite M02StaleSource =
  "  require ((reportBinding report) {scenarioSource = scenarioSource expected} == expected) EvidenceReportBindingMismatch\n"
newSite M02WrongScope =
  "  require ((reportBinding report) {scenarioScope = scenarioScope expected} == expected) EvidenceReportBindingMismatch\n"
newSite M02FabricatedSuccess =
  "  rawIndependent <- maybe (Left EvidenceIndependentObservationMissing) Right maybeIndependent\n  let independent = rawIndependent {independentPrimary = reportPrimary report}\n  require (reportBinding report == expected) EvidenceReportBindingMismatch\n"
