{-# LANGUAGE DataKinds #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE GADTs #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}
{-# LANGUAGE TupleSections #-}

-- | Executable boundary for the physically separated control-plane roles. The
-- Lifecycle Authority, Authority Backup Adapter, and TLS Retention Adapter install
-- their production retained-store interpreters and signed-S3 readiness probes.
-- Roles whose production composition has not landed remain explicitly fail-closed.
module Prodbox.ControlPlane.Runtime
  ( ControlPlaneConfig (..)
  , RetainedDeliveryLane (..)
  , withRegisteredDeliveryAgent
  , ControlPlaneAuthenticationWire (..)
  , ControlPlaneTrustedCallerWire (..)
  , ControlPlaneRoleStore (..)
  , PrimaryStoreWire (..)
  , AuthorityBackupStoreWire (..)
  , TlsRetentionStoreWire (..)
  , ValidatedRoleStore (..)
  , ControlPlaneConfigError (..)
  , TlsRetentionStartupCause (..)
  , allTlsRetentionStartupCauses
  , renderTlsRetentionStartupCause
  , tlsRetentionStartupCauseFromStoreError
  , tlsRetentionStartupRefusalDisposition
  , TargetSecretAgentStartupCause (..)
  , allTargetSecretAgentStartupCauses
  , renderTargetSecretAgentStartupCause
  , TargetSecretAgentReadinessCause (..)
  , allTargetSecretAgentReadinessCauses
  , renderTargetSecretAgentReadinessCause
  , targetSecretAgentReadinessCause
  , targetSecretAgentReadinessDiagnosticDisposition
  , targetSecretAgentTombstoneReference
  , targetSecretAgentTrustResolutionCause
  , targetSecretAgentStartupRefusalDisposition
  , LifecycleAuthorityStartupCause (..)
  , allLifecycleAuthorityStartupCauses
  , renderLifecycleAuthorityStartupCause
  , LifecycleAuthorityInterpreterCause (..)
  , allLifecycleAuthorityInterpreterCauses
  , renderLifecycleAuthorityInterpreterCause
  , LifecycleAuthorityInitialAdmissionCause (..)
  , allLifecycleAuthorityInitialAdmissionCauses
  , renderLifecycleAuthorityInitialAdmissionCause
  , LifecycleAuthorityRegistrationUnobservableCause (..)
  , LifecycleAuthorityRegistrationStoreHttpCause (..)
  , allLifecycleAuthorityRegistrationStoreHttpCauses
  , renderLifecycleAuthorityRegistrationStoreHttpCause
  , ObjectStoreHttpStatusClass (..)
  , allObjectStoreHttpStatusClasses
  , renderObjectStoreHttpStatusClass
  , ObjectStoreS3ErrorCodeClass (..)
  , allObjectStoreS3ErrorCodeClasses
  , renderObjectStoreS3ErrorCodeClass
  , allLifecycleAuthorityRegistrationUnobservableCauses
  , renderLifecycleAuthorityRegistrationUnobservableCause
  , lifecycleAuthorityRegistrationUnobservableCause
  , lifecycleAuthorityInitialAdmissionModeFromRegistration
  , lifecycleAuthorityStartupCauseFromStoreError
  , lifecycleAuthorityStartupRefusalDisposition
  , AuthenticatedRuntimeInputs (..)
  , AuthenticatedRuntimeInstallError (..)
  , AuthenticatedRuntimeProvisioningGap (..)
  , installAuthenticatedRuntimeInterpreter
  , LifecycleAuthorityCoordinates (..)
  , AuthorityStartupMode (..)
  , authorityStartupModeFromRegistration
  , lifecycleAuthoritySubmissionCapacity
  , lifecycleAuthorityRetainedSubmissionCapacity
  , lifecycleAuthorityFirstReconcileRequestMaximum
  , lifecycleAuthorityReconcileAttemptRequestMaximum
  , lifecycleAuthorityReplayCapacity
  , lifecycleAuthorityQualificationAttemptRequestMaximum
  , lifecycleAuthorityQualificationResponseProfile
  , providerWorkerQualificationAttemptRequestMaximum
  , providerWorkerReplayCapacity
  , providerWorkerReplayMaximumEncodedBytes
  , tlsRetentionAdapterAttemptRequestMaximum
  , tlsRetentionAdapterReplayCapacity
  , tlsRetentionAdapterReplayMaximumEncodedBytes
  , authorityBackupReconcileAttemptRequestMaximum
  , authorityBackupQualificationPreludeRequestMaximum
  , authorityBackupCascadeCandidateRequestMaximum
  , authorityBackupQualificationAttemptRequestMaximum
  , authorityBackupCheckpointAttemptRequestMaximum
  , authorityBackupReplayCapacity
  , authorityBackupReplayMaximumEncodedBytes
  , targetSecretAgentReconcileAttemptRequestMaximum
  , targetSecretAgentCascadeCandidateRequestMaximum
  , targetSecretAgentCascadeCandidateResponseMaximumBytes
  , targetSecretAgentQualificationAttemptRequestMaximum
  , targetSecretAgentReplayCapacity
  , targetSecretAgentReplayMaximumEncodedBytes
  , classifyTlsRetentionWorkflowFailure
  , renderTlsWorkflowRetainCause
  , LifecycleAuthorityReadinessDependency (..)
  , lifecycleAuthorityReadinessDependencies
  , registeredClientTableFromTrustRegistry
  , validateControlPlaneConfig
  , mkLifecycleAuthorityCoordinates
  , LifecycleAuthorityBirthStartup
  , lifecycleAuthorityRuntimeInterpreter
  , authorityBackupRuntimeInterpreter
  , tlsRetentionRuntimeInterpreter
  , receiveControlPlaneRequest
  , runControlPlaneRole
  , serveControlPlaneConnection
  , controlPlaneCapacityInputs
  , controlPlaneCapacityPlan
  , controlPlaneRequestBudget
  , controlPlaneRequestBudgetFor
  , lifecycleAuthorityProviderHttpConfig
  , lifecycleAuthorityTargetObservationHttpConfig
  , lifecycleAuthorityTargetOneShotHttpConfig
  , refuseControlPlaneConnection
  )
where

import Control.Concurrent (threadDelay)
import Control.Concurrent.Async (async, wait, waitCatch)
import Control.Concurrent.STM
  ( TBQueue
  , TVar
  , atomically
  , modifyTVar'
  , newTBQueueIO
  , newTVarIO
  , readTBQueue
  , readTVar
  , readTVarIO
  , stateTVar
  , writeTBQueue
  , writeTVar
  )
import Control.Exception
  ( SomeAsyncException
  , SomeException
  , bracket
  , finally
  , fromException
  , mask
  , throwIO
  , try
  )
import Control.Monad (forever, void)
import Crypto.Random (getRandomBytes)
import Data.Bifunctor (first)
import Data.ByteString qualified as ByteString
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Data.Time.Clock (getCurrentTime)
import Data.Time.Clock.POSIX (utcTimeToPOSIXSeconds)
import Dhall qualified
import GHC.Clock (getMonotonicTimeNSec)
import GHC.Generics (Generic)
import Network.Socket
import Network.Socket.ByteString (recv)
import Numeric.Natural (Natural)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Bootstrap.Broker.TokenReview
  ( inClusterTokenReviewerForAudience
  , readProjectedNamespace
  )
import Prodbox.Bootstrap.Broker.Types (renderArtifactDigest)
import Prodbox.CLI.Command
  ( ControlPlaneLaunchOptions (..)
  , buildPlan
  , runPlanWithOptions
  )
import Prodbox.CLI.Output (writeDiagnosticLine)
import Prodbox.Capacity.AuthorityBackupBudget qualified as AuthorityBackupBudget
import Prodbox.Capacity.AwsLifecycleBudget
  ( AwsLifecycleWorkload (..)
  , awsLifecycleProviderBodyRequestMaximum
  , awsLifecycleRecordedOutputReadMaximum
  )
import Prodbox.Capacity.ControlPlaneReplayBudget qualified as ReplayBudget
import Prodbox.Capacity.ProviderWorkerBudget qualified as ProviderWorkerBudget
import Prodbox.Capacity.TargetWorkerBudget qualified as TargetWorkerBudget
import Prodbox.ControlPlane.AdminActionAuthorityExecutionEndpoint
  ( AdminActionAuthorityExecutionBoundary (..)
  , AdminLegacyDestinationBoundary (..)
  , AdminLegacyDestinationObservation (..)
  , AdminLegacyDestinationPublication (..)
  , adminActionAuthorityExecutionMaximumBytes
  , adminActionEffectMaximumEncodedBytes
  , adminActionEffectStateCodec
  , modelBAdminActionEffectRepository
  )
import Prodbox.ControlPlane.AdminActionEndpoint
  ( adminActionAuthenticatedHandler
  , adminActionEndpointMaximumBytes
  )
import Prodbox.ControlPlane.AdmissionJournalMirror
  ( initialiseRetainedJournalMirror
  , journalCustodyMountDirectory
  , journalMountDirectory
  , mirrorRetainedAdmissionRepository
  , observeJournalInitialization
  , observeRetainedJournalMirror
  )
import Prodbox.ControlPlane.AuthenticatedRoleInterpreter
  ( AuthenticatedRoleHandler (..)
  , AuthenticatedRoleProviders (..)
  , contextFreeAuthenticatedRoleHandler
  )
import Prodbox.ControlPlane.AuthenticatedRuntime
  ( AuthenticatedRuntimeInputs (..)
  , AuthenticatedRuntimeInstallError (..)
  , AuthenticatedRuntimeProvisioningGap (..)
  , ControlPlaneAuthenticationConfigError
  , ControlPlaneAuthenticationWire (..)
  , ControlPlaneTrustedCallerWire (..)
  , RouteTrustResolutionFailure (..)
  , ValidatedAuthenticationTopology
  , installAuthenticatedRuntimeInterpreter
  , installAuthenticatedRuntimeInterpreterWithVerifiedHandler
  , resolveRouteTrustRegistryWithFailure
  , validateControlPlaneAuthenticationWire
  , validatedAuthenticationMaximum
  , validatedAuthenticationSigningKeyRef
  , validatedAuthenticationSigningPrincipal
  )
import Prodbox.ControlPlane.AuthenticatedTransport
  ( AuthenticatedClientProviders (..)
  , AuthenticatedServerProviders (..)
  , RouteTrustRegistry
  , mkAuthenticatedClientTransport
  , mkAuthenticatedTransportBounds
  , routeTrustRegistryKeysFor
  )
import Prodbox.ControlPlane.AuthenticationRegistry
  ( targetSecretControllerAuditorVaultRole
  )
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityAdmissionRepository (..)
  , AuthorityAdmissionSnapshot (authorityAdmissionRevision, authorityAdmissionSnapshotState)
  , AuthorityOperationSubmitResult (..)
  , authorityAdmissionMaximumEncodedBytes
  , authorityAdmissionMigrationImportApplicator
  , serveAuthorityOperationSubmit
  )
import Prodbox.ControlPlane.AuthorityBackupAdapter
  ( authorityBackupRepository
  )
import Prodbox.ControlPlane.AuthorityBackupClient
  ( AuthorityCheckpointBackupClient (copyCheckpointBackup)
  , authorityAggregateBackupClientWithTransport
  , authorityCheckpointBackupClient
  , authorityCheckpointBackupMaximumResponseBytes
  )
import Prodbox.ControlPlane.AuthorityBackupEndpoint
  ( AuthorityBackupReceipt (..)
  , authorityBackupDigestText
  )
import Prodbox.ControlPlane.AuthorityBackupRetirementProduction
  ( confirmRetainedBackupWriterSettlement
  , reserveRetainedBackupDeletion
  , reserveRetainedLegacyBackupDeletion
  , settleRetainedBackupAccess
  , validateRetainedBackupRetirementIntent
  )
import Prodbox.ControlPlane.AuthorityControlProtocol (isEpochPromotionObservationForRole)
import Prodbox.ControlPlane.AuthorityJournalReadServer
  ( journalReadAudience
  , runAuthorityJournalReadServer
  )
import Prodbox.ControlPlane.AuthorityPeerContextEndpoint
  ( authorityPeerContextVerifiedHandler
  , isAuthorityPeerContextObservationForRole
  , vaultAuthorityPeerContextInterpreter
  )
import Prodbox.ControlPlane.AuthorityProviderEndpoint
  ( AuthorityProviderDispatchBoundary (..)
  , authorityProviderDispatchAuthenticatedHandler
  )
import Prodbox.ControlPlane.AwsAdminAuthorizedRecoveryProduction
  ( productionObserveAuthorityBackupWriter
  , productionObserveAuthorityBackupWriterAbsence
  , productionObserveCredentialWorkerQuiescence
  , productionObserveExpiredAwsAdminAttemptAbsence
  , productionProveAwsAdminAttestedRecovery
  , productionProveAwsAdminAuthorizedRecovery
  )
import Prodbox.ControlPlane.AwsAdminPreparedTargetProduction
  ( productionAwsAdminPreparedTargetLifecycle
  )
import Prodbox.ControlPlane.AwsAdminProvisionerEndpoint
  ( AwsAdminBackupRetirementBoundary (..)
  , awsAdminProvisionerAuthenticatedHandler
  , awsAdminProvisionerMaximumBytes
  )
import Prodbox.ControlPlane.AwsAdminTargetRevokeEndpoint
  ( AwsAdminTargetRevokeVerification (..)
  , awsAdminTargetRevokeAuthenticatedHandler
  , awsAdminTargetRevokeMaximumBytes
  , vaultAwsAdminTargetRevokeBoundary
  )
import Prodbox.ControlPlane.AwsStackCreationBindingRepository
  ( awsStackCreationBindingModelBCodec
  , modelBAwsStackCreationBindingRepository
  )
import Prodbox.ControlPlane.AwsStackReaderRepository.Internal
  ( awsStackReaderModelBCodec
  , lifecycleAuthorityAwsStackReaderClient
  , modelBAwsStackReaderRepository
  )
import Prodbox.ControlPlane.BootstrapCustodyClient qualified as BootstrapCustody
import Prodbox.ControlPlane.BootstrapHandoffEndpoint
  ( bootstrapHandoffAuthenticatedHandler
  , observeBootstrapHandoffDependency
  , vaultBootstrapHandoffRepository
  )
import Prodbox.ControlPlane.CallerPrincipal
  ( CallerPrincipal (CallerService)
  , callerPrincipalCode
  )
import Prodbox.ControlPlane.Capacity
  ( AdmissionDecision (AdmissionAdmit, AdmissionRejected)
  , AdmissionQueue
  , AdmissionRequest (AdmissionRequest)
  , RawServiceCapacityPlan (..)
  , RejectionReason (RejectedDeadlineUnmeetable, RejectedSaturated)
  , RequestId (RequestId)
  , ServiceCapacityPlan
  , ServiceCapacityPlanError
  , admit
  , completeService
  , emptyAdmissionQueue
  , mkServiceCapacityPlan
  , serviceCapacityQueueCapacity
  , serviceCapacityWorkerCount
  )
import Prodbox.ControlPlane.CascadeRetainedSlotEndpoint.Internal
  ( cascadeRetainedSlotModelBCodec
  , lifecycleAuthorityCascadeRetainedSlotEndpointHandlerInternal
  )
import Prodbox.ControlPlane.CleanupProgramDescriptorRepository.Internal
  ( cleanupProgramDescriptorModelBCodec
  , modelBCleanupProgramDescriptorRepository
  )
import Prodbox.ControlPlane.CleanupRunEndpoint
  ( CleanupRunRepositoryProvider (..)
  )
import Prodbox.ControlPlane.Client
  ( mkAuthorityBackupEndpoint
  , mkLifecycleAuthorityEndpoint
  , mkProviderWorkerEndpoint
  , mkTargetSecretAgentEndpoint
  , mkTlsRetentionEndpoint
  , newControlPlaneClient
  )
import Prodbox.ControlPlane.ClosedRefusalToken (closedRefusalToken)
import Prodbox.ControlPlane.ConfigBackupClient (configBackupClient)
import Prodbox.ControlPlane.ConfigEndpoint
  ( aggregateConfigAuthorityRepository
  )
import Prodbox.ControlPlane.ConfigPayload
  ( productionConfigPayloadCompiler
  )
import Prodbox.ControlPlane.ConfigProductionStore
  ( productionConfigBlobStore
  , productionLocalConfigBlobStore
  )
import Prodbox.ControlPlane.ControllerOwnerRepository
  ( controllerOwnerModelBCodec
  , modelBControllerOwnerRepository
  )
import Prodbox.ControlPlane.Coordinate (mkAuthorityScope)
import Prodbox.ControlPlane.Coordinate qualified as Coordinate
import Prodbox.ControlPlane.Deadline
  ( Deadline
  , DeadlineAdmission (AdmissionMissesDeadline, AdmissionWithinDeadline)
  , DeadlineObservation (DeadlineExpired, DeadlineOpen)
  , MonotonicInstant
  , RemainingDuration (RemainingDuration)
  , WorkEstimate (WorkEstimate)
  , deadlineAdmission
  , deadlineAtOffset
  , deadlineObservation
  , monotonicInstantFromMicros
  , monotonicInstantMicros
  )
import Prodbox.ControlPlane.DecommissionClient
  ( requestTargetDecommissionInventory
  )
import Prodbox.ControlPlane.DecommissionProduction
  ( authorityDecommissionRepositories
  )
import Prodbox.ControlPlane.DedicatedAdapterStore
  ( AuthorityBackupStoreConfig
  , DedicatedAdapterBinding
  , DedicatedAdapterKind (AuthorityBackupAdapter, TlsRetentionAdapter)
  , DedicatedAdapterReadiness (..)
  , DedicatedAdapterStoreError (..)
  , TlsRetentionStoreConfig
  , adapterBindingTransport
  , adapterObjectStoreReadiness
  , mkAuthorityBackupStoreConfig
  , mkTlsRetentionStoreConfig
  , newAuthorityBackupAdapterBinding
  , newTlsRetentionAdapterBinding
  , renderDedicatedAdapterReadinessCause
  )
import Prodbox.ControlPlane.EksDrainIntentClient
  ( lifecycleAuthorityEksDrainIntentClient
  )
import Prodbox.ControlPlane.EksDrainIntentRepository
  ( eksDrainIntentModelBCodec
  , modelBEksDrainIntentRepository
  )
import Prodbox.ControlPlane.EksDrainReadBackReceiptClient
  ( lifecycleAuthorityEksDrainReadBackReceiptClient
  )
import Prodbox.ControlPlane.EksDrainReadBackReceiptRepository
  ( eksDrainReadBackReceiptModelBCodec
  , modelBEksDrainReadBackReceiptRepository
  )
import Prodbox.ControlPlane.EpochBindingReadback
  ( epochBindingReadbackVerifiedHandler
  , isPhysicalEpochReadbackForRole
  , vaultEpochAuthenticationBackend
  )
import Prodbox.ControlPlane.ExternalMaterialIngressEndpoint
  ( ExternalMaterialIngressReceiptRecovery (..)
  , ExternalMaterialIngressReceiptRecoveryResult (..)
  , externalMaterialIngressAuthenticatedHandler
  , externalMaterialIngressMaximumEncodedBytes
  , modelBExternalMaterialIngressRepository
  )
import Prodbox.ControlPlane.FederationRegistrationEndpoint
  ( FederationRegistrationBoundary (..)
  , federationRegistrationAuthenticatedHandler
  , federationRegistrationMaximumBytes
  , federationRegistrationStateCodec
  , modelBFederationRegistrationRepository
  )
import Prodbox.ControlPlane.InClusterAuthorityStore
  ( InClusterAuthorityStore
  , InClusterAuthorityStoreConfig
  , InClusterAuthorityStoreConfigError
  , InClusterAuthorityStoreError (..)
  , inClusterAuthorityCheckpointAuthority
  , inClusterAuthorityModelBCasAdapter
  , inClusterAuthorityReady
  , inClusterAuthorityTransport
  , mkInClusterAuthorityStoreConfig
  , newInClusterAuthorityStore
  )
import Prodbox.ControlPlane.Interpreter (realMonotonicNow)
import Prodbox.ControlPlane.ListenPort
  ( controlPlaneClusterServiceUrlText
  , controlPlaneListenPort
  , controlPlaneListenPortNumber
  )
import Prodbox.ControlPlane.LocalRke2HostObservationEndpoint.Internal
  ( lifecycleAuthorityLocalRke2HostObservationEndpointHandlerInternal
  )
import Prodbox.ControlPlane.LocalRke2HostObservationRepository.Internal
  ( localRke2HostObservationModelBCodecInternal
  , modelBLocalRke2HostObservationRepositoryInternal
  )
import Prodbox.ControlPlane.OwnershipManifestRepository
  ( modelBOwnershipManifestRepository
  , ownershipManifestModelBCodec
  )
import Prodbox.ControlPlane.ProjectionImportEndpoint
  ( mkProjectionImportHandlerWithApplicator
  , resolvingProjectionImportHandler
  )
import Prodbox.ControlPlane.ProjectionImportRegistration
  ( productionProjectionImportFromRegistration
  , projectionImportRegistrationCoordinate
  , projectionImportRegistrationLeaseKey
  , projectionImportRegistrationModelBCodec
  )
import Prodbox.ControlPlane.ProviderAssumedRoleSession
  ( ProviderIamIdentity (..)
  , scopedProviderWorkerConfigVersion
  )
import Prodbox.ControlPlane.ProviderAwsScopeReceipt.Internal
  ( lifecycleAuthorityProviderAwsScopeReaderInternal
  )
import Prodbox.ControlPlane.ProviderCredentialMutationRuntime
  ( ProviderCredentialParentRecoveryBoundary (..)
  , providerCredentialMutationBoundary
  )
import Prodbox.ControlPlane.ProviderProduction
  ( providerProductionCapabilities
  , providerProductionNarrowSession
  , providerProductionReady
  )
import Prodbox.ControlPlane.ProviderScopeObservation
  ( authorityProviderScopeObservationAuthenticatedHandler
  )
import Prodbox.ControlPlane.ProviderWorkerClient
  ( dispatchProviderCommittedIntent
  , providerWorkerExecutionAuthenticatedHandlerObserved
  , providerWorkerResponseMaximumBytes
  , renderProviderWorkerClientError
  )
import Prodbox.ControlPlane.ProviderWorkerDiagnostic
  ( ProviderWorkerRequestCause (..)
  , ProviderWorkerRequestObserver
  , ProviderWorkerRequestStage (..)
  , mkProviderWorkerRequestObserver
  , observeProviderWorkerRequest
  , renderProviderWorkerRequestCause
  , renderProviderWorkerRequestStage
  )
import Prodbox.ControlPlane.ProviderWorkerExecution
  ( ProviderWorkerTrustRepository (..)
  , mkAcceptedProviderAuthority
  , mkProviderIntentPublicKey
  , mkProviderIssuerKeyGeneration
  , mkProviderWorkerExecutionBoundary
  , providerCommittedIntentMaximumEncodedBytes
  )
import Prodbox.ControlPlane.PulumiCheckpointEndpoint
  ( PulumiCheckpointMutationTicket (..)
  , PulumiCheckpointObservation (..)
  , PulumiCheckpointPublicationResult (..)
  , PulumiCheckpointRepository (..)
  , mkPulumiCheckpointHandler
  )
import Prodbox.ControlPlane.PulumiCheckpointProductionStore
  ( productionPulumiCheckpointBlobStore
  )
import Prodbox.ControlPlane.PulumiCheckpointRepository
  ( aggregatePulumiCheckpointRepository
  )
import Prodbox.ControlPlane.RecoveryPlaneEndpoint.Internal
  ( lifecycleAuthorityRecoveryPlaneEndpointHandlerInternal
  )
import Prodbox.ControlPlane.RecoveryPlaneRepository.Internal
  ( modelBRecoveryPlaneRepository
  , recoveryPlaneModelBCodecInternal
  )
import Prodbox.ControlPlane.RegisteredStackCleanupSelection
  ( lifecycleAuthorityRegisteredStackCleanupBoundary
  )
import Prodbox.ControlPlane.RegisteredStackCreationProducer
  ( lifecycleAuthorityRegisteredStackCreationBoundary
  )
import Prodbox.ControlPlane.RegisteredStackGenerationRepository
  ( modelBRegisteredStackGenerationRepository
  , modelBStackGenerationCursorRepository
  , registeredStackGenerationModelBCodec
  , stackGenerationCursorModelBCodec
  )
import Prodbox.ControlPlane.RequestAuthentication
  ( RequestSigningCapability
  , VerifiedCallerSlot
  , signingKeyGenerationValue
  , trustedRequestCallerPrincipal
  , trustedRequestGeneration
  , trustedRequestPublicKeyBytes
  )
import Prodbox.ControlPlane.RequestReplay
  ( ReplayAttemptId
  , RequestReplayRepository (readRequestReplayProjection)
  , initialRequestReplayProjection
  , mkReplayAttemptId
  , mkReplayCasAttempts
  , mkRequestReplayLimits
  , modelBRequestReplayRepository
  , requestReplayCodec
  )
import Prodbox.ControlPlane.RetainedAuthentication
  ( authorityAdmissionWithRetainedEpoch
  , authorityAuthenticationEpoch
  , readRetainedAuthorityEpoch
  , reconcileRetainedAuthorityEpoch
  , vaultRequestReplayRepository
  )
import Prodbox.ControlPlane.RetainedMaterialDeliveryCoordinator
  ( coordinateRetainedMaterialDelivery
  , ensureRetainedMaterialCurrentSource
  , retainedDeliveryRequestTarget
  )
import Prodbox.ControlPlane.RetainedMaterialDeliveryEndpoint
  ( RetainedMaterialDeliveryBoundary (..)
  , retainedMaterialDeliveryAuthenticatedHandler
  , withRetainedDeliveryRefusalLog
  )
import Prodbox.ControlPlane.RetainedMaterialDeliveryProduction
  ( productionRetainedMaterialDeliveryWithKeyPair
  , retainedMaterialDeliveryTargetReceipt
  )
import Prodbox.ControlPlane.RetainedMaterialRepository
  ( modelBRetainedMaterialRepository
  , retainedMaterialModelBCodec
  )
import Prodbox.ControlPlane.RetainedSesLeaseEndpoint
  ( mkRetainedSesLeaseHandler
  , resolvingRetainedSesLeaseHandler
  , retainedSesLeaseModelBCodec
  )
import Prodbox.ControlPlane.RoleInterpreters
  ( LifecycleAuthorityDecommissionInputs
      ( LifecycleAuthorityDecommissionProvisioned
      )
  , TargetSecretAgentDecommissionInputs
    ( TargetSecretAgentDecommissionProvisioned
    )
  , authorityBackupInterpreter
  , lifecycleAuthorityAdminActionExecutionAuthenticatedHandler
  , lifecycleAuthorityAdmissionAuthenticatedHandler
  , lifecycleAuthorityAwsStackCreationBindingAuthenticatedHandler
  , lifecycleAuthorityAwsStackReaderAuthenticatedHandler
  , lifecycleAuthorityCascadeRetainedSlotAuthenticatedHandler
  , lifecycleAuthorityControllerOwnerAuthenticatedHandler
  , lifecycleAuthorityDecommissionAuthenticatedHandler
  , lifecycleAuthorityEksDrainIntentAuthenticatedHandler
  , lifecycleAuthorityEksDrainReadBackReceiptAuthenticatedHandler
  , lifecycleAuthorityLocalRke2HostObservationAuthenticatedHandler
  , lifecycleAuthorityOwnershipManifestAuthenticatedHandler
  , lifecycleAuthorityRecoveryPlaneAuthenticatedHandler
  , lifecycleAuthorityTlsRetentionAuthenticatedHandler
  , lifecycleAuthorityTlsRetentionWorkflowAuthenticatedHandler
  , targetSecretAgentAdminActionAuthenticatedHandler
  , targetSecretAgentDecommissionAuthenticatedHandler
  , tlsRetentionInterpreter
  )
import Prodbox.ControlPlane.RoleReadiness
  ( RoleDependencyObservation (..)
  , RoleReadinessFacts (..)
  , RoleReadinessState (..)
  , computeRoleReadiness
  , controlPlaneRoleReadinessSchedule
  , layerRoleReadinessSource
  , noRoleReadinessContribution
  , roleDependencyFromOutcome
  , roleReadinessSnapshot
  )
import Prodbox.ControlPlane.RoleReadinessObserver
  ( RoleReadinessObserver
  , newRoleReadinessObserver
  , roleReadinessObserverSource
  , withRoleReadinessObservers
  )
import Prodbox.ControlPlane.Route
  ( ControlPlaneRoute (LifecycleOperationSubmit, ProviderWorkApply)
  , routesForRole
  )
import Prodbox.ControlPlane.Server
  ( ControlPlaneDisposition (..)
  , ControlPlaneFramingError
  , ControlPlaneFramingProgress (..)
  , RoleInterpreter (interpreterReadiness)
  , RoleReadinessResolver (..)
  , classifyControlPlaneRequest
  , controlPlaneMaximumBodyBytes
  , finishControlPlaneRequestFraming
  , inspectControlPlaneRequestFraming
  , mkRoleReadinessResolver
  , renderHttpResponse
  , serveControlPlaneRequest
  )
import Prodbox.ControlPlane.TargetAuthorityEpochBinding
  ( TargetEpochAgentRegistry
  , homeTargetEpochAgentRegistry
  , targetEpochRegistrySubstrateForCluster
  , vaultTargetEpochBindingInterpreter
  )
import Prodbox.ControlPlane.TargetAuthorityEpochEndpoint
  ( isTargetEpochObservationForRole
  , targetEpochVerifiedHandler
  )
import Prodbox.ControlPlane.TargetAuthorityEpochExecution (vaultTargetEpochExecutionInterpreter)
import Prodbox.ControlPlane.TargetAuthorityTrustClient
  ( targetAuthorityTrustClient
  )
import Prodbox.ControlPlane.TargetAuthorityTrustEndpoint
  ( targetAuthorityTrustAuthenticatedHandler
  , vaultTargetAuthorityTrustRepository
  )
import Prodbox.ControlPlane.TargetIntentAuthorityClient
  ( requestTargetCommittedIntent
  , targetIntentAuthorityClient
  )
import Prodbox.ControlPlane.TargetIntentAuthorityEndpoint
  ( targetIntentIssueAuthenticatedHandler
  )
import Prodbox.ControlPlane.TargetIntentAuthorityProduction
  ( productionTargetIntentIssuerBoundary
  )
import Prodbox.ControlPlane.TargetMaterialClient
  ( TargetMaterialClient
  , observeRegisteredTargetMaterial
  , targetMaterialClient
  , targetWorkerReceiptFromMaterialObservation
  )
import Prodbox.ControlPlane.TargetMaterialEndpoint
  ( TargetMaterialReadinessStage
  , allTargetMaterialReadinessStages
  , decodeTargetMaterialReadinessDependencyLabel
  , observeVaultTargetMaterialDependencies
  , renderTargetMaterialReadinessStage
  , targetMaterialObservationAuthenticatedHandler
  , targetMaterialResponseMaximumBytes
  , vaultTargetMaterialRepository
  )
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( AwsCredentialIdentity (AwsAuthorityBackupStore, AwsLifecycleProvider)
  , TargetSecretId
    ( TargetAcmeEab
    , TargetAwsCredential
    , TargetFederationCustody
    , TargetPublicEdgeTls
    , TargetSesSmtp
    )
  , allTargetMaterialIds
  , compiledTargetSecretSink
  , targetSecretIdToken
  )
import Prodbox.ControlPlane.TargetMaterializationProduction
  ( ProductionTargetMaterializationBoundary
  , classifyTargetIntentIssueError
  , productionTargetMaterializationBoundary
  , renderTargetWorkerCoordinatorDiagnostic
  )
import Prodbox.ControlPlane.TargetOneShotOperationEndpoint
  ( TargetOneShotOperationBoundary (..)
  , targetOneShotOperationAuthenticatedHandler
  )
import Prodbox.ControlPlane.TargetRetainedMaterialRewrapClient
  ( TargetRetainedMaterialRewrapClient
  , targetRetainedMaterialRewrapClient
  )
import Prodbox.ControlPlane.TargetRetainedMaterialRewrapEndpoint
  ( TargetRetainedMaterialSourceObservation (..)
  , targetRetainedMaterialRewrapAuthenticatedHandler
  , withTargetRetainedRewrapRefusalLog
  )
import Prodbox.ControlPlane.TargetRetainedMaterialRewrapProduction
  ( productionTargetRetainedMaterialRewrapBoundary
  )
import Prodbox.ControlPlane.TargetRetainedMaterialSourceClient
  ( TargetRetainedMaterialSourceResult (..)
  , observeTargetRetainedMaterialSource
  , renderTargetRetainedMaterialSourceClientCause
  )
import Prodbox.ControlPlane.TargetSecretAgentExecution
  ( TargetAgentIdentity
  , encodeSignedTargetCommittedIntent
  , mkTargetAgentIdentity
  , targetAgentClusterIdentity
  , targetAgentRolloutDigest
  )
import Prodbox.ControlPlane.TargetSecretWorker
  ( TargetWorkerIngressSchema (..)
  , mkTargetWorkerImageDigest
  , targetWorkerSchemaToken
  )
import Prodbox.ControlPlane.TargetSecretWorkerCoordinator
  ( coordinateTargetOneShotOperation
  )
import Prodbox.ControlPlane.TargetSecretWorkerProduction
  ( TargetWorkerJobConnection (..)
  , targetWorkerControllerAuditOps
  , targetWorkerKubernetesBoundary
  , vaultTargetWorkerRetainedExecutionBoundary
  )
import Prodbox.ControlPlane.TargetSecretWorkerProtocol
  ( targetWorkerOperationInputSchema
  , targetWorkerOperationRequestDigest
  )
import Prodbox.ControlPlane.TlsRetentionAdapter
  ( tlsRetentionRepository
  )
import Prodbox.ControlPlane.TlsRetentionAuthority
  ( diagnoseTlsRetentionAuthorityRepository
  , modelBTlsRetentionAuthorityRepository
  , tlsRetentionAuthorityCoordinate
  , tlsRetentionStateCodec
  )
import Prodbox.ControlPlane.TlsRetentionAuthorityClient
  ( mkTlsRetentionAuthorityClient
  , renderTlsRetentionAuthorityClientCause
  )
import Prodbox.ControlPlane.TlsRetentionClient
  ( renderTlsRetentionClientCause
  , tlsRetentionClientWithTransport
  , tlsRetentionMaximumResponseBytes
  )
import Prodbox.ControlPlane.TlsRetentionWorkflow
  ( TlsRetentionWorkflow (..)
  , TlsRetentionWorkflowError (..)
  , TlsWorkflowRestoreOutcome (..)
  , TlsWorkflowRetainOutcome (..)
  , restorePublicEdgeTlsWorkflow
  , retainPublicEdgeTlsWorkflow
  )
import Prodbox.ControlPlane.TlsRetentionWorkflowAuthorityEndpoint
  ( TlsRetentionWorkflowAuthorityBoundary (..)
  , TlsRetentionWorkflowAuthorityFailure (..)
  , TlsRetentionWorkflowAuthorityRequest (..)
  , TlsRetentionWorkflowAuthorityResponse (..)
  )
import Prodbox.ControlPlane.TlsTargetAgentClient
  ( renderTlsTargetAgentClientCause
  , tlsTargetAgentClientReplayCapacityExhausted
  , tlsTargetAgentClientWithTransport
  )
import Prodbox.ControlPlane.TransitRequestAuthentication
  ( TransitPublicGenerationError (..)
  , resolveTransitPublicGenerationDetailed
  , resolveTransitRequestSigningCapability
  , transitAuthenticatedClientProviders
  )
import Prodbox.ControlPlane.TrustedTargetSink
  ( vaultTrustedTargetSink
  )
import Prodbox.ControlPlane.VaultAccessorAudit
  ( isBoundedBatchAuditorLogin
  )
import Prodbox.ControlPlane.VaultSession
  ( ControlPlaneVaultConfig
  , controlPlaneVaultAddress
  , controlPlaneVaultAuthPath
  , mkControlPlaneVaultConfig
  , newControlPlaneVaultSession
  , readProjectedServiceAccountJwt
  )
import Prodbox.Gateway.Logging (field, logError, logInfo)
import Prodbox.Http.Client (HttpConfig (..), HttpError (..), defaultHttpConfig)
import Prodbox.Http.ReplyStatus
  ( ReplyStatus (..)
  , replyStatusCode
  )
import Prodbox.Http.ResponseObligation
  ( ResponseObligation
  , ResponseRefusal (ResponseCancelled, ResponseHandlerFailed)
  , mkResponseObligation
  , renderResponseRefusalReason
  , responseWriteBudgetMicrosDefault
  , withResponseObligation
  )
import Prodbox.K8s.InCluster (inClusterNamespacePath)
import Prodbox.Lifecycle.AdminAction.Authority
  ( AdminActionAuthorityBoundary (..)
  , modelBAdminActionAuthorityRepository
  )
import Prodbox.Lifecycle.AdminAction.Protocol
  ( AdminActionBackupReceipt
  , AdminActionPermitCore
  , adminActionExecutionStateCodec
  , adminActionPermitBackupDigest
  , adminActionPermitBackupPayload
  , mkAdminActionBackupReceipt
  )
import Prodbox.Lifecycle.Authority.Admission
  ( AuthorityAdmissionAggregate
  , AuthorityRegisteredSubmissionDecision (..)
  , authorityAggregateRegisteredClients
  , initialCleanInstallAuthorityWithRegisteredClients
  , initialMigratingAuthorityWithRegisteredClients
  , settleInterruptedStorageCanaryObservations
  )
import Prodbox.Lifecycle.Authority.ClientRegistry
  ( RegisteredClientTable
  , RegisteredSubmissionDecision (..)
  , clientPrincipalForCaller
  , mkClientSubmissionKey
  , mkRegisteredClientGeneration
  , mkRegisteredClientSlot
  , mkRegisteredClientSpec
  , mkRegisteredClientTable
  )
import Prodbox.Lifecycle.Authority.EpochTopology (CutoverSubstrate (..))
import Prodbox.Lifecycle.Authority.Genesis
  ( authorityEpochValue
  )
import Prodbox.Lifecycle.Authority.ProjectionImport
  ( productionLegacyProjectionSource
  , productionProjectionImportCodecConfig
  , productionProjectionImportTarget
  )
import Prodbox.Lifecycle.Authority.RetainedMaterial
  ( RetainedMaterialTarget
  , SRetainedMaterialSchema (..)
  , retainedMaterialSchemaToken
  , retainedMaterialTargetText
  )
import Prodbox.Lifecycle.Authority.Submission
  ( OperationId
  , RequestDigest (RequestDigest)
  )
import Prodbox.Lifecycle.Authority.TlsRetention (RetentionVersion (..))
import Prodbox.Lifecycle.CheckpointAuthority
  ( AuthorityCoordinateError
  , LongLivedCheckpointAuthority
  , ModelBCasAdapter (modelBObserve)
  , ModelBCodec
  , ModelBObjectCoordinate
  , ModelBObservation (..)
  , StoreLifetime (ClusterRetained)
  , TargetClusterSecretSink
  , checkpointAuthorityClusterId
  , checkpointAuthorityObjectBucket
  , mkClusterRetainedCoordinate
  , mkCrossClusterDurableCoordinate
  , mkLongLivedCheckpointAuthority
  , targetSecretSinkIdentity
  )
import Prodbox.Lifecycle.CleanupRun
  ( CleanupRunIndexRepository (..)
  , CleanupRunRepository (..)
  , DescriptorBoundCleanupRunRepository (..)
  , cleanupRunIdText
  , cleanupRunIndexCodec
  , cleanupRunStoredCodec
  , modelBCleanupRunIndexRepository
  , modelBCleanupRunRepository
  , modelBDescriptorBoundCleanupRunRepository
  , replicatedCleanupRunIndexRepository
  , replicatedCleanupRunRepository
  , replicatedDescriptorBoundCleanupRunRepository
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminAuthority
  ( awsAdminAuthorityStateCodec
  , modelBAwsAdminAuthorityRepository
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( renderAwsAdminTargetIntentIssueCause
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecutionVault
  ( observeAwsAdminCompletedExecutionReceipt
  , observeCompletedAwsAdminCreationKey
  )
import Prodbox.Lifecycle.CredentialProvisioner.ExternalIngress
  ( externalMaterialIngressStateCodec
  , mkExternalMaterialTargetReceipt
  , signedExternalMaterialGeneration
  , signedExternalMaterialPermitId
  )
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial
  ( firstReconcileHardMaximum
  , operatorMaterialPermitIdText
  )
import Prodbox.Lifecycle.Decommission.AuthorityExport
  ( AuthorityManifestSigner (readAuthorityManifestPublicKey)
  , vaultAuthorityManifestSigner
  )
import Prodbox.Lifecycle.Decommission.Commit
  ( decommissionManifestCodec
  , modelBDecommissionCommitRepository
  )
import Prodbox.Lifecycle.Decommission.Graph
  ( productionDecommissionPlanNodes
  )
import Prodbox.Lifecycle.Decommission.Manifest
  ( DecommissionNode (..)
  , manifestPublicKeyDigest
  , mkDecommissionManifest
  )
import Prodbox.Lifecycle.Decommission.RetainedCustodyTombstone
  ( vaultRetainedCustodyBoundary
  )
import Prodbox.Lifecycle.Decommission.TargetInventory
  ( TargetDecommissionInventory (..)
  , targetDecommissionInventoryBoundary
  )
import Prodbox.Lifecycle.Decommission.TargetTombstone
  ( mkTargetGenerationTombstoneBinding
  , mkTargetGenerationTombstoneRegistry
  , vaultTargetGenerationTombstoneBoundary
  )
import Prodbox.Lifecycle.Lease
  ( AuthorityTime
  , authorityDurationFromMicros
  , authorityTimeFromMicros
  , authorityTimeMicros
  , defaultSesLeasePolicy
  , mkFencingToken
  )
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( mkProviderRevision
  , mkRegisteredProviderResources
  , productionRegisteredProviderResources
  )
import Prodbox.Lifecycle.PulumiCheckpoint
  ( canonicalPulumiCheckpointDigest
  , pulumiCheckpointDigestText
  , registeredPulumiCheckpointByName
  )
import Prodbox.Lifecycle.TargetCommitIntent
  ( credentialGenerationValue
  , mkCredentialGeneration
  , targetValueDigestText
  )
import Prodbox.Lifecycle.Teardown.Model
  ( CleanupSurfaceWitness (CascadeSurface)
  , RegisteredResourceKey (AwsEksKey)
  , ResourceKind (DnsRecordFamily, LocalSubstrate)
  )
import Prodbox.Lifecycle.Teardown.PerRunTerminalAuditPlan (maximumPerRunTerminalAuditQueries)
import Prodbox.Lifecycle.Teardown.Program
  ( cascadeProgramCheckpointOperationCount
  , cascadeProgramNodeCount
  )
import Prodbox.Lifecycle.Teardown.RecoveryPlaneComponentObserver.Internal
  ( productionRecoveryPlaneComponentObserverInternal
  )
import Prodbox.Lifecycle.Teardown.RecoveryPlaneInterpreter.Internal
  ( recoveryPlaneAuthorityReadBackInterpreterInternal
  )
import Prodbox.Lifecycle.Teardown.Registry
  ( cleanupTargetKey
  , cleanupTargetKind
  , cleanupTargetsForSurface
  )
import Prodbox.Minio.ObjectStoreNative
  ( ObjectStoreHttpStatusClass (..)
  , ObjectStoreS3ErrorCodeClass (..)
  , allObjectStoreHttpStatusClasses
  , allObjectStoreS3ErrorCodeClasses
  , objectStoreGetFailureS3ErrorCodeClass
  , objectStoreGetFailureStatusClass
  , renderObjectStoreHttpStatusClass
  , renderObjectStoreS3ErrorCodeClass
  )
import Prodbox.Pulumi.EncryptedBackend
  ( LegacyPulumiBackend (..)
  , PulumiStackRef (..)
  , canonicalizeLegacyPulumiCheckpoint
  , renderEncryptedBackendError
  )
import Prodbox.Runtime.Role (RuntimeRole (..), runtimeRoleName)
import Prodbox.Supervision (withSupervisedChild, withSupervisedChildren)
import Prodbox.Vault.Client
  ( VaultKubernetesLoginResult (..)
  , vaultKubernetesLoginWithLease
  )
import Prodbox.Vault.Session
  ( VaultSession
  , VaultSessionError (..)
  , VaultSessionOperationError (..)
  , sessionAddress
  )
import System.Directory (doesDirectoryExist)
import System.Environment (getEnvironment)
import System.Exit (ExitCode (..))
import System.Timeout (timeout)

import Prodbox.ControlPlane.RpcAdmissionBirth
  ( RpcBirthRecord
  , RpcBirthServingMode
  , rpcBirthMarkerCodec
  , rpcBirthPinnedRecordCodec
  , rpcBirthRecordCodec
  , rpcBirthServingModeRequiresRegistration
  )
import Prodbox.ControlPlane.RpcAdmissionBirthBackup (rpcBirthNativeBackupEnvelope)
import Prodbox.ControlPlane.RpcAdmissionBirthConfig
import Prodbox.ControlPlane.RpcAdmissionBirthEndpoint
  ( isRpcBirthObservationForRole
  , rpcBirthOwnBindingInterpreter
  , rpcBirthVerifiedHandler
  )
import Prodbox.ControlPlane.RpcAdmissionBirthExecution (rpcBirthReadInterpreter)
import Prodbox.ControlPlane.RpcAdmissionBirthNative
import Prodbox.ControlPlane.RpcAdmissionBirthRuntime

data ControlPlaneConfig = ControlPlaneConfig
  { schema_version :: !Natural
  , runtime_role :: !Text
  , vault_address :: !Text
  , vault_auth_path :: !Text
  , vault_role :: !Text
  , service_account_token_file :: !Text
  , cluster_id :: !Text
  , target_agent_identity :: !Text
  , role_store :: !ControlPlaneRoleStore
  , request_authentication :: !ControlPlaneAuthenticationWire
  , rpc_registration :: !RpcBirthConfig
  }
  deriving (Generic, Show)

instance Dhall.FromDhall ControlPlaneConfig

data PrimaryStoreWire = PrimaryStoreWire
  { primary_endpoint :: !Text
  , primary_bucket :: !Text
  }
  deriving (Generic, Show)

instance Dhall.FromDhall PrimaryStoreWire

data AuthorityBackupStoreWire = AuthorityBackupStoreWire
  { authority_backup_endpoint :: !Text
  , authority_backup_region :: !Text
  , authority_backup_bucket :: !Text
  , authority_backup_prefix :: !Text
  }
  deriving (Generic, Show)

instance Dhall.FromDhall AuthorityBackupStoreWire

data TlsRetentionStoreWire = TlsRetentionStoreWire
  { tls_retention_endpoint :: !Text
  , tls_retention_region :: !Text
  , tls_retention_bucket :: !Text
  , tls_retention_substrate :: !Text
  , tls_retention_scope_key :: !Text
  , tls_retention_prefix :: !Text
  }
  deriving (Generic, Show)

instance Dhall.FromDhall TlsRetentionStoreWire

-- | Closed schema-v8 store choice.  The constructor itself is validated against
-- the executable's selected role before Vault authentication or listener bind;
-- one role therefore cannot substitute another role's bucket/prefix record.
data ControlPlaneRoleStore
  = RoleStoreNone
  | RoleStoreProviderWorker
  | RoleStoreTargetSecretAgent
  | RoleStorePrimary !PrimaryStoreWire
  | RoleStoreAuthorityBackup !AuthorityBackupStoreWire
  | RoleStoreTlsRetention !TlsRetentionStoreWire
  deriving (Generic, Show)

instance Dhall.FromDhall ControlPlaneRoleStore where
  autoWith _ =
    Dhall.genericAutoWith
      Dhall.defaultInterpretOptions
        { Dhall.constructorModifier = stripRoleStorePrefix
        }

stripRoleStorePrefix :: Text -> Text
stripRoleStorePrefix value =
  maybe value id (Text.stripPrefix "RoleStore" value)

data ValidatedRoleStore
  = ValidatedPrimaryStore !InClusterAuthorityStoreConfig
  | ValidatedAuthorityBackupStore !AuthorityBackupStoreConfig
  | ValidatedTlsRetentionStore !TlsRetentionStoreConfig
  | ValidatedProviderWorkerStore !ProviderIamIdentity
  | ValidatedTargetSecretAgentStore
  | ValidatedNoStore
  deriving (Show)

data ControlPlaneConfigError
  = ControlPlaneConfigVersionUnsupported
  | ControlPlaneConfigRoleMismatch
  | ControlPlaneConfigTargetAgentIdentityInvalid
  | ControlPlaneConfigTargetAgentClusterMismatch
  | ControlPlaneConfigStoreRoleMismatch
  | ControlPlaneConfigAuthenticationInvalid !ControlPlaneAuthenticationConfigError
  | ControlPlaneConfigRpcBirthInvalid !RpcBirthConfigError
  | ControlPlaneConfigAuthorityStoreInvalid !InClusterAuthorityStoreConfigError
  | ControlPlaneConfigDedicatedStoreInvalid !DedicatedAdapterStoreError
  deriving (Eq, Show)

-- | Payload-free TLS Retention startup diagnosis.  The eager binding phase is
-- deliberately separate from request-time PUT/read-back diagnosis: a Ready
-- Adapter has already crossed this credential-loading boundary.
data TlsRetentionStartupCause
  = TlsRetentionStartupStoreCoordinateInvalid
  | TlsRetentionStartupStoreConfigInvalid
  | TlsRetentionStartupStoreCredentialRead
  | TlsRetentionStartupStoreAccessKeyMissing
  | TlsRetentionStartupStoreSecretKeyMissing
  | TlsRetentionStartupStoreRegionMissing
  | TlsRetentionStartupStoreOtherFieldMissing
  | TlsRetentionStartupStoreAccessKeyEmpty
  | TlsRetentionStartupStoreSecretKeyEmpty
  | TlsRetentionStartupStoreRegionEmpty
  | TlsRetentionStartupStoreOtherFieldEmpty
  deriving (Bounded, Enum, Eq, Show)

allTlsRetentionStartupCauses :: [TlsRetentionStartupCause]
allTlsRetentionStartupCauses = [minBound .. maxBound]

renderTlsRetentionStartupCause :: TlsRetentionStartupCause -> Text
renderTlsRetentionStartupCause cause = case cause of
  TlsRetentionStartupStoreCoordinateInvalid -> "store/coordinate-invalid"
  TlsRetentionStartupStoreConfigInvalid -> "store/config-invalid"
  TlsRetentionStartupStoreCredentialRead -> "store/credential-read"
  TlsRetentionStartupStoreAccessKeyMissing -> "store/field-missing/access-key"
  TlsRetentionStartupStoreSecretKeyMissing -> "store/field-missing/secret-key"
  TlsRetentionStartupStoreRegionMissing -> "store/field-missing/region"
  TlsRetentionStartupStoreOtherFieldMissing -> "store/field-missing/other"
  TlsRetentionStartupStoreAccessKeyEmpty -> "store/field-empty/access-key"
  TlsRetentionStartupStoreSecretKeyEmpty -> "store/field-empty/secret-key"
  TlsRetentionStartupStoreRegionEmpty -> "store/field-empty/region"
  TlsRetentionStartupStoreOtherFieldEmpty -> "store/field-empty/other"

tlsRetentionStartupCauseFromStoreError
  :: DedicatedAdapterStoreError
  -> TlsRetentionStartupCause
tlsRetentionStartupCauseFromStoreError storeError = case storeError of
  DedicatedAdapterCoordinateInvalid _ ->
    TlsRetentionStartupStoreCoordinateInvalid
  DedicatedAdapterConfigInvalid _ -> TlsRetentionStartupStoreConfigInvalid
  DedicatedAdapterVaultReadFailed _ _ -> TlsRetentionStartupStoreCredentialRead
  DedicatedAdapterVaultFieldMissing _ fieldName ->
    classifyField
      TlsRetentionStartupStoreAccessKeyMissing
      TlsRetentionStartupStoreSecretKeyMissing
      TlsRetentionStartupStoreRegionMissing
      TlsRetentionStartupStoreOtherFieldMissing
      fieldName
  DedicatedAdapterVaultFieldEmpty _ fieldName ->
    classifyField
      TlsRetentionStartupStoreAccessKeyEmpty
      TlsRetentionStartupStoreSecretKeyEmpty
      TlsRetentionStartupStoreRegionEmpty
      TlsRetentionStartupStoreOtherFieldEmpty
      fieldName
 where
  classifyField accessKey secretKey region other fieldName
    | fieldName == "access_key_id" = accessKey
    | fieldName == "secret_access_key" = secretKey
    | fieldName == "region" = region
    | otherwise = other

tlsRetentionStartupRefusalDisposition
  :: RuntimeRole
  -> TlsRetentionStartupCause
  -> (Maybe Text, ExitCode)
tlsRetentionStartupRefusalDisposition role cause =
  ( if role == TlsRetentionRuntime
      then Just (renderTlsRetentionStartupCause cause)
      else Nothing
  , ExitFailure 1
  )

-- | Payload-free startup refusal for the Target Secret Agent. The runtime's
-- mounted Dhall, projected JWTs, Vault replies, and handler-construction
-- errors may carry operator or secret-adjacent values, so none of those error
-- payloads crosses this protected diagnostic boundary.
data TargetSecretAgentStartupCause
  = TargetSecretAgentStartupConfigDecode
  | TargetSecretAgentStartupConfigValidation
  | TargetSecretAgentStartupVaultConfiguration
  | TargetSecretAgentStartupIdentityValidation
  | TargetSecretAgentStartupAuthenticationTopology
  | TargetSecretAgentStartupAuthenticationTrustResolution
  | TargetSecretAgentStartupAuthenticationSessionAcquireForbidden
  | TargetSecretAgentStartupAuthenticationSessionAcquireSealed
  | TargetSecretAgentStartupAuthenticationSessionAcquireUnavailable
  | TargetSecretAgentStartupAuthenticationSessionReloginForbidden
  | TargetSecretAgentStartupAuthenticationSessionReloginSealed
  | TargetSecretAgentStartupAuthenticationSessionReloginUnavailable
  | TargetSecretAgentStartupAuthenticationTrustReadForbidden
  | TargetSecretAgentStartupAuthenticationTrustReadMissing
  | TargetSecretAgentStartupAuthenticationTrustReadStatus
  | TargetSecretAgentStartupAuthenticationTrustReadConnection
  | TargetSecretAgentStartupAuthenticationTrustReadTimeout
  | TargetSecretAgentStartupAuthenticationTrustReadDecode
  | TargetSecretAgentStartupAuthenticationTrustIdentityMismatch
  | TargetSecretAgentStartupAuthenticationTrustConstruction
  | TargetSecretAgentStartupAuthenticationSignerResolution
  | TargetSecretAgentStartupHandlerBoundaries
  | TargetSecretAgentStartupHandlerTargetSink
  | TargetSecretAgentStartupHandlerTrustedSink
  | TargetSecretAgentStartupHandlerTombstoneBoundary
  | TargetSecretAgentStartupHandlerTombstoneBinding
  | TargetSecretAgentStartupHandlerTombstoneRegistry
  | TargetSecretAgentStartupHandlerRetainedCustody
  | TargetSecretAgentStartupHandlerOneShotBoundary
  | TargetSecretAgentStartupHandlerAuthorityManifest
  deriving (Bounded, Enum, Eq, Show)

allTargetSecretAgentStartupCauses :: [TargetSecretAgentStartupCause]
allTargetSecretAgentStartupCauses = [minBound .. maxBound]

renderTargetSecretAgentStartupCause :: TargetSecretAgentStartupCause -> Text
renderTargetSecretAgentStartupCause cause = case cause of
  TargetSecretAgentStartupConfigDecode -> "config/decode"
  TargetSecretAgentStartupConfigValidation -> "config/validation"
  TargetSecretAgentStartupVaultConfiguration -> "vault/configuration"
  TargetSecretAgentStartupIdentityValidation -> "target-agent-identity/validation"
  TargetSecretAgentStartupAuthenticationTopology -> "authentication/topology"
  TargetSecretAgentStartupAuthenticationTrustResolution -> "authentication/trust-resolution"
  TargetSecretAgentStartupAuthenticationSessionAcquireForbidden ->
    "authentication/session-acquire/forbidden"
  TargetSecretAgentStartupAuthenticationSessionAcquireSealed ->
    "authentication/session-acquire/sealed"
  TargetSecretAgentStartupAuthenticationSessionAcquireUnavailable ->
    "authentication/session-acquire/unavailable"
  TargetSecretAgentStartupAuthenticationSessionReloginForbidden ->
    "authentication/session-relogin/forbidden"
  TargetSecretAgentStartupAuthenticationSessionReloginSealed ->
    "authentication/session-relogin/sealed"
  TargetSecretAgentStartupAuthenticationSessionReloginUnavailable ->
    "authentication/session-relogin/unavailable"
  TargetSecretAgentStartupAuthenticationTrustReadForbidden ->
    "authentication/trust-read/status-403"
  TargetSecretAgentStartupAuthenticationTrustReadMissing ->
    "authentication/trust-read/status-404"
  TargetSecretAgentStartupAuthenticationTrustReadStatus ->
    "authentication/trust-read/status-other"
  TargetSecretAgentStartupAuthenticationTrustReadConnection ->
    "authentication/trust-read/connection"
  TargetSecretAgentStartupAuthenticationTrustReadTimeout ->
    "authentication/trust-read/timeout"
  TargetSecretAgentStartupAuthenticationTrustReadDecode ->
    "authentication/trust-read/decode"
  TargetSecretAgentStartupAuthenticationTrustIdentityMismatch ->
    "authentication/trust-read/identity-mismatch"
  TargetSecretAgentStartupAuthenticationTrustConstruction ->
    "authentication/trust-registry/construction"
  TargetSecretAgentStartupAuthenticationSignerResolution -> "authentication/signer-resolution"
  TargetSecretAgentStartupHandlerBoundaries -> "handler/boundaries"
  TargetSecretAgentStartupHandlerTargetSink -> "handler/boundaries/target-sink"
  TargetSecretAgentStartupHandlerTrustedSink -> "handler/boundaries/trusted-sink"
  TargetSecretAgentStartupHandlerTombstoneBoundary -> "handler/boundaries/tombstone-boundary"
  TargetSecretAgentStartupHandlerTombstoneBinding -> "handler/boundaries/tombstone-binding"
  TargetSecretAgentStartupHandlerTombstoneRegistry -> "handler/boundaries/tombstone-registry"
  TargetSecretAgentStartupHandlerRetainedCustody -> "handler/boundaries/retained-custody"
  TargetSecretAgentStartupHandlerOneShotBoundary -> "handler/one-shot-boundary"
  TargetSecretAgentStartupHandlerAuthorityManifest -> "handler/authority-manifest"

-- | Pure seam proving that diagnostics are role-local while refusal remains
-- exit 1 for every role. Production performs the optional log effect below.
targetSecretAgentStartupRefusalDisposition
  :: RuntimeRole
  -> TargetSecretAgentStartupCause
  -> (Maybe Text, ExitCode)
targetSecretAgentStartupRefusalDisposition role cause =
  ( if role == TargetSecretAgentRuntime
      then Just (renderTargetSecretAgentStartupCause cause)
      else Nothing
  , ExitFailure 1
  )

-- | Payload-free startup refusal for the retained Lifecycle Authority.  The
-- constructors close over boundary and typed failure class only; Vault paths,
-- fields, HTTP details, decoded configuration, and interpreter text are never
-- retained by the diagnostic.
data LifecycleAuthorityStartupCause
  = LifecycleAuthorityStartupConfigDecode
  | LifecycleAuthorityStartupConfigValidation
  | LifecycleAuthorityStartupVaultConfiguration
  | LifecycleAuthorityStartupTargetAgentIdentityValidation
  | LifecycleAuthorityStartupAuthenticationTopology
  | LifecycleAuthorityStartupAuthenticationTrustResolution
  | LifecycleAuthorityStartupAuthenticationSessionAcquireForbidden
  | LifecycleAuthorityStartupAuthenticationSessionAcquireSealed
  | LifecycleAuthorityStartupAuthenticationSessionAcquireUnavailable
  | LifecycleAuthorityStartupAuthenticationSessionReloginForbidden
  | LifecycleAuthorityStartupAuthenticationSessionReloginSealed
  | LifecycleAuthorityStartupAuthenticationSessionReloginUnavailable
  | LifecycleAuthorityStartupAuthenticationTrustReadForbidden
  | LifecycleAuthorityStartupAuthenticationTrustReadMissing
  | LifecycleAuthorityStartupAuthenticationTrustReadStatus
  | LifecycleAuthorityStartupAuthenticationTrustReadConnection
  | LifecycleAuthorityStartupAuthenticationTrustReadTimeout
  | LifecycleAuthorityStartupAuthenticationTrustReadDecode
  | LifecycleAuthorityStartupAuthenticationTrustIdentityMismatch
  | LifecycleAuthorityStartupAuthenticationTrustConstruction
  | LifecycleAuthorityStartupAuthenticationSignerResolution
  | LifecycleAuthorityStartupPrimaryStoreCredentialRead
  | LifecycleAuthorityStartupPrimaryStoreHmacRead
  | LifecycleAuthorityStartupPrimaryStoreOtherRead
  | LifecycleAuthorityStartupPrimaryStoreAccessKeyMissing
  | LifecycleAuthorityStartupPrimaryStoreSecretKeyMissing
  | LifecycleAuthorityStartupPrimaryStoreHmacKeyMissing
  | LifecycleAuthorityStartupPrimaryStoreOtherFieldMissing
  | LifecycleAuthorityStartupPrimaryStoreAccessKeyEmpty
  | LifecycleAuthorityStartupPrimaryStoreSecretKeyEmpty
  | LifecycleAuthorityStartupPrimaryStoreHmacKeyEmpty
  | LifecycleAuthorityStartupPrimaryStoreOtherFieldEmpty
  | LifecycleAuthorityStartupCoordinateConstruction
  | LifecycleAuthorityStartupInterpreterConstruction !LifecycleAuthorityInterpreterCause
  | LifecycleAuthorityStartupOther
  deriving (Eq, Show)

data LifecycleAuthorityInterpreterCause
  = LifecycleAuthorityInterpreterRegisteredClients
  | LifecycleAuthorityInterpreterInitialAdmission !LifecycleAuthorityInitialAdmissionCause
  | LifecycleAuthorityInterpreterAuthorityScope
  | LifecycleAuthorityInterpreterRpcBirth
  | LifecycleAuthorityInterpreterRpcSigner
  | LifecycleAuthorityInterpreterTransportBounds
  | LifecycleAuthorityInterpreterAuthenticationLifetime
  | LifecycleAuthorityInterpreterReplayClockSkew
  | LifecycleAuthorityInterpreterReplayLimits
  | LifecycleAuthorityInterpreterReplayCasAttempts
  | LifecycleAuthorityInterpreterBackupEndpoint
  | LifecycleAuthorityInterpreterBackupClient
  | LifecycleAuthorityInterpreterTargetEndpoint
  | LifecycleAuthorityInterpreterTargetClient
  | LifecycleAuthorityInterpreterTlsRetentionEndpoint
  | LifecycleAuthorityInterpreterTlsRetentionClient
  | LifecycleAuthorityInterpreterLocalAuthorityEndpoint
  | LifecycleAuthorityInterpreterLocalAuthorityClient
  | LifecycleAuthorityInterpreterProviderEndpoint
  | LifecycleAuthorityInterpreterProviderClient
  | LifecycleAuthorityInterpreterRecoveryPlaneObserver
  | LifecycleAuthorityInterpreterAdmissionRead
  | LifecycleAuthorityInterpreterManifestSignerRead
  | LifecycleAuthorityInterpreterTargetWorkerImage
  | LifecycleAuthorityInterpreterAuthenticatedRuntimeInstall
  deriving (Eq, Show)

data LifecycleAuthorityInitialAdmissionCause
  = LifecycleAuthorityInitialAdmissionRegistrationCoordinate
  | LifecycleAuthorityInitialAdmissionRegistrationCorrupt
  | LifecycleAuthorityInitialAdmissionRegistrationEndpointUnready
  | LifecycleAuthorityInitialAdmissionRegistrationUnobservable
      !LifecycleAuthorityRegistrationUnobservableCause
  | LifecycleAuthorityInitialAdmissionCleanInstall
  | LifecycleAuthorityInitialAdmissionMigration
  deriving (Eq, Show)

data LifecycleAuthorityRegistrationUnobservableCause
  = LifecycleAuthorityRegistrationCoordinateAuthority
  | LifecycleAuthorityRegistrationStoreEndpoint
  | LifecycleAuthorityRegistrationStoreRequest
  | LifecycleAuthorityRegistrationStoreHttp !LifecycleAuthorityRegistrationStoreHttpCause
  | LifecycleAuthorityRegistrationStoreVersion
  | LifecycleAuthorityRegistrationEnvelopeOpen
  | LifecycleAuthorityRegistrationModelBVersion
  | LifecycleAuthorityRegistrationOther
  deriving (Eq, Show)

data LifecycleAuthorityRegistrationStoreHttpCause
  = LifecycleAuthorityRegistrationStoreHttpAuthentication
  | LifecycleAuthorityRegistrationStoreHttpAuthorization !ObjectStoreS3ErrorCodeClass
  | LifecycleAuthorityRegistrationStoreHttpOtherClient
  | LifecycleAuthorityRegistrationStoreHttpServer
  | LifecycleAuthorityRegistrationStoreHttpUnexpectedNonError
  | LifecycleAuthorityRegistrationStoreHttpUnknown
  deriving (Eq, Show)

allLifecycleAuthorityRegistrationStoreHttpCauses
  :: [LifecycleAuthorityRegistrationStoreHttpCause]
allLifecycleAuthorityRegistrationStoreHttpCauses =
  [LifecycleAuthorityRegistrationStoreHttpAuthentication]
    <> map
      LifecycleAuthorityRegistrationStoreHttpAuthorization
      allObjectStoreS3ErrorCodeClasses
    <> [ LifecycleAuthorityRegistrationStoreHttpOtherClient
       , LifecycleAuthorityRegistrationStoreHttpServer
       , LifecycleAuthorityRegistrationStoreHttpUnexpectedNonError
       , LifecycleAuthorityRegistrationStoreHttpUnknown
       ]

renderLifecycleAuthorityRegistrationStoreHttpCause
  :: LifecycleAuthorityRegistrationStoreHttpCause -> Text
renderLifecycleAuthorityRegistrationStoreHttpCause cause = case cause of
  LifecycleAuthorityRegistrationStoreHttpAuthentication -> "authentication"
  LifecycleAuthorityRegistrationStoreHttpAuthorization codeClass ->
    "authorization/" <> renderObjectStoreS3ErrorCodeClass codeClass
  LifecycleAuthorityRegistrationStoreHttpOtherClient -> "client-other"
  LifecycleAuthorityRegistrationStoreHttpServer -> "server"
  LifecycleAuthorityRegistrationStoreHttpUnexpectedNonError -> "unexpected-non-error"
  LifecycleAuthorityRegistrationStoreHttpUnknown -> "unknown"

allLifecycleAuthorityRegistrationUnobservableCauses
  :: [LifecycleAuthorityRegistrationUnobservableCause]
allLifecycleAuthorityRegistrationUnobservableCauses =
  [ LifecycleAuthorityRegistrationCoordinateAuthority
  , LifecycleAuthorityRegistrationStoreEndpoint
  , LifecycleAuthorityRegistrationStoreRequest
  ]
    <> map
      LifecycleAuthorityRegistrationStoreHttp
      allLifecycleAuthorityRegistrationStoreHttpCauses
    <> [ LifecycleAuthorityRegistrationStoreVersion
       , LifecycleAuthorityRegistrationEnvelopeOpen
       , LifecycleAuthorityRegistrationModelBVersion
       , LifecycleAuthorityRegistrationOther
       ]

renderLifecycleAuthorityRegistrationUnobservableCause
  :: LifecycleAuthorityRegistrationUnobservableCause -> Text
renderLifecycleAuthorityRegistrationUnobservableCause cause = case cause of
  LifecycleAuthorityRegistrationCoordinateAuthority -> "coordinate-authority"
  LifecycleAuthorityRegistrationStoreEndpoint -> "store-endpoint"
  LifecycleAuthorityRegistrationStoreRequest -> "store-request"
  LifecycleAuthorityRegistrationStoreHttp httpCause ->
    "store-http/" <> renderLifecycleAuthorityRegistrationStoreHttpCause httpCause
  LifecycleAuthorityRegistrationStoreVersion -> "store-version"
  LifecycleAuthorityRegistrationEnvelopeOpen -> "envelope-open"
  LifecycleAuthorityRegistrationModelBVersion -> "model-b-version"
  LifecycleAuthorityRegistrationOther -> "other"

allLifecycleAuthorityInitialAdmissionCauses :: [LifecycleAuthorityInitialAdmissionCause]
allLifecycleAuthorityInitialAdmissionCauses =
  [ LifecycleAuthorityInitialAdmissionRegistrationCoordinate
  , LifecycleAuthorityInitialAdmissionRegistrationCorrupt
  , LifecycleAuthorityInitialAdmissionRegistrationEndpointUnready
  ]
    <> map
      LifecycleAuthorityInitialAdmissionRegistrationUnobservable
      allLifecycleAuthorityRegistrationUnobservableCauses
    <> [ LifecycleAuthorityInitialAdmissionCleanInstall
       , LifecycleAuthorityInitialAdmissionMigration
       ]

renderLifecycleAuthorityInitialAdmissionCause :: LifecycleAuthorityInitialAdmissionCause -> Text
renderLifecycleAuthorityInitialAdmissionCause cause = case cause of
  LifecycleAuthorityInitialAdmissionRegistrationCoordinate -> "registration-coordinate"
  LifecycleAuthorityInitialAdmissionRegistrationCorrupt -> "registration-corrupt"
  LifecycleAuthorityInitialAdmissionRegistrationEndpointUnready -> "registration-endpoint-unready"
  LifecycleAuthorityInitialAdmissionRegistrationUnobservable unobservableCause ->
    "registration-unobservable/"
      <> renderLifecycleAuthorityRegistrationUnobservableCause unobservableCause
  LifecycleAuthorityInitialAdmissionCleanInstall -> "clean-install"
  LifecycleAuthorityInitialAdmissionMigration -> "migration"

allLifecycleAuthorityInterpreterCauses :: [LifecycleAuthorityInterpreterCause]
allLifecycleAuthorityInterpreterCauses =
  [LifecycleAuthorityInterpreterRegisteredClients]
    <> map LifecycleAuthorityInterpreterInitialAdmission allLifecycleAuthorityInitialAdmissionCauses
    <> [ LifecycleAuthorityInterpreterAuthorityScope
       , LifecycleAuthorityInterpreterRpcBirth
       , LifecycleAuthorityInterpreterRpcSigner
       , LifecycleAuthorityInterpreterTransportBounds
       , LifecycleAuthorityInterpreterAuthenticationLifetime
       , LifecycleAuthorityInterpreterReplayClockSkew
       , LifecycleAuthorityInterpreterReplayLimits
       , LifecycleAuthorityInterpreterReplayCasAttempts
       , LifecycleAuthorityInterpreterBackupEndpoint
       , LifecycleAuthorityInterpreterBackupClient
       , LifecycleAuthorityInterpreterTargetEndpoint
       , LifecycleAuthorityInterpreterTargetClient
       , LifecycleAuthorityInterpreterTlsRetentionEndpoint
       , LifecycleAuthorityInterpreterTlsRetentionClient
       , LifecycleAuthorityInterpreterLocalAuthorityEndpoint
       , LifecycleAuthorityInterpreterLocalAuthorityClient
       , LifecycleAuthorityInterpreterProviderEndpoint
       , LifecycleAuthorityInterpreterProviderClient
       , LifecycleAuthorityInterpreterRecoveryPlaneObserver
       , LifecycleAuthorityInterpreterAdmissionRead
       , LifecycleAuthorityInterpreterManifestSignerRead
       , LifecycleAuthorityInterpreterTargetWorkerImage
       , LifecycleAuthorityInterpreterAuthenticatedRuntimeInstall
       ]

renderLifecycleAuthorityInterpreterCause :: LifecycleAuthorityInterpreterCause -> Text
renderLifecycleAuthorityInterpreterCause cause = case cause of
  LifecycleAuthorityInterpreterRegisteredClients -> "registered-clients"
  LifecycleAuthorityInterpreterInitialAdmission initialAdmissionCause ->
    "initial-admission/" <> renderLifecycleAuthorityInitialAdmissionCause initialAdmissionCause
  LifecycleAuthorityInterpreterAuthorityScope -> "authority-scope"
  LifecycleAuthorityInterpreterRpcBirth -> "rpc-birth/configuration"
  LifecycleAuthorityInterpreterRpcSigner -> "rpc-birth/signer"
  LifecycleAuthorityInterpreterTransportBounds -> "transport-bounds"
  LifecycleAuthorityInterpreterAuthenticationLifetime -> "authentication-lifetime"
  LifecycleAuthorityInterpreterReplayClockSkew -> "replay-clock-skew"
  LifecycleAuthorityInterpreterReplayLimits -> "replay-limits"
  LifecycleAuthorityInterpreterReplayCasAttempts -> "replay-cas-attempts"
  LifecycleAuthorityInterpreterBackupEndpoint -> "backup/endpoint"
  LifecycleAuthorityInterpreterBackupClient -> "backup/client"
  LifecycleAuthorityInterpreterTargetEndpoint -> "target-agent/endpoint"
  LifecycleAuthorityInterpreterTargetClient -> "target-agent/client"
  LifecycleAuthorityInterpreterTlsRetentionEndpoint -> "tls-retention/endpoint"
  LifecycleAuthorityInterpreterTlsRetentionClient -> "tls-retention/client"
  LifecycleAuthorityInterpreterLocalAuthorityEndpoint -> "local-authority/endpoint"
  LifecycleAuthorityInterpreterLocalAuthorityClient -> "local-authority/client"
  LifecycleAuthorityInterpreterProviderEndpoint -> "provider/endpoint"
  LifecycleAuthorityInterpreterProviderClient -> "provider/client"
  LifecycleAuthorityInterpreterRecoveryPlaneObserver -> "recovery-plane/observer"
  LifecycleAuthorityInterpreterAdmissionRead -> "admission/read"
  LifecycleAuthorityInterpreterManifestSignerRead -> "manifest-signer/read"
  LifecycleAuthorityInterpreterTargetWorkerImage -> "target-worker/image"
  LifecycleAuthorityInterpreterAuthenticatedRuntimeInstall -> "authenticated-runtime/install"

allLifecycleAuthorityStartupCauses :: [LifecycleAuthorityStartupCause]
allLifecycleAuthorityStartupCauses =
  [ LifecycleAuthorityStartupConfigDecode
  , LifecycleAuthorityStartupConfigValidation
  , LifecycleAuthorityStartupVaultConfiguration
  , LifecycleAuthorityStartupTargetAgentIdentityValidation
  , LifecycleAuthorityStartupAuthenticationTopology
  , LifecycleAuthorityStartupAuthenticationTrustResolution
  , LifecycleAuthorityStartupAuthenticationSessionAcquireForbidden
  , LifecycleAuthorityStartupAuthenticationSessionAcquireSealed
  , LifecycleAuthorityStartupAuthenticationSessionAcquireUnavailable
  , LifecycleAuthorityStartupAuthenticationSessionReloginForbidden
  , LifecycleAuthorityStartupAuthenticationSessionReloginSealed
  , LifecycleAuthorityStartupAuthenticationSessionReloginUnavailable
  , LifecycleAuthorityStartupAuthenticationTrustReadForbidden
  , LifecycleAuthorityStartupAuthenticationTrustReadMissing
  , LifecycleAuthorityStartupAuthenticationTrustReadStatus
  , LifecycleAuthorityStartupAuthenticationTrustReadConnection
  , LifecycleAuthorityStartupAuthenticationTrustReadTimeout
  , LifecycleAuthorityStartupAuthenticationTrustReadDecode
  , LifecycleAuthorityStartupAuthenticationTrustIdentityMismatch
  , LifecycleAuthorityStartupAuthenticationTrustConstruction
  , LifecycleAuthorityStartupAuthenticationSignerResolution
  , LifecycleAuthorityStartupPrimaryStoreCredentialRead
  , LifecycleAuthorityStartupPrimaryStoreHmacRead
  , LifecycleAuthorityStartupPrimaryStoreOtherRead
  , LifecycleAuthorityStartupPrimaryStoreAccessKeyMissing
  , LifecycleAuthorityStartupPrimaryStoreSecretKeyMissing
  , LifecycleAuthorityStartupPrimaryStoreHmacKeyMissing
  , LifecycleAuthorityStartupPrimaryStoreOtherFieldMissing
  , LifecycleAuthorityStartupPrimaryStoreAccessKeyEmpty
  , LifecycleAuthorityStartupPrimaryStoreSecretKeyEmpty
  , LifecycleAuthorityStartupPrimaryStoreHmacKeyEmpty
  , LifecycleAuthorityStartupPrimaryStoreOtherFieldEmpty
  , LifecycleAuthorityStartupCoordinateConstruction
  ]
    ++ map
      LifecycleAuthorityStartupInterpreterConstruction
      allLifecycleAuthorityInterpreterCauses
    ++ [LifecycleAuthorityStartupOther]

renderLifecycleAuthorityStartupCause :: LifecycleAuthorityStartupCause -> Text
renderLifecycleAuthorityStartupCause cause = case cause of
  LifecycleAuthorityStartupConfigDecode -> "config/decode"
  LifecycleAuthorityStartupConfigValidation -> "config/validation"
  LifecycleAuthorityStartupVaultConfiguration -> "vault/configuration"
  LifecycleAuthorityStartupTargetAgentIdentityValidation ->
    "target-agent-identity/validation"
  LifecycleAuthorityStartupAuthenticationTopology -> "authentication/topology"
  LifecycleAuthorityStartupAuthenticationTrustResolution ->
    "authentication/trust-resolution"
  LifecycleAuthorityStartupAuthenticationSessionAcquireForbidden ->
    "authentication/session-acquire/forbidden"
  LifecycleAuthorityStartupAuthenticationSessionAcquireSealed ->
    "authentication/session-acquire/sealed"
  LifecycleAuthorityStartupAuthenticationSessionAcquireUnavailable ->
    "authentication/session-acquire/unavailable"
  LifecycleAuthorityStartupAuthenticationSessionReloginForbidden ->
    "authentication/session-relogin/forbidden"
  LifecycleAuthorityStartupAuthenticationSessionReloginSealed ->
    "authentication/session-relogin/sealed"
  LifecycleAuthorityStartupAuthenticationSessionReloginUnavailable ->
    "authentication/session-relogin/unavailable"
  LifecycleAuthorityStartupAuthenticationTrustReadForbidden ->
    "authentication/trust-read/status-403"
  LifecycleAuthorityStartupAuthenticationTrustReadMissing ->
    "authentication/trust-read/status-404"
  LifecycleAuthorityStartupAuthenticationTrustReadStatus ->
    "authentication/trust-read/status-other"
  LifecycleAuthorityStartupAuthenticationTrustReadConnection ->
    "authentication/trust-read/connection"
  LifecycleAuthorityStartupAuthenticationTrustReadTimeout ->
    "authentication/trust-read/timeout"
  LifecycleAuthorityStartupAuthenticationTrustReadDecode ->
    "authentication/trust-read/decode"
  LifecycleAuthorityStartupAuthenticationTrustIdentityMismatch ->
    "authentication/trust-read/identity-mismatch"
  LifecycleAuthorityStartupAuthenticationTrustConstruction ->
    "authentication/trust-registry/construction"
  LifecycleAuthorityStartupAuthenticationSignerResolution ->
    "authentication/signer-resolution"
  LifecycleAuthorityStartupPrimaryStoreCredentialRead ->
    "primary-store/vault-read/credentials"
  LifecycleAuthorityStartupPrimaryStoreHmacRead ->
    "primary-store/vault-read/hmac"
  LifecycleAuthorityStartupPrimaryStoreOtherRead ->
    "primary-store/vault-read/other"
  LifecycleAuthorityStartupPrimaryStoreAccessKeyMissing ->
    "primary-store/field-missing/minio-access-key"
  LifecycleAuthorityStartupPrimaryStoreSecretKeyMissing ->
    "primary-store/field-missing/minio-secret-key"
  LifecycleAuthorityStartupPrimaryStoreHmacKeyMissing ->
    "primary-store/field-missing/hmac-key"
  LifecycleAuthorityStartupPrimaryStoreOtherFieldMissing ->
    "primary-store/field-missing/other"
  LifecycleAuthorityStartupPrimaryStoreAccessKeyEmpty ->
    "primary-store/field-empty/minio-access-key"
  LifecycleAuthorityStartupPrimaryStoreSecretKeyEmpty ->
    "primary-store/field-empty/minio-secret-key"
  LifecycleAuthorityStartupPrimaryStoreHmacKeyEmpty ->
    "primary-store/field-empty/hmac-key"
  LifecycleAuthorityStartupPrimaryStoreOtherFieldEmpty ->
    "primary-store/field-empty/other"
  LifecycleAuthorityStartupCoordinateConstruction -> "coordinates/construction"
  LifecycleAuthorityStartupInterpreterConstruction interpreterCause ->
    "interpreter/" <> renderLifecycleAuthorityInterpreterCause interpreterCause
  LifecycleAuthorityStartupOther -> "other"

lifecycleAuthorityStartupRefusalDisposition
  :: RuntimeRole
  -> LifecycleAuthorityStartupCause
  -> (Maybe Text, ExitCode)
lifecycleAuthorityStartupRefusalDisposition role cause =
  ( if role == LifecycleAuthorityRuntime
      then Just (renderLifecycleAuthorityStartupCause cause)
      else Nothing
  , ExitFailure 1
  )

lifecycleAuthorityStartupCauseFromStoreError
  :: InClusterAuthorityStoreError
  -> LifecycleAuthorityStartupCause
lifecycleAuthorityStartupCauseFromStoreError storeError = case storeError of
  InClusterAuthorityVaultReadFailed path _
    | path == "minio/lifecycle-authority" ->
        LifecycleAuthorityStartupPrimaryStoreCredentialRead
    | path == "object-store/hmac" -> LifecycleAuthorityStartupPrimaryStoreHmacRead
    | otherwise -> LifecycleAuthorityStartupPrimaryStoreOtherRead
  InClusterAuthorityVaultFieldMissing path fieldName ->
    classifyStoreField
      LifecycleAuthorityStartupPrimaryStoreAccessKeyMissing
      LifecycleAuthorityStartupPrimaryStoreSecretKeyMissing
      LifecycleAuthorityStartupPrimaryStoreHmacKeyMissing
      LifecycleAuthorityStartupPrimaryStoreOtherFieldMissing
      path
      fieldName
  InClusterAuthorityVaultFieldEmpty path fieldName ->
    classifyStoreField
      LifecycleAuthorityStartupPrimaryStoreAccessKeyEmpty
      LifecycleAuthorityStartupPrimaryStoreSecretKeyEmpty
      LifecycleAuthorityStartupPrimaryStoreHmacKeyEmpty
      LifecycleAuthorityStartupPrimaryStoreOtherFieldEmpty
      path
      fieldName
 where
  classifyStoreField accessKey secretKey hmacKey other path fieldName
    | path == "minio/lifecycle-authority" && fieldName == "minio_access_key" = accessKey
    | path == "minio/lifecycle-authority" && fieldName == "minio_secret_key" = secretKey
    | path == "object-store/hmac" && fieldName == "key" = hmacKey
    | otherwise = other

lifecycleAuthorityStartupCauseFromShared
  :: TargetSecretAgentStartupCause
  -> LifecycleAuthorityStartupCause
lifecycleAuthorityStartupCauseFromShared cause = case cause of
  TargetSecretAgentStartupConfigDecode -> LifecycleAuthorityStartupConfigDecode
  TargetSecretAgentStartupConfigValidation -> LifecycleAuthorityStartupConfigValidation
  TargetSecretAgentStartupVaultConfiguration -> LifecycleAuthorityStartupVaultConfiguration
  TargetSecretAgentStartupIdentityValidation ->
    LifecycleAuthorityStartupTargetAgentIdentityValidation
  TargetSecretAgentStartupAuthenticationTopology ->
    LifecycleAuthorityStartupAuthenticationTopology
  TargetSecretAgentStartupAuthenticationTrustResolution ->
    LifecycleAuthorityStartupAuthenticationTrustResolution
  TargetSecretAgentStartupAuthenticationSessionAcquireForbidden ->
    LifecycleAuthorityStartupAuthenticationSessionAcquireForbidden
  TargetSecretAgentStartupAuthenticationSessionAcquireSealed ->
    LifecycleAuthorityStartupAuthenticationSessionAcquireSealed
  TargetSecretAgentStartupAuthenticationSessionAcquireUnavailable ->
    LifecycleAuthorityStartupAuthenticationSessionAcquireUnavailable
  TargetSecretAgentStartupAuthenticationSessionReloginForbidden ->
    LifecycleAuthorityStartupAuthenticationSessionReloginForbidden
  TargetSecretAgentStartupAuthenticationSessionReloginSealed ->
    LifecycleAuthorityStartupAuthenticationSessionReloginSealed
  TargetSecretAgentStartupAuthenticationSessionReloginUnavailable ->
    LifecycleAuthorityStartupAuthenticationSessionReloginUnavailable
  TargetSecretAgentStartupAuthenticationTrustReadForbidden ->
    LifecycleAuthorityStartupAuthenticationTrustReadForbidden
  TargetSecretAgentStartupAuthenticationTrustReadMissing ->
    LifecycleAuthorityStartupAuthenticationTrustReadMissing
  TargetSecretAgentStartupAuthenticationTrustReadStatus ->
    LifecycleAuthorityStartupAuthenticationTrustReadStatus
  TargetSecretAgentStartupAuthenticationTrustReadConnection ->
    LifecycleAuthorityStartupAuthenticationTrustReadConnection
  TargetSecretAgentStartupAuthenticationTrustReadTimeout ->
    LifecycleAuthorityStartupAuthenticationTrustReadTimeout
  TargetSecretAgentStartupAuthenticationTrustReadDecode ->
    LifecycleAuthorityStartupAuthenticationTrustReadDecode
  TargetSecretAgentStartupAuthenticationTrustIdentityMismatch ->
    LifecycleAuthorityStartupAuthenticationTrustIdentityMismatch
  TargetSecretAgentStartupAuthenticationTrustConstruction ->
    LifecycleAuthorityStartupAuthenticationTrustConstruction
  TargetSecretAgentStartupAuthenticationSignerResolution ->
    LifecycleAuthorityStartupAuthenticationSignerResolution
  _ -> LifecycleAuthorityStartupOther

-- | The tombstone registry must use the exact identity fixed by its compiled
-- sink. The deployment cluster ID is an independent authority coordinate and
-- cannot be substituted for this manifest reference.
targetSecretAgentTombstoneReference :: TargetClusterSecretSink -> Text
targetSecretAgentTombstoneReference = targetSecretSinkIdentity

-- | Closed diagnostic projection for the Target Agent's composed readiness
-- facts. Dependency detail text is deliberately discarded before rendering.
data TargetSecretAgentReadinessCause
  = TargetSecretAgentReadinessStarting
  | TargetSecretAgentReadinessStale
  | TargetSecretAgentReadinessTargetMaterialUnavailable
      !TargetSecretId
      !TargetMaterialReadinessStage
  | TargetSecretAgentReadinessAuthorityClockUnavailable
  | TargetSecretAgentReadinessProjectedTokenUnavailable
  | TargetSecretAgentReadinessRetainedEpochUnavailable
  | TargetSecretAgentReadinessReplayProjectionUnavailable
  | TargetSecretAgentReadinessOtherUnavailable
  | TargetSecretAgentReadinessTargetMaterialIdentityRejected
      !TargetSecretId
      !TargetMaterialReadinessStage
  | TargetSecretAgentReadinessAuthorityClockIdentityRejected
  | TargetSecretAgentReadinessProjectedTokenIdentityRejected
  | TargetSecretAgentReadinessRetainedEpochIdentityRejected
  | TargetSecretAgentReadinessReplayProjectionIdentityRejected
  | TargetSecretAgentReadinessOtherIdentityRejected
  deriving (Eq, Show)

allTargetSecretAgentReadinessCauses :: [TargetSecretAgentReadinessCause]
allTargetSecretAgentReadinessCauses =
  [ TargetSecretAgentReadinessStarting
  , TargetSecretAgentReadinessStale
  ]
    <> [ TargetSecretAgentReadinessTargetMaterialUnavailable target stage
       | target <- allTargetMaterialIds
       , stage <- allTargetMaterialReadinessStages
       ]
    <> [ TargetSecretAgentReadinessAuthorityClockUnavailable
       , TargetSecretAgentReadinessProjectedTokenUnavailable
       , TargetSecretAgentReadinessRetainedEpochUnavailable
       , TargetSecretAgentReadinessReplayProjectionUnavailable
       , TargetSecretAgentReadinessOtherUnavailable
       ]
    <> [ TargetSecretAgentReadinessTargetMaterialIdentityRejected target stage
       | target <- allTargetMaterialIds
       , stage <- allTargetMaterialReadinessStages
       ]
    <> [ TargetSecretAgentReadinessAuthorityClockIdentityRejected
       , TargetSecretAgentReadinessProjectedTokenIdentityRejected
       , TargetSecretAgentReadinessRetainedEpochIdentityRejected
       , TargetSecretAgentReadinessReplayProjectionIdentityRejected
       , TargetSecretAgentReadinessOtherIdentityRejected
       ]

renderTargetSecretAgentReadinessCause :: TargetSecretAgentReadinessCause -> Text
renderTargetSecretAgentReadinessCause cause = case cause of
  TargetSecretAgentReadinessStarting -> "readiness/starting"
  TargetSecretAgentReadinessStale -> "readiness/stale"
  TargetSecretAgentReadinessTargetMaterialUnavailable target stage ->
    targetMaterialCause "readiness/dependency-unavailable/target-material" target stage
  TargetSecretAgentReadinessAuthorityClockUnavailable ->
    "readiness/dependency-unavailable/authority-clock"
  TargetSecretAgentReadinessProjectedTokenUnavailable ->
    "readiness/dependency-unavailable/projected-service-account-token"
  TargetSecretAgentReadinessRetainedEpochUnavailable ->
    "readiness/dependency-unavailable/retained-authority-epoch"
  TargetSecretAgentReadinessReplayProjectionUnavailable ->
    "readiness/dependency-unavailable/request-replay-projection"
  TargetSecretAgentReadinessOtherUnavailable ->
    "readiness/dependency-unavailable/other"
  TargetSecretAgentReadinessTargetMaterialIdentityRejected target stage ->
    targetMaterialCause "readiness/identity-rejected/target-material" target stage
  TargetSecretAgentReadinessAuthorityClockIdentityRejected ->
    "readiness/identity-rejected/authority-clock"
  TargetSecretAgentReadinessProjectedTokenIdentityRejected ->
    "readiness/identity-rejected/projected-service-account-token"
  TargetSecretAgentReadinessRetainedEpochIdentityRejected ->
    "readiness/identity-rejected/retained-authority-epoch"
  TargetSecretAgentReadinessReplayProjectionIdentityRejected ->
    "readiness/identity-rejected/request-replay-projection"
  TargetSecretAgentReadinessOtherIdentityRejected ->
    "readiness/identity-rejected/other"
 where
  targetMaterialCause prefix target stage =
    Text.intercalate
      "/"
      [prefix, targetSecretIdToken target, renderTargetMaterialReadinessStage stage]

targetSecretAgentReadinessCause
  :: RoleReadinessState
  -> RoleReadinessFacts
  -> Maybe TargetSecretAgentReadinessCause
targetSecretAgentReadinessCause state facts = case state of
  RoleReadinessReady -> Nothing
  RoleReadinessStarting _ ->
    Just
      ( case roleFactObservedAtMicros facts of
          Nothing -> TargetSecretAgentReadinessStarting
          Just _
            | any isUnobserved (roleFactDependencies facts) ->
                TargetSecretAgentReadinessStarting
            | otherwise -> TargetSecretAgentReadinessStale
      )
  RoleReadinessDependencyUnavailable _ ->
    Just
      ( classifyUnavailable
          (firstDependencyLabel isUnavailable (roleFactDependencies facts))
      )
  RoleReadinessIdentityRejected _ ->
    Just
      ( classifyIdentityRejected
          (firstDependencyLabel isIdentityRejected (roleFactDependencies facts))
      )
 where
  isUnobserved (_, observation) = case observation of
    RoleDependencyUnobserved -> True
    _ -> False
  isUnavailable observation = case observation of
    RoleDependencyUnavailable _ -> True
    _ -> False
  isIdentityRejected observation = case observation of
    RoleDependencyIdentityRejected _ -> True
    _ -> False

  firstDependencyLabel matches = go
   where
    go [] = Nothing
    go ((label, observation) : rest)
      | matches observation = Just label
      | otherwise = go rest

  classifyUnavailable label = case classifyReadinessDependency label of
    TargetReadinessTargetMaterial target stage ->
      TargetSecretAgentReadinessTargetMaterialUnavailable target stage
    TargetReadinessAuthorityClock -> TargetSecretAgentReadinessAuthorityClockUnavailable
    TargetReadinessProjectedToken -> TargetSecretAgentReadinessProjectedTokenUnavailable
    TargetReadinessRetainedEpoch -> TargetSecretAgentReadinessRetainedEpochUnavailable
    TargetReadinessReplayProjection -> TargetSecretAgentReadinessReplayProjectionUnavailable
    TargetReadinessOther -> TargetSecretAgentReadinessOtherUnavailable

  classifyIdentityRejected label = case classifyReadinessDependency label of
    TargetReadinessTargetMaterial target stage ->
      TargetSecretAgentReadinessTargetMaterialIdentityRejected target stage
    TargetReadinessAuthorityClock -> TargetSecretAgentReadinessAuthorityClockIdentityRejected
    TargetReadinessProjectedToken -> TargetSecretAgentReadinessProjectedTokenIdentityRejected
    TargetReadinessRetainedEpoch -> TargetSecretAgentReadinessRetainedEpochIdentityRejected
    TargetReadinessReplayProjection -> TargetSecretAgentReadinessReplayProjectionIdentityRejected
    TargetReadinessOther -> TargetSecretAgentReadinessOtherIdentityRejected

targetSecretAgentReadinessDiagnosticDisposition
  :: RoleReadinessState
  -> RoleReadinessFacts
  -> (Maybe TargetSecretAgentReadinessCause, RoleReadinessState)
targetSecretAgentReadinessDiagnosticDisposition state facts =
  (targetSecretAgentReadinessCause state facts, state)

data TargetReadinessDependency
  = TargetReadinessTargetMaterial !TargetSecretId !TargetMaterialReadinessStage
  | TargetReadinessAuthorityClock
  | TargetReadinessProjectedToken
  | TargetReadinessRetainedEpoch
  | TargetReadinessReplayProjection
  | TargetReadinessOther

classifyReadinessDependency :: Maybe Text -> TargetReadinessDependency
classifyReadinessDependency maybeLabel = case maybeLabel of
  Just label
    | Just (target, stage) <- decodeTargetMaterialReadinessDependencyLabel label ->
        TargetReadinessTargetMaterial target stage
    | label == "authority-clock" -> TargetReadinessAuthorityClock
    | label == "projected-service-account-token" -> TargetReadinessProjectedToken
    | label == "retained-authority-epoch" -> TargetReadinessRetainedEpoch
    | label == "request-replay-projection" -> TargetReadinessReplayProjection
  _ -> TargetReadinessOther

-- | Close every typed session and Transit-read failure over a payload-free
-- diagnostic. Response bodies, transport details, and key names never cross
-- this boundary.
targetSecretAgentTrustResolutionCause
  :: RouteTrustResolutionFailure TransitPublicGenerationError
  -> TargetSecretAgentStartupCause
targetSecretAgentTrustResolutionCause failure = case failure of
  RouteTrustConfigurationInvalid _ ->
    TargetSecretAgentStartupAuthenticationTrustConstruction
  RouteTrustPublicGenerationUnavailable _ transitFailure ->
    case transitFailure of
      TransitPublicGenerationIdentityMismatch ->
        TargetSecretAgentStartupAuthenticationTrustIdentityMismatch
      TransitPublicGenerationVaultFailure operationFailure ->
        case operationFailure of
          VaultSessionAcquisitionFailed sessionFailure ->
            classifySessionFailure
              TargetSecretAgentStartupAuthenticationSessionAcquireForbidden
              TargetSecretAgentStartupAuthenticationSessionAcquireSealed
              TargetSecretAgentStartupAuthenticationSessionAcquireUnavailable
              sessionFailure
          VaultSessionReloginFailed sessionFailure ->
            classifySessionFailure
              TargetSecretAgentStartupAuthenticationSessionReloginForbidden
              TargetSecretAgentStartupAuthenticationSessionReloginSealed
              TargetSecretAgentStartupAuthenticationSessionReloginUnavailable
              sessionFailure
          VaultSessionRequestFailed httpFailure -> case httpFailure of
            HttpStatus 403 _ -> TargetSecretAgentStartupAuthenticationTrustReadForbidden
            HttpStatus 404 _ -> TargetSecretAgentStartupAuthenticationTrustReadMissing
            HttpStatus _ _ -> TargetSecretAgentStartupAuthenticationTrustReadStatus
            HttpConnectionFailure _ ->
              TargetSecretAgentStartupAuthenticationTrustReadConnection
            HttpTimeout _ -> TargetSecretAgentStartupAuthenticationTrustReadTimeout
            HttpDecode _ -> TargetSecretAgentStartupAuthenticationTrustReadDecode
 where
  classifySessionFailure forbidden sealed unavailable sessionFailure = case sessionFailure of
    VaultSessionForbidden _ -> forbidden
    VaultSessionSealed _ -> sealed
    VaultSessionUnavailable _ -> unavailable

refuseControlPlaneStartup
  :: RuntimeRole -> TargetSecretAgentStartupCause -> IO ExitCode
refuseControlPlaneStartup role cause = do
  let (maybeTargetCause, exitCode) =
        targetSecretAgentStartupRefusalDisposition role cause
      (maybeAuthorityCause, _) =
        lifecycleAuthorityStartupRefusalDisposition
          role
          (lifecycleAuthorityStartupCauseFromShared cause)
  case maybeTargetCause of
    Nothing -> pure ()
    Just renderedCause ->
      logError
        "target_secret_agent_startup_refused"
        [ field "role" (runtimeRoleName role)
        , field "cause" renderedCause
        ]
  case maybeAuthorityCause of
    Nothing -> pure ()
    Just renderedCause ->
      logError
        "lifecycle_authority_startup_refused"
        [ field "role" (runtimeRoleName role)
        , field "cause" renderedCause
        ]
  pure exitCode

refuseLifecycleAuthorityStartup
  :: LifecycleAuthorityStartupCause -> IO ExitCode
refuseLifecycleAuthorityStartup cause = do
  let (maybeCause, exitCode) =
        lifecycleAuthorityStartupRefusalDisposition LifecycleAuthorityRuntime cause
  case maybeCause of
    Nothing -> pure ()
    Just renderedCause ->
      logError
        "lifecycle_authority_startup_refused"
        [ field "role" (runtimeRoleName LifecycleAuthorityRuntime)
        , field "cause" renderedCause
        ]
  pure exitCode

refuseTlsRetentionStartup :: TlsRetentionStartupCause -> IO ExitCode
refuseTlsRetentionStartup cause = do
  let (maybeCause, exitCode) =
        tlsRetentionStartupRefusalDisposition TlsRetentionRuntime cause
  case maybeCause of
    Nothing -> pure ()
    Just renderedCause ->
      logError
        "tls_retention_startup_refused"
        [ field "role" (runtimeRoleName TlsRetentionRuntime)
        , field "cause" renderedCause
        ]
  pure exitCode

data LifecycleAuthorityCoordinates = LifecycleAuthorityCoordinates
  { lifecycleCheckpointAuthority :: !LongLivedCheckpointAuthority
  , lifecycleAuthorityAdmissionCoordinate :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityRequestReplayCoordinate :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityDecommissionManifestCoordinate
      :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityExternalMaterialIngressCoordinate
      :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityFirstReconcileCoordinate
      :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityRetainedSesSmtpCoordinate
      :: !(ModelBObjectCoordinate 'ClusterRetained)
  , lifecycleAuthorityRetainedAcmeEabCoordinate
      :: !(ModelBObjectCoordinate 'ClusterRetained)
  }
  deriving (Eq, Show)

-- | Startup is selected from an authoritative retained registration fact,
-- never from a process default.  A missing registration is the clean-install
-- choreography; an observed registration is an upgrade/import.  Ambiguous or
-- unavailable observations refuse startup rather than guessing which writer
-- owns the epoch.
data AuthorityStartupMode
  = AuthorityCleanInstallStartup
  | AuthorityMigrationStartup
  deriving (Eq, Show)

authorityStartupModeFromRegistration
  :: ModelBObservation registration
  -> Either Text AuthorityStartupMode
authorityStartupModeFromRegistration observation = case observation of
  ModelBMissing -> Right AuthorityCleanInstallStartup
  ModelBObserved {} -> Right AuthorityMigrationStartup
  ModelBCorrupt detail ->
    Left ("projection-import registration is corrupt: " <> detail)
  ModelBEndpointUnready detail ->
    Left ("projection-import registration endpoint is not ready: " <> detail)
  ModelBUnobservable detail ->
    Left ("projection-import registration is unobservable: " <> detail)

-- | Protected startup classification of the same registration observation.
-- Unlike the operator-internal detailed helper above, this result cannot retain
-- endpoint or decoder detail in the public Authority refusal event.
lifecycleAuthorityInitialAdmissionModeFromRegistration
  :: ModelBObservation registration
  -> Either LifecycleAuthorityInitialAdmissionCause AuthorityStartupMode
lifecycleAuthorityInitialAdmissionModeFromRegistration observation = case observation of
  ModelBMissing -> Right AuthorityCleanInstallStartup
  ModelBObserved {} -> Right AuthorityMigrationStartup
  ModelBCorrupt {} -> Left LifecycleAuthorityInitialAdmissionRegistrationCorrupt
  ModelBEndpointUnready {} ->
    Left LifecycleAuthorityInitialAdmissionRegistrationEndpointUnready
  ModelBUnobservable detail ->
    Left
      ( LifecycleAuthorityInitialAdmissionRegistrationUnobservable
          (lifecycleAuthorityRegistrationUnobservableCause detail)
      )

-- | Collapse the operator-internal Model-B failure detail into a closed cause
-- before it reaches the protected Authority startup event. These prefixes are
-- the exact renderings of the existing coordinate guard, native S3 client,
-- encrypted-object layer, and Model-B version validator; the underlying text
-- is otherwise preserved unchanged for its existing internal consumers.
lifecycleAuthorityRegistrationUnobservableCause
  :: Text -> LifecycleAuthorityRegistrationUnobservableCause
lifecycleAuthorityRegistrationUnobservableCause detail
  | detail
      == "Model-B coordinate does not belong to the configured long-lived checkpoint authority" =
      LifecycleAuthorityRegistrationCoordinateAuthority
  | "failed to fetch encrypted object: invalid object-store endpoint:"
      `Text.isPrefixOf` detail =
      LifecycleAuthorityRegistrationStoreEndpoint
  | "failed to fetch encrypted object: object-store request failed:"
      `Text.isPrefixOf` detail =
      LifecycleAuthorityRegistrationStoreRequest
  | Just storeDetail <- Text.stripPrefix "failed to fetch encrypted object: " detail
  , Just statusClass <- objectStoreGetFailureStatusClass storeDetail =
      LifecycleAuthorityRegistrationStoreHttp
        (lifecycleAuthorityRegistrationStoreHttpCause storeDetail statusClass)
  | "failed to fetch encrypted object: object-store GET succeeded but returned no ETag version"
      `Text.isPrefixOf` detail =
      LifecycleAuthorityRegistrationStoreVersion
  | "failed to open encrypted object:" `Text.isPrefixOf` detail =
      LifecycleAuthorityRegistrationEnvelopeOpen
  | "model_b_object_version" `Text.isInfixOf` detail =
      LifecycleAuthorityRegistrationModelBVersion
  | otherwise = LifecycleAuthorityRegistrationOther

lifecycleAuthorityRegistrationStoreHttpCause
  :: Text
  -> ObjectStoreHttpStatusClass
  -> LifecycleAuthorityRegistrationStoreHttpCause
lifecycleAuthorityRegistrationStoreHttpCause storeDetail statusClass = case statusClass of
  ObjectStoreHttpAuthentication -> LifecycleAuthorityRegistrationStoreHttpAuthentication
  ObjectStoreHttpAuthorization ->
    LifecycleAuthorityRegistrationStoreHttpAuthorization
      ( fromMaybe
          ObjectStoreS3MalformedOrUnknown
          (objectStoreGetFailureS3ErrorCodeClass storeDetail)
      )
  ObjectStoreHttpOtherClient -> LifecycleAuthorityRegistrationStoreHttpOtherClient
  ObjectStoreHttpServer -> LifecycleAuthorityRegistrationStoreHttpServer
  ObjectStoreHttpUnexpectedNonError -> LifecycleAuthorityRegistrationStoreHttpUnexpectedNonError
  ObjectStoreHttpUnknown -> LifecycleAuthorityRegistrationStoreHttpUnknown

lifecycleAuthoritySubmissionCapacity :: Natural
lifecycleAuthoritySubmissionCapacity = 256

lifecycleAuthorityRetainedSubmissionCapacity :: Natural
lifecycleAuthorityRetainedSubmissionCapacity = 1024

-- | The complete dependency inventory owned by the standing Lifecycle
-- Authority readiness observer. Target-worker custody is deliberately absent:
-- Authority reaches that repository through its authenticated client and has
-- no right to the worker's commitment-HMAC or KV capabilities.
data LifecycleAuthorityReadinessDependency
  = LifecycleAuthorityReadinessObjectStore
  | LifecycleAuthorityReadinessBootstrapHandoff
  deriving (Bounded, Enum, Eq, Show)

lifecycleAuthorityReadinessDependencies :: [LifecycleAuthorityReadinessDependency]
lifecycleAuthorityReadinessDependencies = [minBound .. maxBound]

observeLifecycleAuthorityReadinessDependency
  :: VaultSession
  -> InClusterAuthorityStore
  -> LifecycleAuthorityReadinessDependency
  -> IO (Text, RoleDependencyObservation)
observeLifecycleAuthorityReadinessDependency vaultSession store dependency = case dependency of
  LifecycleAuthorityReadinessObjectStore -> do
    observed <- inClusterAuthorityReady store
    pure
      ( "authority-object-store"
      , if observed
          then RoleDependencyReady
          else
            RoleDependencyUnavailable
              "the retained Authority object store did not answer a signed list"
      )
  LifecycleAuthorityReadinessBootstrapHandoff ->
    observeBootstrapHandoffDependency vaultSession

-- | Derive the immutable operation-client registry from the exact trust
-- entries on @operations/submit@.  Authentication and admission therefore
-- cannot drift into the prior state where a caller authenticated successfully
-- but every submission was refused because the retained aggregate had been
-- initialized with an empty client table.
registeredClientTableFromTrustRegistry
  :: RouteTrustRegistry -> Either Text RegisteredClientTable
registeredClientTableFromTrustRegistry trustRegistry = do
  specs <- traverse registeredSpec trustedKeys
  if null specs
    then Left "Lifecycle Authority operation-submit trust registry is empty"
    else
      mapLeft
        (Text.pack . show)
        (mkRegisteredClientTable (fromIntegral (length specs)) specs)
 where
  trustedKeys = routeTrustRegistryKeysFor LifecycleOperationSubmit trustRegistry
  registeredSpec trusted = do
    let caller = trustedRequestCallerPrincipal trusted
    slot <-
      mapLeft
        (Text.pack . show)
        (mkRegisteredClientSlot (fromIntegral (callerPrincipalCode caller)))
    generation <-
      mapLeft
        (Text.pack . show)
        ( mkRegisteredClientGeneration
            (signingKeyGenerationValue (trustedRequestGeneration trusted))
        )
    mapLeft
      (Text.pack . show)
      ( mkRegisteredClientSpec
          (clientPrincipalForCaller caller)
          slot
          generation
          lifecycleAuthorityRetainedSubmissionCapacity
      )

mkLifecycleAuthorityCoordinates
  :: InClusterAuthorityStoreConfig
  -> Either AuthorityCoordinateError LifecycleAuthorityCoordinates
mkLifecycleAuthorityCoordinates storeConfig = do
  authority <- inClusterAuthorityCheckpointAuthority storeConfig
  admission <-
    mkClusterRetainedCoordinate authority "authority/admission"
  replay <-
    mkClusterRetainedCoordinate authority "authority/request-replay"
  decommissionManifest <-
    mkClusterRetainedCoordinate authority "authority/decommission-manifest"
  externalMaterialIngress <-
    mkClusterRetainedCoordinate authority "authority/external-material-ingress"
  firstReconcile <-
    mkClusterRetainedCoordinate authority "authority/credential-provisioner/first-reconcile"
  retainedSesSmtp <-
    mkClusterRetainedCoordinate authority "retained-material/custody/ses-smtp-source"
  retainedAcmeEab <-
    mkClusterRetainedCoordinate authority "retained-material/custody/acme-eab-source"
  pure
    LifecycleAuthorityCoordinates
      { lifecycleCheckpointAuthority = authority
      , lifecycleAuthorityAdmissionCoordinate = admission
      , lifecycleAuthorityRequestReplayCoordinate = replay
      , lifecycleAuthorityDecommissionManifestCoordinate = decommissionManifest
      , lifecycleAuthorityExternalMaterialIngressCoordinate = externalMaterialIngress
      , lifecycleAuthorityFirstReconcileCoordinate = firstReconcile
      , lifecycleAuthorityRetainedSesSmtpCoordinate = retainedSesSmtp
      , lifecycleAuthorityRetainedAcmeEabCoordinate = retainedAcmeEab
      }

-- | Complete production composition for the Lifecycle Authority.  Both
-- repositories share the dedicated in-cluster encrypted store but retain exact,
-- distinct @'ClusterRetained'@ coordinates and codecs.  Readiness is the store's
-- signed S3 probe, not socket liveness.
data LifecycleAuthorityInitialState
  = LifecycleAuthorityLegacyInitial
  | LifecycleAuthorityRetainedInitial !AuthorityAdmissionAggregate

data LifecycleAuthorityBirthStartup = LifecycleAuthorityBirthStartup
  { authorityStartupClients :: !RegisteredClientTable
  , authorityStartupInitialState :: !LifecycleAuthorityInitialState
  , authorityStartupMode :: !RpcBirthServingMode
  , authorityStartupBackend :: !RpcBirthNativeBackend
  , authorityStartupCodec :: !(ModelBCodec RpcBirthRecord)
  , authorityStartupClientSigner :: !(RequestSigningCapability IO)
  , authorityStartupTrust :: !(IO (Either Text RouteTrustRegistry))
  , authorityStartupSigner :: !(IO (Either Text (RequestSigningCapability IO)))
  }

data LifecycleAuthorityBirthAuthentication
  = LifecycleAuthorityLegacyAuthentication !ResolvedAuthenticationProvisioning
  | LifecycleAuthorityPinnedAuthentication !Natural

resolveLifecycleAuthorityBirthStartup
  :: VaultSession
  -> InClusterAuthorityStore
  -> LifecycleAuthorityCoordinates
  -> RpcBirthConfig
  -> LifecycleAuthorityBirthAuthentication
  -> IO (Either LifecycleAuthorityInterpreterCause LifecycleAuthorityBirthStartup)
resolveLifecycleAuthorityBirthStartup session store coordinates config authentication =
  case prepared of
    Left cause -> pure (Left cause)
    Right (scope, mode) -> case authentication of
      LifecycleAuthorityLegacyAuthentication resolved
        | rpcBirthServingModeRequiresRegistration mode -> pure (Left LifecycleAuthorityInterpreterRpcBirth)
        | otherwise -> pure $ do
            let trust = resolvedAuthenticationTrustRegistry resolved
                signer = resolvedAuthenticationClientSigner resolved
            clients <-
              mapLeft
                (const LifecycleAuthorityInterpreterRegisteredClients)
                (registeredClientTableFromTrustRegistry trust)
            backend <-
              mapLeft
                (const LifecycleAuthorityInterpreterRpcBirth)
                ( inClusterRpcBirthBackend
                    store
                    authority
                    scope
                    live
                    retained
                    clients
                    session
                    trust
                )
            pure
              LifecycleAuthorityBirthStartup
                { authorityStartupClients = clients
                , authorityStartupInitialState = LifecycleAuthorityLegacyInitial
                , authorityStartupMode = mode
                , authorityStartupBackend = backend
                , authorityStartupCodec =
                    rpcBirthRecordCodec authorityAdmissionMaximumEncodedBytes live retained scope clients
                , authorityStartupClientSigner = signer
                , authorityStartupTrust = do
                    (record, marker) <- observeRpcBirthNativeRecords backend
                    pure (mapLeft (Text.pack . show) (rpcBirthRuntimeTrust mode trust record marker))
                , authorityStartupSigner = resolveRpcBirthRuntimeSigner backend mode scope session signer
                }
      LifecycleAuthorityPinnedAuthentication maximumTrust ->
        case do
          codec <-
            mapLeft
              (const LifecycleAuthorityInterpreterRpcBirth)
              (rpcBirthPinnedRecordCodec authorityAdmissionMaximumEncodedBytes live retained scope mode)
          backend <-
            mapLeft
              (const LifecycleAuthorityInterpreterRpcBirth)
              (inClusterPinnedRpcBirthBackend store authority scope live retained maximumTrust mode session)
          pure (codec, backend) of
          Left cause -> pure (Left cause)
          Right (codec, backend) -> do
            recovered <- resolveRpcBirthRecoveryAuthentication backend mode scope session
            case mapLeft (const LifecycleAuthorityInterpreterRpcBirth) recovered of
              Left cause -> pure (Left cause)
              Right recovery -> do
                trustResult <- observeRpcBirthRecoveryTrust backend mode maximumTrust recovery
                signerResult <- resolveRpcBirthRecoverySigner backend mode scope session recovery
                pure $ do
                  _ <- mapLeft (const LifecycleAuthorityInterpreterRpcBirth) trustResult
                  signer <- mapLeft (const LifecycleAuthorityInterpreterRpcSigner) signerResult
                  let aggregate = rpcBirthRecoveryAggregate recovery
                  pure
                    LifecycleAuthorityBirthStartup
                      { authorityStartupClients = authorityAggregateRegisteredClients aggregate
                      , authorityStartupInitialState = LifecycleAuthorityRetainedInitial aggregate
                      , authorityStartupMode = mode
                      , authorityStartupBackend = backend
                      , authorityStartupCodec = codec
                      , authorityStartupClientSigner = signer
                      , authorityStartupTrust = observeRpcBirthRecoveryTrust backend mode maximumTrust recovery
                      , authorityStartupSigner = resolveRpcBirthRecoverySigner backend mode scope session recovery
                      }
 where
  authority = lifecycleCheckpointAuthority coordinates
  live = lifecycleAuthoritySubmissionCapacity
  retained = lifecycleAuthorityRetainedSubmissionCapacity
  prepared = do
    scope <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthorityScope)
        (mkAuthorityScope (checkpointAuthorityClusterId authority))
    mode <-
      mapLeft
        (const LifecycleAuthorityInterpreterRpcBirth)
        (validateRpcBirthConfig LifecycleAuthorityRuntime scope config)
    pure (scope, mode)

-- | Run a retained delivery against the registered Target Agent named by the
-- request's target, or refuse. Membership is a lookup in the registered-agent
-- set (Sprint 7.47); production registers only the home agent.
withRegisteredDeliveryAgent
  :: TargetEpochAgentRegistry
  -> (CutoverSubstrate -> Maybe lane)
  -> RetainedMaterialTarget schema
  -> (TargetAgentIdentity -> lane -> IO (Either Text result))
  -> IO (Either Text result)
withRegisteredDeliveryAgent registry laneFor target continue =
  case targetEpochRegistrySubstrateForCluster registry (retainedMaterialTargetText target) of
    Nothing ->
      pure (Left "retained delivery target is not the registered Target Agent")
    Just (substrate, agent) -> case laneFor substrate of
      -- A registered agent with no wired delivery lane is refused before any
      -- component of another substrate's lane can be used for it (Sprint 7.47).
      Nothing -> pure (Left "retained delivery lane is not wired for the registered Target Agent")
      Just lane -> continue agent lane

-- | The per-substrate components a retained delivery uses to reach its Target
-- Agent: the sink observer's client, the one-shot rewrap client and the
-- materialization boundary (the Vault address, Job connection and image
-- repository that reach that Agent's cluster). The EKS lane, a second case of
-- the lane lookup, supplies all three of its own.
data RetainedDeliveryLane = RetainedDeliveryLane
  { retainedLaneMaterialClient :: TargetMaterialClient IO
  , retainedLaneRewrapClient :: TargetRetainedMaterialRewrapClient IO
  , retainedLaneMaterializationBoundary :: ProductionTargetMaterializationBoundary
  }

lifecycleAuthorityRuntimeInterpreter
  :: ControlPlaneVaultConfig
  -> VaultSession
  -> InClusterAuthorityStore
  -> LifecycleAuthorityCoordinates
  -> TargetAgentIdentity
  -> LifecycleAuthorityBirthStartup
  -> IO (Either LifecycleAuthorityInterpreterCause (RoleInterpreter IO, RoleReadinessObserver))
lifecycleAuthorityRuntimeInterpreter vaultConfig vaultSession store coordinates registeredAgentIdentity startup = do
  let clientSigner = authorityStartupClientSigner startup
  -- Sprint 4.55: five layers of this role's handler stack each took
  -- `inClusterAuthorityReady store` — a signed S3 LIST through the dedicated
  -- principal — and composed them with `&&`, so a single kubelet probe against
  -- a `timeoutSeconds: 1` budget performed five sequential signed LISTs and none
  -- of them short-circuited. The store is one dependency; it is observed once,
  -- in the background, and the four outer layers contribute nothing of their own.
  readinessObserver <-
    newRoleReadinessObserver
      controlPlaneRoleReadinessSchedule
      "lifecycle-authority-dependencies"
      monotonicNowMicros
      ( traverse
          (observeLifecycleAuthorityReadinessDependency vaultSession store)
          lifecycleAuthorityReadinessDependencies
      )
  let authorityReadiness = roleReadinessObserverSource readinessObserver
  initialAdmissionResult <- case authorityStartupInitialState startup of
    LifecycleAuthorityRetainedInitial aggregate -> pure (Right aggregate)
    LifecycleAuthorityLegacyInitial ->
      fmap
        (mapLeft LifecycleAuthorityInterpreterInitialAdmission)
        (resolveInitialAdmission (authorityStartupClients startup))
  case do
    initialAdmission <- initialAdmissionResult
    authorityScope <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthorityScope)
        (mkAuthorityScope (checkpointAuthorityClusterId authority))
    let birthMode = authorityStartupMode startup
        birthBackend = authorityStartupBackend startup
    transportBounds <-
      mapLeft
        (const LifecycleAuthorityInterpreterTransportBounds)
        ( mkAuthenticatedTransportBounds
            lifecycleAuthorityAuthenticatedFrameMaximumBytes
            lifecycleAuthorityAuthenticationMetadataMaximumBytes
            lifecycleAuthoritySignedEnvelopeMaximumBytes
        )
    ordinaryClientLifetime <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthenticationLifetime)
        (authorityDurationFromMicros lifecycleAuthorityAuthenticationLifetimeMicros)
    maximumAcceptedLifetime <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthenticationLifetime)
        ( authorityDurationFromMicros
            ProviderWorkerBudget.providerWorkerAuthenticatedRequestLifetimeMicros
        )
    providerClientLifetime <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthenticationLifetime)
        ( authorityDurationFromMicros
            ProviderWorkerBudget.providerWorkerAuthenticatedRequestLifetimeMicros
        )
    providerIntentLifetime <-
      mapLeft
        (const LifecycleAuthorityInterpreterAuthenticationLifetime)
        ( authorityDurationFromMicros
            ProviderWorkerBudget.providerWorkerIntentLifetimeMicros
        )
    replayClockSkew <-
      mapLeft
        (const LifecycleAuthorityInterpreterReplayClockSkew)
        (authorityDurationFromMicros lifecycleAuthorityReplayClockSkewMicros)
    replayLimits <-
      mapLeft
        (const LifecycleAuthorityInterpreterReplayLimits)
        ( mkRequestReplayLimits
            lifecycleAuthorityReplayCapacity
            lifecycleAuthorityReplayResponseMaximumBytes
            replayClockSkew
        )
    casAttempts <-
      mapLeft
        (const LifecycleAuthorityInterpreterReplayCasAttempts)
        (mkReplayCasAttempts lifecycleAuthorityReplayCasAttempts)
    backupEndpoint <-
      mapLeft
        (const LifecycleAuthorityInterpreterBackupEndpoint)
        (mkAuthorityBackupEndpoint authorityBackupServiceEndpoint)
    backupTransport <-
      mapLeft
        (const LifecycleAuthorityInterpreterBackupClient)
        ( newControlPlaneClient
            defaultHttpConfig
            authorityCheckpointBackupMaximumResponseBytes
            backupEndpoint
        )
    targetEndpoint <-
      mapLeft
        (const LifecycleAuthorityInterpreterTargetEndpoint)
        (mkTargetSecretAgentEndpoint targetSecretAgentServiceEndpoint)
    targetClient <-
      mapLeft
        (const LifecycleAuthorityInterpreterTargetClient)
        ( newControlPlaneClient
            lifecycleAuthorityTargetObservationHttpConfig
            targetDecommissionInventoryMaximumResponseBytes
            targetEndpoint
        )
    targetOneShotClient <-
      mapLeft
        (const LifecycleAuthorityInterpreterTargetClient)
        ( newControlPlaneClient
            lifecycleAuthorityTargetOneShotHttpConfig
            targetDecommissionInventoryMaximumResponseBytes
            targetEndpoint
        )
    tlsRetentionEndpoint <-
      mapLeft
        (const LifecycleAuthorityInterpreterTlsRetentionEndpoint)
        (mkTlsRetentionEndpoint tlsRetentionServiceEndpoint)
    tlsRetentionClient <-
      mapLeft
        (const LifecycleAuthorityInterpreterTlsRetentionClient)
        ( newControlPlaneClient
            defaultHttpConfig
            tlsRetentionMaximumResponseBytes
            tlsRetentionEndpoint
        )
    localAuthorityEndpoint <-
      mapLeft
        (const LifecycleAuthorityInterpreterLocalAuthorityEndpoint)
        (mkLifecycleAuthorityEndpoint lifecycleAuthorityServiceEndpoint)
    localAuthorityClient <-
      mapLeft
        (const LifecycleAuthorityInterpreterLocalAuthorityClient)
        ( newControlPlaneClient
            defaultHttpConfig
            lifecycleAuthorityAuthenticatedFrameMaximumBytes
            localAuthorityEndpoint
        )
    providerEndpoint <-
      mapLeft
        (const LifecycleAuthorityInterpreterProviderEndpoint)
        (mkProviderWorkerEndpoint providerWorkerServiceEndpoint)
    providerClient <-
      mapLeft
        (const LifecycleAuthorityInterpreterProviderClient)
        ( newControlPlaneClient
            lifecycleAuthorityProviderHttpConfig
            providerWorkerResponseMaximumBytes
            providerEndpoint
        )
    pure
      ( initialAdmission
      , authorityScope
      , birthMode
      , birthBackend
      , transportBounds
      , ordinaryClientLifetime
      , maximumAcceptedLifetime
      , providerClientLifetime
      , providerIntentLifetime
      , replayLimits
      , casAttempts
      , backupTransport
      , targetClient
      , targetOneShotClient
      , tlsRetentionClient
      , localAuthorityClient
      , providerClient
      ) of
    Left cause -> pure (Left cause)
    Right
      ( initialAdmission
        , authorityScope
        , birthMode
        , birthBackend
        , transportBounds
        , ordinaryClientLifetime
        , maximumAcceptedLifetime
        , providerClientLifetime
        , providerIntentLifetime
        , replayLimits
        , casAttempts
        , backupTransport
        , targetClient
        , targetOneShotClient
        , tlsRetentionClient
        , localAuthorityClient
        , providerClient
        ) -> do
        let localRke2HostObservationRepository =
              modelBLocalRke2HostObservationRepositoryInternal
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    localRke2HostObservationModelBCodecInternal
                )
        recoveryPlaneObserverResult <-
          productionRecoveryPlaneComponentObserverInternal
            localRke2HostObservationRepository
        let plainAdmissionRepository =
              rpcBirthNativeAdmissionRepository birthBackend birthMode initialAdmission
        -- The mounted journal: when the chart's journal volume is present, every
        -- aggregate commit is preceded by its write-ahead mirror and the genesis
        -- record is written once, so admission history stays readable while
        -- Vault is sealed. Absent the volume (the legacy topology) nothing
        -- changes. If the mirror cannot be initialized the repository refuses
        -- every read and commit rather than serving with an unmirrored journal.
        journalMounted <- doesDirectoryExist journalMountDirectory
        journalMirrorResult <-
          if journalMounted
            then
              initialiseRetainedJournalMirror
                journalMountDirectory
                journalCustodyMountDirectory
                plainAdmissionRepository
            else pure (Right ())
        let baseAdmissionRepository = case journalMirrorResult of
              Left _ ->
                AuthorityAdmissionRepository
                  { readAuthorityAdmission = pure (Left "journal-mirror-unavailable")
                  , compareAndSwapAuthorityAdmission = \_ _ -> pure (Left "journal-mirror-unavailable")
                  }
              Right ()
                | journalMounted ->
                    mirrorRetainedAdmissionRepository
                      journalMountDirectory
                      journalCustodyMountDirectory
                      plainAdmissionRepository
                | otherwise -> plainAdmissionRepository
            admissionRepository =
              authorityAdmissionWithRetainedEpoch vaultSession baseAdmissionRepository
        reconcileInterruptedStorageCanaryObservations authorityScope admissionRepository
        let birthAuthenticationEpoch = do
              observed <- rpcBirthNativeAuthenticationAdmission birthBackend birthMode
              case observed of
                Left cause -> pure (Left cause)
                Right aggregate -> do
                  let epoch = authorityAuthenticationEpoch (fromMaybe initialAdmission aggregate)
                  synchronizedEpoch <- reconcileRetainedAuthorityEpoch vaultSession epoch
                  pure (epoch <$ synchronizedEpoch)
            birthAuthenticationTrust = authorityStartupTrust startup
            birthClientSigner = authorityStartupSigner startup
            replayRepository =
              modelBRequestReplayRepository
                (initialRequestReplayProjection replayLimits)
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    (requestReplayCodec lifecycleAuthorityReplayMaximumEncodedBytes replayLimits)
                )
                (lifecycleAuthorityRequestReplayCoordinate coordinates)
            runtimeInputs =
              AuthenticatedRuntimeInputs
                LifecycleAuthorityRuntime
                transportBounds
                maximumAcceptedLifetime
                AuthenticatedRoleProviders
                  { authenticatedRoleServerProviders =
                      AuthenticatedServerProviders
                        { provideAuthenticatedServerScope = pure (Right authorityScope)
                        , provideAuthenticatedServerEpoch =
                            birthAuthenticationEpoch
                        , provideAuthenticatedServerTime = currentAuthorityTime
                        , provideAuthenticatedServerTrustRegistry = birthAuthenticationTrust
                        }
                  , provideAuthenticatedReplayAttempt = freshReplayAttempt
                  }
                casAttempts
                replayLimits
                replayRepository
            checkpointClientProviders =
              ( transitAuthenticatedClientProviders
                  clientSigner
                  (pure (Right authorityScope))
                  birthAuthenticationEpoch
                  ordinaryClientLifetime
              )
                { provideAuthenticatedClientSigner = birthClientSigner
                }
            providerClientProviders =
              ( transitAuthenticatedClientProviders
                  clientSigner
                  (pure (Right authorityScope))
                  birthAuthenticationEpoch
                  providerClientLifetime
              )
                { provideAuthenticatedClientSigner = birthClientSigner
                }
            targetTransport =
              mkAuthenticatedClientTransport
                transportBounds
                checkpointClientProviders
                targetClient
            targetOneShotTransport =
              mkAuthenticatedClientTransport
                transportBounds
                checkpointClientProviders
                targetOneShotClient
            tlsRetentionTransport =
              mkAuthenticatedClientTransport
                transportBounds
                checkpointClientProviders
                tlsRetentionClient
            localAuthorityTransport =
              mkAuthenticatedClientTransport
                transportBounds
                checkpointClientProviders
                localAuthorityClient
            providerTransport =
              mkAuthenticatedClientTransport
                transportBounds
                providerClientProviders
                providerClient
            backupClient =
              authorityCheckpointBackupClient
                transportBounds
                checkpointClientProviders
                backupTransport
            aggregateBackupClient =
              authorityAggregateBackupClientWithTransport
                ( mkAuthenticatedClientTransport
                    transportBounds
                    checkpointClientProviders
                    backupTransport
                )
            checkpointBlobStore =
              productionPulumiCheckpointBlobStore
                store
                backupClient
            checkpointRepository =
              aggregatePulumiCheckpointRepository
                admissionRepository
                checkpointBlobStore
            configRepository =
              aggregateConfigAuthorityRepository
                admissionRepository
                ( productionConfigBlobStore
                    store
                    ( configBackupClient
                        transportBounds
                        checkpointClientProviders
                        backupTransport
                    )
                )
                (productionLocalConfigBlobStore store journalCustodyMountDirectory)
                (productionConfigPayloadCompiler authorityScope)
            cleanupRunProvider =
              CleanupRunRepositoryProvider
                { cleanupRunRepositoryFor = cleanupRunRepositoryForId
                , descriptorBoundCleanupRunRepositoryFor =
                    descriptorBoundCleanupRunRepositoryForId
                , cleanupRunIndexRepository = cleanupRunIndexRepo
                , cleanupRunAggregateBackup = aggregateBackupClient
                , cleanupProgramDescriptorAuthorityClient =
                    Just cleanupProgramDescriptorClient
                }
            cleanupProgramDescriptorClient =
              modelBCleanupProgramDescriptorRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    cleanupProgramDescriptorModelBCodec
                )
            cleanupRunIndexRepo =
              case mkClusterRetainedCoordinate authority "authority/cleanup-runs/index" of
                Left detail ->
                  CleanupRunIndexRepository
                    { readCleanupRunIndex = pure (Left (Text.pack (show detail)))
                    , compareAndSwapCleanupRunIndex = \_ _ -> pure (Left (Text.pack (show detail)))
                    }
                Right coordinate ->
                  replicatedCleanupRunIndexRepository
                    (1024 * 1024)
                    aggregateBackupClient
                    ( modelBCleanupRunIndexRepository
                        ( inClusterAuthorityModelBCasAdapter
                            store
                            authority
                            (cleanupRunIndexCodec (1024 * 1024))
                        )
                        coordinate
                    )
            cleanupRunRepositoryForId runId =
              case mkClusterRetainedCoordinate
                authority
                ("authority/cleanup-runs/" <> cleanupRunIdText runId) of
                Left detail ->
                  CleanupRunRepository
                    { readCleanupRun = pure (Left (Text.pack (show detail)))
                    , compareAndSwapCleanupRun = \_ _ -> pure (Left (Text.pack (show detail)))
                    , compareAndSwapCleanupRunTombstone = \_ _ -> pure (Left (Text.pack (show detail)))
                    }
                Right coordinate ->
                  replicatedCleanupRunRepository
                    (1024 * 1024)
                    aggregateBackupClient
                    ( modelBCleanupRunRepository
                        ( inClusterAuthorityModelBCasAdapter
                            store
                            authority
                            (cleanupRunStoredCodec (1024 * 1024))
                        )
                        coordinate
                    )
            descriptorBoundCleanupRunRepositoryForId runId =
              case mkClusterRetainedCoordinate
                authority
                ("authority/cleanup-runs/" <> cleanupRunIdText runId) of
                Left detail ->
                  DescriptorBoundCleanupRunRepository
                    { readDescriptorBoundCleanupRun =
                        pure (Left (Text.pack (show detail)))
                    , compareAndSwapDescriptorBoundCleanupRun =
                        \_ _ _ -> pure (Left (Text.pack (show detail)))
                    , compareAndSwapDescriptorBoundCleanupRunTombstone =
                        \_ _ _ -> pure (Left (Text.pack (show detail)))
                    }
                Right coordinate ->
                  replicatedDescriptorBoundCleanupRunRepository
                    (1024 * 1024)
                    aggregateBackupClient
                    ( modelBDescriptorBoundCleanupRunRepository
                        ( inClusterAuthorityModelBCasAdapter
                            store
                            authority
                            (cleanupRunStoredCodec (1024 * 1024))
                        )
                        coordinate
                    )
            eksDrainIntentRepository =
              modelBEksDrainIntentRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    eksDrainIntentModelBCodec
                )
            eksDrainIntentClient =
              lifecycleAuthorityEksDrainIntentClient eksDrainIntentRepository
            eksDrainReadBackReceiptRepository =
              modelBEksDrainReadBackReceiptRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    eksDrainReadBackReceiptModelBCodec
                )
            eksDrainReadBackReceiptClient =
              lifecycleAuthorityEksDrainReadBackReceiptClient
                eksDrainIntentClient
                eksDrainReadBackReceiptRepository
            awsStackReaderRepository =
              modelBAwsStackReaderRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    awsStackReaderModelBCodec
                )
            awsStackReaderClientFor runId graphDigest =
              lifecycleAuthorityAwsStackReaderClient
                runId
                graphDigest
                awsStackReaderRepository
            awsStackCreationBindingRepository =
              modelBAwsStackCreationBindingRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    awsStackCreationBindingModelBCodec
                )
            -- Sprint 4.84: the admitted-create path is the generation
            -- producer.  It reads the Provider AWS-scope proof back from this
            -- Authority's own admission aggregate, reserves the cycle, and
            -- commits the run-invariant generation before the run-scoped
            -- creation binding, so a later cleanup run has an addressable
            -- record rather than only a surface-and-run-keyed one.
            registeredStackGenerationRepository =
              modelBRegisteredStackGenerationRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    registeredStackGenerationModelBCodec
                )
            stackGenerationCursorRepository =
              modelBStackGenerationCursorRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    stackGenerationCursorModelBCodec
                )
            registeredStackCreationBoundary =
              lifecycleAuthorityRegisteredStackCreationBoundary
                admissionRepository
                ( lifecycleAuthorityProviderAwsScopeReaderInternal
                    admissionRepository
                )
                stackGenerationCursorRepository
                registeredStackGenerationRepository
                awsStackCreationBindingRepository
            -- Sprint 4.84: the consumer half of the same generation, built
            -- from the same retained repositories the producer writes through,
            -- so a cleanup run reads exactly what a creating run committed.
            registeredStackCleanupBoundary =
              lifecycleAuthorityRegisteredStackCleanupBoundary
                ( lifecycleAuthorityProviderAwsScopeReaderInternal
                    admissionRepository
                )
                stackGenerationCursorRepository
                registeredStackGenerationRepository
            ownershipManifestRepository =
              modelBOwnershipManifestRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    ownershipManifestModelBCodec
                )
            controllerOwnerRepository =
              modelBControllerOwnerRepository
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    controllerOwnerModelBCodec
                )
            localRke2HostObservationHandler =
              lifecycleAuthorityLocalRke2HostObservationEndpointHandlerInternal
                localRke2HostObservationRepository
                cleanupRunProvider
            cascadeRetainedSlotHandler =
              lifecycleAuthorityCascadeRetainedSlotEndpointHandlerInternal
                authority
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    cascadeRetainedSlotModelBCodec
                )
            baseAuthenticatedHandler =
              lifecycleAuthorityAdmissionAuthenticatedHandler
                controlPlaneMaximumBodyBytes
                authorityReadiness
                (checkpointAuthorityClusterId authority)
                currentAuthorityTimeMicros
                ( rpcBirthNativeBackupEnvelope
                    (authorityStartupCodec startup)
                    (rpcBirthMarkerCodec authorityScope)
                    birthBackend
                    birthMode
                )
                admissionRepository
                configRepository
                (projectionImportHandler admissionRepository)
                retainedLeaseHandler
                (mkPulumiCheckpointHandler checkpointRepository)
                cleanupRunProvider
            manifestSigner = vaultAuthorityManifestSigner vaultSession
            externalMaterialRepository =
              modelBExternalMaterialIngressRepository
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    ( externalMaterialIngressStateCodec
                        externalMaterialIngressMaximumEncodedBytes
                    )
                )
                (lifecycleAuthorityExternalMaterialIngressCoordinate coordinates)
            externalMaterialReceiptRecovery =
              ExternalMaterialIngressReceiptRecovery $ \now permit -> do
                let permitId =
                      operatorMaterialPermitIdText
                        (signedExternalMaterialPermitId permit)
                    generation =
                      credentialGenerationValue
                        (signedExternalMaterialGeneration permit)
                    observationDeadline =
                      authorityTimeMicros now + 30 * 1000000
                observed <-
                  observeTargetRetainedMaterialSource
                    targetTransport
                    TargetAcmeEab
                    permitId
                    generation
                    observationDeadline
                case observed of
                  Left err -> do
                    writeDiagnosticLine
                      ( "external-material/retained-receipt-recovery target-source="
                          ++ Text.unpack (renderTargetRetainedMaterialSourceClientCause err)
                      )
                    pure (Left "target-source-unavailable")
                  Right (TargetRetainedMaterialSourcePositivelyAbsent absentTarget) -> do
                    writeDiagnosticLine
                      "external-material/retained-receipt-recovery target-source=source-absent"
                    pure $
                      if absentTarget == TargetAcmeEab
                        then Right ExternalMaterialIngressSourcePositivelyAbsent
                        else Left "target-source-target-mismatch"
                  Right (TargetRetainedMaterialSourcePresent source) ->
                    pure $
                      if targetRetainedSourceObservedTarget source /= TargetAcmeEab
                        then Left "target-source-target-mismatch"
                        else
                          if targetRetainedSourceObservedOperationId source /= permitId
                            then Left "target-source-operation-mismatch"
                            else
                              if targetRetainedSourceObservedGeneration source /= generation
                                then Left "target-source-generation-mismatch"
                                else case mkExternalMaterialTargetReceipt
                                  permit
                                  (targetRetainedSourceObservedReceiptRef source)
                                  (targetRetainedSourceObservedCommitment source)
                                  (targetRetainedSourceObservedCiphertextDigest source)
                                  (targetRetainedSourceObservedVaultVersion source) of
                                  Left _ -> Left "target-source-receipt-invalid"
                                  Right receipt ->
                                    Right (ExternalMaterialIngressReceiptRecovered receipt)
            awsAdminRepositoryResolver operationId = do
              coordinate <-
                mapLeft
                  (Text.pack . show)
                  ( mkClusterRetainedCoordinate
                      authority
                      ("authority/aws-admin/" <> operationId)
                  )
              Right
                ( modelBAwsAdminAuthorityRepository
                    ( inClusterAuthorityModelBCasAdapter
                        store
                        authority
                        awsAdminAuthorityStateCodec
                    )
                    coordinate
                )
            awsAdminTargetLifecycle =
              productionAwsAdminPreparedTargetLifecycle
                store
                authority
                admissionRepository
                (lifecycleAuthorityFirstReconcileCoordinate coordinates)
                registeredAgentIdentity
                currentAuthorityTime
                ( productionProveAwsAdminAuthorizedRecovery
                    vaultSession
                )
                (observeAwsAdminCompletedExecutionReceipt vaultSession)
                productionProveAwsAdminAttestedRecovery
            adminActionRepositoryResolver operationId = do
              coordinate <-
                mapLeft
                  (Text.pack . show)
                  ( mkClusterRetainedCoordinate
                      authority
                      ("authority/admin-actions/" <> operationId)
                  )
              Right
                ( modelBAdminActionAuthorityRepository
                    ( inClusterAuthorityModelBCasAdapter
                        store
                        authority
                        (adminActionExecutionStateCodec adminActionStateMaximumEncodedBytes)
                    )
                    coordinate
                )
            adminActionEffectRepositoryResolver operationId = do
              coordinate <-
                mapLeft
                  (Text.pack . show)
                  ( mkClusterRetainedCoordinate
                      authority
                      ("authority/admin-action-effects/" <> operationId)
                  )
              Right
                ( modelBAdminActionEffectRepository
                    ( inClusterAuthorityModelBCasAdapter
                        store
                        authority
                        ( adminActionEffectStateCodec
                            adminActionEffectMaximumEncodedBytes
                        )
                    )
                    coordinate
                )
            adminActionBoundary =
              AdminActionAuthorityBoundary
                { adminActionAuthorityScope = checkpointAuthorityClusterId authority
                , adminActionAuthorityEndpoint = lifecycleAuthorityServiceEndpoint
                , adminActionAuthorityNow = currentAuthorityTime
                , freshAdminActionNonce = freshAdminActionNonceProduction
                , backupAdminActionPermitCore = backupAdminActionCore backupClient
                , adminActionAuthoritySigner = vaultAuthorityManifestSigner vaultSession
                }
            tlsAuthorityRepositoryResolver slot = do
              coordinate <- tlsRetentionAuthorityCoordinate authority slot
              Right
                ( diagnoseTlsRetentionAuthorityRepository
                    ( writeClosedDiagnostic
                        . ("tls-retention/authority-repository failure=" <>)
                        . Text.unpack
                    )
                    ( modelBTlsRetentionAuthorityRepository
                        ( inClusterAuthorityModelBCasAdapter
                            store
                            authority
                            tlsRetentionStateCodec
                        )
                        coordinate
                    )
                )
            tlsWorkflowBoundary =
              TlsRetentionWorkflowAuthorityBoundary runAuthorityTlsWorkflowRequest
             where
              runAuthorityTlsWorkflowRequest request = case request of
                TlsRetentionWorkflowAuthorityRetain substrate scope approval ->
                  runAuthorityTlsWorkflow substrate scope $ \workflow -> do
                    retained <- retainPublicEdgeTlsWorkflow workflow approval
                    case retained of
                      Left failure -> do
                        observeTlsWorkflowFailure failure
                        pure
                          ( TlsRetentionWorkflowAuthorityRefused
                              (classifyTlsRetentionWorkflowFailure failure)
                          )
                      Right TlsWorkflowNothingToRetain ->
                        pure TlsRetentionWorkflowAuthorityNothingToRetain
                      Right (TlsWorkflowRetained _) ->
                        pure TlsRetentionWorkflowAuthorityRetained
                      -- A success, and therefore one the failure diagnostic
                      -- never reaches. The response class is deliberately the
                      -- unchanged retained answer: the skip is a fact about
                      -- this control plane's own store, not a different
                      -- outcome for the caller.
                      Right outcome@(TlsWorkflowRetainedPastUnopenableVersion _ _) -> do
                        observeTlsWorkflowRetainNotice outcome
                        pure TlsRetentionWorkflowAuthorityRetained
                      Right outcome@(TlsWorkflowRetainedReplacingUnopenableVersion _ _) -> do
                        observeTlsWorkflowRetainNotice outcome
                        pure TlsRetentionWorkflowAuthorityRetained
                      -- The committed reference already describes this
                      -- certificate; the notice records that the next version
                      -- was not claimed, because the slot it would have
                      -- claimed was unusable and no failure line will say so.
                      Right outcome@(TlsWorkflowRetainedUnchanged _) -> do
                        observeTlsWorkflowRetainNotice outcome
                        pure TlsRetentionWorkflowAuthorityRetained
                TlsRetentionWorkflowAuthorityRestore substrate scope ->
                  runAuthorityTlsWorkflow substrate scope $ \workflow -> do
                    nowResult <- currentAuthorityTime
                    case nowResult of
                      Left _ ->
                        pure
                          ( TlsRetentionWorkflowAuthorityRefused
                              TlsRetentionWorkflowAuthorityStateUnavailable
                          )
                      Right now -> do
                        restored <-
                          restorePublicEdgeTlsWorkflow
                            workflow
                            (authorityTimeMicros now `div` 1000000)
                        case restored of
                          Left failure -> do
                            observeTlsWorkflowFailure failure
                            pure
                              ( TlsRetentionWorkflowAuthorityRefused
                                  (classifyTlsRetentionWorkflowFailure failure)
                              )
                          Right (TlsWorkflowRestored _) ->
                            pure TlsRetentionWorkflowAuthorityRestored
                          Right TlsWorkflowIssuancePermitted ->
                            pure TlsRetentionWorkflowAuthorityIssuancePermitted

              runAuthorityTlsWorkflow substrate scope action
                | Text.strip substrate /= "home-local" =
                    pure
                      ( TlsRetentionWorkflowAuthorityRefused
                          TlsRetentionWorkflowAuthorityTargetUnsupported
                      )
                | otherwise =
                    case mkTlsRetentionAuthorityClient
                      localAuthorityTransport
                      substrate
                      scope of
                      Left _ ->
                        pure
                          ( TlsRetentionWorkflowAuthorityRefused
                              TlsRetentionWorkflowAuthoritySlotInvalid
                          )
                      Right authorityClient ->
                        action
                          TlsRetentionWorkflow
                            { tlsWorkflowAuthority = authorityClient
                            , tlsWorkflowAdapter =
                                tlsRetentionClientWithTransport tlsRetentionTransport
                            , tlsWorkflowRetainedHomeAgent =
                                tlsTargetAgentClientWithTransport targetOneShotTransport
                            , tlsWorkflowSelectedAgent =
                                tlsTargetAgentClientWithTransport targetOneShotTransport
                            }

              observeTlsWorkflowFailure failure =
                writeClosedDiagnostic
                  ( "tls-retention/workflow failure="
                      <> Text.unpack (renderTlsWorkflowFailureCause failure)
                  )

              observeTlsWorkflowRetainNotice outcome =
                writeClosedDiagnostic
                  ( "tls-retention/workflow notice="
                      <> Text.unpack (renderTlsWorkflowRetainCause outcome)
                  )
            retainedSesSmtpRepository =
              modelBRetainedMaterialRepository
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    (retainedMaterialModelBCodec SRetainedSesSmtpMaterial)
                )
                (lifecycleAuthorityRetainedSesSmtpCoordinate coordinates)
            retainedAcmeEabRepository =
              modelBRetainedMaterialRepository
                ( inClusterAuthorityModelBCasAdapter
                    store
                    authority
                    (retainedMaterialModelBCodec SRetainedAcmeEabMaterial)
                )
                (lifecycleAuthorityRetainedAcmeEabCoordinate coordinates)
        synchronized <- birthAuthenticationEpoch
        rpcSignerResult <- birthClientSigner
        signerResult <- readAuthorityManifestPublicKey manifestSigner
        pure $ do
          _ <-
            mapLeft
              (const LifecycleAuthorityInterpreterAdmissionRead)
              synchronized
          runtimeRpcSigner <-
            mapLeft (const LifecycleAuthorityInterpreterRpcSigner) rpcSignerResult
          (_, manifestPublicKey) <-
            mapLeft
              (const LifecycleAuthorityInterpreterManifestSignerRead)
              signerResult
          targetWorkerImage <-
            mapLeft
              (const LifecycleAuthorityInterpreterTargetWorkerImage)
              (mkTargetWorkerImageDigest (targetAgentRolloutDigest registeredAgentIdentity))
          let signerDigest = manifestPublicKeyDigest manifestPublicKey
              retainedTargetObserver lane target = do
                observed <-
                  observeRegisteredTargetMaterial
                    (retainedLaneMaterialClient lane)
                    target
                pure $ case observed of
                  Left err -> Left (Text.take 256 (Text.pack (show err)))
                  Right Nothing -> Right Nothing
                  Right (Just metadata) ->
                    Just
                      <$> targetWorkerReceiptFromMaterialObservation target metadata
              retainedTargetBoundary =
                productionTargetMaterializationBoundary
                  (controlPlaneVaultAddress vaultConfig)
                  (controlPlaneVaultAuthPath vaultConfig)
                  targetSecretControllerAuditorVaultRole
                  (readProjectedServiceAccountJwt lifecycleAuthorityTargetControllerTokenFile)
                  TargetWorkerJobConnection
                    { targetWorkerJobEnvironment = Nothing
                    , targetWorkerJobWorkingDirectory = "/opt/build"
                    , targetWorkerJobImageRepository =
                        "127.0.0.1:30080/prodbox/prodbox-runtime"
                    , targetWorkerJobMaximumRuntimeSeconds =
                        TargetWorkerBudget.targetWorkerMaximumRuntimeSeconds
                    }
                  (targetIntentAuthorityClient localAuthorityTransport)
                  currentAuthorityTime
              -- Sprint 7.47: membership of a delivery target is a lookup in the
              -- registered-agent set. Production registers only the home agent, so
              -- this admits exactly the identity the comparison it replaced did.
              retainedDeliveryRegistry =
                homeTargetEpochAgentRegistry registeredAgentIdentity targetTransport
              -- Home is the only wired lane. A second substrate adds a case here,
              -- supplying its own observer client, rewrap client and boundary.
              retainedDeliveryLaneFor substrate = case substrate of
                CutoverHome ->
                  Just
                    RetainedDeliveryLane
                      { retainedLaneMaterialClient = targetMaterialClient targetTransport
                      , retainedLaneRewrapClient =
                          targetRetainedMaterialRewrapClient targetOneShotTransport
                      , retainedLaneMaterializationBoundary = retainedTargetBoundary
                      }
                _ -> Nothing
              deliverSesSmtpTo deliveryAgent lane now source request =
                case mkCrossClusterDurableCoordinate
                  authority
                  ( "retained-material/delivery/"
                      <> retainedMaterialSchemaToken SRetainedSesSmtpMaterial
                      <> "/"
                      <> retainedMaterialTargetText (retainedDeliveryRequestTarget request)
                  ) of
                  Left err -> pure (Left (Text.pack (show err)))
                  Right outboxCoordinate -> do
                    sourceReady <-
                      observeRetainedDeliveryStage
                        "source-current"
                        ( ensureRetainedMaterialCurrentSource
                            retainedSesSmtpRepository
                            now
                            source
                        )
                    case sourceReady of
                      Left detail -> pure (Left detail)
                      Right () ->
                        coordinateRetainedMaterialDelivery
                          ( modelBRetainedMaterialRepository
                              ( inClusterAuthorityModelBCasAdapter
                                  store
                                  authority
                                  (retainedMaterialModelBCodec SRetainedSesSmtpMaterial)
                              )
                              outboxCoordinate
                          )
                          now
                          source
                          request
                          (\_ -> observeRetainedDeliveryStage "sink-observe" (retainedTargetObserver lane TargetSesSmtp))
                          ( \keyPair intent ->
                              observeRetainedDeliveryStage "materialize" $
                                fmap retainedMaterialDeliveryTargetReceipt
                                  <$> productionRetainedMaterialDeliveryWithKeyPair
                                    SRetainedSesSmtpMaterial
                                    (retainedLaneMaterializationBoundary lane)
                                    (retainedLaneRewrapClient lane)
                                    deliveryAgent
                                    targetWorkerImage
                                    now
                                    keyPair
                                    source
                                    intent
                          )
              deliverAcmeEabTo deliveryAgent lane now source request =
                case mkCrossClusterDurableCoordinate
                  authority
                  ( "retained-material/delivery/"
                      <> retainedMaterialSchemaToken SRetainedAcmeEabMaterial
                      <> "/"
                      <> retainedMaterialTargetText (retainedDeliveryRequestTarget request)
                  ) of
                  Left err -> pure (Left (Text.pack (show err)))
                  Right outboxCoordinate -> do
                    sourceReady <-
                      observeRetainedDeliveryStage
                        "source-current"
                        ( ensureRetainedMaterialCurrentSource
                            retainedAcmeEabRepository
                            now
                            source
                        )
                    case sourceReady of
                      Left detail -> pure (Left detail)
                      Right () ->
                        coordinateRetainedMaterialDelivery
                          ( modelBRetainedMaterialRepository
                              ( inClusterAuthorityModelBCasAdapter
                                  store
                                  authority
                                  (retainedMaterialModelBCodec SRetainedAcmeEabMaterial)
                              )
                              outboxCoordinate
                          )
                          now
                          source
                          request
                          (\_ -> observeRetainedDeliveryStage "sink-observe" (retainedTargetObserver lane TargetAcmeEab))
                          ( \keyPair intent ->
                              observeRetainedDeliveryStage "materialize" $
                                fmap retainedMaterialDeliveryTargetReceipt
                                  <$> productionRetainedMaterialDeliveryWithKeyPair
                                    SRetainedAcmeEabMaterial
                                    (retainedLaneMaterializationBoundary lane)
                                    (retainedLaneRewrapClient lane)
                                    deliveryAgent
                                    targetWorkerImage
                                    now
                                    keyPair
                                    source
                                    intent
                          )
              retainedDeliveryBoundary =
                withRetainedDeliveryRefusalLog observeRetainedDeliveryRefusal $
                  RetainedMaterialDeliveryBoundary
                    { deliverRetainedSesSmtp = \now source request ->
                        withRegisteredDeliveryAgent
                          retainedDeliveryRegistry
                          retainedDeliveryLaneFor
                          (retainedDeliveryRequestTarget request)
                          (\deliveryAgent lane -> deliverSesSmtpTo deliveryAgent lane now source request)
                    , deliverRetainedAcmeEab = \now source request ->
                        withRegisteredDeliveryAgent
                          retainedDeliveryRegistry
                          retainedDeliveryLaneFor
                          (retainedDeliveryRequestTarget request)
                          (\deliveryAgent lane -> deliverAcmeEabTo deliveryAgent lane now source request)
                    }
              manifestRepository =
                modelBDecommissionCommitRepository
                  ( inClusterAuthorityModelBCasAdapter
                      store
                      authority
                      ( decommissionManifestCodec
                          decommissionManifestMaximumEncodedBytes
                          signerDigest
                      )
                  )
                  (lifecycleAuthorityDecommissionManifestCoordinate coordinates)
              (exportRepository, stopRepository) =
                authorityDecommissionRepositories
                  lifecycleAuthorityDecommissionCasAttempts
                  admissionRepository
                  manifestRepository
                  ( \localDataDisposition ->
                      discoverProductionDecommissionPlan
                        localDataDisposition
                        targetTransport
                  )
              externalMaterialHandler =
                externalMaterialIngressAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  lifecycleAuthorityExternalMaterialCasAttempts
                  currentAuthorityTime
                  noRoleReadinessContribution
                  externalMaterialRepository
                  externalMaterialReceiptRecovery
                  manifestSigner
                  ( lifecycleAuthorityEksDrainIntentAuthenticatedHandler
                      eksDrainIntentClient
                      ( lifecycleAuthorityEksDrainReadBackReceiptAuthenticatedHandler
                          eksDrainReadBackReceiptClient
                          ( lifecycleAuthorityAwsStackReaderAuthenticatedHandler
                              awsStackReaderClientFor
                              ( lifecycleAuthorityAwsStackCreationBindingAuthenticatedHandler
                                  registeredStackCreationBoundary
                                  registeredStackCleanupBoundary
                                  awsStackCreationBindingRepository
                                  ( lifecycleAuthorityOwnershipManifestAuthenticatedHandler
                                      ownershipManifestRepository
                                      ( lifecycleAuthorityControllerOwnerAuthenticatedHandler
                                          controllerOwnerRepository
                                          ( lifecycleAuthorityLocalRke2HostObservationAuthenticatedHandler
                                              localRke2HostObservationHandler
                                              ( lifecycleAuthorityCascadeRetainedSlotAuthenticatedHandler
                                                  cascadeRetainedSlotHandler
                                                  baseAuthenticatedHandler
                                              )
                                          )
                                      )
                                  )
                              )
                          )
                      )
                  )
              providerHandler =
                authorityProviderDispatchAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  AuthorityProviderDispatchBoundary
                    { authorityProviderAdmissionRepository = admissionRepository
                    , authorityProviderDispatchScope = authorityScope
                    , authorityProviderSigningCapability = runtimeRpcSigner
                    , authorityProviderNow = currentAuthorityTime
                    , authorityProviderIntentLifetime = providerIntentLifetime
                    , authorityProviderRevision =
                        pure (mkProviderRevision 1)
                    , authorityProviderWorkerDispatch =
                        fmap (mapLeft renderProviderWorkerClientError)
                          . dispatchProviderCommittedIntent providerTransport
                    }
                  (authorityProviderScopeObservationAuthenticatedHandler admissionRepository externalMaterialHandler)
              awsAdminHandler =
                awsAdminProvisionerAuthenticatedHandler
                  awsAdminProvisionerMaximumBytes
                  noRoleReadinessContribution
                  currentAuthorityTime
                  awsAdminRepositoryResolver
                  awsAdminTargetLifecycle
                  ( providerCredentialMutationBoundary
                      admissionRepository
                      awsAdminRepositoryResolver
                      cleanupProgramDescriptorClient
                      descriptorBoundCleanupRunRepositoryForId
                      aggregateBackupClient
                      (targetMaterialClient targetTransport)
                      ( ProviderCredentialParentRecoveryBoundary
                          currentAuthorityTime
                          (observeAwsAdminCompletedExecutionReceipt vaultSession)
                          productionObserveExpiredAwsAdminAttemptAbsence
                          productionObserveCredentialWorkerQuiescence
                      )
                  )
                  backupRetirementBoundary
                  manifestSigner
                  providerHandler
              backupRetirementBoundary =
                AwsAdminBackupRetirementBoundary
                  { admitAwsAdminBackupRetirement =
                      reserveRetainedBackupDeletion
                        (checkpointAuthorityClusterId authority)
                        admissionRepository
                        awsAdminRepositoryResolver
                        observeBackupTarget
                        productionObserveAuthorityBackupWriter
                  , admitAwsAdminLegacyBackupRetirement =
                      reserveRetainedLegacyBackupDeletion
                        (checkpointAuthorityClusterId authority)
                        admissionRepository
                        awsAdminRepositoryResolver
                        observeBackupTarget
                        productionObserveAuthorityBackupWriter
                        (observeCompletedAwsAdminCreationKey vaultSession)
                  , confirmAwsAdminBackupWriterSettlement = confirmRetainedBackupWriterSettlement admissionRepository
                  , validateAwsAdminBackupRetirement = \intent -> do
                      observed <- readAuthorityAdmission admissionRepository
                      case observed of
                        Left detail -> pure (Left detail)
                        Right snapshot -> do
                          validated <-
                            validateRetainedBackupRetirementIntent
                              (checkpointAuthorityClusterId authority)
                              awsAdminRepositoryResolver
                              (authorityAdmissionSnapshotState snapshot)
                              intent
                          case validated of
                            Left detail -> pure (Left detail)
                            Right () -> do
                              provider <- observeProviderTarget
                              case provider of
                                Left detail -> pure (Left detail)
                                Right (Just _) -> pure (Left "the Lifecycle-provider Target is still present")
                                Right Nothing -> productionObserveAuthorityBackupWriterAbsence
                  , settleAwsAdminBackupRetirement = \permit receipt -> do
                      provider <- observeProviderTarget
                      case provider of
                        Left detail -> pure (Left detail)
                        Right (Just _) -> pure (Left "the Lifecycle-provider Target is still present")
                        Right Nothing ->
                          settleRetainedBackupAccess admissionRepository observeBackupTarget permit receipt
                  }
              observeBackupTarget =
                fmap (mapLeft (Text.pack . show)) $
                  observeRegisteredTargetMaterial
                    (targetMaterialClient targetTransport)
                    (TargetAwsCredential AwsAuthorityBackupStore)
              observeProviderTarget =
                fmap (mapLeft (Text.pack . show)) $
                  observeRegisteredTargetMaterial
                    (targetMaterialClient targetTransport)
                    (TargetAwsCredential AwsLifecycleProvider)
              adminActionHandler =
                adminActionAuthenticatedHandler
                  adminActionEndpointMaximumBytes
                  noRoleReadinessContribution
                  adminActionRepositoryResolver
                  adminActionBoundary
                  awsAdminHandler
              adminActionExecutionHandler =
                lifecycleAuthorityAdminActionExecutionAuthenticatedHandler
                  adminActionAuthorityExecutionMaximumBytes
                  ( adminActionExecutionBoundaryForCaller
                      admissionRepository
                      checkpointRepository
                      manifestSigner
                      (checkpointAuthorityClusterId authority)
                  )
                  adminActionEffectRepositoryResolver
                  adminActionRepositoryResolver
                  adminActionHandler
              decommissionHandler =
                lifecycleAuthorityDecommissionAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  ( LifecycleAuthorityDecommissionProvisioned
                      exportRepository
                      manifestSigner
                      signerDigest
                      stopRepository
                  )
                  adminActionExecutionHandler
              tlsAuthenticatedHandler =
                lifecycleAuthorityTlsRetentionAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  tlsAuthorityRepositoryResolver
                  decommissionHandler
              tlsWorkflowHandler =
                lifecycleAuthorityTlsRetentionWorkflowAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  tlsWorkflowBoundary
                  tlsAuthenticatedHandler
              targetIntentBoundary =
                productionTargetIntentIssuerBoundary
                  store
                  authority
                  registeredAgentIdentity
                  admissionRepository
                  (lifecycleAuthorityFirstReconcileCoordinate coordinates)
                  currentAuthorityTime
                  manifestSigner
                  (Text.pack (runtimeRoleName LifecycleAuthorityRuntime))
                  (targetAuthorityTrustClient targetTransport)
              handoffHandler =
                bootstrapHandoffAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  (vaultBootstrapHandoffRepository vaultSession noRoleReadinessContribution)
                  tlsWorkflowHandler
              federationBoundary =
                FederationRegistrationBoundary
                  { resolveFederationRegistrationRepository = \operationDigest -> do
                      coordinate <-
                        mapLeft
                          (Text.pack . show)
                          ( mkClusterRetainedCoordinate
                              authority
                              ( "authority/federation-registration/"
                                  <> renderArtifactDigest
                                    operationDigest
                              )
                          )
                      Right
                        ( modelBFederationRegistrationRepository
                            ( inClusterAuthorityModelBCasAdapter
                                store
                                authority
                                ( federationRegistrationStateCodec
                                    federationRegistrationMaximumBytes
                                )
                            )
                            coordinate
                            noRoleReadinessContribution
                        )
                  , prepareFederationParentEnvelope = \_ _ ->
                      pure (Left "federation parent-envelope worker is not installed")
                  , completeFederationParentBootstrap = \_ _ ->
                      pure (Left "federation parent bootstrap-custody worker is not installed")
                  , commitFederationRegistrationTarget = \selectedAgent intent ->
                      if selectedAgent /= registeredAgentIdentity
                        then pure (Left "selected parent Target Agent identity differs from the registered rollout")
                        else
                          fmap
                            (mapLeft (Text.pack . show))
                            ( BootstrapCustody.commitChildCustody
                                (BootstrapCustody.bootstrapCustodyClient targetOneShotTransport)
                                intent
                            )
                  , federationRegistrationBoundaryReadiness = noRoleReadinessContribution
                  }
              federationHandler =
                federationRegistrationAuthenticatedHandler
                  federationRegistrationMaximumBytes
                  federationBoundary
                  handoffHandler
              retainedDeliveryHandler =
                retainedMaterialDeliveryAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  currentAuthorityTime
                  retainedDeliveryBoundary
                  federationHandler
              authenticatedHandler =
                targetIntentIssueAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  targetIntentBoundary
                  retainedDeliveryHandler
          case recoveryPlaneObserverResult of
            Left _ -> Left LifecycleAuthorityInterpreterRecoveryPlaneObserver
            Right recoveryPlaneObserver ->
              let recoveryPlaneRepository =
                    modelBRecoveryPlaneRepository
                      authority
                      ( inClusterAuthorityModelBCasAdapter
                          store
                          authority
                          recoveryPlaneModelBCodecInternal
                      )
                  recoveryPlaneInterpreter =
                    recoveryPlaneAuthorityReadBackInterpreterInternal
                      recoveryPlaneRepository
                      recoveryPlaneObserver
                  recoveryPlaneHandler =
                    lifecycleAuthorityRecoveryPlaneEndpointHandlerInternal
                      recoveryPlaneInterpreter
                      cleanupRunProvider
                  completeAuthenticatedHandler =
                    lifecycleAuthorityRecoveryPlaneAuthenticatedHandler
                      recoveryPlaneHandler
                      authenticatedHandler
                  verifiedHandler verified = do
                    peer <-
                      authorityPeerContextVerifiedHandler
                        authorityScope
                        (vaultAuthorityPeerContextInterpreter vaultSession currentAuthorityTime)
                        verified
                    case peer of
                      Just response -> pure (Just response)
                      Nothing -> do
                        birth <- rpcBirthVerifiedHandler authorityScope birthMode birthBackend verified
                        case birth of
                          Just response -> pure (Just response)
                          Nothing ->
                            epochBindingReadbackVerifiedHandler
                              controlPlaneMaximumBodyBytes
                              authorityScope
                              currentAuthorityTime
                              (vaultEpochAuthenticationBackend vaultSession)
                              ( vaultTargetEpochBindingInterpreter
                                  vaultSession
                                  currentAuthorityTime
                                  (homeTargetEpochAgentRegistry registeredAgentIdentity targetTransport)
                              )
                              admissionRepository
                              verified
               in mapLeft
                    (const LifecycleAuthorityInterpreterAuthenticatedRuntimeInstall)
                    ( fmap
                        ( \installed ->
                            ( rpcBirthOwnBindingInterpreter
                                authorityScope
                                birthMode
                                (rpcBirthReadInterpreter (rpcBirthNativeInterpreter birthBackend))
                                installed
                            , readinessObserver
                            )
                        )
                        ( installAuthenticatedRuntimeInterpreterWithVerifiedHandler
                            isRuntimeFreshObservation
                            verifiedHandler
                            LifecycleAuthorityRuntime
                            runtimeInputs
                            completeAuthenticatedHandler
                        )
                    )
 where
  authority = lifecycleCheckpointAuthority coordinates
  discoverProductionDecommissionPlan localDataDisposition targetTransport = do
    inventoryResult <- requestTargetDecommissionInventory targetTransport
    pure $ do
      inventory <- inventoryResult
      let authorityIdentity = checkpointAuthorityClusterId authority
          targetIdentity = targetDecommissionInventoryReference inventory
      if targetIdentity /= authorityIdentity
        then
          Left
            ( "Target Secret Agent decommission identity mismatch: authority="
                <> authorityIdentity
                <> ", target="
                <> targetIdentity
            )
        else
          mapLeft
            (Text.pack . show)
            ( mkDecommissionManifest
                authorityIdentity
                ( productionDecommissionPlanNodes
                    localDataDisposition
                    ( maybe
                        []
                        (\generation -> [TargetGeneration targetIdentity generation])
                        (targetDecommissionInventoryGeneration inventory)
                    )
                )
            )
  resolveInitialAdmission registeredClients =
    case projectionImportRegistrationCoordinate authority of
      Left _ -> pure (Left LifecycleAuthorityInitialAdmissionRegistrationCoordinate)
      Right registrationCoordinate -> do
        observed <- modelBObserve registrationAdapter registrationCoordinate
        pure $ do
          mode <- lifecycleAuthorityInitialAdmissionModeFromRegistration observed
          case mode of
            AuthorityCleanInstallStartup ->
              mapLeft
                (const LifecycleAuthorityInitialAdmissionCleanInstall)
                ( initialCleanInstallAuthorityWithRegisteredClients
                    lifecycleAuthoritySubmissionCapacity
                    lifecycleAuthorityRetainedSubmissionCapacity
                    registeredClients
                )
            AuthorityMigrationStartup ->
              mapLeft
                (const LifecycleAuthorityInitialAdmissionMigration)
                ( initialMigratingAuthorityWithRegisteredClients
                    lifecycleAuthoritySubmissionCapacity
                    lifecycleAuthorityRetainedSubmissionCapacity
                    registeredClients
                )
  projectionImportHandler admissionRepository =
    resolvingProjectionImportHandler
      (resolveProjectionImportHandler admissionRepository)
  retainedLeaseHandler =
    resolvingRetainedSesLeaseHandler resolveRetainedLeaseHandler
  resolveRetainedLeaseHandler =
    case projectionImportRegistrationCoordinate authority of
      Left err -> pure (Left (Text.pack (show err)))
      Right registrationCoordinate -> do
        registrationObservation <-
          modelBObserve registrationAdapter registrationCoordinate
        pure $ case registrationObservation of
          ModelBMissing ->
            Left "retained SES lease registration is absent"
          ModelBCorrupt detail ->
            Left ("retained SES lease registration is corrupt: " <> detail)
          ModelBEndpointUnready detail ->
            Left ("retained SES lease registration is not ready: " <> detail)
          ModelBUnobservable detail ->
            Left ("retained SES lease registration is unobservable: " <> detail)
          ModelBObserved _ registration ->
            mapLeft
              (Text.pack . show)
              ( mkRetainedSesLeaseHandler
                  controlPlaneMaximumBodyBytes
                  defaultSesLeasePolicy
                  authority
                  (projectionImportRegistrationLeaseKey registration)
                  retainedLeaseAdapter
              )
  resolveProjectionImportHandler admissionRepository =
    case ( projectionImportRegistrationCoordinate authority
         , legacyProjectionAuthority authority
         ) of
      (Left err, _) -> pure (Left (Text.pack (show err)))
      (_, Left err) -> pure (Left (Text.pack (show err)))
      (Right registrationCoordinate, Right legacyAuthority) -> do
        registrationObservation <-
          modelBObserve registrationAdapter registrationCoordinate
        pure $ case registrationObservation of
          ModelBMissing ->
            Left "legacy projection import registration is absent"
          ModelBCorrupt detail ->
            Left ("legacy projection import registration is corrupt: " <> detail)
          ModelBEndpointUnready detail ->
            Left ("legacy projection import registration is not ready: " <> detail)
          ModelBUnobservable detail ->
            Left ("legacy projection import registration is unobservable: " <> detail)
          ModelBObserved _ registration ->
            buildProjectionImportHandler admissionRepository legacyAuthority registration
  registrationAdapter =
    inClusterAuthorityModelBCasAdapter
      store
      authority
      (projectionImportRegistrationModelBCodec (checkpointAuthorityClusterId authority))
  retainedLeaseAdapter =
    inClusterAuthorityModelBCasAdapter
      store
      authority
      (retainedSesLeaseModelBCodec defaultSesLeasePolicy)
  buildProjectionImportHandler admissionRepository legacyAuthority registration = do
    production <-
      mapLeft
        (Text.pack . show)
        ( productionProjectionImportFromRegistration
            legacyAuthority
            authority
            defaultSesLeasePolicy
            registration
        )
    let transport = inClusterAuthorityTransport store
    pure
      ( mkProjectionImportHandlerWithApplicator
          controlPlaneMaximumBodyBytes
          (productionProjectionImportCodecConfig production)
          (authorityAdmissionMigrationImportApplicator admissionRepository)
          (productionLegacyProjectionSource transport production)
          (productionProjectionImportTarget transport production)
      )

