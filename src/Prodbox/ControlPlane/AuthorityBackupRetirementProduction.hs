{-# LANGUAGE OverloadedStrings #-}

-- | Admit backup retirement from the selected Authority's own completed
-- genesis journal. The repository is the same CAS used to admit Provider work.
module Prodbox.ControlPlane.AuthorityBackupRetirementProduction
  ( reserveRetainedBackupDeletion
  , reserveRetainedLegacyBackupDeletion
  , confirmRetainedBackupWriterSettlement
  , observeBackupRetirementIamParameters
  , validateRetainedBackupRetirementIntent
  , settleRetainedBackupAccess
  )
where

import Codec.Serialise (serialise)
import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.Bifunctor (first)
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityAdmissionRepository (..)
  , AuthorityAdmissionSnapshot (..)
  )
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( authorityBackupGenesisOperationId
  , authorityBackupGenesisPlan
  )
import Prodbox.ControlPlane.AwsAdminAuthorizedRecoveryProduction
  ( productionObserveAuthorityBackupWriterAbsence
  )
import Prodbox.ControlPlane.TargetMaterialEndpoint (TargetMaterialObservation)
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( AwsCredentialIdentity (AwsAuthorityBackupStore)
  , TargetSecretId (TargetAwsCredential)
  )
import Prodbox.Lifecycle.Authority.Admission
  ( AuthorityAdmissionAggregate
  , authorityAggregateBackupRetirement
  , completeAuthorityBackupRetirementStage
  , reserveAuthorityBackupRetirement
  )
import Prodbox.Lifecycle.Authority.BackupRetirement
  ( BackupRetirementBinding
  , BackupRetirementEvidence (BackupAccessRetired, BackupBackingAbsent, BackupWriterSettled)
  , BackupRetirementProgress
  , backupRetirementBinding
  , backupRetirementGenesisDigest
  , backupRetirementGenesisOperation
  , backupRetirementLegacyClaim
  , backupRetirementTargetReceiptDigest
  , backupRetirementWriterIsSettled
  , digestLegacyBackupKeyId
  , legacyBackupRetirementAccount
  , mkBackupRetirementBinding
  , mkLegacyBackupRetirementBinding
  , mkLegacyBackupRetirementClaim
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminAuthority
  ( AwsAdminAuthorityRepository
  , AwsAdminAuthorityState (AwsAdminAuthorityCompleted)
  , observeAwsAdminAuthority
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( AwsAdminWorkerReceipt
  , AwsAdminWorkerReceiptKind (AwsAdminInstalled, AwsAdminRevoked)
  , awsAdminWorkerReceiptGeneration
  , awsAdminWorkerReceiptKind
  , awsAdminWorkerReceiptTarget
  , awsAdminWorkerReceiptTargetReadBack
  , encodeAwsAdminWorkerReceipt
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( AwsAdminPermitIntent
  , AwsAdminPermitKind (BackupRetirementKind)
  , CredentialIamParameters
  , SignedAwsAdminPermit
  , awsAdminPermitIntentAuthorityScope
  , awsAdminPermitIntentGeneration
  , awsAdminPermitIntentIamParameters
  , awsAdminPermitIntentKind
  , awsAdminPermitIntentOperationId
  , credentialIamParametersLegacyBackupBucket
  , credentialIamParametersUsesScopedBackup
  , encodeAwsAdminPermitIntent
  , isAwsAdminGenesisBackupKind
  , signedAwsAdminPermitIntent
  )
import Prodbox.Lifecycle.CredentialProvisioner.Execution
  ( ProvisionedAccessKeyId
  , provisionedAccessKeyIdText
  )
import Prodbox.Lifecycle.CredentialProvisioner.HarnessCredential (confirmHarnessCredentialReceipt)
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial (operatorMaterialOperationIdText)
import Prodbox.Lifecycle.Decommission.Frame (FrameDigest (FrameDigest))
import Prodbox.Lifecycle.TargetCommitIntent (credentialGenerationValue)

-- | Before the first write, bind the operation to the exact completed genesis
-- intent, live Target generation when present, and selected writer. A replay
-- reads the committed binding because its writer may already have disappeared.
reserveRetainedBackupDeletion
  :: Text
  -> AuthorityAdmissionRepository IO revision
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO awsRevision))
  -> IO (Either Text (Maybe TargetMaterialObservation))
  -> IO (Either Text (Maybe Text))
  -> IO (Either Text BackupRetirementProgress)
reserveRetainedBackupDeletion scope admission resolve observeTarget observeWriter =
  reserveRetainedBackupDeletionWith scope admission resolve observeTarget observeWriter Nothing

reserveRetainedLegacyBackupDeletion
  :: Text
  -> AuthorityAdmissionRepository IO revision
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO awsRevision))
  -> IO (Either Text (Maybe TargetMaterialObservation))
  -> IO (Either Text (Maybe Text))
  -> (SignedAwsAdminPermit -> AwsAdminWorkerReceipt -> IO (Either Text ProvisionedAccessKeyId))
  -> Text
  -> Maybe Text
  -> IO (Either Text BackupRetirementProgress)
