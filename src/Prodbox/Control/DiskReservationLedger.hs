{-# LANGUAGE CApiFFI #-}

-- | Reservations held by admitted runs, so one run's admission counts the
-- others (P06-T09). A reservation is a private file that its run keeps
-- under an exclusive @flock@. A file whose lock can be taken belongs to a
-- run that has ended and is removed. An unreadable held reservation makes
-- admission refuse, never count as zero.
module Prodbox.Control.DiskReservationLedger
  ( withRunDiskReservation
  , cleanupReserveBytes
  , ObservedReservation (..)
  , observeDiskReservations
  , renderDiskReservations
  ) where

import Control.Exception (IOException, bracket, finally, try)
import Control.Monad (foldM, unless, void)
import Data.Bits ((.|.))
import Data.ByteString.Char8 qualified as ByteString8
import Data.List (isSuffixOf, sort)
import Foreign.C.Types (CInt (..))
import Numeric.Natural (Natural)
import System.Directory
  ( createDirectoryIfMissing
  , doesDirectoryExist
  , listDirectory
  , removeFile
  )
import System.FilePath ((</>))
import System.Posix.Files (setFileMode)
import System.Posix.IO
  ( OpenFileFlags (cloexec, creat, nofollow)
  , OpenMode (ReadWrite)
  , closeFd
  , defaultFileFlags
  , openFd
  )
import System.Posix.Types (COff (..), Fd (..))
import Text.Read (readMaybe)

foreign import capi "sys/file.h value LOCK_EX" exclusiveLock :: CInt
foreign import capi "sys/file.h value LOCK_NB" nonBlockingLock :: CInt
foreign import capi "sys/file.h value LOCK_UN" unlockFlag :: CInt
foreign import capi "sys/file.h flock" flockDescriptor :: CInt -> CInt -> IO CInt
foreign import capi safe "fcntl.h posix_fallocate" allocateFile :: CInt -> COff -> COff -> IO CInt

-- | Space each admitted run keeps physically allocated for its own cleanup,
-- so a filled filesystem cannot stop it from settling.
cleanupReserveBytes :: Natural
cleanupReserveBytes = 268435456

-- | Hold a @demand@-byte reservation for @run@ while @action@ runs, with a
-- physical cleanup reserve of @reserve@ bytes that is released only after the
-- action, including its cleanup, has returned. @admit@
-- receives the bytes reserved by other live runs and may refuse. The
-- directory lock makes counting and publishing one step.
withRunDiskReservation
  :: FilePath
  -> String
  -> Natural
  -> Natural
  -> (Natural -> IO (Either String ()))
  -> IO value
  -> IO (Either String value)
withRunDiskReservation directory run demand reserve admit action = do
  outcome <- try $ do
    createDirectoryIfMissing True directory
    setFileMode directory 0o700
    withFile (directory </> ".lock") $ \directoryLock -> do
      locked <- flockDescriptor directoryLock exclusiveLock
      unless (locked == 0) (ioError (userError "could not lock the reservation ledger"))
      others <- reservedByOthers directory ownName
      case others of
        Left failure -> pure (Left failure)
        Right reserved -> do
          admitted <- admit reserved
          case admitted of
            Left failure -> pure (Left failure)
            Right () -> publish directoryLock
  pure $ case outcome of
    Left (failure :: IOException) -> Left ("disk reservation ledger: " ++ show failure)
    Right result -> result
 where
  ownName = run ++ ".reservation"
  publish directoryLock = do
    let path = directory </> ownName
    withFile path $ \own -> do
      held <- flockDescriptor own (exclusiveLock .|. nonBlockingLock)
      if held /= 0
        then pure (Left "this run already holds a disk reservation")
        else do
          ByteString8.writeFile path (ByteString8.pack (show demand))
          let reservePath = directory </> (run ++ ".reserve")
          allocated <- withFile reservePath $ \space ->
            if reserve == 0
              then pure 0
              else allocateFile space 0 (fromIntegral reserve)
          if allocated /= 0
            then do
              removeFile path
              removeFile reservePath
              pure (Left "could not allocate the physical cleanup reserve")
            else do
              -- Release the directory so other runs can admit while this one runs.
              void (flockDescriptor directoryLock unlockFlag)
              (Right <$> action) `finally` (removeFile path >> removeFile reservePath)

reservedByOthers :: FilePath -> FilePath -> IO (Either String Natural)
reservedByOthers directory ownName = do
  names <- listDirectory directory
  foldM add (Right 0) [name | name <- names, ".reservation" `isSuffixOf` name, name /= ownName]
 where
  add total name = case total of
    Left failure -> pure (Left failure)
    Right sofar -> do
      let path = directory </> name
      withFile path $ \descriptor -> do
        ended <- flockDescriptor descriptor (exclusiveLock .|. nonBlockingLock)
        if ended == 0
          then do
            removeFile path
            let reservePath = take (length path - length ".reservation") path ++ ".reserve"
            _ <- try (removeFile reservePath) :: IO (Either IOException ())
            pure (Right sofar)
          else do
            text <- ByteString8.unpack <$> ByteString8.readFile path
            pure $ case readMaybe text of
              Just bytes -> Right (sofar + bytes)
              Nothing -> Left ("a live disk reservation is unreadable: " ++ name)

withFile :: FilePath -> (CInt -> IO value) -> IO value
withFile path use =
  bracket
    ( openFd
        path
        ReadWrite
        (defaultFileFlags {creat = Just 0o600, nofollow = True, cloexec = True})
    )
    closeFd
    (\(Fd handle) -> use handle)

data ObservedReservation = ObservedReservation
  { observedRun :: !String
  , observedHeld :: !Bool
  -- ^ 'False' means its run ended; the next admission removes the file
  , observedBytes :: !(Maybe Natural)
  -- ^ 'Nothing' means unreadable, which admission refuses while held
  }
  deriving (Eq, Show)

-- | Read the ledger without creating, locking out or removing anything.
observeDiskReservations :: FilePath -> IO (Either String [ObservedReservation])
observeDiskReservations directory = do
  present <- doesDirectoryExist directory
  if not present
    then pure (Right [])
    else do
      outcome <- try $ do
        names <- listDirectory directory
        mapM observe (sort [name | name <- names, ".reservation" `isSuffixOf` name])
      pure $ case outcome of
        Left (failure :: IOException) -> Left ("disk reservation ledger: " ++ show failure)
        Right observed -> Right observed
 where
  observe name = do
    let path = directory </> name
    held <- withFile path $ \descriptor -> do
      ended <- flockDescriptor descriptor (exclusiveLock .|. nonBlockingLock)
      if ended == 0
        then flockDescriptor descriptor unlockFlag >> pure False
        else pure True
    text <- ByteString8.unpack <$> ByteString8.readFile path
    pure
      ( ObservedReservation
          (take (length name - length ".reservation") name)
          held
          (readMaybe text)
      )

renderDiskReservations :: Either String [ObservedReservation] -> String
renderDiskReservations observed = case observed of
  Left failure -> failure ++ "\n"
  Right [] -> "reservations none\n"
  Right entries ->
    unlines
      [ "reservation "
          ++ observedRun entry
          ++ (if observedHeld entry then " held " else " ended ")
          ++ maybe "unreadable" (\bytes -> show bytes ++ " bytes") (observedBytes entry)
      | entry <- entries
      ]
