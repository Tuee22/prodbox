{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Sprint 7.36: the Provider dispatch route admits and executes on separate
-- lanes.
--
-- Admission and execution were already two transitions over the retained
-- aggregate, and the route ran both in one call.  A caller therefore could not
-- obtain the admitted 'OperationId' before the effect happened — which is why
-- the registered-stack create lane had to commit the lifecycle generation that
-- names a stack's cycle /after/ the stack existed, and why an Authority that
-- became unreachable in between left a stack no later cleanup run could
-- address.
--
-- These cases measure the property that fixes it: an admit-only dispatch
-- reaches the Provider Worker zero times and still names its operation, and the
-- execute lane on the same submission key runs it exactly once.
module ControlPlaneAuthorityProviderDispatchLane
  ( controlPlaneAuthorityProviderDispatchLaneSuite
  )
where

import Codec.Serialise (deserialiseOrFail, serialise)
import Prodbox.Ses.InviteEvidence

import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as ByteString8
import Data.ByteString.Lazy qualified as LazyByteString
import Data.IORef (IORef, modifyIORef', newIORef, readIORef, writeIORef)
import Data.List qualified as List
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Word (Word16)
import Prodbox.ControlPlane.AuthenticatedRoleInterpreter
  ( AuthenticatedRoleHandler (..)
  , AuthenticatedRolePlainResponseCause (AuthenticatedRoleReplayUnavailable)
  , AuthenticatedRolePlainResponseObservation (AuthenticatedRolePlainResponseKnown)
  , authenticatedRolePlainResponse
  )
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityAdmissionRepository (..)
  , AuthorityAdmissionSnapshot (..)
  )
import Prodbox.ControlPlane.AuthorityProviderEndpoint
  ( AuthorityProviderDispatchBoundary (..)
  , AuthorityProviderResponseObservation (..)
  , AuthorityProviderResponseShapeObservation (..)
  , AuthorityProviderResponseSizeObservation (..)
  , AuthorityProviderResponseStatusObservation (..)
  , ProviderDispatchLane (ProviderAdmitAndExecute, ProviderAdmitOnly)
  , ProviderDispatchPayload (..)
  , ProviderDispatchResponse (..)
  , authorityProviderDispatchAuthenticatedHandler
  , classifyAuthorityProviderResponse
  , providerDispatchFormatVersion
  , providerDispatchResponseMaximumBytes
  , providerExecutionOutcomeEvidence
  , renderAuthorityProviderResponseObservation
  )
import Prodbox.ControlPlane.CallerPrincipal
  ( CallerPrincipal (CallerOperatorCli, CallerService)
  )
import Prodbox.ControlPlane.Codec
  ( decodeControlPlaneResponse
  , encodeControlPlaneRequest
  , encodeControlPlaneResponse
  )
import Prodbox.ControlPlane.Coordinate (AuthorityScope, mkAuthorityScope)
import Prodbox.ControlPlane.ProviderWorkerExecution
  ( ProviderIntentExecutionResult (ProviderIntentExecutionObserved)
  )
import Prodbox.ControlPlane.RequestAuthentication
  ( RequestNonce
  , RequestSigner
  , VerifiedCallerSlot
  , decodeAndVerifyControlPlaneRequest
  , encodeSignedControlPlaneRequest
  , localRequestSigningCapability
  , mkRequestNonce
  , mkRequestSigner
  , mkRequestVerificationContext
  , mkSigningKeyGeneration
  , signControlPlaneRequest
  , trustedRequestKeyFromSigner
  , verifiedRequestCallerSlot
  )
import Prodbox.ControlPlane.RoleReadiness (noRoleReadinessContribution)
import Prodbox.ControlPlane.Route
  ( ControlPlaneRoute (LifecycleProviderDispatch)
  )
import Prodbox.Http.ReplyStatus (replyStatusCode)
import Prodbox.Lifecycle.Authority.Admission
  ( AuthorityAdmissionAggregate
  , AuthorityAdmissionCommand (ApplyAuthorityGenesis)
  , AuthorityProviderOperation (AuthorityProviderCompleted, AuthorityProviderPending)
  , ProviderOperationCleanupOwner (ProviderOperationUnownedByCleanupRun)
  , StorageCanaryJournal (StorageCanaryPending)
  , authorityAggregateProviderOperations
  , authorityAggregateStorageCanary
  , initialCleanInstallAuthorityWithRegisteredClients
  , reserveAuthorityBackupRetirement
  , settleInterruptedStorageCanaryObservations
  , stepAuthorityAdmission
  )
import Prodbox.Lifecycle.Authority.BackupRetirement
  ( BackupRetirementRefusal (BackupRetirementPrerequisiteMissing)
  , mkBackupRetirementBinding
  )
import Prodbox.Lifecycle.Authority.ClientRegistry
  ( RegisteredClientGeneration
  , RegisteredClientTable
  , clientPrincipalForCaller
  , mkRegisteredClientGeneration
  , mkRegisteredClientSlot
  , mkRegisteredClientSpec
  , mkRegisteredClientTable
  )
import Prodbox.Lifecycle.Authority.Genesis
  ( AuthorityGenesisCommand (..)
  , BackupReceipt (..)
  , GenesisPlan (..)
  , TargetAgentGenerationReceipt (..)
  , authorityEpochGenesis
  )
import Prodbox.Lifecycle.Authority.Submission (OperationId (operationIdClient, operationIdSequence))
import Prodbox.Lifecycle.Decommission.Frame (FrameDigest (FrameDigest))
import Prodbox.Lifecycle.Lease
  ( AuthorityDuration
  , AuthorityTime
  , authorityDurationFromMicros
  , authorityTimeFromMicros
  )
import Prodbox.Lifecycle.ProviderWorker.ProviderWork
  ( ProviderIntent
      ( ObserveProviderAwsScope
      , ObserveSealedSesInviteMail
      , RetiredSesInviteMailObservation
      , StorageCanaryIntent
      )
  , ProviderRevision
  , mkProviderRevision
  , providerIntentCoordinate
  )
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))
import TestSupport