adminActionExecutionBoundaryForCaller
  :: AuthorityAdmissionRepository IO revision
  -> PulumiCheckpointRepository IO
  -> AuthorityManifestSigner IO
  -> Text
  -> VerifiedCallerSlot
  -> AdminActionAuthorityExecutionBoundary IO
adminActionExecutionBoundaryForCaller
  admissionRepository
  checkpointRepository
  signer
  authorityScope
  callerSlot =
    AdminActionAuthorityExecutionBoundary
      { adminExecutionAuthoritySigner = signer
      , adminExecutionCurrentTime = currentAuthorityTime
      , adminExecutionLocalAuthorityScope = authorityScope
      , adminExecutionLocalAuthorityEndpoint = lifecycleAuthorityServiceEndpoint
      , adminExecutionLegacyDestination =
          AdminLegacyDestinationBoundary
            { observeAdminLegacyDestination = \_ ->
                observeAdminMigrationCheckpoint checkpointRepository callerSlot
            , publishAdminLegacySource = \_ adminOperationId sourceBytes ->
                publishAdminMigrationCheckpoint
                  admissionRepository
                  checkpointRepository
                  callerSlot
                  adminOperationId
                  sourceBytes
            }
      }

observeAdminMigrationCheckpoint
  :: PulumiCheckpointRepository IO
  -> VerifiedCallerSlot
  -> IO AdminLegacyDestinationObservation