reserveRetainedLegacyBackupDeletion scope admission resolve observeTarget observeWriter observeKey account user =
  reserveRetainedBackupDeletionWith
    scope
    admission
    resolve
    observeTarget
    observeWriter
    (Just (account, user, observeKey))

reserveRetainedBackupDeletionWith
  :: Text
  -> AuthorityAdmissionRepository IO revision
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO awsRevision))
  -> IO (Either Text (Maybe TargetMaterialObservation))
  -> IO (Either Text (Maybe Text))
  -> Maybe
       ( Text
       , Maybe Text
       , SignedAwsAdminPermit -> AwsAdminWorkerReceipt -> IO (Either Text ProvisionedAccessKeyId)
       )
  -> IO (Either Text BackupRetirementProgress)
reserveRetainedBackupDeletionWith scope admission resolve observeTarget observeWriter legacy = runExceptT $ do
  snapshot <- ExceptT (readAuthorityAdmission admission)
  let aggregate = authorityAdmissionSnapshotState snapshot
  case authorityAggregateBackupRetirement aggregate of
    Just progress -> existingProgress progress
    Nothing -> do
      (permit, receipt) <- readCompletedBackupGenesis scope resolve
      let intent = signedAwsAdminPermitIntent permit
      bindLegacy <- case legacy of
        Nothing
          | credentialIamParametersUsesScopedBackup (awsAdminPermitIntentIamParameters intent) -> pure id
          | otherwise -> throwE "legacy backup ownership needs recovery before ordinary deletion"
        Just (account, user, observeKey) -> do
          case credentialIamParametersLegacyBackupBucket scope (awsAdminPermitIntentIamParameters intent) of
            Nothing -> throwE "legacy recovery requires the exact disposable signed backup prefix"
            Just _ -> pure ()
          key <- ExceptT (observeKey permit receipt)
          claim <-
            except $
              first
                (Text.pack . show)
                ( mkLegacyBackupRetirementClaim
                    account
                    user
                    (digestLegacyBackupKeyId (provisionedAccessKeyIdText key))
                )
          pure (mkLegacyBackupRetirementBinding claim)
      target <- ExceptT observeTarget
      case target of
        Nothing -> pure ()
        Just _ -> do
          _ <-
            except
              ( first
                  (const "the current backup credential differs from the signed genesis receipt")
                  (confirmHarnessCredentialReceipt receipt target)
              )
          pure ()
      writer <- ExceptT observeWriter
      confirmed <- readCompletedBackupGenesis scope resolve
      unless
        ((permit, receipt) == confirmed)
        (throwE "the retained backup genesis changed during deletion admission")
      original <-
        except $
          first (Text.pack . show) $
            mkBackupRetirementBinding
              operation
              (genesisIntentDigest intent)
              (genesisTargetReceiptDigest receipt)
              (credentialGenerationValue (awsAdminPermitIntentGeneration intent))
              writer
      let binding = bindLegacy original
      next <- except (first (Text.pack . show) (reserveAuthorityBackupRetirement aggregate binding))
      ExceptT (commitBackupRetirement admission snapshot binding next)
 where
  operation = backupGenesisOperation scope
  existingProgress progress
    | backupRetirementGenesisOperation binding /= operation =
        throwE "the retained backup deletion belongs to a different Authority"
    | fmap (\(account, _, _) -> account) legacy
        /= (legacyBackupRetirementAccount <$> backupRetirementLegacyClaim binding) =
        throwE "the retained backup deletion has a different legacy account binding"
    | otherwise = pure progress
   where
    binding = backupRetirementBinding progress

