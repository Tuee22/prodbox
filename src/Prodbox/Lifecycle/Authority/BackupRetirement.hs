{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Retained progress for ordinary deletion of a deployment's Authority backup.
module Prodbox.Lifecycle.Authority.BackupRetirement
  ( BackupRetirementBinding
  , mkBackupRetirementBinding
  , LegacyBackupRetirementClaim
  , legacyBackupRetirementAccount
  , legacyBackupRetirementUserId
  , legacyBackupRetirementKeyDigest
  , mkLegacyBackupRetirementClaim
  , digestLegacyBackupKeyId
  , legacyBackupRetirementScope
  , mkLegacyBackupRetirementBinding
  , backupRetirementLegacyClaim
  , backupRetirementGenesisOperation
  , backupRetirementGenesisDigest
  , backupRetirementTargetReceiptDigest
  , backupRetirementGeneration
  , backupRetirementWriterUid
  , backupRetirementOperationId
  , backupGenesisJournalOperation
  , isBackupRetirementOperationId
  , BackupRetirementProgress
  , backupRetirementBinding
  , backupRetirementWriterIsSettled
  , backupRetirementComplete
  , validateBackupRetirementBinding
  , BackupRetirementEvidence (..)
  , BackupRetirementRefusal (..)
  , beginBackupRetirement
  , recordBackupRetirement
  , validateBackupRetirementProgress
  )
where

import Codec.Serialise (Serialise)
import Control.Monad (unless, void)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.ByteString qualified as ByteString
import Data.Char (isAsciiLower, isAsciiUpper, isDigit)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import GHC.Generics (Generic)
import Numeric.Natural (Natural)
import Prodbox.Config.DeploymentScope (isFreshTestKindName)
import Prodbox.Lifecycle.Decommission.Frame (FrameDigest (FrameDigest))

data BackupRetirementBinding
  = BackupRetirementBinding
      { backupRetirementGenesisOperation :: !Text
      , backupRetirementGenesisDigest :: !FrameDigest
      , backupRetirementTargetReceiptDigest :: !FrameDigest
      , backupRetirementGeneration :: !Natural
      , backupRetirementWriterUid :: !(Maybe Text)
      }
  | LegacyBackupRetirementBinding
      { backupRetirementGenesisOperation :: !Text
      , backupRetirementGenesisDigest :: !FrameDigest
      , backupRetirementTargetReceiptDigest :: !FrameDigest
      , backupRetirementGeneration :: !Natural
      , backupRetirementWriterUid :: !(Maybe Text)
      , internalBackupRetirementLegacyClaim :: !LegacyBackupRetirementClaim
      }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

mkBackupRetirementBinding
  :: Text
  -> FrameDigest
  -> FrameDigest
  -> Natural
  -> Maybe Text
  -> Either BackupRetirementRefusal BackupRetirementBinding
mkBackupRetirementBinding operation digest targetReceipt generation writerUid = do
  unless
    ( validGenesisOperation operation
        && validDigest digest
        && validDigest targetReceipt
        && generation > 0
        && maybe True validWriterUid writerUid
    )
    (Left BackupRetirementBindingInvalid)
  pure (BackupRetirementBinding operation digest targetReceipt generation writerUid)
 where
  validWriterUid value =
    not (Text.null value)
      && Text.length value <= 128
      && Text.all (\c -> isAsciiLower c || isAsciiUpper c || isDigit c || c == '-') value

data LegacyBackupRetirementClaim = LegacyBackupRetirementClaim
  { legacyBackupRetirementAccount :: !Text
  , legacyBackupRetirementUserId :: !(Maybe Text)
  , legacyBackupRetirementKeyDigest :: !FrameDigest
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

mkLegacyBackupRetirementClaim
  :: Text -> Maybe Text -> FrameDigest -> Either BackupRetirementRefusal LegacyBackupRetirementClaim
mkLegacyBackupRetirementClaim account user key = do
  unless
    ( Text.length account == 12
        && Text.all isDigit account
        && maybe True validUser user
        && validDigest key
    )
    (Left BackupRetirementBindingInvalid)
  pure (LegacyBackupRetirementClaim account user key)
 where
  validUser value =
    "AIDA" `Text.isPrefixOf` value
      && Text.length value >= 16
      && Text.length value <= 128
      && Text.all
        ( \character -> isAsciiUpper character || isAsciiLower character || isDigit character || character == '_'
        )
        value

digestLegacyBackupKeyId :: Text -> FrameDigest
digestLegacyBackupKeyId = FrameDigest . SHA256.hash . ("legacy-backup-key-id/v1\NUL" <>) . encodeUtf8

legacyBackupRetirementScope :: Text -> Bool
legacyBackupRetirementScope = isFreshTestKindName . Text.unpack

mkLegacyBackupRetirementBinding
  :: LegacyBackupRetirementClaim -> BackupRetirementBinding -> BackupRetirementBinding
mkLegacyBackupRetirementBinding claim binding =
  LegacyBackupRetirementBinding
    (backupRetirementGenesisOperation binding)
    (backupRetirementGenesisDigest binding)
    (backupRetirementTargetReceiptDigest binding)
    (backupRetirementGeneration binding)
    (backupRetirementWriterUid binding)
    claim

backupRetirementLegacyClaim :: BackupRetirementBinding -> Maybe LegacyBackupRetirementClaim
backupRetirementLegacyClaim binding = case binding of
  BackupRetirementBinding {} -> Nothing
  LegacyBackupRetirementBinding {internalBackupRetirementLegacyClaim = claim} -> Just claim

backupRetirementOperationId :: BackupRetirementBinding -> Text
backupRetirementOperationId = ("backup-retire-" <>) . backupRetirementGenesisOperation

backupGenesisJournalOperation :: Text
backupGenesisJournalOperation = "authority-backup-genesis"

isBackupRetirementOperationId :: Text -> Bool
isBackupRetirementOperationId = maybe False validGenesisOperation . Text.stripPrefix "backup-retire-"

validGenesisOperation :: Text -> Bool
validGenesisOperation operation = case Text.stripPrefix "genesis-" operation of
  Just suffix -> Text.length suffix == 48 && Text.all (\c -> isDigit c || c >= 'a' && c <= 'f') suffix
  Nothing -> False

data BackupRetirementProgress = BackupRetirementProgress
  { backupRetirementBinding :: !BackupRetirementBinding
  , backupRetirementStage :: !BackupRetirementStage
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data BackupRetirementStage
  = DeleteAdmitted
  | WriterSettled !FrameDigest
  | BackingAbsent !FrameDigest !FrameDigest
  | AccessRetired !FrameDigest !FrameDigest !FrameDigest
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

backupRetirementComplete :: BackupRetirementProgress -> Bool
backupRetirementComplete progress = case backupRetirementStage progress of
  AccessRetired {} -> True
  _ -> False

backupRetirementWriterIsSettled :: BackupRetirementProgress -> Bool
backupRetirementWriterIsSettled progress = case backupRetirementStage progress of
  DeleteAdmitted -> False
  _ -> True

-- | Constructed by the effect interpreters after their independent reads.
-- These inputs are internal to the Authority. The wire accepts observations
-- of retained progress, and does not accept assertions of resource absence.
data BackupRetirementEvidence
  = BackupWriterSettled !FrameDigest
  | BackupBackingAbsent !FrameDigest
  | BackupAccessRetired !FrameDigest
  deriving stock (Eq, Show)

data BackupRetirementRefusal
  = BackupRetirementBindingInvalid
  | BackupRetirementAlreadyBound
  | BackupRetirementUncommitted
  | BackupRetirementPrerequisiteMissing
  | BackupRetirementEvidenceInvalid
  | BackupRetirementEvidenceConflict
  deriving stock (Eq, Show)

beginBackupRetirement
  :: BackupRetirementBinding
  -> Maybe BackupRetirementProgress
  -> Either BackupRetirementRefusal BackupRetirementProgress
beginBackupRetirement binding current = case current of
  Nothing -> do
    validateBackupRetirementBinding binding
    pure (BackupRetirementProgress binding DeleteAdmitted)
  Just progress
    | binding == backupRetirementBinding progress -> Right progress
    | otherwise -> Left BackupRetirementAlreadyBound

recordBackupRetirement
  :: BackupRetirementBinding
  -> BackupRetirementEvidence
  -> Maybe BackupRetirementProgress
  -> Either BackupRetirementRefusal BackupRetirementProgress
recordBackupRetirement binding evidence current = do
  progress <- maybe (Left BackupRetirementUncommitted) Right current
  unless (binding == backupRetirementBinding progress) (Left BackupRetirementAlreadyBound)
  let stage = backupRetirementStage progress
      accept digest next
        | validDigest digest = Right next
        | otherwise = Left BackupRetirementEvidenceInvalid
      replay expected actual
        | expected == actual = Right stage
        | otherwise = Left BackupRetirementEvidenceConflict
  next <- case (stage, evidence) of
    (DeleteAdmitted, BackupWriterSettled writer) -> accept writer (WriterSettled writer)
    (WriterSettled writer, BackupBackingAbsent backing) -> accept backing (BackingAbsent writer backing)
    (BackingAbsent writer backing, BackupAccessRetired access) -> accept access (AccessRetired writer backing access)
    (WriterSettled writer, BackupWriterSettled readBack) -> replay writer readBack
    (BackingAbsent writer _, BackupWriterSettled readBack) -> replay writer readBack
    (AccessRetired writer _ _, BackupWriterSettled readBack) -> replay writer readBack
    (BackingAbsent _ backing, BackupBackingAbsent readBack) -> replay backing readBack
    (AccessRetired _ backing _, BackupBackingAbsent readBack) -> replay backing readBack
    (AccessRetired _ _ access, BackupAccessRetired readBack) -> replay access readBack
    _ -> Left BackupRetirementPrerequisiteMissing
  pure progress {backupRetirementStage = next}

validateBackupRetirementProgress :: BackupRetirementProgress -> Either BackupRetirementRefusal ()
validateBackupRetirementProgress progress = do
  validateBackupRetirementBinding (backupRetirementBinding progress)
  let digests = case backupRetirementStage progress of
        DeleteAdmitted -> []
        WriterSettled writer -> [writer]
        BackingAbsent writer backing -> [writer, backing]
        AccessRetired writer backing access -> [writer, backing, access]
  unless (all validDigest digests) (Left BackupRetirementEvidenceInvalid)

validateBackupRetirementBinding :: BackupRetirementBinding -> Either BackupRetirementRefusal ()
validateBackupRetirementBinding binding = do
  _ <-
    mkBackupRetirementBinding
      (backupRetirementGenesisOperation binding)
      (backupRetirementGenesisDigest binding)
      (backupRetirementTargetReceiptDigest binding)
      (backupRetirementGeneration binding)
      (backupRetirementWriterUid binding)
  case backupRetirementLegacyClaim binding of
    Nothing -> pure ()
    Just claim ->
      void $
        mkLegacyBackupRetirementClaim
          (legacyBackupRetirementAccount claim)
          (legacyBackupRetirementUserId claim)
          (legacyBackupRetirementKeyDigest claim)

validDigest :: FrameDigest -> Bool
validDigest (FrameDigest digest) = ByteString.length digest == 32
