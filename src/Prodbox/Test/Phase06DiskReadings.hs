-- | Sample the available bytes of each filesystem a run writes, and report the
-- readings before, at the lowest point and after.
module Prodbox.Test.Phase06DiskReadings
  ( DiskReadings (..)
  , withDiskReadings
  , renderDiskReadings
  , foldReading
  , mountPointFor
  , filesystemMountOf
  , admitEveryFilesystem
  ) where

import Control.Concurrent (threadDelay)
import Control.Concurrent.Async (link, withAsync)
import Control.Monad (forM, forever)
import Data.IORef (IORef, atomicModifyIORef', newIORef, readIORef)
import Data.List (isPrefixOf)
import GHC.Clock (getMonotonicTimeNSec)
import Numeric.Natural (Natural)
import Prodbox.Capacity.NativeHostProbe (observeNativeFilesystemBefore)
import System.FilePath (splitDirectories)

data DiskReadings = DiskReadings
  { readingPath :: !FilePath
  , readingBefore :: !(Maybe Natural)
  , readingLowest :: !(Maybe Natural)
  , readingAfter :: !(Maybe Natural)
  }
  deriving (Eq, Show)

-- | The lower of what was seen so far and a new sample. A failed sample does
-- not replace a reading.
foldReading :: Maybe Natural -> Maybe Natural -> Maybe Natural
foldReading seen sample = case (seen, sample) of
  (Just a, Just b) -> Just (min a b)
  (Just a, Nothing) -> Just a
  (Nothing, other) -> other

available :: FilePath -> IO (Maybe Natural)
available path = do
  start <- getMonotonicTimeNSec
  observed <- observeNativeFilesystemBefore (start + 3000000000) path
  pure (either (const Nothing) (Just . snd) observed)

sampleEvery :: [FilePath] -> IORef [Maybe Natural] -> IO ()
sampleEvery paths lowest = forever $ do
  threadDelay 10000000
  samples <- mapM available paths
  atomicModifyIORef' lowest (\seen -> (zipWith foldReading seen samples, ()))

withDiskReadings :: [FilePath] -> IO value -> IO (value, [DiskReadings])
withDiskReadings paths action = do
  before <- mapM available paths
  lowest <- newIORef before
  value <-
    withAsync (sampleEvery paths lowest) $ \sampler -> do
      link sampler
      action
  after <- mapM available paths
  seen <- readIORef lowest
  readings <-
    forM (zip (zip paths before) (zip (zipWith foldReading seen after) after)) $
      \((path, start), (low, end)) -> pure (DiskReadings path start low end)
  pure (value, readings)

renderDiskReadings :: DiskReadings -> String
renderDiskReadings readings =
  "disk "
    ++ readingPath readings
    ++ " available before="
    ++ shown (readingBefore readings)
    ++ " lowest="
    ++ shown (readingLowest readings)
    ++ " after="
    ++ shown (readingAfter readings)
 where
  shown = maybe "unobservable" show

-- | The mount point that holds a path, from @mountinfo@ text. A directory the
-- caller cannot stat is still located, because the mount table is readable.
mountPointFor :: String -> FilePath -> FilePath
mountPointFor mountinfo path =
  foldr longer "/" [point | line <- lines mountinfo, _ : _ : _ : _ : point : _ <- [words line]]
 where
  longer point best
    | contains point && length point > length best = point
    | otherwise = best
  contains point = splitDirectories point `isPrefixOf` splitDirectories path

filesystemMountOf :: FilePath -> IO FilePath
filesystemMountOf path = do
  table <- readFile "/proc/self/mountinfo"
  length table `seq` pure (mountPointFor table path)

-- | Admit every written filesystem, refusing on the first that cannot and
-- naming it.
admitEveryFilesystem
  :: (FilePath -> IO (Either String ())) -> [FilePath] -> IO (Either String ())
admitEveryFilesystem admit paths = case paths of
  [] -> pure (Right ())
  path : rest -> do
    observed <- admit path
    case observed of
      Left refusal -> pure (Left (path ++ ": " ++ refusal))
      Right () -> admitEveryFilesystem admit rest
