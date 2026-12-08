{-# LANGUAGE OverloadedStrings #-}

module ControlPlaneConfigEndpoint
  ( controlPlaneConfigEndpointSuite
  )
where

import Codec.Serialise (DeserialiseFailure, deserialiseOrFail, serialise)
import Control.Monad (forM_)
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as ByteString8
import Data.ByteString.Lazy qualified as LazyByteString
import Data.IORef
  ( IORef
  , modifyIORef'
  , newIORef
  , readIORef
  , writeIORef
  )
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Data.Word (Word8)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.ControlPlane.AdmissionJournalMirror
  ( observeLocalConfigCiphertext
  , retainLocalConfigCiphertext
  )
import Prodbox.ControlPlane.AuthenticatedRoleInterpreter
  ( AuthenticatedRolePlainResponseObservation (..)
  , allAuthenticatedRolePlainResponseCauses
  , authenticatedRolePlainResponse
  )
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityAdmissionRepository (..)
  , AuthorityAdmissionSnapshot (..)
  , AuthorityOperationSubmitPayload (..)
  )
import Prodbox.ControlPlane.AuthorityBackupEndpoint
  ( AuthorityBackupBlobObservation
  )
import Prodbox.ControlPlane.CallerPrincipal
  ( CallerPrincipal (..)
  )
import Prodbox.ControlPlane.Client (ControlPlaneResponse (..))
import Prodbox.ControlPlane.Codec
  ( ControlPlaneRequestCodecError (ControlPlaneRequestInvalid)
  , encodeControlPlaneRequest
  )
import Prodbox.ControlPlane.ConfigBackupClient
  ( ConfigBackupClientError (..)
  , decodeConfigBackupResponse
  )
import Prodbox.ControlPlane.ConfigEndpoint
import Prodbox.ControlPlane.Coordinate (mkAuthorityScope)
import Prodbox.ControlPlane.LocalPlatformOperationEndpoint (serveLocalPlatformOperation)
import Prodbox.ControlPlane.LocalPlatformOperationProtocol
  ( LocalPlatformOperationRequest (..)
  , LocalPlatformOperationResponse (..)
  )
import Prodbox.Http.ReplyStatus (ReplyStatus (..), replyStatusCode)
import Prodbox.Lifecycle.Authority.Admission
  ( AuthorityAdmissionAggregate
  , AuthorityAdmissionCommand (..)
  , AuthoritySubmissionGateRefusal (..)
  , LocalPlatformAdmissionDecision (..)
  , LocalPlatformSettlementDecision (..)
  , activeAuthorityEpoch
  , authorityAggregateConfig
  , authorityAggregateSubmissionLedger
  , initialCleanInstallAuthority
  , initialCleanInstallAuthorityWithRegisteredClients
  , stepAuthorityAdmission
  , stepLocalPlatformAdmission
  , stepLocalPlatformSettlement
  )
import Prodbox.Lifecycle.Authority.BackupRepair
  ( BackupHealth (BackupTemporarilyUnavailable)
  , BackupRepairCommand (AssessBackupHealth)
  )
import Prodbox.Lifecycle.Authority.ClientRegistry
  ( clientPrincipalForCaller
  , mkClientSubmissionKey
  , mkRegisteredClientGeneration
  , mkRegisteredClientSlot
  , mkRegisteredClientSpec
  , mkRegisteredClientTable
  )
import Prodbox.Lifecycle.Authority.Config
  ( ConfigDigest (..)
  , ConfigGeneration (..)
  , ConfigReference (..)
  , ConfigSchemaVersion (..)
  , ConfigState (..)
  , InForceConfig (..)
  )
import Prodbox.Lifecycle.Authority.Genesis
  ( AuthorityGenesisCommand (..)
  , BackupReceipt (..)
  , GenesisPlan (..)
  , TargetAgentGenerationReceipt (..)
  )
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformReadBack (..)
  , LocalPlatformRequest (..)
  )
import Prodbox.Runtime.Role (RuntimeRole (GatewayRuntime))
import System.FilePath ((</>))
import System.IO.Temp (withSystemTempDirectory)
import System.Posix.Files (setFileMode)
import TestSupport

decodeConfigProjectionScope
  :: [Word8]
  -> Either DeserialiseFailure ConfigProjectionScope
decodeConfigProjectionScope =
  deserialiseOrFail
    . LazyByteString.pack