controlPlaneAuthorityProviderDispatchLaneSuite :: SuiteBuilder ()
controlPlaneAuthorityProviderDispatchLaneSuite =
  describe "Sprint 7.36 Provider dispatch admission/execution lanes" $ do
    it "binds the first storage canary to the running Authority's scope before any Worker dispatch" $ do
      let local = storageCanaryScopeFor "prodbox-t-run-owned"
          sibling = storageCanaryScopeFor "prodbox-t-run-sibling"
          fixtureFor scope = newDispatchFixtureFor (StorageCanaryIntent Canary.CanaryReconcile scope) ""
      foreignFixture <- fixtureFor sibling
      dispatch foreignFixture ProviderAdmitOnly
        `shouldReturn` ProviderDispatchRefused "StorageCanaryForeignAuthority"
      fmap (authorityAggregateStorageCanary . snd) (readIORef (fixtureAggregate foreignFixture))
        `shouldReturn` Nothing
      localFixture <- fixtureFor local
      operation <- expectAdmitted =<< dispatch localFixture ProviderAdmitOnly
      aggregate <- snd <$> readIORef (fixtureAggregate localFixture)
      case authorityAggregateStorageCanary aggregate of
        Just (StorageCanaryPending retained Canary.CanaryReconcile _ sameOperation) -> do
          retained `shouldBe` local
          sameOperation `shouldBe` operation
        other -> expectationFailure ("storage-canary admission was not retained: " ++ show other)
      readIORef (fixtureWorkerCalls localFixture) `shouldReturn` 0

    -- The whole point. A caller that must bind durable state to the operation
    -- before its effect happens can now obtain the operation with nothing
    -- executed.
    it "admits without reaching the Provider Worker, and names the operation" $ do
      fixture <- newDispatchFixture
      response <- dispatch fixture ProviderAdmitOnly
      admitted <- expectAdmitted response
      executions <- readIORef (fixtureWorkerCalls fixture)
      executions `shouldBe` 0
      -- The operation exists and is nameable, which is the fact the old lane
      -- could not produce before the effect: a second admission at the same key
      -- answers with the same operation.
      repeated <- expectAdmitted =<< dispatch fixture ProviderAdmitOnly
      repeated `shouldBe` admitted

    it "retains the recovery store while the admitted canary still exists" $ do
      let scope = storageCanaryScopeFor "prodbox-t-run-owned"
          intent = StorageCanaryIntent Canary.CanaryReconcile scope
          digest = FrameDigest (ByteString8.replicate 32 'a')
          binding =
            mustRight (mkBackupRetirementBinding ("genesis-" <> Text.replicate 48 "a") digest digest 1 Nothing)
      fixture <- newDispatchFixtureFor intent Canary.storageCanaryPresentEvidence
      _ <- expectCompleted =<< dispatch fixture ProviderAdmitAndExecute
      aggregate <- snd <$> readIORef (fixtureAggregate fixture)
      let retained = reserveAuthorityBackupRetirement aggregate binding
      assertMutationInvariant
        "delete.preserves_recovery_custody"
        (retained == Left BackupRetirementPrerequisiteMissing)

    it "retains a refused canary observation as unavailable and never replays it as success" $ do
      let scope = storageCanaryScopeFor "prodbox-t-run-owned"
      fixture <- newDispatchFixtureFor (StorageCanaryIntent Canary.CanaryStatus scope) ""
      let refused = fixture {fixtureEvidence = Left "provider observation unavailable"}
      operation <- expectAdmitted =<< dispatch refused ProviderAdmitOnly
      dispatch refused ProviderAdmitAndExecute
        `shouldReturn` ProviderDispatchUnavailable "provider observation unavailable"
      dispatch refused ProviderAdmitAndExecute
        `shouldReturn` ProviderDispatchUnavailable Canary.storageCanaryObservationUnavailable
      readIORef (fixtureWorkerCalls fixture) `shouldReturn` 1
      aggregate <- snd <$> readIORef (fixtureAggregate fixture)
      case Map.lookup
        (operationIdClient operation, operationIdSequence operation)
        (authorityAggregateProviderOperations aggregate) of
        Just (AuthorityProviderCompleted _ _ evidence _) ->
          evidence `shouldBe` Canary.storageCanaryObservationUnavailable
        other -> expectationFailure ("expected an unavailable terminal observation, got " ++ show other)
      authorityAggregateStorageCanary aggregate `shouldBe` Nothing

    it "settles only the owned interrupted observation on an Authority restart" $ do
      let scopeName = "prodbox-t-run-owned"
          scope = storageCanaryScopeFor scopeName
      created <-
        newDispatchFixtureFor
          (StorageCanaryIntent Canary.CanaryReconcile scope)
          Canary.storageCanaryPresentEvidence
      _ <- expectCompleted =<< dispatch created ProviderAdmitAndExecute
      let deleting =
            created
              { fixtureIntent = StorageCanaryIntent Canary.CanaryDelete scope
              , fixtureKey = "canary-deletion"
              }
          observing =
            created
              { fixtureIntent = StorageCanaryIntent Canary.CanaryStatus scope
              , fixtureKey = "canary-observation"
              }
      deleteOperation <- expectAdmitted =<< dispatch deleting ProviderAdmitOnly
      readOperation <- expectAdmitted =<< dispatch observing ProviderAdmitOnly
      (revision, original) <- readIORef (fixtureAggregate created)
      let foreignScope = mustRight (mkAuthorityScope "prodbox-t-run-sibling")
          localScope = mustRight (mkAuthorityScope scopeName)
          restarted = mustRight (settleInterruptedStorageCanaryObservations localScope original)
          operationKey operation = (operationIdClient operation, operationIdSequence operation)
      settleInterruptedStorageCanaryObservations foreignScope original `shouldBe` Right original
      settleInterruptedStorageCanaryObservations localScope restarted `shouldBe` Right restarted
      authorityAggregateStorageCanary restarted `shouldBe` authorityAggregateStorageCanary original
      case Map.lookup (operationKey deleteOperation) (authorityAggregateProviderOperations restarted) of
        Just AuthorityProviderPending {} -> pure ()
        other -> expectationFailure ("expected the deletion to remain pending, got " ++ show other)
      case Map.lookup (operationKey readOperation) (authorityAggregateProviderOperations restarted) of
        Just (AuthorityProviderCompleted _ _ evidence _) ->
          evidence `shouldBe` Canary.storageCanaryObservationUnavailable
        other -> expectationFailure ("expected the interrupted read to be settled, got " ++ show other)
      writeIORef (fixtureAggregate created) (revision + 1, restarted)
      dispatch observing ProviderAdmitAndExecute
        `shouldReturn` ProviderDispatchUnavailable Canary.storageCanaryObservationUnavailable

    it "executes the same operation on a second call at the same key" $ do
      fixture <- newDispatchFixture
      admitted <- expectAdmitted =<< dispatch fixture ProviderAdmitOnly
      completed <- expectCompleted =<< dispatch fixture ProviderAdmitAndExecute
      fst completed `shouldBe` admitted
      snd completed `shouldBe` "scope-evidence"
      executions <- readIORef (fixtureWorkerCalls fixture)
      executions `shouldBe` 1

    -- Re-admitting is not a second effect: the ledger recognizes the retry as
    -- the operation it already admitted, so a lost admission response is safe
    -- to repeat.
    it "keeps a repeated admission free of any execution" $ do
      fixture <- newDispatchFixture
      firstAdmission <- expectAdmitted =<< dispatch fixture ProviderAdmitOnly
      secondAdmission <- expectAdmitted =<< dispatch fixture ProviderAdmitOnly
      secondAdmission `shouldBe` firstAdmission
      executions <- readIORef (fixtureWorkerCalls fixture)
      executions `shouldBe` 0

    -- The historical lane is unchanged, so every caller that never separated
    -- the two steps still admits and executes in one call.
    it "still admits and executes in one call on the execute lane" $ do
      fixture <- newDispatchFixture
      completed <- expectCompleted =<< dispatch fixture ProviderAdmitAndExecute
      snd completed `shouldBe` "scope-evidence"
      executions <- readIORef (fixtureWorkerCalls fixture)
      executions `shouldBe` 1

    -- A payload at the previous version carries no lane at all, and the only
    -- default a handler could pick for a missing one is to execute. The version
    -- refusal is what keeps that from happening silently.
    it "refuses a payload at the superseded format version" $ do
      fixture <- newDispatchFixture
      response <- dispatchAtVersion fixture (providerDispatchFormatVersion - 1) ProviderAdmitOnly
      response `shouldSatisfy` isRefused
      executions <- readIORef (fixtureWorkerCalls fixture)
      executions `shouldBe` 0

    it "retains only sealed invite evidence through authenticated execution and replay" $ do
      receiver <- newInviteMailReceiver
      let intent = ObserveSealedSesInviteMail inviteBucket inviteRecipient (inviteMailReceiverPublicKey receiver)
      evidence <-
        mustRight
          <$> sealInviteMailEvidence
            (inviteMailReceiverPublicKey receiver)
            inviteBucket
            inviteRecipient
            "inbound/fixture-key"
            inviteLink
      fixture <- newDispatchFixtureFor intent evidence
      completed <- expectCompleted =<< dispatch fixture ProviderAdmitAndExecute
      snd completed `shouldBe` evidence
      openInviteMailEvidence receiver inviteBucket inviteRecipient evidence
        `shouldBe` Right (Just ("inbound/fixture-key", inviteLink))
      replay <- expectCompleted =<< dispatch fixture ProviderAdmitOnly
      replay `shouldBe` completed
      readIORef (fixtureWorkerCalls fixture) `shouldReturn` 1
      (_, aggregate) <- readIORef (fixtureAggregate fixture)
      let stored = LazyByteString.toStrict (serialise aggregate)
      stored `shouldSatisfy` ByteString8.isInfixOf (ByteString8.pack (Text.unpack evidence))
      stored `shouldSatisfy` (not . ByteString8.isInfixOf "fixture-one-time-secret")

    it "refuses a plaintext Provider result before the Authority can persist its token" $ do
      receiver <- newInviteMailReceiver
      let intent = ObserveSealedSesInviteMail inviteBucket inviteRecipient (inviteMailReceiverPublicKey receiver)
      fixture <- newDispatchFixtureFor intent ("ses-invite:inbound/fixture-key " <> inviteLink)
      response <- dispatch fixture ProviderAdmitAndExecute
      response `shouldSatisfy` isRefused
      show response `shouldNotContain` "fixture-one-time-secret"
      (_, aggregate) <- readIORef (fixtureAggregate fixture)
      LazyByteString.toStrict (serialise aggregate)
        `shouldSatisfy` (not . ByteString8.isInfixOf "fixture-one-time-secret")

    it "redacts an immutable historical plaintext completion on replay without rewriting its record" $ do
      fixture <-
        newDispatchFixtureFor
          (RetiredSesInviteMailObservation inviteBucket inviteRecipient)
          retiredInviteMailEvidence
      _ <- expectCompleted =<< dispatch fixture ProviderAdmitAndExecute
      (revision, aggregate) <- readIORef (fixtureAggregate fixture)
      -- Model the historical completed row, whose evidence the frozen old
      -- validator admitted. Its envelope and intent bindings stay unchanged.
      let encoded = LazyByteString.toStrict (serialise aggregate)
          oldMarker = LazyByteString.toStrict (serialise retiredInviteMailEvidence)
          historicalEvidence = "ses-invite:inbound/fixture-key " <> inviteLink
          (prefix, suffix) = ByteString8.breakSubstring oldMarker encoded
      suffix `shouldSatisfy` (not . ByteString8.null)
      let tailBytes = ByteString8.drop (ByteString8.length oldMarker) suffix
      tailBytes `shouldSatisfy` (not . ByteString8.isInfixOf oldMarker)
      let historicalBytes =
            LazyByteString.fromStrict
              (prefix <> LazyByteString.toStrict (serialise historicalEvidence) <> tailBytes)
          historical = mustRight (deserialiseOrFail historicalBytes)
      writeIORef (fixtureAggregate fixture) (revision + 1, historical)
      replay <- expectCompleted =<< dispatch fixture ProviderAdmitOnly
      snd replay `shouldBe` retiredInviteMailEvidence
      readIORef (fixtureWorkerCalls fixture) `shouldReturn` 1
      (_, retained) <- readIORef (fixtureAggregate fixture)
      serialise retained `shouldBe` historicalBytes

    it
      "AUTHORITY-PROVIDER-DISPATCH-RESPONSE-INVALID-2026-09-06 classifies response shape without retaining values"
      $ do
        let responseA = ProviderDispatchRefused "private-provider-response-a"
            responseB = ProviderDispatchRefused "different-private-provider-response-b"
            encoded value = LazyByteString.toStrict (encodeControlPlaneResponse value)
            classify = classifyAuthorityProviderResponse 200
            direct = classify (encoded responseA)
            endpointA =
              classify
                (encoded (Right responseA :: Either Text ProviderDispatchResponse))
            endpointB =
              classify
                (encoded (Right responseB :: Either Text ProviderDispatchResponse))
            endpointFailureA =
              classify
                (encoded (Left "private-endpoint-a" :: Either Text ProviderDispatchResponse))
            endpointFailureB =
              classify
                (encoded (Left "private-endpoint-b" :: Either Text ProviderDispatchResponse))
            (plainStatus, plainBody) =
              authenticatedRolePlainResponse AuthenticatedRoleReplayUnavailable
            plain =
              classifyAuthorityProviderResponse (replyStatusCode plainStatus) plainBody
            tokens =
              fmap
                renderAuthorityProviderResponseObservation
                [ direct
                , endpointA
                , endpointFailureA
                , plain
                , classify ByteString8.empty
                , classify "private-other-a"
                ]
        direct
          `shouldBe` observation
            AuthorityProviderResponseStatusSuccess
            AuthorityProviderResponseSizeWithinBound
            AuthorityProviderResponseShapeDirect
        endpointA
          `shouldBe` observation
            AuthorityProviderResponseStatusSuccess
            AuthorityProviderResponseSizeWithinBound
            AuthorityProviderResponseShapeEndpointSuccess
        endpointB `shouldBe` endpointA
        endpointFailureA
          `shouldBe` observation
            AuthorityProviderResponseStatusSuccess
            AuthorityProviderResponseSizeWithinBound
            AuthorityProviderResponseShapeEndpointFailure
        endpointFailureB `shouldBe` endpointFailureA
        plain
          `shouldBe` observation
            AuthorityProviderResponseStatusServerError
            AuthorityProviderResponseSizeWithinBound
            ( AuthorityProviderResponseShapeAuthenticatedPlain
                (AuthenticatedRolePlainResponseKnown AuthenticatedRoleReplayUnavailable)
            )
        classify ByteString8.empty
          `shouldBe` observation
            AuthorityProviderResponseStatusSuccess
            AuthorityProviderResponseSizeEmpty
            AuthorityProviderResponseShapeEmpty
        classify "private-other-a" `shouldBe` classify "different-private-other-b"
        List.nub tokens `shouldBe` tokens
 where
  isRefused response = case response of
    ProviderDispatchRefused _ -> True
    _ -> False

  observation status size shape =
    AuthorityProviderResponseObservation
      { authorityProviderResponseStatusObservation = status
      , authorityProviderResponseSizeObservation = size
      , authorityProviderResponseShapeObservation = shape
      }

