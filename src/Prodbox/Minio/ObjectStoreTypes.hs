{-# LANGUAGE OverloadedStrings #-}

-- | Shared Model-B object-store value types, shared by the native SigV4 client
-- ("Prodbox.Minio.ObjectStoreNative") and its facade ("Prodbox.Minio.ObjectStore")
-- without a circular import.
module Prodbox.Minio.ObjectStoreTypes
  ( ObjectStoreConfig (..)
  , ObjectVersion (..)
  , VersionedObject (..)
  , ConditionalPutResult (..)
  , ConditionalDeleteResult (..)
  , defaultObjectStoreBucket
  , gatewayObjectStorePolicy
  , minioClusterServiceEndpoint
  , minioClusterServiceName
  , minioClusterServiceNamespace
  , minioSigningRegion
  , minioSigningRegionBytes
  )
where

import Data.Aeson (Value, object, (.=))
import Data.ByteString (ByteString)
import Data.ByteString.Char8 qualified as BS8
import Data.Text (Text)
import Prodbox.Aws.Region (awsRegionFromParts)

-- | The one Kubernetes Service identity used by every in-cluster MinIO
-- consumer on both supported workload substrates. This is deliberately
-- distinct from the operator-host endpoint carried by Tier-0: loopback names
-- a different network namespace inside a Pod.
minioClusterServiceName :: String
minioClusterServiceName = "minio"

minioClusterServiceNamespace :: String
minioClusterServiceNamespace = "prodbox"

minioClusterServiceEndpoint :: String
minioClusterServiceEndpoint =
  "http://"
    ++ minioClusterServiceName
    ++ "."
    ++ minioClusterServiceNamespace
    ++ ".svc.cluster.local:9000"

-- | Sprint 1.91: the one SigV4 signing scope the Model-B object store is
-- addressed under.
--
-- Three constants stated this same fact — the subprocess backend's, the native
-- client's, and the container registry's storage backend — and the subprocess
-- and native arms are deliberately substitutable. A signing-region divergence
-- between two substitutable arms presents as a signature mismatch that names
-- neither of them, so agreeing today is not the same as being one value.
--
-- __It is not an AWS coordinate.__ MinIO requires a region in the SigV4 scope
-- string and ignores which one; no AWS account is reached and no AWS namespace
-- is consulted. It is @config_doctrine.md at 583443f, section 0's second compiled class ("not
-- AWS"), not a deployment choice, and it does not move to Dhall.
minioSigningRegion :: String
minioSigningRegion = awsRegionFromParts "us" "east" 1

-- | 'minioSigningRegion' in the encoding the signing algebra consumes.
minioSigningRegionBytes :: ByteString
minioSigningRegionBytes = BS8.pack minioSigningRegion

data ObjectStoreConfig = ObjectStoreConfig
  { objectStoreEndpoint :: String
  , objectStoreBucket :: String
  , objectStoreAccessKey :: String
  , objectStoreSecretKey :: String
  }
  deriving (Eq, Show)

-- | ETag returned by the S3-compatible store and used for conditional writes.
-- It is not a monotone revision or proof of history; callers must establish
-- provenance and rollback protection at their own boundary.
newtype ObjectVersion = ObjectVersion {objectVersionEtag :: Text}
  deriving (Eq, Ord, Show)

data VersionedObject = VersionedObject
  { versionedObjectBytes :: ByteString
  , versionedObjectVersion :: ObjectVersion
  }
  deriving (Eq, Show)

-- | The outcome of a conditional put. Sprint 1.76: the applied arm carries the
-- version the store returned for the write it just accepted — the receipt of a
-- round trip that actually landed. Discarding it was what left every caller
-- unable to distinguish "a write reached the store" from "I decided one had",
-- so the receipt is threaded rather than dropped.
data ConditionalPutResult
  = ConditionalPutApplied !ObjectVersion
  | ConditionalPutConflict
  deriving (Eq, Show)

data ConditionalDeleteResult
  = ConditionalDeleteApplied
  | ConditionalDeleteConflict
  deriving (Eq, Show)

defaultObjectStoreBucket :: String
defaultObjectStoreBucket = "prodbox-state"

-- | Gateway's application object-store user can operate in its own bucket.
gatewayObjectStorePolicy :: Value
gatewayObjectStorePolicy =
  object
    [ "Version" .= ("2012-10-17" :: String)
    , "Statement"
        .= [ statement ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"] (bucket ++ "/*")
           , statement ["s3:ListBucket"] bucket
           ]
    ]
 where
  bucket = "arn:aws:s3:::" ++ defaultObjectStoreBucket
  statement :: [String] -> String -> Value
  statement actions resource =
    object ["Effect" .= ("Allow" :: String), "Action" .= actions, "Resource" .= [resource]]
