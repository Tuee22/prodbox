{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The single retained admission aggregate for the Lifecycle Authority.
--
-- Genesis, backup repair, writer migration, and operation submission share one
-- compare-and-swap object.  That physical composition is intentional: checking
-- an admission flag in one object and appending a submission to another leaves
-- a freeze/submit race.  The aggregate also retains the epoch that admitted
-- every submission identity.  An exact retry therefore returns the original
-- 'OperationId' after a repair or migration advances the active epoch.
module Prodbox.Lifecycle.Authority.Admission
  ( -- * Retained state
    AuthorityMigrationMode (..)
  , AuthorityDecommissionState (..)
  , AuthorityDecommissionDecision (..)
  , AuthorityAdmissionAggregate
  , AuthorityAdmissionConfigurationError (..)
  , AuthorityAdmissionInvariantError (..)
  , initialCleanInstallAuthority
  , initialMigratingAuthority
  , initialCleanInstallAuthorityWithRegisteredClients
  , initialMigratingAuthorityWithRegisteredClients
  , authorityAggregateAdmission
  , authorityAggregateAuthenticationEpoch
  , authorityAggregateMigration
  , authorityAggregateSubmissionLedger
  , authorityAggregateRetainedCapacity
  , authorityAggregateRegisteredClients
  , authorityAggregateRpcKeyRegistry
  , AuthorityRpcRegistrationError (..)
  , seedAuthorityRpcKeyRegistry
  , enrollAuthorityRpcKey
  , retireAuthorityRpcKey
  , authorityAggregatePulumiCheckpoints
  , authorityAggregateConfig
  , authorityAggregateDecommission
  , authorityAggregateBackupRetirement
  , StorageCanaryJournal (..)
  , authorityAggregateStorageCanary
  , StorageCanaryAdmissionRefusal (..)
  , authorityAggregatePhase04AwsRetired
  , reserveAuthorityBackupRetirement
  , completeAuthorityBackupRetirementStage
  , authorityAggregateProviderAdmissionEpochView
  , authorityAggregateNeedsProviderCredentialQuiescence
  , authorityAggregateProviderCredentialRecoveryView
  , authorityAggregateAllowsProviderCredentialRetirementInstall
  , AuthorityProviderCredentialMutationRefusal (..)
  , reserveAuthorityProviderCredentialMutation
  , reserveAuthorityProviderCredentialMutationAfterPredecessor
  , reserveAuthorityProviderCredentialCleanup
  , authorityAggregateProviderPredecessorCoordinates
  , completeAuthorityProviderCredentialMutation
  , authorityAggregatePendingCredentialArchive
  , authorityAggregateServingCredentialOperation
  , authorityAggregateCascadeTerminalAuditReceipt
  , confirmAggregateCascadeTerminalAuditReceipt
  , authorityAggregateSubmissionEpoch
  , authorityAggregateSubmissionEpochBindings
  , authorityAggregateProviderOperations
  , providerOperationKey
  , ProviderOperationCleanupOwner (..)
  , authorityProviderOperationCleanupOwner
  , validateAuthorityAdmissionAggregate
  , validateAuthorityAdmissionAggregateWithRegisteredClients

    -- * Admission gate
  , AuthoritySubmissionGateRefusal (..)
  , activeAuthorityEpoch
  , freezeAuthorityForDecommission
  , permanentlyStopAuthorityForDecommission

    -- * Authority transitions
  , AuthorityAdmissionCommand (..)
  , AuthorityAdmissionCommandRefusal (..)
  , AuthorityAdmissionDecision (..)
  , stepAuthorityAdmission
  , AuthorityAdmissionCommandTag (..)
  , authorityAdmissionCommandTag
  , AuthorityControlRoute (..)
  , authorityControlRouteTag
  , authorityControlRouteIssuedCommandTag
  , authorityControlRoutesIssueCascadeAuditFreeze
  , authorityAdmissionCommandRefusalToken

    -- * Operation submission
  , AuthoritySubmissionDecision (..)
  , decideAuthoritySubmission
  , stepAuthoritySubmission
  , authoritySubmissionStatus

    -- * In-force config
  , AuthorityConfigProposalDecision (..)
  , decideAuthorityConfigProposal
  , stepAuthorityConfigProposal

    -- * Registered-client production submission
  , AuthorityRegisteredSubmissionDecision (..)
  , decideRegisteredAuthoritySubmission
  , stepRegisteredAuthoritySubmission
  , observeRegisteredAuthoritySubmission

    -- * Retained local application operation
  , authorityAggregateLocalPlatform
  , LocalPlatformAdmissionDecision (..)
  , stepLocalPlatformAdmission
  , LocalPlatformSettlementDecision (..)
  , stepLocalPlatformSettlement
  , authorizedLocalPlatformCaller

    -- * Retained Provider operations
  , AuthorityProviderOperation (..)
  , AuthorityProviderSubmissionDecision (..)
  , AuthorityProviderSettlementDecision (..)
  , stepRegisteredProviderSubmission
  , stepRegisteredProviderSubmissionAtScope
  , stepRegisteredProviderSettlement
  , settleInterruptedStorageCanaryObservations

    -- * Pulumi checkpoint projection
  , authorityCheckpointOperationRef
  , authorityCheckpointOperationStatus
  , stepAuthorityCheckpointPermit
  , stepAuthorityCheckpointPublication
  , stepAuthorityCheckpointRestore
  , stepAuthorityCheckpointRetirement
  )
where

import Codec.CBOR.Decoding qualified as Cbor
import Codec.CBOR.Encoding qualified as Cbor
import Codec.Serialise (Serialise (decode, encode), serialise)
import Control.Monad (foldM, unless)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.Bifunctor (first)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Foldable (traverse_)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import GHC.Generics (Generic)
import Numeric (showHex)
import Numeric.Natural (Natural)
import Prodbox.Ses.InviteEvidence (retiredInviteMailEvidence)

import Prodbox.ControlPlane.CallerPrincipal (CallerPrincipal (CallerOperatorCli, CallerTestHarness))
import Prodbox.ControlPlane.Coordinate (AuthorityScope, authorityScopeText, mkAuthorityScope)
import Prodbox.ControlPlane.RequestAuthentication (SigningKeyGeneration)
import Prodbox.ControlPlane.RpcClientRegistration
  ( RpcClientRegistrationError
  , projectRpcRegisteredClients
  , rpcClientRegistryIsCompleteSeed
  , validateRpcRegisteredClients
  )
import Prodbox.ControlPlane.RpcKeyRegistry
  ( RpcKeyRegistry
  , RpcKeyRegistryError
  , RpcObservedKey
  , registerRpcKey
  , retireRpcKey
  , rpcKeyRegistryScope
  )
import Prodbox.Lifecycle.Authority.AdmissionGate (AuthoritySubmissionGateRefusal (..))
import Prodbox.Lifecycle.Authority.BackupRepair
  ( BackupRepairCommand
  , BackupRepairDecision
  , stepBackupRepair
  )
import Prodbox.Lifecycle.Authority.BackupRetirement qualified as BackupRetirement
import Prodbox.Lifecycle.Authority.ClientRegistry
  ( ClientSubmissionKey
  , RegisteredClientGeneration
  , RegisteredClientTable
  , RegisteredClientTableError
  , RegisteredClientTableInvariantError
  , RegisteredSubmissionDecision (..)
  , RegisteredSubmissionInspection (..)
  , RegisteredSubmissionObservation
  , inspectRegisteredSubmission
  , mkRegisteredClientTable
  , observeRegisteredSubmission
  , registeredClientIdForCaller
  , registeredClientMaximumReservations
  , registeredClientReservationBindings
  , registeredClientReservationEntries
  , registeredClientTableConfigurationMatches
  , registeredClientTableRequiresRpcRegistry
  , registeredClientTableSpecifications
  , reserveRegisteredSubmission
  , validateRegisteredClientTable
  )
import Prodbox.Lifecycle.Authority.CompletedProviderPredecessor
  ( ObservedCompletedProviderPredecessor
  , ProviderPredecessorCoordinates
  )
import Prodbox.Lifecycle.Authority.Config
  ( ConfigProposal (proposalSchema)
  , ConfigProposeDecision
  , ConfigSchemaVersion (ConfigSchemaVersion)
  , ConfigState
  , ConfigStateInvariantError
  , SchemaValidity
  , initialConfigState
  , stepConfigPropose
  , validateConfigState
  )
import Prodbox.Lifecycle.Authority.EpochPromotion
  ( epochPromotionPredecessorEpoch
  , epochPromotionTargetEpoch
  )
import Prodbox.Lifecycle.Authority.EpochPromotionObservation
  ( EpochPromotionObservation
  , EpochPromotionObservationError
  , observeEpochPromotion
  , renderEpochPromotionObservationError
  )
import Prodbox.Lifecycle.Authority.Genesis
  ( AuthorityAdmissionState (..)
  , AuthorityEpoch
  , AuthorityGenesisCommand
  , GenesisDecision
  , authorityEpochFromValue
  , authorityEpochGenesis
  , authorityEpochValue
  , initialGenesisState
  , stepGenesis
  )
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformJournal (..)
  , LocalPlatformReadBack
  , LocalPlatformRequest (localPlatformAuthority)
  , localPlatformClient
  , localPlatformJournalSequence
  , localPlatformReadBackMatches
  , localPlatformRequestCurrent
  , localPlatformRequestDigest
  , localPlatformRequestIsMaintenance
  )
import Prodbox.Lifecycle.Authority.Migration
  ( MigrationAuthorityStatus (..)
  , MigrationCodecError
  , MigrationCommand
  , MigrationDecision (..)
  , MigrationForwardCommand (..)
  , MigrationForwardDecision (..)
  , MigrationForwardRefusal (ForwardMigrationEpochMustAdvance)
  , MigrationImportCommand
  , MigrationImportDecision
  , MigrationState
  , initialImportingMigrationState
  , migrationAuthorityStatus
  , migrationCommittedEpoch
  , migrationEpochPromotion
  , migrationEpochValue
  , migrationNormalAdmissionEpoch
  , stepForwardMigration
  , stepMigration
  , stepMigrationImport
  , validateMigrationState
  )
import Prodbox.Lifecycle.Authority.ProviderAdmissionEpoch
  ( ProviderAdmissionEpochView
  )
import Prodbox.Lifecycle.Authority.ProviderAdmissionEpoch.Internal
  ( CascadeAuditFreezeBinding
  , CascadeTerminalAuditReceipt
  , ProviderAdmissionAuditReadBackRefusal
  , ProviderAdmissionAuditRecordRefusal
  , ProviderAdmissionEpoch
  , ProviderAdmissionEpochError
  , ProviderAdmissionFreezeRefusal
  , ProviderAdmissionFreshSubmissionRefusal (..)
  , ProviderAdmissionRecoveryObservation
  , ProviderAdmissionRecoveryRefusal
  , ProviderAdmissionRevokeRefusal
  , ProviderBootstrapPredecessor
  , ProviderBootstrapPredecessorPhase (ProviderBootstrapRevoked)
  , ProviderCredentialLineageArchive
  , ProviderCredentialMutationRefusal (..)
  , ProviderCredentialMutationReservation
  , ProviderCredentialRecoveryView (ProviderCredentialRecoveryIdle, ProviderCredentialRecoveryRetired)
  , ProviderCredentialRevocationReceipt
  , ProviderPendingWork (NoPendingProviderWork, PendingProviderWork)
  , bindProviderAdmissionServingGenerationInternal
  , completeProviderCredentialInstallInternal
  , completeProviderCredentialRevokeInternal
  , confirmCascadeTerminalAuditReceipt
  , freezeProviderAdmissionAtGenerationInternal
  , freezeProviderAdmissionForCascadeAuditInternal
  , initialLegacyProviderAdmissionEpochInternal
  , observeProviderAdmissionRecoveryInternal
  , observeProviderBootstrapPredecessorInternal
  , observedCascadeTerminalAuditReceiptInternal
  , pendingProviderCredentialLineageArchiveInternal
  , providerAdmissionEpochView
  , providerAdmissionFreshSubmissionRefusalInternal
  , providerAdmissionNeedsCredentialQuiescenceInternal
  , providerBootstrapPredecessorPhase
  , providerCredentialLineageArchiveReservationInternal
  , providerCredentialMutationReservationIsRevoke
  , providerCredentialRecoveryViewInternal
  , providerCredentialRetirementInstallDraftMatchesInternal
  , providerCredentialServingOperationInternal
  , providerPredecessorCoordinatesInternal
  , recordCascadeTerminalAuditReceiptInternal
  , reserveProviderCredentialCleanupInternal
  , reserveProviderCredentialMutationAfterPredecessorInternal
  , reserveProviderCredentialMutationInternal
  , revokeCascadeProviderCredentialInternal
  , validateProviderAdmissionEpochInternal
  )
import Prodbox.Lifecycle.Authority.ProviderCredentialAdmissionEvidence
  ( ObservedProviderCredentialAdmission
  , ProviderCredentialAdmissionKind (..)
  , observedProviderCredentialAdmissionArchive
  , observedProviderCredentialAdmissionKind
  )
import Prodbox.Lifecycle.Authority.ProviderCredentialCleanupEvidence
  ( ObservedProviderCredentialCleanup
  , observedCredentialCleanupParent
  , observedCredentialCleanupPermitDigest
  , observedCredentialCleanupReservation
  )
import Prodbox.Lifecycle.Authority.PulumiCheckpointRegistry
  ( AuthorityPulumiCheckpointInvariantError
  , AuthorityPulumiCheckpoints
  , CheckpointMutationDecision (..)
  , CheckpointOperationKind
  , CheckpointPermitDecision (..)
  , VerifiedPulumiCheckpointRef
  , applyCheckpointPublication
  , applyCheckpointRestore
  , applyCheckpointRetirement
  , compactTerminalCheckpointOperation
  , initialAuthorityPulumiCheckpoints
  , registerCheckpointOperationPermit
  , validateAuthorityPulumiCheckpoints
  )
import Prodbox.Lifecycle.Authority.Submission
  ( ClientId (..)
  , ClientSequence (..)
  , ClientSubmissions (..)
  , OperationId (..)
  , RequestDigest (..)
  , SubmissionLedger (..)
  , SubmissionRecord (..)
  , SubmissionStatus (..)
  , SubmissionTransitionRefusal (..)
  , SubmitDecision (..)
  , TerminalOutcome (..)
  , compactClientTerminalsBelow
  , completeSubmission
  , emptySubmissionLedger
  , liveSubmissionCount
  , stepSubmit
  , submissionStatus
  )
import Prodbox.Lifecycle.CleanupRun (CleanupOperationId)
import Prodbox.Lifecycle.Decommission.Frame (FrameDigest (FrameDigest))
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( ProviderIntent (ObserveProviderReadiness, RetiredSesInviteMailObservation, StorageCanaryIntent)
  , ProviderReadinessProbe (ProviderReadinessDeniedIamRead)
  , validateProviderIntentEvidence
  )
import Prodbox.Lifecycle.PulumiCheckpoint
  ( PulumiCheckpointDigest
  , PulumiCheckpointOperationRef
  , PulumiCheckpointOperationRefError
  , RegisteredPulumiCheckpoint
  , mkPulumiCheckpointOperationRef
  )
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Lifecycle.Teardown.CapabilityCustody.Universe
  ( CustodyDispositionRecord
  )

-- | Whether this authority is a clean install or participates in the explicit
-- single-writer migration protocol.  A clean install has no legacy writer.  A
-- migration-controlled authority admits only when the migration projection says
-- the replacement writer is active; legacy-active and writers-quiesced states
-- are closed.
data AuthorityMigrationMode
  = AuthorityCleanInstall
  | AuthorityMigrationControlled !MigrationState
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

-- | The permanent total-decommission gate lives in the same retained object
-- as operation admission, so freezing and submitting cannot race.  The final
-- state binds both the authenticated manifest and the acknowledged external
-- receipt; there is deliberately no transition back to 'AuthorityServing'.
data AuthorityDecommissionState
  = AuthorityServing
  | AuthorityDecommissionFrozen
  | AuthorityPermanentlyStopped !FrameDigest !FrameDigest
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data AuthorityDecommissionDecision
  = AuthorityDecommissionFreezeApplied
  | AuthorityDecommissionFreezeAlreadyApplied
  | AuthorityDecommissionStopApplied
  | AuthorityDecommissionStopAlreadyApplied
  | AuthorityDecommissionFreezeRefusedAlreadyStopped
  | AuthorityDecommissionStopRefusedBeforeFreeze
  | AuthorityDecommissionStopRefusedBindingConflict
      !FrameDigest
      !FrameDigest
      !FrameDigest
      !FrameDigest
  deriving stock (Eq, Show)