observeAdminMigrationCheckpoint repository callerSlot =
  case registeredPulumiCheckpointByName "aws-ses" of
    Left err -> pure (AdminLegacyDestinationCorrupt (Text.pack (show err)))
    Right registered -> do
      observed <- observeRegisteredPulumiCheckpoint repository callerSlot registered
      pure $ case observed of
        PulumiCheckpointMissing -> AdminLegacyDestinationMissing
        PulumiCheckpointCurrent checkpoint ->
          let digest =
                pulumiCheckpointDigestText (canonicalPulumiCheckpointDigest checkpoint)
           in AdminLegacyDestinationCurrent digest (adminMigrationCheckpointReference digest)
        PulumiCheckpointCorrupt detail -> AdminLegacyDestinationCorrupt detail
        PulumiCheckpointCorruptAt _ detail -> AdminLegacyDestinationCorrupt detail
        PulumiCheckpointEndpointUnready detail ->
          AdminLegacyDestinationUnavailable detail
        PulumiCheckpointUnobservable detail ->
          AdminLegacyDestinationUnavailable detail

publishAdminMigrationCheckpoint
  :: AuthorityAdmissionRepository IO revision
  -> PulumiCheckpointRepository IO
  -> VerifiedCallerSlot
  -> Text
  -> ByteString.ByteString
  -> IO AdminLegacyDestinationPublication
