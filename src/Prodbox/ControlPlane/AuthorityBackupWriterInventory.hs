{-# LANGUAGE OverloadedStrings #-}

-- | Shared coordinates and positive, bounded Kubernetes inventory reads for
-- the Authority backup writer in the selected managed control plane.
module Prodbox.ControlPlane.AuthorityBackupWriterInventory
  ( authorityBackupNamespace
  , backupWriterDeploymentPath
  , backupWriterDeploymentInventoryPath
  , backupWriterReplicaSetInventoryPath
  , backupWriterPodInventoryPath
  , decodeAuthorityBackupWriter
  , decodeEmptyAuthorityBackupInventory
  )
where

import Control.Monad (unless)
import Data.Aeson (FromJSON (parseJSON), Value, eitherDecodeStrict', withObject, (.!=), (.:), (.:?))
import Data.Aeson.Types (parseEither)
import Data.Bifunctor (first)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.Text (Text)
import Data.Text qualified as Text

authorityBackupNamespace :: String
authorityBackupNamespace = "authority-backup"

appsNamespacePath, coreNamespacePath, backupWriterDeploymentPath :: String
appsNamespacePath = "/apis/apps/v1/namespaces/" <> authorityBackupNamespace
coreNamespacePath = "/api/v1/namespaces/" <> authorityBackupNamespace
backupWriterDeploymentPath = appsNamespacePath <> "/deployments"

backupWriterDeploymentInventoryPath
  , backupWriterReplicaSetInventoryPath
  , backupWriterPodInventoryPath
    :: String
backupWriterDeploymentInventoryPath = backupWriterDeploymentPath <> "?limit=2"
backupWriterReplicaSetInventoryPath = appsNamespacePath <> "/replicasets?limit=1"
backupWriterPodInventoryPath = coreNamespacePath <> "/pods?limit=1"

data WorkloadInventory = WorkloadInventory !Text !Text !Text !Text ![Value]

instance FromJSON WorkloadInventory where
  parseJSON = withObject "Kubernetes workload list" $ \fields -> do
    api <- fields .: "apiVersion"
    kind <- fields .: "kind"
    metadata <- fields .: "metadata"
    (revision, continuation) <-
      withObject
        "workload list metadata"
        (\entries -> (,) <$> entries .: "resourceVersion" <*> (entries .:? "continue" .!= ""))
        metadata
    WorkloadInventory api kind revision continuation <$> fields .: "items"

-- | This inventory is namespace-local. Any other controller or a paged
-- deployment list preserves the writer's credential for recovery.
decodeAuthorityBackupWriter :: ByteString -> Either String (Maybe Text)
decodeAuthorityBackupWriter bytes = do
  WorkloadInventory _ _ _ continuation entries <- decodeInventory "apps/v1" "DeploymentList" bytes
  case (continuation, entries) of
    ("", []) -> Right Nothing
    ("", [entry]) ->
      Just
        <$> first (const "the backup writer deployment does not match the owned projection") (parseWriter entry)
    _ -> Left "the backup deployment inventory contains unexpected or unobservable controllers"

decodeEmptyAuthorityBackupInventory :: Text -> Text -> ByteString -> Either String Bool
decodeEmptyAuthorityBackupInventory api kind bytes = do
  WorkloadInventory _ _ _ continuation entries <- decodeInventory api kind bytes
  unless
    (not (null entries) || Text.null continuation)
    (Left "the backup workload inventory is empty with an unobserved page")
  pure (null entries)

decodeInventory :: Text -> Text -> ByteString -> Either String WorkloadInventory
decodeInventory api kind bytes = do
  unless
    (ByteString.length bytes <= 64 * 1024)
    (Left "the backup workload inventory exceeds its bound")
  inventory@(WorkloadInventory observedApi observedKind revision _ _) <-
    first (const "the backup workload inventory is invalid") (eitherDecodeStrict' bytes)
  unless
    (observedApi == api && observedKind == kind && not (Text.null revision))
    (Left "the backup workload inventory does not match the request")
  pure inventory

newtype BackupWriter = BackupWriter Text

instance FromJSON BackupWriter where
  parseJSON = withObject "Authority backup Deployment" $ \deployment -> do
    metadata <- deployment .: "metadata"
    uid <- withObject "backup writer metadata" parseMetadata metadata
    spec <- deployment .: "spec"
    template <- withObject "backup writer spec" (.: "template") spec
    podSpec <- withObject "backup writer template" (.: "spec") template
    withObject "backup writer pod spec" validatePodSpec podSpec
    pure (BackupWriter uid)
   where
    parseMetadata fields = do
      name <- fields .: "name"
      namespace <- fields .: "namespace"
      labels <- fields .: "labels"
      uid <- fields .: "uid"
      unless
        ( name == ("authority-backup" :: Text)
            && namespace == Text.pack authorityBackupNamespace
            && not (Text.null uid)
            && Text.length uid <= 128
        )
        (fail "unexpected backup writer identity")
      withObject "backup writer labels" validateLabels labels
      pure uid
    validateLabels labels = do
      name <- labels .: "app.kubernetes.io/name"
      owner <- labels .: "app.kubernetes.io/part-of"
      unless
        (name == ("prodbox-authority-backup" :: Text) && owner == ("prodbox" :: Text))
        (fail "unexpected backup writer labels")
    validatePodSpec spec = do
      account <- spec .: "serviceAccountName"
      containers <- spec .: "containers"
      unless
        (account == ("prodbox-authority-backup" :: Text))
        (fail "unexpected backup writer service account")
      case containers of
        [container] -> withObject "backup writer container" validateContainer container
        _ -> fail "unexpected backup writer containers"
    validateContainer fields = do
      name <- fields .: "name"
      args <- fields .: "args"
      unless
        ( name == ("authority-backup" :: Text)
            && args
              == (["authority-backup", "start", "--config", "/etc/authority-backup/config/config.dhall"] :: [Text])
        )
        (fail "unexpected backup writer entry point")

parseWriter :: Value -> Either String Text
parseWriter value = do
  BackupWriter uid <- parseEither parseJSON value
  pure uid
