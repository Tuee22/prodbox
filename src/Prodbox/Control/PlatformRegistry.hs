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
  , PlatformRegistryReadBackError (..)
  , verifyPublishedImageManifest
  , verifyPublishedPlatformImage
  , verifyStoredPlatformImage
  ) where

import Control.Exception (IOException, try)
import Control.Monad (forM_, unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Crypto.Hash (Digest, SHA256, hash)
import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:))
import Data.Aeson.Types (Parser, parseEither)
import Data.Bifunctor (first)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isAlphaNum, isAscii, isAsciiLower)
import Data.List (isInfixOf)
import Data.Text qualified as Text
import Network.HTTP.Client qualified as HTTP
import Prodbox.Config.KindPlan (platformRegistryNodePort)
import Prodbox.ContainerImage (ImageRef (..), parseImageRef, renderImageRef)
import Prodbox.Control.NodeRegistryClient
  ( NodeRegistryReadError (..)
  , readBoundedRegistryResponse
  )
import Prodbox.Control.NodeRegistryManifest
  ( NodeRegistryBlob (nodeRegistryBlobDigest, nodeRegistryBlobSize)
  , NodeRegistryPlan (nodeRegistryConfig, nodeRegistryLayers)
  , parseNodeRegistryManifest
  , validNodeRegistryDigest
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..))
import Prodbox.PublicImagePins (isImageDigest)
import System.Directory (removeFile)
import System.Timeout (timeout)

platformRegistryNamespace :: String
platformRegistryNamespace = "platform-registry"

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
      -- The host copy is only a transfer buffer; it is removed on every outcome.
      _ <- try (removeFile stagingPath) :: IO (Either IOException ())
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
-- host as @targetReference@ (@127.0.0.1:PORT/prodbox/NAME:TAG@): tag, push, then
-- drop the per-run tag.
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
      -- The tag names this run's own registry port and has no further use once the
      -- push has settled; removing it untags only, the source reference stays.
      _ <- docker 60 ["image", "rm", targetReference] ByteString.empty
      pure $ case pushed of
        Right (0, _, _) -> ServiceStep ("publish " ++ targetReference) True "pushed"
        Right (_, _, err) -> ServiceStep ("publish " ++ targetReference) False ("push failed: " ++ take 200 err)
        Left failure -> ServiceStep ("publish " ++ targetReference) False failure
    Right (_, _, err) -> pure (ServiceStep ("publish " ++ targetReference) False ("tag failed: " ++ take 200 err))
    Left failure -> pure (ServiceStep ("publish " ++ targetReference) False failure)

data PlatformRegistryReadBackError
  = InvalidPlatformRegistryReference
  | PlatformRegistryReadUnavailable !NodeRegistryReadError
  | PlatformRegistryManifestDigestMissing
  | PlatformRegistryManifestDigestInvalid
  | PlatformRegistryManifestDigestMismatch
  | PlatformRegistryManifestInvalid
  | PlatformRegistryConfigurationMismatch
  | PlatformRegistryBlobMismatch
  deriving (Eq, Show)

-- | Compare the content-addressed manifest with the actual configuration ID
-- acquired by the local Docker daemon. The upstream pin may identify an index,
-- while the local registry serves the platform's image manifest.
verifyPublishedImageManifest
  :: String
  -> ByteString.ByteString
  -> ByteString.ByteString
  -> Either PlatformRegistryReadBackError ()
verifyPublishedImageManifest identifier header body
  | not (validNodeRegistryDigest expectedConfiguration) = Left InvalidPlatformRegistryReference
  | not (validNodeRegistryDigest manifestDigest) = Left PlatformRegistryManifestDigestInvalid
  | "sha256:" <> Text.pack (show (hash body :: Digest SHA256)) /= manifestDigest =
      Left PlatformRegistryManifestDigestMismatch
  | otherwise = do
      configuration <-
        first (const PlatformRegistryManifestInvalid) $
          eitherDecodeStrict' body >>= parseEither imageConfiguration
      if not (validNodeRegistryDigest configuration)
        then Left PlatformRegistryManifestInvalid
        else
          if configuration == expectedConfiguration
            then Right ()
            else Left PlatformRegistryConfigurationMismatch
 where
  expectedConfiguration = Text.pack identifier
  manifestDigest = Text.pack (ByteString8.unpack header)
  imageConfiguration = withObject "image manifest" $ \object -> do
    version <- object .: "schemaVersion"
    if version /= (2 :: Int)
      then fail "unsupported image manifest version"
      else do
        _ <- object .: "layers" :: Parser [Value]
        object .: "config" >>= withObject "image configuration descriptor" (.: "digest")

