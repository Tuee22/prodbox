{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Permit-scoped Vault KV-v2 repository for the secret-free AWS-admin
-- execution journal. The path is a SHA-256 coordinate, never a caller
-- identifier, and every write is CAS-confirmed by an exact canonical readback.
module Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecutionVault
  ( vaultAwsAdminExecutionJournalBoundary
  , awsAdminExecutionJournalVaultPath
  , AwsAdminExecutionJournalObservationCause (..)
  , observeAwsAdminExecutionJournalCause
  , renderAwsAdminExecutionJournalObservationCause
  , AwsAdminExecutionJournalRecoveryFlag (..)
  , AwsAdminExecutionJournalPhaseCause (..)
  , AwsAdminExecutionJournalRecoveryObservation (..)
  , observeAwsAdminExecutionJournalRecovery
  , observeAwsAdminCompletedExecutionReceipt
  , observeCompletedAwsAdminCreationKey
  , fixedAwsAdminCompletedExecutionRegression
  , renderAwsAdminExecutionJournalRecoveryObservation
  )
where

import Control.Monad (unless)
import Control.Monad.Trans.State.Strict (get, put, runState)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Base64 qualified as Base64
import Data.Map.Strict qualified as Map
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Numeric (showHex)
import Numeric.Natural (Natural)
import Prodbox.ControlPlane.TargetSecretWorker (encodeTargetWorkerReceipt)
import Prodbox.Http.Client (HttpError (..), renderHttpError)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( AwsAdminExecutionJournalBoundary
  , AwsAdminWorkerReceipt
  , AwsAdminWorkerReceiptKind (AwsAdminInstalled)
  , awsAdminWorkerReceiptKind
  , awsAdminWorkerReceiptTargetReadBack
  , decodeAwsAdminWorkerReceipt
  , encodeAwsAdminWorkerReceipt
  , mkAwsAdminExecutionJournalBoundary
  , validateAwsAdminWorkerReceiptForPermit
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecutionJournal
  ( AwsAdminExecutionJournal
  , AwsAdminExecutionPhase (..)
  , awsAdminExecutionJournalPermit
  , awsAdminExecutionJournalPhase
  , decodeAwsAdminExecutionJournal
  , encodeAwsAdminExecutionJournal
  , initialAwsAdminExecutionJournal
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( SignedAwsAdminPermit
  , encodeSignedAwsAdminPermit
  )
import Prodbox.Lifecycle.CredentialProvisioner.Execution (ProvisionedAccessKeyId)
import Prodbox.Vault.Client
  ( KvV2Cas (KvV2Cas)
  , KvV2ExactVersionSecret (..)
  , KvV2VersionedSecret (..)
  , VaultAddress
  , VaultCasOutcome (..)
  , VaultToken
  , classifyVaultCasOutcome
  , renderVaultCasOutcome
  , vaultKvCasWriteV2
  , vaultKvReadExactVersionV2
  , vaultKvReadVersionedV2
  )
import Prodbox.Vault.Session
  ( VaultSession
  , VaultSessionError (..)
  , VaultSessionOperationError (..)
  , sessionAddress
  , withSessionTokenDetailed
  )

-- | Closed, value-free classification of the exact permit-derived journal
-- read. A successfully read but corrupt value is deliberately @Present@:
-- recovery cares about proof that no worker initialized the coordinate, not
-- about interpreting retained worker state.
data AwsAdminExecutionJournalObservationCause
  = AwsAdminExecutionJournalAbsent
  | AwsAdminExecutionJournalPresent
  | AwsAdminExecutionJournalSessionAcquisitionSealed
  | AwsAdminExecutionJournalSessionAcquisitionForbidden
  | AwsAdminExecutionJournalSessionAcquisitionUnavailable
  | AwsAdminExecutionJournalSessionReloginSealed
  | AwsAdminExecutionJournalSessionReloginForbidden
  | AwsAdminExecutionJournalSessionReloginUnavailable
  | AwsAdminExecutionJournalRequestUnauthorized
  | AwsAdminExecutionJournalRequestClientFailure
  | AwsAdminExecutionJournalRequestServerFailure
  | AwsAdminExecutionJournalRequestUnexpectedStatus
  | AwsAdminExecutionJournalRequestConnectionFailure
  | AwsAdminExecutionJournalRequestTimeout
  | AwsAdminExecutionJournalRequestDecodeFailure
  deriving (Bounded, Enum, Eq, Show)

data AwsAdminExecutionJournalRecoveryFlag
  = AwsAdminExecutionInitialAttempt
  | AwsAdminExecutionRemintUsed
  deriving stock (Bounded, Enum, Eq, Show)

data AwsAdminExecutionJournalPhaseCause
  = AwsAdminExecutionJournalIntentCommitted !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalCreateAttemptPrepared !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalKeyCreated !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalTargetCommitted !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalCleanupRequired !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalCleanupProven !AwsAdminExecutionJournalRecoveryFlag
  | AwsAdminExecutionJournalComplete
  | AwsAdminExecutionJournalBackupBackingAbsent
  | AwsAdminExecutionJournalBackupRetirementComplete
  deriving stock (Eq, Show)

data AwsAdminExecutionJournalRecoveryObservation
  = AwsAdminExecutionJournalRecoveryAbsent
  | AwsAdminExecutionJournalRecoveryPresent !AwsAdminExecutionJournalPhaseCause
  | AwsAdminExecutionJournalRecoveryPermitMismatch
  | AwsAdminExecutionJournalRecoveryInvalid
  | AwsAdminExecutionJournalRecoveryUnobservable !AwsAdminExecutionJournalObservationCause
  deriving stock (Eq, Show)

observeAwsAdminExecutionJournalCause
  :: VaultSession
  -> SignedAwsAdminPermit
  -> IO AwsAdminExecutionJournalObservationCause
observeAwsAdminExecutionJournalCause session permit = do
  observed <-
    withSessionTokenDetailed session $ \token ->
      vaultKvReadVersionedV2
        (sessionAddress session)
        token
        executionJournalVaultMount
        (awsAdminExecutionJournalVaultPath permit)
  pure $ case observed of
    Left (VaultSessionRequestFailed (HttpStatus 404 _)) -> AwsAdminExecutionJournalAbsent
    Left err -> classifyJournalObservationFailure err
    Right _ -> AwsAdminExecutionJournalPresent

observeAwsAdminExecutionJournalRecovery
  :: VaultSession
  -> SignedAwsAdminPermit
  -> IO AwsAdminExecutionJournalRecoveryObservation
observeAwsAdminExecutionJournalRecovery session permit = do
  observed <-
    withSessionTokenDetailed session $ \token ->
      vaultKvReadVersionedV2
        (sessionAddress session)
        token
        executionJournalVaultMount
        (awsAdminExecutionJournalVaultPath permit)
  pure $ case observed of
    Left (VaultSessionRequestFailed (HttpStatus 404 _)) ->
      AwsAdminExecutionJournalRecoveryAbsent
    Left err ->
      AwsAdminExecutionJournalRecoveryUnobservable
        (classifyJournalObservationFailure err)
    Right versioned -> case decodeVersioned versioned of
      Left _ -> AwsAdminExecutionJournalRecoveryInvalid
      Right (_, journal)
        | not (journalPermitMatches permit journal) ->
            AwsAdminExecutionJournalRecoveryPermitMismatch
        | otherwise ->
            AwsAdminExecutionJournalRecoveryPresent
              (classifyJournalPhase (awsAdminExecutionJournalPhase journal))

-- | Recover ordinary receipt metadata from the exact permit-derived journal.
-- Two independent canonical reads must agree. Authority admission still
-- requires its owned outbox publication and a fresh authenticated Agent read.
observeAwsAdminCompletedExecutionReceipt
  :: VaultSession
  -> SignedAwsAdminPermit
  -> IO (Either Text (Maybe AwsAdminWorkerReceipt))
observeAwsAdminCompletedExecutionReceipt session permit =
  observeCompletedReceipt permit readJournal
 where
  readJournal = do
    observed <- withSessionTokenDetailed session $ \token ->
      vaultKvReadVersionedV2
        (sessionAddress session)
        token
        executionJournalVaultMount
        (awsAdminExecutionJournalVaultPath permit)
    pure $ case observed of
      Left (VaultSessionRequestFailed (HttpStatus 404 _)) -> Right Nothing
      Left _ -> Left "execution-journal-completion-unobservable"
      Right versioned -> do
        (_, journal) <-
          either (const (Left "execution-journal-completion-invalid")) Right (decodeVersioned versioned)
        Right (Just journal)

-- | Bind an older installation's AWS key to the completed signed execution.
-- The exact previous KV version contains the key and the same Target receipt.
-- Current journal replacement, pruned history and absent or destroyed versions
-- leave the key unproven. Only a public IAM key ID leaves this read boundary.
observeCompletedAwsAdminCreationKey
  :: VaultSession
  -> SignedAwsAdminPermit
  -> AwsAdminWorkerReceipt
  -> IO (Either Text ProvisionedAccessKeyId)
observeCompletedAwsAdminCreationKey session permit receipt = do
  readResult <- withSessionTokenDetailed session $ \token -> do
    let address = sessionAddress session
        mount = executionJournalVaultMount
        path = awsAdminExecutionJournalVaultPath permit
        latest = vaultKvReadVersionedV2 address token mount path
    firstRead <- latest
    case firstRead of
      Left err -> pure (Left err)
      Right current
        | kvV2VersionedSecretVersion current <= 1 ->
            pure (Right (Left "completed execution has no exact predecessor version"))
        | otherwise -> do
            let previousVersion = kvV2VersionedSecretVersion current - 1
            previous <- vaultKvReadExactVersionV2 address token mount path previousVersion
            closing <- latest
            pure $ do
              retained <- previous
              confirmed <- closing
              pure (confirmCompletedCreationKey permit receipt current previousVersion retained confirmed)
  pure $ case readResult of
    Left _ -> Left "execution journal key provenance is unobservable"
    Right result -> result

confirmCompletedCreationKey
  :: SignedAwsAdminPermit
  -> AwsAdminWorkerReceipt
  -> KvV2VersionedSecret
  -> Natural
  -> KvV2ExactVersionSecret
  -> KvV2VersionedSecret
  -> Either Text ProvisionedAccessKeyId
confirmCompletedCreationKey permit receipt current wanted previous closing = do
  (version, journal) <- decodeVersioned current
  (closingVersion, closed) <- decodeVersioned closing
  unless
    ( journalPermitMatches permit journal
        && version == closingVersion
        && journal == closed
        && awsAdminWorkerReceiptKind receipt == AwsAdminInstalled
        && awsAdminExecutionJournalPhase journal
          == AwsAdminExecutionComplete (encodeAwsAdminWorkerReceipt receipt)
    )
    (Left "the completed execution journal differs from the signed installation receipt")
  unless
    ( kvV2ExactVersionSecretVersion previous == wanted
        && not (kvV2ExactVersionSecretDestroyed previous)
    )
    (Left "the exact execution predecessor is unavailable")
  fields <-
    maybe (Left "the exact execution predecessor is absent") Right (kvV2ExactVersionSecretData previous)
  prior <- decodeJournalFields fields
  unless (journalPermitMatches permit prior) $
    Left "the execution predecessor belongs to a different permit"
  case awsAdminExecutionJournalPhase prior of
    AwsAdminExecutionTargetCommitted key _ target _
      | encodeTargetWorkerReceipt target == awsAdminWorkerReceiptTargetReadBack receipt -> Right key
    _ -> Left "the execution predecessor did not commit the same Target receipt"

-- The raw observer stays private. Diagnostics below return decided facts and
-- cannot hand a caller an observation product from caller-supplied callbacks.
observeCompletedReceipt
  :: (Monad m)
  => SignedAwsAdminPermit
  -> m (Either Text (Maybe AwsAdminExecutionJournal))
  -> m (Either Text (Maybe AwsAdminWorkerReceipt))
observeCompletedReceipt permit observe = do
  first <- observeCandidate
  case first of
    Left detail -> pure (Left detail)
    Right Nothing -> pure (Right Nothing)
    Right (Just (journal, receipt)) -> do
      closing <- observeCandidate
      pure $ case closing of
        Right (Just (actual, confirmed))
          | actual == journal && confirmed == receipt -> Right (Just receipt)
        Left detail -> Left detail
        _ -> Left "execution-journal-completion-changed"
 where
  observeCandidate = do
    observed <- observe
    pure $ do
      current <- observed
      case current of
        Nothing -> Right Nothing
        Just journal -> completedJournalCandidate permit journal

completedJournalCandidate
  :: SignedAwsAdminPermit
  -> AwsAdminExecutionJournal
  -> Either Text (Maybe (AwsAdminExecutionJournal, AwsAdminWorkerReceipt))
completedJournalCandidate permit journal
  | not (journalPermitMatches permit journal) = Left "execution-journal-completion-permit-mismatch"
  | otherwise = candidate (awsAdminExecutionJournalPhase journal)
 where
  candidate phase = case phase of
    AwsAdminExecutionComplete bytes -> completed bytes
    AwsAdminExecutionBackupRetirementComplete bytes -> completed bytes
    _ -> Right Nothing

  completed bytes = do
    receipt <-
      either
        (const (Left "execution-journal-completion-receipt-invalid"))
        Right
        (decodeAwsAdminWorkerReceipt bytes)
    either
      (const (Left "execution-journal-completion-receipt-mismatch"))
      Right
      (validateAwsAdminWorkerReceiptForPermit permit receipt)
    Right (Just (journal, receipt))

classifyJournalPhase
  :: AwsAdminExecutionPhase -> AwsAdminExecutionJournalPhaseCause
classifyJournalPhase phase = case phase of
  AwsAdminExecutionIntentCommitted used ->
    AwsAdminExecutionJournalIntentCommitted (recoveryFlag used)
  AwsAdminExecutionCreateAttemptPrepared _ used ->
    AwsAdminExecutionJournalCreateAttemptPrepared (recoveryFlag used)
  AwsAdminExecutionKeyCreated _ _ used ->
    AwsAdminExecutionJournalKeyCreated (recoveryFlag used)
  AwsAdminExecutionTargetCommitted _ _ _ used ->
    AwsAdminExecutionJournalTargetCommitted (recoveryFlag used)
  AwsAdminExecutionCleanupRequired used ->
    AwsAdminExecutionJournalCleanupRequired (recoveryFlag used)
  AwsAdminExecutionCleanupProven used ->
    AwsAdminExecutionJournalCleanupProven (recoveryFlag used)
  AwsAdminExecutionComplete _ -> AwsAdminExecutionJournalComplete
  AwsAdminExecutionBackupBackingAbsent -> AwsAdminExecutionJournalBackupBackingAbsent
  AwsAdminExecutionBackupRetirementComplete _ -> AwsAdminExecutionJournalBackupRetirementComplete

recoveryFlag :: Bool -> AwsAdminExecutionJournalRecoveryFlag
recoveryFlag used
  | used = AwsAdminExecutionRemintUsed
  | otherwise = AwsAdminExecutionInitialAttempt

classifyJournalObservationFailure
  :: VaultSessionOperationError
  -> AwsAdminExecutionJournalObservationCause
classifyJournalObservationFailure operationError = case operationError of
  VaultSessionAcquisitionFailed sessionError -> case sessionError of
    VaultSessionSealed _ -> AwsAdminExecutionJournalSessionAcquisitionSealed
    VaultSessionForbidden _ -> AwsAdminExecutionJournalSessionAcquisitionForbidden
    VaultSessionUnavailable _ -> AwsAdminExecutionJournalSessionAcquisitionUnavailable
  VaultSessionReloginFailed sessionError -> case sessionError of
    VaultSessionSealed _ -> AwsAdminExecutionJournalSessionReloginSealed
    VaultSessionForbidden _ -> AwsAdminExecutionJournalSessionReloginForbidden
    VaultSessionUnavailable _ -> AwsAdminExecutionJournalSessionReloginUnavailable
  VaultSessionRequestFailed httpError -> case httpError of
    HttpStatus code _
      | code == 401 || code == 403 -> AwsAdminExecutionJournalRequestUnauthorized
      | code >= 400 && code < 500 -> AwsAdminExecutionJournalRequestClientFailure
      | code >= 500 && code < 600 -> AwsAdminExecutionJournalRequestServerFailure
      | otherwise -> AwsAdminExecutionJournalRequestUnexpectedStatus
    HttpConnectionFailure _ -> AwsAdminExecutionJournalRequestConnectionFailure
    HttpTimeout _ -> AwsAdminExecutionJournalRequestTimeout
    HttpDecode _ -> AwsAdminExecutionJournalRequestDecodeFailure

renderAwsAdminExecutionJournalObservationCause
  :: AwsAdminExecutionJournalObservationCause -> Text
renderAwsAdminExecutionJournalObservationCause cause = case cause of
  AwsAdminExecutionJournalAbsent -> "absent"
  AwsAdminExecutionJournalPresent -> "present"
  AwsAdminExecutionJournalSessionAcquisitionSealed -> "session-acquisition/sealed"
  AwsAdminExecutionJournalSessionAcquisitionForbidden -> "session-acquisition/forbidden"
  AwsAdminExecutionJournalSessionAcquisitionUnavailable -> "session-acquisition/unavailable"
  AwsAdminExecutionJournalSessionReloginSealed -> "session-relogin/sealed"
  AwsAdminExecutionJournalSessionReloginForbidden -> "session-relogin/forbidden"
  AwsAdminExecutionJournalSessionReloginUnavailable -> "session-relogin/unavailable"
  AwsAdminExecutionJournalRequestUnauthorized -> "request/unauthorized"
  AwsAdminExecutionJournalRequestClientFailure -> "request/client-failure"
  AwsAdminExecutionJournalRequestServerFailure -> "request/server-failure"
  AwsAdminExecutionJournalRequestUnexpectedStatus -> "request/unexpected-status"
  AwsAdminExecutionJournalRequestConnectionFailure -> "request/connection-failure"
  AwsAdminExecutionJournalRequestTimeout -> "request/timeout"
  AwsAdminExecutionJournalRequestDecodeFailure -> "request/decode-failure"

renderAwsAdminExecutionJournalRecoveryObservation
  :: AwsAdminExecutionJournalRecoveryObservation -> Text
renderAwsAdminExecutionJournalRecoveryObservation observation = case observation of
  AwsAdminExecutionJournalRecoveryAbsent -> "absent"
  AwsAdminExecutionJournalRecoveryPresent phase ->
    "present/" <> renderJournalPhaseCause phase
  AwsAdminExecutionJournalRecoveryPermitMismatch -> "present/permit-mismatch"
  AwsAdminExecutionJournalRecoveryInvalid -> "present/invalid"
  AwsAdminExecutionJournalRecoveryUnobservable cause ->
    "unobservable/" <> renderAwsAdminExecutionJournalObservationCause cause

renderJournalPhaseCause :: AwsAdminExecutionJournalPhaseCause -> Text
renderJournalPhaseCause cause = case cause of
  AwsAdminExecutionJournalIntentCommitted flag ->
    "intent-committed/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalCreateAttemptPrepared flag ->
    "create-attempt-prepared/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalKeyCreated flag ->
    "key-created/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalTargetCommitted flag ->
    "target-committed/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalCleanupRequired flag ->
    "cleanup-required/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalCleanupProven flag ->
    "cleanup-proven/" <> renderRecoveryFlag flag
  AwsAdminExecutionJournalComplete -> "complete"
  AwsAdminExecutionJournalBackupBackingAbsent -> "backup-backing-absent"
  AwsAdminExecutionJournalBackupRetirementComplete -> "backup-retirement-complete"

renderRecoveryFlag :: AwsAdminExecutionJournalRecoveryFlag -> Text
renderRecoveryFlag flag = case flag of
  AwsAdminExecutionInitialAttempt -> "initial-attempt"
  AwsAdminExecutionRemintUsed -> "remint-used"

vaultAwsAdminExecutionJournalBoundary
  :: VaultAddress
  -> VaultToken
  -> SignedAwsAdminPermit
  -> AwsAdminExecutionJournalBoundary IO
vaultAwsAdminExecutionJournalBoundary address token permit =
  mkAwsAdminExecutionJournalBoundary
    readOrInitialize
    commitExact
 where
  initial = initialAwsAdminExecutionJournal permit
  path = awsAdminExecutionJournalVaultPath permit

  readOrInitialize = do
    observed <- observeJournal address token path
    case observed of
      Left detail -> pure (Left detail)
      Right (Just (_, journal)) ->
        pure
          ( if journal == initial || journalPermitMatches permit journal
              then Right journal
              else Left "AWS-admin execution journal permit mismatch"
          )
      Right Nothing -> do
        attempted <- writeJournal address token path 0 initial
        confirmJournal address token path initial attempted

  commitExact expected next = do
    observed <- observeJournal address token path
    case observed of
      Left detail -> pure (Left detail)
      Right (Just (_, current))
        | current == next -> pure (Right next)
      Right (Just (version, current))
        | current == expected -> do
            attempted <- writeJournal address token path version next
            confirmJournal address token path next attempted
        | otherwise -> pure (Left "AWS-admin execution journal CAS conflict")
      Right Nothing
        | expected == initial -> do
            attempted <- writeJournal address token path 0 next
            confirmJournal address token path next attempted
        | otherwise -> pure (Left "AWS-admin execution journal disappeared")

-- The journal decoder already validates the embedded permit. This extra
-- canonical equality check keeps the repository's permit scope explicit.
journalPermitMatches
  :: SignedAwsAdminPermit -> AwsAdminExecutionJournal -> Bool
journalPermitMatches expected = (== expected) . awsAdminExecutionJournalPermit

observeJournal
  :: VaultAddress
  -> VaultToken
  -> Text
  -> IO (Either Text (Maybe (Natural, AwsAdminExecutionJournal)))
observeJournal address token path = do
  observed <-
    vaultKvReadVersionedV2
      address
      token
      executionJournalVaultMount
      path
  pure $ case observed of
    Left (HttpStatus 404 _) -> Right Nothing
    Left err -> Left (renderVaultError err)
    Right versioned -> Just <$> decodeVersioned versioned

decodeVersioned
  :: KvV2VersionedSecret
  -> Either Text (Natural, AwsAdminExecutionJournal)
decodeVersioned versioned = do
  journal <- decodeJournalFields (kvV2VersionedSecretData versioned)
  pure (kvV2VersionedSecretVersion versioned, journal)

decodeJournalFields :: Map.Map Text Text -> Either Text AwsAdminExecutionJournal
decodeJournalFields fields = do
  encoded <- case Map.toList fields of
    [(field, value)]
      | field == executionJournalField -> Right value
    _ -> Left "AWS-admin execution journal fields are invalid"
  bytes <- case Base64.decode (TextEncoding.encodeUtf8 encoded) of
    Left _ -> Left "AWS-admin execution journal base64 is invalid"
    Right value -> Right value
  either
    (Left . Text.take 256 . Text.pack . show)
    Right
    (decodeAwsAdminExecutionJournal bytes)

writeJournal
  :: VaultAddress
  -> VaultToken
  -> Text
  -> Natural
  -> AwsAdminExecutionJournal
  -> IO (Either Text ())
writeJournal address token path expectedVersion journal = do
  written <-
    vaultKvCasWriteV2
      address
      token
      executionJournalVaultMount
      path
      (KvV2Cas expectedVersion)
      ( Map.singleton
          executionJournalField
          ( TextEncoding.decodeUtf8
              (Base64.encode (encodeAwsAdminExecutionJournal journal))
          )
      )
  -- Sprint 4.74: the confirm step below reads back, so this arm only has to
  -- name which of the three failures occurred rather than decide recovery.
  pure $ case classifyVaultCasOutcome written of
    VaultCasApplied _ -> Right ()
    failed -> Left (renderVaultCasOutcome failed)

-- A successful write response is provisional, while a failed response may
-- have been lost after commit. Only exact canonical readback closes the CAS.
confirmJournal
  :: VaultAddress
  -> VaultToken
  -> Text
  -> AwsAdminExecutionJournal
  -> Either Text ()
  -> IO (Either Text AwsAdminExecutionJournal)
confirmJournal address token path expected attempted = do
  observed <- observeJournal address token path
  pure $ case observed of
    Right (Just (_, actual))
      | actual == expected -> Right actual
    Right _ ->
      Left
        ( either
            (<> "; exact readback mismatched")
            (const "AWS-admin execution journal exact readback mismatched")
            attempted
        )
    Left detail ->
      Left
        ( either
            (<> "; readback failed: " <> detail)
            (const detail)
            attempted
        )

awsAdminExecutionJournalVaultPath :: SignedAwsAdminPermit -> Text
awsAdminExecutionJournalVaultPath permit =
  "control-plane/aws-admin-executions/" <> sha256Text (encodeSignedAwsAdminPermit permit)

executionJournalVaultMount :: Text
executionJournalVaultMount = "secret"

executionJournalField :: Text
executionJournalField = "journal_cbor_base64"

sha256Text :: ByteString -> Text
sha256Text = Text.pack . concatMap byteHex . ByteString.unpack . SHA256.hash
 where
  byteHex byte = case showHex byte "" of
    [digit] -> ['0', digit]
    digits -> digits

renderVaultError :: HttpError -> Text
renderVaultError = Text.take 256 . Text.pack . renderHttpError

-- | Fixed read-boundary diagnostics over ordinary journal metadata. No
-- session, proof, signer or callback leaves this function.
fixedAwsAdminCompletedExecutionRegression
  :: SignedAwsAdminPermit
  -> AwsAdminExecutionJournal
  -> AwsAdminExecutionJournal
  -> Either Text [(Text, Bool)]
fixedAwsAdminCompletedExecutionRegression permit completed changed = do
  (_, expected) <- requireComplete completed
  (_, different) <- requireComplete changed
  if expected == different
    then Left "completion regression needs distinct valid receipts"
    else Right ()
  let initial = initialAwsAdminExecutionJournal permit
      cases =
        [
          ( "complete journal requires two independent reads"
          , [Right (Just completed), Right (Just completed)]
          , Right (Just expected)
          , 2
          )
        , ("missing journal is not completion", [Right Nothing], Right Nothing, 1)
        , ("unfinished journal is not completion", [Right (Just initial)], Right Nothing, 1)
        , ("unobservable first read refuses", [Left "fixture unavailable"], Left "fixture unavailable", 1)
        ,
          ( "unobservable closing read refuses"
          , [Right (Just completed), Left "fixture unavailable"]
          , Left "fixture unavailable"
          , 2
          )
        ,
          ( "missing closing journal refuses"
          , [Right (Just completed), Right Nothing]
          , Left "execution-journal-completion-changed"
          , 2
          )
        ,
          ( "changed completed receipt refuses"
          , [Right (Just completed), Right (Just changed)]
          , Left "execution-journal-completion-changed"
          , 2
          )
        ]
      run (name, responses, expectedAnswer, expectedReads) =
        let observe = do
              (remaining, count) <- get
              case remaining of
                [] -> put ([], count + 1) >> pure (Left "fixture unexpected read")
                value : rest -> put (rest, count + 1) >> pure value
            (answer, (unconsumed, observedCount)) = runState (observeCompletedReceipt permit observe) (responses, 0 :: Int)
         in (name, answer == expectedAnswer && null unconsumed && observedCount == expectedReads)
  Right (map run cases)
 where
  requireComplete journal = do
    result <- completedJournalCandidate permit journal
    maybe (Left "completion regression needs completed journal metadata") Right result
