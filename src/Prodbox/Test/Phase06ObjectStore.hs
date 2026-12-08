{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Test.Phase06ObjectStore
  ( MinioFixture
  , minioFixture
  , writeMinioFixture
  , readMinioFixture
  , retireMinioFixture
  ) where

import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Data.Text qualified as Text
import Prodbox.Minio.ObjectStoreNative
  ( ObjectStoreHttpStatusClass (ObjectStoreHttpAuthorization)
  , ObjectStoreS3ErrorCodeClass (ObjectStoreS3SignatureMismatch)
  , deleteIfVersionObserved
  , getObjectVersioned
  , objectStoreGetFailureS3ErrorCodeClass
  , objectStoreGetFailureStatusClass
  , putIfAbsentObserved
  )
import Prodbox.Minio.ObjectStoreTypes
  ( ConditionalDeleteResult (..)
  , ConditionalPutResult (..)
  , ObjectStoreConfig (..)
  , ObjectVersion
  , VersionedObject (..)
  )

-- The fixture's identifier is scoped to one scenario and its payload is public
-- synthetic data. The object-store credential is held by the caller's bracket.
data MinioFixture = MinioFixture !Text.Text !BS.ByteString

minioFixture :: String -> MinioFixture
minioFixture nonce =
  MinioFixture
    (Text.pack ("qualification/phase-06/" ++ nonce))
    (BS8.pack ("phase-06 application object " ++ nonce))

writeMinioFixture :: ObjectStoreConfig -> MinioFixture -> IO (Either String ObjectVersion)
writeMinioFixture config (MinioFixture key bytes) = runExceptT $ do
  absent <- observed "fixture MinIO object absence" (getObjectVersioned config key)
  unless (absent == Nothing) (throwE "the selected MinIO fixture already exists")
  applied <- observed "fixture MinIO conditional write" (putIfAbsentObserved config key bytes)
  version <- case applied of
    ConditionalPutApplied value -> pure value
    ConditionalPutConflict -> throwE "the selected MinIO fixture changed during creation"
  checkReadBack config key bytes version
  pure version

readMinioFixture :: ObjectStoreConfig -> MinioFixture -> ObjectVersion -> IO (Either String ())
readMinioFixture config (MinioFixture key bytes) version =
  runExceptT (checkReadBack config key bytes version)

retireMinioFixture :: ObjectStoreConfig -> MinioFixture -> ObjectVersion -> IO (Either String ())
retireMinioFixture config (MinioFixture key bytes) version = runExceptT $ do
  before <- observed "fixture MinIO pre-delete read-back" (getObjectVersioned config key)
  case before of
    Nothing -> pure ()
    Just (VersionedObject found observedVersion)
      | found == bytes && observedVersion == version -> do
          deleted <-
            observed "fixture MinIO conditional deletion" (deleteIfVersionObserved config key version)
          unless (deleted == ConditionalDeleteApplied) (throwE "the MinIO fixture changed during retirement")
      | otherwise -> throwE "the replacement MinIO object belongs to another writer"
  residue <- observed "fixture MinIO post-delete read-back" (getObjectVersioned config key)
  unless (residue == Nothing) (throwE "the exact MinIO fixture remains present")

checkReadBack
  :: ObjectStoreConfig -> Text.Text -> BS.ByteString -> ObjectVersion -> ExceptT String IO ()
checkReadBack config key bytes version = do
  snapshot <- observed "fixture MinIO data read-back" (getObjectVersioned config key)
  unless
    (snapshot == Just (VersionedObject bytes version))
    (throwE "the selected MinIO fixture bytes or version changed")
  let denied = config {objectStoreSecretKey = "independent-wrong-minio-signing-key"}
  rejected <- ExceptT $ do
    attempt <- getObjectVersioned denied key
    pure $ case attempt of
      Left failure -> Right failure
      Right _ -> Left "MinIO accepted an invalid signing secret"
  let diagnostic = Text.pack rejected
  unless
    ( objectStoreGetFailureStatusClass diagnostic == Just ObjectStoreHttpAuthorization
        && objectStoreGetFailureS3ErrorCodeClass diagnostic == Just ObjectStoreS3SignatureMismatch
    )
    (throwE "MinIO denied-signature observation was unavailable")

observed :: String -> IO (Either String result) -> ExceptT String IO result
observed label action =
  ExceptT (either (const (Left (label ++ " failed"))) Right <$> action)
