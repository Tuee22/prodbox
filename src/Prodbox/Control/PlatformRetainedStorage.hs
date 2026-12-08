-- | Observe the deployment-owned filesystem used by Pulsar's retained
-- BookKeeper ledger. Separate mounts may have different writable capacity.
module Prodbox.Control.PlatformRetainedStorage
  ( admitLocalPulsarStorage
  , bookieHasWritableStorage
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