data CasBehavior
  = CasApply
  | CasApplyThenLoseResponse
  | CasReject
  deriving (Eq, Show)

data ConfigFixture = ConfigFixture
  { fixtureRepository :: !(ConfigAuthorityRepository IO)
  , fixtureAggregate :: !(IORef (Word, AuthorityAdmissionAggregate))
  , fixtureBlobs :: !(IORef [(ConfigDigest, ByteString)])
  , fixtureBlobOverride :: !(IORef (Maybe ConfigBlobObservation))
  , fixtureReadFailure :: !(IORef (Maybe Text))
  , fixtureCasBehavior :: !(IORef CasBehavior)
  , fixtureCasCalls :: !(IORef Int)
  , fixtureReplicationCalls :: !(IORef Int)
  }

controlPlaneConfigEndpointSuite :: SuiteBuilder ()
controlPlaneConfigEndpointSuite =
  describe "Sprint 4.50 authority-owned in-force config endpoint" $ do
    it "pins every durable config projection scope to its original wire tag" $ do
      let stableScopes =
            [ (ConfigProjectionBootstrapBroker, [129, 0])
            , (ConfigProjectionGatewayRuntime, [129, 1])
            , (ConfigProjectionLifecycleAuthority, [129, 2])
            , (ConfigProjectionProviderWorker, [129, 3])
            , (ConfigProjectionAuthorityBackup, [129, 4])
            , (ConfigProjectionTlsRetention, [129, 5])
            , (ConfigProjectionTargetSecretAgent, [129, 6])
            , (ConfigProjectionOperator, [129, 7])
            , (ConfigProjectionTestHarness, [129, 8])
            , (ConfigProjectionAdminActionRunner, [129, 9])
            , (ConfigProjectionCredentialProvisioner, [129, 10])
            ]
      map (LazyByteString.unpack . serialise . fst) stableScopes
        `shouldBe` map snd stableScopes
      map (decodeConfigProjectionScope . snd) stableScopes
        `shouldBe` map (Right . fst) stableScopes

    it "rejects unknown and structurally invalid config projection wire tags" $ do
      either (const True) (const False) (decodeConfigProjectionScope [129, 11])
        `shouldBe` True
      either (const True) (const False) (decodeConfigProjectionScope [130, 0, 0])
        `shouldBe` True

    it "Sprint 2.126 classifies config decode failures by exact authenticated-role pair" $ do
      let decodeConfig response =
            decodeConfigBackupResponse response
              :: Either ConfigBackupClientError AuthorityBackupBlobObservation
          wrongStatus status
            | replyStatusCode status == 500 = 503
            | otherwise = 500
      forM_ allAuthenticatedRolePlainResponseCauses $ \cause -> do
        let (status, body) = authenticatedRolePlainResponse cause
            known = AuthenticatedRolePlainResponseKnown cause
            invalidAt responseStatus responseBody =
              Left
                ( ConfigBackupResponseInvalid
                    ControlPlaneRequestInvalid
                    ( if responseStatus == replyStatusCode status && responseBody == body
                        then known
                        else AuthenticatedRolePlainResponseOther
                    )
                )
        decodeConfig (ControlPlaneResponse (replyStatusCode status) body)
          `shouldBe` invalidAt (replyStatusCode status) body
        decodeConfig (ControlPlaneResponse (wrongStatus status) body)
          `shouldBe` invalidAt (wrongStatus status) body
        decodeConfig
          (ControlPlaneResponse (replyStatusCode status) ("private-prefix" <> body))
          `shouldBe` invalidAt (replyStatusCode status) ("private-prefix" <> body)
        decodeConfig
          (ControlPlaneResponse (replyStatusCode status) (body <> "private-suffix"))
          `shouldBe` invalidAt (replyStatusCode status) (body <> "private-suffix")
      decodeConfig (ControlPlaneResponse 503 "private-config-response-a")
        `shouldBe` Left
          ( ConfigBackupResponseInvalid
              ControlPlaneRequestInvalid
              AuthenticatedRolePlainResponseOther
          )
      decodeConfig (ControlPlaneResponse 503 "different-private-config-response-b")
        `shouldBe` Left
          ( ConfigBackupResponseInvalid
              ControlPlaneRequestInvalid
              AuthenticatedRolePlainResponseOther
          )

    it "keeps proposals frozen until both genesis read-backs establish backup" $ do
      fixture <- newConfigFixture frozenAuthority
      response <- proposeAuthorityConfig (fixtureRepository fixture) (seedRequest configV1)
      response `shouldBe` ConfigProposalRefusedByGate AuthorityGenesisFrozen
      readIORef (fixtureReplicationCalls fixture) `shouldReturn` 0
      readIORef (fixtureCasCalls fixture) `shouldReturn` 0

    it "seeds only after genesis, replicates before aggregate CAS, and projects by role" $ do
      fixture <- newConfigFixture openedAuthority
      response <- proposeAuthorityConfig (fixtureRepository fixture) (seedRequest configV1)
      identity <- seededIdentity response
      inForceGeneration identity `shouldBe` ConfigGeneration 1
      readIORef (fixtureReplicationCalls fixture) `shouldReturn` 1
      readIORef (fixtureCasCalls fixture) `shouldReturn` 1
      (_, aggregate) <- readIORef (fixtureAggregate fixture)
      authorityAggregateConfig aggregate `shouldBe` ConfigInForce identity
      observeAuthorityConfig (fixtureRepository fixture) ConfigProjectionGatewayRuntime
        `shouldReturn` ConfigObservationObserved
          ConfigProjection
            { configProjectionIdentity = identity
            , configProjectionScope = ConfigProjectionGatewayRuntime
            , configProjectionBytes = projected ConfigProjectionGatewayRuntime configV1
            }

    it "advances by exact generation and converges after an applied CAS response is lost" $ do
      fixture <- seededFixture
      response2 <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (updateRequest 1 configV2)
      identity2 <- advancedIdentity response2
      inForceGeneration identity2 `shouldBe` ConfigGeneration 2
      writeIORef (fixtureCasBehavior fixture) CasApplyThenLoseResponse
      response3 <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (updateRequest 2 configV3)
      identity3 <- advancedIdentity response3
      inForceGeneration identity3 `shouldBe` ConfigGeneration 3
      casBeforeReplay <- readIORef (fixtureCasCalls fixture)
      replicationsBeforeReplay <- readIORef (fixtureReplicationCalls fixture)
      replay <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (updateRequest 1 configV3)
      replay `shouldBe` ConfigProposalAlreadyCurrent identity3
      readIORef (fixtureCasCalls fixture) `shouldReturn` casBeforeReplay
      readIORef (fixtureReplicationCalls fixture) `shouldReturn` replicationsBeforeReplay

    it "retains one local operation and freezes the exact configuration until it settles" $ do
      let caller = CallerOperatorCli
          generation = mustRight (mkRegisteredClientGeneration 1)
          slot = mustRight (mkRegisteredClientSlot 1)
          client = mustRight (mkRegisteredClientSpec (clientPrincipalForCaller caller) slot generation 8)
          clients = mustRight (mkRegisteredClientTable 1 [client])
          scope = mustRight (mkAuthorityScope "prodbox-t-local")
          base = mustRight (initialCleanInstallAuthorityWithRegisteredClients 4 8 clients)
          schema = ConfigSchemaVersion 2
      fixture <- newConfigFixture base
      seed <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (seedRequest configV1) {configProposeSchema = schema}
      identity <- seededIdentity seed
      (revision, seeded) <- readIORef (fixtureAggregate fixture)
      let request =
            LocalPlatformRequest
              { localPlatformAuthority = "prodbox-t-local"
              , localPlatformRootGeneration = Text.replicate 32 "a"
              , localPlatformNodeId = Text.replicate 64 "b"
              , localPlatformAuthoredDigest = Text.replicate 64 "c"
              , localPlatformConfigGeneration = inForceGeneration identity
              , localPlatformConfigDigest = inForceDigest identity
              }
          observation =
            LocalPlatformReadBack
              (localPlatformNodeId request)
              (localPlatformAuthoredDigest request)
              (Text.replicate 64 "d")
          firstKey = mustRight (mkClientSubmissionKey "local-platform-request")
          nextKey = mustRight (mkClientSubmissionKey "local-platform-replay")
          admit = stepLocalPlatformAdmission scope caller generation
          (decision, pending) = mustRight (admit 0 firstKey request seeded)
          submit =
            serveLocalPlatformOperation
              "prodbox-t-local"
              (admissionRepository fixture)
              (verifiedCallerSlotFixture caller 1)
          firstRequest = LocalPlatformOperationAdmit 0 "local-platform-request" request
      operation <- case decision of
        LocalPlatformAdmitted admitted -> pure admitted
        other -> fail ("expected local admission, got " ++ show other)
      submit LocalPlatformOperationObserve `shouldReturn` LocalPlatformOperationObserved 0
      writeIORef (fixtureCasBehavior fixture) CasReject
      first <- submit firstRequest
      first
        `shouldBe` LocalPlatformOperationUnobservable "local platform journal update was not confirmed"
      readIORef (fixtureAggregate fixture) `shouldReturn` (revision, seeded)
      writeIORef (fixtureCasBehavior fixture) CasApplyThenLoseResponse
      submit firstRequest `shouldReturn` LocalPlatformOperationReady operation
      readIORef (fixtureAggregate fixture) `shouldReturn` (revision + 1, pending)
      submit LocalPlatformOperationObserve `shouldReturn` LocalPlatformOperationObserved 1
      submit (LocalPlatformOperationAdmit 1 "local-platform-replay" request)
        `shouldReturn` LocalPlatformOperationReady operation
      deserialiseOrFail (serialise pending) `shouldBe` Right pending
      admit 1 nextKey request pending `shouldBe` Right (LocalPlatformResume operation, pending)
      admit 1 nextKey request {localPlatformNodeId = Text.replicate 64 "e"} pending
        `shouldBe` Right (LocalPlatformAdmissionBusy operation, pending)
      let update = (updateRequest 1 configV2) {configProposeSchema = schema}
          settle = stepLocalPlatformSettlement scope caller generation operation
      proposeAuthorityConfig (fixtureRepository fixture) update
        `shouldReturn` ConfigProposalLocalOperationPending operation
      readIORef (fixtureReplicationCalls fixture) `shouldReturn` 1
      settle observation {observedLocalPlatformNodeId = Text.replicate 64 "e"} pending
        `shouldBe` Right (LocalPlatformSettlementRefused, pending)
      let (settledDecision, settled) = mustRight (settle observation pending)
      settledDecision `shouldBe` LocalPlatformSettlementRecorded
      settle observation settled `shouldBe` Right (LocalPlatformSettlementAlreadyRecorded, settled)
      submit (LocalPlatformOperationSettle operation observation)
        `shouldReturn` LocalPlatformOperationRecorded operation
      readIORef (fixtureAggregate fixture) `shouldReturn` (revision + 2, settled)
      submit firstRequest `shouldReturn` LocalPlatformOperationRecorded operation
      activeAuthorityEpoch settled `shouldBe` Left AuthorityGenesisFrozen
      authorityAggregateSubmissionLedger settled `shouldBe` authorityAggregateSubmissionLedger base
      advanced <- proposeAuthorityConfig (fixtureRepository fixture) update >>= advancedIdentity
      inForceGeneration advanced `shouldBe` ConfigGeneration 2
      (_, newest) <- readIORef (fixtureAggregate fixture)
      let requestV2 =
            request
              { localPlatformConfigGeneration = inForceGeneration advanced
              , localPlatformConfigDigest = inForceDigest advanced
              }
      admit 0 nextKey requestV2 newest `shouldBe` Right (LocalPlatformAdmissionRefused, newest)

    it "confirms local config ciphertext in protected journal custody" $
      withSystemTempDirectory "prodbox-local-config-custody" $ \custody -> do
        setFileMode custody 0o700
        let ciphertext = "fixture ciphertext"
            digest = TextEncoding.decodeUtf8 (hexSha256 ciphertext)
            reference = ConfigReference digest
        observeLocalConfigCiphertext custody reference `shouldReturn` Right Nothing
        retainLocalConfigCiphertext custody reference "wrong bytes"
          `shouldReturn` Left "invalid local config ciphertext"
        retainLocalConfigCiphertext custody reference ciphertext `shouldReturn` Right ()
        retainLocalConfigCiphertext custody reference ciphertext `shouldReturn` Right ()
        observeLocalConfigCiphertext custody reference `shouldReturn` Right (Just ciphertext)
        ByteString8.writeFile (custody </> ("config-" ++ Text.unpack digest ++ ".ciphertext")) "wrong bytes"
        observeLocalConfigCiphertext custody reference
          `shouldReturn` Left "local config ciphertext commitment mismatch"

    it "keeps the existing Authority submission envelope wire tag" $ do
      let previous = LazyByteString.pack [131, 0, 97, 107, 97, 100]
          submission = AuthorityOperationSubmitPayload "k" "d"
      serialise submission `shouldBe` previous
      deserialiseOrFail previous `shouldBe` Right submission

    it "returns the authoritative current projection after a lost aggregate CAS" $ do
      fixture <- seededFixture
      writeIORef (fixtureCasBehavior fixture) CasReject
      response <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (updateRequest 1 configV2)
      case response of
        ConfigProposalConflict (ConfigObservationObserved projection) -> do
          inForceGeneration (configProjectionIdentity projection)
            `shouldBe` ConfigGeneration 1
          configProjectionScope projection `shouldBe` ConfigProjectionOperator
          configProjectionBytes projection
            `shouldBe` projected ConfigProjectionOperator configV1
        other -> expectationFailure ("expected config CAS conflict, got " ++ show other)

    it "distinguishes missing, corrupt, and unobservable config state" $ do
      missingFixture <- newConfigFixture openedAuthority
      observeAuthorityConfig (fixtureRepository missingFixture) ConfigProjectionOperator
        `shouldReturn` ConfigObservationMissing
      fixture <- seededFixture
      writeIORef (fixtureBlobs fixture) []
      observeAuthorityConfig (fixtureRepository fixture) ConfigProjectionOperator
        `shouldReturn` ConfigObservationCorrupt
          "Authority config reference names a missing blob"
      writeIORef
        (fixtureBlobOverride fixture)
        (Just (ConfigBlobCorrupt "ciphertext digest mismatch"))
      observeAuthorityConfig (fixtureRepository fixture) ConfigProjectionOperator
        `shouldReturn` ConfigObservationCorrupt "ciphertext digest mismatch"
      writeIORef (fixtureBlobOverride fixture) (Just (ConfigBlobUnobservable "backup unavailable"))
      observeAuthorityConfig (fixtureRepository fixture) ConfigProjectionOperator
        `shouldReturn` ConfigObservationUnobservable "backup unavailable"
      writeIORef (fixtureReadFailure fixture) (Just "aggregate unavailable")
      observeAuthorityConfig (fixtureRepository fixture) ConfigProjectionOperator
        `shouldReturn` ConfigObservationUnobservable "aggregate unavailable"

    it "freezes config CAS during a later backup outage" $ do
      fixture <- seededFixture
      modifyIORef' (fixtureAggregate fixture) $ \(revision, aggregate) ->
        ( revision + 1
        , snd
            ( stepAuthorityAdmission
                aggregate
                (ApplyAuthorityBackupRepair (AssessBackupHealth BackupTemporarilyUnavailable))
            )
        )
      response <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (updateRequest 1 configV2)
      response `shouldBe` ConfigProposalRefusedByGate AuthorityBackupRepairFrozen

    it "binds observe projection to the authenticated caller and bars services from proposing" $ do
      calls <- newIORef (0 :: Int)
      let repository =
            ConfigAuthorityRepository
              { observeAuthorityConfig = \scope ->
                  pure
                    ( ConfigObservationObserved
                        ConfigProjection
                          { configProjectionIdentity = identityV1
                          , configProjectionScope = scope
                          , configProjectionBytes = projected scope configV1
                          }
                    )
              , proposeAuthorityConfig = \_ -> do
                  modifyIORef' calls (+ 1)
                  pure (ConfigProposalAlreadyCurrent identityV1)
              }
          gateway = verifiedCallerSlotFixture (CallerService GatewayRuntime) 1
          operator = verifiedCallerSlotFixture CallerOperatorCli 1
      mismatched <-
        serveConfigObserveRequest
          4096
          repository
          gateway
          (encodeControlPlaneRequest (ConfigObserveRequest ConfigProjectionOperator))
      mismatched `shouldBe` ConfigEndpointForbidden
      observed <-
        serveConfigObserveRequest
          4096
          repository
          gateway
          ( encodeControlPlaneRequest
              (ConfigObserveRequest ConfigProjectionGatewayRuntime)
          )
      configEndpointHttpStatus observed `shouldBe` ReplyOk
      forbidden <-
        serveConfigProposeCasRequest
          4096
          repository
          gateway
          (encodeControlPlaneRequest (seedRequest configV1))
      forbidden `shouldBe` ConfigEndpointForbidden
      readIORef calls `shouldReturn` 0
      permitted <-
        serveConfigProposeCasRequest
          4096
          repository
          operator
          (encodeControlPlaneRequest (seedRequest configV1))
      permitted `shouldBe` ConfigEndpointRespond (ConfigProposalAlreadyCurrent identityV1)
      readIORef calls `shouldReturn` 1

    it "rejects empty, oversized, non-canonical, and unsupported-schema proposals before writes" $ do
      fixture <- newConfigFixture openedAuthority
      empty <- proposeAuthorityConfig (fixtureRepository fixture) (seedRequest "")
      empty `shouldBe` ConfigProposalInvalid "config proposal must not be empty"
      oversized <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (seedRequest (ByteString8.replicate (configPayloadMaximumBytes + 1) 'x'))
      oversized `shouldBe` ConfigProposalInvalid "config proposal exceeds the compiled bound"
      let nonCanonicalCompiler =
            configCompiler
              { compileCanonicalConfig = \_ _ -> pure (Right configV1)
              }
          repository =
            aggregateConfigAuthorityRepository
              (admissionRepository fixture)
              (blobStore fixture)
              (blobStore fixture)
              nonCanonicalCompiler
      nonCanonical <- proposeAuthorityConfig repository (seedRequest "not-canonical")
      nonCanonical `shouldBe` ConfigProposalInvalid "config proposal is not canonical"
      unsupported <-
        proposeAuthorityConfig
          (fixtureRepository fixture)
          (seedRequest configV1) {configProposeSchema = ConfigSchemaVersion 99}
      case unsupported of
        ConfigProposalRefused _ -> pure ()
        other -> expectationFailure ("expected unsupported-schema refusal, got " ++ show other)
      readIORef (fixtureReplicationCalls fixture) `shouldReturn` 0
      readIORef (fixtureCasCalls fixture) `shouldReturn` 0

