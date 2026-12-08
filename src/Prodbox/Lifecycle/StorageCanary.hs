{-# LANGUAGE OverloadedStrings #-}

-- | The storage canary's exact resource coordinate. This is a declaration
-- for Authority admission, not evidence of provider ownership or presence.
module Prodbox.Lifecycle.StorageCanary
  ( StorageCanaryScope
  , StorageCanaryScopeError (..)
  , StorageCanaryAction (..)
  , storageCanaryActionText
  , parseStorageCanaryAction
  , storageCanaryMutationLeavesBucket
  , isStorageCanaryTestAction
  , storageCanaryPresentEvidence
  , storageCanaryAbsentEvidence
  , storageCanaryResidueEvidence
  , storageCanaryObservationUnavailable
  , storageCanaryScope
  , storageCanaryScopeWire
  , parseStorageCanaryScopeWire
  , storageCanaryBucketName
  , canaryAuthorityScope
  , canaryAccount
  , canaryRegion
  , canaryBucket
  , canaryOwnershipTags
  )
where

import Codec.Serialise (Serialise (..))
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (..)
  , DeploymentScope
  , scopeKindName
  , validDeploymentIdentifier
  , validRootGeneration
  )
import Prodbox.Lifecycle.DnsRecord (AwsAccountId, awsAccountIdText, mkAwsAccountId)
import Prodbox.Lifecycle.OwnedResourceTags (OwnedResourceTag, prodboxManagedByTag)
import Prodbox.Settings.Coordinate
  ( AwsRegion
  , CoordinateError
  , S3BucketName
  , awsRegionText
  , mkAwsRegion
  , mkS3BucketName
  )

data StorageCanaryScope = StorageCanaryScope
  { canaryAuthorityScope :: !Text
  , canaryRootGeneration :: !Text
  , canaryAccount :: !AwsAccountId
  , canaryRegion :: !AwsRegion
  , canaryBucket :: !S3BucketName
  , canaryOwnershipTags :: ![OwnedResourceTag]
  }
  deriving (Eq, Show)

instance Serialise StorageCanaryScope where
  encode = encode . storageCanaryScopeWire
  decode = do
    wire <- decode
    either (fail . show) pure (parseStorageCanaryScopeWire wire)

data StorageCanaryAction
  = CanaryStatus
  | CanaryReconcile
  | CanaryDelete
  | CanaryReconcileLostCreateReply
  | CanaryRetainTestVersion
  deriving (Eq, Show)

instance Serialise StorageCanaryAction where
  encode = encode . storageCanaryActionText
  decode = do
    wire <- decode
    maybe (fail "unregistered storage-canary action") pure (parseStorageCanaryAction wire)

storageCanaryActionText :: StorageCanaryAction -> Text
storageCanaryActionText action = case action of
  CanaryStatus -> "status"
  CanaryReconcile -> "reconcile"
  CanaryDelete -> "delete"
  CanaryReconcileLostCreateReply -> "test-lose-create-reply"
  CanaryRetainTestVersion -> "test-retain-version"

parseStorageCanaryAction :: Text -> Maybe StorageCanaryAction
parseStorageCanaryAction action = case action of
  "status" -> Just CanaryStatus
  "reconcile" -> Just CanaryReconcile
  "delete" -> Just CanaryDelete
  "test-lose-create-reply" -> Just CanaryReconcileLostCreateReply
  "test-retain-version" -> Just CanaryRetainTestVersion
  _ -> Nothing

storageCanaryMutationLeavesBucket :: StorageCanaryAction -> Bool
storageCanaryMutationLeavesBucket action = case action of
  CanaryReconcile -> True
  CanaryReconcileLostCreateReply -> True
  CanaryRetainTestVersion -> True
  _ -> False

isStorageCanaryTestAction :: StorageCanaryAction -> Bool
isStorageCanaryTestAction action = case action of
  CanaryReconcileLostCreateReply -> True
  CanaryRetainTestVersion -> True
  _ -> False

storageCanaryPresentEvidence, storageCanaryAbsentEvidence, storageCanaryResidueEvidence :: Text
storageCanaryPresentEvidence = "storage-canary ready with two verified versions and one delete marker"
storageCanaryAbsentEvidence = "storage-canary bucket absent"
storageCanaryResidueEvidence = "storage-canary test version retained"

