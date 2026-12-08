{-# LANGUAGE OverloadedStrings #-}

-- | The native provider operations for the owned storage canary. All
-- operations take the coordinate recorded by the Authority. The caller owns
-- admission, ownership read-back and the order of effects.
module Prodbox.Aws.Native.S3Canary
  ( S3CanaryProtection (..)
  , S3CanaryInventory (..)
  , S3CanarySample (..)
  , S3CanaryMultipartUpload
  , canarySampleKey
  , observeCanaryProtection
  , observeCanaryInventory
  , observeCanaryInventoryWithForeignOwner
  , enableCanaryVersioning
  , enableCanaryEncryption
  , blockCanaryPublicAccess
  , putCanarySample
  , observeCanarySampleVersion
  , addCanaryDeleteMarker
  , observeCanaryMultipartUploads
  , abortCanaryMultipartUpload
  , deleteCanaryBucket
  )
where

import Control.Monad (unless, void)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Crypto.Hash (Digest, MD5, hash)
import Data.Bifunctor (first)
import Data.ByteArray (convert)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Base64 qualified as Base64
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Char (isControl, isSpace)
import Data.Maybe (isNothing)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Prodbox.Aws.CredentialHandle
  ( CredentialHandle
  , credentialHandleRegion
  , credentialHandleSecurityToken
  , toSigV4Credentials
  )
import Prodbox.Aws.Native.S3
  ( S3CanaryOwnership (..)
  , observeStorageCanaryOwnership
  , parseBucketEncryption
  , parseBucketVersioning
  , parsePublicAccessBlock
  , renderBucketEncryptionXml
  , renderBucketVersioningXml
  , renderPublicAccessBlockXml
  , s3BucketPath
  , s3Endpoint
  , s3Scope
  )
import Prodbox.Aws.Native.S3Versions
  ( S3ObjectVersion
  , S3VersionInventory (..)
  , decodeS3InventoryKey
  , observeStorageCanaryVersions
  , observeStorageCanaryVersionsWithForeignOwner
  )
import Prodbox.Aws.Native.Wire
  ( AwsClientError (AwsResponseParseFailure, AwsServiceError, AwsSigningError)
  , AwsErrorFormat (XmlErrorFormat)
  , AwsServiceFault (awsFaultCode, awsFaultHttpStatus)
  , Idempotency (Idempotent, Mutating)
  , NativeAwsSender
  , buildSignedRequest
  , performAwsRequest
  )
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Lifecycle.DnsRecord (awsAccountIdText)
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Settings.Coordinate (S3BucketName, awsRegionText, s3BucketNameText)
import Text.XML qualified as XML

data S3CanaryProtection = S3CanaryProtection
  { canaryVersioningEnabled :: !Bool
  , canaryEncryptionEnabled :: !Bool
  , canaryPublicAccessBlocked :: !Bool
  }
  deriving (Eq, Show)

data S3CanaryInventory
  = S3CanaryInventoryAbsent
  | S3CanaryInventoryOwned ![S3ObjectVersion]
  deriving (Eq, Show)

-- | The independent inventory needs both the exact owner query and the
-- complete version inventory. Any failed or conflicting observation blocks
-- the assertion of absence.
observeCanaryInventory
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3CanaryInventory)
observeCanaryInventory handle send scope =
  observeScopedCanaryInventory handle send scope (observeStorageCanaryVersions handle send scope)

observeCanaryInventoryWithForeignOwner
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3CanaryInventory)
observeCanaryInventoryWithForeignOwner handle send scope =
  observeScopedCanaryInventory
    handle
    send
    scope
    (observeStorageCanaryVersionsWithForeignOwner handle send scope)

observeScopedCanaryInventory
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3VersionInventory)
  -> IO (Either AwsClientError S3CanaryInventory)
observeScopedCanaryInventory handle send scope observeVersions = runExceptT $ do
  owner <- ExceptT (observeStorageCanaryOwnership handle send scope)
  versions <- ExceptT observeVersions
  case owner of
    S3CanaryBucketAbsent | versions == S3VersionBucketMissing -> pure S3CanaryInventoryAbsent
    S3CanaryBucketOwned | S3VersionPage entries <- versions -> pure (S3CanaryInventoryOwned entries)
    _ ->
      throwE
        ( AwsResponseParseFailure
            "storage-canary ownership and inventory do not describe the same owned scope"
        )

data S3CanarySample = RetainedSample | DeletedSample | TestResidueSample
  deriving (Eq, Show)

-- The caller obtains this coordinate from the owner-bound S3 inventory.
data S3CanaryMultipartUpload = S3CanaryMultipartUpload !S3BucketName !Text !Text
  deriving (Eq, Ord, Show)

canarySampleKey :: S3CanarySample -> Text
canarySampleKey sample = case sample of
  RetainedSample -> "storage-canary/retained"
  DeletedSample -> "storage-canary/deleted"
  TestResidueSample -> "storage-canary/test-residue"

