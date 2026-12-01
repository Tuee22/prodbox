-- | Delivery of the pinned public platform images into the local Docker store
-- (phase 6 task P06-T02). Identity is the manifest digest from
-- "Prodbox.PublicImagePins", never a tag: an image is accepted only after Docker
-- reads that digest back for it, and a checksummed archive is retained so a
-- source that stops publishing does not stop a later reconcile.
--
-- Acquisition order for each pin: already present; else load the retained
-- archive after re-checking its checksum; else pull by digest and retain a new
-- archive. A pulled image is verified by the digest Docker reads back. A loaded
-- archive loses its repo digest, so it is verified by the image ID (a hash of the
-- image configuration) recorded beside the archive when it was pulled.
module Prodbox.Control.PlatformImages
  ( PlatformImageAcquisition (..)
  , pinnedImageReference
  , platformImageArchivePath
  , imageReadBackMatches
  , ensurePinnedImage
  ) where

import Control.Exception (IOException, try)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isSpace)
import Data.List (dropWhileEnd, isPrefixOf, isSuffixOf)
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.PublicImagePins (isImageDigest)
import System.Directory (createDirectoryIfMissing, doesFileExist, removeFile, renameFile)
import System.FilePath ((<.>), (</>))

-- | How a pinned image became present in the local store.
data PlatformImageAcquisition
  = ImageAlreadyPresent
  | ImageLoadedFromArchive
  | ImagePulledAndArchived
  deriving (Eq, Show)

-- | @registry/repository:tag@ and a digest to @registry/repository\@digest@. The
-- tag is dropped, so the reference cannot be re-pointed.
pinnedImageReference :: String -> String -> Either String String
pinnedImageReference source digest
  | not (isImageDigest digest) = Left ("not a sha256 digest: " ++ digest)
  | null repository = Left ("image source has no repository: " ++ source)
  | otherwise = Right (repository ++ "@" ++ digest)
 where
  (lastSegment, rest) = breakLastSlash source
  repository = case break (== ':') lastSegment of
    (name, _tag) -> rest ++ name
  breakLastSlash text = case break (== '/') (reverse text) of
    (reversedLast, reversedRest) -> (reverse reversedLast, reverse reversedRest)

-- | The retained archive for a digest, under the platform image root.
platformImageArchivePath :: FilePath -> String -> FilePath
platformImageArchivePath root digest = root </> drop 7 digest <.> "tar"

-- | Whether a Docker repo-digest listing proves the pinned digest. Docker
-- normalizes repository names (@docker.io/library/redis@ becomes @redis@), so
-- the digest is the identity that is compared, not the spelling.
imageReadBackMatches :: String -> [String] -> Bool
imageReadBackMatches digest repoDigests = any (("@" ++ digest) `isSuffixOf`) repoDigests

-- | Acquire one pinned image, retaining its archive under @root@.
ensurePinnedImage
  :: FilePath
  -> FilePath
  -> (String, String)
  -> IO (Either String PlatformImageAcquisition)
