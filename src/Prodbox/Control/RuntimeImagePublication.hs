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
  , publishRuntimeImage
  , readManifestDigest
  ) where

import Control.Exception (SomeException, try)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isHexDigit)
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
import Prodbox.Control.PlatformRegistry (platformRegistryNodePort, publishImage)
import Prodbox.Control.ServiceSupport (ServiceStep (..))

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
  "127.0.0.1:" ++ show platformRegistryNodePort ++ "/" ++ runtimeImageRepositoryPath ++ "@" ++ digest

-- | Accept only a well-formed @sha256:@ digest from the registry's header.
manifestDigestFromHeader :: String -> Either String String
manifestDigestFromHeader raw
  | "sha256:" `isPrefixOf` raw
  , let hex = drop 7 raw
  , length hex == 64
  , all isHexDigit hex =
      Right raw
  | otherwise = Left "the registry's Docker-Content-Digest is not a sha256 digest"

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
