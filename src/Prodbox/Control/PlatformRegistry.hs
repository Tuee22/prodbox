{-# LANGUAGE OverloadedStrings #-}

-- | The in-cluster platform registry and the delivery of pinned images into a
-- kind node (phase 6 tasks P06-T01 and P06-T02). Pure planning lives here; the
-- effects use the same bounded subprocess boundary as the other control modules.
--
-- The registry keeps its blobs on the scope root, which kind mounts into the
-- node at @/var/lib/prodbox@, so its contents survive node recreation. Workloads
-- reference images by a stable local name; the registry itself and anything the
-- registry depends on are loaded directly into the node's containerd from the
-- retained pinned archive, so bootstrap never depends on the registry it starts.
module Prodbox.Control.PlatformRegistry
  ( platformRegistryNamespace
  , platformRegistryNodePort
  , platformRegistryDataDirectory
  , nodeImageReference
  , platformRegistryManifest
  , loadImageIntoNode
  , publishImage
  ) where

import Data.ByteString qualified as ByteString
import Data.Char (isAlphaNum)
import Data.List (isInfixOf)
import Prodbox.Control.ServiceSupport (ServiceStep (..))
import Prodbox.PublicImagePins (isImageDigest)

platformRegistryNamespace :: String
platformRegistryNamespace = "platform-registry"

-- | The node port the registry Service is published on. The kind plan maps the
-- scope's host HTTP port to it, and node-local pulls use @127.0.0.1@ with it.
platformRegistryNodePort :: Int
platformRegistryNodePort = 30080

-- | Where blobs live inside the node: a directory of the mounted scope root.
platformRegistryDataDirectory :: FilePath
platformRegistryDataDirectory = "/var/lib/prodbox/registry-data"

-- | The stable name a pinned image carries inside the node's containerd:
-- @prodbox.local/platform/NAME:DIGEST12@, where @NAME@ is the last repository
-- segment and the tag is the first twelve hex digits of the pinned digest. The
-- name is a function of the pin, so a changed pin is a different name.
nodeImageReference :: String -> String -> Either String String
nodeImageReference source digest
  | not (isImageDigest digest) = Left ("not a sha256 digest: " ++ digest)
  | null name = Left ("image source has no repository name: " ++ source)
  | otherwise = Right ("prodbox.local/platform/" ++ name ++ ":" ++ take 12 (drop 7 digest))
 where
  withoutTag = takeWhile (/= ':') (reverse (takeWhile (/= '/') (reverse source)))
  name = map sanitize withoutTag
  sanitize c = if isAlphaNum c || c `elem` ("-_." :: String) then c else '-'

-- | The registry's manifests: a namespace, a single-replica Deployment on the
-- retained directory, and a NodePort Service. @imageReference@ is the node-local
-- name from 'nodeImageReference'; the Pod never pulls.
platformRegistryManifest :: String -> ByteString.ByteString
platformRegistryManifest imageReference =
  ByteString.concat
    [ pack
        ( unlines
            [ "apiVersion: v1"
            , "kind: Namespace"
            , "metadata: {name: " ++ platformRegistryNamespace ++ ", labels: {prodbox.io/plane: platform}}"
            , "---"
            , "apiVersion: apps/v1"
            , "kind: Deployment"
            , "metadata: {name: registry, namespace: " ++ platformRegistryNamespace ++ "}"
            , "spec:"
            , "  replicas: 1"
            , "  strategy: {type: Recreate}"
            , "  selector: {matchLabels: {app: registry}}"
            , "  template:"
            , "    metadata: {labels: {app: registry, prodbox.io/plane: platform}}"
            , "    spec:"
            , "      containers:"
            , "      - name: registry"
            , "        image: " ++ imageReference
            , "        imagePullPolicy: Never"
            , "        env:"
            , "        - {name: REGISTRY_STORAGE_FILESYSTEM_ROOTDIRECTORY, value: /var/lib/registry}"
            , "        - {name: REGISTRY_STORAGE_REDIRECT_DISABLE, value: \"true\"}"
            , "        ports: [{containerPort: 5000}]"
            , "        readinessProbe: {httpGet: {path: /v2/, port: 5000}, periodSeconds: 2}"
            , "        resources: {requests: {cpu: 50m, memory: 64Mi}, limits: {cpu: 500m, memory: 512Mi}}"
            , "        volumeMounts: [{name: data, mountPath: /var/lib/registry}]"
            , "      volumes:"
            , "      - {name: data, hostPath: {path: "
                ++ platformRegistryDataDirectory
                ++ ", type: DirectoryOrCreate}}"
            , "---"
            , "apiVersion: v1"
            , "kind: Service"
            , "metadata: {name: registry, namespace: " ++ platformRegistryNamespace ++ "}"
            , "spec:"
            , "  type: NodePort"
            , "  selector: {app: registry}"
            , "  ports: [{port: 5000, targetPort: 5000, nodePort: " ++ show platformRegistryNodePort ++ "}]"
            ]
        )
    ]
 where
  pack = ByteString.pack . map (fromIntegral . fromEnum)

-- | Load the local image @sourceReference@ (any reference Docker resolves) into
-- the node's containerd under @nodeReference@, verifying it is listed
-- afterwards. @docker@ runs a Docker command and @runtime@ names the node
-- container. The archive moves with @docker cp@, so a large image is streamed
-- by Docker and never held in this process.
loadImageIntoNode
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> String
  -> FilePath
  -> String
  -> String
  -> IO ServiceStep
loadImageIntoNode docker node stagingPath sourceReference nodeReference = do
  listed <- listNode
  case listed of
    Right out | nodeReference `elem` lines out -> pure (done "already registered in the node's containerd")
    Left failure -> pure (failed failure)
    Right _ -> do
      tagged <- docker 60 ["image", "tag", sourceReference, nodeReference] ByteString.empty
      saved <- case tagged of
        Right (0, _, _) -> docker 900 ["image", "save", "--output", stagingPath, nodeReference] ByteString.empty
        Right (_, _, err) -> pure (Left ("tagging failed: " ++ take 200 err))
        Left failure -> pure (Left failure)
      copied <- case saved of
        Right (0, _, _) -> docker 900 ["cp", stagingPath, node ++ ":/root/platform-image.tar"] ByteString.empty
        Right (_, _, err) -> pure (Left ("saving failed: " ++ take 200 err))
        Left failure -> pure (Left failure)
      imported <- case copied of
        Right (0, _, _) ->
          docker
            900
            [ "exec"
            , node
            , "ctr"
            , "--namespace"
            , "k8s.io"
            , "images"
            , "import"
            , "--all-platforms"
            , "/root/platform-image.tar"
            ]
            ByteString.empty
        Right (_, _, err) -> pure (Left ("copy into the node failed: " ++ take 200 err))
        Left failure -> pure (Left failure)
      _ <- docker 60 ["exec", node, "rm", "-f", "/root/platform-image.tar"] ByteString.empty
      case imported of
        Right (0, _, _) -> do
          after <- listNode
          pure $ case after of
            Right out | nodeReference `elem` lines out -> done "imported into the node's containerd"
            Right out ->
              failed
                ( "import reported success but the name is not listed: "
                    ++ take 200 (unwords (filter (isInfixOf "platform") (lines out)))
                )
            Left failure -> failed failure
        Right (_, _, err) -> pure (failed ("ctr import failed: " ++ take 200 err))
        Left failure -> pure (failed failure)
 where
  listNode = do
    result <-
      docker 60 ["exec", node, "ctr", "--namespace", "k8s.io", "images", "ls", "-q"] ByteString.empty
    pure $ case result of
      Right (0, out, _) -> Right out
      Right (_, _, err) -> Left ("listing node images failed: " ++ take 200 err)
      Left failure -> Left failure
  done detail = ServiceStep ("image " ++ nodeReference) True detail
  failed detail = ServiceStep ("image " ++ nodeReference) False detail

-- | Publish the local image @sourceReference@ to a registry reachable from this
-- host as @targetReference@ (@127.0.0.1:PORT/prodbox/NAME:TAG@): tag, then push.
-- The registry's own acceptance is read back by the caller; Docker's exit status
-- alone is not evidence of storage.
publishImage
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> String
  -> String
  -> IO ServiceStep
publishImage docker sourceReference targetReference = do
  tagged <- docker 60 ["image", "tag", sourceReference, targetReference] ByteString.empty
  case tagged of
    Right (0, _, _) -> do
      pushed <- docker 900 ["image", "push", targetReference] ByteString.empty
      pure $ case pushed of
        Right (0, _, _) -> ServiceStep ("publish " ++ targetReference) True "pushed"
        Right (_, _, err) -> ServiceStep ("publish " ++ targetReference) False ("push failed: " ++ take 200 err)
        Left failure -> ServiceStep ("publish " ++ targetReference) False failure
    Right (_, _, err) -> pure (ServiceStep ("publish " ++ targetReference) False ("tag failed: " ++ take 200 err))
    Left failure -> pure (ServiceStep ("publish " ++ targetReference) False failure)