ensurePinnedImage socket root (source, digest) = case pinnedImageReference source digest of
  Left failure -> pure (Left failure)
  Right reference -> do
    created <- try (createDirectoryIfMissing True root) :: IO (Either IOException ())
    present <-
      either
        ( \failure -> pure (Left ("cannot create the image archive directory " ++ root ++ ": " ++ show failure))
        )
        (const (readBack reference))
        created
    case present of
      Left failure -> pure (Left failure)
      Right True -> pure (Right ImageAlreadyPresent)
      Right False -> do
        retainedId <- readRetainedId
        loadedBefore <- maybe (pure (Right False)) imagePresentById retainedId
        case (loadedBefore, retainedId) of
          (Left failure, _) -> pure (Left failure)
          (Right True, _) -> pure (Right ImageAlreadyPresent)
          (Right False, Just identifier) -> do
            archived <- archiveIsIntact archive
            if archived then fromArchive identifier else fromRegistry reference
          (Right False, Nothing) -> fromRegistry reference
 where
  archive = platformImageArchivePath root digest
  checksumFile = archive <.> "sha256"
  idFile = archive <.> "id"
  docker seconds arguments =
    runWithEnvironment
      [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent"), ("DOCKER_CONFIG", "/nonexistent")]
      seconds
      "/usr/bin/docker"
      (["--host", "unix://" ++ socket] ++ arguments)
      ByteString.empty

  readBack reference = do
    inspected <-
      docker
        30
        ["image", "inspect", "--format", "{{range .RepoDigests}}{{.}} {{end}}", reference]
    pure $ case inspected of
      Left failure -> Left ("could not inspect " ++ reference ++ ": " ++ failure)
      Right (0, out, _) -> Right (imageReadBackMatches digest (words out))
      Right (_, _, err)
        | "No such image" `isInfixOfText` err -> Right False
        | otherwise -> Left ("could not inspect " ++ reference ++ ": " ++ take 200 err)

  readRetainedId = do
    recorded <- try (readStrictString idFile)
    pure $ case recorded :: Either IOException String of
      Right text | validId (trim text) -> Just (trim text)
      _ -> Nothing
  validId identifier = "sha256:" `isPrefixOf` identifier && isImageDigest identifier

  imagePresentById identifier = do
    inspected <- docker 30 ["image", "inspect", "--format", "{{.Id}}", identifier]
    pure $ case inspected of
      Right (0, out, _) -> Right (trim out == identifier)
      Right (_, _, err)
        | "No such image" `isInfixOfText` err -> Right False
        | otherwise -> Left ("could not inspect " ++ identifier ++ ": " ++ take 200 err)
      Left failure -> Left ("could not inspect " ++ identifier ++ ": " ++ failure)

  verified reference acquisition = do
    confirmed <- readBack reference
    pure $ case confirmed of
      Right True -> Right acquisition
      Right False -> Left ("Docker did not read back digest " ++ digest ++ " for " ++ reference)
      Left failure -> Left failure

  fromArchive identifier = do
    loaded <- docker 900 ["image", "load", "--input", archive]
    case loaded of
      Right (0, _, _) -> do
        confirmed <- imagePresentById identifier
        pure $ case confirmed of
          Right True -> Right ImageLoadedFromArchive
          Right False -> Left ("the retained archive did not provide image " ++ identifier)
          Left failure -> Left failure
      Right (_, _, err) -> pure (Left ("could not load the retained archive: " ++ take 200 err))
      Left failure -> pure (Left ("could not load the retained archive: " ++ failure))

  fromRegistry reference = do
    pulled <- docker 1800 ["pull", "--quiet", reference]
    case pulled of
      Right (0, _, _) -> do
        confirmed <- verified reference ImagePulledAndArchived
        case confirmed of
          Left failure -> pure (Left failure)
          Right acquisition -> retain reference acquisition
      Right (_, _, err) -> pure (Left ("pull by digest failed for " ++ reference ++ ": " ++ take 200 err))
      Left failure -> pure (Left ("pull by digest failed for " ++ reference ++ ": " ++ failure))

  retain reference acquisition = do
    let staging = archive <.> "partial"
    saved <- docker 900 ["image", "save", "--output", staging, reference]
    case saved of
      Right (0, _, _) -> do
        checksum <- sha256Of staging
        identifier <- imageIdOf reference
        case (checksum, identifier) of
          (Left failure, _) -> pure (Left failure)
          (_, Left failure) -> pure (Left failure)
          (Right sum', Right imageId) -> do
            written <-
              try
                ( writeFile checksumFile (sum' ++ "\n")
                    >> writeFile idFile (imageId ++ "\n")
                    >> renameFile staging archive
                )
            pure $ case written :: Either IOException () of
              Left failure -> Left ("could not retain the archive: " ++ show failure)
              Right () -> Right acquisition
      Right (_, _, err) -> pure (Left ("could not archive the image: " ++ take 200 err))
      Left failure -> pure (Left ("could not archive the image: " ++ failure))

  imageIdOf reference = do
    inspected <- docker 30 ["image", "inspect", "--format", "{{.Id}}", reference]
    pure $ case inspected of
      Right (0, out, _) | validId (trim out) -> Right (trim out)
      Right (_, _, err) -> Left ("could not read a valid image ID of " ++ reference ++ ": " ++ take 200 err)
      Left failure -> Left ("could not read the image ID of " ++ reference ++ ": " ++ failure)

  archiveIsIntact path = do
    present <- doesFileExist path
    recorded <- doesFileExist checksumFile
    if present && recorded
      then do
        expected <- try (readStrictString checksumFile)
        actual <- sha256Of path
        pure $ case (expected :: Either IOException String, actual) of
          (Right text, Right sum') -> trim text == sum'
          _ -> False
      else do
        stale <- doesFileExist (path <.> "partial")
        if stale
          then try (removeFile (path <.> "partial")) >>= \(_ :: Either IOException ()) -> pure False
          else pure False

  sha256Of path = do
    result <-
      runWithEnvironment [("PATH", "/usr/bin:/bin")] 900 "/usr/bin/sha256sum" [path] ByteString.empty
    pure $ case result of
      Right (0, out, _) -> case words out of
        (sum' : _) | length sum' == 64 -> Right sum'
        _ -> Left ("unreadable checksum output for " ++ path)
      Right (_, _, err) -> Left ("checksum failed for " ++ path ++ ": " ++ take 200 err)
      Left failure -> Left ("checksum failed for " ++ path ++ ": " ++ failure)

  trim = dropWhileEnd isSpace . dropWhile isSpace

isInfixOfText :: String -> String -> Bool
isInfixOfText needle haystack = any (startsWith needle) (suffixes haystack)
 where
  startsWith prefix text = take (length prefix) text == prefix
  suffixes [] = [[]]
  suffixes text@(_ : rest) = text : suffixes rest

-- | A strict read: a lazy read would leave the file open and block the rewrite
-- of the same file when the content comparison short-circuits.
readStrictString :: FilePath -> IO String
readStrictString path = ByteString8.unpack <$> ByteString.readFile path