publishAdminMigrationCheckpoint
  admissionRepository
  checkpointRepository
  callerSlot
  adminOperationId
  sourceBytes = do
    environment <- getEnvironment
    canonicalized <-
      canonicalizeLegacyPulumiCheckpoint
        LegacyPulumiBackend
          { legacyPulumiProjectDir = "pulumi/aws-ses"
          , legacyPulumiEnvironment = environment
          , legacyPulumiStackName = "aws-ses"
          }
        (PulumiStackRef "prodbox-aws-ses" "aws-ses")
        sourceBytes
    case canonicalized of
      Left err ->
        pure
          ( AdminLegacyDestinationPublicationRefused
              ("legacy checkpoint conversion refused: " <> Text.pack (renderEncryptedBackendError err))
          )
      Right checkpoint ->
        publishCanonical checkpoint
   where
    publishCanonical checkpoint =
      case registeredPulumiCheckpointByName "aws-ses" of
        Left err ->
          pure (AdminLegacyDestinationPublicationRefused (Text.pack (show err)))
        Right registered -> do
          let candidateDigest = canonicalPulumiCheckpointDigest checkpoint
              candidateText = pulumiCheckpointDigestText candidateDigest
          observed <- observeRegisteredPulumiCheckpoint checkpointRepository callerSlot registered
          case observed of
            PulumiCheckpointCurrent current
              | canonicalPulumiCheckpointDigest current == candidateDigest ->
                  pure
                    ( AdminLegacyDestinationAlreadyCurrent
                        candidateText
                        (adminMigrationCheckpointReference candidateText)
                    )
              | otherwise ->
                  pure
                    ( AdminLegacyDestinationPublicationRefused
                        "registered aws-ses checkpoint already has a different digest"
                    )
            PulumiCheckpointMissing -> do
              admitted <-
                submitAdminMigrationOperation
                  admissionRepository
                  callerSlot
                  adminOperationId
                  candidateText
              case admitted of
                Left detail ->
                  pure (AdminLegacyDestinationPublicationUnavailable detail)
                Right operation -> do
                  published <-
                    publishRegisteredPulumiCheckpoint
                      checkpointRepository
                      callerSlot
                      PulumiCheckpointMutationTicket
                        { pulumiCheckpointTicketOperation = operation
                        , pulumiCheckpointTicketExpectedDigest = Nothing
                        }
                      registered
                      checkpoint
                  pure $ case published of
                    PulumiCheckpointPublished digest ->
                      publicationResult AdminLegacyDestinationPublished digest
                    PulumiCheckpointAlreadyCurrent digest ->
                      publicationResult AdminLegacyDestinationAlreadyCurrent digest
                    PulumiCheckpointPublicationConflict _ ->
                      AdminLegacyDestinationPublicationRefused
                        "registered aws-ses checkpoint publication conflicted"
                    PulumiCheckpointPublicationRefused detail ->
                      AdminLegacyDestinationPublicationRefused detail
                    PulumiCheckpointPublicationUnavailable detail ->
                      AdminLegacyDestinationPublicationUnavailable detail
            PulumiCheckpointCorrupt detail ->
              pure (AdminLegacyDestinationPublicationRefused detail)
            PulumiCheckpointCorruptAt _ detail ->
              pure (AdminLegacyDestinationPublicationRefused detail)
            PulumiCheckpointEndpointUnready detail ->
              pure (AdminLegacyDestinationPublicationUnavailable detail)
            PulumiCheckpointUnobservable detail ->
              pure (AdminLegacyDestinationPublicationUnavailable detail)
    publicationResult constructor digest =
      let digestText = pulumiCheckpointDigestText digest
       in constructor digestText (adminMigrationCheckpointReference digestText)

