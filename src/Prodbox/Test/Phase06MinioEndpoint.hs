{-# LANGUAGE OverloadedStrings #-}

-- | Lease a loopback observer connection to the selected application's MinIO.
-- Credentials cross only the bounded in-scope Kubernetes read and stay in memory.
module Prodbox.Test.Phase06MinioEndpoint (withApplicationMinio) where

import Control.Concurrent (threadDelay)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.Http.Client (defaultHttpConfig, httpRequestRawBounded)
import Prodbox.Minio.ObjectStoreTypes (ObjectStoreConfig (..), defaultObjectStoreBucket)
import Prodbox.Test.Phase06PortForward (withApplicationPortForward)

withApplicationMinio
  :: FilePath
  -> FilePath
  -> (ObjectStoreConfig -> IO (Either String result))
  -> IO (Either String result)
withApplicationMinio kubeconfig cache action = do
  identity <- podIdentity
  case identity of
    Nothing -> pure (Left "the selected application MinIO Pod identity was unavailable")
    Just original -> do
      profile <-
        runWithEnvironment
          environment
          20
          kubectl
          (base ++ ["exec", "minio-0", "--container", "minio", "--", "/bin/sh", "-ec", credentialsScript])
          BS.empty
      case profile of
        Right (0, value, _) -> case BS.split 0 (BS8.pack value) of
          [accessKey, secretKey, final]
            | accessKey == "prodbox-application-minio"
            , BS.length secretKey >= 24 && BS.length secretKey < 512
            , BS.null final ->
                withApplicationPortForward kubeconfig cache "platform-minio" "pod/minio-0" [9000] $
                  observeMinio original accessKey secretKey
          _ -> pure (Left "the scoped application MinIO credential was malformed")
        _ -> pure (Left "the scoped application MinIO credential was unavailable")
 where
  observeMinio original accessKey secretKey [port] = do
    let endpoint = "http://127.0.0.1:" ++ show port
    ready <- awaitHealth endpoint (40 :: Int)
    if ready
      then do
        result <-
          action
            (ObjectStoreConfig endpoint defaultObjectStoreBucket (BS8.unpack accessKey) (BS8.unpack secretKey))
        closing <- podIdentity
        pure $
          if closing == Just original
            then result
            else Left "the application MinIO Pod changed during the observation"
      else pure (Left "the selected application MinIO health endpoint did not respond")
  observeMinio _ _ _ _ = pure (Left "the selected MinIO port mapping was unavailable")
  environment = [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")]
  kubectl = "/usr/bin/kubectl"
  base =
    [ "--kubeconfig"
    , kubeconfig
    , "--cache-dir"
    , cache
    , "--request-timeout=15s"
    , "--namespace"
    , "platform-minio"
    ]
  credentialsScript =
    "printf '%s\\000' \"$(cat /run/minio-credentials/access-key)\" \"$(cat /run/minio-credentials/secret-key)\""
  podIdentity = do
    observed <-
      runWithEnvironment
        environment
        18
        kubectl
        (base ++ ["get", "pod", "minio-0", "-o", "jsonpath={.metadata.uid}"])
        BS.empty
    pure $ case observed of
      Right (0, uid, _) | not (null uid) -> Just uid
      _ -> Nothing
  awaitHealth endpoint remaining = do
    health <-
      httpRequestRawBounded defaultHttpConfig 4096 "GET" [] (endpoint ++ "/minio/health/live") Nothing
    case health of
      Right (200, _) -> pure True
      _
        | remaining <= 1 -> pure False
        | otherwise -> threadDelay 250000 >> awaitHealth endpoint (remaining - 1)