backupGenesisOperation :: Text -> Text
backupGenesisOperation scope =
  authorityBackupGenesisOperationId (authorityBackupGenesisPlan ("authority-backup-store/" <> scope))

readCompletedBackupGenesis
  :: Text
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO revision))
  -> ExceptT Text IO (SignedAwsAdminPermit, AwsAdminWorkerReceipt)
readCompletedBackupGenesis scope resolve = do
  let operation = backupGenesisOperation scope
  repository <- except (resolve operation)
  observed <- ExceptT (first (Text.pack . show) <$> observeAwsAdminAuthority repository)
  case observed of
    AwsAdminAuthorityCompleted permit receipt -> do
      let intent = signedAwsAdminPermitIntent permit
      unless
        ( awsAdminPermitIntentAuthorityScope intent == scope
            && operatorMaterialOperationIdText (awsAdminPermitIntentOperationId intent) == operation
            && awsAdminWorkerReceiptKind receipt == AwsAdminInstalled
            && awsAdminWorkerReceiptTarget receipt == TargetAwsCredential AwsAuthorityBackupStore
            && awsAdminWorkerReceiptGeneration receipt == awsAdminPermitIntentGeneration intent
        )
        (throwE "the retained backup genesis identity differs from the selected Authority")
      unless (isAwsAdminGenesisBackupKind (awsAdminPermitIntentKind intent)) $
        throwE "the retained backup operation is not genesis"
      pure (permit, receipt)
    _ -> throwE "the signed backup genesis needs settlement before deletion"

genesisIntentDigest :: AwsAdminPermitIntent -> FrameDigest
genesisIntentDigest = FrameDigest . SHA256.hash . encodeAwsAdminPermitIntent

genesisTargetReceiptDigest :: AwsAdminWorkerReceipt -> FrameDigest
genesisTargetReceiptDigest = FrameDigest . SHA256.hash . awsAdminWorkerReceiptTargetReadBack

observeBackupRetirementIamParameters
  :: Text
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO revision))
  -> BackupRetirementBinding
  -> IO (Either Text CredentialIamParameters)
observeBackupRetirementIamParameters scope resolve binding = runExceptT $ do
  (permit, receipt) <- readCompletedBackupGenesis scope resolve
  let intent = signedAwsAdminPermitIntent permit
  unless
    ( backupRetirementGenesisOperation binding == backupGenesisOperation scope
        && backupRetirementGenesisDigest binding == genesisIntentDigest intent
        && backupRetirementTargetReceiptDigest binding == genesisTargetReceiptDigest receipt
    )
    (throwE "the retired backup does not match the original signed genesis")
  pure (awsAdminPermitIntentIamParameters intent)

validateRetainedBackupRetirementIntent
  :: Text
  -> (Text -> Either Text (AwsAdminAuthorityRepository IO revision))
  -> AuthorityAdmissionAggregate
  -> AwsAdminPermitIntent
  -> IO (Either Text ())
validateRetainedBackupRetirementIntent scope resolve aggregate intent = runExceptT $ do
  binding <- except (admittedBackupRetirement aggregate intent)
  parameters <- ExceptT (observeBackupRetirementIamParameters scope resolve binding)
  unless
    ( awsAdminPermitIntentAuthorityScope intent == scope
        && awsAdminPermitIntentIamParameters intent == parameters
    )
    (throwE "backup retirement cannot substitute its Authority or IAM program")

admittedBackupRetirement
  :: AuthorityAdmissionAggregate -> AwsAdminPermitIntent -> Either Text BackupRetirementBinding
admittedBackupRetirement aggregate intent = case (authorityAggregateBackupRetirement aggregate, awsAdminPermitIntentKind intent) of
  (Just progress, BackupRetirementKind binding)
    | backupRetirementBinding progress == binding && backupRetirementWriterIsSettled progress ->
        Right binding
  _ -> Left "the selected Authority has no matching settled backup writer"

