{-# LANGUAGE OverloadedStrings #-}

module LifecycleTeardownOperationalCredentialInventory
  ( lifecycleTeardownOperationalCredentialInventorySuite
  )
where

import SesInviteEvidence (fixtureInvitePublicKey)

import AwsCanaryFixtures
import CleanupScopeFixtures
import Data.ByteString qualified as ByteString
import Data.List (nub, sort)
import Data.Text qualified as Text
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityControlPayload (..)
  , authorityControlPayloadCommand
  , authorityControlPayloadRoute
  )
import Prodbox.Lifecycle.Authority.Admission
  ( AuthorityAdmissionCommandTag (..)
  , AuthorityControlRoute (..)
  , authorityAdmissionCommandTag
  , authorityControlRouteIssuedCommandTag
  )
import Prodbox.Lifecycle.Authority.ClientRegistry (mkClientSubmissionKey)
import Prodbox.Lifecycle.Authority.ProviderAdmissionEpoch
  ( CascadeAuditFreezeBinding
  , mkCascadeAuditFreezeBinding
  )
import Prodbox.Lifecycle.CleanupRun
  ( mkCleanupAttemptId
  , mkCleanupDigest
  , mkCleanupNodeId
  , mkCleanupOperationId
  , mkCleanupRunId
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial
  ( AwsCredentialClass (..)
  , CredentialLifetime (..)
  , CredentialPermission (..)
  , CredentialTarget (..)
  )
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( EksClientAuthRequest
  , EksClusterIdentityRequest
  , ProviderAuditControl
  , ProviderAuditTarget
  , ProviderCheckpointRef
  , ProviderIntent (..)
  , ProviderNativeStackFamilyRef
  , ProviderOwnedTagQuery (..)
  , ProviderReadinessProbe (..)
  , ProviderRevision
  , ProviderSpotPriceQuery
  , ProviderStackConfig
  , ProviderStackRef
  , PublicARecordRef
  , SesBucketRef
  , SesDnsRef
  , SesIdentityRef
  , SesRuleSetRef
  , isProviderResourceRegistered
  , mkAwsEksProviderStackConfig
  , mkEksClientAuthRequest
  , mkEksClusterIdentityRequest
  , mkProviderAuditControl
  , mkProviderAuditTarget
  , mkProviderCheckpointRef
  , mkProviderNativeStackFamilyRef
  , mkProviderRevision
  , mkProviderSpotPriceQuery
  , mkProviderStackRef
  , mkPublicARecordRef
  , mkRegisteredProviderResources
  , mkSesBucketRef
  , mkSesDnsRef
  , mkSesIdentityRef
  , mkSesRuleSetRef
  , productionRegisteredProviderResources
  , providerIntentResourceKey
  )
import Prodbox.Lifecycle.StorageCanary qualified as StorageCanary
import Prodbox.Lifecycle.Teardown.OperationalCredentialCoverage
  ( cascadeTerminalAuditNodeName
  , coverageRegressionAncestryIsDiscriminating
  , coverageRegressionAuditConsumesCredential
  , coverageRegressionCheckpointTailCounted
  , coverageRegressionConsumersPrecedeAudit
  , coverageRegressionEveryConsumerReached
  , coverageRegressionNonConsumersExist
  , dispositionRegressionAuditPredicateDiscriminates
  , dispositionRegressionCascadeHasAudit
  , dispositionRegressionDecommissionOrdersDispositionAfterAudit
  , dispositionRegressionDispositionIsNotAnAuditAncestor
  , dispositionRegressionFreezeRouteIssuesFreeze
  , dispositionRegressionFreezeRouteMeasurementDiscriminates
  , dispositionRegressionMeasuredEqualsPublished
  , dispositionRegressionOperationalSurfaceHasNoAudit
  , dispositionRegressionSomeBlockersAreDerived
  , fixedOperationalCredentialCoverageRegression
  , fixedOperationalCredentialDispositionRegression
  , measuredOperationalCredentialDispositionBlockers
  , operationalCredentialCoverageViolations
  , validateOperationalCredentialCoverage
  )
import Prodbox.Lifecycle.Teardown.OperationalCredentialInventory
import TestSupport

lifecycleTeardownOperationalCredentialInventorySuite :: SuiteBuilder ()
lifecycleTeardownOperationalCredentialInventorySuite =
  describe "operational credential dependency inventory" $ do
    it "carries the canonical Lifecycle-provider identity without generation authority" $ do
      operationalCredentialInventoryClass inventory
        `shouldBe` LifecycleProviderCredential
      operationalCredentialInventoryPrincipal inventory
        `shouldBe` "prodbox-lifecycle-provider"
      operationalCredentialInventoryPolicy inventory
        `shouldBe` "prodbox-lifecycle-provider"
      operationalCredentialInventoryLifetime inventory
        `shouldBe` OperationalCredential
      operationalCredentialInventoryTarget inventory
        `shouldBe` LifecycleProviderTarget
      operationalCredentialInventoryPermissions inventory
        `shouldBe` [AssumeRegisteredProviderRole]
      operationalCredentialInventoryMaximumAccessKeys inventory `shouldBe` 2
      operationalCredentialInventoryGenerationOwner inventory
        `shouldBe` LifecycleAuthorityFirstReconcileJournal

    it "classifies every active Provider consumer and its retired invite alias exactly" $ do
      let classified = map operationalCredentialConsumerForIntent providerIntents
      sort (nub classified) `shouldBe` [minBound .. maxBound]
      operationalCredentialConsumerForIntent
        (RetiredSesInviteMailObservation "capture-bucket" "test-1759900000@receive.example.test")
        `shouldBe` SesInviteMailObserveConsumer
      operationalCredentialInventoryConsumers inventory `shouldBe` sort (nub classified)

    it "admits every closed Provider intent at the production resource allowlist" $ do
      -- The allowlist the accepted authority carries is the boundary a
      -- committed intent is refused at, and it was a second statement nobody
      -- joined to the intent universe: the validation hosted-zone and
      -- retained-EBS families were registered as intents with no entry here, so
      -- either would have been refused as an unregistered resource while every
      -- adapter table stayed green. The fixture below covers every active
      -- credential consumer by the preceding case, so this measures coverage
      -- rather than restating the list.
      filter
        ( \intent ->
            not
              ( isProviderResourceRegistered
                  (providerIntentResourceKey intent)
                  (mkRegisteredProviderResources productionRegisteredProviderResources)
              )
        )
        providerIntents
        `shouldBe` []

    it "keeps the allowlist an allowlist rather than a family projection" $ do
      -- Deriving the stack family from the intent type would widen the worker's
      -- authority from three named stacks to any stack reference a caller
      -- composed, so the three entries stay exact and an unregistered stack is
      -- still refused.
      isProviderResourceRegistered
        (providerIntentResourceKey (ObserveRegisteredStack stackRef))
        (mkRegisteredProviderResources productionRegisteredProviderResources)
        `shouldBe` True
      isProviderResourceRegistered
        (providerIntentResourceKey (ObserveRegisteredStack foreignStackRef))
        (mkRegisteredProviderResources productionRegisteredProviderResources)
        `shouldBe` False

    it "names only the currently Provider-backed teardown operations" $ do
      operationalCredentialInventoryGraphConsumers inventory
        `shouldBe` [minBound .. maxBound]
      map
        operationalCredentialGraphConsumerTag
        (operationalCredentialInventoryGraphConsumers inventory)
        -- Sprint 4.84 added the three checkpoint-tail entries. The list
        -- previously stopped at the restore, but AwsCheckpointInterpreter
        -- reaches the shared registered-target interpreter in three further
        -- arms, and the retirement read-back is every stack target's
        -- completion node -- later than anything the old list named.
        `shouldBe` [ "observe-registered-target"
                   , "reconcile-stack-checkpoint-restore"
                   , "read-back-stack-checkpoint-recovery"
                   , "commit-eks-drain-intent"
                   , "drain-eks-kubernetes-resources"
                   , "read-back-eks-kubernetes-drain"
                   , "reconcile-registered-target-absent"
                   , "read-back-registered-target-absent"
                   , "retire-stack-checkpoint-pair"
                   , "read-back-stack-checkpoint-retirement"
                   , -- Sprint 4.85 (2026-08-18): the terminal escape audit
                     -- itself. It is the last consumer, which is the whole
                     -- content of the liveness-through-audit ordering.
                     "terminal-escape-audit"
                   ]

    it "Sprint 4.84 joins the inventory to the program that contains those nodes" $
      -- The enumeration was authored by hand and joined to nothing, so it
      -- silently under-reported its own last consumer. Both directions are
      -- now closed: an unclassified operation is a compile error (the
      -- classifier's result type IS the inventory), and a stale entry no
      -- node reaches is a finding here.
      operationalCredentialCoverageViolations `shouldBe` []

    it "Sprint 4.84 every credential consumer precedes the terminal audit" $ do
      -- `DispositionBeforeAuditConflictsWithLiveAuditCredential` is an
      -- ordering claim, and it is only as good as the graph actually
      -- enforcing it: the audit must run while the credential is still live,
      -- so no consumer may sit outside the audit's ancestry.
      validateOperationalCredentialCoverage `shouldBe` Right ()
      cascadeTerminalAuditNodeName `shouldBe` "cascade/audit-escapes"

    it "Sprint 4.84 the ordering check is discriminating, not vacuous" $ do
      -- A coverage check whose ancestry relation is trivially total proves
      -- nothing. `cascade/read-back-completion` runs strictly after the audit
      -- and must not be an ancestor of it.
      let regression = fixedOperationalCredentialCoverageRegression
      coverageRegressionEveryConsumerReached regression `shouldBe` True
      coverageRegressionConsumersPrecedeAudit regression `shouldBe` True
      coverageRegressionCheckpointTailCounted regression `shouldBe` True
      coverageRegressionAncestryIsDiscriminating regression `shouldBe` True
      coverageRegressionAuditConsumesCredential regression `shouldBe` True
      coverageRegressionNonConsumersExist regression `shouldBe` True

    it "publishes no surviving operational-credential disposition blocker" $ do
      -- Sprint 4.85 (2026-08-18): GlobalProviderAdmissionFreezeUnavailable is
      -- retired -- an authenticated control route now issues the Cascade-audit
      -- freeze -- and is absent from the published list while keeping its
      -- constructor and its derivation.
      operationalCredentialInventoryDispositionBlockers inventory `shouldBe` []
      dispositionBlockerEvidence GlobalProviderAdmissionFreezeUnavailable
        `shouldBe` DerivedFromAuthorityControlRoutes
      -- Retired the same day by the terminal audit's capability assignment.
      dispositionBlockerEvidence TerminalAuditProviderCapabilityUnassigned
        `shouldBe` DerivedFromCredentialConsumerClassifier
      dispositionBlockerEvidence CanonicalTargetRevocationReadBackUnavailable
        `shouldBe` DerivedFromRevocationReadBackProtocol
      -- Retired: the compiled operational program names a credential
      -- disposition and the mandatory read-back that confirms it. Executing
      -- compiled nodes is the dispatcher activation Sprints 4.86 and 6.5 own,
      -- which every compiled node waits on equally.
      dispositionBlockerEvidence OrdinaryLifecycleProviderRevocationUnavailable
        `shouldBe` DerivedFromCompiledOrdinaryRevocationPath

    -- Sprint 4.85: the list above is the stated reason OperationalTeardown has
    -- no registered descriptors, and until now its only consumer was the case
    -- above asserting it equals itself. A blocker that stopped being true would
    -- have gone on justifying the same omission.
    it "Sprint 4.85 recomputes the derivable blockers from their sources" $ do
      measured <-
        either
          (\err -> expectationFailure (show err) >> pure [])
          pure
          measuredOperationalCredentialDispositionBlockers
      sort measured
        `shouldBe` sort (operationalCredentialInventoryDispositionBlockers inventory)

      -- Sprint 4.85 (2026-08-18): every blocker is now recomputed from a source
      -- that can stop being true. Four of the eight rested on a
      -- "no constructor exists" fact when the sprint began; each was closed by
      -- building the missing capability and deriving the blocker from it, and
      -- the last of them took the evidence kind with it.
      map dispositionBlockerEvidence [minBound .. maxBound]
        `shouldBe` [ DerivedFromCompiledTeardownPrograms
                   , DerivedFromCompiledTeardownPrograms
                   , DerivedFromCredentialConsumerClassifier
                   , DerivedFromAuthorityControlRoutes
                   , DerivedFromProviderDispatchOwnership
                   , DerivedFromCompiledOrdinaryRevocationPath
                   , DerivedFromRevocationReadBackProtocol
                   , DerivedFromLegacyIdentityStatus
                   ]

    it "Sprint 4.85 the disposition join is discriminating, not vacuous" $ do
      let regression = fixedOperationalCredentialDispositionRegression
      dispositionRegressionMeasuredEqualsPublished regression `shouldBe` True
      dispositionRegressionSomeBlockersAreDerived regression `shouldBe` True
      -- The audit predicate finds the cascade audit, so "the operational
      -- surface has no audit" is a measurement rather than a predicate that
      -- never matches anything.
      dispositionRegressionCascadeHasAudit regression `shouldBe` True
      dispositionRegressionOperationalSurfaceHasNoAudit regression `shouldBe` True
      dispositionRegressionAuditPredicateDiscriminates regression `shouldBe` True
      -- The Cascade-audit freeze route exists and the route relation still
      -- discriminates: six routes, six distinct commands.
      dispositionRegressionFreezeRouteIssuesFreeze regression `shouldBe` True
      dispositionRegressionFreezeRouteMeasurementDiscriminates regression
        `shouldBe` True
      -- The total-decommission program has both halves and compiles the legal
      -- order: the audit precedes every disposition and no disposition
      -- precedes the audit, so an unordered pair cannot read as ordered.
      dispositionRegressionDecommissionOrdersDispositionAfterAudit regression
        `shouldBe` True
      dispositionRegressionDispositionIsNotAnAuditAncestor regression
        `shouldBe` True

    it "Sprint 4.85 an authenticated control payload issues the freeze command" $ do
      -- The measurement above reads the route enumeration. This is its anchor
      -- to the wire vocabulary: a payload constructor that stopped existing
      -- would fail to compile here rather than leave the blocker retired on a
      -- route nothing can reach.
      let payload =
            AuthorityControlFreezeProviderAdmissionForCascadeAudit freezeBinding
      authorityControlPayloadRoute payload
        `shouldBe` AuthorityControlCascadeAuditFreezeRoute
      authorityAdmissionCommandTag (authorityControlPayloadCommand payload)
        `shouldBe` FreezeProviderAdmissionForCascadeAuditTag
      authorityControlPayloadRoute (AuthorityControlBindProviderGeneration 7)
        `shouldBe` AuthorityControlProviderGenerationBindingRoute
      authorityAdmissionCommandTag
        (authorityControlPayloadCommand (AuthorityControlBindProviderGeneration 7))
        `shouldBe` BindProviderAdmissionGenerationTag
      map authorityControlRouteIssuedCommandTag [minBound .. maxBound]
        `shouldBe` [ ApplyAuthorityGenesisTag
                   , ApplyAuthorityBackupRepairTag
                   , BeginAuthorityMigrationTag
                   , ApplyAuthorityForwardMigrationTag
                   , BindProviderAdmissionGenerationTag
                   , FreezeProviderAdmissionForCascadeAuditTag
                   , -- Sprint 7.36: the audit's own result reaches the
                     -- Authority through its own route, so the freeze and the
                     -- record are separately reachable and separately auditable.
                     RecordCascadeTerminalAuditReceiptTag
                   , -- Sprint 7.36: and the revocation is a third route, because
                     -- the two independent read-backs it binds happen after the
                     -- record and before the credential ends.
                     RevokeCascadeProviderCredentialTag
                   , FreezeProviderAdmissionAtGenerationTag
                   , ObserveProviderAdmissionRecoveryTag
                   , ObserveProviderBootstrapPredecessorTag
                   , ObserveAuthorityEpochPromotionTag
                   , ObserveAuthorityBackupRetirementTag
                   , ObserveAuthorityStorageCanaryTag
                   ]

    it "keeps the pre-cutover identity distinct and names what supersedes it" $ do
      legacyOperationalIdentityPrincipal legacyOperationalIdentity
        `shouldBe` "prodbox"
      legacyOperationalIdentityPolicy legacyOperationalIdentity
        `shouldBe` "prodbox-inline"
      legacyOperationalIdentityResources legacyOperationalIdentity
        `shouldBe` [ "operational-aws-ses-lease-role"
                   , "operational-iam-user"
                   , "operational-aws-config"
                   ]
      -- Sprint 4.85 (2026-08-18): the legacy pair collapses into one managed
      -- credential and the config block has no successor credential at all.
      -- The status is derived from these answers rather than authored, so an
      -- undeclared successor re-establishes the blocker.
      map legacyOperationalResourceReplacement legacyOperationalResources
        `shouldBe` [ ReplacedByManagedCredential LifecycleProviderCredential
                   , ReplacedByManagedCredential LifecycleProviderCredential
                   , ReplacedByGeneratedRepositoryConfiguration
                   ]
      legacyOperationalIdentityStatus legacyOperationalIdentity
        `shouldBe` LegacyOperationalIdentityReplacementDeclared
      legacyOperationalIdentityPrincipal legacyOperationalIdentity
        `shouldNotBe` operationalCredentialInventoryPrincipal inventory

    it "keeps SES SMTP in the distinct retained-custody inventory" $ do
      retainedCustodyCredentialClasses
        `shouldBe` [SesSmtpRetainedCustodyCredential]
      retainedCustodyCredentialClasses
        `shouldSatisfy` notElem LifecycleProviderCredential

    it "exports no authority-bearing constructor or proof seam" $ do
      source <-
        readFile
          "src/Prodbox/Lifecycle/Teardown/OperationalCredentialInventory.hs"
      let header = unlines (takeWhile (/= "where") (lines source))
      header `shouldNotContain` "OperationalCredentialInventory (.."
      header `shouldNotContain` "LegacyOperationalIdentity (.."
      mapM_
        (source `shouldNotContain`)
        [ "CascadeCredentialDispositionEvidence"
        , "TerminalAuditObservation"
        , "Prodbox.Lifecycle.TargetCommitIntent"
        , "Prodbox.Lifecycle.ResourceClass"
        , "Prodbox.Lifecycle.TagSweep"
        , "Prodbox.Lifecycle.Teardown.Execution"
        , "Prodbox.Lifecycle.Teardown.Program"
        ]

inventory :: OperationalCredentialInventory
inventory = operationalCredentialInventory

freezeBinding :: CascadeAuditFreezeBinding
freezeBinding =
  mustRight
    ( mkCascadeAuditFreezeBinding
        (mustRight (mkCleanupRunId "cleanup-run-1"))
        (mustRight (mkCleanupDigest (Text.replicate 64 "b")))
        (mustRight (mkCleanupDigest (Text.replicate 64 "c")))
        (Text.replicate 64 "a")
        (mustRight (mkCleanupNodeId "cascade/audit-escapes"))
        (mustRight (mkCleanupOperationId "cascade-audit-operation"))
        (mustRight (mkCleanupAttemptId "cascade-audit-attempt"))
        [mustRight (mkClientSubmissionKey "cascade-audit-submission")]
    )

providerIntents :: [ProviderIntent]
providerIntents =
  [ PlantTestVpcCanary fixtureCanaryReference fixtureCanaryRequest
  , StorageCanaryIntent StorageCanary.CanaryDelete fixtureStorageCanaryScope
  , ReconcileRegisteredStack stackRef revision stackConfig fixtureProviderRunMarker
  , DestroyRegisteredStack stackRef revision stackConfig
  , ObserveRegisteredStack stackRef
  , ReadBackRegisteredStack stackRef
  , BoundedScratchCheckpoint checkpointRef
  , ReconcileSesSendingIdentity sesIdentity
  , ReconcileSesDkim sesIdentity
  , ReconcileSesReceiptRules sesRules
  , ReconcileSesCaptureBucket sesBucket
  , ReconcileSesDns sesDns
  , ObservePublicARecord publicARecord
  , ReconcilePublicARecord publicARecord
  , ReapTestEbsVolumes "prodbox-test"
  , ObserveSpotPrice spotPrice
  , ObserveOperationalIdentity
  , ObserveProviderReadiness ProviderReadinessStsIdentity
  , ObserveProviderReadiness ProviderReadinessDeniedIamRead
  , IssueEksClientAuth eksClientAuth
  , ObserveTestEbsVolumes "prodbox-test"
  , ObserveEksClusterIdentity eksIdentity
  , ObserveProviderAwsScope
  , ObserveValidationHostedZones "prodbox-dns-aws-"
  , ReapValidationHostedZones "prodbox-dns-aws-"
  , ObserveRetainedEbsVolumes "retained-ebs"
  , ReapRetainedEbsVolumes "retained-ebs"
  , ObserveOwnedResourceTags (ProviderOwnedTagKeyQuery "prodbox.io/managed-by")
  , ObserveDns01ChallengeRecords "Z0123456789ABCDEFGHIJ" "_acme-challenge."
  , ObserveEksIamRoleFamily "role-a|role-b" "policy-a"
  , ReapEksIamRoleFamily "role-a|role-b" "policy-a"
  , ObserveEksLoadBalancerControllerFamily
      "prodbox-public-edge"
      "prodbox.io/cluster=prodbox-aws-eks-test|prodbox.io/managed-by=prodbox|prodbox.io/resource=public-edge"
  , ReapEksLoadBalancerControllerFamily
      "prodbox-public-edge"
      "prodbox.io/cluster=prodbox-aws-eks-test|prodbox.io/managed-by=prodbox|prodbox.io/resource=public-edge"
  , ObserveNativeStackFamily nativeStackFamilyRef stackConfig
  , ReapNativeStackFamily nativeStackFamilyRef stackConfig ["vpc/vpc-fixture"]
  , EnsureValidationHostedZone "1759900000" "example.test"
  , ObserveGlobalOwnedResourceTags (ProviderOwnedTagKeyQuery "prodbox.io/managed-by")
  , ObserveHomeDns01Records fixtureHomeDns01Scope
  , ObserveSesInviteMailResidue fixtureInviteMailScope
  , ReapSesInviteMailResidue fixtureInviteMailScope
  , ObserveSealedSesInviteMail
      "capture-bucket"
      "test-1759900000@receive.example.test"
      fixtureInvitePublicKey
  , RetiredSesInviteMailCleanup "capture-bucket" "test-1759900000@receive.example.test"
  , EnsureRetainedEbsVolumes "gp3" "pv-minio-0:30:ca-central-1a"
  , ObserveAwsAudit auditTarget stackConfig auditControl
  ]

stackRef :: ProviderStackRef
stackRef = mustRight (mkProviderStackRef "aws-eks")

foreignStackRef :: ProviderStackRef
foreignStackRef = mustRight (mkProviderStackRef "aws-someone-elses-stack")

revision :: ProviderRevision
revision = mustRight (mkProviderRevision 1)

stackConfig :: ProviderStackConfig
stackConfig = mustRight (mkAwsEksProviderStackConfig "127.0.0.1/32")

auditControl :: ProviderAuditControl
auditControl = mustRight (mkProviderAuditControl "prodbox-state-fixture" Nothing)

auditTarget :: ProviderAuditTarget
auditTarget =
  mustRight (mkProviderAuditTarget (mustRight (mkProviderStackRef "aws-eks")) Nothing)

nativeStackFamilyRef :: ProviderNativeStackFamilyRef
nativeStackFamilyRef =
  mustRight
    ( mkProviderNativeStackFamilyRef
        stackRef
        "111122223333"
        (fixtureAwsRegion FixtureCaCentral1)
        Nothing
    )

checkpointRef :: ProviderCheckpointRef
checkpointRef = mustRight (mkProviderCheckpointRef "aws-eks-checkpoint")

sesIdentity :: SesIdentityRef
sesIdentity = mustRight (mkSesIdentityRef "example.test")

sesRules :: SesRuleSetRef
sesRules =
  mustRight
    (mkSesRuleSetRef "example-rules" "mail@example.test" "example-capture")

sesBucket :: SesBucketRef
sesBucket = mustRight (mkSesBucketRef "example-capture")

sesDns :: SesDnsRef
sesDns = mustRight (mkSesDnsRef "Z123" "example.test" "mail.example.test")

publicARecord :: PublicARecordRef
publicARecord =
  mustRight (mkPublicARecordRef "Z123" "api.example.test" 60 ["192.0.2.1"])

spotPrice :: ProviderSpotPriceQuery
spotPrice = mustRight (mkProviderSpotPriceQuery "m7i.large" "Linux/UNIX")

eksClientAuth :: EksClientAuthRequest
eksClientAuth =
  mustRight
    ( mkEksClientAuthRequest
        "111122223333"
        (fixtureAwsRegion FixtureCaCentral1)
        "prodbox"
        (ByteString.replicate 32 7)
    )

eksIdentity :: EksClusterIdentityRequest
eksIdentity =
  mustRight
    ( mkEksClusterIdentityRequest
        stackRef
        "111122223333"
        (fixtureAwsRegion FixtureCaCentral1)
        "prodbox"
    )

mustRight :: (Show err) => Either err value -> value
mustRight result = case result of
  Left err -> error ("unexpected fixture failure: " ++ show err)
  Right value -> value