-- ---------------------------------------------------------------------------
-- The fixture
-- ---------------------------------------------------------------------------

data DispatchFixture = DispatchFixture
  { fixtureAggregate :: !(IORef (Word, AuthorityAdmissionAggregate))
  , fixtureWorkerCalls :: !(IORef Word)
  , fixtureIntent :: !ProviderIntent
  , fixtureEvidence :: !(Either Text Text)
  , fixtureKey :: !Text
  }

newDispatchFixture :: IO DispatchFixture
newDispatchFixture = newDispatchFixtureFor dispatchIntent "scope-evidence"

newDispatchFixtureFor :: ProviderIntent -> Text -> IO DispatchFixture
newDispatchFixtureFor intent evidence = do
  aggregate <- newIORef (0, openedAuthority)
  calls <- newIORef 0
  pure
    DispatchFixture
      { fixtureAggregate = aggregate
      , fixtureWorkerCalls = calls
      , fixtureIntent = intent
      , fixtureEvidence = Right evidence
      , fixtureKey = "dispatch-lane-key"
      }

dispatch :: DispatchFixture -> ProviderDispatchLane -> IO ProviderDispatchResponse
dispatch fixture = dispatchAtVersion fixture providerDispatchFormatVersion

dispatchAtVersion
  :: DispatchFixture
  -> Word16Version
  -> ProviderDispatchLane
  -> IO ProviderDispatchResponse