canarySampleBody :: S3CanarySample -> ByteString
canarySampleBody sample = "prodbox " <> encodeUtf8 (canarySampleKey sample) <> "\n"

observeCanaryProtection
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError S3CanaryProtection)
observeCanaryProtection handle send scope = runExceptT $ do
  versions <- ExceptT (observe "s3:GetBucketVersioning" "versioning" parseBucketVersioning Nothing)
  encryption <-
    ExceptT $
      observe
        "s3:GetBucketEncryption"
        "encryption"
        parseBucketEncryption
        (Just "ServerSideEncryptionConfigurationNotFoundError")
  access <-
    ExceptT $
      observe
        "s3:GetPublicAccessBlock"
        "publicAccessBlock"
        parsePublicAccessBlock
        (Just "NoSuchPublicAccessBlockConfiguration")
  pure (S3CanaryProtection versions encryption access)
 where
  observe label query parse missing = do
    result <- request handle send scope label Idempotent "GET" "" [(query, "")] "" []
    pure $ case result of
      Left (AwsServiceError fault)
        | awsFaultHttpStatus fault == 404
        , Just (awsFaultCode fault) == missing ->
            Right False
      _ -> result >>= first AwsResponseParseFailure . parse

enableCanaryVersioning
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
enableCanaryVersioning handle send =
  putBucketSetting handle send "s3:PutBucketVersioning" "versioning" renderBucketVersioningXml

enableCanaryEncryption
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
enableCanaryEncryption handle send =
  putBucketSetting handle send "s3:PutBucketEncryption" "encryption" renderBucketEncryptionXml

blockCanaryPublicAccess
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
blockCanaryPublicAccess handle send =
  putBucketSetting
    handle
    send
    "s3:PutPublicAccessBlock"
    "publicAccessBlock"
    renderPublicAccessBlockXml

putBucketSetting
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> ByteString
  -> ByteString
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
putBucketSetting handle send label query body scope =
  void
    <$> request
      handle
      send
      scope
      label
      Idempotent
      "PUT"
      ""
      [(query, "")]
      body
      [ ("content-type", "application/xml")
      , ("content-md5", Base64.encode (convert (hash body :: Digest MD5)))
      ]

-- | A lost sample response is ambiguous. Observe the exact version
-- inventory before trying again, even though the write has a precondition.
putCanarySample
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> S3CanarySample
  -> IO (Either AwsClientError ())
putCanarySample handle send scope sample =
  void
    <$> request
      handle
      send
      scope
      "s3:PutObject"
      Mutating
      "PUT"
      (samplePath sample)
      []
      (canarySampleBody sample)
      [("if-none-match", "*"), ("content-type", "text/plain")]

observeCanarySampleVersion
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> S3CanarySample
  -> Text
  -> IO (Either AwsClientError Bool)
observeCanarySampleVersion handle send scope sample version =
  fmap (== canarySampleBody sample)
    <$> request
      handle
      send
      scope
      "s3:GetObjectVersion"
      Idempotent
      "GET"
      (samplePath sample)
      [("versionId", encodeUtf8 version)]
      ""
      []

addCanaryDeleteMarker
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
addCanaryDeleteMarker handle send scope =
  void
    <$> request handle send scope "s3:DeleteObject" Mutating "DELETE" (samplePath DeletedSample) [] "" []

-- | A bounded first page can establish absence only when it is complete.
-- Retirement aborts the observed upload IDs and starts from the first page
-- again. Failures and truncated empty pages are unobservable.
observeCanaryMultipartUploads
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError [S3CanaryMultipartUpload])
observeCanaryMultipartUploads handle send scope = do
  result <-
    request
      handle
      send
      scope
      "s3:ListBucketMultipartUploads"
      Idempotent
      "GET"
      ""
      [("uploads", ""), ("encoding-type", "url"), ("max-uploads", "100")]
      ""
      []
  pure (result >>= first AwsResponseParseFailure . parseMultipartInventory scope)

abortCanaryMultipartUpload
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> S3CanaryMultipartUpload
  -> IO (Either AwsClientError ())
abortCanaryMultipartUpload handle send scope (S3CanaryMultipartUpload bucket key upload)
  | bucket /= Canary.canaryBucket scope =
      pure (Left (AwsSigningError "multipart upload belongs to a different S3 canary bucket"))
  | otherwise =
      void
        <$> request
          handle
          send
          scope
          "s3:AbortMultipartUpload"
          Idempotent
          "DELETE"
          ("/" <> encodeUtf8 key)
          [("uploadId", encodeUtf8 upload)]
          ""
          []

parseMultipartInventory
  :: Canary.StorageCanaryScope -> ByteString -> Either String [S3CanaryMultipartUpload]
