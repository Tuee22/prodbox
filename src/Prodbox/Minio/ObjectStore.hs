{-# LANGUAGE OverloadedStrings #-}

-- | Typed S3-compatible object access for the prodbox-owned MinIO object
-- store. Logical names are owned by "Prodbox.Minio.EncryptedObject"; this
-- module only moves opaque object bytes, through the one native SigV4 client
-- ("Prodbox.Minio.ObjectStoreNative"). The former @aws@ CLI subprocess path and
-- its backend selector were removed (ledger row B066) once the native client's
-- live-MinIO behaviour was established by the Authority and Broker stores.
module Prodbox.Minio.ObjectStore
  ( ObjectStoreConfig (..)
  , ConditionalPutResult (..)
  , ObjectVersion (..)
  , VersionedObject (..)
  , defaultObjectStoreBucket
  , ensureObjectStoreBucket
  , getObject
  , getObjectVersioned
  , listKeys
  , putIfAbsentObserved
  , putIfVersionObserved
  )
where

import Data.ByteString (ByteString)
import Data.Text (Text)
import Prodbox.Minio.ObjectStoreNative qualified as Native
import Prodbox.Minio.ObjectStoreTypes
  ( ConditionalPutResult (..)
  , ObjectStoreConfig (..)
  , ObjectVersion (..)
  , VersionedObject (..)
  , defaultObjectStoreBucket
  )

-- | Fetch an object. A missing key or bucket is definitive absence
-- (@Right Nothing@); a connection or credential failure stays a @Left@, so a
-- failure to observe never reads as absence.
getObject :: ObjectStoreConfig -> Text -> IO (Either String (Maybe ByteString))
getObject = Native.getObject

-- | Fetch an object together with the store generation used for a subsequent
-- compare-and-swap.  Failure to observe is never collapsed into absence.
getObjectVersioned :: ObjectStoreConfig -> Text -> IO (Either String (Maybe VersionedObject))
getObjectVersioned = Native.getObjectVersioned

putIfAbsentObserved
  :: ObjectStoreConfig
  -> Text
  -> ByteString
  -> IO (Either String ConditionalPutResult)
putIfAbsentObserved = Native.putIfAbsentObserved

putIfVersionObserved
  :: ObjectStoreConfig
  -> Text
  -> ObjectVersion
  -> ByteString
  -> IO (Either String ConditionalPutResult)
putIfVersionObserved = Native.putIfVersionObserved

ensureObjectStoreBucket :: ObjectStoreConfig -> IO (Either String ())
ensureObjectStoreBucket = Native.ensureObjectStoreBucket

listKeys :: ObjectStoreConfig -> IO (Either String [Text])
listKeys = Native.listKeys