dispatchAtVersion fixture version lane = do
  handled <-
    authenticatedHandlerHandle
      (dispatchHandler fixture)
      dispatchCallerSlot
      LifecycleProviderDispatch
      (payloadBytes fixture version lane)
  case handled of
    Nothing -> failWith "the dispatch route was not owned by its own handler"
    Just (_status, body) ->
      case decodeControlPlaneResponse
        providerDispatchResponseMaximumBytes
        (LazyByteString.fromStrict body) of
        Left err -> failWith ("dispatch response did not decode: " <> show err)
        Right response -> pure response

type Word16Version = Word16

dispatchHandler :: DispatchFixture -> AuthenticatedRoleHandler IO
dispatchHandler fixture =
  authorityProviderDispatchAuthenticatedHandler
    providerDispatchResponseMaximumBytes
    (dispatchBoundary fixture)
    unownedFallbackHandler

dispatchBoundary :: DispatchFixture -> AuthorityProviderDispatchBoundary IO Word
dispatchBoundary fixture =
  AuthorityProviderDispatchBoundary
    { authorityProviderAdmissionRepository = admissionRepository fixture
    , authorityProviderDispatchScope = mustRight (mkAuthorityScope "prodbox-t-run-owned")
    , authorityProviderSigningCapability =
        localRequestSigningCapability authoritySigningSigner
    , authorityProviderNow = pure (Right dispatchNow)
    , authorityProviderIntentLifetime = dispatchIntentLifetime
    , authorityProviderRevision = pure (Right dispatchProviderRevision)
    , authorityProviderWorkerDispatch = \_bytes -> do
        modifyIORef' (fixtureWorkerCalls fixture) (+ 1)
        pure
          ( ProviderIntentExecutionObserved (providerIntentCoordinate (fixtureIntent fixture))
              <$> fixtureEvidence fixture
          )
    }