newConfigFixture :: AuthorityAdmissionAggregate -> IO ConfigFixture
newConfigFixture aggregate = do
  aggregateRef <- newIORef (1, aggregate)
  blobsRef <- newIORef []
  overrideRef <- newIORef Nothing
  readFailureRef <- newIORef Nothing
  casBehaviorRef <- newIORef CasApply
  casCallsRef <- newIORef 0
  replicationCallsRef <- newIORef 0
  let fixture =
        ConfigFixture
          { fixtureRepository =
              aggregateConfigAuthorityRepository
                repository
                store
                store
                configCompiler
          , fixtureAggregate = aggregateRef
          , fixtureBlobs = blobsRef
          , fixtureBlobOverride = overrideRef
          , fixtureReadFailure = readFailureRef
          , fixtureCasBehavior = casBehaviorRef
          , fixtureCasCalls = casCallsRef
          , fixtureReplicationCalls = replicationCallsRef
          }
      repository = admissionRepository fixture
      store = blobStore fixture
  pure fixture

admissionRepository
  :: ConfigFixture
  -> AuthorityAdmissionRepository IO Word
admissionRepository fixture =
  AuthorityAdmissionRepository
    { readAuthorityAdmission = do
        failed <- readIORef (fixtureReadFailure fixture)
        case failed of
          Just detail -> pure (Left detail)
          Nothing -> do
            (revision, aggregate) <- readIORef (fixtureAggregate fixture)
            pure
              ( Right
                  AuthorityAdmissionSnapshot
                    { authorityAdmissionRevision = revision
                    , authorityAdmissionSnapshotState = aggregate
                    }
              )
    , compareAndSwapAuthorityAdmission = \expected next -> do
        modifyIORef' (fixtureCasCalls fixture) (+ 1)
        behavior <- readIORef (fixtureCasBehavior fixture)
        (revision, _current) <- readIORef (fixtureAggregate fixture)
        if expected /= revision
          then pure (Left "stale aggregate revision")
          else case behavior of
            CasReject -> pure (Left "simulated CAS response loss before apply")
            CasApply -> do
              writeIORef (fixtureAggregate fixture) (revision + 1, next)
              pure (Right ())
            CasApplyThenLoseResponse -> do
              writeIORef (fixtureAggregate fixture) (revision + 1, next)
              pure (Left "simulated CAS response loss after apply")
    }