parseMultipartInventory scope body = do
  document <-
    first (const "S3 returned malformed multipart inventory") $
      XML.parseLBS XML.def (LazyByteString.fromStrict body)
  let root = XML.documentRoot document
      namespace = XML.nameNamespace (XML.elementName root)
      children = elements root
  unless
    ( isNothing (XML.prologueDoctype (XML.documentPrologue document))
        && localName root == "ListMultipartUploadsResult"
        && namespace == Just "http://s3.amazonaws.com/doc/2006-03-01/"
        && all ((== namespace) . XML.nameNamespace . XML.elementName) children
        && all ((`elem` allowedFields) . localName) children
        && all rootLayout (XML.elementNodes root)
    )
    (Left "S3 returned an invalid multipart inventory structure")
  bucket <- requiredField "Bucket" root
  encoding <- requiredField "EncodingType" root
  maximumUploads <- requiredField "MaxUploads" root
  truncated <- requiredField "IsTruncated" root
  unless
    ( bucket == s3BucketNameText (Canary.canaryBucket scope)
        && encoding == "url"
        && maximumUploads == "100"
    )
    (Left "S3 multipart inventory does not match the requested scope")
  mapM_ (requireEmpty root) ["KeyMarker", "UploadIdMarker", "Prefix", "Delimiter"]
  uploads <- traverse parseUpload (filter ((== "Upload") . localName) children)
  unless (length uploads <= 100 && Set.size (Set.fromList uploads) == length uploads) $
    Left "S3 returned an oversized or duplicate multipart inventory"
  case truncated of
    "false" -> mapM_ (requireEmpty root) ["NextKeyMarker", "NextUploadIdMarker"]
    "true" -> unless (not (null uploads)) (Left "S3 returned an empty truncated multipart inventory")
    _ -> Left "S3 multipart inventory has an invalid IsTruncated value"
  pure uploads
 where
  allowedFields =
    [ "Bucket"
    , "KeyMarker"
    , "UploadIdMarker"
    , "NextKeyMarker"
    , "NextUploadIdMarker"
    , "Prefix"
    , "Delimiter"
    , "MaxUploads"
    , "IsTruncated"
    , "EncodingType"
    , "Upload"
    ]
  parseUpload element = do
    key <- requiredField "Key" element >>= decodeS3InventoryKey
    upload <- requiredField "UploadId" element
    unless
      ( validCoordinate key
          && all (`notElem` [".", ".."]) (Text.splitOn "/" key)
          && validCoordinate upload
      )
      (Left "S3 returned an invalid multipart key or upload ID")
    pure (S3CanaryMultipartUpload (Canary.canaryBucket scope) key upload)
  validCoordinate value =
    not (Text.null value)
      && ByteString.length (encodeUtf8 value) <= 1024
      && not (Text.any isControl value)

  elements parent = [child | XML.NodeElement child <- XML.elementNodes parent]
  localName = XML.nameLocalName . XML.elementName
  fields name parent =
    [ element
    | element <- elements parent
    , localName element == name
    , XML.nameNamespace (XML.elementName parent) == XML.nameNamespace (XML.elementName element)
    ]
  requiredField name parent = case fields name parent of
    [element] -> fieldText element
    _ -> Left ("S3 multipart inventory must contain one " <> Text.unpack name)
  requireEmpty parent name = case fields name parent of
    [] -> Right ()
    [element] -> do
      value <- fieldText element
      unless
        (Text.null value)
        (Left ("S3 multipart inventory returned an unexpected " <> Text.unpack name))
    _ -> Left ("S3 multipart inventory repeated " <> Text.unpack name)
  fieldText element = Text.concat <$> traverse plainText (XML.elementNodes element)
  plainText (XML.NodeContent value) = Right value
  plainText _ = Left "S3 multipart inventory contained nested markup"
  rootLayout (XML.NodeContent content) = Text.all isSpace content
  rootLayout (XML.NodeElement _) = True
  rootLayout (XML.NodeComment _) = True
  rootLayout (XML.NodeInstruction _) = False

deleteCanaryBucket
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> IO (Either AwsClientError ())
deleteCanaryBucket handle send scope =
  void <$> request handle send scope "s3:DeleteBucket" Idempotent "DELETE" "" [] "" []

samplePath :: S3CanarySample -> ByteString
samplePath sample = "/" <> encodeUtf8 (canarySampleKey sample)

request
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> Text
  -> Idempotency
  -> ByteString
  -> ByteString
  -> [(ByteString, ByteString)]
  -> ByteString
  -> [(ByteString, ByteString)]
  -> IO (Either AwsClientError ByteString)
request handle send scope label idempotency method path query body headers
  | region /= encodeUtf8 (awsRegionText (Canary.canaryRegion scope)) =
      pure (Left (AwsSigningError "the S3 canary and the credential must use the same region"))
  | otherwise = performAwsRequest send sign label idempotency XmlErrorFormat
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
      (s3BucketPath (s3BucketNameText (Canary.canaryBucket scope)) <> path)
      query
      body
      ( ("x-amz-expected-bucket-owner", encodeUtf8 (awsAccountIdText (Canary.canaryAccount scope)))
          : ("x-amz-content-sha256", hexSha256 body)
          : headers
      )