storageCanaryScopeFor :: Text -> Canary.StorageCanaryScope
storageCanaryScopeFor scope =
  mustRight
    ( Canary.parseStorageCanaryScopeWire
        (scope <> ":01234567890123456789012345678901:123456789012:" <> fixtureAwsRegion FixtureUsEast1)
    )

admissionRepository :: DispatchFixture -> AuthorityAdmissionRepository IO Word
admissionRepository fixture =
  AuthorityAdmissionRepository
    { readAuthorityAdmission = do
        (revision, aggregate) <- readIORef (fixtureAggregate fixture)
        pure
          ( Right
              AuthorityAdmissionSnapshot
                { authorityAdmissionRevision = revision
                , authorityAdmissionSnapshotState = aggregate
                }
          )
    , compareAndSwapAuthorityAdmission = \expected next -> do
        (revision, _current) <- readIORef (fixtureAggregate fixture)
        if expected /= revision
          then pure (Left "stale aggregate revision")
          else do
            writeIORef (fixtureAggregate fixture) (revision + 1, next)
            pure (Right ())
    }

unownedFallbackHandler :: AuthenticatedRoleHandler IO
unownedFallbackHandler =
  AuthenticatedRoleHandler
    { authenticatedHandlerReadiness = noRoleReadinessContribution
    , authenticatedHandlerHandle = \_ _ _ -> pure Nothing
    }

