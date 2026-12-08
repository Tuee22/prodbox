{-# LANGUAGE OverloadedStrings #-}

-- | Bounded version and delete-marker inventories for an exact shared
-- prefix or a dedicated, owner-bound canary bucket.
module Prodbox.Aws.Native.S3Versions
  ( S3VersionedPrefix
  , mkS3VersionedPrefix
  , expectedBucketOwner
  , versionedBucket
  , S3VersionedPrefixState (..)
  , S3PrefixCleanup (..)
  , S3ObjectVersion (..)
  , S3ObjectVersionKind (..)
  , S3VersionInventory (..)
  , observeS3VersionedPrefix
  , removeS3VersionedPrefixBatch
  , observeStorageCanaryVersions
  , observeStorageCanaryVersionsWithForeignOwner
  , removeStorageCanaryVersionBatch
  , decodeS3InventoryKey
  )
where

import Control.Monad (unless, void)
import Data.Bifunctor (first)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Char (isControl, isHexDigit, isSpace)
import Data.Either (lefts)
import Data.List.NonEmpty (NonEmpty)
import Data.List.NonEmpty qualified as NonEmpty
import Data.Maybe (isNothing)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8', encodeUtf8)
import Network.HTTP.Types.URI (urlDecode)
import Prodbox.Aws.CredentialHandle
  ( CredentialHandle
  , credentialHandleRegion
  , credentialHandleSecurityToken
  , toSigV4Credentials
  )
import Prodbox.Aws.Native.S3 (s3BucketPath, s3Endpoint, s3Scope)
import Prodbox.Aws.Native.Wire
  ( AwsClientError (AwsResponseParseFailure, AwsServiceError, AwsSigningError)
  , AwsErrorFormat (XmlErrorFormat)
  , AwsServiceFault (awsFaultCode, awsFaultHttpStatus)
  , Idempotency (Idempotent)
  , NativeAwsSender
  , buildSignedRequest
  , performAwsRequest
  )
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Infra.DedicatedAdapterIam (validateDedicatedPrefix)
import Prodbox.Lifecycle.DnsRecord (AwsAccountId, awsAccountIdText, mkAwsAccountId)
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Settings.Coordinate (S3BucketName, awsRegionText, s3BucketNameText)
import Text.XML qualified as XML

data S3VersionedPrefix = S3VersionedPrefix
  { expectedBucketOwner :: !AwsAccountId
  , versionedBucket :: !S3BucketName
  , objectPrefix :: !Text
  }
  deriving (Eq, Show)

mkS3VersionedPrefix :: AwsAccountId -> S3BucketName -> Text -> Either String S3VersionedPrefix
mkS3VersionedPrefix owner bucket rawPrefix = do
  prefix <- validateDedicatedPrefix rawPrefix
  pure (S3VersionedPrefix owner bucket (prefix <> "/"))

data S3VersionedPrefixState
  = S3VersionedBucketAbsent
  | S3VersionedPrefixEmpty
  | S3VersionedPrefixOccupied
  deriving (Eq, Show)

data S3PrefixCleanup = S3PrefixCleanup
  { s3VersionsAttempted :: !Int
  , s3VersionRemovalFailures :: ![AwsClientError]
  , s3PrefixReadBack :: !(Either AwsClientError S3VersionedPrefixState)
  }
  deriving (Eq, Show)

data S3ObjectVersionKind = S3StoredObject | S3DeleteMarker
  deriving (Eq, Show)

data S3ObjectVersion = S3ObjectVersion
  { s3VersionKey :: !Text
  , s3VersionId :: !Text
  , s3VersionKind :: !S3ObjectVersionKind
  }
  deriving (Eq, Show)

data S3VersionInventory
  = S3VersionBucketMissing
  | S3VersionPage ![S3ObjectVersion]
  | S3VersionPartialPage !(NonEmpty S3ObjectVersion)
  deriving (Eq, Show)

observeS3VersionedPrefix
  :: CredentialHandle origin
  -> NativeAwsSender
  -> S3VersionedPrefix
  -> IO (Either AwsClientError S3VersionedPrefixState)
observeS3VersionedPrefix handle send prefix =
  fmap inventoryState <$> observeVersions handle send prefix

-- | Inventory the entire exact canary bucket, including keys outside the
-- canary's sample object set. A partial page supports bounded removal but
-- cannot prove the complete set of versions.
observeStorageCanaryVersions
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3VersionInventory)
observeStorageCanaryVersions handle send =
  withCanaryBucket handle (observeVersions handle send)