submitAdminMigrationOperation
  :: AuthorityAdmissionRepository IO revision
  -> VerifiedCallerSlot
  -> Text
  -> Text
  -> IO (Either Text OperationId)
submitAdminMigrationOperation repository callerSlot operationId candidateDigest =
  case mkClientSubmissionKey ("admin-migrate-" <> fingerprint) of
    Left err -> pure (Left (Text.pack (show err)))
    Right submissionKey -> do
      submitted <-
        serveAuthorityOperationSubmit
          repository
          callerSlot
          submissionKey
          (RequestDigest ("sha256-" <> fingerprint))
      pure $ case submitted of
        AuthorityOperationSubmitDecided
          (AuthorityRegisteredSubmissionDecided decision) -> case decision of
            RegisteredSubmissionAccepted operation -> Right operation
            RegisteredSubmissionDuplicate operation -> Right operation
            other -> Left ("admin migration operation refused: " <> Text.pack (show other))
        AuthorityOperationSubmitDecided decision ->
          Left ("admin migration operation refused: " <> Text.pack (show decision))
        AuthorityOperationSubmitReadFailed detail -> Left detail
        AuthorityOperationSubmitWriteFailed detail -> Left detail
        AuthorityOperationSubmitBadRequest _ ->
          Left "admin migration operation identity was rejected"
        AuthorityOperationSubmitInvalidField _ ->
          Left "admin migration operation identity was invalid"
 where
  fingerprint =
    TextEncoding.decodeUtf8
      ( hexSha256
          ( TextEncoding.encodeUtf8
              ( "admin-action-migration-v1\NUL"
                  <> operationId
                  <> "\NUL"
                  <> candidateDigest
              )
          )
      )

