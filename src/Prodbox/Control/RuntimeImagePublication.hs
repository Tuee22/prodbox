{-# LANGUAGE OverloadedStrings #-}

-- | Publish the locally built runtime image into a scope's registry and read
-- back its immutable manifest digest.
--
-- The Credential Provisioner Job must name its image by digest (the chart
-- accepts no tag), and the digest must be the registry's own answer, not
-- Docker's exit status. The registry is reached through the host port the kind
-- node maps to its registry node port; the node pulls the same bytes through
-- its own node port.
module Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage (..)
  , runtimeImageRepositoryPath
  , runtimeImageTargetReference
  , runtimeImageNodeReference
  , manifestDigestFromHeader
  , resolvePublishedRuntimeImage
  , observeRecordedRuntimeImage
  , recordPublishedRuntimeImage
  , parseImageRecord
  , renderImageRecord
  , observedRegistryHostPort
  , publishRuntimeImage
  , readManifestDigest
  ) where

import Control.Exception (IOException, SomeException, bracket, bracketOnError, try)
import Control.Monad (unless)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isAlphaNum, isAscii, isHexDigit)
import Data.List (isPrefixOf)
import Network.HTTP.Client
  ( Request (method, requestHeaders)
  , Response
  , defaultManagerSettings
  , httpNoBody
  , managerResponseTimeout
  , newManager
  , parseRequest
  , responseHeaders
  , responseStatus
  , responseTimeoutMicro
  )
import Network.HTTP.Types.Status (statusCode)
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapKindPlan
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Config.KindPlan (KindPlan, PublicationMapping (..), kindPlanRegistryMapping)
import Prodbox.Control.PlatformRegistry (platformRegistryNodePort, publishImage)
import Prodbox.Control.ServiceSupport (ServiceStep (..), run)
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage (..))
import System.Directory (createDirectoryIfMissing, renameFile)
import System.FilePath (takeDirectory, (</>))
import System.IO (hClose, hFlush, hPutStr)
import System.IO.Error (isDoesNotExistError)
import System.IO.Temp (withTempFile)
import System.Posix.Files (getFdStatus, isRegularFile)
import System.Posix.IO qualified as Posix
import Text.Read (readMaybe)

data PublishedRuntimeImage = PublishedRuntimeImage
  { publishedRepository :: !String
  -- ^ The repository path inside the registry, without a host.
  , publishedTag :: !String
  , publishedManifestDigest :: !String
  -- ^ @sha256:<64 hex digits>@ as the registry answered it.
  }
  deriving (Eq, Show)

runtimeImageRepositoryPath :: String
runtimeImageRepositoryPath = "prodbox/prodbox-runtime"

-- | Where the host pushes: the registry's mapped host port.
runtimeImageTargetReference :: Int -> String -> String
runtimeImageTargetReference hostPort tag =
  "127.0.0.1:" ++ show hostPort ++ "/" ++ runtimeImageRepositoryPath ++ ":" ++ tag

-- | What the node pulls: the same repository through the node port, by digest.
runtimeImageNodeReference :: String -> String
runtimeImageNodeReference digest =
  runtimeImageNodeRepository ++ "@" ++ digest

runtimeImageNodeRepository :: String
runtimeImageNodeRepository =
  "127.0.0.1:" ++ show platformRegistryNodePort ++ "/" ++ runtimeImageRepositoryPath

-- | Accept only a well-formed @sha256:@ digest from the registry's header.
manifestDigestFromHeader :: String -> Either String String
manifestDigestFromHeader raw
  | "sha256:" `isPrefixOf` raw
  , let hex = drop 7 raw
  , length hex == 64
  , all isHexDigit hex =
      Right raw
  | otherwise = Left "the registry's Docker-Content-Digest is not a sha256 digest"

resolvePublishedRuntimeImage :: PublishedRuntimeImage -> Either String ResolvedCustomImage
resolvePublishedRuntimeImage published
  | publishedRepository published /= runtimeImageRepositoryPath =
      Left "the published runtime uses an unexpected repository"
  | otherwise = do
      digest <- manifestDigestFromHeader (publishedManifestDigest published)
      pure
        (ResolvedCustomImage runtimeImageNodeRepository (publishedTag published) (Just digest) (Just digest))

runtimeImageRecordPath :: BootstrapProjection -> FilePath
runtimeImageRecordPath projection = scopeRoot (bootstrapScope projection) </> "credentials" </> "runtime-image"

renderImageRecord :: String -> String -> String
renderImageRecord tag digest = tag ++ "\n" ++ digest ++ "\n"

parseImageRecord :: String -> Either String (String, String)
parseImageRecord source = case lines source of
  [tag, rawDigest]
    | not (null tag) && length tag <= 128 && all tagCharacter tag
    , Right digest <- manifestDigestFromHeader rawDigest ->
        Right (tag, digest)
  _ -> Left "the retained runtime image record is malformed"
 where
  tagCharacter character = isAscii character && (isAlphaNum character || character `elem` ("-_." :: String))

