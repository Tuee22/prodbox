-- | Pure eviction planning for the shared test store (P06-T08). Only entries
-- positively observed as unreferenced may be evicted. An entry whose
-- references cannot be read counts as referenced, and an entry declared by
-- the authored configuration or cited by evidence is never evicted. When
-- eviction cannot bring the store under its byte cap the plan refuses, so
-- the caller refuses new content rather than evicting a referenced entry.
module Prodbox.Control.SharedStoreEviction
  ( StoreReference (..)
  , StoreEntry (..)
  , EvictionPlan (..)
  , planStoreEviction
  ) where

import Data.List (sortOn)
import Numeric.Natural (Natural)

-- | What is known about the references to one entry.
data StoreReference
  = Unreferenced
  | Referenced
  | ReferencesUnreadable
  | DeclaredOrCited
  deriving (Eq, Show)

data StoreEntry = StoreEntry
  { entryIdentity :: !String
  , entryBytes :: !Natural
  , entryAgeSeconds :: !Natural
  , entryReference :: !StoreReference
  }
  deriving (Eq, Show)

data EvictionPlan
  = WithinCap
  | Evict [String]
  | RefuseNewContent Natural
  deriving (Eq, Show)

-- | Plan evictions so that the store plus @incoming@ bytes fits @cap@. The
-- oldest unreferenced entries go first. @RefuseNewContent@ carries the bytes
-- still over the cap after every evictable entry is chosen.
planStoreEviction :: Natural -> Natural -> [StoreEntry] -> EvictionPlan
planStoreEviction cap incoming entries
  | needed == 0 = WithinCap
  | remaining == 0 = Evict (map entryIdentity chosen)
  | otherwise = RefuseNewContent remaining
 where
  used = sum (map entryBytes entries) + incoming
  needed = if used > cap then used - cap else 0
  evictable =
    sortOn (\e -> (negate (toInteger (entryAgeSeconds e)), entryIdentity e)) $
      filter ((== Unreferenced) . entryReference) entries
  (chosen, freed) = takeUntil needed evictable
  remaining = if freed >= needed then 0 else needed - freed
  takeUntil target = go [] 0
   where
    go acc total [] = (reverse acc, total)
    go acc total (e : rest)
      | total >= target = (reverse acc, total)
      | otherwise = go (e : acc) (total + entryBytes e) rest
