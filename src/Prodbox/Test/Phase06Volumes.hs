{-# LANGUAGE OverloadedStrings #-}

-- | Independently verify the live binding to each expected static retained
-- volume and the corresponding deployment-owned host filesystem directory.
module Prodbox.Test.Phase06Volumes
  ( RetainedDirectories
  , observeRetainedDirectories
  )
where

import Control.Exception (IOException, try)
import Control.Monad (forM, unless, (>=>))
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:))
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.List (sort, sortOn)
import Data.Text qualified as Text
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformKeycloak, PlatformMinio, PlatformPulsar, PlatformVscode)
  , applicationMinioVolumeName
  , applicationVscodeVolumeName
  , componentNamespace
  )
import System.FilePath ((</>))
import System.Posix.Files (deviceID, fileID, getSymbolicLinkStatus, isDirectory)
import System.Posix.Types (DeviceID, FileID)

data Volume = Volume
  { volumeName :: !String
  , volumeNamespace :: !String
  , volumeDirectory :: !FilePath
  }

newtype RetainedDirectories = RetainedDirectories [(DeviceID, FileID)]
  deriving (Eq, Show)

observeRetainedDirectories
  :: ([String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> FilePath
  -> IO (Either String RetainedDirectories)
observeRetainedDirectories kubectl root = runExceptT $ do
  found <-
    readKubernetes
      (["get", "pv"] ++ map volumeName expected)
      (withObject "retained volume list" (.: "items"))
  let readName = withObject "retained volume metadata" (.: "name")
      metadata = withObject "retained volume" (.: "metadata")
  observedNames <- except (traverse (parseEither (metadata >=> readName)) found)
  unless (sort observedNames == map volumeName expected) $
    throwE "the selected retained volume list differs from the application catalog"
  bindings <- forM expected $ \volume -> do
    item <- case lookup (volumeName volume) (zip observedNames found) of
      Nothing -> throwE "the selected retained volume is unobservable"
      Just value -> pure value
    (claim, claimUid) <- except (parseEither (volumeBinding volume) item)
    _ <-
      readKubernetes
        ["--namespace", volumeNamespace volume, "get", "pvc", claim]
        (claimBinding volume claim claimUid)
    ExceptT (directoryIdentity (root </> volumeDirectory volume))
  pure (RetainedDirectories bindings)
 where
  expected =
    sortOn
      volumeName
      [ Volume applicationMinioVolumeName (componentNamespace PlatformMinio) "application-minio"
      , Volume applicationVscodeVolumeName (componentNamespace PlatformVscode) "vscode"
      , Volume "postgres-data" (componentNamespace PlatformKeycloak) "postgres/data"
      , Volume "postgres-repo" (componentNamespace PlatformKeycloak) "postgres/repo"
      , Volume "pulsar-bookie" (componentNamespace PlatformPulsar) "pulsar/bookie"
      , Volume "pulsar-pulsar-broker" (componentNamespace PlatformPulsar) "pulsar/pulsar-broker"
      , Volume "pulsar-zookeeper" (componentNamespace PlatformPulsar) "pulsar/zookeeper"
      ]
  readKubernetes arguments parse = ExceptT $ do
    result <- kubectl (arguments ++ ["-o", "json"]) ByteString.empty
    pure $ case result of
      Right (0, output, _) -> eitherDecodeStrict' (BS8.pack output) >>= parseEither parse
      _ -> Left "the selected Kubernetes storage observation is unobservable"

volumeBinding :: Volume -> Value -> Parser (String, Text.Text)
volumeBinding expected = withObject "retained volume" $ \volume -> do
  metadata <- volume .: "metadata"
  uid <- metadata .: "uid"
  spec <- volume .: "spec"
  reclaim <- spec .: "persistentVolumeReclaimPolicy"
  hostPath <- spec .: "hostPath"
  path <- hostPath .: "path"
  claim <- spec .: "claimRef"
  namespace <- claim .: "namespace"
  claimName <- claim .: "name"
  claimUid <- claim .: "uid"
  unless
    ( namespace == volumeNamespace expected
        && path == "/var/lib/prodbox" </> volumeDirectory expected
        && reclaim == ("Retain" :: Text.Text)
        && all (not . Text.null) [uid, claimUid]
        && not (null claimName)
    )
    (fail "the retained volume has a different host path, lifecycle policy or claim owner")
  pure (claimName, claimUid)

claimBinding :: Volume -> String -> Text.Text -> Value -> Parser ()
claimBinding expected claimName claimUid = withObject "retained claim" $ \claim -> do
  metadata <- claim .: "metadata"
  name <- metadata .: "name"
  namespace <- metadata .: "namespace"
  uid <- metadata .: "uid"
  spec <- claim .: "spec"
  volume <- spec .: "volumeName"
  status <- claim .: "status"
  phase <- status .: "phase"
  unless
    ( namespace == volumeNamespace expected
        && name == claimName
        && uid == claimUid
        && volume == volumeName expected
        && phase == ("Bound" :: Text.Text)
    )
    (fail "the retained claim is not bound to the corresponding volume")

directoryIdentity :: FilePath -> IO (Either String (DeviceID, FileID))
directoryIdentity path = do
  observed <- try (getSymbolicLinkStatus path)
  pure $ case observed of
    Right status | isDirectory status -> Right (deviceID status, fileID status)
    Right _ -> Left "the selected retained host path is not a directory"
    Left (_ :: IOException) -> Left "the selected retained host directory is unobservable"