adminMigrationCheckpointReference :: Text -> Text
adminMigrationCheckpointReference digest = "aws-ses:sha256-" <> digest

lifecycleAuthorityAuthenticationMetadataMaximumBytes :: Int
lifecycleAuthorityAuthenticationMetadataMaximumBytes = 1024

lifecycleAuthorityAuthenticatedFrameMaximumBytes :: Int
lifecycleAuthorityAuthenticatedFrameMaximumBytes = 100 * 1024 * 1024

lifecycleAuthoritySignedEnvelopeMaximumBytes :: Int
lifecycleAuthoritySignedEnvelopeMaximumBytes =
  lifecycleAuthorityAuthenticatedFrameMaximumBytes - 4096

lifecycleAuthorityAuthenticationLifetimeMicros :: Natural
lifecycleAuthorityAuthenticationLifetimeMicros = 5 * 60 * 1000000

-- | Only the Provider capability lane needs to contain a finite child-action
-- schedule. Other control-plane clients retain 'defaultHttpConfig'.
lifecycleAuthorityProviderHttpConfig :: HttpConfig
lifecycleAuthorityProviderHttpConfig =
  defaultHttpConfig
    { httpRequestTimeoutMicros =
        ProviderWorkerBudget.providerWorkerResponseTimeoutMicros
    }

-- | Ordinary Target observations remain on the generic short request budget.
lifecycleAuthorityTargetObservationHttpConfig :: HttpConfig
lifecycleAuthorityTargetObservationHttpConfig = defaultHttpConfig

-- | Only Target routes which run an attested one-shot worker need to contain
-- the operation authorization lifetime and its terminal response overhead.
lifecycleAuthorityTargetOneShotHttpConfig :: HttpConfig
lifecycleAuthorityTargetOneShotHttpConfig =
  defaultHttpConfig
    { httpRequestTimeoutMicros =
        TargetWorkerBudget.targetOneShotResponseTimeoutMicros
    }

lifecycleAuthorityReplayClockSkewMicros :: Natural
lifecycleAuthorityReplayClockSkewMicros = 60 * 1000000

lifecycleAuthorityFirstReconcileRequestMaximum :: Natural
lifecycleAuthorityFirstReconcileRequestMaximum =
  initialAdmissionRequests
    + genesisProvisionerRequests
    + genesisReceiptRequests
    + remainingMemberCount * requestsPerRemainingMember
    + finalContinuationObservation
    + firstReconcileRecoveryRequests
 where
  initialAdmissionRequests = 3
  genesisProvisionerRequests = 5
  genesisReceiptRequests = 5
  remainingMemberCount = fromIntegral (firstReconcileHardMaximum - 1)
  requestsPerRemainingMember = 6
  finalContinuationObservation = 1
  -- Marker observe/settle; one reserved-operation lookup with both observation
  -- forms; three recovery-view reads; and at most three seven-RPC coordinations
  -- (resume, revoke, reinstall), including worker Target-intent issuance and
  -- lost-completion recovery. Each ordinary member also has one lost reply.
  firstReconcileRecoveryRequests =
    2 + 3 + 3 + 3 * 7 + fromIntegral firstReconcileHardMaximum

lifecycleAuthorityReconcileAttemptRequestMaximum :: Natural
lifecycleAuthorityReconcileAttemptRequestMaximum =
  lifecycleAuthorityFirstReconcileRequestMaximum
    + inForceConfigTransitionRequests
 where
  -- Observe the current generation, propose/read back that exact generation,
  -- freshly observe it while reconciling the Authority-bound retained-root
  -- marker, then load the in-force projection as the final transition barrier.
  inForceConfigTransitionRequests = 4

-- | The complete caller schedule includes bootstrap, the pre/postflight
-- credential loops, predecessor import, journal transitions, graph-owned
-- metadata, Provider dispatch, and the checkpoint traffic nested under it.
-- The response profile is deliberately conservative: every config load gets
-- the full replay width; small checkpoint metadata is producer-bounded.
lifecycleAuthorityQualificationResponseProfile :: [(Natural, Int)]
lifecycleAuthorityQualificationResponseProfile =
  [
    ( lifecycleAuthorityFirstReconcileRequestMaximum + harnessCredentialRequests
    , ReplayBudget.awsAdminResponseMaximumBytes
    )
  , (20, lifecycleAuthorityReplayResponseMaximumBytes)
  , (historicalImportRequests, 4096)
  , (2, lifecycleAuthorityReplayResponseMaximumBytes)
  , (cascadeJournalRequests - 2, 4096)
  , (checkpointRequests, ReplayBudget.checkpointMetadataResponseMaximumBytes)
  , (providerWorkerQualificationAttemptRequestMaximum, 64 * 1024)
  , (graphMetadataRequests, 256 * 1024)
  , (retainedMaterialRequests, lifecycleAuthorityReplayResponseMaximumBytes)
  ]
 where
  -- Each harness side may resume, repair and submit once; five lookups cover
  -- the pending slot, both observation forms, invocation slot and recovery view.
  harnessCredentialRequests = 2 * (3 * 7 + 5)
  -- Four post-uninstall nodes: begin/read + explicit observe/program-read,
  -- complete/read + explicit observe/program-read; initial/claim/final reads.
  historicalImportRequests = 4 * 8 + 8
  -- Create, claim, primary and closing/recovery observations, plus ACK/read
  -- pairs for both transitions of every compiled node. Post-uninstall nodes
  -- actually run locally, so charging all nodes also covers an interrupted tail.
  cascadeJournalRequests = 12 + 4 * cascadeProgramNodeCount
  checkpointRequests =
    providerWorkerQualificationAttemptRequestMaximum * (3 * 3 + 2 * 3)
      + cascadeProgramCheckpointOperationCount * 4
      + 2 * (3 + 2 * 3)
  -- Recovery-plane (3), reader commits/readbacks (6), four EKS nodes each
  -- charged four calls (16), three freeze/record/read audit rounds (15), and
  -- revoke/closing epoch confirmation (6). Provider calls are charged above.
  graphMetadataRequests = 3 + 6 + 4 * 4 + 3 * 5 + 6
  -- Two retained-ingress recovery paths at four calls each, three TLS workflow
  -- calls and three selected retained-delivery calls. These retain full replies.
  retainedMaterialRequests = 2 * 4 + 3 + 3

lifecycleAuthorityQualificationAttemptRequestMaximum :: Natural
lifecycleAuthorityQualificationAttemptRequestMaximum =
  sum (map fst lifecycleAuthorityQualificationResponseProfile)

lifecycleAuthorityReplayCapacity :: Natural
lifecycleAuthorityReplayCapacity =
  2 * lifecycleAuthorityQualificationAttemptRequestMaximum

-- | One complete cascade qualification reaches Provider Worker through the
-- exact closed Provider envelope. It first proves the operational AWS scope.
-- Provider-mutated non-EKS registered targets each perform the program
-- observation, the reconcile decision observation, the mutation, and the
-- mandatory absence read-back. DNS01 performs the same three observations but
-- deletes through its Kubernetes owner. EKS performs the program observation,
-- fresh observations for drain commit, drain, drain read-back, and destroy,
-- then the destroy mutation and absence read-back. The terminal audit issues
-- every regional/global query in the largest closed catalog.
providerWorkerQualificationAttemptRequestMaximum :: Natural
providerWorkerQualificationAttemptRequestMaximum =
  providerAwsScopeObservationRequests
    + providerMutatedNonEksTargetCount * requestsPerProviderMutatedNonEksTarget
    + dns01TargetRequests
    + eksTargetRequests
    + terminalAuditQueryRequests
    + standaloneLifecycleBodyRequests
 where
  -- An interrupted named-client body can immediately enter the complete
  -- cleanup path. Reserve both schedules without relying on elapsed AWS time.
  standaloneLifecycleBodyRequests =
    max
      (awsLifecycleProviderBodyRequestMaximum AwsStackCycleWorkload)
      (awsLifecycleProviderBodyRequestMaximum AwsTestVpcCanaryWorkload)
  providerAwsScopeObservationRequests = 1
  providerMutatedNonEksTargetCount =
    fromIntegral
      ( length
          [ target
          | target <- cleanupTargetsForSurface CascadeSurface
          , cleanupTargetKey target /= AwsEksKey
          , cleanupTargetKind target `notElem` [LocalSubstrate, DnsRecordFamily]
          ]
      )
  requestsPerProviderMutatedNonEksTarget = 4
  dns01TargetRequests =
    3
      * fromIntegral
        ( length
            [ target
            | target <- cleanupTargetsForSurface CascadeSurface
            , cleanupTargetKind target == DnsRecordFamily
            ]
        )
  eksTargetRequests = 7
  terminalAuditQueryRequests = fromIntegral maximumPerRunTerminalAuditQueries

providerWorkerReplayCapacity :: Natural
providerWorkerReplayCapacity =
  immediateSupportedAttemptCount * providerWorkerQualificationAttemptRequestMaximum
 where
  -- A complete attempt may remain inside the replay horizon when its immediate
  -- unchanged retry begins, so the retry receives a second complete envelope.
  immediateSupportedAttemptCount = 2

-- 174 maximum-size Provider responses plus replay metadata remain below the
-- generic 12 MiB retained-object ceiling. The transport suite constructs and
-- round-trips that exact worst-case projection.
providerWorkerReplayMaximumEncodedBytes :: Int
providerWorkerReplayMaximumEncodedBytes = standardReplayMaximumEncodedBytes

-- | One complete qualification attempt can take the Adapter's deepest
-- pre-outbox recovery path through a racing fixed version-4 terminal successor
-- (ten requests), restore the resulting current reference (one), then take an
-- ordinary Authority-lane collision through its bounded successor and a
-- same-version race on retain-on-ready (eight). These shapes can occur
-- sequentially in one attempt: the first retain changes Empty to Current,
-- enabling the latter branch.
tlsRetentionAdapterAttemptRequestMaximum :: Natural
tlsRetentionAdapterAttemptRequestMaximum =
  preOutboxRecoveryRequests
    + restoreRequests
    + authorityLaneSuccessorRequests
 where
  preOutboxRecoveryRequests = 10
  restoreRequests = 1
  authorityLaneSuccessorRequests = 8

-- The live 2026-09-23 campaign exhausted the former generic capacity four on
-- the fifth Adapter request. Preserve one complete attempt plus its immediate
-- unchanged retry without deleting retained replay evidence.
tlsRetentionAdapterReplayCapacity :: Natural
tlsRetentionAdapterReplayCapacity =
  2 * tlsRetentionAdapterAttemptRequestMaximum

-- Thirty-eight maximum-size responses plus replay metadata fit below thirty-nine
-- response widths. The existing finite Vault listener ceiling already covers
-- this encoded projection after Base64/JSON expansion.
tlsRetentionAdapterReplayMaximumEncodedBytes :: Int
tlsRetentionAdapterReplayMaximumEncodedBytes =
  ReplayBudget.tlsRetentionAdapterReplayMaximumEncodedBytes

-- | The Authority Backup Adapter sees a different request envelope from the
-- Lifecycle Authority that calls it. A complete ordinary reconcile can repair
-- the retained aggregate (observe, copy, and final health observation), then
-- advance config (initial observation, copy, copy read-back, promotion
-- read-back, marker observation, and final in-force load).
authorityBackupReconcileAttemptRequestMaximum :: Natural
authorityBackupReconcileAttemptRequestMaximum =
  authorityBackupAdmissionRequestMaximum + authorityBackupConfigRequestMaximum
 where
  authorityBackupAdmissionRequestMaximum = 3
  authorityBackupConfigRequestMaximum = 6

-- | A qualification recovery begins while the ordinary reconcile envelope
-- and four recovery-boundary observations may still be inside the six-minute
-- replay horizon.  They are part of the supported caller schedule, not spare
-- capacity: a clean deployment that reaches the cascade immediately exercises
-- this overlap.
authorityBackupQualificationPreludeRequestMaximum :: Natural
authorityBackupQualificationPreludeRequestMaximum =
  authorityBackupReconcileAttemptRequestMaximum
    + qualificationRecoveryBoundaryObservationMaximum
 where
  qualificationRecoveryBoundaryObservationMaximum = 4

-- | The compiled cascade performs eight backup calls while registering
-- the descriptor-bound run, six while claiming it, six while recording the
-- primary outcome, eight for each begin/complete node pair, and thirteen for
-- terminal report backup, run/index tombstoning, and independent read-back.
-- Derive its node count from the same topology the compiler consumes and prove
-- the complete request/encoding envelope in the transport suite.
authorityBackupCascadeCandidateRequestMaximum :: Natural
authorityBackupCascadeCandidateRequestMaximum =
  registrationRequests
    + claimRequests
    + primaryOutcomeRequests
    + cascadeNodeCount * requestsPerNode
    + terminalReportRequests
 where
  registrationRequests = 8
  claimRequests = 6
  primaryOutcomeRequests = 6
  cascadeNodeCount = cascadeProgramNodeCount
  requestsPerNode = 8
  terminalReportRequests = 13

-- | Checkpoint traffic is separate from journal replication. Charge every
-- Provider dispatch at the maximum backend branch, every direct checkpoint
-- cleanup node at its finite recovery maximum, and both host output reads.
-- The deliberate over-approximation also covers interrupted bodies entering
-- the complete cascade immediately; it assumes no minimum elapsed AWS time.
authorityBackupCheckpointAttemptRequestMaximum :: Natural
authorityBackupCheckpointAttemptRequestMaximum =
  providerWorkerQualificationAttemptRequestMaximum
    * AuthorityBackupBudget.authorityCheckpointBackupPerProviderRequestMaximum
    + cascadeProgramCheckpointOperationCount
      * AuthorityBackupBudget.authorityCheckpointBackupPerGraphOperationMaximum
    + hostOutputReads * AuthorityBackupBudget.authorityCheckpointBackupPerOutputReadMaximum
 where
  hostOutputReads =
    max
      (awsLifecycleRecordedOutputReadMaximum AwsStackCycleWorkload)
      (awsLifecycleRecordedOutputReadMaximum AwsTestVpcCanaryWorkload)

authorityBackupQualificationAttemptRequestMaximum :: Natural
authorityBackupQualificationAttemptRequestMaximum =
  authorityBackupQualificationPreludeRequestMaximum
    + authorityBackupCascadeCandidateRequestMaximum
    + authorityBackupCheckpointAttemptRequestMaximum
    + historicalImportBackupRequests
    + credentialRecoveryBackupRequests
 where
  -- Four local-tail nodes each need two three-call mutations, their ACK reads
  -- and two explicit run/program observations. Claim plus initial/final reads.
  historicalImportBackupRequests = 4 * 12 + 10
  -- Nine bounded recovery coordinations, the ordinary first-reconcile Provider
  -- installation, and settlement can each read the predecessor pair.
  credentialRecoveryBackupRequests = 2 * (9 + 1 + 1)

authorityBackupReplayCapacity :: Natural
authorityBackupReplayCapacity =
  immediateSupportedAttemptCount * authorityBackupQualificationAttemptRequestMaximum
 where
  -- The first attempt can be interrupted after any response has been retained.
  -- Its immediate unchanged retry therefore receives a second complete
  -- prelude-plus-candidate envelope without discarding the first prefix.
  immediateSupportedAttemptCount = 2

-- | The transport proof covers the complete compact schedule and a retained
-- old journal prefix alongside it. The old aggregate stays below 40 KiB, new
-- copy replies are bounded at 4 KiB, and read replies retain a fixed refusal.
-- Both profiles, their prelude responses and replay metadata fit in 64 MiB.
authorityBackupReplayMaximumEncodedBytes :: Int
authorityBackupReplayMaximumEncodedBytes = AuthorityBackupBudget.authorityBackupReplayMaximumEncodedBytes

-- | One complete qualification attempt can observe the provider credential and
-- an already committed external-material source, then perform the retained
-- delivery's target observation, rewrap, and trust installation. The supported
-- runtime restore then retains the owned TLS Secret, restores it after namespace
-- recreation, and captures the ready Secret again. Every TLS one-shot request
-- also causes the Authority to install/read back its exact Target trust before
-- the worker can run, so both calls reach this same retained replay coordinate.
-- The one-time pre-outbox adoption path replaces the ordinary home-wrap call
-- with selected prepare, home rewrap, and selected restore, adding two calls to
-- the largest complete attempt. If an exact version-2 collision cannot
-- authenticate at home, that branch stops before selected restore and then
-- performs fresh home prepare, selected retain, and home wrap for fixed version
-- 3: two requests beyond the already-sized successful collision branch.
-- The Authority-owned lane has the same two shapes past a committed current
-- reference, and both are counted rather than folded into the pre-outbox
-- maxima above. It is tempting to net them out as mutually exclusive, because
-- each pre-outbox branch requires an empty aggregate and each Authority-lane
-- branch requires a committed one; that reasoning is about the state at one
-- retain and not about one attempt. An attempt walks retain, restore, and
-- retain-on-ready, and a first retain that enters empty and promotes leaves the
-- aggregate current, so the retain-on-ready later in the same attempt can take
-- an Authority-lane branch the earlier one could not. An occupied version is
-- adopted through the same prepare\/rewrap\/restore substitution, adding two;
-- a version proven unopenable stops before selected restore and then performs
-- fresh home prepare, selected retain, and home wrap, adding four in total.
-- The terminal legacy chain can then fail the version-3 rewrap, create fixed
-- version 4, and adopt a version-4 race, adding eight requests. A bounded
-- Authority-lane successor can likewise race and be adopted at its same
-- version, adding three. Both proof chains terminate there; neither term is an
-- allowance for recursive search.
targetSecretAgentReconcileAttemptRequestMaximum :: Natural
targetSecretAgentReconcileAttemptRequestMaximum =
  providerCredentialTargetObservationRequests
    + committedExternalMaterialRecoveryObservationRequests
    + retainedMaterialDeliveryRequests
    + tlsRetainRequests
    + tlsRestoreRequests
    + tlsRetainOnReadyRequests
    + legacyTlsAdoptionAdditionalRequests
    + legacyTlsRecoveryAdditionalRequests
    + legacyTlsUnopenableCollisionSuccessorAdditionalRequests
    + legacyTlsTerminalSuccessorAdditionalRequests
    + authorityLaneOccupiedAdoptionAdditionalRequests
    + authorityLaneUnopenableSuccessorAdditionalRequests
    + authorityLaneBoundedSuccessorCollisionAdditionalRequests
 where
  providerCredentialTargetObservationRequests = 1
  committedExternalMaterialRecoveryObservationRequests = 1
  retainedMaterialDeliveryRequests = 3
  tlsRetainRequests = 2 * 4
  tlsRestoreRequests = 2 * 3
  tlsRetainOnReadyRequests = 2 * 4
  legacyTlsAdoptionAdditionalRequests = 2
  legacyTlsRecoveryAdditionalRequests = 3
  legacyTlsUnopenableCollisionSuccessorAdditionalRequests = 2
  legacyTlsTerminalSuccessorAdditionalRequests = 8
  authorityLaneOccupiedAdoptionAdditionalRequests = 2
  authorityLaneUnopenableSuccessorAdditionalRequests = 2
  authorityLaneBoundedSuccessorCollisionAdditionalRequests = 3

-- | Audit, report commit and report read-back each re-observe the frozen
-- generation. Retirement observes before/after at the CLI, then the worker
-- sends one fixed-slot revoke and independently reads its absence. Authority
-- prepared-target observations read the primary journal, not this Agent.
targetSecretAgentCascadeCandidateRequestMaximum :: Natural
targetSecretAgentCascadeCandidateRequestMaximum =
  auditGenerationReads + cliRetirementReads + workerRetirementRequests
 where
  auditGenerationReads = 3
  cliRetirementReads = 2
  workerRetirementRequests = 2

targetSecretAgentCascadeCandidateResponseMaximumBytes :: Int
targetSecretAgentCascadeCandidateResponseMaximumBytes =
  max targetMaterialResponseMaximumBytes awsAdminTargetRevokeMaximumBytes

targetSecretAgentQualificationAttemptRequestMaximum :: Natural
targetSecretAgentQualificationAttemptRequestMaximum =
  targetSecretAgentReconcileAttemptRequestMaximum
    + targetSecretAgentCascadeCandidateRequestMaximum
    + credentialRecoveryRequests
 where
  -- Eight first-reconcile workers install/read back their exact targets.
  firstReconcileWorkerRequests = 8 * 2
  -- One pending resume and two repairs: six worker calls, six predecessor
  -- reads, initial/three recovery/after-two/settlement observations (seven).
  firstReconcileRecoveryRequests = 3 * 2 + 3 * 2 + 7
  -- Each harness side can coordinate three workers, read predecessors for the
  -- three, and observe the public target before/after recovery and at closure.
  harnessRecoveryRequests = 2 * (3 * 2 + 3 * 2 + 3)
  credentialRecoveryRequests =
    firstReconcileWorkerRequests + firstReconcileRecoveryRequests + harnessRecoveryRequests

targetSecretAgentReplayCapacity :: Natural
targetSecretAgentReplayCapacity =
  immediateSupportedAttemptCount * targetSecretAgentQualificationAttemptRequestMaximum
 where
  immediateSupportedAttemptCount = 2

-- Two complete attempts retain 98 general responses at 2 MiB and 144
-- metadata responses at 64 KiB. Their 205 MiB payload plus bounded metadata
-- fits the 208 MiB encoded ceiling. Base64/JSON fits the 288 MiB Vault listener;
-- the separate runtime memory floor covers simultaneous representations.
targetSecretAgentReplayMaximumEncodedBytes :: Int
targetSecretAgentReplayMaximumEncodedBytes =
  ReplayBudget.targetSecretAgentReplayMaximumEncodedBytes

-- Replay stores the bounded response, not the potentially large checkpoint
-- request.  Keeping this limit independent from the request frame prevents a
-- few accepted checkpoint calls from constructing a hundreds-of-megabytes
-- retained replay object.
lifecycleAuthorityReplayResponseMaximumBytes :: Int
lifecycleAuthorityReplayResponseMaximumBytes = 2 * 1024 * 1024

lifecycleAuthorityReplayCasAttempts :: Natural
lifecycleAuthorityReplayCasAttempts = 8

lifecycleAuthorityReplayMaximumEncodedBytes :: Int
lifecycleAuthorityReplayMaximumEncodedBytes = ReplayBudget.lifecycleAuthorityReplayMaximumEncodedBytes

currentAuthorityTime :: IO (Either Text AuthorityTime)
currentAuthorityTime = fmap (fmap authorityTimeFromMicros) currentAuthorityTimeMicros

freshReplayAttempt :: IO (Either Text ReplayAttemptId)
freshReplayAttempt = do
  bytes <- getRandomBytes 32 :: IO ByteString.ByteString
  pure (mapLeft (Text.pack . show) (mkReplayAttemptId bytes))

authorityBackupServiceEndpoint :: Text
authorityBackupServiceEndpoint =
  controlPlaneClusterServiceUrlText "authority-backup" "authority-backup"

providerWorkerServiceEndpoint :: Text
providerWorkerServiceEndpoint =
  controlPlaneClusterServiceUrlText "provider-worker" "provider-worker"

lifecycleAuthorityServiceEndpoint :: Text
lifecycleAuthorityServiceEndpoint =
  controlPlaneClusterServiceUrlText "lifecycle-authority" "lifecycle-authority"

lifecycleAuthorityTargetControllerTokenFile :: FilePath
lifecycleAuthorityTargetControllerTokenFile =
  "/var/run/secrets/prodbox-target-controller/token"

targetSecretAgentServiceEndpoint :: Text
targetSecretAgentServiceEndpoint =
  controlPlaneClusterServiceUrlText "target-secret-agent" "target-secret-agent"

tlsRetentionServiceEndpoint :: Text
tlsRetentionServiceEndpoint =
  controlPlaneClusterServiceUrlText "tls-retention" "tls-retention"

classifyTlsRetentionWorkflowFailure
  :: TlsRetentionWorkflowError -> TlsRetentionWorkflowAuthorityFailure
classifyTlsRetentionWorkflowFailure failure = case failure of
  TlsWorkflowAuthorityFailed _ -> TlsRetentionWorkflowAuthorityStateUnavailable
  TlsWorkflowAdapterFailed _ -> TlsRetentionWorkflowAuthorityAdapterUnavailable
  TlsWorkflowHomeAgentFailed clientError
    | tlsTargetAgentClientReplayCapacityExhausted clientError ->
        TlsRetentionWorkflowAuthorityHomeAgentReplayCapacityExhausted
    | otherwise -> TlsRetentionWorkflowAuthorityHomeAgentUnavailable
  TlsWorkflowSelectedAgentFailed clientError
    | tlsTargetAgentClientReplayCapacityExhausted clientError ->
        TlsRetentionWorkflowAuthoritySelectedAgentReplayCapacityExhausted
    | otherwise -> TlsRetentionWorkflowAuthoritySelectedAgentUnavailable
  TlsWorkflowEnvelopeInvalid _ -> TlsRetentionWorkflowAuthorityEnvelopeInvalid
  TlsWorkflowAdapterReadBackMismatch ->
    TlsRetentionWorkflowAuthorityAdapterReadBackMismatch
  TlsWorkflowSourceReadBackMismatch ->
    TlsRetentionWorkflowAuthoritySourceReadBackMismatch
  TlsWorkflowStagingStateMismatch ->
    TlsRetentionWorkflowAuthorityPromotionStateMismatch
  TlsWorkflowPromotionStateMismatch ->
    TlsRetentionWorkflowAuthorityPromotionStateMismatch
  TlsWorkflowLegacyEnvelopeCorrupt ->
    TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowLegacySourceMissing ->
    TlsRetentionWorkflowAuthorityLegacySourceMissing
  TlsWorkflowLegacyAdoptionNotIdempotent ->
    TlsRetentionWorkflowAuthoritySourceReadBackMismatch
  TlsWorkflowPendingWithoutCurrent ->
    TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowRestoreRefused _ -> TlsRetentionWorkflowAuthorityRestoreRefused
  -- Deliberately not a new public constructor. Widening this vocabulary is a
  -- deployed-protocol change; the coordinate that was missing is the version,
  -- and it lands in the protected cause below where a reader can act on it.
  TlsWorkflowRetentionVersionOccupied _ -> TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowResumedRetentionVersionOccupied _ -> TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowRetentionVersionUnopenable _ -> TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowRetentionVersionCorrupt _ -> TlsRetentionWorkflowAuthorityRestoreRefused
  TlsWorkflowRetentionSuccessorSourceMissing _ ->
    TlsRetentionWorkflowAuthorityLegacySourceMissing
  TlsWorkflowWrappedDekInvalid -> TlsRetentionWorkflowAuthorityWrappedDekInvalid

-- | The closed cause vocabulary for a retain that /succeeded/. Only the
-- successor arm is a notice worth writing: it names the version this control
-- plane has permanently stopped being able to write, which no failure line
-- will ever carry because the operation did not fail.
renderTlsWorkflowRetainCause :: TlsWorkflowRetainOutcome -> Text
renderTlsWorkflowRetainCause outcome = case outcome of
  TlsWorkflowNothingToRetain -> "nothing-to-retain"
  TlsWorkflowRetained _ -> "retained"
  TlsWorkflowRetainedUnchanged _ -> "retained-unchanged-certificate"
  TlsWorkflowRetainedPastUnopenableVersion (RetentionVersion skipped) _ ->
    "retained-past-unopenable-version/v" <> Text.pack (show skipped)
  TlsWorkflowRetainedReplacingUnopenableVersion (RetentionVersion replaced) _ ->
    "retained-replacing-unopenable-version/v" <> Text.pack (show replaced)

renderTlsWorkflowFailureCause :: TlsRetentionWorkflowError -> Text
renderTlsWorkflowFailureCause failure = case failure of
  TlsWorkflowAuthorityFailed clientError ->
    "authority/" <> renderTlsRetentionAuthorityClientCause clientError
  TlsWorkflowAdapterFailed clientError ->
    "adapter/" <> renderTlsRetentionClientCause clientError
  TlsWorkflowHomeAgentFailed clientError ->
    "home-agent/" <> renderTlsTargetAgentClientCause clientError
  TlsWorkflowSelectedAgentFailed clientError ->
    "selected-agent/" <> renderTlsTargetAgentClientCause clientError
  TlsWorkflowEnvelopeInvalid _ -> "envelope-invalid"
  TlsWorkflowAdapterReadBackMismatch -> "adapter-read-back-mismatch"
  TlsWorkflowSourceReadBackMismatch -> "source-read-back-mismatch"
  TlsWorkflowStagingStateMismatch -> "staging-state-mismatch"
  TlsWorkflowPromotionStateMismatch -> "promotion-state-mismatch"
  TlsWorkflowLegacyEnvelopeCorrupt -> "legacy-envelope-corrupt"
  TlsWorkflowLegacySourceMissing -> "legacy-source-missing"
  TlsWorkflowLegacyAdoptionNotIdempotent ->
    "legacy-adoption-not-idempotent"
  TlsWorkflowPendingWithoutCurrent -> "pending-without-current"
  TlsWorkflowRestoreRefused _ -> "restore-refused"
  TlsWorkflowRetentionVersionOccupied (RetentionVersion version) ->
    "retention-version-occupied/v" <> Text.pack (show version)
  TlsWorkflowResumedRetentionVersionOccupied (RetentionVersion version) ->
    "resumed-retention-version-occupied/v" <> Text.pack (show version)
  TlsWorkflowRetentionVersionUnopenable (RetentionVersion version) ->
    "retention-version-unopenable/v" <> Text.pack (show version)
  TlsWorkflowRetentionVersionCorrupt (RetentionVersion version) ->
    "retention-version-corrupt/v" <> Text.pack (show version)
  TlsWorkflowRetentionSuccessorSourceMissing (RetentionVersion version) ->
    "retention-successor-source-missing/v" <> Text.pack (show version)
  TlsWorkflowWrappedDekInvalid -> "wrapped-dek-invalid"

-- | Diagnostics cannot change an operation result. Async cancellation remains
-- cancellation; an ordinary stderr failure is ignored.
-- | Name the stage that refused a retained-material delivery. The Authority's
-- answer reaches the Credential Provisioner worker, which erases it to its closed
-- @retained/delivery-failed@ class, so this is the only record of the stage.
observeRetainedDeliveryRefusal :: Text -> IO ()
observeRetainedDeliveryRefusal line =
  writeClosedDiagnostic ("retained-material/delivery refusal=" <> Text.unpack line)

-- | Name the stage of a retained delivery that returned a refusal. The final
-- answer carries only the last refusal and the worker erases it, so a delivery
-- that fails after several stages says which one.
observeRetainedDeliveryStage :: Text -> IO (Either Text value) -> IO (Either Text value)
observeRetainedDeliveryStage stage action = do
  result <- action
  case result of
    Left detail ->
      writeClosedDiagnostic
        ( "retained-material/delivery stage="
            <> Text.unpack stage
            <> " refusal="
            <> Text.unpack (closedRefusalToken detail)
        )
    Right _ -> pure ()
  pure result

-- | Name the stage at which the retained-home Target Agent refused or could not
-- serve a rewrap or a source observation.
observeRetainedRewrapRefusal :: Text -> IO ()
observeRetainedRewrapRefusal line =
  writeClosedDiagnostic ("retained-material/rewrap refusal=" <> Text.unpack line)

writeClosedDiagnostic :: String -> IO ()
writeClosedDiagnostic line = do
  result <- try (writeDiagnosticLine line) :: IO (Either SomeException ())
  case result of
    Right () -> pure ()
    Left exception -> case fromException exception :: Maybe SomeAsyncException of
      Just _ -> throwIO exception
      Nothing -> pure ()

targetDecommissionInventoryMaximumResponseBytes :: Int
targetDecommissionInventoryMaximumResponseBytes = 64 * 1024

decommissionManifestMaximumEncodedBytes :: Int
decommissionManifestMaximumEncodedBytes = 4 * 1024 * 1024

lifecycleAuthorityDecommissionCasAttempts :: Natural
lifecycleAuthorityDecommissionCasAttempts = 8

lifecycleAuthorityExternalMaterialCasAttempts :: Natural
lifecycleAuthorityExternalMaterialCasAttempts = 8

adminActionStateMaximumEncodedBytes :: Int
adminActionStateMaximumEncodedBytes = 256 * 1024

reconcileInterruptedStorageCanaryObservations
  :: Coordinate.AuthorityScope -> AuthorityAdmissionRepository IO revision -> IO ()
reconcileInterruptedStorageCanaryObservations scope repository = do
  retained <- readAuthorityAdmission repository
  case retained of
    Right snapshot
      | let before = authorityAdmissionSnapshotState snapshot
      , Right after <- settleInterruptedStorageCanaryObservations scope before
      , after /= before -> do
          _ <- compareAndSwapAuthorityAdmission repository (authorityAdmissionRevision snapshot) after
          confirmed <- readAuthorityAdmission repository
          let outcome = case confirmed of
                Right current | authorityAdmissionSnapshotState current == after -> "settled"
                _ -> "unconfirmed"
          writeDiagnosticLine ("authority/storage-canary-observations recovery=" ++ outcome)
    _ -> pure ()

freshAdminActionNonceProduction :: Text -> IO (Either Text Text)
freshAdminActionNonceProduction _operationId = do
  attempted <-
    try (getRandomBytes 32 :: IO ByteString.ByteString)
      :: IO (Either SomeException ByteString.ByteString)
  pure $ case attempted of
    Left _ -> Left "Admin Action nonce source is unavailable"
    Right bytes -> Right (TextEncoding.decodeUtf8 (hexSha256 bytes))