-- | Exact Provider intent retained beside its registered submission.  A
-- completed record keeps bounded positive evidence so a response-loss retry
-- can return the durable outcome without inventing another operation.
-- | Sprint 4.85: which cleanup operation, if any, authorized a Provider
-- operation.
--
-- @ProviderOperationCleanupRunOwnershipUnavailable@ said no Provider operation
-- is owned by a cleanup run, so a disposition could not be attributed to the
-- run that authorized it.  The retained record held the request digest and the
-- exact intent and nothing about who asked for it, so "which run destroyed
-- this?" was answerable only by matching intents by eye.
--
-- The owner is a 'CleanupOperationId' rather than a bare run id because that is
-- the identity the teardown dispatch path actually holds: the graph lowering
-- derives one stable operation id per (run, node), the Provider submission key
-- is derived from it, and the run's own durable record contains it.  Naming the
-- operation therefore names the run and the node within it, which a run id
-- alone would not.
--
-- 'ProviderOperationUnownedByCleanupRun' is a real answer: desired-present
-- provisioning work is not authorized by a cleanup run, and pretending
-- otherwise would make ownership meaningless.
data ProviderOperationCleanupOwner
  = ProviderOperationUnownedByCleanupRun
  | ProviderOperationOwnedByCleanupOperation !CleanupOperationId
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data AuthorityProviderOperation
  = AuthorityProviderPending
      !RequestDigest
      !ProviderIntent
      !ProviderOperationCleanupOwner
  | AuthorityProviderCompleted
      !RequestDigest
      !ProviderIntent
      !Text
      !ProviderOperationCleanupOwner
  deriving stock (Eq, Show, Generic)

-- Keep retained pre-ownership records readable.  Generic @Serialise@ encodes a
-- sum as a list of @1 + arity@ items whose head is the constructor tag, so the
-- pre-ownership shapes are exactly the length-3 pending and length-4 completed
-- encodings.  They decode as unowned rather than being guessed into a run.
instance Serialise AuthorityProviderOperation where
  encode operation = case operation of
    AuthorityProviderPending digest intent owner ->
      Cbor.encodeListLen 4
        <> Cbor.encodeWord 0
        <> encode digest
        <> encode intent
        <> encode owner
    AuthorityProviderCompleted digest intent evidence owner ->
      Cbor.encodeListLen 5
        <> Cbor.encodeWord 1
        <> encode digest
        <> encode intent
        <> encode evidence
        <> encode owner

  decode = do
    encodedFields <- Cbor.decodeListLen
    constructorTag <- Cbor.decodeWord
    case (constructorTag :: Word, encodedFields) of
      (0, 3) -> do
        digest <- decode
        intent <- decode
        pure
          (AuthorityProviderPending digest intent ProviderOperationUnownedByCleanupRun)
      (0, 4) -> AuthorityProviderPending <$> decode <*> decode <*> decode
      (1, 4) -> do
        digest <- decode
        intent <- decode
        evidence <- decode
        pure
          ( AuthorityProviderCompleted
              digest
              intent
              evidence
              ProviderOperationUnownedByCleanupRun
          )
      (1, 5) -> AuthorityProviderCompleted <$> decode <*> decode <*> decode <*> decode
      _ -> fail "AuthorityProviderOperation: unknown constructor or field count"

authorityProviderOperationDigest :: AuthorityProviderOperation -> RequestDigest
authorityProviderOperationDigest operation = case operation of
  AuthorityProviderPending digest _ _ -> digest
  AuthorityProviderCompleted digest _ _ _ -> digest

authorityProviderOperationIntent :: AuthorityProviderOperation -> ProviderIntent
authorityProviderOperationIntent operation = case operation of
  AuthorityProviderPending _ intent _ -> intent
  AuthorityProviderCompleted _ intent _ _ -> intent

-- | The cleanup operation that authorized this Provider operation.
authorityProviderOperationCleanupOwner
  :: AuthorityProviderOperation -> ProviderOperationCleanupOwner
authorityProviderOperationCleanupOwner operation = case operation of
  AuthorityProviderPending _ _ owner -> owner
  AuthorityProviderCompleted _ _ _ owner -> owner

data StorageCanaryJournal
  = StorageCanaryPending
      !Canary.StorageCanaryScope
      !Canary.StorageCanaryAction
      !ClientSubmissionKey
      !OperationId
  | StorageCanaryPresent !Canary.StorageCanaryScope !OperationId
  | StorageCanaryAbsent !Canary.StorageCanaryScope !OperationId
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data StorageCanaryAdmissionRefusal
  = StorageCanaryForeignAuthority
  | StorageCanaryForeignGeneration
  | StorageCanaryOperatorRequired
  | StorageCanaryOperationPending
  | StorageCanaryNeverAdmitted
  | StorageCanaryTestScopeRequired
  | StorageCanaryTestVersionNeedsCanary
  deriving stock (Eq, Show)

-- | The one retained authority object.  The epoch-binding map has exactly the
-- same key set as the submission ledger; this is checked by the physical codec.
-- @authorityRetainedSubmissionCapacity@ bounds in-flight plus terminal
-- tombstones, while the ledger's own capacity independently bounds in-flight
-- work.
data AuthorityAdmissionAggregate = AuthorityAdmissionAggregate
  { authorityAggregateAdmission :: !AuthorityAdmissionState
  , authorityAggregateMigration :: !AuthorityMigrationMode
  , authorityAggregateSubmissionLedger :: !SubmissionLedger
  , authorityAggregateRetainedCapacity :: !Natural
  , authorityAggregateSubmissionEpochs :: !(Map (ClientId, ClientSequence) AuthorityEpoch)
  , authorityAggregateProviderOperations :: !(Map (ClientId, ClientSequence) AuthorityProviderOperation)
  , authorityAggregateRegisteredClients :: !RegisteredClientTable
  , authorityAggregatePulumiCheckpoints :: !AuthorityPulumiCheckpoints
  , authorityAggregateConfig :: !ConfigState
  , authorityAggregateDecommission :: !AuthorityDecommissionState
  , internalAuthorityAggregateRpcKeyRegistry :: !(Maybe RpcKeyRegistry)
  , internalAuthorityAggregateProviderAdmissionEpoch
      :: !ProviderAdmissionEpoch
  , authorityAggregateBackupRetirement :: !(Maybe BackupRetirement.BackupRetirementProgress)
  , authorityAggregateStorageCanary :: !(Maybe StorageCanaryJournal)
  , authorityAggregateLocalPlatform :: !(Maybe LocalPlatformJournal)
  }
  deriving stock (Eq, Show, Generic)