storageCanaryObservationUnavailable :: Text
storageCanaryObservationUnavailable = "the retained storage-canary observation did not establish a result"

data StorageCanaryScopeError
  = StorageCanaryGenerationInvalid
  | StorageCanaryAuthorityScopeInvalid
  | StorageCanaryWireInvalid
  | StorageCanaryBucketNameInvalid !CoordinateError
  deriving (Eq, Show)

storageCanaryScope
  :: DeploymentScope
  -> String
  -> AwsAccountId
  -> AwsRegion
  -> Either StorageCanaryScopeError StorageCanaryScope
storageCanaryScope deployment generation =
  declaredCanaryScope (Text.pack (scopeKindName deployment)) (Text.pack generation)

declaredCanaryScope
  :: Text -> Text -> AwsAccountId -> AwsRegion -> Either StorageCanaryScopeError StorageCanaryScope
declaredCanaryScope authority generation account region
  | not (validRootGeneration (Text.unpack generation)) = Left StorageCanaryGenerationInvalid
  | otherwise = do
      (environment, identifier) <- parseCanaryAuthorityScope authority
      bucket <- first StorageCanaryBucketNameInvalid (storageCanaryBucketName authority account region)
      pure
        StorageCanaryScope
          { canaryAuthorityScope = authority
          , canaryRootGeneration = generation
          , canaryAccount = account
          , canaryRegion = region
          , canaryBucket = bucket
          , canaryOwnershipTags =
              [ prodboxManagedByTag
              , ("prodbox.io/purpose", "storage-canary")
              , ("prodbox.io/environment", environmentName environment)
              , ("prodbox.io/deployment", identifier)
              , ("prodbox.io/generation", generation)
              ]
          }
 where
  environmentName environment = case environment of
    Production -> "production"
    Test -> "test"

-- | A scoped IAM credential can name the same bucket before a particular
-- root generation uses it. A replaced generation still requires its own
-- matching ownership tags and cannot adopt the older generation's bucket.
storageCanaryBucketName :: Text -> AwsAccountId -> AwsRegion -> Either CoordinateError S3BucketName
storageCanaryBucketName authority account region = mkS3BucketName bucketName
 where
  -- The account and region are also explicit in the AWS namespace suffix.
  fingerprint = Text.take 24 (decodeUtf8 (hexSha256 (encodeUtf8 authority)))
  bucketName =
    Text.intercalate "-" ["pbx-c", fingerprint, awsAccountIdText account, awsRegionText region, "an"]

parseCanaryAuthorityScope :: Text -> Either StorageCanaryScopeError (DeploymentEnvironment, Text)
parseCanaryAuthorityScope authority
  | Just identifier <- Text.stripPrefix "prodbox-t-" authority = validate Test identifier
  | Just identifier <- Text.stripPrefix "prodbox-p-" authority = validate Production identifier
  | otherwise = Left StorageCanaryAuthorityScopeInvalid
 where
  validate environment identifier
    | validDeploymentIdentifier (Text.unpack identifier) = Right (environment, identifier)
    | otherwise = Left StorageCanaryAuthorityScopeInvalid

storageCanaryScopeWire :: StorageCanaryScope -> Text
storageCanaryScopeWire scope =
  Text.intercalate
    ":"
    [ canaryAuthorityScope scope
    , canaryRootGeneration scope
    , awsAccountIdText (canaryAccount scope)
    , awsRegionText (canaryRegion scope)
    ]

parseStorageCanaryScopeWire :: Text -> Either StorageCanaryScopeError StorageCanaryScope
parseStorageCanaryScopeWire raw = case Text.splitOn ":" raw of
  [authority, generation, account, region] -> do
    validatedAccount <- first (const StorageCanaryWireInvalid) (mkAwsAccountId account)
    validatedRegion <- first (const StorageCanaryWireInvalid) (mkAwsRegion region)
    scope <- declaredCanaryScope authority generation validatedAccount validatedRegion
    if storageCanaryScopeWire scope == raw
      then Right scope
      else Left StorageCanaryWireInvalid
  _ -> Left StorageCanaryWireInvalid
