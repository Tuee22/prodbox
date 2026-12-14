{-# LANGUAGE CApiFFI #-}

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
  , ensurePinnedImageWith
  , observeRetainedPlatformImage
  ) where

import Control.Exception (IOException, bracket, try)
import Control.Monad (unless)
import Data.Bits ((.&.), (.|.))
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Char (isSpace)
import Data.List (dropWhileEnd, isInfixOf, isPrefixOf, isSuffixOf)
import Foreign.C.Error (eAGAIN, eWOULDBLOCK, getErrno)
import Foreign.C.Types (CInt (..))
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.PublicImagePins (isImageDigest)
import System.Directory
  ( createDirectoryIfMissing
  , doesFileExist
  , listDirectory
  , removeDirectoryRecursive
  , renameFile
  )
import System.FilePath ((<.>), (</>))
import System.IO.Temp (withTempDirectory)
import System.Posix.Files (fileMode, fileOwner, getFdStatus, isRegularFile, linkCount)
import System.Posix.IO (OpenFileFlags (..), OpenMode (ReadWrite), closeFd, defaultFileFlags, openFd)
import System.Posix.Types (Fd (..))
import System.Posix.User (getEffectiveUserID)

foreign import capi "sys/file.h value LOCK_EX" exclusiveLock :: CInt
foreign import capi "sys/file.h value LOCK_NB" nonBlockingLock :: CInt
foreign import capi "sys/file.h flock" lockImageArchive :: CInt -> CInt -> IO CInt

-- | The verified configuration ID and how the image became present. A
-- restored archive supplies the image ID even without a repository digest.
data PlatformImageAcquisition
  = ImageAlreadyPresent {platformAcquiredImageId :: !String}
  | ImageArchivedFromPresent {platformAcquiredImageId :: !String}
  | ImageLoadedFromArchive {platformAcquiredImageId :: !String}
  | ImagePulledAndArchived {platformAcquiredImageId :: !String}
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

