{-# LANGUAGE OverloadedStrings #-}

-- | Stop the selected kind deployment's Authority backup writer and
-- independently read all of its workload inventories.
module Prodbox.Control.AuthorityBackupWriterRetirement
  ( observeAuthorityBackupWriter
  , stopAuthorityBackupWriter
  )
where

import Control.Concurrent (threadDelay)
import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (encode, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Prodbox.Config.BootstrapProjection (BootstrapProjection)
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshot)
import Prodbox.Control.ServiceSupport (run)
import Prodbox.ControlPlane.AuthorityBackupWriterInventory
  ( backupWriterDeploymentInventoryPath
  , backupWriterDeploymentPath
  , backupWriterPodInventoryPath
  , backupWriterReplicaSetInventoryPath
  , decodeAuthorityBackupWriter
  , decodeEmptyAuthorityBackupInventory
  )
import Prodbox.Lifecycle.Authority.BackupRetirement
  ( BackupRetirementBinding
  , backupRetirementWriterUid
  )
import System.Timeout (timeout)

observeAuthorityBackupWriter :: BootstrapProjection -> IO (Either String (Maybe Text))
observeAuthorityBackupWriter projection =
  withWriterKubeconfig projection readWriter

-- | The selected UID is taken before deletion admission and retained with the
-- operation. A response-loss replay may find the original object already gone.
-- A replacement is an unresolved obligation and cannot be deleted by this call.
stopAuthorityBackupWriter
  :: BootstrapProjection -> BackupRetirementBinding -> IO (Either String ())
stopAuthorityBackupWriter projection binding =
  withWriterKubeconfig projection $ \kubeconfig -> do
    stopped <- timeout (60 * 1000000) (runExceptT (stop kubeconfig))
    pure (maybe (Left "the backup writer's settlement deadline expired") id stopped)
 where
  expected = backupRetirementWriterUid binding
  stop kubeconfig = do
    current <- ExceptT (readWriter kubeconfig)
    case current of
      Just uid
        | Just uid == expected -> do
            let options =
                  object
                    [ "apiVersion" .= ("v1" :: Text)
                    , "kind" .= ("DeleteOptions" :: Text)
                    , "propagationPolicy" .= ("Foreground" :: Text)
                    , "preconditions" .= object ["uid" .= uid]
                    ]
            _ <-
              liftIO $
                kubectl
                  kubeconfig
                  ["delete", "--raw=" <> backupWriterDeploymentPath <> "/authority-backup", "--filename=-"]
                  (LazyByteString.toStrict (encode options))
            pure ()
        | otherwise -> throwE "the backup writer UID differs from the admitted deletion"
      Nothing -> pure ()
    ExceptT (waitForAbsence kubeconfig expected)

withWriterKubeconfig
  :: BootstrapProjection -> (FilePath -> IO (Either String a)) -> IO (Either String a)
withWriterKubeconfig projection action = do
  selected <- withKindKubeconfigSnapshot projection action
  pure (either (const (Left "the selected backup control kubeconfig was refused")) id selected)

waitForAbsence :: FilePath -> Maybe Text -> IO (Either String ())
waitForAbsence kubeconfig expected = do
  observed <- runExceptT $ do
    deployment <- ExceptT (readWriter kubeconfig)
    unless (deployment == Nothing || deployment == expected) $
      throwE "the backup writer was replaced during deletion"
    replicaSets <- ExceptT (readInventory kubeconfig backupWriterReplicaSetInventoryPath)
    pods <- ExceptT (readInventory kubeconfig backupWriterPodInventoryPath)
    noReplicaSets <- except (decodeEmptyAuthorityBackupInventory "apps/v1" "ReplicaSetList" replicaSets)
    noPods <- except (decodeEmptyAuthorityBackupInventory "v1" "PodList" pods)
    pure (deployment == Nothing && noReplicaSets && noPods)
  case observed of
    Left failure -> pure (Left failure)
    Right True -> pure (Right ())
    Right False -> threadDelay 1000000 >> waitForAbsence kubeconfig expected

readWriter :: FilePath -> IO (Either String (Maybe Text))
readWriter kubeconfig =
  fmap
    (>>= decodeAuthorityBackupWriter)
    (readInventory kubeconfig backupWriterDeploymentInventoryPath)

readInventory :: FilePath -> String -> IO (Either String ByteString)
readInventory kubeconfig path = do
  result <- kubectl kubeconfig ["get", "--raw=" <> path] ByteString.empty
  pure $ case result of
    Right (0, body, _) -> Right (encodeUtf8 (Text.pack body))
    _ -> Left "the selected Kubernetes backup workload inventory is unavailable"

kubectl :: FilePath -> [String] -> ByteString -> IO (Either String (Int, String, String))
kubectl kubeconfig arguments =
  run 10 "/usr/bin/kubectl" (["--kubeconfig", kubeconfig, "--request-timeout=8s"] <> arguments)