backupAdminActionCore
  :: AuthorityCheckpointBackupClient IO
  -> AdminActionPermitCore
  -> IO (Either Text AdminActionBackupReceipt)
backupAdminActionCore client core = do
  copied <- copyCheckpointBackup client (adminActionPermitBackupPayload core)
  pure $ do
    receipt <- first (Text.pack . show) copied
    let digest = authorityBackupDigestText (authorityBackupReceiptDigest receipt)
        expected = adminActionPermitBackupDigest core
    if digest /= expected
      then Left "Admin Action backup receipt digest does not match the permit core"
      else
        first
          (Text.pack . show)
          ( mkAdminActionBackupReceipt
              core
              ("checkpoint/" <> digest)
              digest
              (authorityBackupReceiptObjectVersion receipt)
          )

-- | The pre-aggregate projection namespace lives in the same retained MinIO
-- store as the replacement aggregate.  Migration therefore changes only the
-- logical namespace; it must not fabricate a Gateway NodePort coordinate or
-- revive the removed gateway-backed authority transport.
legacyProjectionAuthority
  :: LongLivedCheckpointAuthority
  -> Either AuthorityCoordinateError LongLivedCheckpointAuthority
legacyProjectionAuthority replacement =
  mkLongLivedCheckpointAuthority
    (checkpointAuthorityClusterId replacement)
    (checkpointAuthorityObjectBucket replacement)
    "lifecycle"
    "secret/lifecycle"

currentAuthorityTimeMicros :: IO (Either Text Natural)
currentAuthorityTimeMicros = do
  now <- getCurrentTime
  pure
    ( Right
        ( fromInteger
            (max 0 (floor (utcTimeToPOSIXSeconds now * 1000000) :: Integer))
        )
    )

authorityBackupRuntimeInterpreter
  :: DedicatedAdapterBinding 'AuthorityBackupAdapter
  -> IO (RoleInterpreter IO, RoleReadinessObserver)
authorityBackupRuntimeInterpreter binding = do
  observer <-
    dedicatedAdapterReadinessObserver
      "authority-backup-store"
      (adapterObjectStoreReadiness (adapterBindingTransport binding))
  pure
    ( authorityBackupInterpreter
        controlPlaneMaximumBodyBytes
        (roleReadinessObserverSource observer)
        (authorityBackupRepository binding)
    , observer
    )

tlsRetentionRuntimeInterpreter
  :: DedicatedAdapterBinding 'TlsRetentionAdapter
  -> IO (RoleInterpreter IO, RoleReadinessObserver)
tlsRetentionRuntimeInterpreter binding = do
  observer <-
    dedicatedAdapterReadinessObserver
      "tls-retention-store"
      (adapterObjectStoreReadiness (adapterBindingTransport binding))
  pure
    ( tlsRetentionInterpreter
        controlPlaneMaximumBodyBytes
        (roleReadinessObserverSource observer)
        (tlsRetentionRepository binding)
    , observer
    )

-- | Sprint 4.55: both dedicated adapters answer readiness with one authenticated
-- S3 probe against their own registered prefix. It runs in the background now,
-- and a refusal is a labelled non-terminal observation rather than a bare
-- 'False' the projection cannot describe.
dedicatedAdapterReadinessObserver
  :: Text
  -> IO DedicatedAdapterReadiness
  -> IO RoleReadinessObserver
dedicatedAdapterReadinessObserver label observe =
  newRoleReadinessObserver
    controlPlaneRoleReadinessSchedule
    label
    monotonicNowMicros
    ( do
        observed <- observe
        case observed of
          DedicatedAdapterReady -> pure [(label, RoleDependencyReady)]
          DedicatedAdapterUnavailable cause -> do
            let renderedCause = renderDedicatedAdapterReadinessCause cause
            writeClosedDiagnostic
              ( "dedicated-adapter-readiness store="
                  ++ Text.unpack label
                  ++ " cause="
                  ++ Text.unpack renderedCause
              )
            pure
              [
                ( label
                , RoleDependencyUnavailable
                    ("dedicated-adapter-readiness/" <> renderedCause)
                )
              ]
    )

validateControlPlaneConfig
  :: RuntimeRole
  -> ControlPlaneConfig
  -> Either ControlPlaneConfigError ValidatedRoleStore
validateControlPlaneConfig role config
  | schema_version config /= 8 && not scopedProviderConfig = Left ControlPlaneConfigVersionUnsupported
  | runtime_role config /= Text.pack (runtimeRoleName role) =
      Left ControlPlaneConfigRoleMismatch
  | otherwise = do
      -- Validate the role-owned store before deriving identities from the
      -- shared cluster identifier.  The store is the schema-v8 authority for
      -- whether that identifier is admissible for this runtime role; allowing
      -- the Target Agent projection to fail first hides the exact closed-store
      -- error (for example an empty primary-store cluster id).
      validatedStore <- validateStore scopedProviderConfig role (cluster_id config) (role_store config)
      agentIdentity <-
        mapLeft
          (const ControlPlaneConfigTargetAgentIdentityInvalid)
          (mkTargetAgentIdentity (target_agent_identity config))
      if targetAgentClusterIdentity agentIdentity == Text.strip (cluster_id config)
        then Right ()
        else Left ControlPlaneConfigTargetAgentClusterMismatch
      scope <-
        mapLeft
          (const (ControlPlaneConfigRpcBirthInvalid RpcBirthConfigScopeInvalid))
          (mkAuthorityScope (cluster_id config))
      _ <-
        mapLeft
          ControlPlaneConfigRpcBirthInvalid
          (validateRpcBirthConfig role scope (rpc_registration config))
      _ <-
        mapLeft
          ControlPlaneConfigAuthenticationInvalid
          (validateControlPlaneAuthenticationWire role (request_authentication config))
      pure validatedStore
 where
  scopedProviderConfig =
    role == ProviderWorkerRuntime && schema_version config == scopedProviderWorkerConfigVersion

validateStore
  :: Bool
  -> RuntimeRole
  -> Text
  -> ControlPlaneRoleStore
  -> Either ControlPlaneConfigError ValidatedRoleStore
validateStore scopedProvider role clusterId store = case (role, store) of
  (LifecycleAuthorityRuntime, RoleStorePrimary wire) ->
    ValidatedPrimaryStore
      <$> mapLeft
        ControlPlaneConfigAuthorityStoreInvalid
        (mkInClusterAuthorityStoreConfig clusterId (primary_endpoint wire) (primary_bucket wire))
  (AuthorityBackupRuntime, RoleStoreAuthorityBackup wire) ->
    ValidatedAuthorityBackupStore
      <$> mapLeft
        ControlPlaneConfigDedicatedStoreInvalid
        ( mkAuthorityBackupStoreConfig
            clusterId
            (authority_backup_endpoint wire)
            (authority_backup_region wire)
            (authority_backup_bucket wire)
            (authority_backup_prefix wire)
        )
  (TlsRetentionRuntime, RoleStoreTlsRetention wire) ->
    ValidatedTlsRetentionStore
      <$> mapLeft
        ControlPlaneConfigDedicatedStoreInvalid
        ( mkTlsRetentionStoreConfig
            clusterId
            (tls_retention_endpoint wire)
            (tls_retention_region wire)
            (tls_retention_bucket wire)
            (tls_retention_substrate wire)
            (tls_retention_scope_key wire)
            (tls_retention_prefix wire)
        )
  (ProviderWorkerRuntime, RoleStoreProviderWorker)
    | scopedProvider ->
        ValidatedProviderWorkerStore . DeploymentProviderIamIdentity
          <$> mapLeft
            (const (ControlPlaneConfigRpcBirthInvalid RpcBirthConfigScopeInvalid))
            (mkAuthorityScope clusterId)
    | otherwise -> Right (ValidatedProviderWorkerStore LegacyProviderIamIdentity)
  (TargetSecretAgentRuntime, RoleStoreTargetSecretAgent) -> Right ValidatedTargetSecretAgentStore
  (BootstrapBroker, RoleStoreNone) -> Right ValidatedNoStore
  (GatewayRuntime, RoleStoreNone) -> Right ValidatedNoStore
  _ -> Left ControlPlaneConfigStoreRoleMismatch

-- | Read exactly one bounded HTTP request from a connected socket. Framing is
-- decided by the pure server seam after each fragment; EOF cannot turn an
-- incomplete request into a dispatchable value.
receiveControlPlaneRequest
  :: Socket
  -> IO (Either ControlPlaneFramingError ByteString.ByteString)
receiveControlPlaneRequest client = accumulate mempty
 where
  accumulate received =
    case inspectControlPlaneRequestFraming received of
      Left framingError -> pure (Left framingError)
      Right (ControlPlaneFramingComplete request) -> pure (Right request)
      Right ControlPlaneFramingIncomplete -> do
        chunk <- recv client 4096
        if ByteString.null chunk
          then pure (finishControlPlaneRequestFraming received)
          else accumulate (received <> chunk)

runControlPlaneRole :: RuntimeRole -> ControlPlaneLaunchOptions -> IO ExitCode
runControlPlaneRole role options = do
  decoded <- try (Dhall.inputFile Dhall.auto (controlPlaneConfigPath options))
  case decoded of
    Left (_ :: SomeException) ->
      refuseControlPlaneStartup role TargetSecretAgentStartupConfigDecode
    Right config ->
      case validateControlPlaneConfig role config of
        Left _ ->
          refuseControlPlaneStartup role TargetSecretAgentStartupConfigValidation
        Right validatedStore ->
          case mkControlPlaneVaultConfig
            role
            (vault_address config)
            (vault_auth_path config)
            (vault_role config)
            (Text.unpack (service_account_token_file config)) of
            Left _ ->
              refuseControlPlaneStartup role TargetSecretAgentStartupVaultConfiguration
            Right vaultConfig -> do
              vaultSession <- newControlPlaneVaultSession vaultConfig
              case mkTargetAgentIdentity (target_agent_identity config) of
                Left _ ->
                  refuseControlPlaneStartup role TargetSecretAgentStartupIdentityValidation
                Right agentIdentity ->
                  runRolePlan
                    role
                    options
                    vaultConfig
                    vaultSession
                    validatedStore
                    (cluster_id config)
                    agentIdentity
                    (rpc_registration config)
                    (mountedAuthenticationProvisioning role (request_authentication config))

mountedAuthenticationProvisioning
  :: RuntimeRole
  -> ControlPlaneAuthenticationWire
  -> Either AuthenticatedRuntimeProvisioningGap ValidatedAuthenticationTopology
mountedAuthenticationProvisioning role wire =
  mapLeft
    (AuthenticatedRuntimeTrustProvisioningInvalid role)
    (validateControlPlaneAuthenticationWire role wire)

data ResolvedAuthenticationProvisioning = ResolvedAuthenticationProvisioning
  { resolvedAuthenticationTrustRegistry :: !RouteTrustRegistry
  , resolvedAuthenticationClientSigner :: !(RequestSigningCapability IO)
  }

resolveMountedAuthenticationProvisioning
  :: VaultSession
  -> ValidatedAuthenticationTopology
  -> IO (Either TargetSecretAgentStartupCause ResolvedAuthenticationProvisioning)
resolveMountedAuthenticationProvisioning vaultSession topology = do
  trustResult <-
    resolveRouteTrustRegistryWithFailure
      (resolveTransitPublicGenerationDetailed vaultSession)
      topology
  signerResult <-
    resolveTransitRequestSigningCapability
      vaultSession
      (validatedAuthenticationSigningPrincipal topology)
      (validatedAuthenticationSigningKeyRef topology)
  pure $ case (trustResult, signerResult) of
    (Left failure, _) -> Left (targetSecretAgentTrustResolutionCause failure)
    (Right _, Left _) -> Left TargetSecretAgentStartupAuthenticationSignerResolution
    (Right trust, Right signer) ->
      Right
        ResolvedAuthenticationProvisioning
          { resolvedAuthenticationTrustRegistry = trust
          , resolvedAuthenticationClientSigner = signer
          }

runRolePlan
  :: RuntimeRole
  -> ControlPlaneLaunchOptions
  -> ControlPlaneVaultConfig
  -> VaultSession
  -> ValidatedRoleStore
  -> Text
  -> TargetAgentIdentity
  -> RpcBirthConfig
  -> Either AuthenticatedRuntimeProvisioningGap ValidatedAuthenticationTopology
  -> IO ExitCode
runRolePlan role options vaultConfig vaultSession validatedStore clusterId agentIdentity birthConfig authenticationProvisioning =
  runPlanWithOptions
    (controlPlanePlanOptions options)
    ( buildPlan
        ( \() ->
            unlines
              [ "CONTROL_PLANE_ROLE_START_PLAN"
              , "RUNTIME_ROLE=" ++ runtimeRoleName role
              , "CONFIG_PATH=" ++ controlPlaneConfigPath options
              , "CONFIG_SCHEMA_VERSION=8"
              , "CONFIG_RUNTIME_ROLE=" ++ runtimeRoleName role
              , "LISTENER=0.0.0.0:" ++ show controlPlaneListenPort
              , "ROLE_ROUTE_COUNT=" ++ show (length (routesForRole role))
              , "READINESS=" ++ readinessPlan role
              ]
        )
        ()
    )
    ( const
        ( runRoleServer
            role
            vaultConfig
            vaultSession
            validatedStore
            clusterId
            agentIdentity
            birthConfig
            authenticationProvisioning
        )
    )
 where
  readinessPlan activeRole = case activeRole of
    LifecycleAuthorityRuntime -> "signed-s3-probe"
    ProviderWorkerRuntime -> "vault-provider-credential-and-sts-probe"
    AuthorityBackupRuntime -> "signed-s3-prefix-probe"
    TlsRetentionRuntime -> "signed-s3-prefix-probe"
    _ -> "fail-closed-until-interpreter-bound"

-- | The narrow journal read serves for the life of a Lifecycle Authority
-- process, before and independently of the Vault-dependent startup. While that
-- startup cannot complete (for example Vault is sealed) the Authority keeps
-- serving the read and retries instead of exiting; without the mounted journal,
-- or for any other role, nothing changes.
runRoleServer
  :: RuntimeRole
  -> ControlPlaneVaultConfig
  -> VaultSession
  -> ValidatedRoleStore
  -> Text
  -> TargetAgentIdentity
  -> RpcBirthConfig
  -> Either AuthenticatedRuntimeProvisioningGap ValidatedAuthenticationTopology
  -> IO ExitCode
runRoleServer role vaultConfig vaultSession validatedStore clusterId agentIdentity birthConfig authenticationProvisioning
  | role /= LifecycleAuthorityRuntime = once
  | otherwise = do
      journalMounted <- doesDirectoryExist journalMountDirectory
      namespaceResult <- readProjectedNamespace inClusterNamespacePath
      reviewerResult <- inClusterTokenReviewerForAudience journalReadAudience
      case (journalMounted, namespaceResult, reviewerResult) of
        (True, Right namespace, Right reviewer) ->
          withSupervisedChild
            ( runAuthorityJournalReadServer
                clusterId
                namespace
                reviewer
                (observeRetainedJournalMirror journalMountDirectory journalCustodyMountDirectory)
                (observeJournalInitialization journalMountDirectory journalCustodyMountDirectory)
            )
            (const retrying)
        _ -> once
 where
  once =
    runRoleServerOnce
      role
      vaultConfig
      vaultSession
      validatedStore
      clusterId
      agentIdentity
      birthConfig
      authenticationProvisioning
  retrying = do
    outcome <- once
    case outcome of
      ExitSuccess -> pure ExitSuccess
      ExitFailure _ -> threadDelay 5000000 >> retrying

runRoleServerOnce
  :: RuntimeRole
  -> ControlPlaneVaultConfig
  -> VaultSession
  -> ValidatedRoleStore
  -> Text
  -> TargetAgentIdentity
  -> RpcBirthConfig
  -> Either AuthenticatedRuntimeProvisioningGap ValidatedAuthenticationTopology
  -> IO ExitCode
runRoleServerOnce role vaultConfig vaultSession validatedStore clusterId agentIdentity birthConfig authenticationProvisioning =
  case authenticationProvisioning of
    Left _ -> refuseControlPlaneStartup role TargetSecretAgentStartupAuthenticationTopology
    Right topology -> case (role, validatedStore, birthConfig) of
      (LifecycleAuthorityRuntime, ValidatedPrimaryStore storeConfig, RpcBirthConfigRegistered _) ->
        runAuthorityRole
          (LifecycleAuthorityPinnedAuthentication (validatedAuthenticationMaximum topology))
          storeConfig
      _ -> do
        resolved <- resolveMountedAuthenticationProvisioning vaultSession topology
        case resolved of
          Left cause -> refuseControlPlaneStartup role cause
          Right authentication -> runResolvedRole authentication
 where
  runAuthorityRole authentication storeConfig = do
    storeResult <- newInClusterAuthorityStore vaultSession storeConfig
    case storeResult of
      Left storeError ->
        refuseLifecycleAuthorityStartup
          (lifecycleAuthorityStartupCauseFromStoreError storeError)
      Right store ->
        case mkLifecycleAuthorityCoordinates storeConfig of
          Left _ ->
            refuseLifecycleAuthorityStartup
              LifecycleAuthorityStartupCoordinateConstruction
          Right coordinates -> do
            startupResult <-
              resolveLifecycleAuthorityBirthStartup vaultSession store coordinates birthConfig authentication
            interpreterResult <- case startupResult of
              Left cause -> pure (Left cause)
              Right startup ->
                lifecycleAuthorityRuntimeInterpreter
                  vaultConfig
                  vaultSession
                  store
                  coordinates
                  agentIdentity
                  startup
            case interpreterResult of
              Left cause ->
                refuseLifecycleAuthorityStartup
                  (LifecycleAuthorityStartupInterpreterConstruction cause)
              Right (interpreter, readinessObserver) ->
                withRoleReadinessObservers
                  [readinessObserver]
                  (runControlPlaneServer role interpreter)
  runResolvedRole authentication = case (role, validatedStore) of
    (LifecycleAuthorityRuntime, ValidatedPrimaryStore storeConfig) ->
      runAuthorityRole (LifecycleAuthorityLegacyAuthentication authentication) storeConfig
    (AuthorityBackupRuntime, ValidatedAuthorityBackupStore storeConfig) -> do
      bindingResult <- newAuthorityBackupAdapterBinding vaultSession storeConfig
      case bindingResult of
        Left _ -> pure (ExitFailure 1)
        Right binding -> do
          (interpreter, readinessObserver) <- authorityBackupRuntimeInterpreter binding
          runAuthenticatedContextFreeObserving
            [readinessObserver]
            authentication
            interpreter
            largeAuthenticatedFrameMaximumBytes
            standardAuthenticatedResponseMaximumBytes
            authorityBackupReplayCapacity
            authorityBackupReplayMaximumEncodedBytes
    (TlsRetentionRuntime, ValidatedTlsRetentionStore storeConfig) -> do
      bindingResult <- newTlsRetentionAdapterBinding vaultSession storeConfig
      case bindingResult of
        Left storeError ->
          refuseTlsRetentionStartup
            (tlsRetentionStartupCauseFromStoreError storeError)
        Right binding -> do
          (interpreter, readinessObserver) <- tlsRetentionRuntimeInterpreter binding
          runAuthenticatedContextFreeObserving
            [readinessObserver]
            authentication
            interpreter
            standardAuthenticatedFrameMaximumBytes
            standardAuthenticatedResponseMaximumBytes
            tlsRetentionAdapterReplayCapacity
            tlsRetentionAdapterReplayMaximumEncodedBytes
    (ProviderWorkerRuntime, ValidatedProviderWorkerStore iamIdentity) ->
      case providerWorkerRuntimeHandler
        iamIdentity
        vaultSession
        clusterId
        (resolvedAuthenticationTrustRegistry authentication)
        (resolvedAuthenticationClientSigner authentication) of
        Left _ -> pure (ExitFailure 1)
        Right buildHandler -> do
          (handler, readinessObserver) <- buildHandler
          runAuthenticatedHandlerObserving
            [readinessObserver]
            authentication
            handler
            standardAuthenticatedFrameMaximumBytes
            providerWorkerResponseMaximumBytes
            providerWorkerReplayCapacity
            providerWorkerReplayMaximumEncodedBytes
    (TargetSecretAgentRuntime, ValidatedTargetSecretAgentStore) -> do
      handlerResult <-
        targetSecretAgentRuntimeHandler
          vaultConfig
          vaultSession
          clusterId
          agentIdentity
          (resolvedAuthenticationClientSigner authentication)
      case handlerResult of
        Left cause -> refuseControlPlaneStartup role cause
        Right (handler, readinessObserver) ->
          runAuthenticatedHandlerObserving
            [readinessObserver]
            authentication
            handler
            standardAuthenticatedFrameMaximumBytes
            standardAuthenticatedResponseMaximumBytes
            targetSecretAgentReplayCapacity
            targetSecretAgentReplayMaximumEncodedBytes
    _ -> pure (ExitFailure 1)

  runAuthenticatedContextFreeObserving
    observers
    authentication
    inner
    frameMaximum
    responseMaximum
    replayCapacity
    replayMaximumEncoded =
      runAuthenticatedHandlerObserving
        observers
        authentication
        (contextFreeAuthenticatedRoleHandler inner)
        frameMaximum
        responseMaximum
        replayCapacity
        replayMaximumEncoded

  -- Sprint 4.55: a role that has migrated its readiness to cached facts passes
  -- the observers that own those facts; they run for exactly the lifetime of
  -- the server. A role still resolving readiness on the request path passes
  -- none, which is the pre-4.55 behaviour unchanged.
  runAuthenticatedHandlerObserving
    observers
    authentication
    handler
    frameMaximum
    responseMaximum
    replayCapacity
    replayMaximumEncoded =
      case installVaultAuthenticatedHandler
        role
        vaultSession
        clusterId
        agentIdentity
        (resolvedAuthenticationTrustRegistry authentication)
        handler
        frameMaximum
        responseMaximum
        replayCapacity
        replayMaximumEncoded of
        Left _ -> pure (ExitFailure 1)
        Right buildInterpreter -> do
          (interpreter, commonObserver) <- buildInterpreter
          withRoleReadinessObservers
            (commonObserver : observers)
            (runControlPlaneServer role interpreter)

-- | Complete Provider Worker production composition. The outer request is
-- authenticated as Lifecycle Authority; the independently signed inner intent
-- is then checked against the same pinned Authority Transit generation before
-- a rank-2 session reads the one Provider credential object.
providerWorkerRuntimeHandler
  :: ProviderIamIdentity
  -> VaultSession
  -> Text
  -> RouteTrustRegistry
  -> RequestSigningCapability IO
  -> Either Text (IO (AuthenticatedRoleHandler IO, RoleReadinessObserver))
providerWorkerRuntimeHandler iamIdentity vaultSession clusterId trustRegistry clientSigner = do
  scope <- mapLeft (Text.pack . show) (mkAuthorityScope clusterId)
  transportBounds <-
    mapLeft
      (Text.pack . show)
      ( mkAuthenticatedTransportBounds
          lifecycleAuthorityAuthenticatedFrameMaximumBytes
          lifecycleAuthorityAuthenticationMetadataMaximumBytes
          lifecycleAuthoritySignedEnvelopeMaximumBytes
      )
  maximumLifetime <-
    mapLeft
      (Text.pack . show)
      (authorityDurationFromMicros lifecycleAuthorityAuthenticationLifetimeMicros)
  authorityEndpoint <-
    mapLeft
      (Text.pack . show)
      (mkLifecycleAuthorityEndpoint lifecycleAuthorityServiceEndpoint)
  authorityClient <-
    mapLeft
      (Text.pack . show)
      ( newControlPlaneClient
          defaultHttpConfig
          lifecycleAuthorityAuthenticatedFrameMaximumBytes
          authorityEndpoint
      )
  trustedAuthority <- case routeTrustRegistryKeysFor ProviderWorkApply trustRegistry of
    [trusted]
      | trustedRequestCallerPrincipal trusted
          == CallerService LifecycleAuthorityRuntime ->
          Right trusted
    _ -> Left "Provider Worker requires exactly one Lifecycle Authority trust generation"
  issuerGeneration <-
    mapLeft
      (Text.pack . show)
      ( mkProviderIssuerKeyGeneration
          (signingKeyGenerationValue (trustedRequestGeneration trustedAuthority))
      )
  issuerPublicKey <-
    mapLeft
      (Text.pack . show)
      (mkProviderIntentPublicKey (trustedRequestPublicKeyBytes trustedAuthority))
  revision <- mkProviderRevision 1
  fenceFloor <- mapLeft (Text.pack . show) (mkFencingToken 1)
  let resources =
        mkRegisteredProviderResources productionRegisteredProviderResources
      authorityTransport =
        mkAuthenticatedClientTransport
          transportBounds
          ( transitAuthenticatedClientProviders
              clientSigner
              (pure (Right scope))
              (readRetainedAuthorityEpoch vaultSession)
              maximumLifetime
          )
          authorityClient
      acceptedAuthority = do
        epochResult <- readRetainedAuthorityEpoch vaultSession
        pure $ do
          epoch <- epochResult
          mapLeft
            (Text.pack . show)
            ( mkAcceptedProviderAuthority
                issuerGeneration
                (Text.pack (runtimeRoleName LifecycleAuthorityRuntime))
                issuerPublicKey
                (Coordinate.AuthorityEpoch (authorityEpochValue epoch))
                fenceFloor
                revision
                resources
            )
      trustRepository =
        ProviderWorkerTrustRepository
          { readAcceptedProviderAuthority = acceptedAuthority
          }
      boundary =
        mkProviderWorkerExecutionBoundary
          trustRepository
          currentAuthorityTime
          ( providerProductionNarrowSession
              iamIdentity
              vaultSession
              authorityTransport
              (readRetainedAuthorityEpoch vaultSession)
              currentAuthorityTime
          )
          providerProductionCapabilities
      -- Sprint 4.55: readiness used to read the retained Authority epoch and
      -- then run `providerProductionReady`, which reads the Provider Vault KV
      -- object and shells out to `aws sts get-caller-identity` — inline, on a
      -- `timeoutSeconds: 1` kubelet probe path, and with the two outcomes
      -- collapsed into one `Bool`. Both observations are now one background pass
      -- over a labelled inventory, and the request path reads the latched record
      -- and folds it.
      observePass = do
        trusted <- acceptedAuthority
        providerReady <- providerProductionReady iamIdentity vaultSession
        pure
          [
            ( "accepted-provider-authority"
            , roleDependencyFromOutcome (void trusted)
            )
          ,
            ( "provider-credential-identity"
            , if providerReady
                then RoleDependencyReady
                else
                  RoleDependencyUnavailable
                    "the Provider credential did not complete an STS identity round trip"
            )
          ]
  Right $ do
    observer <-
      newRoleReadinessObserver
        controlPlaneRoleReadinessSchedule
        "provider-worker-dependencies"
        monotonicNowMicros
        observePass
    let fallback =
          AuthenticatedRoleHandler
            { authenticatedHandlerReadiness = roleReadinessObserverSource observer
            , authenticatedHandlerHandle = \_ _ _ -> pure Nothing
            }
    pure
      ( providerWorkerExecutionAuthenticatedHandlerObserved
          providerCommittedIntentMaximumEncodedBytes
          productionProviderWorkerRequestObserver
          boundary
          fallback
      , observer
      )

-- | The production sink receives only the two closed tokens. The observer
-- wrapper swallows synchronous logging failures, so this path cannot alter the
-- Provider reply; asynchronous cancellation remains visible to the server.
productionProviderWorkerRequestObserver :: ProviderWorkerRequestObserver
productionProviderWorkerRequestObserver =
  mkProviderWorkerRequestObserver $ \stage cause ->
    logInfo
      "provider_worker_request_progress"
      [ field "role" (runtimeRoleName ProviderWorkerRuntime)
      , field "stage" (renderProviderWorkerRequestStage stage)
      , field "cause" (renderProviderWorkerRequestCause cause)
      ]

-- | The monotonic clock a readiness observer stamps with and a readiness
-- projection is evaluated against. One reader, so the observer's stamp and the
-- projection's @now@ cannot come from different clocks.
monotonicNowMicros :: IO Natural
monotonicNowMicros = fmap monotonicInstantMicros realMonotonicNow

-- | The production readiness resolver: one monotonic clock read, one @STM@
-- transaction over the layered facts, and the pure projection. It names no
-- backend, which is the property the seam type now guarantees rather than
-- merely documents.
productionRoleReadinessResolver :: RoleReadinessResolver IO
productionRoleReadinessResolver =
  mkRoleReadinessResolver controlPlaneRoleReadinessSchedule monotonicNowMicros atomically

-- | Target-Agent-only protected diagnostic wrapper. It computes the same
-- readiness state from the same cached snapshot as the ordinary resolver, logs
-- only a closed cause when that state refuses readiness, and returns the state
-- unchanged to the HTTP renderer.
targetSecretAgentRoleReadinessResolver :: RoleReadinessResolver IO
targetSecretAgentRoleReadinessResolver =
  RoleReadinessResolver $ \source -> do
    now <- monotonicNowMicros
    facts <- atomically (roleReadinessSnapshot source)
    let state = computeRoleReadiness controlPlaneRoleReadinessSchedule now facts
        (diagnostic, unchangedState) =
          targetSecretAgentReadinessDiagnosticDisposition state facts
    case diagnostic of
      Nothing -> pure ()
      Just cause ->
        logError
          "target_secret_agent_readiness_refused"
          [ field "role" (runtimeRoleName TargetSecretAgentRuntime)
          , field "cause" (renderTargetSecretAgentReadinessCause cause)
          ]
    pure unchangedState

productionRoleReadinessResolverFor :: RuntimeRole -> RoleReadinessResolver IO
productionRoleReadinessResolverFor role
  | role == TargetSecretAgentRuntime = targetSecretAgentRoleReadinessResolver
  | otherwise = productionRoleReadinessResolver

-- | Production Target Secret Agent binding. Secret-bearing TLS and
-- post-initialization federation operations are authorized by the Lifecycle
-- Authority and attached directly to an exact attested one-shot worker. The
-- standing process retains only metadata, typed results, and cleanup evidence.
targetSecretAgentRuntimeHandler
  :: ControlPlaneVaultConfig
  -> VaultSession
  -> Text
  -> TargetAgentIdentity
  -> RequestSigningCapability IO
  -> IO
       ( Either
           TargetSecretAgentStartupCause
           (AuthenticatedRoleHandler IO, RoleReadinessObserver)
       )