-- | A published mirror can be checked against the verified local archive
-- without loading a second copy into Docker. An incomplete cache permits
-- ordinary acquisition and publication.
observeRetainedPlatformImage :: FilePath -> String -> IO (Either String (Maybe String))
observeRetainedPlatformImage root digest
  | not (isImageDigest digest) = pure (Left "the retained platform image digest is invalid")
  | otherwise =
      withImageArchiveLease root (archive <.> "lock") $ do
        identity <- readRetainedImageId archive
        case identity of
          Nothing -> pure (Right Nothing)
          Just identifier -> do
            intact <- archiveIsIntact archive
            pure (Right (if intact then Just identifier else Nothing))
 where
  archive = platformImageArchivePath root digest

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
ensurePinnedImage socket = ensurePinnedImageWith docker
 where
  docker seconds arguments =
    runWithEnvironment
      [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent"), ("DOCKER_CONFIG", "/nonexistent")]
      seconds
      "/usr/bin/docker"
      (["--host", "unix://" ++ socket] ++ arguments)
      ByteString.empty

ensurePinnedImageWith
  :: (Int -> [String] -> IO (Either String (Int, String, String)))
  -> FilePath
  -> (String, String)
  -> IO (Either String PlatformImageAcquisition)
ensurePinnedImageWith docker root (source, digest) = case pinnedImageReference source digest of
  Left failure -> pure (Left failure)
  Right reference -> do
    withImageArchiveLease root (archive <.> "lock") (removeStaleStages >> acquire reference)
 where
  archive = platformImageArchivePath root digest
  checksumFile = archive <.> "sha256"
  idFile = archive <.> "id"

  acquire reference = do
    present <- readBack reference
    retainedId <- readRetainedImageId archive
    case present of
      Left failure -> pure (Left failure)
      Right (Just identifier) -> do
        retained <- if retainedId == Just identifier then archiveIsIntact archive else pure False
        if retained
          then pure (Right (ImageAlreadyPresent identifier))
          else retain ImageArchivedFromPresent identifier
      Right Nothing ->
        maybe (fromRegistry reference) (restoreOrFetch reference) retainedId

  readBack reference = do
    inspected <-
      docker
        30
        ["image", "inspect", "--format", "{{.Id}} {{range .RepoDigests}}{{.}} {{end}}", reference]
    pure $ case inspected of
      Left failure -> Left ("could not inspect " ++ reference ++ ": " ++ failure)
      Right (0, out, _)
        | identifier : repoDigests <- words out
        , validId identifier ->
            Right (if imageReadBackMatches digest repoDigests then Just identifier else Nothing)
      Right (_, _, err)
        | "No such image" `isInfixOf` err -> Right Nothing
        | otherwise -> Left ("could not inspect " ++ reference ++ ": " ++ take 200 err)

  imagePresentById identifier = do
    inspected <- docker 30 ["image", "inspect", "--format", "{{.Id}}", identifier]
    pure $ case inspected of
      Right (0, out, _) -> Right (trim out == identifier)
      Right (_, _, err)
        | "No such image" `isInfixOf` err -> Right False
        | otherwise -> Left ("could not inspect " ++ identifier ++ ": " ++ take 200 err)
      Left failure -> Left ("could not inspect " ++ identifier ++ ": " ++ failure)

  restoreOrFetch reference identifier = do
    archived <- archiveIsIntact archive
    if archived
      then do
        loadedBefore <- imagePresentById identifier
        case loadedBefore of
          Left failure -> pure (Left failure)
          Right True -> pure (Right (ImageAlreadyPresent identifier))
          Right False -> fromArchive identifier
      else fromRegistry reference

  fromArchive identifier = do
    loaded <- docker 900 ["image", "load", "--input", archive]
    case loaded of
      Right (0, _, _) -> do
        confirmed <- imagePresentById identifier
        pure $ case confirmed of
          Right True -> Right (ImageLoadedFromArchive identifier)
          Right False -> Left ("the retained archive did not provide image " ++ identifier)
          Left failure -> Left failure
      Right (_, _, err) -> pure (Left ("could not load the retained archive: " ++ take 200 err))
      Left failure -> pure (Left ("could not load the retained archive: " ++ failure))

  fromRegistry reference = do
    pulled <- docker 1800 ["pull", "--quiet", reference]
    case pulled of
      Right (0, _, _) -> do
        confirmed <- readBack reference
        case confirmed of
          Left failure -> pure (Left failure)
          Right Nothing -> pure (Left ("Docker did not read back digest " ++ digest ++ " for " ++ reference))
          Right (Just identifier) -> retain ImagePulledAndArchived identifier
      Right (_, _, err) -> pure (Left ("pull by digest failed for " ++ reference ++ ": " ++ take 200 err))
      Left failure -> pure (Left ("pull by digest failed for " ++ reference ++ ": " ++ failure))

  stagePrefix = ".publish-image-" ++ drop 7 digest ++ "-"

  -- This image's lease is held, so any stage carrying its name was left by a
  -- writer that was killed. It was never published or referenced.
  removeStaleStages = do
    names <- listDirectory root
    mapM_
      (removeDirectoryRecursive . (root </>))
      (filter (stagePrefix `isPrefixOf`) names)

  retain observation identifier =
    withTempDirectory root stagePrefix $ \stage -> do
      let stagedArchive = stage </> "archive"
          stagedId = stage </> "id"
          stagedChecksum = stage </> "sha256"
      saved <- docker 900 ["image", "save", "--output", stagedArchive, identifier]
      case saved of
        Right (0, _, _) -> do
          checksum <- sha256Of stagedArchive
          case checksum of
            Left failure -> pure (Left failure)
            Right sum' -> do
              writeFile stagedChecksum (sum' ++ "\n")
              writeFile stagedId (identifier ++ "\n")
              renameFile stagedId idFile
              renameFile stagedChecksum checksumFile
              renameFile stagedArchive archive
              pure (Right (observation identifier))
        Right (_, _, err) -> pure (Left ("could not archive the image: " ++ take 200 err))
        Left failure -> pure (Left ("could not archive the image: " ++ failure))

readRetainedImageId :: FilePath -> IO (Maybe String)
readRetainedImageId archive = do
  recorded <- try (readStrictString (archive <.> "id"))
  pure $ case recorded :: Either IOException String of
    Right text | validId (trim text) -> Just (trim text)
    _ -> Nothing

validId :: String -> Bool
validId identifier = "sha256:" `isPrefixOf` identifier && isImageDigest identifier

archiveIsIntact :: FilePath -> IO Bool
archiveIsIntact archive = do
  let checksumFile = archive <.> "sha256"
  present <- doesFileExist archive
  recorded <- doesFileExist checksumFile
  if present && recorded
    then do
      expected <- try (readStrictString checksumFile)
      actual <- sha256Of archive
      pure $ case (expected :: Either IOException String, actual) of
        (Right text, Right sum') -> trim text == sum'
        _ -> False
    else pure False

sha256Of :: FilePath -> IO (Either String String)
sha256Of path = do
  result <-
    runWithEnvironment [("PATH", "/usr/bin:/bin")] 900 "/usr/bin/sha256sum" [path] ByteString.empty
  pure $ case result of
    Right (0, out, _) -> case words out of
      (sum' : _) | length sum' == 64 -> Right sum'
      _ -> Left ("unreadable checksum output for " ++ path)
    Right (_, _, err) -> Left ("checksum failed for " ++ path ++ ": " ++ take 200 err)
    Left failure -> Left ("checksum failed for " ++ path ++ ": " ++ failure)

trim :: String -> String
trim = dropWhileEnd isSpace . dropWhile isSpace

-- Different selected deployments can share this digest cache. Exclusion covers
-- lookup, checksum verification, and publication of the recoverable archive.
withImageArchiveLease :: FilePath -> FilePath -> IO (Either String a) -> IO (Either String a)
withImageArchiveLease root lockPath action = do
  observed <- try $ do
    createDirectoryIfMissing True root
    bracket
      ( openFd
          lockPath
          ReadWrite
          (defaultFileFlags {creat = Just 0o600, nofollow = True, cloexec = True, nonBlock = True})
      )
      closeFd
      ( \descriptor@(Fd handle) -> do
          status <- getFdStatus descriptor
          uid <- getEffectiveUserID
          unless
            ( isRegularFile status
                && fileOwner status == uid
                && linkCount status == 1
                && fileMode status .&. 0o077 == 0
            )
            (ioError (userError "the platform image cache lease is not a private regular file"))
          locked <- lockImageArchive handle (exclusiveLock .|. nonBlockingLock)
          if locked == 0
            then action
            else do
              reason <- getErrno
              pure $
                Left $
                  if reason `elem` [eAGAIN, eWOULDBLOCK]
                    then "this platform image is being prepared by another operation"
                    else "could not acquire the platform image cache lease"
      )
  pure $ case observed of
    Left (failure :: IOException) -> Left ("platform image archive: " ++ show failure)
    Right result -> result

-- | A strict read: a lazy read would leave the file open and block the rewrite
-- of the same file when the content comparison short-circuits.
readStrictString :: FilePath -> IO String
readStrictString path = ByteString8.unpack <$> ByteString.readFile path