payloadBytes :: DispatchFixture -> Word16Version -> ProviderDispatchLane -> ByteString
payloadBytes fixture version lane =
  LazyByteString.toStrict
    ( encodeControlPlaneRequest
        ProviderDispatchPayload
          { providerDispatchVersion = version
          , providerDispatchSubmissionKey = fixtureKey fixture
          , providerDispatchIntent = fixtureIntent fixture
          , providerDispatchCleanupOwner = ProviderOperationUnownedByCleanupRun
          , providerDispatchLane = lane
          }
    )

dispatchIntent :: ProviderIntent
dispatchIntent = ObserveProviderAwsScope

expectAdmitted :: ProviderDispatchResponse -> IO OperationId
expectAdmitted response = case response of
  ProviderDispatchAdmitted operation -> pure operation
  other -> failWith ("expected an admission, got " <> show other)

-- | Sprint 4.97: a fresh execution answers with the whole outcome.
--
-- 'ProviderDispatchExecuted' is what the execute lane now returns when it
-- actually ran something; the two retained-text arms remain the replay answers,
-- because the Authority retains the evidence and not the execution kind.
expectCompleted :: ProviderDispatchResponse -> IO (OperationId, Text)
expectCompleted response = case response of
  ProviderDispatchExecuted operation outcome ->
    pure (operation, providerExecutionOutcomeEvidence outcome)
  ProviderDispatchCompleted operation evidence -> pure (operation, evidence)
  ProviderDispatchAlreadyCompleted operation evidence -> pure (operation, evidence)
  other -> failWith ("expected a completion, got " <> show other)

