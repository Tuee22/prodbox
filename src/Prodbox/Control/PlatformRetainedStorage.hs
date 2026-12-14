-- | Observe the deployment-owned filesystem used by Pulsar's retained
-- BookKeeper ledger. Separate mounts may have different writable capacity.
module Prodbox.Control.PlatformRetainedStorage
  ( admitLocalPulsarStorage
  , bookieHasWritableStorage
  , diskReservationAdmits
  , admitRunDiskReservation
  , stageFenceAdmits
  , admitStageHeadroom
  , stageHeadroomBytes
  ) where

import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (runExceptT, throwE)
import GHC.Clock (getMonotonicTimeNSec)
import Numeric.Natural (Natural)
import Prodbox.Capacity.NativeHostProbe (observeNativeFilesystemBefore)
import System.FilePath ((</>))
import System.IO.Error (isDoesNotExistError, tryIOError)
import System.Posix.Files (getSymbolicLinkStatus, isDirectory)

admitLocalPulsarStorage :: FilePath -> IO (Either String ())
admitLocalPulsarStorage root = runExceptT $ do
  target <- descend root ["pulsar", "bookie"]
  start <- liftIO getMonotonicTimeNSec
  observed <- liftIO (observeNativeFilesystemBefore (start + 3000000000) target)
  (total, available) <-
    either (const (throwE "The Pulsar ledger filesystem is unobservable.")) pure observed
  unless (bookieHasWritableStorage total available) $
    throwE $
      "The Pulsar ledger filesystem cannot admit writable BookKeeper storage. Available "
        ++ show available
        ++ " of "
        ++ show total
        ++ " bytes. The selected BookKeeper requires at least five percent available."
 where
  descend parent [] = pure parent
  descend parent (segment : remaining) = do
    let path = parent </> segment
    status <- liftIO (tryIOError (getSymbolicLinkStatus path))
    case status of
      Right found | isDirectory found -> descend path remaining
      Left failure | isDoesNotExistError failure -> pure parent
      _ -> throwE "The selected Pulsar ledger path is not an observable directory."

-- The pinned BookKeeper stops accepting writes above 95 percent used.
bookieHasWritableStorage :: Natural -> Natural -> Bool
bookieHasWritableStorage total available =
  total > 0 && available <= total && available * 20 >= total

-- | Pure core of per-run disk admission. A run's demand, plus the
-- reservations of other admitted runs, must fit inside the observed free
-- bytes and still leave the filesystem above the BookKeeper write floor.
-- The result is False when the arithmetic would underflow.
diskReservationAdmits :: Natural -> Natural -> Natural -> Natural -> Bool
diskReservationAdmits total available reservedByOthers demand =
  let claimed = reservedByOthers + demand
   in available >= claimed && bookieHasWritableStorage total (available - claimed)

-- | Refuse before any effect when the filesystem holding @path@ cannot admit
-- @demand@ bytes plus the reservations of other admitted runs. Other runs'
-- reservations are not recorded yet, so @reservedByOthers@ is supplied by
-- the caller. The refusal names the observed, required and reserved bytes.
admitRunDiskReservation :: FilePath -> Natural -> Natural -> IO (Either String ())
admitRunDiskReservation path reservedByOthers demand = do
  start <- getMonotonicTimeNSec
  observed <- observeNativeFilesystemBefore (start + 3000000000) path
  pure $ case observed of
    Left _ -> Left "The filesystem holding the run root is unobservable."
    Right (total, available)
      | diskReservationAdmits total available reservedByOthers demand -> Right ()
      | otherwise ->
          Left $
            "The filesystem cannot admit this run's disk reservation. Observed "
              ++ show available
              ++ " available of "
              ++ show total
              ++ " bytes; required "
              ++ show demand
              ++ " bytes above the BookKeeper write floor; reserved by other runs "
              ++ show reservedByOthers
              ++ " bytes."

-- | Bytes a stage must still be able to write above the BookKeeper floor.
stageHeadroomBytes :: Natural
stageHeadroomBytes = 1073741824

-- | Whether a stage may begin: its headroom must still fit above the write floor.
stageFenceAdmits :: Natural -> Natural -> Bool
stageFenceAdmits total available = diskReservationAdmits total available 0 stageHeadroomBytes

-- | The fence a run repeats before each stage's first effect: the filesystem must
-- still hold 'stageHeadroomBytes' and the BookKeeper write floor, whatever other
-- writers have taken since admission. A refusal names the stage and the
-- bytes, performs no effect, and leaves the stage to be replayed.
admitStageHeadroom :: String -> FilePath -> IO (Either String ())
admitStageHeadroom stage path = do
  start <- getMonotonicTimeNSec
  observed <- observeNativeFilesystemBefore (start + 3000000000) path
  pure $ case observed of
    Left _ -> Left ("Stage " ++ stage ++ ": the filesystem holding the run root is unobservable.")
    Right (total, available)
      | stageFenceAdmits total available -> Right ()
      | otherwise ->
          Left $
            "Stage "
              ++ stage
              ++ " refused before any effect: "
              ++ show available
              ++ " bytes available of "
              ++ show total
              ++ "; it needs "
              ++ show stageHeadroomBytes
              ++ " bytes above the BookKeeper write floor. Free space and replay the same operation."