-- | The Authority independently checks the selected namespace after the host
-- stopped its admitted writer. An operator acknowledgement carries no proof.
confirmRetainedBackupWriterSettlement
  :: AuthorityAdmissionRepository IO revision
  -> IO (Either Text BackupRetirementProgress)
confirmRetainedBackupWriterSettlement admission = runExceptT $ do
  snapshot <- ExceptT (readAuthorityAdmission admission)
  let aggregate = authorityAdmissionSnapshotState snapshot
  progress <-
    maybe (throwE "backup deletion is not admitted") pure (authorityAggregateBackupRetirement aggregate)
  ExceptT productionObserveAuthorityBackupWriterAbsence
  let binding = backupRetirementBinding progress
      identity = LazyByteString.toStrict (serialise binding)
      proof =
        BackupWriterSettled
          (FrameDigest (SHA256.hash ("authority-backup-writer-absent/v1\NUL" <> identity)))
  next <-
    except (first (Text.pack . show) (completeAuthorityBackupRetirementStage aggregate binding proof))
  ExceptT (commitBackupRetirement admission snapshot binding next)

-- | The completed attested execution can only cross its S3 absence journal
-- checkpoint before IAM and Vault. Re-read the same Target through the
-- Authority's independent Agent client before committing the terminal state.
settleRetainedBackupAccess
  :: AuthorityAdmissionRepository IO revision
  -> IO (Either Text (Maybe TargetMaterialObservation))
  -> SignedAwsAdminPermit
  -> AwsAdminWorkerReceipt
  -> IO (Either Text ())
settleRetainedBackupAccess admission observeTarget permit receipt = runExceptT $ do
  snapshot <- ExceptT (readAuthorityAdmission admission)
  let aggregate = authorityAdmissionSnapshotState snapshot
      intent = signedAwsAdminPermitIntent permit
  binding <- except (admittedBackupRetirement aggregate intent)
  unless
    ( awsAdminWorkerReceiptKind receipt == AwsAdminRevoked
        && awsAdminWorkerReceiptTarget receipt == TargetAwsCredential AwsAuthorityBackupStore
        && awsAdminWorkerReceiptGeneration receipt == awsAdminPermitIntentGeneration intent
    )
    (throwE "the completed backup receipt does not bind the revoked generation")
  target <- ExceptT observeTarget
  unless (target == Nothing) (throwE "the backup Target is not absent")
  let record evidence value = first (Text.pack . show) (completeAuthorityBackupRetirementStage value binding evidence)
      proof =
        FrameDigest
          ( SHA256.hash
              ("authority-backup-versions-absent/v1\NUL" <> LazyByteString.toStrict (serialise binding))
          )
      access = FrameDigest (SHA256.hash (encodeAwsAdminWorkerReceipt receipt))
  backing <- except (record (BackupBackingAbsent proof) aggregate)
  next <- except (record (BackupAccessRetired access) backing)
  _ <- ExceptT (commitBackupRetirement admission snapshot binding next)
  pure ()

commitBackupRetirement
  :: AuthorityAdmissionRepository IO revision
  -> AuthorityAdmissionSnapshot revision
  -> BackupRetirementBinding
  -> AuthorityAdmissionAggregate
  -> IO (Either Text BackupRetirementProgress)
commitBackupRetirement admission snapshot binding next
  | authorityAdmissionSnapshotState snapshot == next =
      pure (confirmedProgress next)
  | otherwise = do
      attempted <- compareAndSwapAuthorityAdmission admission (authorityAdmissionRevision snapshot) next
      closing <- readAuthorityAdmission admission
      pure $ do
        actual <- closing
        unless
          (authorityAdmissionSnapshotState actual == next)
          (attempted >> Left "the backup deletion transition was not confirmed by read-back")
        confirmedProgress (authorityAdmissionSnapshotState actual)
 where
  confirmedProgress aggregate =
    case authorityAggregateBackupRetirement aggregate of
      Just progress
        | backupRetirementBinding progress == binding -> Right progress
      _ -> Left "the retained backup deletion binding is unconfirmed"