-- | Qualification of observer sensitivity uses the same exact bucket and
-- valid signature, with an intentionally mismatched expected owner. S3 must
-- reject the read. This path cannot reach any write operation.
observeStorageCanaryVersionsWithForeignOwner
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3VersionInventory)
observeStorageCanaryVersionsWithForeignOwner handle send =
  withCanaryBucket handle $ \prefix -> do
    let foreignAccount
          | awsAccountIdText (expectedBucketOwner prefix) == "000000000000" = "111111111111"
          | otherwise = "000000000000"
    case mkAwsAccountId foreignAccount of
      Left _ -> pure (Left (AwsSigningError "the mismatched owner test account is invalid"))
      Right account -> observeVersions handle send prefix {expectedBucketOwner = account}

removeStorageCanaryVersionBatch
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3PrefixCleanup)
removeStorageCanaryVersionBatch handle send =
  withCanaryBucket handle (removeS3VersionedPrefixBatch handle send)

withCanaryBucket
  :: CredentialHandle origin
  -> (S3VersionedPrefix -> IO (Either AwsClientError result))
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError result)
withCanaryBucket handle action scope
  | credentialHandleRegion handle /= encodeUtf8 (awsRegionText (Canary.canaryRegion scope)) =
      pure (Left (AwsSigningError "S3 version inventory and credential regions differ"))
  | otherwise = action (S3VersionedPrefix (Canary.canaryAccount scope) (Canary.canaryBucket scope) "")

-- | Remove one bounded page of explicit version IDs after the caller has
-- quiesced writers. The next invocation starts at the prefix again. The
-- independent read-back runs even if individual deletions fail.
removeS3VersionedPrefixBatch
  :: CredentialHandle origin
  -> NativeAwsSender
  -> S3VersionedPrefix
  -> IO (Either AwsClientError S3PrefixCleanup)
removeS3VersionedPrefixBatch handle send prefix = do
  observed <- observeVersions handle send prefix
  case observed of
    Left failure -> pure (Left failure)
    Right inventory -> case inventory of
      S3VersionBucketMissing -> emptyResult inventory
      S3VersionPage [] -> emptyResult inventory
      S3VersionPage versions -> removeVersions versions
      S3VersionPartialPage versions -> removeVersions (NonEmpty.toList versions)
 where
  emptyResult inventory = pure (Right (S3PrefixCleanup 0 [] (Right (inventoryState inventory))))
  removeVersions versions = do
    removed <- traverse removeVersion versions
    readBack <- observeS3VersionedPrefix handle send prefix
    pure (Right (S3PrefixCleanup (length versions) (lefts removed) readBack))

  removeVersion version =
    void
      <$> request
        handle
        send
        prefix
        "s3:DeleteObjectVersion"
        "DELETE"
        (bucketPath prefix <> "/" <> encodeUtf8 (s3VersionKey version))
        [("versionId", encodeUtf8 (s3VersionId version))]

inventoryState :: S3VersionInventory -> S3VersionedPrefixState
inventoryState S3VersionBucketMissing = S3VersionedBucketAbsent
inventoryState (S3VersionPage []) = S3VersionedPrefixEmpty
inventoryState (S3VersionPage (_ : _)) = S3VersionedPrefixOccupied
inventoryState (S3VersionPartialPage _) = S3VersionedPrefixOccupied