recordPublishedRuntimeImage :: BootstrapProjection -> PublishedRuntimeImage -> IO (Either String ())
recordPublishedRuntimeImage projection published = do
  let path = runtimeImageRecordPath projection
      directory = takeDirectory path
  written <- try (publishRecord path directory) :: IO (Either IOException ())
  pure (either (const (Left "the published runtime image could not be recorded")) Right written)
 where
  publishRecord path directory = do
    createDirectoryIfMissing True directory
    withTempFile directory ".runtime-image-" $ \temporary handle -> do
      hPutStr handle (renderImageRecord (publishedTag published) (publishedManifestDigest published))
      hFlush handle
      renameFile temporary path

observedRegistryHostPort :: KindPlan -> String -> Maybe Int
observedRegistryHostPort plan output = case kindPlanRegistryMapping plan of
  Just mapping
    | lines output == ["127.0.0.1:" ++ show (publicationHostPort mapping)] ->
        Just (publicationHostPort mapping)
    | otherwise -> Nothing
  Nothing -> do
    let firstLine = takeWhile (/= '\n') output
    port <- readMaybe (reverse (takeWhile (/= ':') (reverse firstLine)))
    if port > 0 && port <= 65535 then Just port else Nothing

-- | A retained record is usable only while the selected registry still
-- serves the exact manifest at its recorded tag. Only a missing record
-- permits the registry-independent bootstrap image.
observeRecordedRuntimeImage
  :: BootstrapProjection -> IO (Either String (Maybe PublishedRuntimeImage))
observeRecordedRuntimeImage projection = do
  source <- try (bracket openRecord hClose (`ByteString.hGet` 2048))
  case source of
    Left failure
      | isDoesNotExistError (failure :: IOException) -> pure (Right Nothing)
      | otherwise -> pure (Left "the retained runtime image record is unreadable")
    Right raw -> case parseImageRecord (ByteString8.unpack raw) of
      Left failure -> pure (Left failure)
      Right (tag, digest) -> checkRegistry tag digest
 where
  openRecord =
    bracketOnError
      ( Posix.openFd
          (runtimeImageRecordPath projection)
          Posix.ReadOnly
          Posix.defaultFileFlags {Posix.nofollow = True, Posix.nonBlock = True, Posix.cloexec = True}
      )
      Posix.closeFd
      ( \descriptor -> do
          regular <- isRegularFile <$> getFdStatus descriptor
          unless regular (ioError (userError "the runtime image record must be a regular file"))
          Posix.fdToHandle descriptor
      )
  node = scopeKindName (bootstrapScope projection) ++ "-control-plane"
  socket = bootstrapRuntimeSocket projection
  checkRegistry tag digest = do
    port <-
      run
        30
        "/usr/bin/docker"
        ["--host", "unix://" ++ socket, "port", node, show platformRegistryNodePort ++ "/tcp"]
        ByteString.empty
    case port of
      Right (0, output, _) | Just hostPort <- observedRegistryHostPort (bootstrapKindPlan projection) output -> do
        served <- readManifestDigest hostPort tag
        pure $ case served of
          Right observed
            | observed == digest -> Right (Just (PublishedRuntimeImage runtimeImageRepositoryPath tag digest))
            | otherwise -> Left "the scope's registry serves a different digest than the recorded runtime image"
          Left failure -> Left ("the recorded runtime image is not served: " ++ failure)
      _ -> pure (Left "the selected node's registry port is unobservable")

-- | Tag and push the local image, then ask the registry for the manifest's
-- digest. @docker@ runs the Docker CLI against the selected socket.
publishRuntimeImage
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> Int
  -> String
  -> String
  -> IO (Either String PublishedRuntimeImage)
publishRuntimeImage docker hostPort localReference tag = do
  step <- publishImage docker localReference (runtimeImageTargetReference hostPort tag)
  if serviceStepOk step
    then fmap (PublishedRuntimeImage runtimeImageRepositoryPath tag) <$> readManifestDigest hostPort tag
    else pure (Left (serviceStepName step ++ ": " ++ serviceStepDetail step))

readManifestDigest :: Int -> String -> IO (Either String String)
readManifestDigest hostPort tag = do
  manager <-
    newManager defaultManagerSettings {managerResponseTimeout = responseTimeoutMicro 10000000}
  request <-
    parseRequest
      ("http://127.0.0.1:" ++ show hostPort ++ "/v2/" ++ runtimeImageRepositoryPath ++ "/manifests/" ++ tag)
  let headed =
        request
          { method = "HEAD"
          , requestHeaders =
              [
                ( "Accept"
                , "application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.v2+json, application/vnd.oci.image.index.v1+json, application/vnd.docker.distribution.manifest.list.v2+json"
                )
              ]
          }
  outcome <- try (httpNoBody headed manager) :: IO (Either SomeException (Response ()))
  pure $ case outcome of
    Left failure ->
      Left ("the registry did not answer the manifest request: " ++ takeWhile (/= '\n') (show failure))
    Right response
      | statusCode (responseStatus response) /= 200 ->
          Left
            ("the registry answered " ++ show (statusCode (responseStatus response)) ++ " for the manifest")
      | otherwise ->
          maybe
            (Left "the registry sent no Docker-Content-Digest")
            (manifestDigestFromHeader . ByteString8.unpack)
            (lookup "Docker-Content-Digest" (responseHeaders response))