blobStore :: ConfigFixture -> ConfigBlobStore IO
blobStore fixture =
  ConfigBlobStore
    { replicateConfigBlob = \digest bytes -> do
        modifyIORef' (fixtureReplicationCalls fixture) (+ 1)
        modifyIORef' (fixtureBlobs fixture) ((digest, bytes) :)
        pure (Right (referenceFor digest))
    , observeConfigBlob = \digest reference -> do
        overridden <- readIORef (fixtureBlobOverride fixture)
        case overridden of
          Just result -> pure result
          Nothing -> do
            blobs <- readIORef (fixtureBlobs fixture)
            pure $ case lookup digest blobs of
              Nothing -> ConfigBlobMissing
              Just bytes
                | reference == referenceFor digest -> ConfigBlobCurrent bytes
                | otherwise -> ConfigBlobCorrupt "reference mismatch"
    }

configCompiler :: ConfigPayloadCompiler IO
configCompiler =
  ConfigPayloadCompiler
    { compileCanonicalConfig = \_ -> pure . Right
    , compileConfigProjection = \scope bytes ->
        pure (Right (projected scope bytes))
    }

seededFixture :: IO ConfigFixture
seededFixture = do
  fixture <- newConfigFixture openedAuthority
  response <- proposeAuthorityConfig (fixtureRepository fixture) (seedRequest configV1)
  _ <- seededIdentity response
  pure fixture