-- Keep the original ten-field aggregate readable.  Generic @Serialise@
-- encodes a single-constructor product as a constructor tag followed by its
-- fields, so v6 has list length 11 and v7 has list length 12.  The missing
-- v6 field is never guessed as generation one: it becomes the explicit
-- fail-closed legacy-unbound state. Registered RPC state appends one field
-- (list length 13). A backup deletion adds a field and gives the preceding
-- registry field an explicit Maybe encoding. Prior aggregates keep their bytes.
instance Serialise AuthorityAdmissionAggregate where
  encode aggregate =
    Cbor.encodeListLen
      ( case ( authorityAggregateLocalPlatform aggregate
             , authorityAggregateStorageCanary aggregate
             , authorityAggregateBackupRetirement aggregate
             , internalAuthorityAggregateRpcKeyRegistry aggregate
             ) of
          (Just _, _, _, _) -> 16
          (Nothing, Just _, _, _) -> 15
          (Nothing, Nothing, Just _, _) -> 14
          (Nothing, Nothing, Nothing, Just _) -> 13
          (Nothing, Nothing, Nothing, Nothing) -> 12
      )
      <> Cbor.encodeWord 0
      <> encode (authorityAggregateAdmission aggregate)
      <> encode (authorityAggregateMigration aggregate)
      <> encode (authorityAggregateSubmissionLedger aggregate)
      <> encode (authorityAggregateRetainedCapacity aggregate)
      <> encode (authorityAggregateSubmissionEpochs aggregate)
      <> encode (authorityAggregateProviderOperations aggregate)
      <> encode (authorityAggregateRegisteredClients aggregate)
      <> encode (authorityAggregatePulumiCheckpoints aggregate)
      <> encode (authorityAggregateConfig aggregate)
      <> encode (authorityAggregateDecommission aggregate)
      <> encode (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      <> case authorityAggregateLocalPlatform aggregate of
        Just platform ->
          encode (internalAuthorityAggregateRpcKeyRegistry aggregate)
            <> encode (authorityAggregateBackupRetirement aggregate)
            <> encode (authorityAggregateStorageCanary aggregate)
            <> encode platform
        Nothing -> case authorityAggregateStorageCanary aggregate of
          Just canary ->
            encode (internalAuthorityAggregateRpcKeyRegistry aggregate)
              <> encode (authorityAggregateBackupRetirement aggregate)
              <> encode canary
          Nothing -> case authorityAggregateBackupRetirement aggregate of
            Nothing -> foldMap encode (internalAuthorityAggregateRpcKeyRegistry aggregate)
            Just progress -> encode (internalAuthorityAggregateRpcKeyRegistry aggregate) <> encode progress

  decode = do
    encodedFields <- Cbor.decodeListLen
    unless (encodedFields >= 11 && encodedFields <= 16) $
      fail "AuthorityAdmissionAggregate: unexpected field count"
    constructorTag <- Cbor.decodeWord
    unless (constructorTag == (0 :: Word)) $
      fail "AuthorityAdmissionAggregate: unknown constructor tag"
    admission <- decode
    migration <- decode
    ledger <- decode
    retainedCapacity <- decode
    submissionEpochs <- decode
    providerOperations <- decode
    registeredClients <- decode
    checkpoints <- decode
    config <- decode
    decommission <- decode
    providerAdmissionEpoch <-
      if encodedFields == 11
        then pure initialLegacyProviderAdmissionEpochInternal
        else decode
    (rpcKeyRegistry, backupRetirement, storageCanary, localPlatform) <- case encodedFields of
      13 -> (\registry -> (Just registry, Nothing, Nothing, Nothing)) <$> decode
      14 -> (\registry backup -> (registry, Just backup, Nothing, Nothing)) <$> decode <*> decode
      15 ->
        (\registry backup canary -> (registry, backup, Just canary, Nothing))
          <$> decode
          <*> decode
          <*> decode
      16 -> (,,,) <$> decode <*> decode <*> decode <*> (Just <$> decode)
      _ -> pure (Nothing, Nothing, Nothing, Nothing)
    pure
      AuthorityAdmissionAggregate
        { authorityAggregateAdmission = admission
        , authorityAggregateMigration = migration
        , authorityAggregateSubmissionLedger = ledger
        , authorityAggregateRetainedCapacity = retainedCapacity
        , authorityAggregateSubmissionEpochs = submissionEpochs
        , authorityAggregateProviderOperations = providerOperations
        , authorityAggregateRegisteredClients = registeredClients
        , authorityAggregatePulumiCheckpoints = checkpoints
        , authorityAggregateConfig = config
        , authorityAggregateDecommission = decommission
        , internalAuthorityAggregateRpcKeyRegistry = rpcKeyRegistry
        , internalAuthorityAggregateProviderAdmissionEpoch =
            providerAdmissionEpoch
        , authorityAggregateBackupRetirement = backupRetirement
        , authorityAggregateStorageCanary = storageCanary
        , authorityAggregateLocalPlatform = localPlatform
        }

data AuthorityAdmissionConfigurationError
  = AuthorityRetainedCapacityBelowLiveCapacity !Natural !Natural
  | AuthorityRegisteredClientTableInvalid !RegisteredClientTableError
  deriving stock (Eq, Show)

data AuthorityAdmissionInvariantError
  = AuthorityLiveCapacityMismatch !Natural !Natural
  | AuthorityRetainedCapacityMismatch !Natural !Natural
  | AuthorityLivePopulationOverCapacity !Natural !Natural
  | AuthorityRetainedPopulationOverCapacity !Natural !Natural
  | AuthoritySubmissionEpochKeysMismatch
  | AuthorityProviderOperationKeyUnknown !ClientId !ClientSequence
  | AuthorityProviderOperationBindingMismatch !ClientId !ClientSequence
  | AuthorityRegisteredClientInvariant !RegisteredClientTableInvariantError
  | AuthorityRegisteredClientConfigurationMismatch
  | AuthorityRegisteredClientEpochMismatch !ClientId !ClientSequence
  | AuthoritySubmissionCompactionRefused !SubmissionTransitionRefusal
  | AuthorityPulumiCheckpointInvariant
      !AuthorityPulumiCheckpointInvariantError
  | AuthorityConfigInvariant !ConfigStateInvariantError
  | AuthorityDecommissionBindingDigestInvalid
  | AuthorityProviderAdmissionEpochInvalid !ProviderAdmissionEpochError
  | AuthorityProviderOperationReservationMissing !ClientId !ClientSequence
  | AuthorityRpcRegistrationMissing
  | AuthorityRpcRegistrationRuntimeMismatch
  | AuthorityRpcClientRegistrationInvalid !RpcClientRegistrationError
  | AuthorityMigrationInvariant !MigrationCodecError
  | AuthorityBackupRetirementInvariant !BackupRetirement.BackupRetirementRefusal
  | AuthorityStorageCanaryJournalMismatch
  | AuthorityLocalPlatformJournalMismatch
  deriving stock (Eq, Show)

initialCleanInstallAuthority
  :: Natural
  -- ^ maximum in-flight population
  -> Natural
  -- ^ maximum retained submission identities, including tombstones
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialCleanInstallAuthority = initialAuthority AuthorityCleanInstall

initialMigratingAuthority
  :: Natural
  -- ^ maximum in-flight population
  -> Natural
  -- ^ maximum retained submission identities, including tombstones
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialMigratingAuthority =
  initialAuthority (AuthorityMigrationControlled initialImportingMigrationState)

initialCleanInstallAuthorityWithRegisteredClients
  :: Natural
  -> Natural
  -> RegisteredClientTable
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialCleanInstallAuthorityWithRegisteredClients =
  initialAuthorityWithRegisteredClients AuthorityCleanInstall

initialMigratingAuthorityWithRegisteredClients
  :: Natural
  -> Natural
  -> RegisteredClientTable
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialMigratingAuthorityWithRegisteredClients =
  initialAuthorityWithRegisteredClients
    (AuthorityMigrationControlled initialImportingMigrationState)

initialAuthority
  :: AuthorityMigrationMode
  -> Natural
  -> Natural
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialAuthority migration liveCapacity retainedCapacity =
  case mkRegisteredClientTable 1 [] of
    Left err -> Left (AuthorityRegisteredClientTableInvalid err)
    Right registeredClients ->
      initialAuthorityWithRegisteredClients
        migration
        liveCapacity
        retainedCapacity
        registeredClients

initialAuthorityWithRegisteredClients
  :: AuthorityMigrationMode
  -> Natural
  -> Natural
  -> RegisteredClientTable
  -> Either AuthorityAdmissionConfigurationError AuthorityAdmissionAggregate
initialAuthorityWithRegisteredClients migration liveCapacity retainedCapacity registeredClients
  | retainedCapacity < liveCapacity =
      Left (AuthorityRetainedCapacityBelowLiveCapacity liveCapacity retainedCapacity)
  | otherwise =
      Right
        AuthorityAdmissionAggregate
          { authorityAggregateAdmission = initialGenesisState
          , authorityAggregateMigration = migration
          , authorityAggregateSubmissionLedger = emptySubmissionLedger liveCapacity
          , authorityAggregateRetainedCapacity = retainedCapacity
          , authorityAggregateSubmissionEpochs = Map.empty
          , authorityAggregateProviderOperations = Map.empty
          , authorityAggregateRegisteredClients = registeredClients
          , authorityAggregatePulumiCheckpoints =
              initialAuthorityPulumiCheckpoints
          , authorityAggregateConfig = initialConfigState
          , authorityAggregateDecommission = AuthorityServing
          , internalAuthorityAggregateRpcKeyRegistry = Nothing
          , internalAuthorityAggregateProviderAdmissionEpoch =
              initialLegacyProviderAdmissionEpochInternal
          , authorityAggregateBackupRetirement = Nothing
          , authorityAggregateStorageCanary = Nothing
          , authorityAggregateLocalPlatform = Nothing
          }

authorityAggregateRpcKeyRegistry :: AuthorityAdmissionAggregate -> Maybe RpcKeyRegistry
authorityAggregateRpcKeyRegistry = internalAuthorityAggregateRpcKeyRegistry

data AuthorityRpcRegistrationError
  = AuthorityRpcRegistrationInvariant !AuthorityAdmissionInvariantError
  | AuthorityRpcRegistryInvalid !RpcKeyRegistryError
  | AuthorityRpcClientProjectionInvalid !RpcClientRegistrationError
  | AuthorityRpcRegistrationAlreadyBound
  | AuthorityRpcRegistrationUnbound
  | AuthorityRpcRegistrationSeedRequired
  | AuthorityRpcRegistrationScopeMismatch
  | AuthorityRpcRegistrationNotQuiesced
  | AuthorityRpcRegistrationLiveOperations
  | AuthorityRpcRegistrationDecommissioned
  deriving stock (Eq, Show)

-- These pure transitions are not an origin attestation or a public registration
-- route. Physical admission must observe source custody before submitting CAS.
seedAuthorityRpcKeyRegistry
  :: AuthorityScope
  -> RpcKeyRegistry
  -> AuthorityAdmissionAggregate
  -> Either AuthorityRpcRegistrationError AuthorityAdmissionAggregate
seedAuthorityRpcKeyRegistry expectedScope registry aggregate = do
  requireRpcRegistrationQuiescence aggregate
  unless (rpcKeyRegistryScope registry == expectedScope) (Left AuthorityRpcRegistrationScopeMismatch)
  unless (rpcClientRegistryIsCompleteSeed registry) (Left AuthorityRpcRegistrationSeedRequired)
  case internalAuthorityAggregateRpcKeyRegistry aggregate of
    Just existing
      | existing == registry -> Right aggregate
      | otherwise -> Left AuthorityRpcRegistrationAlreadyBound
    Nothing -> installRpcRegistry registry aggregate

enrollAuthorityRpcKey
  :: RpcObservedKey
  -> AuthorityAdmissionAggregate
  -> Either AuthorityRpcRegistrationError AuthorityAdmissionAggregate
enrollAuthorityRpcKey observed aggregate = do
  requireRpcRegistrationQuiescence aggregate
  previous <-
    maybe
      (Left AuthorityRpcRegistrationUnbound)
      Right
      (internalAuthorityAggregateRpcKeyRegistry aggregate)
  (_, registry) <- first AuthorityRpcRegistryInvalid (registerRpcKey observed previous)
  installRpcRegistry registry aggregate

retireAuthorityRpcKey
  :: CallerPrincipal
  -> SigningKeyGeneration
  -> AuthorityAdmissionAggregate
  -> Either AuthorityRpcRegistrationError AuthorityAdmissionAggregate
retireAuthorityRpcKey caller generation aggregate = do
  requireRpcRegistrationQuiescence aggregate
  previous <-
    maybe
      (Left AuthorityRpcRegistrationUnbound)
      Right
      (internalAuthorityAggregateRpcKeyRegistry aggregate)
  registry <- first AuthorityRpcRegistryInvalid (retireRpcKey caller generation previous)
  installRpcRegistry registry aggregate

requireRpcRegistrationQuiescence
  :: AuthorityAdmissionAggregate -> Either AuthorityRpcRegistrationError ()
requireRpcRegistrationQuiescence aggregate = do
  first AuthorityRpcRegistrationInvariant (validateCurrentAggregate aggregate)
  unless
    (authorityAggregateDecommission aggregate == AuthorityServing)
    (Left AuthorityRpcRegistrationDecommissioned)
  case authorityAggregateMigration aggregate of
    AuthorityCleanInstall -> case authorityAggregateAdmission aggregate of
      GenesisFrozen -> Right ()
      EstablishingBackup _ -> Left AuthorityRpcRegistrationNotQuiesced
      BackupEstablished {} -> Left AuthorityRpcRegistrationNotQuiesced
      BackupRepairFrozen {} -> Left AuthorityRpcRegistrationNotQuiesced
    AuthorityMigrationControlled migration ->
      unless
        (migrationAuthorityStatus migration == MigrationWritersQuiesced)
        (Left AuthorityRpcRegistrationNotQuiesced)
  unless
    (liveSubmissionCount (authorityAggregateSubmissionLedger aggregate) == 0)
    (Left AuthorityRpcRegistrationLiveOperations)

installRpcRegistry
  :: RpcKeyRegistry
  -> AuthorityAdmissionAggregate
  -> Either AuthorityRpcRegistrationError AuthorityAdmissionAggregate
installRpcRegistry registry aggregate = do
  maximumReservations <- case registeredClientTableSpecifications (authorityAggregateRegisteredClients aggregate) of
    [] -> Left AuthorityRpcRegistrationSeedRequired
    spec : _ -> Right (registeredClientMaximumReservations spec)
  clients <-
    first
      AuthorityRpcClientProjectionInvalid
      ( projectRpcRegisteredClients
          maximumReservations
          registry
          (authorityAggregateRegisteredClients aggregate)
      )
  let next =
        aggregate
          { internalAuthorityAggregateRpcKeyRegistry = Just registry
          , authorityAggregateRegisteredClients = clients
          }
  first AuthorityRpcRegistrationInvariant (validateCurrentAggregate next)
  pure next

authorityAggregateSubmissionEpoch
  :: ClientId
  -> ClientSequence
  -> AuthorityAdmissionAggregate
  -> Maybe AuthorityEpoch
authorityAggregateSubmissionEpoch client seqNo aggregate =
  Map.lookup (client, seqNo) (authorityAggregateSubmissionEpochs aggregate)

authorityAggregateSubmissionEpochBindings
  :: AuthorityAdmissionAggregate
  -> Map (ClientId, ClientSequence) AuthorityEpoch
authorityAggregateSubmissionEpochBindings = authorityAggregateSubmissionEpochs

authorityAggregateProviderAdmissionEpochView
  :: AuthorityAdmissionAggregate -> ProviderAdmissionEpochView
authorityAggregateProviderAdmissionEpochView =
  providerAdmissionEpochView
    . internalAuthorityAggregateProviderAdmissionEpoch

authorityAggregateNeedsProviderCredentialQuiescence :: AuthorityAdmissionAggregate -> Bool
authorityAggregateNeedsProviderCredentialQuiescence =
  providerAdmissionNeedsCredentialQuiescenceInternal
    . internalAuthorityAggregateProviderAdmissionEpoch

authorityAggregateProviderCredentialRecoveryView
  :: AuthorityAdmissionAggregate -> ProviderCredentialRecoveryView
authorityAggregateProviderCredentialRecoveryView =
  providerCredentialRecoveryViewInternal . internalAuthorityAggregateProviderAdmissionEpoch

authorityAggregateAllowsProviderCredentialRetirementInstall
  :: AuthorityAdmissionAggregate -> ProviderCredentialMutationReservation -> Bool
authorityAggregateAllowsProviderCredentialRetirementInstall aggregate =
  providerCredentialRetirementInstallDraftMatchesInternal
    (internalAuthorityAggregateProviderAdmissionEpoch aggregate)

-- | Server-only folds, deliberately absent from the wire command universe.
-- Completion consumes a transient proof produced by the actual completed
-- publication and fresh-Agent observer, never a caller assertion.
data AuthorityProviderCredentialMutationRefusal
  = AuthorityCredentialMutationAdmissionClosed !AuthoritySubmissionGateRefusal
  | AuthorityCredentialMutationPredecessorCompletionRequired
  | AuthorityCredentialMutationReservationRefused !ProviderCredentialMutationRefusal
  | AuthorityCredentialMutationArchiveMissing
  | AuthorityCredentialMutationStorageCanaryUnretired
  deriving stock (Eq, Show)

reserveAuthorityProviderCredentialMutation
  :: AuthorityAdmissionAggregate
  -> ProviderCredentialMutationReservation
  -> Either
       AuthorityProviderCredentialMutationRefusal
       (AuthorityAdmissionAggregate, ProviderCredentialLineageArchive)
reserveAuthorityProviderCredentialMutation aggregate reservation = do
  unless
    ( not (providerCredentialMutationReservationIsRevoke reservation)
        || storageCanaryRetired aggregate
    )
    (Left AuthorityCredentialMutationStorageCanaryUnretired)
  _ <-
    first AuthorityCredentialMutationAdmissionClosed (credentialMutationEpoch aggregate reservation)
  case authorityAggregatePendingCredentialArchive aggregate of
    Just archive
      | providerCredentialLineageArchiveReservationInternal archive == reservation ->
          Right (aggregate, archive)
      | otherwise ->
          Left (AuthorityCredentialMutationReservationRefused ProviderCredentialInstallDifferentReservation)
    Nothing -> reserveFreshAuthorityProviderCredentialMutation aggregate reservation

reserveFreshAuthorityProviderCredentialMutation
  :: AuthorityAdmissionAggregate
  -> ProviderCredentialMutationReservation
  -> Either
       AuthorityProviderCredentialMutationRefusal
       (AuthorityAdmissionAggregate, ProviderCredentialLineageArchive)
reserveFreshAuthorityProviderCredentialMutation aggregate reservation = do
  case observeProviderBootstrapPredecessorInternal epoch of
    Just predecessor
      | providerBootstrapPredecessorPhase predecessor == ProviderBootstrapRevoked ->
          Left AuthorityCredentialMutationPredecessorCompletionRequired
    _ -> Right ()
  next <-
    first
      AuthorityCredentialMutationReservationRefused
      (reserveProviderCredentialMutationInternal epoch (aggregatePendingProviderWork aggregate) reservation)
  archive <-
    maybe
      (Left AuthorityCredentialMutationArchiveMissing)
      Right
      (pendingProviderCredentialLineageArchiveInternal next)
  Right (aggregate {internalAuthorityAggregateProviderAdmissionEpoch = next}, archive)
 where
  epoch = internalAuthorityAggregateProviderAdmissionEpoch aggregate

reserveAuthorityProviderCredentialMutationAfterPredecessor
  :: AuthorityAdmissionAggregate
  -> ProviderCredentialMutationReservation
  -> ObservedCompletedProviderPredecessor
  -> Either
       AuthorityProviderCredentialMutationRefusal
       (AuthorityAdmissionAggregate, ProviderCredentialLineageArchive)
reserveAuthorityProviderCredentialMutationAfterPredecessor aggregate reservation proof = do
  _ <- first AuthorityCredentialMutationAdmissionClosed (activeAuthorityEpoch aggregate)
  next <-
    first
      AuthorityCredentialMutationReservationRefused
      ( reserveProviderCredentialMutationAfterPredecessorInternal
          (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
          (aggregatePendingProviderWork aggregate)
          reservation
          proof
      )
  archive <-
    maybe
      (Left AuthorityCredentialMutationArchiveMissing)
      Right
      (pendingProviderCredentialLineageArchiveInternal next)
  Right (aggregate {internalAuthorityAggregateProviderAdmissionEpoch = next}, archive)

authorityAggregateProviderPredecessorCoordinates
  :: AuthorityAdmissionAggregate -> Maybe ProviderPredecessorCoordinates
authorityAggregateProviderPredecessorCoordinates =
  providerPredecessorCoordinatesInternal . internalAuthorityAggregateProviderAdmissionEpoch

reserveAuthorityProviderCredentialCleanup
  :: AuthorityAdmissionAggregate
  -> ObservedProviderCredentialCleanup
  -> Either
       AuthorityProviderCredentialMutationRefusal
       (AuthorityAdmissionAggregate, ProviderCredentialLineageArchive)
reserveAuthorityProviderCredentialCleanup aggregate evidence = do
  _ <- first AuthorityCredentialMutationAdmissionClosed (activeAuthorityEpoch aggregate)
  case aggregatePendingProviderWork aggregate of
    NoPendingProviderWork -> Right ()
    PendingProviderWork count ->
      Left (AuthorityCredentialMutationReservationRefused (ProviderCredentialMutationPendingWork count))
  next <-
    first
      AuthorityCredentialMutationReservationRefused
      ( reserveProviderCredentialCleanupInternal
          (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
          (observedCredentialCleanupParent evidence)
          (observedCredentialCleanupReservation evidence)
          (observedCredentialCleanupPermitDigest evidence)
      )
  archive <-
    maybe
      (Left AuthorityCredentialMutationArchiveMissing)
      Right
      (pendingProviderCredentialLineageArchiveInternal next)
  Right (aggregate {internalAuthorityAggregateProviderAdmissionEpoch = next}, archive)

completeAuthorityProviderCredentialMutation
  :: AuthorityAdmissionAggregate
  -> ObservedProviderCredentialAdmission
  -> Either AuthorityProviderCredentialMutationRefusal AuthorityAdmissionAggregate
completeAuthorityProviderCredentialMutation aggregate evidence = do
  let archive = observedProviderCredentialAdmissionArchive evidence
      reservation = providerCredentialLineageArchiveReservationInternal archive
  _ <-
    first AuthorityCredentialMutationAdmissionClosed (credentialMutationEpoch aggregate reservation)
  next <- case observedProviderCredentialAdmissionKind evidence of
    ProviderCredentialAdmissionInstalled ->
      first
        AuthorityCredentialMutationReservationRefused
        (completeProviderCredentialInstallInternal epoch reservation archive)
    ProviderCredentialAdmissionRevoked retired ->
      first
        AuthorityCredentialMutationReservationRefused
        (completeProviderCredentialRevokeInternal epoch reservation archive retired)
  Right (aggregate {internalAuthorityAggregateProviderAdmissionEpoch = next})
 where
  epoch = internalAuthorityAggregateProviderAdmissionEpoch aggregate

-- Backup deletion closes fresh Provider work. The same journal still needs
-- to settle its exact serving credential through the existing revoke fold.
credentialMutationEpoch
  :: AuthorityAdmissionAggregate
  -> ProviderCredentialMutationReservation
  -> Either AuthoritySubmissionGateRefusal AuthorityEpoch
credentialMutationEpoch aggregate reservation =
  activeAuthorityEpoch $
    if providerCredentialMutationReservationIsRevoke reservation
      then aggregate {authorityAggregateBackupRetirement = Nothing}
      else aggregate

authorityAggregatePendingCredentialArchive
  :: AuthorityAdmissionAggregate -> Maybe ProviderCredentialLineageArchive
authorityAggregatePendingCredentialArchive =
  pendingProviderCredentialLineageArchiveInternal . internalAuthorityAggregateProviderAdmissionEpoch

authorityAggregateServingCredentialOperation :: AuthorityAdmissionAggregate -> Maybe Text
authorityAggregateServingCredentialOperation =
  providerCredentialServingOperationInternal . internalAuthorityAggregateProviderAdmissionEpoch

-- | Sprint 7.36: the terminal-audit receipt this retained object carries.
--
-- This is the read half of the independent read-back: a caller that committed
-- a receipt re-reads the durable object and confirms what is actually there
-- against what it committed, rather than trusting the write's own response.
-- It is a projection, not an authorization: the receipt it returns cannot
-- transition the epoch.
authorityAggregateCascadeTerminalAuditReceipt
  :: AuthorityAdmissionAggregate -> Maybe CascadeTerminalAuditReceipt
authorityAggregateCascadeTerminalAuditReceipt =
  observedCascadeTerminalAuditReceiptInternal
    . internalAuthorityAggregateProviderAdmissionEpoch

-- | Confirm a committed terminal-audit receipt against an independently
-- re-read retained object.
--
-- This is the read-back a caller performs after committing: it reads the
-- durable object again and checks that what is there is the receipt it
-- committed, under the reservation it committed against, rather than trusting
-- the write's own response. It authorizes nothing; it only answers whether the
-- commit is durable.
confirmAggregateCascadeTerminalAuditReceipt
  :: AuthorityAdmissionAggregate
  -> CascadeAuditFreezeBinding
  -> CascadeTerminalAuditReceipt
  -> Either ProviderAdmissionAuditReadBackRefusal ()
confirmAggregateCascadeTerminalAuditReceipt aggregate =
  confirmCascadeTerminalAuditReceipt
    (internalAuthorityAggregateProviderAdmissionEpoch aggregate)

-- | Validate the retained object against runtime-pinned capacity.  In
-- particular, an epoch entry may neither be absent for a known submission nor
-- survive compaction after the corresponding ledger record is gone.
validateAuthorityAdmissionAggregate
  :: Natural
  -> Natural
  -> AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError ()
validateAuthorityAdmissionAggregate expectedLive expectedRetained aggregate
  | observedLiveCapacity /= expectedLive =
      Left (AuthorityLiveCapacityMismatch expectedLive observedLiveCapacity)
  | observedRetainedCapacity /= expectedRetained =
      Left (AuthorityRetainedCapacityMismatch expectedRetained observedRetainedCapacity)
  | livePopulation > observedLiveCapacity =
      Left (AuthorityLivePopulationOverCapacity livePopulation observedLiveCapacity)
  | retainedPopulation > observedRetainedCapacity =
      Left
        ( AuthorityRetainedPopulationOverCapacity
            retainedPopulation
            observedRetainedCapacity
        )
  | ledgerKeys /= epochKeys = Left AuthoritySubmissionEpochKeysMismatch
  | otherwise = do
      either
        (Left . AuthorityRegisteredClientInvariant)
        Right
        (validateRegisteredClientTable ledger (authorityAggregateRegisteredClients aggregate))
      case internalAuthorityAggregateRpcKeyRegistry aggregate of
        Nothing ->
          unless
            (not (registeredClientTableRequiresRpcRegistry (authorityAggregateRegisteredClients aggregate)))
            (Left AuthorityRpcRegistrationMissing)
        Just registry ->
          first
            AuthorityRpcClientRegistrationInvalid
            (validateRpcRegisteredClients registry (authorityAggregateRegisteredClients aggregate))
      traverse_ validateRegisteredBinding registeredBindings
      either
        (Left . AuthorityPulumiCheckpointInvariant)
        Right
        ( validateAuthorityPulumiCheckpoints
            (authorityAggregatePulumiCheckpoints aggregate)
        )
      either
        (Left . AuthorityConfigInvariant)
        Right
        (validateConfigState (authorityAggregateConfig aggregate))
      validateDecommissionBinding (authorityAggregateDecommission aggregate)
      traverse_
        (first AuthorityBackupRetirementInvariant . BackupRetirement.validateBackupRetirementProgress)
        (authorityAggregateBackupRetirement aggregate)
      case authorityAggregateMigration aggregate of
        AuthorityCleanInstall -> Right ()
        AuthorityMigrationControlled migration ->
          either (Left . AuthorityMigrationInvariant) Right (validateMigrationState migration)
      either
        (Left . AuthorityProviderAdmissionEpochInvalid)
        Right
        ( validateProviderAdmissionEpochInternal
            (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
        )
      traverse_ validateProviderOperation (Map.toList (authorityAggregateProviderOperations aggregate))
      validateStorageCanaryJournal aggregate reservationKeys
      validateLocalPlatformJournal aggregate
 where
  ledger = authorityAggregateSubmissionLedger aggregate
  observedLiveCapacity = submissionCapacity ledger
  observedRetainedCapacity = authorityAggregateRetainedCapacity aggregate
  livePopulation = liveSubmissionCount ledger
  retainedPopulation = fromIntegral (Set.size ledgerKeys)
  ledgerKeys = submissionKeySet ledger
  epochKeys = Map.keysSet (authorityAggregateSubmissionEpochs aggregate)
  validateProviderOperation ((client, seqNo), operation) =
    case lookupSubmissionRecord ledger client seqNo of
      Nothing -> Left (AuthorityProviderOperationKeyUnknown client seqNo)
      Just record
        | submissionRecordDigest record /= authorityProviderOperationDigest operation ->
            Left (AuthorityProviderOperationBindingMismatch client seqNo)
        | Map.notMember (client, seqNo) reservationKeys ->
            Left (AuthorityProviderOperationReservationMissing client seqNo)
        | otherwise -> Right ()
  registeredBindings =
    registeredClientReservationBindings
      (authorityAggregateRegisteredClients aggregate)
  reservationKeys =
    Map.fromList
      [ ((client, seqNo), submissionKey)
      | (submissionKey, client, seqNo, _, _) <-
          registeredClientReservationEntries
            (authorityAggregateRegisteredClients aggregate)
      ]
  validateRegisteredBinding (client, seqNo, _, registeredEpoch) =
    case submissionStatus client seqNo ledger of
      StatusExpired -> Right ()
      _ ->
        if authorityAggregateSubmissionEpoch client seqNo aggregate == Just registeredEpoch
          then Right ()
          else Left (AuthorityRegisteredClientEpochMismatch client seqNo)
  validateDecommissionBinding decommissionState = case decommissionState of
    AuthorityServing -> Right ()
    AuthorityDecommissionFrozen -> Right ()
    AuthorityPermanentlyStopped manifestDigest receiptDigest
      | validDigest manifestDigest && validDigest receiptDigest -> Right ()
      | otherwise -> Left AuthorityDecommissionBindingDigestInvalid
  validDigest (FrameDigest bytes) = ByteString.length bytes == 32

validateAuthorityAdmissionAggregateWithRegisteredClients
  :: Natural
  -> Natural
  -> RegisteredClientTable
  -> AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError ()
validateAuthorityAdmissionAggregateWithRegisteredClients
  expectedLive
  expectedRetained
  expectedRegisteredClients
  aggregate = do
    validateAuthorityAdmissionAggregate expectedLive expectedRetained aggregate
    unless
      (internalAuthorityAggregateRpcKeyRegistry aggregate == Nothing)
      (Left AuthorityRpcRegistrationRuntimeMismatch)
    if registeredClientTableConfigurationMatches
      expectedRegisteredClients
      (authorityAggregateRegisteredClients aggregate)
      then Right ()
      else Left AuthorityRegisteredClientConfigurationMismatch

validateStorageCanaryJournal
  :: AuthorityAdmissionAggregate
  -> Map (ClientId, ClientSequence) ClientSubmissionKey
  -> Either AuthorityAdmissionInvariantError ()
validateStorageCanaryJournal aggregate reservations = case authorityAggregateStorageCanary aggregate of
  Nothing -> unless (Map.null canaryMutations) invalid
  Just journal -> do
    let scope = storageCanaryJournalScope journal
    unless (all (matchesScope scope . authorityProviderOperationIntent) canaryMutations) invalid
    case journal of
      StorageCanaryPending _ action key operation -> do
        unless (Map.keys pendingMutations == [providerOperationKey operation]) invalid
        unless (Map.lookup (providerOperationKey operation) reservations == Just key) invalid
        requireOperation scope (== action) operation False
      StorageCanaryPresent _ operation -> requireOperation scope Canary.storageCanaryMutationLeavesBucket operation True
      StorageCanaryAbsent _ operation -> requireOperation scope (== Canary.CanaryDelete) operation True
 where
  invalid = Left AuthorityStorageCanaryJournalMismatch
  canaryMutations = Map.filter isCanaryMutation (authorityAggregateProviderOperations aggregate)
  pendingMutations = Map.filter isPending canaryMutations
  isCanaryMutation entry = case authorityProviderOperationIntent entry of
    StorageCanaryIntent action _ -> action /= Canary.CanaryStatus
    _ -> False
  isPending (AuthorityProviderPending {}) = True
  isPending (AuthorityProviderCompleted {}) = False
  matchesScope scope (StorageCanaryIntent _ retainedScope) = retainedScope == scope
  matchesScope _ _ = False
  requireOperation scope actionMatches operation terminal = do
    let key@(client, sequenceNumber) = providerOperationKey operation
    unless
      ( authorityAggregateSubmissionEpoch client sequenceNumber aggregate
          == Just (operationIdEpoch operation)
      )
      invalid
    unless (not terminal || Map.null pendingMutations) invalid
    case Map.lookup key canaryMutations of
      Just entry
        | StorageCanaryIntent action recorded <- authorityProviderOperationIntent entry
        , recorded == scope
        , actionMatches action
        , authorityProviderOperationDigest entry == operationIdDigest operation
        , isPending entry /= terminal ->
            Right ()
      _ -> invalid

validateLocalPlatformJournal
  :: AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError ()
validateLocalPlatformJournal aggregate = case authorityAggregateLocalPlatform aggregate of
  Nothing -> Right ()
  journal@(Just (LocalPlatformPending operation _ request)) -> do
    requireBinding journal operation request
    authority <-
      first
        (const AuthorityLocalPlatformJournalMismatch)
        (mkAuthorityScope (localPlatformAuthority request))
    unless (localPlatformRequestCurrent authority (authorityAggregateConfig aggregate) request) invalid
  journal@(Just (LocalPlatformSettled operation _ request observed)) -> do
    requireBinding journal operation request
    unless (localPlatformReadBackMatches request observed) invalid
 where
  invalid = Left AuthorityLocalPlatformJournalMismatch
  requireBinding journal operation request =
    unless
      ( localPlatformJournalSequence journal > 0
          && operationIdClient operation `elem` map localPlatformClient [CallerOperatorCli, CallerTestHarness]
          && operationIdDigest operation == localPlatformRequestDigest request
          && operationIdEpoch operation <= authorityAggregateAuthenticationEpoch aggregate
      )
      invalid

submissionKeySet :: SubmissionLedger -> Set.Set (ClientId, ClientSequence)
submissionKeySet ledger =
  Set.fromList
    [ (client, seqNo)
    | (client, submissions) <- Map.toList (submissionClients ledger)
    , seqNo <- Map.keys (clientRecords submissions)
    ]

-- | The epoch that may admit a fresh operation.  It comes only from the
-- retained genesis/repair state.  Migration is a writer gate, never a second
-- epoch source.
activeAuthorityEpoch
  :: AuthorityAdmissionAggregate
  -> Either AuthoritySubmissionGateRefusal AuthorityEpoch
activeAuthorityEpoch aggregate =
  case authorityAggregateDecommission aggregate of
    AuthorityDecommissionFrozen -> Left AuthorityDecommissionAdmissionFrozen
    AuthorityPermanentlyStopped _ _ -> Left AuthorityDecommissionPermanentlyStopped
    AuthorityServing
      | Just _ <- authorityAggregateBackupRetirement aggregate -> Left AuthorityBackupRetirementFenced
      | localPlatformMaintenancePending aggregate -> Left AuthorityLocalPlatformMaintenancePending
      | otherwise ->
          case authorityAggregateAdmission aggregate of
            GenesisFrozen -> Left AuthorityGenesisFrozen
            EstablishingBackup _ -> Left AuthorityGenesisEstablishing
            BackupRepairFrozen _ _ -> Left AuthorityBackupRepairFrozen
            BackupEstablished epoch _ _ -> case authorityAggregateMigration aggregate of
              AuthorityCleanInstall -> Right epoch
              AuthorityMigrationControlled migration ->
                case migrationAuthorityStatus migration of
                  MigrationLegacyWriterActive -> Left AuthorityLegacyWriterActive
                  MigrationWritersQuiesced -> Left AuthorityMigrationWritersQuiesced
                  MigrationReplacementWriterActive _ ->
                    case migrationNormalAdmissionEpoch migration of
                      Just admitted
                        | fromIntegral (migrationEpochValue admitted) == authorityEpochValue epoch -> Right epoch
                      _ -> Left AuthorityMigrationWritersQuiesced

-- | A clean local Authority can reconcile before AWS backup genesis and
-- after terminal cloud retirement. The cloud gate stays closed.
activeLocalPlatformEpoch
  :: AuthorityAdmissionAggregate
  -> Either AuthoritySubmissionGateRefusal AuthorityEpoch
activeLocalPlatformEpoch aggregate =
  case activeAuthorityEpoch aggregate of
    Left AuthorityGenesisFrozen
      | authorityAggregateMigration aggregate == AuthorityCleanInstall -> Right authorityEpochGenesis
    Left AuthorityBackupRetirementFenced
      | authorityAggregatePhase04AwsRetired aggregate
      , authorityAggregateMigration aggregate == AuthorityCleanInstall
      , BackupEstablished epoch _ _ <- authorityAggregateAdmission aggregate ->
          Right epoch
    other -> other

localPlatformMaintenancePending :: AuthorityAdmissionAggregate -> Bool
localPlatformMaintenancePending aggregate = case authorityAggregateLocalPlatform aggregate of
  Just (LocalPlatformPending _ _ request) -> localPlatformRequestIsMaintenance request
  _ -> False

-- | The production caller supplies the binding from the authenticated
-- Provisioner journal. Gate and commit here so fresh submissions cannot race
-- deletion. The current retirement (including its terminal result) remains
-- replayable under its original binding.
reserveAuthorityBackupRetirement
  :: AuthorityAdmissionAggregate
  -> BackupRetirement.BackupRetirementBinding
  -> Either BackupRetirement.BackupRetirementRefusal AuthorityAdmissionAggregate
reserveAuthorityBackupRetirement aggregate binding = do
  case authorityAggregateBackupRetirement aggregate of
    Just _ -> pure ()
    Nothing -> do
      unless
        ( authorityAggregateDecommission aggregate == AuthorityServing
            && authorityAggregateMigration aggregate == AuthorityCleanInstall
            && not (localPlatformMaintenancePending aggregate)
            && liveSubmissionCount (authorityAggregateSubmissionLedger aggregate) == 0
            && ordinaryProviderOperationsSettled aggregate
            && authorityAggregatePendingCredentialArchive aggregate == Nothing
        )
        (Left BackupRetirement.BackupRetirementPrerequisiteMissing)
      case authorityAggregateAdmission aggregate of
        EstablishingBackup _ -> Right ()
        BackupEstablished {} -> Right ()
        _ -> Left BackupRetirement.BackupRetirementPrerequisiteMissing
  next <-
    BackupRetirement.beginBackupRetirement binding (authorityAggregateBackupRetirement aggregate)
  pure aggregate {authorityAggregateBackupRetirement = Just next}

-- A compacted or unrelated operation could still own cloud resources.
ordinaryProviderOperationsSettled :: AuthorityAdmissionAggregate -> Bool
ordinaryProviderOperationsSettled aggregate =
  submissionKeySet ledger == Map.keysSet provider
    && all uncompacted (submissionClients ledger)
    && storageCanaryRetired aggregate
    && all settledOwnedOperation provider
 where
  ledger = authorityAggregateSubmissionLedger aggregate
  provider = authorityAggregateProviderOperations aggregate
  uncompacted (ClientSubmissions (ClientSequence floorValue) _) = floorValue == 0
  settledOwnedOperation operation = case operation of
    AuthorityProviderCompleted
      _
      (ObserveProviderReadiness ProviderReadinessDeniedIamRead)
      _
      ProviderOperationUnownedByCleanupRun -> True
    AuthorityProviderCompleted _ (StorageCanaryIntent _ _) _ ProviderOperationUnownedByCleanupRun -> True
    _ -> False

storageCanaryRetired :: AuthorityAdmissionAggregate -> Bool
storageCanaryRetired aggregate = case authorityAggregateStorageCanary aggregate of
  Nothing -> True
  Just StorageCanaryAbsent {} -> True
  _ -> False

authorityAggregatePhase04AwsRetired :: AuthorityAdmissionAggregate -> Bool
authorityAggregatePhase04AwsRetired aggregate =
  maybe False BackupRetirement.backupRetirementComplete (authorityAggregateBackupRetirement aggregate)
    && ordinaryProviderOperationsSettled aggregate
    && case authorityAggregateProviderCredentialRecoveryView aggregate of
      ProviderCredentialRecoveryIdle -> True
      ProviderCredentialRecoveryRetired {} -> True
      _ -> False

completeAuthorityBackupRetirementStage
  :: AuthorityAdmissionAggregate
  -> BackupRetirement.BackupRetirementBinding
  -> BackupRetirement.BackupRetirementEvidence
  -> Either BackupRetirement.BackupRetirementRefusal AuthorityAdmissionAggregate
completeAuthorityBackupRetirementStage aggregate binding evidence = do
  next <-
    BackupRetirement.recordBackupRetirement
      binding
      evidence
      (authorityAggregateBackupRetirement aggregate)
  pure aggregate {authorityAggregateBackupRetirement = Just next}

-- | A config proposal shares the exact admission gate and retained revision
-- with operation submission.  The epoch is intentionally not copied into the
-- config projection: proving that one exists is the atomic authorization to
-- evolve the generation.
data AuthorityConfigProposalDecision
  = AuthorityConfigProposalRefusedByGate !AuthoritySubmissionGateRefusal
  | AuthorityConfigProposalLocalOperationPending !OperationId
  | AuthorityConfigProposalDecided !ConfigProposeDecision
  deriving stock (Eq, Show)

decideAuthorityConfigProposal
  :: SchemaValidity
  -> AuthorityAdmissionAggregate
  -> ConfigProposal
  -> AuthorityConfigProposalDecision
decideAuthorityConfigProposal validity aggregate proposal =
  fst (stepAuthorityConfigProposal validity aggregate proposal)

stepAuthorityConfigProposal
  :: SchemaValidity
  -> AuthorityAdmissionAggregate
  -> ConfigProposal
  -> (AuthorityConfigProposalDecision, AuthorityAdmissionAggregate)
stepAuthorityConfigProposal validity aggregate proposal =
  case configAdmissionEpoch of
    Left refusal -> (AuthorityConfigProposalRefusedByGate refusal, aggregate)
    Right _ -> case authorityAggregateLocalPlatform aggregate of
      Just (LocalPlatformPending operation _ _) -> (AuthorityConfigProposalLocalOperationPending operation, aggregate)
      _ ->
        let (decision, nextConfig) =
              stepConfigPropose validity (authorityAggregateConfig aggregate) proposal
         in ( AuthorityConfigProposalDecided decision
            , aggregate {authorityAggregateConfig = nextConfig}
            )
 where
  configAdmissionEpoch
    | proposalSchema proposal == ConfigSchemaVersion 2 = activeLocalPlatformEpoch aggregate
    | otherwise = activeAuthorityEpoch aggregate

-- | Atomically close normal operation admission in the retained aggregate.
-- Exact replay is a no-op; a permanently stopped Authority never reopens.
freezeAuthorityForDecommission
  :: AuthorityAdmissionAggregate
  -> (AuthorityDecommissionDecision, AuthorityAdmissionAggregate)
freezeAuthorityForDecommission aggregate =
  case authorityAggregateDecommission aggregate of
    AuthorityServing ->
      ( AuthorityDecommissionFreezeApplied
      , aggregate {authorityAggregateDecommission = AuthorityDecommissionFrozen}
      )
    AuthorityDecommissionFrozen ->
      (AuthorityDecommissionFreezeAlreadyApplied, aggregate)
    AuthorityPermanentlyStopped _ _ ->
      (AuthorityDecommissionFreezeRefusedAlreadyStopped, aggregate)

-- | Cross the point of no return only from the frozen state, binding the exact
-- signed manifest digest and external-receipt acknowledgement digest.  The
-- same pair is response-loss idempotent; any divergent pair is refused.
permanentlyStopAuthorityForDecommission
  :: FrameDigest
  -> FrameDigest
  -> AuthorityAdmissionAggregate
  -> (AuthorityDecommissionDecision, AuthorityAdmissionAggregate)
permanentlyStopAuthorityForDecommission manifestDigest receiptDigest aggregate =
  case authorityAggregateDecommission aggregate of
    AuthorityServing ->
      (AuthorityDecommissionStopRefusedBeforeFreeze, aggregate)
    AuthorityDecommissionFrozen ->
      ( AuthorityDecommissionStopApplied
      , aggregate
          { authorityAggregateDecommission =
              AuthorityPermanentlyStopped manifestDigest receiptDigest
          }
      )
    AuthorityPermanentlyStopped committedManifest committedReceipt
      | committedManifest == manifestDigest && committedReceipt == receiptDigest ->
          (AuthorityDecommissionStopAlreadyApplied, aggregate)
      | otherwise ->
          ( AuthorityDecommissionStopRefusedBindingConflict
              committedManifest
              committedReceipt
              manifestDigest
              receiptDigest
          , aggregate
          )

data AuthorityAdmissionCommand
  = ApplyAuthorityGenesis !AuthorityGenesisCommand
  | ApplyAuthorityBackupRepair !BackupRepairCommand
  | BeginAuthorityMigration
  | ApplyAuthorityMigration !MigrationCommand
  | ApplyAuthorityMigrationImport !MigrationImportCommand
  | ApplyAuthorityForwardMigration !MigrationForwardCommand
  | -- | Sprint 4.85: bind the serving Lifecycle-provider credential
    -- generation. Appended so every earlier constructor keeps its @Serialise@
    -- index and no historical command re-decodes as a different one.
    BindProviderAdmissionGeneration !Natural
  | -- | Sprint 4.85: atomically fence fresh Provider submissions and reserve
    -- the terminal-audit submission. The pending-work proof is read from this
    -- same aggregate in this same step, so no submission can be accepted
    -- between the proof and the fence.
    FreezeProviderAdmissionForCascadeAudit !CascadeAuditFreezeBinding
  | -- | Sprint 7.36: make the audit's verdict durable against the reservation
    -- that admitted it. It is a separate command from the freeze because the
    -- audit runs between them, and separate from the revocation because a run
    -- that recorded an escape or a blind spot must be able to say so durably
    -- without that statement authorizing anything.
    RecordCascadeTerminalAuditReceipt
      !CascadeAuditFreezeBinding
      !CascadeTerminalAuditReceipt
  | -- | Sprint 7.36: end the cascade's Provider credential once its audit's
    -- clean verdict is durable. It is a third command rather than part of the
    -- record because the two independent read-backs it binds happen between
    -- them.
    RevokeCascadeProviderCredential
      !CascadeAuditFreezeBinding
      !ProviderCredentialRevocationReceipt
  | FreezeProviderAdmissionAtGeneration
      !Natural
      !CascadeAuditFreezeBinding
  | ObserveProviderAdmissionRecovery !CascadeAuditFreezeBinding
  | ObserveProviderBootstrapPredecessor
  | ObserveAuthorityEpochPromotion
  | ObserveAuthorityBackupRetirement
  | ObserveAuthorityStorageCanary
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

-- | Sprint 4.85: one tag per closed 'AuthorityAdmissionCommand' constructor.
--
-- The command type carries payloads, so it has no @Enum@\/@Bounded@ instance
-- and cannot be enumerated. The tag can be, which is what lets the
-- externally admissible control vocabulary below be joined to the commands it
-- issues as data rather than as prose.
data AuthorityAdmissionCommandTag
  = ApplyAuthorityGenesisTag
  | ApplyAuthorityBackupRepairTag
  | BeginAuthorityMigrationTag
  | ApplyAuthorityMigrationTag
  | ApplyAuthorityMigrationImportTag
  | ApplyAuthorityForwardMigrationTag
  | BindProviderAdmissionGenerationTag
  | FreezeProviderAdmissionForCascadeAuditTag
  | RecordCascadeTerminalAuditReceiptTag
  | RevokeCascadeProviderCredentialTag
  | FreezeProviderAdmissionAtGenerationTag
  | ObserveProviderAdmissionRecoveryTag
  | ObserveProviderBootstrapPredecessorTag
  | ObserveAuthorityEpochPromotionTag
  | ObserveAuthorityBackupRetirementTag
  | ObserveAuthorityStorageCanaryTag
  deriving stock (Bounded, Enum, Eq, Ord, Show)

-- | Total over the closed command universe, so a new command is an
-- exhaustiveness failure until it is tagged.
authorityAdmissionCommandTag
  :: AuthorityAdmissionCommand -> AuthorityAdmissionCommandTag
authorityAdmissionCommandTag command = case command of
  ApplyAuthorityGenesis _ -> ApplyAuthorityGenesisTag
  ApplyAuthorityBackupRepair _ -> ApplyAuthorityBackupRepairTag
  BeginAuthorityMigration -> BeginAuthorityMigrationTag
  ApplyAuthorityMigration _ -> ApplyAuthorityMigrationTag
  ApplyAuthorityMigrationImport _ -> ApplyAuthorityMigrationImportTag
  ApplyAuthorityForwardMigration _ -> ApplyAuthorityForwardMigrationTag
  BindProviderAdmissionGeneration _ -> BindProviderAdmissionGenerationTag
  FreezeProviderAdmissionForCascadeAudit _ ->
    FreezeProviderAdmissionForCascadeAuditTag
  RecordCascadeTerminalAuditReceipt _ _ ->
    RecordCascadeTerminalAuditReceiptTag
  RevokeCascadeProviderCredential _ _ ->
    RevokeCascadeProviderCredentialTag
  FreezeProviderAdmissionAtGeneration _ _ ->
    FreezeProviderAdmissionAtGenerationTag
  ObserveProviderAdmissionRecovery _ ->
    ObserveProviderAdmissionRecoveryTag
  ObserveProviderBootstrapPredecessor -> ObserveProviderBootstrapPredecessorTag
  ObserveAuthorityEpochPromotion -> ObserveAuthorityEpochPromotionTag
  ObserveAuthorityBackupRetirement -> ObserveAuthorityBackupRetirementTag
  ObserveAuthorityStorageCanary -> ObserveAuthorityStorageCanaryTag

-- | Sprint 4.85: the closed vocabulary of control transitions an authenticated
-- caller may issue, as data.
--
-- @Prodbox.ControlPlane.AuthorityAdmissionEndpoint@ owns the wire payload and
-- projects it onto this enumeration totally, so the routes a caller can reach
-- and the commands they issue are one relation instead of two. The relation is
-- what
-- 'Prodbox.Lifecycle.Teardown.OperationalCredentialCoverage.measuredOperationalCredentialDispositionBlockers'
-- reads: @GlobalProviderAdmissionFreezeUnavailable@ was a disposition blocker
-- for exactly as long as no route issued
-- 'FreezeProviderAdmissionForCascadeAudit', and that is now a measurement
-- rather than an authored note.
data AuthorityControlRoute
  = AuthorityControlGenesisRoute
  | AuthorityControlBackupRepairRoute
  | AuthorityControlBeginMigrationRoute
  | AuthorityControlForwardMigrationRoute
  | AuthorityControlProviderGenerationBindingRoute
  | AuthorityControlCascadeAuditFreezeRoute
  | AuthorityControlCascadeAuditReceiptRoute
  | AuthorityControlCascadeCredentialRevokeRoute
  | AuthorityControlCascadeGenerationFreezeRoute
  | AuthorityControlProviderRecoveryObservationRoute
  | AuthorityControlProviderBootstrapPredecessorRoute
  | AuthorityControlEpochPromotionObservationRoute
  | AuthorityControlBackupRetirementObservationRoute
  | AuthorityControlStorageCanaryObservationRoute
  deriving stock (Bounded, Enum, Eq, Ord, Show)

authorityControlRouteTag :: AuthorityControlRoute -> Text
authorityControlRouteTag route = case route of
  AuthorityControlGenesisRoute -> "authority-control/genesis"
  AuthorityControlBackupRepairRoute -> "authority-control/backup-repair"
  AuthorityControlBeginMigrationRoute -> "authority-control/begin-migration"
  AuthorityControlForwardMigrationRoute -> "authority-control/forward-migration"
  AuthorityControlProviderGenerationBindingRoute ->
    "authority-control/bind-provider-generation"
  AuthorityControlCascadeAuditFreezeRoute ->
    "authority-control/freeze-provider-admission-for-cascade-audit"
  AuthorityControlCascadeAuditReceiptRoute ->
    "authority-control/record-cascade-terminal-audit-receipt"
  AuthorityControlCascadeCredentialRevokeRoute ->
    "authority-control/revoke-cascade-provider-credential"
  AuthorityControlCascadeGenerationFreezeRoute ->
    "authority-control/freeze-provider-admission-at-generation"
  AuthorityControlProviderRecoveryObservationRoute ->
    "authority-control/observe-provider-admission-recovery"
  AuthorityControlProviderBootstrapPredecessorRoute ->
    "authority-control/observe-provider-bootstrap-predecessor"
  AuthorityControlEpochPromotionObservationRoute -> "authority-control/observe-epoch-promotion"
  AuthorityControlBackupRetirementObservationRoute -> "authority-control/observe-backup-retirement"
  AuthorityControlStorageCanaryObservationRoute -> "authority-control/observe-storage-canary"

-- | Which aggregate command one externally admissible route issues.
authorityControlRouteIssuedCommandTag
  :: AuthorityControlRoute -> AuthorityAdmissionCommandTag
authorityControlRouteIssuedCommandTag route = case route of
  AuthorityControlGenesisRoute -> ApplyAuthorityGenesisTag
  AuthorityControlBackupRepairRoute -> ApplyAuthorityBackupRepairTag
  AuthorityControlBeginMigrationRoute -> BeginAuthorityMigrationTag
  AuthorityControlForwardMigrationRoute -> ApplyAuthorityForwardMigrationTag
  AuthorityControlProviderGenerationBindingRoute ->
    BindProviderAdmissionGenerationTag
  AuthorityControlCascadeAuditFreezeRoute ->
    FreezeProviderAdmissionForCascadeAuditTag
  AuthorityControlCascadeAuditReceiptRoute ->
    RecordCascadeTerminalAuditReceiptTag
  AuthorityControlCascadeCredentialRevokeRoute ->
    RevokeCascadeProviderCredentialTag
  AuthorityControlCascadeGenerationFreezeRoute ->
    FreezeProviderAdmissionAtGenerationTag
  AuthorityControlProviderRecoveryObservationRoute ->
    ObserveProviderAdmissionRecoveryTag
  AuthorityControlProviderBootstrapPredecessorRoute -> ObserveProviderBootstrapPredecessorTag
  AuthorityControlEpochPromotionObservationRoute -> ObserveAuthorityEpochPromotionTag
  AuthorityControlBackupRetirementObservationRoute -> ObserveAuthorityBackupRetirementTag
  AuthorityControlStorageCanaryObservationRoute -> ObserveAuthorityStorageCanaryTag

-- | Does any externally admissible control route issue the Cascade-audit
-- freeze?
--
-- Read by the operational-credential disposition join. It is deliberately a
-- projection of the route relation rather than a constant: deleting the route
-- re-establishes the blocker instead of silently leaving it retired.
authorityControlRoutesIssueCascadeAuditFreeze :: Bool
authorityControlRoutesIssueCascadeAuditFreeze =
  FreezeProviderAdmissionForCascadeAuditTag
    `elem` map authorityControlRouteIssuedCommandTag [minBound .. maxBound]

data AuthorityAdmissionCommandRefusal
  = AuthorityProviderGenerationBindingRefused !ProviderAdmissionEpochError
  | AuthorityProviderAdmissionFreezeRefused !ProviderAdmissionFreezeRefusal
  | AuthorityCascadeTerminalAuditRecordRefused
      !ProviderAdmissionAuditRecordRefusal
  | AuthorityCascadeCredentialRevokeRefused !ProviderAdmissionRevokeRefusal
  | AuthorityMigrationAlreadyStarted
  | AuthorityMigrationNotStarted
  | AuthorityMigrationBeforeGenesis
  | AuthorityMigrationDuringBackupRepair
  | AuthorityMigrationDuringDecommission
  | AuthorityMigrationEpochRegressed !AuthorityEpoch !AuthorityEpoch
  | AuthorityMigrationEpochPredecessorMismatch !AuthorityEpoch !Word
  | AuthorityProviderAdmissionRecoveryRefused !ProviderAdmissionRecoveryRefusal
  | AuthorityMigrationPendingProviderOperations !Int
  | AuthorityMigrationEpochNotAdvanced !AuthorityEpoch !AuthorityEpoch
  | AuthorityEpochPromotionObservationRefused !EpochPromotionObservationError
  | AuthorityBackupMutationDuringRetirement
  | AuthorityMutationDuringLocalMaintenance
  deriving stock (Eq, Show)

authorityAdmissionCommandRefusalToken :: AuthorityAdmissionCommandRefusal -> Text
authorityAdmissionCommandRefusalToken refusal = case refusal of
  AuthorityProviderGenerationBindingRefused _ -> "provider-generation-binding-refused"
  AuthorityProviderAdmissionFreezeRefused _ -> "provider-admission-freeze-refused"
  AuthorityProviderAdmissionRecoveryRefused _ -> "provider-admission-recovery-refused"
  AuthorityCascadeTerminalAuditRecordRefused _ -> "cascade-terminal-audit-record-refused"
  AuthorityCascadeCredentialRevokeRefused _ -> "cascade-credential-revoke-refused"
  AuthorityMigrationBeforeGenesis -> "before-genesis"
  AuthorityMigrationDuringBackupRepair -> "during-backup-repair"
  AuthorityMigrationDuringDecommission -> "during-decommission"
  AuthorityMigrationAlreadyStarted -> "already-started"
  AuthorityMigrationNotStarted -> "not-started"
  AuthorityMigrationEpochRegressed {} -> "epoch-regressed"
  AuthorityMigrationEpochPredecessorMismatch {} -> "epoch-predecessor-mismatch"
  AuthorityMigrationPendingProviderOperations _ -> "pending-provider-operations"
  AuthorityMigrationEpochNotAdvanced {} -> "epoch-not-advanced"
  AuthorityEpochPromotionObservationRefused observationError -> "epoch-observation:" <> renderEpochPromotionObservationError observationError
  AuthorityBackupMutationDuringRetirement -> "backup-retirement-fenced"
  AuthorityMutationDuringLocalMaintenance -> "local-platform-maintenance-pending"

data AuthorityAdmissionDecision
  = AuthorityProviderGenerationBound !Natural
  | AuthorityProviderAdmissionFrozenForCascadeAudit
  | AuthorityCascadeTerminalAuditReceiptRecorded
  | AuthorityCascadeProviderCredentialRevoked
  | AuthorityGenesisDecided !GenesisDecision
  | AuthorityBackupRepairDecided !BackupRepairDecision
  | AuthorityMigrationStarted
  | AuthorityMigrationDecided !MigrationDecision
  | AuthorityMigrationImportDecided !MigrationImportDecision
  | AuthorityForwardMigrationDecided !MigrationForwardDecision
  | AuthorityAdmissionCommandRefused !AuthorityAdmissionCommandRefusal
  | AuthorityProviderAdmissionRecoveryObserved !ProviderAdmissionRecoveryObservation
  | AuthorityProviderBootstrapPredecessorObserved !(Maybe ProviderBootstrapPredecessor)
  | AuthorityEpochPromotionObserved !EpochPromotionObservation
  | AuthorityBackupRetirementObserved !(Maybe BackupRetirement.BackupRetirementProgress)
  | AuthorityStorageCanaryObserved !(Maybe StorageCanaryJournal)
  deriving stock (Eq, Show)

-- | Apply one control transition to the same object used by submission.  A
-- frozen epoch commit advances the retained epoch in that same CAS. Normal
-- admission stays closed until the separate final promotion/open transition.
stepAuthorityAdmission
  :: AuthorityAdmissionAggregate
  -> AuthorityAdmissionCommand
  -> (AuthorityAdmissionDecision, AuthorityAdmissionAggregate)
stepAuthorityAdmission aggregate command = case command of
  ObserveAuthorityBackupRetirement ->
    (AuthorityBackupRetirementObserved (authorityAggregateBackupRetirement aggregate), aggregate)
  ObserveAuthorityStorageCanary ->
    (AuthorityStorageCanaryObserved (authorityAggregateStorageCanary aggregate), aggregate)
  ApplyAuthorityGenesis _
    | Just _ <- authorityAggregateBackupRetirement aggregate ->
        refuse AuthorityBackupMutationDuringRetirement
    | localPlatformMaintenancePending aggregate -> refuse AuthorityMutationDuringLocalMaintenance
  ApplyAuthorityGenesis genesis ->
    let (decision, nextAdmission) =
          stepGenesis (authorityAggregateAdmission aggregate) genesis
     in ( AuthorityGenesisDecided decision
        , aggregate {authorityAggregateAdmission = nextAdmission}
        )
  ApplyAuthorityBackupRepair _
    | Just _ <- authorityAggregateBackupRetirement aggregate ->
        refuse AuthorityBackupMutationDuringRetirement
    | localPlatformMaintenancePending aggregate -> refuse AuthorityMutationDuringLocalMaintenance
  ApplyAuthorityBackupRepair repair ->
    let (decision, nextAdmission) =
          stepBackupRepair (authorityAggregateAdmission aggregate) repair
     in ( AuthorityBackupRepairDecided decision
        , aggregate {authorityAggregateAdmission = nextAdmission}
        )
  BeginAuthorityMigration
    | Just _ <- authorityAggregateBackupRetirement aggregate ->
        refuse AuthorityBackupMutationDuringRetirement
    | localPlatformMaintenancePending aggregate -> refuse AuthorityMutationDuringLocalMaintenance
    | authorityAggregateDecommission aggregate /= AuthorityServing ->
        refuse AuthorityMigrationDuringDecommission
    | otherwise -> case authorityAggregateAdmission aggregate of
        GenesisFrozen -> refuse AuthorityMigrationBeforeGenesis
        EstablishingBackup _ -> refuse AuthorityMigrationBeforeGenesis
        BackupRepairFrozen _ _ -> refuse AuthorityMigrationDuringBackupRepair
        BackupEstablished {} -> case authorityAggregateMigration aggregate of
          AuthorityCleanInstall ->
            ( AuthorityMigrationStarted
            , aggregate
                { authorityAggregateMigration =
                    AuthorityMigrationControlled initialImportingMigrationState
                }
            )
          AuthorityMigrationControlled _ -> refuse AuthorityMigrationAlreadyStarted
  ApplyAuthorityMigration migrationCommand ->
    applyMigrationTransition
      aggregate
      ( \state ->
          let (next, decision) = stepMigration state migrationCommand
           in (AuthorityMigrationDecided decision, next)
      )
  ApplyAuthorityMigrationImport migrationCommand ->
    applyMigrationTransition
      aggregate
      ( \state ->
          let (next, decision) = stepMigrationImport state migrationCommand
           in (AuthorityMigrationImportDecided decision, next)
      )
  ApplyAuthorityForwardMigration migrationCommand@(BeginForwardMigration _ target) ->
    applyMigrationTransition
      aggregate
      ( \state ->
          let (next, decision) = stepForwardMigration state migrationCommand
           in case (decision, authorityAggregateAdmission aggregate) of
                (ForwardMigrationAccepted, BackupEstablished currentEpoch _ _)
                  | fromIntegral (migrationEpochValue target) <= authorityEpochValue currentEpoch ->
                      (AuthorityForwardMigrationDecided (ForwardMigrationRefused ForwardMigrationEpochMustAdvance), state)
                _ -> (AuthorityForwardMigrationDecided decision, next)
      )
  BindProviderAdmissionGeneration generation ->
    case bindProviderAdmissionServingGenerationInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      generation of
      Left err -> refuse (AuthorityProviderGenerationBindingRefused err)
      Right nextEpoch ->
        ( AuthorityProviderGenerationBound generation
        , aggregate
            { internalAuthorityAggregateProviderAdmissionEpoch = nextEpoch
            }
        )
  FreezeProviderAdmissionForCascadeAudit binding ->
    case freezeProviderAdmissionForCascadeAuditInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      binding
      (aggregatePendingProviderWork aggregate) of
      Left refusal -> refuse (AuthorityProviderAdmissionFreezeRefused refusal)
      Right nextEpoch ->
        ( AuthorityProviderAdmissionFrozenForCascadeAudit
        , aggregate
            { internalAuthorityAggregateProviderAdmissionEpoch = nextEpoch
            }
        )
  FreezeProviderAdmissionAtGeneration generation binding ->
    case freezeProviderAdmissionAtGenerationInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      generation
      binding
      (aggregatePendingProviderWork aggregate) of
      Left refusal -> refuse (AuthorityProviderAdmissionFreezeRefused refusal)
      Right nextEpoch ->
        ( AuthorityProviderAdmissionFrozenForCascadeAudit
        , aggregate
            { internalAuthorityAggregateProviderAdmissionEpoch = nextEpoch
            }
        )
  ObserveProviderAdmissionRecovery binding ->
    case observeProviderAdmissionRecoveryInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      binding of
      Left refusal -> refuse (AuthorityProviderAdmissionRecoveryRefused refusal)
      Right observation -> (AuthorityProviderAdmissionRecoveryObserved observation, aggregate)
  ObserveProviderBootstrapPredecessor ->
    ( AuthorityProviderBootstrapPredecessorObserved
        ( observeProviderBootstrapPredecessorInternal
            (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
        )
    , aggregate
    )
  ObserveAuthorityEpochPromotion ->
    case observeEpochPromotion
      (authorityAggregateAuthenticationEpoch aggregate)
      (either (const Nothing) Just (activeAuthorityEpoch aggregate))
      ( case authorityAggregateMigration aggregate of
          AuthorityCleanInstall -> Nothing
          AuthorityMigrationControlled migration -> migrationEpochPromotion migration
      ) of
      Left observationError -> refuse (AuthorityEpochPromotionObservationRefused observationError)
      Right observation -> (AuthorityEpochPromotionObserved observation, aggregate)
  RecordCascadeTerminalAuditReceipt binding receipt ->
    case recordCascadeTerminalAuditReceiptInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      binding
      receipt of
      Left refusal -> refuse (AuthorityCascadeTerminalAuditRecordRefused refusal)
      Right nextEpoch ->
        ( AuthorityCascadeTerminalAuditReceiptRecorded
        , aggregate
            { internalAuthorityAggregateProviderAdmissionEpoch = nextEpoch
            }
        )
  RevokeCascadeProviderCredential binding revocation ->
    case revokeCascadeProviderCredentialInternal
      (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
      binding
      revocation of
      Left refusal -> refuse (AuthorityCascadeCredentialRevokeRefused refusal)
      Right nextEpoch ->
        ( AuthorityCascadeProviderCredentialRevoked
        , aggregate
            { internalAuthorityAggregateProviderAdmissionEpoch = nextEpoch
            }
        )
 where
  refuse refusal = (AuthorityAdmissionCommandRefused refusal, aggregate)

-- | Authentication/control recovery remains available while mutation admission
-- is frozen. The retained Vault projection consumes this same pure epoch.
authorityAggregateAuthenticationEpoch :: AuthorityAdmissionAggregate -> AuthorityEpoch
authorityAggregateAuthenticationEpoch aggregate = case authorityAggregateAdmission aggregate of
  GenesisFrozen -> authorityEpochGenesis
  EstablishingBackup _ -> authorityEpochGenesis
  BackupEstablished epoch _ _ -> epoch
  BackupRepairFrozen epoch _ -> epoch

-- | Pending Provider work in this aggregate, projected in the same read the
-- freeze decides from.
--
-- Completed operations do not count: they are terminal records kept so a
-- response-loss retry returns the durable outcome. Only work that could still
-- settle is a reason to refuse the fence, because freezing over it would fence
-- the retries that would settle it.
aggregatePendingProviderWork :: AuthorityAdmissionAggregate -> ProviderPendingWork
aggregatePendingProviderWork aggregate =
  case length pendingOperations of
    0 -> NoPendingProviderWork
    count -> PendingProviderWork count
 where
  pendingOperations =
    [ ()
    | AuthorityProviderPending {} <-
        Map.elems (authorityAggregateProviderOperations aggregate)
    ]

applyMigrationTransition
  :: AuthorityAdmissionAggregate
  -> (MigrationState -> (AuthorityAdmissionDecision, MigrationState))
  -> (AuthorityAdmissionDecision, AuthorityAdmissionAggregate)
applyMigrationTransition aggregate transition
  | authorityAggregateDecommission aggregate /= AuthorityServing =
      (AuthorityAdmissionCommandRefused AuthorityMigrationDuringDecommission, aggregate)
  | otherwise = case authorityAggregateAdmission aggregate of
      GenesisFrozen -> refuse AuthorityMigrationBeforeGenesis
      EstablishingBackup _ -> refuse AuthorityMigrationBeforeGenesis
      BackupRepairFrozen _ _ -> refuse AuthorityMigrationDuringBackupRepair
      BackupEstablished currentEpoch targetReceipt backupReceipt ->
        case authorityAggregateMigration aggregate of
          AuthorityCleanInstall -> refuse AuthorityMigrationNotStarted
          AuthorityMigrationControlled currentMigration ->
            let (decision, nextMigration) = transition currentMigration
             in case newlyPreparedPredecessor currentMigration nextMigration of
                  Just predecessor
                    | fromIntegral predecessor /= authorityEpochValue currentEpoch ->
                        refuse (AuthorityMigrationEpochPredecessorMismatch currentEpoch predecessor)
                  _
                    | requiresMigrationQuiescence currentMigration nextMigration
                    , Just refusal <- migrationQuiescenceRefusal aggregate ->
                        refuse refusal
                  _ ->
                    applyEpochTransition
                      currentEpoch
                      targetReceipt
                      backupReceipt
                      decision
                      currentMigration
                      nextMigration
 where
  applyEpochTransition currentEpoch targetReceipt backupReceipt decision currentMigration nextMigration =
    case activatedAuthorityEpoch currentMigration nextMigration of
      Just nextEpoch
        | nextEpoch < currentEpoch ->
            refuse (AuthorityMigrationEpochRegressed currentEpoch nextEpoch)
        | nextEpoch == currentEpoch ->
            refuse (AuthorityMigrationEpochNotAdvanced currentEpoch nextEpoch)
        | otherwise ->
            ( decision
            , aggregate
                { authorityAggregateAdmission =
                    BackupEstablished nextEpoch targetReceipt backupReceipt
                , authorityAggregateMigration =
                    AuthorityMigrationControlled nextMigration
                }
            )
      Nothing ->
        ( decision
        , aggregate
            { authorityAggregateMigration =
                AuthorityMigrationControlled nextMigration
            }
        )
  refuse refusal = (AuthorityAdmissionCommandRefused refusal, aggregate)

newlyPreparedPredecessor :: MigrationState -> MigrationState -> Maybe Word
newlyPreparedPredecessor current next = case (migrationEpochPromotion current, migrationEpochPromotion next) of
  (previous, Just promotion)
    | maybe True (\old -> epochPromotionTargetEpoch old /= epochPromotionTargetEpoch promotion) previous ->
        Just (epochPromotionPredecessorEpoch promotion)
  _ -> Nothing

requiresMigrationQuiescence :: MigrationState -> MigrationState -> Bool
requiresMigrationQuiescence current next =
  newlyPreparedPredecessor current next /= Nothing
    || activatedAuthorityEpoch current next /= Nothing
    || ( migrationNormalAdmissionEpoch current /= migrationNormalAdmissionEpoch next
           && migrationNormalAdmissionEpoch next /= Nothing
       )

migrationQuiescenceRefusal :: AuthorityAdmissionAggregate -> Maybe AuthorityAdmissionCommandRefusal
-- Submission reservations alone are not in-flight effect evidence. Other
-- role journals belong to the physical quiescence observation.
migrationQuiescenceRefusal aggregate = case aggregatePendingProviderWork aggregate of
  PendingProviderWork count -> Just (AuthorityMigrationPendingProviderOperations count)
  NoPendingProviderWork -> Nothing

activatedAuthorityEpoch :: MigrationState -> MigrationState -> Maybe AuthorityEpoch
activatedAuthorityEpoch current next =
  case migrationCommittedEpoch next of
    Just epoch
      | migrationCommittedEpoch current /= Just epoch ->
          authorityEpochFromValue (fromIntegral (migrationEpochValue epoch))
    _ -> Nothing

data AuthoritySubmissionDecision
  = AuthoritySubmissionDecided !SubmitDecision
  | AuthoritySubmissionRefusedByGate !AuthoritySubmissionGateRefusal
  | AuthoritySubmissionRefusedRetainedCapacity
  deriving stock (Eq, Show)

-- | Production submission outcome.  The caller identity and key generation
-- come from the verified transport slot; the client sequence is allocated by
-- the retained registry in the same CAS update as the submission ledger.
data AuthorityRegisteredSubmissionDecision
  = AuthorityRegisteredSubmissionDecided !RegisteredSubmissionDecision
  | AuthorityRegisteredSubmissionRefusedByGate !AuthoritySubmissionGateRefusal
  | AuthorityRegisteredSubmissionRefusedRetainedCapacity
  deriving stock (Eq, Show)

decideRegisteredAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> Either AuthorityAdmissionInvariantError AuthorityRegisteredSubmissionDecision
decideRegisteredAuthoritySubmission aggregate caller generation submissionKey digest =
  fst
    <$> prepareRegisteredAuthoritySubmission
      aggregate
      caller
      generation
      submissionKey
      digest

decideRegisteredAuthoritySubmissionUncompacted
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> Either AuthorityAdmissionInvariantError AuthorityRegisteredSubmissionDecision
decideRegisteredAuthoritySubmissionUncompacted aggregate caller generation submissionKey digest = do
  validateAuthorityAdmissionAggregate liveCapacity retainedCapacity aggregate
  case inspectRegisteredSubmission
    ledger
    registeredClients
    caller
    generation
    submissionKey
    digest of
    RegisteredSubmissionKnown decision ->
      pure (AuthorityRegisteredSubmissionDecided decision)
    RegisteredSubmissionFresh
      | retainedSubmissionCount ledger >= retainedCapacity ->
          pure AuthorityRegisteredSubmissionRefusedRetainedCapacity
      | otherwise -> case activeAuthorityEpoch aggregate of
          Left refusal -> pure (AuthorityRegisteredSubmissionRefusedByGate refusal)
          Right epoch ->
            pure
              ( AuthorityRegisteredSubmissionDecided
                  registeredDecision
              )
           where
            (registeredDecision, _, _) =
              reserveRegisteredSubmission
                epoch
                ledger
                registeredClients
                caller
                generation
                submissionKey
                digest
 where
  ledger = authorityAggregateSubmissionLedger aggregate
  registeredClients = authorityAggregateRegisteredClients aggregate
  liveCapacity = submissionCapacity ledger
  retainedCapacity = authorityAggregateRetainedCapacity aggregate

stepRegisteredAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityRegisteredSubmissionDecision, AuthorityAdmissionAggregate)
stepRegisteredAuthoritySubmission aggregate caller generation submissionKey digest = do
  (decision, prepared) <-
    prepareRegisteredAuthoritySubmission
      aggregate
      caller
      generation
      submissionKey
      digest
  case decision of
    AuthorityRegisteredSubmissionDecided
      accepted@(RegisteredSubmissionAccepted operationId) ->
        let (reserved, nextLedger, nextRegisteredClients) =
              reserveRegisteredSubmission
                (operationIdEpoch operationId)
                (authorityAggregateSubmissionLedger prepared)
                (authorityAggregateRegisteredClients prepared)
                caller
                generation
                submissionKey
                digest
            next =
              prepared
                { authorityAggregateSubmissionLedger = nextLedger
                , authorityAggregateSubmissionEpochs =
                    Map.insert
                      (operationIdClient operationId, operationIdSequence operationId)
                      (operationIdEpoch operationId)
                      (authorityAggregateSubmissionEpochs prepared)
                , authorityAggregateRegisteredClients = nextRegisteredClients
                }
         in if reserved == accepted
              then Right (AuthorityRegisteredSubmissionDecided accepted, next)
              else
                Right
                  ( AuthorityRegisteredSubmissionDecided
                      RegisteredSubmissionRefusedLedgerDiverged
                  , aggregate
                  )
    _ -> Right (decision, aggregate)

prepareRegisteredAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityRegisteredSubmissionDecision, AuthorityAdmissionAggregate)
prepareRegisteredAuthoritySubmission aggregate caller generation submissionKey digest = do
  decision <-
    decideRegisteredAuthoritySubmissionUncompacted
      aggregate
      caller
      generation
      submissionKey
      digest
  case decision of
    AuthorityRegisteredSubmissionRefusedRetainedCapacity -> do
      compacted <- compactOneTerminalSubmission aggregate
      case compacted of
        Nothing -> pure (decision, aggregate)
        Just next -> prepareRegisteredAuthoritySubmission next caller generation submissionKey digest
    _ -> pure (decision, aggregate)

observeRegisteredAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> Either AuthorityAdmissionInvariantError RegisteredSubmissionObservation
observeRegisteredAuthoritySubmission aggregate caller generation submissionKey = do
  let ledger = authorityAggregateSubmissionLedger aggregate
  validateAuthorityAdmissionAggregate
    (submissionCapacity ledger)
    (authorityAggregateRetainedCapacity aggregate)
    aggregate
  pure
    ( observeRegisteredSubmission
        ledger
        (authorityAggregateRegisteredClients aggregate)
        caller
        generation
        submissionKey
    )

data LocalPlatformAdmissionDecision
  = LocalPlatformAdmitted !OperationId
  | LocalPlatformResume !OperationId
  | LocalPlatformAlreadySettled !OperationId
  | LocalPlatformAdmissionBusy !OperationId
  | LocalPlatformAdmissionRefusedByGate !AuthoritySubmissionGateRefusal
  | LocalPlatformAdmissionRefused
  deriving stock (Eq, Show)

-- | This record uses a monotone cursor in the existing Authority aggregate.
-- Local applications carry no provider obligations or provider ledger entries.
stepLocalPlatformAdmission
  :: AuthorityScope
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> Natural
  -> ClientSubmissionKey
  -> LocalPlatformRequest
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (LocalPlatformAdmissionDecision, AuthorityAdmissionAggregate)
stepLocalPlatformAdmission authority caller generation expectedPrior key request aggregate = do
  validateCurrentAggregate aggregate
  if not
    ( authorizedLocalPlatformCaller authority caller generation aggregate
        && localPlatformRequestCurrent authority (authorityAggregateConfig aggregate) request
    )
    then refused
    else case journal of
      Just (LocalPlatformPending operation previousKey retained)
        | retained == request
        , owns operation
        , expectedPrior == currentSequence || (priorReplay && previousKey == key) ->
            pure (LocalPlatformResume operation, aggregate)
        | expectedPrior == currentSequence -> pure (LocalPlatformAdmissionBusy operation, aggregate)
        | otherwise -> refused
      Just (LocalPlatformSettled operation previousKey retained _)
        | priorReplay
        , previousKey == key
        , retained == request
        , owns operation ->
            pure (LocalPlatformAlreadySettled operation, aggregate)
        | previousKey == key -> refused
        | otherwise -> reserve
      Nothing -> reserve
 where
  journal = authorityAggregateLocalPlatform aggregate
  currentSequence = localPlatformJournalSequence journal
  priorReplay = expectedPrior + 1 == currentSequence
  owns operation = operationIdClient operation == localPlatformClient caller
  refused = pure (LocalPlatformAdmissionRefused, aggregate)
  reserve
    | expectedPrior /= currentSequence = refused
    | localPlatformRequestIsMaintenance request
    , liveSubmissionCount (authorityAggregateSubmissionLedger aggregate) /= 0
        || aggregatePendingProviderWork aggregate /= NoPendingProviderWork
        || authorityAggregatePendingCredentialArchive aggregate /= Nothing =
        pure (LocalPlatformAdmissionRefusedByGate AuthorityLocalPlatformProviderWorkPending, aggregate)
    | otherwise = case activeLocalPlatformEpoch aggregate of
        Left refusal -> pure (LocalPlatformAdmissionRefusedByGate refusal, aggregate)
        Right epoch -> do
          let operation =
                OperationId
                  epoch
                  (localPlatformClient caller)
                  (ClientSequence (currentSequence + 1))
                  (localPlatformRequestDigest request)
              next = aggregate {authorityAggregateLocalPlatform = Just (LocalPlatformPending operation key request)}
          validateCurrentAggregate next
          pure (LocalPlatformAdmitted operation, next)

data LocalPlatformSettlementDecision
  = LocalPlatformSettlementRecorded
  | LocalPlatformSettlementAlreadyRecorded
  | LocalPlatformSettlementRefused
  deriving stock (Eq, Show)

stepLocalPlatformSettlement
  :: AuthorityScope
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> LocalPlatformReadBack
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (LocalPlatformSettlementDecision, AuthorityAdmissionAggregate)
stepLocalPlatformSettlement authority caller generation operation observed aggregate = do
  validateCurrentAggregate aggregate
  if not
    ( authorizedLocalPlatformCaller authority caller generation aggregate
        && operationIdClient operation == localPlatformClient caller
    )
    then refused
    else case authorityAggregateLocalPlatform aggregate of
      Just (LocalPlatformPending retained key request)
        | retained == operation
        , localPlatformRequestCurrent authority (authorityAggregateConfig aggregate) request
        , localPlatformReadBackMatches request observed -> do
            let next =
                  aggregate
                    { authorityAggregateLocalPlatform = Just (LocalPlatformSettled operation key request observed)
                    }
            validateCurrentAggregate next
            pure (LocalPlatformSettlementRecorded, next)
      Just (LocalPlatformSettled retained _ request prior)
        | retained == operation
        , localPlatformAuthority request == authorityScopeText authority
        , prior == observed ->
            pure (LocalPlatformSettlementAlreadyRecorded, aggregate)
      _ -> refused
 where
  refused = pure (LocalPlatformSettlementRefused, aggregate)

authorizedLocalPlatformCaller
  :: AuthorityScope
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> AuthorityAdmissionAggregate
  -> Bool
authorizedLocalPlatformCaller authority caller generation aggregate =
  ( caller == CallerOperatorCli
      || (caller == CallerTestHarness && "prodbox-t-" `Text.isPrefixOf` authorityScopeText authority)
  )
    && isJust
      (registeredClientIdForCaller caller generation (authorityAggregateRegisteredClients aggregate))

data AuthorityProviderSubmissionDecision
  = AuthorityProviderSubmissionAccepted !OperationId
  | AuthorityProviderSubmissionDuplicatePending !OperationId
  | AuthorityProviderSubmissionDuplicateCompleted !OperationId !Text
  | AuthorityProviderSubmissionRefused !AuthorityRegisteredSubmissionDecision
  | AuthorityProviderStorageCanaryRefused !StorageCanaryAdmissionRefusal
  deriving stock (Eq, Show)

data AuthorityProviderSettlementDecision
  = AuthorityProviderSettlementCompleted
  | AuthorityProviderSettlementAlreadyCompleted !Text
  | AuthorityProviderSettlementRefused !Text
  deriving stock (Eq, Show)

-- | Reserve a registered submission and retain its exact Provider intent in
-- the same aggregate transition.  A duplicate is accepted only when the
-- retained intent and digest are byte-for-byte equal to the retry.
stepRegisteredProviderSubmission
  :: AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> ProviderIntent
  -> ProviderOperationCleanupOwner
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityProviderSubmissionDecision, AuthorityAdmissionAggregate)
stepRegisteredProviderSubmission aggregate =
  stepRegisteredProviderSubmissionWithScope
    (rpcKeyRegistryScope <$> authorityAggregateRpcKeyRegistry aggregate)
    aggregate

-- | The running Authority pins scope from its validated role configuration.
-- Its legacy-authentication aggregate can legitimately lack an RPC registry.
stepRegisteredProviderSubmissionAtScope
  :: AuthorityScope
  -> AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> ProviderIntent
  -> ProviderOperationCleanupOwner
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityProviderSubmissionDecision, AuthorityAdmissionAggregate)
stepRegisteredProviderSubmissionAtScope scope = stepRegisteredProviderSubmissionWithScope (Just scope)

stepRegisteredProviderSubmissionWithScope
  :: Maybe AuthorityScope
  -> AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> RegisteredClientGeneration
  -> ClientSubmissionKey
  -> RequestDigest
  -> ProviderIntent
  -> ProviderOperationCleanupOwner
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityProviderSubmissionDecision, AuthorityAdmissionAggregate)
stepRegisteredProviderSubmissionWithScope expectedScope aggregate caller generation submissionKey digest intent owner = do
  validateCurrentAggregate aggregate
  case inspectRegisteredSubmission
    (authorityAggregateSubmissionLedger aggregate)
    (authorityAggregateRegisteredClients aggregate)
    caller
    generation
    submissionKey
    digest of
    RegisteredSubmissionFresh
      | Just refusal <- storageCanaryAdmissionRefusal expectedScope aggregate caller intent ->
          pure (AuthorityProviderStorageCanaryRefused refusal, aggregate)
      | Just refusal <-
          providerAdmissionFreshSubmissionRefusalInternal
            (internalAuthorityAggregateProviderAdmissionEpoch aggregate)
            submissionKey ->
          pure
            ( AuthorityProviderSubmissionRefused
                ( AuthorityRegisteredSubmissionRefusedByGate
                    (providerAdmissionGateRefusal refusal)
                )
            , aggregate
            )
    _ -> submitOrReplay
 where
  submitOrReplay = do
    (decision, submitted) <-
      stepRegisteredAuthoritySubmission
        aggregate
        caller
        generation
        submissionKey
        digest
    case decision of
      AuthorityRegisteredSubmissionDecided (RegisteredSubmissionAccepted operation) -> do
        let key = providerOperationKey operation
            next =
              submitted
                { authorityAggregateProviderOperations =
                    Map.insert
                      key
                      (AuthorityProviderPending digest intent owner)
                      (authorityAggregateProviderOperations submitted)
                , authorityAggregateStorageCanary = case intent of
                    StorageCanaryIntent action scope
                      | action /= Canary.CanaryStatus ->
                          Just (StorageCanaryPending scope action submissionKey operation)
                    _ -> authorityAggregateStorageCanary submitted
                }
        validateCurrentAggregate next
        pure (AuthorityProviderSubmissionAccepted operation, next)
      AuthorityRegisteredSubmissionDecided (RegisteredSubmissionDuplicate operation) ->
        confirmDuplicate operation submitted
      _ -> pure (AuthorityProviderSubmissionRefused decision, submitted)

  confirmDuplicate operation submitted =
    case Map.lookup (providerOperationKey operation) (authorityAggregateProviderOperations submitted) of
      Just retained
        -- Sprint 4.85: the owner is part of the binding a retry must match. A
        -- second cleanup run replaying another run's submission key would
        -- otherwise inherit its durable outcome.
        | authorityProviderOperationDigest retained == digest
            && authorityProviderOperationIntent retained == intent
            && authorityProviderOperationCleanupOwner retained == owner ->
            pure
              ( case retained of
                  AuthorityProviderPending {} ->
                    AuthorityProviderSubmissionDuplicatePending operation
                  AuthorityProviderCompleted _ _ evidence _ ->
                    AuthorityProviderSubmissionDuplicateCompleted operation (providerReplyEvidence intent evidence)
              , submitted
              )
      _ ->
        Left
          ( AuthorityProviderOperationBindingMismatch
              (operationIdClient operation)
              (operationIdSequence operation)
          )

storageCanaryAdmissionRefusal
  :: Maybe AuthorityScope
  -> AuthorityAdmissionAggregate
  -> CallerPrincipal
  -> ProviderIntent
  -> Maybe StorageCanaryAdmissionRefusal
storageCanaryAdmissionRefusal expectedScope aggregate caller intent = case intent of
  StorageCanaryIntent action scope
    | caller /= CallerOperatorCli -> Just StorageCanaryOperatorRequired
    | fmap authorityScopeText expectedScope /= Just (Canary.canaryAuthorityScope scope) ->
        Just StorageCanaryForeignAuthority
    | Just registry <- authorityAggregateRpcKeyRegistry aggregate
    , Just (rpcKeyRegistryScope registry) /= expectedScope ->
        Just StorageCanaryForeignAuthority
    | Canary.isStorageCanaryTestAction action
    , not ("prodbox-t-" `Text.isPrefixOf` Canary.canaryAuthorityScope scope) ->
        Just StorageCanaryTestScopeRequired
    | otherwise -> case authorityAggregateStorageCanary aggregate of
        Just journal
          | storageCanaryJournalScope journal /= scope -> Just StorageCanaryForeignGeneration
          | StorageCanaryPending {} <- journal
          , action /= Canary.CanaryStatus ->
              Just StorageCanaryOperationPending
        Just StorageCanaryPresent {} -> Nothing
        _ | action == Canary.CanaryRetainTestVersion -> Just StorageCanaryTestVersionNeedsCanary
        Nothing | action == Canary.CanaryDelete -> Just StorageCanaryNeverAdmitted
        _ -> Nothing
  _ -> Nothing

storageCanaryJournalScope :: StorageCanaryJournal -> Canary.StorageCanaryScope
storageCanaryJournalScope journal = case journal of
  StorageCanaryPending scope _ _ _ -> scope
  StorageCanaryPresent scope _ -> scope
  StorageCanaryAbsent scope _ -> scope

-- Historical completions remain immutable, but their plaintext action token is
-- never projected back onto a current control-plane response.
providerReplyEvidence :: ProviderIntent -> Text -> Text
providerReplyEvidence intent evidence = case intent of
  RetiredSesInviteMailObservation {} -> retiredInviteMailEvidence
  _ -> evidence

providerAdmissionGateRefusal
  :: ProviderAdmissionFreshSubmissionRefusal
  -> AuthoritySubmissionGateRefusal
providerAdmissionGateRefusal refusal = case refusal of
  ProviderAdmissionFreshSubmissionCascadeAuditFrozen ->
    AuthorityProviderAdmissionCascadeFrozen
  ProviderAdmissionFreshSubmissionCredentialRevoked ->
    AuthorityProviderAdmissionCredentialRevoked
  ProviderAdmissionFreshSubmissionCredentialMutationPending ->
    AuthorityProviderAdmissionCredentialMutationPending

-- | Settle the exact retained Provider operation and its submission ledger in
-- one transition.  The completed evidence is immutable; a divergent replay is
-- refused without rewriting the first durable result.
stepRegisteredProviderSettlement
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> ProviderIntent
  -> Text
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (AuthorityProviderSettlementDecision, AuthorityAdmissionAggregate)
stepRegisteredProviderSettlement caller generation operation intent evidence aggregate = do
  validateCurrentAggregate aggregate
  if registeredClientIdForCaller caller generation (authorityAggregateRegisteredClients aggregate)
    == Just (operationIdClient operation)
    then Right ()
    else pureBindingFailure
  let key = providerOperationKey operation
  case Map.lookup key (authorityAggregateProviderOperations aggregate) of
    Nothing -> pure (AuthorityProviderSettlementRefused "provider operation is not retained", aggregate)
    Just retained
      | authorityProviderOperationDigest retained /= operationIdDigest operation
          || authorityProviderOperationIntent retained /= intent ->
          pure (AuthorityProviderSettlementRefused "provider operation binding mismatch", aggregate)
      | authorityAggregateSubmissionEpoch
          (operationIdClient operation)
          (operationIdSequence operation)
          aggregate
          /= Just (operationIdEpoch operation) ->
          pure (AuthorityProviderSettlementRefused "provider operation epoch mismatch", aggregate)
      | otherwise -> settle key retained
 where
  pureBindingFailure =
    Left
      ( AuthorityProviderOperationBindingMismatch
          (operationIdClient operation)
          (operationIdSequence operation)
      )

  settle _ (AuthorityProviderCompleted _ _ existing _)
    | existing == evidence =
        pure
          (AuthorityProviderSettlementAlreadyCompleted (providerReplyEvidence intent existing), aggregate)
    | otherwise =
        pure
          ( AuthorityProviderSettlementRefused "provider completion evidence mismatch"
          , aggregate
          )
  settle key (AuthorityProviderPending digest retainedIntent owner)
    | Left rule <- validateProviderIntentEvidence intent evidence =
        pure
          ( AuthorityProviderSettlementRefused
              ("provider completion evidence is invalid: " <> rule)
          , aggregate
          )
    | otherwise =
        case completeSubmission
          (operationIdClient operation)
          (operationIdSequence operation)
          (authorityAggregateSubmissionLedger aggregate) of
          Left SubmissionCompleteAfterCancel ->
            pure (AuthorityProviderSettlementRefused "provider submission was cancelled", aggregate)
          Left _ ->
            pure (AuthorityProviderSettlementRefused "provider submission is unavailable", aggregate)
          Right ledger -> do
            let next =
                  aggregate
                    { authorityAggregateSubmissionLedger = ledger
                    , authorityAggregateProviderOperations =
                        Map.insert
                          key
                          ( AuthorityProviderCompleted
                              digest
                              retainedIntent
                              evidence
                              owner
                          )
                          (authorityAggregateProviderOperations aggregate)
                    , authorityAggregateStorageCanary = case retainedIntent of
                        StorageCanaryIntent action scope
                          | Canary.storageCanaryMutationLeavesBucket action -> Just (StorageCanaryPresent scope operation)
                        StorageCanaryIntent Canary.CanaryDelete scope -> Just (StorageCanaryAbsent scope operation)
                        _ -> authorityAggregateStorageCanary aggregate
                    }
            validateCurrentAggregate next
            pure (AuthorityProviderSettlementCompleted, next)

-- | A restarted Authority cannot recover the outcome of an interrupted read.
-- Only the matching canary's observation records can be closed here. Their
-- unavailability remains explicit and cannot settle the canary mutation.
settleInterruptedStorageCanaryObservations
  :: AuthorityScope
  -> AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError AuthorityAdmissionAggregate
settleInterruptedStorageCanaryObservations installedScope aggregate = do
  validateCurrentAggregate aggregate
  settled <- case authorityAggregateStorageCanary aggregate of
    Just journal
      | let scope = storageCanaryJournalScope journal
      , Canary.canaryAuthorityScope scope == authorityScopeText installedScope ->
          foldM
            (settleObservation scope)
            aggregate
            (Map.toList (authorityAggregateProviderOperations aggregate))
    _ -> pure aggregate
  validateCurrentAggregate settled
  pure settled
 where
  settleObservation scope current (key@(client, sequenceNumber), operation) = case operation of
    AuthorityProviderPending digest intent@(StorageCanaryIntent Canary.CanaryStatus observedScope) owner
      | observedScope == scope
      , owner == ProviderOperationUnownedByCleanupRun -> do
          ledger <-
            first
              (const (AuthorityProviderOperationBindingMismatch client sequenceNumber))
              (completeSubmission client sequenceNumber (authorityAggregateSubmissionLedger current))
          pure
            current
              { authorityAggregateSubmissionLedger = ledger
              , authorityAggregateProviderOperations =
                  Map.insert
                    key
                    (AuthorityProviderCompleted digest intent Canary.storageCanaryObservationUnavailable owner)
                    (authorityAggregateProviderOperations current)
              }
    _ -> pure current

providerOperationKey :: OperationId -> (ClientId, ClientSequence)
providerOperationKey operation =
  (operationIdClient operation, operationIdSequence operation)

-- | Derive the sole checkpoint token for an admitted operation identity.  The
-- canonical tuple is hashed so no caller-controlled client or request text is
-- exposed on the checkpoint route and one operation cannot mint multiple
-- independent checkpoint capabilities.
authorityCheckpointOperationRef
  :: OperationId
  -> Either PulumiCheckpointOperationRefError PulumiCheckpointOperationRef
authorityCheckpointOperationRef operation =
  mkPulumiCheckpointOperationRef
    ( Text.pack "authority-operation-v1-"
        <> sha256Hex
          ( LazyByteString.toStrict
              ( serialise
                  ( 1 :: Word
                  , authorityEpochValue (operationIdEpoch operation)
                  , clientText (operationIdClient operation)
                  , sequenceValue (operationIdSequence operation)
                  , requestDigestText (operationIdDigest operation)
                  )
              )
          )
    )
 where
  clientText (ClientId value) = value
  sequenceValue (ClientSequence value) = value
  requestDigestText (RequestDigest value) = value

stepAuthorityCheckpointPermit
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> RegisteredPulumiCheckpoint
  -> CheckpointOperationKind
  -> Maybe PulumiCheckpointDigest
  -> Maybe CustodyDispositionRecord
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (CheckpointPermitDecision, AuthorityAdmissionAggregate)
stepAuthorityCheckpointPermit caller generation operationId registered kind expected disposition aggregate = do
  validateCurrentAggregate aggregate
  case admittedOperationRecord caller generation operationId aggregate of
    Left refusal -> pure (refusal, aggregate)
    Right record -> case authorityCheckpointOperationRef operationId of
      Left _ -> pure (CheckpointPermitRefusedSubmissionBinding, aggregate)
      Right operation -> registerWithCapacityRecovery record operation aggregate
 where
  registerWithCapacityRecovery record operation current = do
    (decision, checkpoints) <-
      mapLeftInvariant
        ( registerCheckpointOperationPermit
            operation
            registered
            kind
            expected
            disposition
            (authorityAggregatePulumiCheckpoints current)
        )
    case record of
      SubmissionInFlight _
        | decision == CheckpointPermitRefusedCapacity -> do
            compacted <- compactOneTerminalSubmission current
            case compacted of
              Nothing -> pure (decision, aggregate)
              Just next -> registerWithCapacityRecovery record operation next
        | otherwise -> validateCheckpointUpdate current decision checkpoints
      SubmissionSettled _ OperationCompletedOutcome
        | decision == CheckpointPermitAlreadyRegistered ->
            validateCheckpointUpdate current decision checkpoints
        | otherwise ->
            pure (CheckpointPermitRefusedSubmissionNotInFlight, aggregate)
      SubmissionSettled _ OperationCancelledOutcome ->
        pure (CheckpointPermitRefusedSubmissionNotInFlight, aggregate)

admittedOperationRecord
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> AuthorityAdmissionAggregate
  -> Either CheckpointPermitDecision SubmissionRecord
admittedOperationRecord caller generation operation aggregate
  | registeredClientIdForCaller
      caller
      generation
      (authorityAggregateRegisteredClients aggregate)
      /= Just (operationIdClient operation) =
      Left CheckpointPermitRefusedSubmissionBinding
  | otherwise = case lookupSubmissionRecord
      (authorityAggregateSubmissionLedger aggregate)
      (operationIdClient operation)
      (operationIdSequence operation) of
      Nothing -> Left CheckpointPermitRefusedSubmissionUnknown
      Just record
        | submissionRecordDigest record /= operationIdDigest operation ->
            Left CheckpointPermitRefusedSubmissionBinding
        | authorityAggregateSubmissionEpoch
            (operationIdClient operation)
            (operationIdSequence operation)
            aggregate
            /= Just (operationIdEpoch operation) ->
            Left CheckpointPermitRefusedSubmissionBinding
        | otherwise -> Right record

authorityCheckpointOperationStatus
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> AuthorityAdmissionAggregate
  -> Either CheckpointPermitDecision SubmissionStatus
authorityCheckpointOperationStatus caller generation operation aggregate =
  case admittedOperationRecord caller generation operation aggregate of
    Left refusal -> Left refusal
    Right record -> Right $ case record of
      SubmissionInFlight _ -> StatusInFlight
      SubmissionSettled _ outcome -> StatusSettled outcome

stepAuthorityCheckpointPublication
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> RegisteredPulumiCheckpoint
  -> VerifiedPulumiCheckpointRef
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (CheckpointMutationDecision, AuthorityAdmissionAggregate)
stepAuthorityCheckpointPublication caller generation operationId registered reference aggregate = do
  validateCurrentAggregate aggregate
  case admittedOperationRecord caller generation operationId aggregate of
    Left CheckpointPermitRefusedSubmissionUnknown ->
      pure (CheckpointMutationRefusedUnknownOperation, aggregate)
    Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
    Right record -> case authorityCheckpointOperationRef operationId of
      Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
      Right operation -> do
        (decision, checkpoints) <-
          mapLeftInvariant
            ( applyCheckpointPublication
                operation
                registered
                reference
                (authorityAggregatePulumiCheckpoints aggregate)
            )
        settleCheckpointMutation operationId record decision checkpoints aggregate

stepAuthorityCheckpointRestore
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> RegisteredPulumiCheckpoint
  -> VerifiedPulumiCheckpointRef
  -> VerifiedPulumiCheckpointRef
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (CheckpointMutationDecision, AuthorityAdmissionAggregate)
stepAuthorityCheckpointRestore
  caller
  generation
  operationId
  registered
  predecessor
  current
  aggregate = do
    validateCurrentAggregate aggregate
    case admittedOperationRecord caller generation operationId aggregate of
      Left CheckpointPermitRefusedSubmissionUnknown ->
        pure (CheckpointMutationRefusedUnknownOperation, aggregate)
      Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
      Right record -> case authorityCheckpointOperationRef operationId of
        Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
        Right operation -> do
          (decision, checkpoints) <-
            mapLeftInvariant
              ( applyCheckpointRestore
                  operation
                  registered
                  predecessor
                  current
                  (authorityAggregatePulumiCheckpoints aggregate)
              )
          settleCheckpointMutation operationId record decision checkpoints aggregate

stepAuthorityCheckpointRetirement
  :: CallerPrincipal
  -> RegisteredClientGeneration
  -> OperationId
  -> RegisteredPulumiCheckpoint
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (CheckpointMutationDecision, AuthorityAdmissionAggregate)
stepAuthorityCheckpointRetirement caller generation operationId registered aggregate = do
  validateCurrentAggregate aggregate
  case admittedOperationRecord caller generation operationId aggregate of
    Left CheckpointPermitRefusedSubmissionUnknown ->
      pure (CheckpointMutationRefusedUnknownOperation, aggregate)
    Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
    Right record -> case authorityCheckpointOperationRef operationId of
      Left _ -> pure (CheckpointMutationRefusedBinding, aggregate)
      Right operation -> do
        (decision, checkpoints) <-
          mapLeftInvariant
            ( applyCheckpointRetirement
                operation
                registered
                (authorityAggregatePulumiCheckpoints aggregate)
            )
        settleCheckpointMutation operationId record decision checkpoints aggregate

settleCheckpointMutation
  :: OperationId
  -> SubmissionRecord
  -> CheckpointMutationDecision
  -> AuthorityPulumiCheckpoints
  -> AuthorityAdmissionAggregate
  -> Either
       AuthorityAdmissionInvariantError
       (CheckpointMutationDecision, AuthorityAdmissionAggregate)
settleCheckpointMutation operation record decision checkpoints aggregate =
  case decision of
    CheckpointMutationApplied -> complete checkpoints
    CheckpointMutationAlreadyApplied -> complete checkpoints
    _ -> validateCheckpointUpdate aggregate decision checkpoints
 where
  complete nextCheckpoints = case record of
    SubmissionSettled _ OperationCancelledOutcome ->
      pure (CheckpointMutationRefusedBinding, aggregate)
    _ ->
      case completeSubmission
        (operationIdClient operation)
        (operationIdSequence operation)
        (authorityAggregateSubmissionLedger aggregate) of
        Left refusal ->
          pure (submissionCompletionRefusal refusal, aggregate)
        Right nextLedger -> do
          let next =
                aggregate
                  { authorityAggregatePulumiCheckpoints = nextCheckpoints
                  , authorityAggregateSubmissionLedger = nextLedger
                  }
          validateCurrentAggregate next
          pure (decision, next)

submissionCompletionRefusal
  :: SubmissionTransitionRefusal -> CheckpointMutationDecision
submissionCompletionRefusal _ = CheckpointMutationRefusedBinding

-- | Compact one deterministic terminal submission and its terminal checkpoint
-- permit.  The per-client floor preserves expiry; the registered reservation
-- remains as the bounded idempotency-key cursor, so a compacted key can never
-- be allocated a fresh mutation identity.
compactOneTerminalSubmission
  :: AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError (Maybe AuthorityAdmissionAggregate)
compactOneTerminalSubmission aggregate =
  tryCandidates (terminalHeadCandidates (authorityAggregateSubmissionLedger aggregate))
 where
  tryCandidates [] = pure Nothing
  tryCandidates ((client, seqNo, digest) : rest) =
    case authorityAggregateSubmissionEpoch client seqNo aggregate of
      Nothing -> Left AuthoritySubmissionEpochKeysMismatch
      Just epoch ->
        let operationId = OperationId epoch client seqNo digest
         in case authorityCheckpointOperationRef operationId of
              Left _ -> tryCandidates rest
              Right operation -> do
                (canCompact, checkpoints) <-
                  mapLeftInvariant
                    ( compactTerminalCheckpointOperation
                        operation
                        (authorityAggregatePulumiCheckpoints aggregate)
                    )
                if not canCompact
                  then tryCandidates rest
                  else do
                    nextLedger <-
                      mapLeftSubmission
                        ( compactClientTerminalsBelow
                            client
                            seqNo
                            (authorityAggregateSubmissionLedger aggregate)
                        )
                    let next =
                          aggregate
                            { authorityAggregateSubmissionLedger = nextLedger
                            , authorityAggregateSubmissionEpochs =
                                Map.delete
                                  (client, seqNo)
                                  (authorityAggregateSubmissionEpochs aggregate)
                            , authorityAggregateProviderOperations =
                                Map.delete
                                  (client, seqNo)
                                  (authorityAggregateProviderOperations aggregate)
                            , authorityAggregatePulumiCheckpoints = checkpoints
                            }
                    validateCurrentAggregate next
                    pure (Just next)

terminalHeadCandidates
  :: SubmissionLedger -> [(ClientId, ClientSequence, RequestDigest)]
terminalHeadCandidates ledger =
  [ (client, seqNo, digest)
  | (client, submissions) <- Map.toAscList (submissionClients ledger)
  , Just (seqNo, SubmissionSettled digest _) <-
      [Map.lookupGT (clientSequenceFloor submissions) (clientRecords submissions)]
  ]

mapLeftSubmission
  :: Either SubmissionTransitionRefusal value
  -> Either AuthorityAdmissionInvariantError value
mapLeftSubmission = either (Left . AuthoritySubmissionCompactionRefused) Right

validateCurrentAggregate
  :: AuthorityAdmissionAggregate
  -> Either AuthorityAdmissionInvariantError ()
validateCurrentAggregate aggregate =
  validateAuthorityAdmissionAggregate
    (submissionCapacity (authorityAggregateSubmissionLedger aggregate))
    (authorityAggregateRetainedCapacity aggregate)
    aggregate

mapLeftInvariant
  :: Either AuthorityPulumiCheckpointInvariantError value
  -> Either AuthorityAdmissionInvariantError value
mapLeftInvariant = either (Left . AuthorityPulumiCheckpointInvariant) Right

validateCheckpointUpdate
  :: AuthorityAdmissionAggregate
  -> decision
  -> AuthorityPulumiCheckpoints
  -> Either
       AuthorityAdmissionInvariantError
       (decision, AuthorityAdmissionAggregate)
validateCheckpointUpdate aggregate decision checkpoints = do
  let next = aggregate {authorityAggregatePulumiCheckpoints = checkpoints}
  validateCurrentAggregate next
  pure (decision, next)

sha256Hex :: ByteString.ByteString -> Text
sha256Hex =
  Text.pack
    . concatMap renderByte
    . ByteString.unpack
    . SHA256.hash
 where
  renderByte byte = case showHex byte "" of
    [digit] -> ['0', digit]
    digits -> digits

-- | Decide a submission without mutation.  Existing identities are resolved
-- before consulting the current gate: a response-lost acceptance remains
-- recoverable after a subsequent freeze.  Only a genuinely fresh identity needs
-- the current retained admission epoch.
decideAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> ClientId
  -> ClientSequence
  -> RequestDigest
  -> Either AuthorityAdmissionInvariantError AuthoritySubmissionDecision
decideAuthoritySubmission aggregate client seqNo digest = do
  validateAuthorityAdmissionAggregate liveCapacity retainedCapacity aggregate
  case lookupSubmissionRecord ledger client seqNo of
    Just record -> do
      boundEpoch <-
        maybe
          (Left AuthoritySubmissionEpochKeysMismatch)
          Right
          (authorityAggregateSubmissionEpoch client seqNo aggregate)
      pure (AuthoritySubmissionDecided (existingDecision boundEpoch record))
    Nothing
      | sequenceExpired ledger client seqNo ->
          pure (AuthoritySubmissionDecided SubmissionRefusedExpired)
      | retainedSubmissionCount ledger >= retainedCapacity ->
          pure AuthoritySubmissionRefusedRetainedCapacity
      | otherwise -> case activeAuthorityEpoch aggregate of
          Left refusal -> pure (AuthoritySubmissionRefusedByGate refusal)
          Right epoch ->
            pure
              ( AuthoritySubmissionDecided
                  (fst (stepSubmit epoch ledger client seqNo digest))
              )
 where
  ledger = authorityAggregateSubmissionLedger aggregate
  liveCapacity = submissionCapacity ledger
  retainedCapacity = authorityAggregateRetainedCapacity aggregate
  existingDecision epoch record =
    let existingDigest = submissionRecordDigest record
        operationId = OperationId epoch client seqNo digest
     in if existingDigest == digest
          then SubmissionDuplicate operationId
          else SubmissionRefusedSequenceReused

stepAuthoritySubmission
  :: AuthorityAdmissionAggregate
  -> ClientId
  -> ClientSequence
  -> RequestDigest
  -> Either
       AuthorityAdmissionInvariantError
       (AuthoritySubmissionDecision, AuthorityAdmissionAggregate)
stepAuthoritySubmission aggregate client seqNo digest = do
  decision <- decideAuthoritySubmission aggregate client seqNo digest
  case decision of
    AuthoritySubmissionDecided accepted@(SubmissionAccepted operationId) ->
      let ledger = authorityAggregateSubmissionLedger aggregate
          nextLedger = snd (stepSubmit (operationIdEpoch operationId) ledger client seqNo digest)
          next =
            aggregate
              { authorityAggregateSubmissionLedger = nextLedger
              , authorityAggregateSubmissionEpochs =
                  Map.insert
                    (client, seqNo)
                    (operationIdEpoch operationId)
                    (authorityAggregateSubmissionEpochs aggregate)
              }
       in Right (AuthoritySubmissionDecided accepted, next)
    _ -> Right (decision, aggregate)

authoritySubmissionStatus
  :: AuthorityAdmissionAggregate
  -> ClientId
  -> ClientSequence
  -> SubmissionStatus
authoritySubmissionStatus aggregate client seqNo =
  submissionStatus client seqNo (authorityAggregateSubmissionLedger aggregate)

lookupSubmissionRecord
  :: SubmissionLedger
  -> ClientId
  -> ClientSequence
  -> Maybe SubmissionRecord
lookupSubmissionRecord ledger client seqNo =
  Map.lookup client (submissionClients ledger) >>= Map.lookup seqNo . clientRecords

submissionRecordDigest :: SubmissionRecord -> RequestDigest
submissionRecordDigest record = case record of
  SubmissionInFlight digest -> digest
  SubmissionSettled digest _ -> digest

sequenceExpired :: SubmissionLedger -> ClientId -> ClientSequence -> Bool
sequenceExpired ledger client seqNo =
  case Map.lookup client (submissionClients ledger) of
    Nothing -> False
    Just submissions -> seqNo <= clientSequenceFloor submissions

retainedSubmissionCount :: SubmissionLedger -> Natural
retainedSubmissionCount = fromIntegral . Set.size . submissionKeySet