observeVersions
  :: CredentialHandle origin
  -> NativeAwsSender
  -> S3VersionedPrefix
  -> IO (Either AwsClientError S3VersionInventory)
observeVersions handle send prefix = do
  observed <-
    request
      handle
      send
      prefix
      "s3:ListObjectVersions"
      "GET"
      (bucketPath prefix)
      [ ("versions", "")
      , ("prefix", encodeUtf8 (objectPrefix prefix))
      , ("encoding-type", "url")
      , ("max-keys", ByteString8.pack (show maximumVersionPage))
      ]
  pure $ case observed of
    Left (AwsServiceError fault)
      | awsFaultHttpStatus fault == 404 && awsFaultCode fault == "NoSuchBucket" ->
          Right S3VersionBucketMissing
    Left failure -> Left failure
    Right body -> first AwsResponseParseFailure (parseVersions prefix body)

maximumVersionPage :: Int
maximumVersionPage = 100

parseVersions :: S3VersionedPrefix -> ByteString -> Either String S3VersionInventory
parseVersions prefix body = do
  document <-
    first
      (const "S3 returned an invalid version inventory document")
      (XML.parseLBS XML.def (LazyByteString.fromStrict body))
  let root = XML.documentRoot document
      name = XML.elementName root
      namespace = XML.nameNamespace name
      elements = elementChildren root
  unless
    ( isNothing (XML.prologueDoctype (XML.documentPrologue document))
        && XML.nameLocalName name == "ListVersionsResult"
        && isS3Namespace namespace
        && all rootLayout (XML.elementNodes root)
        && all ((== namespace) . XML.nameNamespace . XML.elementName) elements
        && all ((`elem` inventoryFields) . localName) elements
    )
    (Left "S3 returned an invalid version inventory structure")
  bucket <- requiredField "Name" root
  listedPrefix <- requiredField "Prefix" root >>= decodeS3InventoryKey
  encoding <- requiredField "EncodingType" root
  maxKeys <- requiredField "MaxKeys" root
  mapM_ (requireEmptyField root) ["KeyMarker", "VersionIdMarker", "Delimiter"]
  unless
    ( bucket == s3BucketNameText (versionedBucket prefix)
        && listedPrefix == objectPrefix prefix
        && encoding == "url"
        && maxKeys == Text.pack (show maximumVersionPage)
    )
    (Left "S3 version inventory does not match the requested bucket and prefix")
  truncated <- requiredField "IsTruncated" root
  versions <-
    traverse
      (parseVersion (objectPrefix prefix))
      (filter ((`elem` ["Version", "DeleteMarker"]) . localName) elements)
  unless
    ( length versions <= maximumVersionPage
        && Set.size (Set.fromList (map location versions)) == length versions
    )
    (Left "S3 returned an oversized or duplicate version inventory")
  case truncated of
    "false" -> do
      mapM_ (requireEmptyField root) ["NextKeyMarker", "NextVersionIdMarker"]
      pure (S3VersionPage versions)
    "true" -> case NonEmpty.nonEmpty versions of
      Nothing -> Left "S3 returned an empty truncated version inventory"
      Just page -> pure (S3VersionPartialPage page)
    _ -> Left "S3 returned an invalid IsTruncated value"
 where
  location version = (s3VersionKey version, s3VersionId version)
  isS3Namespace value =
    value
      `elem` [Just "http://s3.amazonaws.com/doc/2006-03-01/", Just "http://s3.amazonaws.com/doc/2006-03-01"]
  inventoryFields =
    [ "Name"
    , "Prefix"
    , "EncodingType"
    , "MaxKeys"
    , "Delimiter"
    , "IsTruncated"
    , "KeyMarker"
    , "VersionIdMarker"
    , "NextKeyMarker"
    , "NextVersionIdMarker"
    , "Version"
    , "DeleteMarker"
    ]
  rootLayout (XML.NodeContent content) = Text.all isSpace content
  rootLayout (XML.NodeElement _) = True
  rootLayout (XML.NodeComment _) = True
  rootLayout (XML.NodeInstruction _) = False