-- | Read the tag from the registry on the selected node's loopback host port.
-- The request cannot follow redirects or an ambient proxy.
verifyPublishedPlatformImage
  :: Int -> String -> String -> IO (Either PlatformRegistryReadBackError ())
verifyPublishedPlatformImage = verifyPlatformImage False

-- | Reuse a retained mirror only after observing the manifest and all the
-- described blobs in its exact repository. A missing blob requires a push.
verifyStoredPlatformImage
  :: Int -> String -> String -> IO (Either PlatformRegistryReadBackError ())
verifyStoredPlatformImage = verifyPlatformImage True

verifyPlatformImage
  :: Bool -> Int -> String -> String -> IO (Either PlatformRegistryReadBackError ())
verifyPlatformImage checkBlobs hostPort target identifier =
  case parseImageRef target of
    Right image
      | renderImageRef image == target
      , imageRegistry image == "127.0.0.1:" ++ show hostPort
      , hostPort > 0 && hostPort <= 65535
      , validRepository (imageRepository image)
      , validTag (imageTag image)
      , validNodeRegistryDigest (Text.pack identifier) -> do
          observed <- timeout 30000000 (tryHttp (readImage image))
          pure $ case observed of
            Nothing -> Left (PlatformRegistryReadUnavailable NodeRegistryReadTimedOut)
            Just (Left _) -> Left (PlatformRegistryReadUnavailable NodeRegistryReadUnavailable)
            Just (Right response) -> response
    _ -> pure (Left InvalidPlatformRegistryReference)
 where
  tryHttp :: IO a -> IO (Either HTTP.HttpException a)
  tryHttp = try
  readImage image = runExceptT $ do
    let repositoryUrl = "http://" ++ imageRegistry image ++ "/v2/" ++ imageRepository image
    manager <- liftIO (HTTP.newManager (HTTP.managerSetProxy HTTP.noProxy HTTP.defaultManagerSettings))
    request <- liftIO (HTTP.parseRequest (repositoryUrl ++ "/manifests/" ++ imageTag image))
    (headers, body) <-
      ExceptT $
        first PlatformRegistryReadUnavailable
          <$> readBoundedRegistryResponse
            manager
            request
              { HTTP.requestHeaders =
                  [
                    ( "Accept"
                    , "application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json"
                    )
                  ]
              }
            1048576
    digest <-
      maybe (throwE PlatformRegistryManifestDigestMissing) pure (lookup "Docker-Content-Digest" headers)
    except (verifyPublishedImageManifest identifier digest body)
    when checkBlobs $ do
      manifest <-
        except $
          first (const PlatformRegistryManifestInvalid) $
            parseNodeRegistryManifest (Text.pack (ByteString8.unpack digest)) body
      forM_ (nodeRegistryConfig manifest : nodeRegistryLayers manifest) $ \blob -> do
        let blobDigest = Text.unpack (nodeRegistryBlobDigest blob)
        request' <- liftIO (HTTP.parseRequest (repositoryUrl ++ "/blobs/" ++ blobDigest))
        (blobHeaders, _) <-
          ExceptT $
            first PlatformRegistryReadUnavailable
              <$> readBoundedRegistryResponse manager request' {HTTP.method = "HEAD"} 0
        unless
          ( lookup "Docker-Content-Digest" blobHeaders == Just (ByteString8.pack blobDigest)
              && lookup "Content-Length" blobHeaders == Just (ByteString8.pack (show (nodeRegistryBlobSize blob)))
          )
          (throwE PlatformRegistryBlobMismatch)
  validRepository repository = case Text.splitOn "/" (Text.pack repository) of
    "prodbox" : parts -> not (null parts) && all (validRepositorySegment . Text.unpack) parts
    _ -> False
  validRepositorySegment [] = False
  validRepositorySegment (initial : rest) =
    repositoryAlphaNum initial && all (\c -> repositoryAlphaNum c || c `elem` ("-._" :: String)) rest
  repositoryAlphaNum c = isAsciiLower c || (c >= '0' && c <= '9')
  validTag [] = False
  validTag (initial : rest) =
    length rest < 128
      && (tagAlphaNum initial || initial == '_')
      && all (\c -> tagAlphaNum c || c `elem` ("-._" :: String)) rest
  tagAlphaNum c = isAscii c && isAlphaNum c