seededIdentity :: ConfigProposeCasResponse -> IO InForceConfig
seededIdentity response = case response of
  ConfigProposalSeeded identity -> pure identity
  other -> expectationFailure ("expected config seed, got " ++ show other) >> pure identityV1

advancedIdentity :: ConfigProposeCasResponse -> IO InForceConfig
advancedIdentity response = case response of
  ConfigProposalAdvanced identity -> pure identity
  other -> expectationFailure ("expected config advance, got " ++ show other) >> pure identityV1

seedRequest :: ByteString -> ConfigProposeCasRequest
seedRequest bytes =
  ConfigProposeCasRequest
    { configProposeExpectedGeneration = Nothing
    , configProposeSchema = ConfigSchemaVersion 1
    , configProposeCanonicalBytes = bytes
    }

updateRequest :: Integer -> ByteString -> ConfigProposeCasRequest
updateRequest generation bytes =
  ConfigProposeCasRequest
    { configProposeExpectedGeneration = Just (ConfigGeneration (fromInteger generation))
    , configProposeSchema = ConfigSchemaVersion 1
    , configProposeCanonicalBytes = bytes
    }

referenceFor :: ConfigDigest -> ConfigReference
referenceFor (ConfigDigest digest) = ConfigReference digest

projected :: ConfigProjectionScope -> ByteString -> ByteString
projected scope bytes = ByteString8.pack (show scope) <> ":" <> bytes