failWith :: String -> IO value
failWith detail = expectationFailure detail >> error "unreachable"

-- ---------------------------------------------------------------------------
-- The authenticated caller
-- ---------------------------------------------------------------------------

openedAuthority :: AuthorityAdmissionAggregate
openedAuthority =
  foldl
    (\aggregate command -> snd (stepAuthorityAdmission aggregate command))
    ( mustRight
        ( initialCleanInstallAuthorityWithRegisteredClients
            8
            16
            dispatchClientTable
        )
    )
    [ ApplyAuthorityGenesis
        (BeginGenesisEstablishment (GenesisPlan "dispatch-genesis" "backup-prefix"))
    , ApplyAuthorityGenesis
        (ObserveTargetAgentGeneration (TargetAgentGenerationReceipt "target-generation-1"))
    , ApplyAuthorityGenesis
        (ObserveBackupReceipt (BackupReceipt "backup-receipt-1"))
    ]

dispatchClientTable :: RegisteredClientTable
dispatchClientTable =
  mustRight (mkRegisteredClientTable 1 [spec])
 where
  spec =
    mustRight
      ( mkRegisteredClientSpec
          (clientPrincipalForCaller CallerOperatorCli)
          (mustRight (mkRegisteredClientSlot 1))
          dispatchClientGeneration
          16
      )