parseVersion :: Text -> XML.Element -> Either String S3ObjectVersion
parseVersion prefix element = do
  key <- requiredField "Key" element >>= decodeS3InventoryKey
  version <- requiredField "VersionId" element
  unless
    ( prefix `Text.isPrefixOf` key
        && not (Text.null key)
        && ByteString.length (encodeUtf8 key) <= 1024
        && not (Text.any isControl key)
        && all (`notElem` [".", ".."]) (Text.splitOn "/" key)
        && not (Text.null version)
        && ByteString.length (encodeUtf8 version) <= 1024
        && not (Text.any isControl version)
    )
    (Left "S3 returned an invalid key or version ID for the requested prefix")
  let kind = if localName element == "Version" then S3StoredObject else S3DeleteMarker
  pure (S3ObjectVersion key version kind)

requiredField :: Text -> XML.Element -> Either String Text
requiredField name parent = case fieldsNamed name parent of
  [field] -> fieldText field
  _ -> Left ("S3 version inventory must contain one " ++ Text.unpack name)

requireEmptyField :: XML.Element -> Text -> Either String ()
requireEmptyField parent name = case fieldsNamed name parent of
  [] -> Right ()
  [field] -> do
    value <- fieldText field
    unless (Text.null value) (Left ("S3 returned an unexpected " ++ Text.unpack name))
  _ -> Left ("S3 returned a duplicate " ++ Text.unpack name)

fieldText :: XML.Element -> Either String Text
fieldText field = Text.concat <$> traverse content (XML.elementNodes field)
 where
  content (XML.NodeContent value) = Right value
  content _ = Left "S3 version inventory contains unexpected nested markup"

fieldsNamed :: Text -> XML.Element -> [XML.Element]
fieldsNamed name parent =
  [ child
  | child <- elementChildren parent
  , localName child == name
  , XML.nameNamespace (XML.elementName child) == XML.nameNamespace (XML.elementName parent)
  ]

elementChildren :: XML.Element -> [XML.Element]
elementChildren element = [child | XML.NodeElement child <- XML.elementNodes element]

localName :: XML.Element -> Text
localName = XML.nameLocalName . XML.elementName

decodeS3InventoryKey :: Text -> Either String Text
decodeS3InventoryKey encoded = do
  let bytes = encodeUtf8 encoded
  unless (validEscapes bytes) (Left "S3 returned an invalid URL-encoded key")
  first (const "S3 returned an invalid UTF-8 key") (decodeUtf8' (urlDecode False bytes))
 where
  validEscapes bytes =
    case ByteString8.elemIndex '%' bytes of
      Nothing -> True
      Just index ->
        let escape = ByteString.drop (index + 1) bytes
         in ByteString.length escape >= 2
              && ByteString8.all isHexDigit (ByteString.take 2 escape)
              && validEscapes (ByteString.drop 2 escape)

bucketPath :: S3VersionedPrefix -> ByteString
bucketPath = s3BucketPath . s3BucketNameText . versionedBucket

request
  :: CredentialHandle origin
  -> NativeAwsSender
  -> S3VersionedPrefix
  -> Text
  -> ByteString
  -> ByteString
  -> [(ByteString, ByteString)]
  -> IO (Either AwsClientError ByteString)
request handle send prefix label method path query =
  performAwsRequest send sign label Idempotent XmlErrorFormat
 where
  region = credentialHandleRegion handle
  sign timestamp =
    buildSignedRequest
      (toSigV4Credentials handle)
      (credentialHandleSecurityToken handle)
      (s3Scope region)
      (s3Endpoint region)
      timestamp
      method
      path
      query
      ""
      [ ("x-amz-expected-bucket-owner", encodeUtf8 (awsAccountIdText (expectedBucketOwner prefix)))
      , ("x-amz-content-sha256", hexSha256 "")
      ]