configV1 :: ByteString
configV1 = "canonical-v1"

configV2 :: ByteString
configV2 = "canonical-v2"

configV3 :: ByteString
configV3 = "canonical-v3"

frozenAuthority :: AuthorityAdmissionAggregate
frozenAuthority = mustRight (initialCleanInstallAuthority 4 8)

openedAuthority :: AuthorityAdmissionAggregate
openedAuthority = openConfigAuthority frozenAuthority

openConfigAuthority :: AuthorityAdmissionAggregate -> AuthorityAdmissionAggregate
openConfigAuthority initial =
  foldl
    (\aggregate command -> snd (stepAuthorityAdmission aggregate command))
    initial
    [ ApplyAuthorityGenesis
        (BeginGenesisEstablishment (GenesisPlan "config-genesis" "backup/config"))
    , ApplyAuthorityGenesis
        (ObserveTargetAgentGeneration (TargetAgentGenerationReceipt "target-generation-1"))
    , ApplyAuthorityGenesis
        (ObserveBackupReceipt (BackupReceipt "backup-receipt-1"))
    ]

identityV1 :: InForceConfig
identityV1 =
  InForceConfig
    { inForceGeneration = ConfigGeneration 1
    , inForceSchema = ConfigSchemaVersion 1
    , inForceDigest = ConfigDigest digest64
    , inForceReference = ConfigReference digest64
    }
 where
  digest64 = Text.replicate 64 "a"

mustRight :: (Show err) => Either err value -> value
mustRight result = case result of
  Left err -> error (show err)
  Right value -> value