targetSecretAgentRuntimeHandler vaultConfig vaultSession clusterId agentIdentity clientSigner = do
  -- Sprint 4.55: the agent's readiness used to run an `allM` over every
  -- registered target — up to 32 sequential Vault KV reads, and `allM`
  -- short-circuits only on failure, so the healthy path was the slowest — plus
  -- an authority clock read and a projected-token read, all inline on a
  -- `timeoutSeconds: 1` probe path. One background pass owns them now, and the
  -- observer is built before the boundaries so its source is the one every
  -- layer reads.
  readinessObserver <-
    newRoleReadinessObserver
      controlPlaneRoleReadinessSchedule
      "target-secret-agent-dependencies"
      monotonicNowMicros
      ( do
          materialDependencies <- observeVaultTargetMaterialDependencies vaultSession
          observedTime <- currentAuthorityTime
          projectedJwt <-
            readProjectedServiceAccountJwt targetSecretControllerAuditorTokenFile
          pure
            ( materialDependencies
                ++ [
                     ( "authority-clock"
                     , roleDependencyFromOutcome (void observedTime)
                     )
                   ,
                     ( "projected-service-account-token"
                     , roleDependencyFromOutcome (void projectedJwt)
                     )
                   ]
            )
      )
  let agentReadiness = roleReadinessObserverSource readinessObserver
  case (buildBoundaries, targetOneShotRuntimeBoundary agentReadiness) of
    (Left cause, _) -> pure (Left cause)
    (_, Left _) -> pure (Left TargetSecretAgentStartupHandlerOneShotBoundary)
    (Right (registry, inventory, custody), Right oneShotBoundary) -> do
      let signer = vaultAuthorityManifestSigner vaultSession
      signerResult <- readAuthorityManifestPublicKey signer
      pure $ case signerResult of
        Left _ -> Left TargetSecretAgentStartupHandlerAuthorityManifest
        Right (signerGeneration, publicKey) ->
          let decommissionInputs =
                TargetSecretAgentDecommissionProvisioned
                  (manifestPublicKeyDigest publicKey)
                  registry
                  inventory
                  custody
              metadataOnlyFallback =
                targetMaterialObservationAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  (vaultTargetMaterialRepository vaultSession agentReadiness)
              retainedMaterialHandler =
                targetRetainedMaterialRewrapAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  currentAuthorityTime
                  ( withTargetRetainedRewrapRefusalLog
                      observeRetainedRewrapRefusal
                      ( productionTargetRetainedMaterialRewrapBoundary
                          vaultSession
                          clusterId
                      )
                  )
                  metadataOnlyFallback
              decommissionHandler =
                targetSecretAgentDecommissionAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  decommissionInputs
                  retainedMaterialHandler
              adminActionHandler =
                targetSecretAgentAdminActionAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  signer
                  currentAuthorityTime
                  clusterId
                  registry
                  custody
                  decommissionHandler
              oneShotHandler =
                targetOneShotOperationAuthenticatedHandler
                  controlPlaneMaximumBodyBytes
                  oneShotBoundary
                  ( awsAdminTargetRevokeAuthenticatedHandler
                      AwsAdminTargetRevokeVerification
                        { awsAdminTargetRevokeSignerGeneration = signerGeneration
                        , awsAdminTargetRevokePublicKey = publicKey
                        , awsAdminTargetRevokeCurrentTime = currentAuthorityTime
                        , awsAdminTargetRevokeLocalAgent = agentIdentity
                        }
                      (vaultAwsAdminTargetRevokeBoundary vaultSession)
                      adminActionHandler
                  )
           in Right
                ( targetAuthorityTrustAuthenticatedHandler
                    controlPlaneMaximumBodyBytes
                    (vaultTargetAuthorityTrustRepository agentIdentity vaultSession)
                    oneShotHandler
                , readinessObserver
                )
 where
  targetOneShotRuntimeBoundary oneShotReadiness = do
    scope <- mapLeft (Text.pack . show) (mkAuthorityScope clusterId)
    transportBounds <-
      mapLeft
        (Text.pack . show)
        ( mkAuthenticatedTransportBounds
            lifecycleAuthorityAuthenticatedFrameMaximumBytes
            lifecycleAuthorityAuthenticationMetadataMaximumBytes
            lifecycleAuthoritySignedEnvelopeMaximumBytes
        )
    maximumLifetime <-
      mapLeft
        (Text.pack . show)
        (authorityDurationFromMicros lifecycleAuthorityAuthenticationLifetimeMicros)
    authorityEndpoint <-
      mapLeft
        (Text.pack . show)
        (mkLifecycleAuthorityEndpoint lifecycleAuthorityServiceEndpoint)
    authorityClient <-
      mapLeft
        (Text.pack . show)
        ( newControlPlaneClient
            defaultHttpConfig
            lifecycleAuthorityAuthenticatedFrameMaximumBytes
            authorityEndpoint
        )
    image <-
      mapLeft
        ("registered Target Agent rollout is not an image digest: " <>)
        (mkTargetWorkerImageDigest (targetAgentRolloutDigest agentIdentity))
    generation <-
      mapLeft
        (Text.pack . show)
        (mkCredentialGeneration 1)
    let authorityTransport =
          mkAuthenticatedClientTransport
            transportBounds
            ( transitAuthenticatedClientProviders
                clientSigner
                (pure (Right scope))
                (readRetainedAuthorityEpoch vaultSession)
                maximumLifetime
            )
            authorityClient
        intentClient = targetIntentAuthorityClient authorityTransport
        kubernetesBoundary =
          targetWorkerKubernetesBoundary
            TargetWorkerJobConnection
              { targetWorkerJobEnvironment = Nothing
              , targetWorkerJobWorkingDirectory = "/opt/build"
              , targetWorkerJobImageRepository =
                  "127.0.0.1:30080/prodbox/prodbox-runtime"
              , targetWorkerJobMaximumRuntimeSeconds =
                  TargetWorkerBudget.targetWorkerMaximumRuntimeSeconds
              }
        runOperation operation = do
          nowResult <- currentAuthorityTime
          jwtResult <-
            readProjectedServiceAccountJwt
              targetSecretControllerAuditorTokenFile
          case (nowResult, jwtResult) of
            (Left detail, _) -> do
              observeOneShotFailure operation "authority-clock-unavailable"
              pure (Left detail)
            (_, Left detail) -> do
              observeOneShotFailure operation "controller-token-unavailable"
              pure (Left detail)
            (Right now, Right jwt) -> do
              auditorResult <-
                vaultKubernetesLoginWithLease
                  (sessionAddress vaultSession)
                  (controlPlaneVaultAuthPath vaultConfig)
                  targetSecretControllerAuditorVaultRole
                  jwt
              case auditorResult of
                Left _ -> do
                  observeOneShotFailure operation "controller-auditor-login-unavailable"
                  pure (Left "Target worker controller auditor login unavailable")
                Right auditor
                  | not (isBoundedBatchAuditorLogin 300 auditor) -> do
                      observeOneShotFailure operation "controller-auditor-lease-invalid"
                      pure (Left "Target worker controller auditor login was not bounded batch")
                  | otherwise -> case operationTarget operation of
                      Left detail -> do
                        observeOneShotFailure operation "target-forbidden"
                        pure (Left detail)
                      Right target -> do
                        let operationDigest = targetWorkerOperationRequestDigest operation
                            operationSuffix =
                              Text.drop 7 (targetValueDigestText operationDigest)
                            operationIdentity =
                              "target-one-shot-"
                                <> Text.take 32 operationSuffix
                                <> "-"
                                <> Text.pack (show (authorityTimeMicros now))
                        issued <-
                          requestTargetCommittedIntent
                            intentClient
                            target
                            agentIdentity
                            generation
                            operationDigest
                            operationIdentity
                            0
                            operationIdentity
                        case issued of
                          Left err -> do
                            observeOneShotFailure
                              operation
                              ( "intent/"
                                  <> renderAwsAdminTargetIntentIssueCause
                                    (classifyTargetIntentIssueError err)
                              )
                            pure (Left (Text.pack (show err)))
                          Right (signed, accepted) -> do
                            executionNow <- currentAuthorityTime
                            case executionNow of
                              Left detail -> do
                                observeOneShotFailure operation "execution-clock-unavailable"
                                pure (Left detail)
                              Right verifiedNow -> do
                                coordinated <-
                                  coordinateTargetOneShotOperation
                                    kubernetesBoundary
                                    ( vaultTargetWorkerRetainedExecutionBoundary
                                        (sessionAddress vaultSession)
                                        (vaultLoginToken auditor)
                                        ( targetWorkerControllerAuditOps
                                            (sessionAddress vaultSession)
                                            (vaultLoginToken auditor)
                                        )
                                        intentClient
                                    )
                                    accepted
                                    verifiedNow
                                    currentAuthorityTime
                                    agentIdentity
                                    target
                                    (targetWorkerOperationInputSchema operation)
                                    image
                                    (encodeSignedTargetCommittedIntent signed)
                                    operation
                                case coordinated of
                                  Left err -> do
                                    observeOneShotFailure
                                      operation
                                      ( "coordinator/"
                                          <> renderTargetWorkerCoordinatorDiagnostic err
                                      )
                                    pure (Left (Text.pack (show err)))
                                  Right result -> pure (Right result)
    Right
      TargetOneShotOperationBoundary
        { runTargetOneShotOperation = runOperation
        , -- Sprint 4.55: the authority clock read and the projected
          -- ServiceAccount-token read used to run inline on the probe path,
          -- composed with `&&`. The Target Secret Agent's observer owns both;
          -- see 'observeTargetSecretAgentDependencies'.
          targetOneShotOperationBoundaryReadiness = oneShotReadiness
        }

  operationTarget operation = case targetWorkerOperationInputSchema operation of
    TargetWorkerTlsPrepare -> Right TargetPublicEdgeTls
    TargetWorkerTlsRetain -> Right TargetPublicEdgeTls
    TargetWorkerTlsHomeWrap -> Right TargetPublicEdgeTls
    TargetWorkerTlsHomeRewrap -> Right TargetPublicEdgeTls
    TargetWorkerTlsRestore -> Right TargetPublicEdgeTls
    TargetWorkerTlsVerify -> Right TargetPublicEdgeTls
    TargetWorkerFederationCustodyCommit -> Right TargetFederationCustody
    TargetWorkerFederationRecoveryPrepare -> Right TargetFederationCustody
    TargetWorkerFederationRecoveryObserve -> Right TargetFederationCustody
    TargetWorkerFederationRecoveryCommit -> Right TargetFederationCustody
    TargetWorkerDirectAws -> Left "standing Target operation cannot carry direct material"
    TargetWorkerRewrappedSesSmtp -> Left "standing Target operation cannot carry SES material"
    TargetWorkerRewrappedAcmeEab -> Left "standing Target operation cannot carry EAB material"

  observeOneShotFailure operation cause =
    writeClosedDiagnostic
      ( "target-one-shot/"
          <> Text.unpack
            (targetWorkerSchemaToken (targetWorkerOperationInputSchema operation))
          <> " failure="
          <> Text.unpack cause
      )

  targetSecretControllerAuditorTokenFile =
    "/var/run/secrets/prodbox-target-controller/token"

  buildBoundaries = do
    sink <-
      mapLeft
        (const TargetSecretAgentStartupHandlerTargetSink)
        (compiledTargetSecretSink TargetSesSmtp)
    trusted <-
      mapLeft
        (const TargetSecretAgentStartupHandlerTrustedSink)
        (vaultTrustedTargetSink vaultSession clusterId sink)
    tombstone <-
      mapLeft
        (const TargetSecretAgentStartupHandlerTombstoneBoundary)
        (vaultTargetGenerationTombstoneBoundary vaultSession clusterId sink)
    binding <-
      mapLeft
        (const TargetSecretAgentStartupHandlerTombstoneBinding)
        ( mkTargetGenerationTombstoneBinding
            (targetSecretAgentTombstoneReference sink)
            tombstone
        )
    registry <-
      mapLeft
        (const TargetSecretAgentStartupHandlerTombstoneRegistry)
        (mkTargetGenerationTombstoneRegistry [binding])
    custody <-
      mapLeft
        (const TargetSecretAgentStartupHandlerRetainedCustody)
        (vaultRetainedCustodyBoundary vaultSession)
    Right
      ( registry
      , targetDecommissionInventoryBoundary trusted
      , custody
      )

installVaultAuthenticatedHandler
  :: RuntimeRole
  -> VaultSession
  -> Text
  -> TargetAgentIdentity
  -> RouteTrustRegistry
  -> AuthenticatedRoleHandler IO
  -> Int
  -> Int
  -> Natural
  -> Int
  -> Either Text (IO (RoleInterpreter IO, RoleReadinessObserver))
installVaultAuthenticatedHandler
  role
  vaultSession
  clusterId
  agentIdentity
  trustRegistry
  inner
  frameMaximum
  responseMaximum
  replayCapacity
  replayMaximumEncoded = do
    scope <- mapLeft (Text.pack . show) (mkAuthorityScope clusterId)
    transportBounds <-
      mapLeft
        (Text.pack . show)
        ( mkAuthenticatedTransportBounds
            frameMaximum
            authenticationMetadataMaximumBytes
            (frameMaximum - 4096)
        )
    maximumLifetime <-
      mapLeft
        (Text.pack . show)
        ( authorityDurationFromMicros
            (authenticationLifetimeMicrosFor role)
        )
    replayClockSkew <-
      mapLeft
        (Text.pack . show)
        (authorityDurationFromMicros replayClockSkewMicros)
    replayLimits <-
      mapLeft
        (Text.pack . show)
        (mkRequestReplayLimits replayCapacity responseMaximum replayClockSkew)
    casAttempts <-
      mapLeft (Text.pack . show) (mkReplayCasAttempts replayCasAttempts)
    let replayRepository =
          vaultRequestReplayRepository
            vaultSession
            role
            replayMaximumEncoded
            replayLimits
        -- Sprint 4.55: every authenticated role used to add these two backend
        -- reads to its own probe path, composed with `&&` so neither
        -- short-circuited on the other's failure. They are now one background
        -- pass layered over whatever the role itself contributes.
        observeAuthenticatedRuntime = do
          epochObserved <- readRetainedAuthorityEpoch vaultSession
          replayObserved <- readRequestReplayProjection replayRepository
          pure
            [
              ( "retained-authority-epoch"
              , roleDependencyFromOutcome (void epochObserved)
              )
            ,
              ( "request-replay-projection"
              , roleDependencyFromOutcome
                  (either (Left . Text.pack . show) (const (Right ())) replayObserved)
              )
            ]
        runtimeInputs =
          AuthenticatedRuntimeInputs
            role
            transportBounds
            maximumLifetime
            AuthenticatedRoleProviders
              { authenticatedRoleServerProviders =
                  AuthenticatedServerProviders
                    { provideAuthenticatedServerScope = pure (Right scope)
                    , provideAuthenticatedServerEpoch =
                        readRetainedAuthorityEpoch vaultSession
                    , provideAuthenticatedServerTime = currentAuthorityTime
                    , provideAuthenticatedServerTrustRegistry =
                        pure (Right trustRegistry)
                    }
              , provideAuthenticatedReplayAttempt = freshReplayAttempt
              }
            casAttempts
            replayLimits
            replayRepository
    interpreter <-
      mapLeft
        (Text.pack . show)
        ( installAuthenticatedRuntimeInterpreterWithVerifiedHandler
            isRuntimeFreshObservation
            verifiedDomainHandler
            role
            runtimeInputs
            inner
        )
    pure $ do
      observer <-
        newRoleReadinessObserver
          controlPlaneRoleReadinessSchedule
          "authenticated-runtime-dependencies"
          monotonicNowMicros
          observeAuthenticatedRuntime
      pure
        ( interpreter
            { interpreterReadiness =
                layerRoleReadinessSource
                  (roleReadinessObserverSource observer)
                  (interpreterReadiness interpreter)
            }
        , observer
        )
   where
    verifiedDomainHandler
      | role == TargetSecretAgentRuntime =
          targetEpochVerifiedHandler
            controlPlaneMaximumBodyBytes
            agentIdentity
            (vaultTargetEpochExecutionInterpreter vaultSession currentAuthorityTime)
      | otherwise = \_ -> pure Nothing

isRuntimeFreshObservation :: RuntimeRole -> ControlPlaneRoute -> ByteString.ByteString -> Bool
isRuntimeFreshObservation role route body =
  isRpcBirthObservationForRole role route body
    || isEpochPromotionObservationForRole role route body
    || isAuthorityPeerContextObservationForRole role route body
    || isTargetEpochObservationForRole controlPlaneMaximumBodyBytes role route body
    || isPhysicalEpochReadbackForRole controlPlaneMaximumBodyBytes role route body

authenticationMetadataMaximumBytes :: Int
authenticationMetadataMaximumBytes = 1024

standardAuthenticatedFrameMaximumBytes :: Int
standardAuthenticatedFrameMaximumBytes = 2 * 1024 * 1024

largeAuthenticatedFrameMaximumBytes :: Int
largeAuthenticatedFrameMaximumBytes = 100 * 1024 * 1024

standardAuthenticatedResponseMaximumBytes :: Int
standardAuthenticatedResponseMaximumBytes = 2 * 1024 * 1024

standardReplayMaximumEncodedBytes :: Int
standardReplayMaximumEncodedBytes = 12 * 1024 * 1024

authenticationLifetimeMicros :: Natural
authenticationLifetimeMicros = 5 * 60 * 1000000

-- Provider effects are the only standing-role requests whose production child
-- can outlive the ordinary five-minute authentication window.  Their outer
-- frame remains replay-owned through the finite Provider response envelope;
-- every sibling role retains the existing five-minute maximum.
authenticationLifetimeMicrosFor :: RuntimeRole -> Natural
authenticationLifetimeMicrosFor role = case role of
  ProviderWorkerRuntime ->
    ProviderWorkerBudget.providerWorkerAuthenticatedRequestLifetimeMicros
  _ -> authenticationLifetimeMicros

replayClockSkewMicros :: Natural
replayClockSkewMicros = 60 * 1000000

replayCasAttempts :: Natural
replayCasAttempts = 8

mapLeft :: (left -> other) -> Either left right -> Either other right
mapLeft convert value = case value of
  Left err -> Left (convert err)
  Right result -> Right result

-- | The control plane's authored service-capacity inputs.
--
-- Sprint 4.68. These are __authored, not measured__, and saying so is the point:
-- @rawServiceTimeMicros@ is the one field
-- resource_scaling_doctrine.md at 583443f, section 2C
-- calls uncertified-until-first-profile, and no measured control-plane profile
-- exists. What the plan buys today is not a proven service rate; it is that the
-- concurrency, the queue depth, and the rejection threshold are __finite and
-- stated in one place__, where before they were unstated because there was no
-- bound at all.
--
-- The four numbers are chosen so the lane is not over-committed at the authored
-- rate: @ρ = λS/c = 8 × 0.3 s / 4 = 0.6@ against a @0.7@ ceiling, which
-- 'mkServiceCapacityPlan' checks rather than trusts.
-- Sprint 4.75: @rawServiceTimeMicros@ below is __authored, not measured__.
-- Every other number here is a policy choice and is fine to author; a service
-- time is an observation of the running lane, and no measured control-plane
-- profile exists to compare it against. The bound this plan computes is
-- therefore only as good as that one constant, and saying so here is the
-- correction — the field's own haddock claimed it was measured.
controlPlaneCapacityInputs :: RawServiceCapacityPlan
controlPlaneCapacityInputs =
  RawServiceCapacityPlan
    { rawArrivalPerSecond = 8
    , rawServiceTimeMicros = 300000
    , rawWorkerCount = 4
    , rawQueueCapacity = 32
    , rawRejectionThreshold = 24
    , rawHeadroomPpm = 300000
    }

-- | The compiled plan. @Left@ is unreachable in a built binary because
-- @prodbox dev check@ fails when 'controlPlaneCapacityInputs' does not compile,
-- but the value stays an 'Either' rather than an @error@ so that unreachability
-- is a property of the gate and not an assumption in the runtime.
controlPlaneCapacityPlan :: Either ServiceCapacityPlanError ServiceCapacityPlan
controlPlaneCapacityPlan = mkServiceCapacityPlan controlPlaneCapacityInputs

-- | The absolute budget one accepted connection gets, from the instant it was
-- accepted: read, dispatch, and interpreter together.
--
-- Matches the Bootstrap Broker's production @request_deadline_milliseconds@,
-- deliberately: the two servers admit the same class of large-payload
-- operations, and two different budgets for the same work would be a number
-- nobody could defend.
controlPlaneRequestBudget :: RemainingDuration
controlPlaneRequestBudget = RemainingDuration (300 * 1000 * 1000)

-- | The Lifecycle Authority contains the nested Provider call, so its server
-- envelope must retain the same finite response margin as the host client
-- waiting on that call.
--
-- __Sprint 4.96.__ The Provider Worker gets its own arm rather than the flat
-- role default, because that default is *equal* to the maximum admitted child
-- deadline. A child allowed to consume the whole envelope left the Provider
-- nothing for its own framing, encode, and write, so the envelope could only
-- fire during the child. The three bounds are now strictly ordered — child <
-- Provider server < Authority client — and every sibling role keeps the
-- established five-minute server bound.
controlPlaneRequestBudgetFor :: RuntimeRole -> RemainingDuration
controlPlaneRequestBudgetFor role = case role of
  LifecycleAuthorityRuntime ->
    RemainingDuration
      (fromIntegral ProviderWorkerBudget.providerWorkerResponseTimeoutMicros)
  ProviderWorkerRuntime ->
    RemainingDuration
      (fromIntegral ProviderWorkerBudget.providerWorkerServerEnvelopeMicros)
  _ -> controlPlaneRequestBudget

-- | An accepted connection with the instant it was accepted.
--
-- The instant is stamped at @accept@ rather than at dequeue, so queue wait is
-- spent from the caller's budget instead of being invisible to it.
data QueuedControlPlaneConnection = QueuedControlPlaneConnection
  { queuedControlPlaneSocket :: !Socket
  , queuedControlPlaneRequestId :: !RequestId
  , queuedControlPlaneAcceptedAt :: !MonotonicInstant
  }

-- | Sprint 4.68: a bounded accept path with one absolute deadline per request.
--
-- The superseded loop was @forever { accept; forkFinally }@: every accepted
-- connection got its own thread, nothing counted them, and neither the request
-- read nor the interpreter had a deadline — so a stalled peer held a thread
-- indefinitely and arrival rate alone decided in-process concurrency. The
-- kernel backlog (@listen … 32@) bounded /pending/ connections and was
-- sometimes mistaken for a bound on /accepted/ ones; it is not, and that is the
-- distinction this closes.
--
-- __The admission machine is not new; it was unused.__
-- "Prodbox.ControlPlane.Capacity" has held an opaque 'ServiceCapacityPlan' and
-- a pure decide\/evolve 'AdmissionQueue' since Sprint 1.62, with no production
-- consumer on this path. This sprint makes it load-bearing rather than writing
-- a second one.
--
-- Two bounds are deliberately redundant and in the same direction: the
-- 'TBQueue' is sized at the plan's queue capacity, so over-admission is not
-- representable in the carrier, while 'admit' rejects at the lower rejection
-- threshold and says /why/. A bug in the decision cannot unbound the memory.
runControlPlaneServer
  :: RuntimeRole
  -> RoleInterpreter IO
  -> IO ExitCode
runControlPlaneServer role interpreter = case controlPlaneCapacityPlan of
  Left _ -> pure (ExitFailure 1)
  Right plan -> withSocketsDo $
    bracket open close $ \listener -> do
      pending <- newTBQueueIO (serviceCapacityQueueCapacity plan)
      admission <- newTVarIO (emptyAdmissionQueue plan)
      nextRequestId <- newTVarIO (0 :: Natural)
      -- Sprint 2.134: the pool used to be spawned through raw `async` into a
      -- `bracket` whose release only cancelled it, so a worker that died was
      -- reaped by nothing and the accept loop kept enqueueing into a pool that
      -- had shrunk. `withSupervisedChildren` links every worker as it spawns,
      -- keeping the same cancel-on-exit lifetime while making a worker's death
      -- reach the accept loop instead of being absorbed by it.
      withSupervisedChildren
        ( replicate
            (fromIntegral (serviceCapacityWorkerCount plan))
            (controlPlaneWorkerLoop role interpreter admission pending)
        )
        (const (forever (acceptOne pending admission nextRequestId listener)))
 where
  open = do
    listener <- socket AF_INET Stream defaultProtocol
    setSocketOption listener ReuseAddr 1
    bind
      listener
      ( SockAddrInet
          controlPlaneListenPortNumber
          (tupleToHostAddress (0, 0, 0, 0))
      )
    listen listener 32
    pure listener

  -- `mask` covers the window between `accept` returning a socket and that
  -- socket being owned by the queue or refused: an asynchronous exception
  -- landing there would leak the descriptor with nothing left holding it.
  acceptOne pending admission nextRequestId listener = mask $ \restore -> do
    (client, _) <- restore (accept listener)
    acceptedAt <- monotonicInstantFromMicros <$> controlPlaneMonotonicMicros
    decision <- atomically $ do
      requestId <- stateTVar nextRequestId (\value -> (RequestId value, value + 1))
      queue <- readTVar admission
      let (verdict, evolved) =
            admit queue (AdmissionRequest requestId (controlPlaneRequestBudgetFor role))
      case verdict of
        AdmissionAdmit _ -> do
          writeTVar admission evolved
          writeTBQueue
            pending
            QueuedControlPlaneConnection
              { queuedControlPlaneSocket = client
              , queuedControlPlaneRequestId = requestId
              , queuedControlPlaneAcceptedAt = acceptedAt
              }
          pure Nothing
        AdmissionRejected reason -> pure (Just reason)
    case decision of
      Nothing -> pure ()
      -- A refused connection is still an accepted connection and is still owed
      -- a reply, so it goes through the same obligation rather than a raw
      -- write. It is answered on the accept thread under a short write budget:
      -- that serialises refusals, which under saturation is backpressure rather
      -- than a cost, and the alternative — one thread per refusal — is the
      -- unbounded spawn this sprint removes.
      Just reason ->
        restore (refuseControlPlaneConnection role reason client)
          `finally` close client

-- | Take one admitted connection, serve it under its own absolute deadline, and
-- free its server slot however it ends.
controlPlaneWorkerLoop
  :: RuntimeRole
  -> RoleInterpreter IO
  -> TVar AdmissionQueue
  -> TBQueue QueuedControlPlaneConnection
  -> IO ()
controlPlaneWorkerLoop role interpreter admission pending = forever $ do
  queued <- atomically (readTBQueue pending)
  -- `try` keeps a worker alive across a synchronous failure. Without it a
  -- single throw would retire one of a fixed number of servers permanently,
  -- which is a slower version of the unbounded defect: capacity that silently
  -- decays. The connection itself is already answered by the obligation.
  outcome <-
    try
      ( serveControlPlaneConnection
          role
          interpreter
          (deadlineAtOffset (queuedControlPlaneAcceptedAt queued) (controlPlaneRequestBudgetFor role))
          (queuedControlPlaneSocket queued)
          `finally` do
            close (queuedControlPlaneSocket queued)
            atomically
              ( modifyTVar'
                  admission
                  (completeService (queuedControlPlaneRequestId queued))
              )
      )
      :: IO (Either SomeException ())
  case outcome of
    Right () -> pure ()
    -- Cancellation is the drain path and must not be swallowed into a loop.
    Left err -> case fromException err :: Maybe SomeAsyncException of
      Just _ -> throwIO err
      Nothing -> pure ()

-- | Answer a connection the admission machine refused.
--
-- The two reasons map to different statuses on purpose; the mapping itself now
-- lives in 'controlPlaneRejectionReply', which this path shares with the
-- apply-time admission check.
--
-- __Sprint 4.96.__ The unmeetable-deadline arm used to be unreachable from
-- here and was kept because the decision is total. It is still unreachable
-- from *this* accept-time path under 'controlPlaneCapacityInputs' — the deepest
-- admissible queue costs about two seconds against the role budget — but it is
-- no longer unreachable in the server: a provider apply whose remaining budget
-- cannot hold the least an apply can need is refused with the same reason
-- before the interpreter runs.
refuseControlPlaneConnection :: RuntimeRole -> RejectionReason -> Socket -> IO ()
refuseControlPlaneConnection activeRole reason client =
  withResponseObligation obligation client $ do
    drainBeforeRefusal client
    pure (controlPlaneRejectionReply reason)
 where
  obligation =
    mkResponseObligation
      (uncurry renderHttpResponse)
      controlPlaneRefusalReply
      (observeControlPlaneRefusal activeRole)
      controlPlaneRefusalWriteBudgetMicros

-- | One renderer for both decision points that refuse on admission.
--
-- Sprint 4.96 lifted this out of 'refuseControlPlaneConnection'\'s @where@
-- clause. The accept-time machine and the apply-time deadline check are two
-- places a request can be turned away, and they must not grow two vocabularies
-- for the same refusal: one constructor, one renderer, two decision points.
--
-- The two reasons map to different statuses on purpose. Saturation is
-- retryable and says so; an unmeetable deadline is not, because retrying
-- against the same budget produces the same answer.
controlPlaneRejectionReply :: RejectionReason -> (ReplyStatus, ByteString.ByteString)
controlPlaneRejectionReply value = case value of
  RejectedSaturated _ -> (ReplyTooManyRequests, "control-plane-saturated\n")
  RejectedDeadlineUnmeetable _ _ ->
    (ReplyServiceUnavailable, "control-plane-deadline-unmeetable\n")

-- | Sprint 4.96: the least a registered provider apply can need, as the
-- admission machine\'s own work estimate.
providerWorkApplyEstimate :: WorkEstimate
providerWorkApplyEstimate =
  WorkEstimate ProviderWorkerBudget.providerWorkerMinimumApplyEffectMicros

providerApplyUnmeetable :: RemainingDuration -> RejectionReason
providerApplyUnmeetable = RejectedDeadlineUnmeetable providerWorkApplyEstimate

-- | Name the bound where naming it is allowed.
--
-- A production refusal body carries no detail by design, so the two numbers an
-- operator needs to understand this refusal go to the role\'s own diagnostic
-- rather than onto the wire.
observeProviderApplyDeadlineUnmeetable :: RuntimeRole -> RemainingDuration -> IO ()
observeProviderApplyDeadlineUnmeetable role remaining =
  logError
    "provider_apply_deadline_unmeetable"
    [ field "role" (runtimeRoleName role)
    , field "work_estimate_micros" (workEstimateMicros providerWorkApplyEstimate)
    , field "remaining_budget_micros" (remainingDurationMicros remaining)
    ]
 where
  workEstimateMicros (WorkEstimate value) = value
  remainingDurationMicros (RemainingDuration value) = value

-- | The write budget a refusal gets. Short relative to
-- 'responseWriteBudgetMicrosDefault' because it is spent on the accept thread:
-- a wedged peer being refused must not stop the server accepting.
controlPlaneRefusalWriteBudgetMicros :: Int
controlPlaneRefusalWriteBudgetMicros = 250 * 1000

-- | Consume the request a refusal is about to answer without reading.
--
-- Sprint 4.68 found this by testing the path rather than by reasoning about it.
-- @close@ on a socket that still holds unread bytes sends __RST__, and an RST
-- discards what was already written — so the @429@ and the @408@ could be lost
-- precisely because those are the two replies produced /without/ reading the
-- request. That is Sprint 4.60's "accepted a connection and answered nothing"
-- reappearing through the kernel instead of through a @const@.
--
-- The drain is the ordinary bounded reader, so it is bounded in bytes by the
-- framing limits, and it is bounded in time here because a peer that opens a
-- connection and then stalls must not hold the accept thread. Its result is
-- discarded deliberately: the request is refused either way, and parsing it
-- would be work this path exists to avoid.
drainBeforeRefusal :: Socket -> IO ()
drainBeforeRefusal client =
  void
    ( try (timeout controlPlaneRefusalDrainMicros (receiveControlPlaneRequest client))
        :: IO (Either SomeException (Maybe (Either ControlPlaneFramingError ByteString.ByteString)))
    )

-- | How long a refusal will wait for the request it is refusing. Smaller than
-- the write budget: draining is a courtesy that protects the reply, and it must
-- never cost more than the reply itself.
controlPlaneRefusalDrainMicros :: Int
controlPlaneRefusalDrainMicros = 100 * 1000

controlPlaneMonotonicMicros :: IO Natural
controlPlaneMonotonicMicros = fromIntegral . (`div` 1000) <$> getMonotonicTimeNSec

-- | Serve one accepted connection through the response obligation.
--
-- Sprint 4.60 exports this so the answered-or-refused guarantee is testable
-- over a socket pair; it was previously a @where@-closure under a @forever@ loop
-- bound to a fixed port, which made the refusal path unreachable from a test.
--
-- The request read runs __inside__ the obligation on purpose: a socket that
-- throws while being read is exactly as owed a reply as an interpreter that
-- throws, and putting the read outside would leave the gap the Bootstrap
-- Broker still has.
--
-- Sprint 4.68: the read and the dispatch run under the connection's absolute
-- deadline, and __the deadline is enforced inside the handler rather than
-- around the obligation__. That placement is the whole design. A @timeout@
-- wrapped outside would deliver an asynchronous exception into
-- 'withResponseObligation', which answers its cancellation refusal and re-raises
-- — so the caller would receive @503 shutting-down@, and any second write would
-- be a second reply on one connection. Inside, the expiry is an ordinary value
-- and the peer gets exactly one reply that names what happened.
--
-- __Sprint 4.96: the deadline bounds the wait, not the work.__ Placing it
-- inside the obligation was necessary and not sufficient. It still wrapped
-- 'served' — the socket read, the route classification, the interpreter, and
-- every effect underneath — so a role whose capability mutates a cloud account
-- in-process on this thread had that mutation cancelled mid-flight by its own
-- transport bound. Nothing on the way out re-entered a commit, and the scratch
-- holding the record of what had already been built was released by its own
-- bracket on the same unwind. The result was an effect with no record, which is
-- the shape behind a four-day EKS leak.
--
-- The request now runs on its own thread and the deadline bounds only the wait
-- for it. An expiry answers the peer with the same reply it always did; the
-- effect keeps running and reaches its own commit. The connection is not
-- released until that effect finishes, so an in-flight effect still occupies
-- the admission machine's slot and the socket is not closed under it. The
-- trade is stated rather than hidden: a drain now waits for outstanding
-- effects instead of abandoning them, which is slower and is the same
-- invariant read from the other end.
--
-- The child is joined, never cancelled. Cancelling it here would reintroduce
-- exactly the defect: a bound that says what the parent wants to happen to an
-- effect is not an observation of what did.
serveControlPlaneConnection
  :: RuntimeRole
  -> RoleInterpreter IO
  -> Deadline
  -> Socket
  -> IO ()
serveControlPlaneConnection activeRole interpreter deadline client = do
  providerWorkRequest <- newTVarIO False
  effectSlot <- newTVarIO Nothing
  withResponseObligation
    (controlPlaneResponseObligation activeRole)
    client
    (replyWithin providerWorkRequest effectSlot)
    `finally` joinOutstandingEffect effectSlot
  observedProviderWork <- readTVarIO providerWorkRequest
  if observedProviderWork
    then
      observeProviderWorkerRequest
        productionProviderWorkerRequestObserver
        ProviderWorkerSocketCompletion
        ProviderWorkerStageCompleted
    else pure ()
 where
  replyWithin providerWorkRequest effectSlot = do
    now <- monotonicInstantFromMicros <$> controlPlaneMonotonicMicros
    case deadlineObservation now deadline of
      DeadlineExpired -> do
        drainBeforeRefusal client
        pure controlPlaneDeadlineReply
      DeadlineOpen remaining ->
        awaitEffectWithin providerWorkRequest effectSlot remaining

  -- The effect is spawned, registered, then waited for under the deadline.
  -- `timeout` interrupts the wait; the spawned thread never receives it.
  awaitEffectWithin providerWorkRequest effectSlot (RemainingDuration remaining) = do
    effect <- async (served providerWorkRequest (RemainingDuration remaining))
    atomically (writeTVar effectSlot (Just effect))
    answered <- timeout (controlPlaneTimeoutMicros remaining) (wait effect)
    pure (fromMaybe controlPlaneDeadlineReply answered)

  -- Runs on the return route and on the cancellation re-raise route alike, so
  -- the connection outlives the effect it started under every exit.
  joinOutstandingEffect effectSlot = do
    outstanding <- readTVarIO effectSlot
    maybe (pure ()) discardEffectOutcome outstanding

  -- The peer has already been answered by the time this runs, so an effect
  -- that threw must not replace a delivered reply with a worker-loop error.
  discardEffectOutcome effect = void (waitCatch effect)

  served providerWorkRequest remaining = do
    framed <- receiveControlPlaneRequest client
    case framed of
      Left _ -> pure (ReplyBadRequest, "bad-request\n")
      Right request -> dispatchClassified providerWorkRequest remaining request

  dispatchClassified providerWorkRequest remaining request =
    case classifyControlPlaneRequest activeRole request of
      DispositionOwnedRoute ProviderWorkApply _
        | activeRole == ProviderWorkerRuntime -> do
            atomically (writeTVar providerWorkRequest True)
            observeProviderWorkerRequest
              productionProviderWorkerRequestObserver
              ProviderWorkerSocketIngress
              ProviderWorkerStageCompleted
            admitApplyWithin remaining request
      _ -> dispatchRequest request

  -- Sprint 4.96.  An apply whose remaining budget provably cannot hold even the
  -- least an apply can need is refused before it starts, with the bound named
  -- on the role's own diagnostic rather than on the wire.  It reuses the
  -- existing unmeetable-deadline refusal: one constructor, one renderer, two
  -- decision points.
  admitApplyWithin remaining request =
    case deadlineAdmission remaining providerWorkApplyEstimate of
      AdmissionMissesDeadline _ -> do
        observeProviderApplyDeadlineUnmeetable activeRole remaining
        pure (controlPlaneRejectionReply (providerApplyUnmeetable remaining))
      AdmissionWithinDeadline _ -> dispatchRequest request

  dispatchRequest request =
    serveControlPlaneRequest
      (productionRoleReadinessResolverFor activeRole)
      interpreter
      activeRole
      request

controlPlaneDeadlineReply :: (ReplyStatus, ByteString.ByteString)
controlPlaneDeadlineReply = (ReplyRequestTimeout, "request-deadline-exceeded\n")

-- | Saturate rather than wrap: a budget wider than 'Int' becomes the widest
-- representable wait, never a negative one.
controlPlaneTimeoutMicros :: Natural -> Int
controlPlaneTimeoutMicros value = fromIntegral (min value (fromIntegral (maxBound :: Int)))

-- | The production obligation. Both refusal statuses are ones
-- 'httpReasonPhrase' already maps, so a refusal renders a complete status line.
--
-- The refusal body carries no exception text. That is a deliberate asymmetry
-- with the integration fixture server, which does carry it: a fixture's job is
-- to name the failure, a production control-plane role's is not to leak it.
--
-- Sprint 4.65: because the body carries nothing, the reason has to go
-- somewhere, and until now it went nowhere — a `500` was the whole surviving
-- record of any handler failure. It is now recorded on the role's own stderr,
-- which is the pod's captured log stream and is not the wire.
controlPlaneResponseObligation
  :: RuntimeRole -> ResponseObligation (ReplyStatus, ByteString.ByteString)
controlPlaneResponseObligation role =
  mkResponseObligation
    (uncurry renderHttpResponse)
    controlPlaneRefusalReply
    (observeControlPlaneRefusal role)
    responseWriteBudgetMicrosDefault

-- | Record a refused control-plane response with its structured reason.
--
-- Sprint 4.65. The status the peer received is included so an operator reading
-- the log can join it to the client's observation, and the role is included
-- because five roles share this implementation and one line of stderr must say
-- which of them refused.
observeControlPlaneRefusal :: RuntimeRole -> ResponseRefusal -> IO ()
observeControlPlaneRefusal role refusal =
  logError
    "control_plane_response_refused"
    [ field "role" (runtimeRoleName role)
    , field "reply_status" (replyStatusCode (fst (controlPlaneRefusalReply refusal)))
    , field "reason" (renderResponseRefusalReason refusal)
    ]

controlPlaneRefusalReply :: ResponseRefusal -> (ReplyStatus, ByteString.ByteString)
controlPlaneRefusalReply refusal = case refusal of
  ResponseHandlerFailed _ -> (ReplyInternalError, "internal-error\n")
  ResponseCancelled _ -> (ReplyServiceUnavailable, "shutting-down\n")