dispatchClientGeneration :: RegisteredClientGeneration
dispatchClientGeneration = mustRight (mkRegisteredClientGeneration 1)

dispatchProviderRevision :: ProviderRevision
dispatchProviderRevision = mustRight (mkProviderRevision 1)

dispatchNow :: AuthorityTime
dispatchNow = authorityTimeFromMicros 1000

dispatchDeadline :: AuthorityTime
dispatchDeadline = authorityTimeFromMicros 2000

dispatchIntentLifetime :: AuthorityDuration
dispatchIntentLifetime = mustRight (authorityDurationFromMicros 5000)

dispatchMaximumLifetime :: AuthorityDuration
dispatchMaximumLifetime = mustRight (authorityDurationFromMicros 5000)

dispatchAuthorityScope :: AuthorityScope
dispatchAuthorityScope = mustRight (mkAuthorityScope "home")

dispatchRequestSigner :: RequestSigner
dispatchRequestSigner =
  mustRight
    ( mkRequestSigner
        CallerOperatorCli
        (mustRight (mkSigningKeyGeneration 1))
        (ByteString8.pack "0123456789abcdef0123456789abcdef")
    )

-- | The Authority signs the committed intent as itself, never as the caller.
-- 'signProviderCommittedIntentWith' refuses any other principal, which is what
-- binds the inner Provider authorization to the same identity the worker's
-- outer authenticated route trusts.
authoritySigningSigner :: RequestSigner
authoritySigningSigner =
  mustRight
    ( mkRequestSigner
        (CallerService LifecycleAuthorityRuntime)
        (mustRight (mkSigningKeyGeneration 1))
        (ByteString8.pack "abcdef0123456789abcdef0123456789")
    )

dispatchRequestNonce :: RequestNonce
dispatchRequestNonce =
  mustRight (mkRequestNonce (ByteString8.pack "dispatch-lane-nonce"))

dispatchCallerSlot :: VerifiedCallerSlot
dispatchCallerSlot =
  verifiedRequestCallerSlot
    ( mustRight
        ( decodeAndVerifyControlPlaneRequest
            65536
            verificationContext
            (encodeSignedControlPlaneRequest signed)
        )
    )
 where
  signed =
    mustRight
      ( signControlPlaneRequest
          dispatchRequestSigner
          LifecycleProviderDispatch
          LifecycleAuthorityRuntime
          dispatchAuthorityScope
          authorityEpochGenesis
          dispatchDeadline
          dispatchRequestNonce
          ByteString8.empty
      )
  verificationContext =
    mustRight
      ( mkRequestVerificationContext
          (trustedRequestKeyFromSigner dispatchRequestSigner)
          LifecycleProviderDispatch
          LifecycleAuthorityRuntime
          dispatchAuthorityScope
          authorityEpochGenesis
          dispatchDeadline
          dispatchRequestNonce
          dispatchNow
          dispatchMaximumLifetime
      )

mustRight :: (Show err) => Either err value -> value
mustRight result = case result of
  Left err -> error (show err)
  Right value -> value

inviteBucket, inviteRecipient, inviteLink :: Text
inviteBucket = "fixture-capture-mail"
inviteRecipient = "test-1759900000@receive.example.test"
inviteLink = "https://auth.example.test/realms/prodbox/login-actions/action-token?key=fixture-one-time-secret"
