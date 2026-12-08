{-# LANGUAGE OverloadedStrings #-}

-- | Primary MinIO plus independent Adapter replication for Authority config
-- blobs.  The aggregate receives a reference only after exact ciphertext
-- read-back from both failure domains.
module Prodbox.ControlPlane.ConfigProductionStore
  ( productionConfigBlobStore
  , productionLocalConfigBlobStore
  )
where

import Data.ByteString qualified as ByteString
import Data.Text qualified as Text
import Prodbox.ControlPlane.AdmissionJournalMirror
  ( observeLocalConfigCiphertext
  , retainLocalConfigCiphertext
  )
import Prodbox.ControlPlane.AuthorityBackupEndpoint
  ( authorityBackupCiphertextBytes
  , authorityBackupDigestText
  , authorityBackupReceiptDigest
  )
import Prodbox.ControlPlane.ConfigBackupClient
  ( ConfigBackupClient (..)
  , ConfigBackupObservation (..)
  )
import Prodbox.ControlPlane.ConfigEndpoint
  ( ConfigBlobObservation (..)
  , ConfigBlobStore (..)
  )
import Prodbox.ControlPlane.InClusterAuthorityStore
  ( InClusterAuthorityStore
  , PrimaryConfigObservation (..)
  , observePrimaryConfigBlob
  , primaryConfigCiphertext
  , primaryConfigReference
  , publishPrimaryConfigBlob
  )
import Prodbox.Lifecycle.Authority.Config (ConfigReference (..))

productionConfigBlobStore
  :: InClusterAuthorityStore
  -> ConfigBackupClient IO
  -> ConfigBlobStore IO
productionConfigBlobStore primaryStore backupClient =
  ConfigBlobStore
    { replicateConfigBlob = replicateBlob
    , observeConfigBlob = observeBlob
    }
 where
  replicateBlob digest canonicalBytes = do
    primary <- publishPrimaryConfigBlob primaryStore digest canonicalBytes
    case primary of
      Left detail -> pure (Left detail)
      Right primaryBlob -> do
        let ciphertext = primaryConfigCiphertext primaryBlob
            reference = primaryConfigReference primaryBlob
            referenceDigest = referenceText reference
        _ <- copyConfigBackup backupClient ciphertext
        observed <- observeConfigBackup backupClient referenceDigest
        pure $ case observed of
          Left err -> Left (Text.pack (show err))
          Right ConfigBackupMissing ->
            Left "config backup copy is missing after publication"
          Right (ConfigBackupCorrupt detail) ->
            Left ("config backup copy is corrupt: " <> detail)
          Right (ConfigBackupCurrent backupCiphertext receipt)
            | authorityBackupCiphertextBytes backupCiphertext /= ciphertext ->
                Left "primary and backup config ciphertext differ"
            | authorityBackupDigestText (authorityBackupReceiptDigest receipt)
                /= referenceDigest ->
                Left "config backup receipt digest mismatch"
            | otherwise -> Right reference

  observeBlob digest reference = do
    primary <- observePrimaryConfigBlob primaryStore digest reference
    case primary of
      PrimaryConfigMissing -> pure ConfigBlobMissing
      PrimaryConfigCorrupt detail -> pure (ConfigBlobCorrupt detail)
      PrimaryConfigUnobservable detail -> pure (ConfigBlobUnobservable detail)
      PrimaryConfigCurrent plaintext primaryBlob -> do
        backup <- observeConfigBackup backupClient (referenceText reference)
        pure $ case backup of
          Left err -> ConfigBlobUnobservable (Text.pack (show err))
          Right ConfigBackupMissing ->
            ConfigBlobCorrupt "Authority aggregate references a missing config backup"
          Right (ConfigBackupCorrupt detail) -> ConfigBlobCorrupt detail
          Right (ConfigBackupCurrent backupCiphertext receipt)
            | authorityBackupCiphertextBytes backupCiphertext
                /= primaryConfigCiphertext primaryBlob ->
                ConfigBlobCorrupt "primary and backup config ciphertext differ"
            | authorityBackupDigestText (authorityBackupReceiptDigest receipt)
                /= referenceText reference ->
                ConfigBlobCorrupt "config backup receipt digest mismatch"
            | ByteString.null plaintext ->
                ConfigBlobCorrupt "decrypted config payload is empty"
            | otherwise -> ConfigBlobCurrent plaintext

productionLocalConfigBlobStore
  :: InClusterAuthorityStore -> FilePath -> ConfigBlobStore IO
productionLocalConfigBlobStore primaryStore custody =
  ConfigBlobStore
    { replicateConfigBlob = publish
    , observeConfigBlob = observe
    }
 where
  publish digest canonical = do
    primary <- publishPrimaryConfigBlob primaryStore digest canonical
    case primary of
      Left failure -> pure (Left failure)
      Right blob -> do
        let reference = primaryConfigReference blob
        replicated <- retainLocalConfigCiphertext custody reference (primaryConfigCiphertext blob)
        pure (reference <$ replicated)
  observe digest reference = do
    primary <- observePrimaryConfigBlob primaryStore digest reference
    case primary of
      PrimaryConfigMissing -> pure ConfigBlobMissing
      PrimaryConfigCorrupt failure -> pure (ConfigBlobCorrupt failure)
      PrimaryConfigUnobservable failure -> pure (ConfigBlobUnobservable failure)
      PrimaryConfigCurrent plaintext blob -> do
        independent <- observeLocalConfigCiphertext custody reference
        pure $ case independent of
          Left failure -> ConfigBlobUnobservable failure
          Right Nothing -> ConfigBlobCorrupt "the local config ciphertext replica is missing"
          Right (Just ciphertext)
            | ciphertext == primaryConfigCiphertext blob -> ConfigBlobCurrent plaintext
            | otherwise -> ConfigBlobCorrupt "local config ciphertext differs from the primary"

referenceText :: ConfigReference -> Text.Text
referenceText (ConfigReference value) = value
