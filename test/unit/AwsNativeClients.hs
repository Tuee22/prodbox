{-# LANGUAGE OverloadedStrings #-}

-- | Sprint 1.62 deliverable 3: fake-protocol tests for the native AWS service
-- clients. No cluster, no AWS, no @aws@ CLI — every client is driven over a
-- canned 'NativeAwsSender', and the pure cores are checked against exact strings.
-- The headline proof is that @iam:CreateAccessKey@ can never falsely read as
-- "created": a lost ACK or an unparsable one-time secret both become an ambiguous
-- outcome. The final case source-scans the native modules to prove they
-- carry no env/profile/temp-file/subprocess credential seam.
module AwsNativeClients
  ( awsNativeClientsSuite
  )
where

import Control.Concurrent.Async (AsyncCancelled, cancel, waitCatch, withAsync)
import Control.Exception (bracket, fromException)
import Control.Monad (forM, forM_, void)
import Data.ByteString (ByteString)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Data.Either (isLeft)
import Data.IORef (modifyIORef', newIORef, readIORef, writeIORef)
import Data.List (isInfixOf, isSuffixOf)
import Data.Maybe (isJust)
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Network.Socket qualified as Socket
import Network.Socket.ByteString qualified as Socket
import Prodbox.Aws.CredentialHandle
  ( BaseCredentialHandle
  , CredentialHandle
  , SecretString (SecretString)
  , credentialHandleAccessKeyId
  , credentialHandleSecurityToken
  , mkBaseCredentialHandle
  , mkSessionCredentialHandle
  , toSigV4Credentials
  )
import Prodbox.Aws.Native.Iam
  ( AccessKeyMetadata (..)
  , AccessKeyStatus (..)
  , CreateAccessKeyResult (..)
  , CreateUserResult (..)
  , IamClient (..)
  , IamRoleObservation (..)
  , IamRolePolicyObservation (..)
  , IamTag (..)
  , IamUserObservation (..)
  , IamUserPolicyObservation (..)
  , PolicyDecision (..)
  , encodeCreateAccessKeyForm
  , encodeCreateRoleForm
  , encodeDeleteAccessKeyForm
  , encodeListAccessKeysForm
  , encodePutRolePolicyForm
  , encodeSimulatePrincipalPolicyForm
  , encodeTagUserForm
  , encodeUpdateRoleMaxSessionDurationForm
  , newIamClient
  , parseGetRolePolicyResponse
  , parseGetRoleResponse
  , parseGetUserPolicyResponse
  , parseListAccessKeysResponse
  , parseListRoleTagsResponse
  , parseListUserTagsResponse
  , parseSimulatePrincipalPolicyResponse
  , probeListUsersPermission
  , simulatePrincipalPolicyPausing
  )
import Prodbox.Aws.Native.Route53
  ( ChangeAction (..)
  , ChangeId (..)
  , ChangeStatus (..)
  , RecordType (..)
  , ResourceRecordSet (..)
  , Route53Client (..)
  , ScannedRecordSetPage (..)
  , changeRecordSetsPath
  , listRecordSetsQuery
  , maximumScannedRecordSetPages
  , newRoute53Client
  , parseChangeInfoResponse
  , parseGetChangeResponse
  , parseListResourceRecordSetsResponse
  , parseScannedResourceRecordSetsResponse
  , probeListHostedZonesPermission
  , renderChangeBatchXml
  )
import Prodbox.Aws.Native.S3
  ( S3BucketObservation (..)
  , S3CanaryOwnership (..)
  , S3Client (..)
  , createStorageCanaryBucket
  , expectedLongLivedBucketHardening
  , newS3Client
  , observeStorageCanaryOwnership
  , parseBucketEncryption
  , parseBucketLifecycle
  , parseBucketTagging
  , parseBucketVersioning
  , parsePublicAccessBlock
  , renderBucketEncryptionXml
  , renderBucketLifecycleXml
  , renderBucketTaggingXml
  , renderBucketVersioningXml
  , renderCreateBucketXml
  , renderPublicAccessBlockXml
  )
import Prodbox.Aws.Native.S3Canary (S3CanaryInventory (..), observeCanaryInventory)
import Prodbox.Aws.Native.S3Versions
  ( S3ObjectVersion (..)
  , S3ObjectVersionKind (..)
  , S3PrefixCleanup (..)
  , S3VersionInventory (..)
  , S3VersionedPrefix
  , S3VersionedPrefixState (..)
  , mkS3VersionedPrefix
  , observeS3VersionedPrefix
  , observeStorageCanaryVersions
  , observeStorageCanaryVersionsWithForeignOwner
  , removeS3VersionedPrefixBatch
  )
import Prodbox.Aws.Native.ServiceQuotas
  ( QuotaIncreaseRequest (..)
  , RequestStatus (..)
  , RequestedQuotaChange (..)
  , ServiceQuotaValue (..)
  , ServiceQuotasClient (..)
  , getServiceQuotaWithDefault
  , newServiceQuotasClient
  , quotaTarget
  , renderQuotaIncreaseBody
  )
import Prodbox.Aws.Native.Sts
  ( AssumeRoleCredentials (..)
  , AssumeRoleRequest (..)
  , CallerIdentity (..)
  , StsClient (..)
  , assumedRoleSessionCredentials
  , assumedRoleSessionExpiresAtMicros
  , assumedRoleSessionHandle
  , encodeGetCallerIdentityForm
  , getCallerIdentityForSession
  , newStsClient
  , parseAssumeRoleResponse
  , parseGetCallerIdentityResponse
  )
import Prodbox.Aws.Native.Wire
  ( AmbiguityCause (..)
  , AwsClientError (..)
  , AwsEndpoint (AwsEndpoint)
  , AwsErrorFormat (XmlErrorFormat)
  , AwsScope (AwsScope)
  , AwsServiceFault (..)
  , AwsTimestamp (AwsTimestamp)
  , DispatchPhase (..)
  , HttpOutcome (HttpOutcome)
  , Idempotency (..)
  , NativeAwsResponseByteLimit
  , NativeAwsSender
  , SignedHttpRequest (SignedHttpRequest, shrBody, shrHeaders, shrMethod, shrUrl)
  , TransportFailure (TransportFailure)
  , buildSignedRequest
  , classifyOutcome
  , defaultNativeAwsResponseByteLimit
  , formContentType
  , httpSend
  , mkNativeAwsResponseByteLimit
  , nativeAwsResponseByteLimitBytes
  , readBoundedNativeAwsHttpOutcome
  , renderFormBody
  )
import Prodbox.Aws.Native.Xml (extractAll, xmlEscape, xmlUnescape)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.DeploymentScope (DeploymentEnvironment (Test), deploymentScope)
import Prodbox.ControlPlane.ProviderNarrowSession (ProviderEffectObservation (..))
import Prodbox.ControlPlane.StorageCanaryProvider
  ( StorageCanaryGoal (StorageCanaryAbsent)
  , applyStorageCanaryGoal
  , observeStorageCanaryGoal
  )
import Prodbox.Lifecycle.DnsRecord (mkAwsAccountId)
import Prodbox.Lifecycle.OwnedResourceTags (longLivedPulumiStateBucketTags)
import Prodbox.Lifecycle.StorageCanary qualified as Canary
import Prodbox.Settings (Credentials (..))
import Prodbox.Settings.Coordinate (mkAwsRegion, mkS3BucketName, s3BucketNameText)
import Prodbox.Test.Phase05Runner (foreignCanaryInventoryDenied, retryUnansweredCanaryRead)
import System.Directory (getCurrentDirectory)
import System.FilePath ((</>))
import System.Timeout (timeout)
import TestSupport

-- Fake senders ---------------------------------------------------------------

respond :: Int -> ByteString -> NativeAwsSender
respond status body _ = pure (Right (HttpOutcome status [] body))

dropAfterSend :: NativeAwsSender
dropAfterSend _ = pure (Left (TransportFailure "reset after write" PossiblySent))

refuseConnect :: NativeAwsSender
refuseConnect _ = pure (Left (TransportFailure "connection refused" DefinitelyNotSent))

backupVersionPrefix :: S3VersionedPrefix
backupVersionPrefix =
  requireFixture
    ( mkS3VersionedPrefix
        (requireFixture (mkAwsAccountId "123456789012"))
        (requireFixture (mkS3BucketName "prodbox-shared-backup"))
        "authority-backup-store/run-owned"
    )

storageCanaryFixture :: Canary.StorageCanaryScope
storageCanaryFixture =
  requireFixture
    ( Canary.storageCanaryScope
        (requireFixture (deploymentScope "/repository" Test "run-owned" 16443))
        "01234567890123456789012345678901"
        (requireFixture (mkAwsAccountId "123456789012"))
        (requireFixture (mkAwsRegion (fixtureAwsRegion FixtureUsEast1)))
    )

requireFixture :: (Show err) => Either err value -> value
requireFixture = either (error . show) id

versionInventory :: ByteString -> ByteString -> ByteString
versionInventory entries truncated =
  "<ListVersionsResult xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\">"
    <> "<Name>prodbox-shared-backup</Name><Prefix>authority-backup-store%2Frun-owned%2F</Prefix>"
    <> "<EncodingType>url</EncodingType><MaxKeys>100</MaxKeys><KeyMarker/><VersionIdMarker/>"
    <> "<IsTruncated>"
    <> truncated
    <> "</IsTruncated>"
    <> entries
    <> "</ListVersionsResult>"

versionEntry :: ByteString -> ByteString -> ByteString -> ByteString
versionEntry element key version =
  "<"
    <> element
    <> "><Key>"
    <> key
    <> "</Key><VersionId>"
    <> version
    <> "</VersionId></"
    <> element
    <> ">"

storageCanaryBucketText :: ByteString
storageCanaryBucketText = encodeUtf8 (s3BucketNameText (Canary.canaryBucket storageCanaryFixture))

storageCanaryVersionInventory :: ByteString -> ByteString
storageCanaryVersionInventory entries =
  storageCanaryVersionPage entries "false"

storageCanaryVersionPage :: ByteString -> ByteString -> ByteString
storageCanaryVersionPage entries truncated =
  "<ListVersionsResult xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Name>"
    <> storageCanaryBucketText
    <> "</Name><Prefix/><EncodingType>url</EncodingType><MaxKeys>100</MaxKeys><IsTruncated>"
    <> truncated
    <> "</IsTruncated>"
    <> entries
    <> "</ListVersionsResult>"

storageCanaryEmptyMultipartInventory :: ByteString
storageCanaryEmptyMultipartInventory =
  "<ListMultipartUploadsResult xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><Bucket>"
    <> storageCanaryBucketText
    <> "</Bucket><EncodingType>url</EncodingType><MaxUploads>100</MaxUploads><IsTruncated>false</IsTruncated>"
    <> "</ListMultipartUploadsResult>"

storageCanaryTags :: ByteString
storageCanaryTags = renderBucketTaggingXml (Canary.canaryOwnershipTags storageCanaryFixture)

-- Sample handles -------------------------------------------------------------

baseHandle :: BaseCredentialHandle
baseHandle =
  either
    (error . show)
    id
    (mkBaseCredentialHandle "AKIABASE" "baseSecret" Nothing (fixtureAwsRegion FixtureUsEast1))

fixedTs :: AwsTimestamp
fixedTs = AwsTimestamp "20260718T000000Z" "20260718"

-- Predicates -----------------------------------------------------------------

isAmbiguousDispatch :: Either AwsClientError a -> Bool
isAmbiguousDispatch (Left (AwsAmbiguousOutcome (AmbiguousDispatchFailure op _))) = op == "iam:CreateAccessKey"
isAmbiguousDispatch _ = False

isAmbiguousLost :: Either AwsClientError a -> Bool
isAmbiguousLost (Left (AwsAmbiguousOutcome (AmbiguousLostResult _ _))) = True
isAmbiguousLost _ = False

isTransportError :: Either AwsClientError a -> Bool
isTransportError (Left (AwsTransportError _)) = True
isTransportError _ = False

isParseFailure :: Either AwsClientError a -> Bool
isParseFailure (Left (AwsResponseParseFailure _)) = True
isParseFailure _ = False

-- Golden response bodies -----------------------------------------------------

createAccessKeyFullBody :: ByteString
createAccessKeyFullBody =
  "<CreateAccessKeyResponse><CreateAccessKeyResult><AccessKey>"
    <> "<UserName>prodbox</UserName><AccessKeyId>AKIAFAKE</AccessKeyId>"
    <> "<Status>Active</Status><SecretAccessKey>fakeSecret</SecretAccessKey>"
    <> "</AccessKey></CreateAccessKeyResult></CreateAccessKeyResponse>"

createAccessKeyNoSecretBody :: ByteString
createAccessKeyNoSecretBody =
  "<CreateAccessKeyResponse><CreateAccessKeyResult><AccessKey>"
    <> "<UserName>prodbox</UserName><AccessKeyId>AKIAFAKE</AccessKeyId>"
    <> "</AccessKey></CreateAccessKeyResult></CreateAccessKeyResponse>"

createUserFullBody :: ByteString
createUserFullBody =
  "<CreateUserResponse><CreateUserResult><User>"
    <> "<UserName>prodbox</UserName><UserId>AIDFAKE</UserId>"
    <> "<Arn>arn:aws:iam::123456789012:user/prodbox</Arn>"
    <> "</User></CreateUserResult></CreateUserResponse>"

getUserFullBody :: ByteString
getUserFullBody =
  "<GetUserResponse><GetUserResult><User>"
    <> "<UserName>prodbox</UserName><UserId>AIDFAKE</UserId>"
    <> "<Arn>arn:aws:iam::123456789012:user/prodbox</Arn>"
    <> "</User></GetUserResult></GetUserResponse>"

getRoleFullBody :: ByteString
getRoleFullBody =
  "<GetRoleResponse><GetRoleResult><Role>"
    <> "<RoleName>prodbox-lifecycle-provider</RoleName>"
    <> "<Arn>arn:aws:iam::123456789012:role/prodbox-lifecycle-provider</Arn>"
    <> "<AssumeRolePolicyDocument>%7B%22Version%22%3A%222012-10-17%22%7D</AssumeRolePolicyDocument>"
    <> "<MaxSessionDuration>3600</MaxSessionDuration>"
    <> "</Role></GetRoleResult></GetRoleResponse>"

getRolePolicyBody :: ByteString
getRolePolicyBody =
  "<GetRolePolicyResponse><GetRolePolicyResult>"
    <> "<RoleName>prodbox-lifecycle-provider</RoleName><PolicyName>runtime</PolicyName>"
    <> "<PolicyDocument>%7B%22Version%22%3A%222012-10-17%22%7D</PolicyDocument>"
    <> "</GetRolePolicyResult></GetRolePolicyResponse>"

listAccessKeysBody :: ByteString
listAccessKeysBody =
  "<ListAccessKeysResponse><ListAccessKeysResult>"
    <> "<AccessKeyMetadata>"
    <> "<member><UserName>prodbox</UserName><AccessKeyId>AKIAONE</AccessKeyId><Status>Active</Status></member>"
    <> "<member><UserName>prodbox</UserName><AccessKeyId>AKIATWO</AccessKeyId><Status>Inactive</Status></member>"
    <> "</AccessKeyMetadata><IsTruncated>false</IsTruncated>"
    <> "</ListAccessKeysResult></ListAccessKeysResponse>"

noSuchEntityBody :: ByteString
noSuchEntityBody =
  "<ErrorResponse><Error><Type>Sender</Type><Code>NoSuchEntity</Code>"
    <> "<Message>missing</Message></Error><RequestId>request-1</RequestId></ErrorResponse>"

assumeRoleBody :: ByteString
assumeRoleBody =
  "<AssumeRoleResponse><AssumeRoleResult><Credentials>"
    <> "<AccessKeyId>ASIAFAKE</AccessKeyId><SecretAccessKey>tmpSecret</SecretAccessKey>"
    <> "<SessionToken>tmpToken</SessionToken><Expiration>2026-07-18T00:00:00Z</Expiration>"
    <> "</Credentials></AssumeRoleResult></AssumeRoleResponse>"

callerIdentityBody :: ByteString
callerIdentityBody =
  "<GetCallerIdentityResponse><GetCallerIdentityResult>"
    <> "<Arn>arn:aws:iam::123456789012:user/prodbox</Arn>"
    <> "<UserId>AIDFAKE</UserId><Account>123456789012</Account>"
    <> "</GetCallerIdentityResult></GetCallerIdentityResponse>"

-- Route 53 expected request bodies ------------------------------------------

singleAExpected :: ByteString
singleAExpected =
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
    <> "<ChangeResourceRecordSetsRequest xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ChangeBatch><Changes><Change><Action>UPSERT</Action><ResourceRecordSet>"
    <> "<Name>demo.example.test.</Name><Type>A</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>192.0.2.1</Value></ResourceRecord></ResourceRecords>"
    <> "</ResourceRecordSet></Change></Changes></ChangeBatch></ChangeResourceRecordSetsRequest>"

multiAExpected :: ByteString
multiAExpected =
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
    <> "<ChangeResourceRecordSetsRequest xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ChangeBatch><Changes><Change><Action>UPSERT</Action><ResourceRecordSet>"
    <> "<Name>demo.example.test.</Name><Type>A</Type><TTL>60</TTL><ResourceRecords>"
    <> "<ResourceRecord><Value>192.0.2.1</Value></ResourceRecord>"
    <> "<ResourceRecord><Value>192.0.2.2</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></Change></Changes></ChangeBatch>"
    <> "</ChangeResourceRecordSetsRequest>"

txtExpected :: ByteString
txtExpected =
  "<?xml version=\"1.0\" encoding=\"UTF-8\"?>"
    <> "<ChangeResourceRecordSetsRequest xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ChangeBatch><Changes><Change><Action>UPSERT</Action><ResourceRecordSet>"
    <> "<Name>demo.example.test.</Name><Type>TXT</Type><TTL>300</TTL><ResourceRecords>"
    <> "<ResourceRecord><Value>&quot;v=spf1 -all&quot;</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></Change></Changes></ChangeBatch>"
    <> "</ChangeResourceRecordSetsRequest>"

listExactAResponse :: ByteString
listExactAResponse =
  "<ListResourceRecordSetsResponse xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>Demo.Example.TEST.</Name><Type>A</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>192.0.2.1</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>false</IsTruncated><MaxItems>1</MaxItems>"
    <> "</ListResourceRecordSetsResponse>"

scanFirstPage :: ByteString
scanFirstPage =
  "<ListResourceRecordSetsResponse xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>_acme-challenge.a.example.test.</Name><Type>TXT</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>token-a</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>true</IsTruncated>"
    <> "<NextRecordName>_acme-challenge.b.example.test.</NextRecordName>"
    <> "<NextRecordType>TXT</NextRecordType>"
    <> "</ListResourceRecordSetsResponse>"

scanLastPage :: ByteString
scanLastPage =
  "<ListResourceRecordSetsResponse><ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>_acme-challenge.b.example.test.</Name><Type>TXT</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>token-b</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>false</IsTruncated></ListResourceRecordSetsResponse>"

scanTruncatedNoCursor :: ByteString
scanTruncatedNoCursor =
  "<ListResourceRecordSetsResponse><ResourceRecordSets/>"
    <> "<IsTruncated>true</IsTruncated></ListResourceRecordSetsResponse>"

scanLeavesPrefix :: ByteString
scanLeavesPrefix =
  "<ListResourceRecordSetsResponse><ResourceRecordSets>"
    <> "<ResourceRecordSet>"
    <> "<Name>_acme-challenge.a.example.test.</Name><Type>TXT</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>token-a</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet>"
    <> "<ResourceRecordSet>"
    <> "<Name>other.example.test.</Name><Type>TXT</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>unrelated</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet>"
    <> "</ResourceRecordSets>"
    <> "<IsTruncated>true</IsTruncated>"
    <> "<NextRecordName>zzz.example.test.</NextRecordName>"
    <> "<NextRecordType>TXT</NextRecordType>"
    <> "</ListResourceRecordSetsResponse>"

-- | The verification token Route 53 hands back for the SES identity, as the
-- service wraps it: quotation marks arrive as the entity.
sesTokenValue :: ByteString
sesTokenValue = "KHdxb7q9I+PIBxsQts2EiN1yUjbppRQI6s1k2+uVaaI="

listExactTxtResponse :: ByteString
listExactTxtResponse =
  "<ListResourceRecordSetsResponse xmlns=\"https://route53.amazonaws.com/doc/2013-04-01/\">"
    <> "<ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>_amazonses.demo.example.test.</Name><Type>TXT</Type><TTL>300</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>&quot;"
    <> sesTokenValue
    <> "&quot;</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>false</IsTruncated><MaxItems>1</MaxItems>"
    <> "</ListResourceRecordSetsResponse>"

scanTxtPage :: ByteString
scanTxtPage =
  "<ListResourceRecordSetsResponse><ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>_amazonses.demo.example.test.</Name><Type>TXT</Type><TTL>300</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>&quot;"
    <> sesTokenValue
    <> "&quot;</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>false</IsTruncated></ListResourceRecordSetsResponse>"

scanTxtMarkup :: ByteString
scanTxtMarkup =
  "<ListResourceRecordSetsResponse><ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>a.demo.example.test.</Name><Type>TXT</Type><TTL>60</TTL>"
    <> "<ResourceRecords><ResourceRecord><Value>&quot;a &amp; b &lt;/Value&gt;&quot;</Value></ResourceRecord>"
    <> "</ResourceRecords></ResourceRecordSet></ResourceRecordSets>"
    <> "<IsTruncated>false</IsTruncated></ListResourceRecordSetsResponse>"

listSubsequentResponse :: ByteString
listSubsequentResponse =
  "<ListResourceRecordSetsResponse><ResourceRecordSets><ResourceRecordSet>"
    <> "<Name>next.example.test.</Name><Type>A</Type><AliasTarget>"
    <> "<HostedZoneId>ZALIAS</HostedZoneId><DNSName>target.example.com.</DNSName>"
    <> "</AliasTarget></ResourceRecordSet></ResourceRecordSets>"
    <> "</ListResourceRecordSetsResponse>"

-- No-seams source scan -------------------------------------------------------

nativeModulePaths :: [FilePath]
nativeModulePaths =
  [ "src/Prodbox/Aws/CredentialHandle.hs"
  , "src/Prodbox/Aws/Native/Xml.hs"
  , "src/Prodbox/Aws/Native/Wire.hs"
  , "src/Prodbox/Aws/Native/Sts.hs"
  , "src/Prodbox/Aws/Native/Iam.hs"
  , "src/Prodbox/Aws/Native/Route53.hs"
  , "src/Prodbox/Aws/Native/S3.hs"
  , "src/Prodbox/Aws/Native/S3Versions.hs"
  , "src/Prodbox/Aws/Native/ServiceQuotas.hs"
  ]

bannedSeams :: [String]
bannedSeams =
  [ "getEnv"
  , "lookupEnv"
  , "getEnvironment"
  , "setEnv"
  , "System.Environment"
  , "System.Process"
  , "typed-process"
  , "readFile"
  , "writeFile"
  , "System.Directory"
  , "withSystemTempDirectory"
  , "AWS_ACCESS_KEY_ID"
  , "AWS_SECRET_ACCESS_KEY"
  , "AWS_SESSION_TOKEN"
  , "AWS_PROFILE"
  , ".aws/credentials"
  , "unsafePerformIO"
  , "Prodbox.AwsEnvironment"
  , "Prodbox.Aws.AdminCredentials"
  ]

awsNativeClientsSuite :: SuiteBuilder ()
awsNativeClientsSuite =
  describe "Sprint 1.62 native AWS clients" $ do
    describe "bounded native AWS response transport" $ do
      it "rejects zero and negative response-byte limits" $ do
        mkNativeAwsResponseByteLimit 0
          `shouldBe` Left "native AWS response-byte limit must be positive"
        mkNativeAwsResponseByteLimit (-1)
          `shouldBe` Left "native AWS response-byte limit must be positive"
        mkNativeAwsResponseByteLimit maxBound
          `shouldBe` Left "native AWS response-byte limit is too large"
      it "accepts an empty fragmented response body" $ do
        (readChunk, _) <- fragmentedBodyReader []
        result <- readBoundedNativeAwsHttpOutcome (responseLimit 5) 204 [] readChunk
        result `shouldBe` Right (HttpOutcome 204 [] "")
      it "accepts exactly the limit across arbitrary response fragments" $ do
        (readChunk, remainingFragments) <- fragmentedBodyReader ["ab", "c", "de"]
        result <- readBoundedNativeAwsHttpOutcome (responseLimit 5) 200 [] readChunk
        result `shouldBe` Right (HttpOutcome 200 [] "abcde")
        remainingFragments `shouldReturn` []
      it "rejects max+1 across fragments without returning a partial body or draining the stream" $ do
        (readChunk, remainingFragments) <- fragmentedBodyReader ["ab", "cde", "f", "unread"]
        result <- readBoundedNativeAwsHttpOutcome (responseLimit 5) 200 [] readChunk
        result
          `shouldBe` Left
            (TransportFailure "native AWS HTTP response exceeds the 5-byte bound" PossiblySent)
        remainingFragments `shouldReturn` ["unread"]
      it "classifies a fake transport overflow conservatively after a mutating dispatch" $ do
        (readChunk, _) <- fragmentedBodyReader ["123", "456"]
        outcome <- readBoundedNativeAwsHttpOutcome (responseLimit 5) 200 [] readChunk
        classifyOutcome "iam:CreateAccessKey" Mutating XmlErrorFormat outcome
          `shouldBe` Left
            ( AwsAmbiguousOutcome
                ( AmbiguousDispatchFailure
                    "iam:CreateAccessKey"
                    "native AWS HTTP response exceeds the 5-byte bound"
                )
            )
      it "ships a fixed positive one-MiB default limit" $
        nativeAwsResponseByteLimitBytes defaultNativeAwsResponseByteLimit
          `shouldBe` (1024 * 1024)
      it "propagates cancellation while awaiting an HTTP response" $
        bracket (Socket.socket Socket.AF_INET Socket.Stream Socket.defaultProtocol) Socket.close $ \listener -> do
          Socket.bind listener (Socket.SockAddrInet 0 (Socket.tupleToHostAddress (127, 0, 0, 1)))
          Socket.listen listener 1
          port <- Socket.socketPort listener
          let request =
                SignedHttpRequest
                  { shrMethod = "GET"
                  , shrUrl = "http://127.0.0.1:" <> show port <> "/"
                  , shrHeaders = []
                  , shrBody = ""
                  }
          withAsync (httpSend request) $ \pending -> do
            dispatched <- timeout 3000000 $ bracket (fst <$> Socket.accept listener) Socket.close $ \connection -> do
              received <- Socket.recv connection 1024
              BS.null received `shouldBe` False
              cancel pending
              waitCatch pending
            let wasCancelled (Just (Left exception)) =
                  isJust (fromException exception :: Maybe AsyncCancelled)
                wasCancelled _ = False
            dispatched `shouldSatisfy` wasCancelled

    describe "classifyOutcome ambiguity gate (pure truth table)" $ do
      it "idempotent + not-sent transport failure is a plain transport error" $
        classifyOutcome "op" Idempotent XmlErrorFormat (Left (TransportFailure "d" DefinitelyNotSent))
          `shouldBe` Left (AwsTransportError "d")
      it "idempotent + possibly-sent transport failure is still a plain transport error" $
        classifyOutcome "op" Idempotent XmlErrorFormat (Left (TransportFailure "d" PossiblySent))
          `shouldBe` Left (AwsTransportError "d")
      it "mutating + not-sent transport failure is a plain transport error" $
        classifyOutcome "op" Mutating XmlErrorFormat (Left (TransportFailure "d" DefinitelyNotSent))
          `shouldBe` Left (AwsTransportError "d")
      it "mutating + possibly-sent transport failure is AMBIGUOUS" $
        classifyOutcome "op" Mutating XmlErrorFormat (Left (TransportFailure "d" PossiblySent))
          `shouldBe` Left (AwsAmbiguousOutcome (AmbiguousDispatchFailure "op" "d"))
      it "a 2xx yields the body" $
        classifyOutcome "op" Idempotent XmlErrorFormat (Right (HttpOutcome 200 [] "body"))
          `shouldBe` Right "body"
      it "a non-2xx yields a parsed service fault" $
        classifyOutcome
          "op"
          Idempotent
          XmlErrorFormat
          (Right (HttpOutcome 400 [] "<Error><Code>X</Code><Message>m</Message></Error>"))
          `shouldBe` Left (AwsServiceError (AwsServiceFault 400 "X" "m" Nothing))

    describe "IAM CreateAccessKey response-loss is ambiguous, never false-created" $ do
      it "a lost ACK on the mutating op is an ambiguous dispatch outcome" $ do
        let iam = newIamClient baseHandle dropAfterSend
        result <- createAccessKey iam "prodbox"
        result `shouldSatisfy` isAmbiguousDispatch
      it "a 2xx whose one-time secret is unparsable is an ambiguous lost result" $ do
        let iam = newIamClient baseHandle (respond 200 createAccessKeyNoSecretBody)
        result <- createAccessKey iam "prodbox"
        result `shouldSatisfy` isAmbiguousLost
      it "a full 2xx yields the created key (secret carried, redacted on show)" $ do
        let iam = newIamClient baseHandle (respond 200 createAccessKeyFullBody)
        result <- createAccessKey iam "prodbox"
        result `shouldBe` Right (CreateAccessKeyResult "AKIAFAKE" (SecretString "fakeSecret") "prodbox")
      it "the request was actually delivered on a lost ACK (not a pre-send refusal)" $ do
        ref <- newIORef (0 :: Int)
        let capturing req = do
              writeIORef ref 1
              _ <- pure req
              pure (Left (TransportFailure "reset" PossiblySent))
            iam = newIamClient baseHandle capturing
        _ <- createAccessKey iam "prodbox"
        delivered <- readIORef ref
        delivered `shouldBe` 1
      it "the idempotent CreateUser escalates a truncated 2xx only to a plain parse failure" $ do
        let iam = newIamClient baseHandle (respond 200 "<CreateUserResponse></CreateUserResponse>")
        result <- createUser iam "prodbox"
        result `shouldSatisfy` isParseFailure
      it "a pre-connection refusal on CreateAccessKey is a plain transport error (never ambiguous)" $ do
        let iam = newIamClient baseHandle refuseConnect
        result <- createAccessKey iam "prodbox"
        result `shouldSatisfy` isTransportError
      it "a full CreateUser 2xx parses" $ do
        let iam = newIamClient baseHandle (respond 200 createUserFullBody)
        result <- createUser iam "prodbox"
        result
          `shouldBe` Right
            (CreateUserResult "prodbox" "arn:aws:iam::123456789012:user/prodbox" "AIDFAKE")

    describe "IAM bounded inventory and exact absence read-back" $ do
      it "parses both active and inactive access-key metadata without secret material" $
        parseListAccessKeysResponse listAccessKeysBody
          `shouldBe` Right
            [ AccessKeyMetadata "AKIAONE" AccessKeyActive
            , AccessKeyMetadata "AKIATWO" AccessKeyInactive
            ]
      it "refuses a truncated finite inventory" $
        parseListAccessKeysResponse
          "<ListAccessKeysResponse><ListAccessKeysResult><AccessKeyMetadata></AccessKeyMetadata><IsTruncated>true</IsTruncated></ListAccessKeysResult></ListAccessKeysResponse>"
          `shouldBe` Left "ListAccessKeys: bounded inventory was truncated"
      it "observes a present user through GetUser" $ do
        let iam = newIamClient baseHandle (respond 200 getUserFullBody)
        observeUser iam "prodbox"
          `shouldReturn` Right
            ( IamUserPresent
                (CreateUserResult "prodbox" "arn:aws:iam::123456789012:user/prodbox" "AIDFAKE")
            )
      it "maps NoSuchEntity to positive user absence and idempotent key deletion" $ do
        let iam = newIamClient baseHandle (respond 404 noSuchEntityBody)
        observeUser iam "prodbox" `shouldReturn` Right IamUserAbsent
        deleteAccessKey iam "prodbox" "AKIAMISSING" `shouldReturn` Right ()
      it "dispatches bounded ListAccessKeys and exact DeleteAccessKey forms" $ do
        encodeListAccessKeysForm "prodbox"
          `shouldBe` [ ("Action", "ListAccessKeys")
                     , ("Version", "2010-05-08")
                     , ("UserName", "prodbox")
                     , ("MaxItems", "3")
                     ]
        encodeDeleteAccessKeyForm "prodbox" "AKIAONE"
          `shouldBe` [ ("Action", "DeleteAccessKey")
                     , ("Version", "2010-05-08")
                     , ("UserName", "prodbox")
                     , ("AccessKeyId", "AKIAONE")
                     ]
      it "decodes and observes the exact URL-encoded inline policy document" $ do
        let body =
              "<GetUserPolicyResponse><GetUserPolicyResult><UserName>prodbox</UserName>"
                <> "<PolicyName>prodbox</PolicyName>"
                <> "<PolicyDocument>%7B%22Version%22%3A%222012-10-17%22%7D</PolicyDocument>"
                <> "</GetUserPolicyResult></GetUserPolicyResponse>"
            iam = newIamClient baseHandle (respond 200 body)
        parseGetUserPolicyResponse body
          `shouldBe` Right "{\"Version\":\"2012-10-17\"}"
        observeUserInlinePolicy iam "prodbox" "prodbox"
          `shouldReturn` Right
            (IamUserPolicyPresent "{\"Version\":\"2012-10-17\"}")
      it "encodes and reads back the bounded ownership-tag inventory" $ do
        encodeTagUserForm
          "prodbox"
          [IamTag "prodbox.io/managed-by" "prodbox", IamTag "prodbox.io/class" "gateway-dns"]
          `shouldBe` [ ("Action", "TagUser")
                     , ("Version", "2010-05-08")
                     , ("UserName", "prodbox")
                     , ("Tags.member.1.Key", "prodbox.io/managed-by")
                     , ("Tags.member.1.Value", "prodbox")
                     , ("Tags.member.2.Key", "prodbox.io/class")
                     , ("Tags.member.2.Value", "gateway-dns")
                     ]
        parseListUserTagsResponse
          "<ListUserTagsResponse><ListUserTagsResult><Tags><member><Key>prodbox.io/class</Key><Value>gateway-dns</Value></member></Tags><IsTruncated>false</IsTruncated></ListUserTagsResult></ListUserTagsResponse>"
          `shouldBe` Right [IamTag "prodbox.io/class" "gateway-dns"]
      it "accepts IAM's value-first ownership tag response without weakening member validation" $ do
        let response members =
              "<ListUserTagsResult><Tags>"
                <> members
                <> "</Tags><IsTruncated>false</IsTruncated></ListUserTagsResult>"
            owner = "<member><Value>prodbox</Value><Key>prodbox.io/managed-by</Key></member>"
        parseListUserTagsResponse (response owner)
          `shouldBe` Right [IamTag "prodbox.io/managed-by" "prodbox"]
        parseListUserTagsResponse (response (owner <> owner)) `shouldSatisfy` isLeft
        parseListUserTagsResponse (response "<member><Value>prodbox</Value><Key /></member>")
          `shouldSatisfy` isLeft
      it "requires an explicit complete IAM inline-policy list, including the self-closing empty form" $ do
        let response collection truncated =
              "<ListUserPoliciesResult>"
                <> collection
                <> "<IsTruncated>"
                <> truncated
                <> "</IsTruncated></ListUserPoliciesResult>"
            inventory collection truncated =
              listUserInlinePolicies
                (newIamClient baseHandle (respond 200 (response collection truncated)))
                "prodbox"
        inventory "<PolicyNames/>" "false" `shouldReturn` Right []
        inventory "<PolicyNames><member>backup-policy</member></PolicyNames>" "false"
          `shouldReturn` Right ["backup-policy"]
        inventory "<PolicyNames/>" "true" >>= (`shouldSatisfy` isLeft)
        inventory "" "false" >>= (`shouldSatisfy` isLeft)
        inventory "<PolicyNames/><PolicyNames><member>backup-policy</member></PolicyNames>" "false"
          >>= (`shouldSatisfy` isLeft)
        inventory "<PolicyNames><member></PolicyNames>" "false" >>= (`shouldSatisfy` isLeft)
      it "Phase 4 reads exact role ownership tags and rejects incomplete or duplicate inventory" $ do
        let response members truncated =
              "<ListRoleTagsResult><Tags>"
                <> members
                <> "</Tags><IsTruncated>"
                <> truncated
                <> "</IsTruncated></ListRoleTagsResult>"
            owner = "<member><Key>prodbox.io/authority-scope</Key><Value>scope</Value></member>"
            extra = "<member><Key>extra</Key><Value /></member>"
        parseListRoleTagsResponse (response (owner <> extra) "false")
          `shouldBe` Right [IamTag "prodbox.io/authority-scope" "scope", IamTag "extra" ""]
        parseListRoleTagsResponse (response owner "true") `shouldSatisfy` isLeft
        parseListRoleTagsResponse (response (owner <> "<member>") "false") `shouldSatisfy` isLeft
        parseListRoleTagsResponse (response (owner <> owner) "false") `shouldSatisfy` isLeft
      it "encodes and reads back the exact Lifecycle-provider role policies" $ do
        encodeCreateRoleForm "prodbox-lifecycle-provider" "{\"trust\":true}" 3600
          `shouldBe` [ ("Action", "CreateRole")
                     , ("Version", "2010-05-08")
                     , ("RoleName", "prodbox-lifecycle-provider")
                     , ("AssumeRolePolicyDocument", "{\"trust\":true}")
                     , ("MaxSessionDuration", "3600")
                     ]
        encodeUpdateRoleMaxSessionDurationForm "prodbox-lifecycle-provider" 3600
          `shouldBe` [ ("Action", "UpdateRole")
                     , ("Version", "2010-05-08")
                     , ("RoleName", "prodbox-lifecycle-provider")
                     , ("MaxSessionDuration", "3600")
                     ]
        encodePutRolePolicyForm
          "prodbox-lifecycle-provider"
          "runtime"
          "{\"Version\":\"2012-10-17\"}"
          `shouldBe` [ ("Action", "PutRolePolicy")
                     , ("Version", "2010-05-08")
                     , ("RoleName", "prodbox-lifecycle-provider")
                     , ("PolicyName", "runtime")
                     , ("PolicyDocument", "{\"Version\":\"2012-10-17\"}")
                     ]
        parseGetRoleResponse getRoleFullBody
          `shouldBe` Right
            IamRolePresent
              { iamRoleName = "prodbox-lifecycle-provider"
              , iamRoleArn = "arn:aws:iam::123456789012:role/prodbox-lifecycle-provider"
              , iamRoleAssumePolicyDocument = "{\"Version\":\"2012-10-17\"}"
              , iamRoleMaxSessionDuration = Just 3600
              }
        parseGetRolePolicyResponse getRolePolicyBody
          `shouldBe` Right "{\"Version\":\"2012-10-17\"}"
        let roleClient = newIamClient baseHandle (respond 200 getRoleFullBody)
            policyClient = newIamClient baseHandle (respond 200 getRolePolicyBody)
        observeRole roleClient "prodbox-lifecycle-provider"
          `shouldReturn` Right
            IamRolePresent
              { iamRoleName = "prodbox-lifecycle-provider"
              , iamRoleArn = "arn:aws:iam::123456789012:role/prodbox-lifecycle-provider"
              , iamRoleAssumePolicyDocument = "{\"Version\":\"2012-10-17\"}"
              , iamRoleMaxSessionDuration = Just 3600
              }
        observeRoleInlinePolicy policyClient "prodbox-lifecycle-provider" "runtime"
          `shouldReturn` Right
            (IamRolePolicyPresent "{\"Version\":\"2012-10-17\"}")

    describe "IAM permissions probe" $ do
      it "signs one bounded ListUsers request using the assumed-role session" $ do
        let handle =
              either
                (error . show)
                id
                (mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1))
        captured <- newIORef Nothing
        let sender request = do
              writeIORef captured (Just request)
              respond 403 "<ErrorResponse><Error><Code>AccessDenied</Code></Error></ErrorResponse>" request
        result <- probeListUsersPermission handle sender
        case result of
          Left (AwsServiceError fault) -> do
            awsFaultHttpStatus fault `shouldBe` 403
            awsFaultCode fault `shouldBe` "AccessDenied"
          other -> expectationFailure ("expected an IAM denial, received " ++ show other)
        request <- readIORef captured
        fmap shrBody request
          `shouldBe` Just "Action=ListUsers&Version=2010-05-08&MaxItems=1"
        fmap (lookup "x-amz-security-token" . shrHeaders) request
          `shouldBe` Just (Just "tmpToken")

      it "signs one bounded Route 53 control read using the assumed-role session" $ do
        let handle =
              either
                (error . show)
                id
                (mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1))
        captured <- newIORef Nothing
        let sender request = do
              writeIORef captured (Just request)
              respond 200 "<ListHostedZonesResponse><HostedZones /></ListHostedZonesResponse>" request
        probeListHostedZonesPermission handle sender `shouldReturn` Right ()
        request <- readIORef captured
        fmap shrMethod request `shouldBe` Just "GET"
        fmap shrUrl request
          `shouldBe` Just "https://route53.amazonaws.com/2013-04-01/hostedzone?maxitems=1"
        fmap (lookup "x-amz-security-token" . shrHeaders) request
          `shouldBe` Just (Just "tmpToken")

    describe "IAM policy simulation reads IAM's own decision for exactly the asked actions" $ do
      it "encodes the asked actions against one resource and decodes each decision form" $ do
        encodeSimulatePrincipalPolicyForm
          "arn:aws:iam::123456789012:user/p"
          "*"
          ["sts:AssumeRole", "iam:CreateUser"]
          `shouldBe` [ ("Action", "SimulatePrincipalPolicy")
                     , ("Version", "2010-05-08")
                     , ("PolicySourceArn", "arn:aws:iam::123456789012:user/p")
                     , ("ResourceArns.member.1", "*")
                     , ("ActionNames.member.1", "sts:AssumeRole")
                     , ("ActionNames.member.2", "iam:CreateUser")
                     ]
        let result action decision =
              "<member><EvalActionName>"
                <> action
                <> "</EvalActionName><EvalDecision>"
                <> decision
                <> "</EvalDecision><MatchedStatements><member><SourcePolicyId>x</SourcePolicyId></member></MatchedStatements></member>"
            wrap results =
              "<SimulatePrincipalPolicyResult><EvaluationResults>"
                <> results
                <> "</EvaluationResults></SimulatePrincipalPolicyResult>"
        parseSimulatePrincipalPolicyResponse
          ["sts:AssumeRole", "iam:CreateUser", "s3:DeleteBucket"]
          ( wrap
              ( result "sts:AssumeRole" "allowed"
                  <> result "iam:CreateUser" "implicitDeny"
                  <> result "s3:DeleteBucket" "explicitDeny"
              )
          )
          `shouldBe` Right
            [ ("sts:AssumeRole", PolicyAllowed)
            , ("iam:CreateUser", PolicyImplicitDeny)
            , ("s3:DeleteBucket", PolicyExplicitDeny)
            ]
      it "retries a throttled simulation a bounded number of times and never reads it as a decision" $ do
        let throttled =
              Right
                ( HttpOutcome
                    400
                    []
                    "<ErrorResponse><Error><Code>Throttling</Code><Message>Rate exceeded</Message></Error></ErrorResponse>"
                )
            decided =
              Right
                ( HttpOutcome
                    200
                    []
                    "<SimulatePrincipalPolicyResult><EvaluationResults><member><EvalActionName>iam:CreateUser</EvalActionName><EvalDecision>implicitDeny</EvalDecision></member></EvaluationResults></SimulatePrincipalPolicyResult>"
                )
            sender script calls request = do
              _ <- pure request
              modifyIORef' calls (+ 1)
              n <- readIORef calls
              pure (if n <= script then throttled else decided)
            run script = do
              calls <- newIORef (0 :: Int)
              answer <-
                simulatePrincipalPolicyPausing
                  0
                  baseHandle
                  (sender script calls)
                  "arn:aws:iam::123456789012:user/p"
                  "*"
                  ["iam:CreateUser"]
              (,) answer <$> readIORef calls
        (cleared, clearedCalls) <- run 2
        cleared `shouldBe` Right [("iam:CreateUser", PolicyImplicitDeny)]
        clearedCalls `shouldBe` 3
        (stuck, stuckCalls) <- run 99
        stuck `shouldSatisfy` either (const True) (const False)
        stuckCalls `shouldBe` 5
      it "refuses a wrong, missing, repeated or unrecognised result and an empty result set" $ do
        let result action decision =
              "<member><EvalActionName>"
                <> action
                <> "</EvalActionName><EvalDecision>"
                <> decision
                <> "</EvalDecision></member>"
            wrap results = "<EvaluationResults>" <> results <> "</EvaluationResults>"
        mapM_
          ( \body ->
              parseSimulatePrincipalPolicyResponse ["iam:CreateUser", "sts:AssumeRole"] body
                `shouldSatisfy` either (const True) (const False)
          )
          [ wrap (result "iam:CreateUser" "allowed")
          , wrap (result "iam:CreateUser" "allowed" <> result "iam:CreateUser" "allowed")
          , wrap (result "iam:CreateUser" "allowed" <> result "s3:DeleteBucket" "allowed")
          , wrap (result "iam:CreateUser" "maybe" <> result "sts:AssumeRole" "allowed")
          , "<SimulatePrincipalPolicyResult></SimulatePrincipalPolicyResult>"
          , "<EvaluationResults></EvaluationResults>"
          ]

    describe "STS AssumeRole yields a distinct session handle with the temporary creds" $ do
      it "parses the temporary credentials block" $ do
        let parsed = parseAssumeRoleResponse assumeRoleBody
        fmap arcAccessKeyId parsed `shouldBe` Right "ASIAFAKE"
        fmap arcExpiration parsed `shouldBe` Right "2026-07-18T00:00:00Z"
      it "assumeRole returns a session whose non-secret fields are the temporary ones" $ do
        let sts = newStsClient baseHandle (respond 200 assumeRoleBody)
        result <- assumeRole sts (AssumeRoleRequest "arn:aws:iam::123:role/r" "sess" 900)
        fmap (credentialHandleAccessKeyId . assumedRoleSessionHandle) result
          `shouldBe` Right "ASIAFAKE"
        fmap (credentialHandleSecurityToken . assumedRoleSessionHandle) result
          `shouldBe` Right (Just "tmpToken")
        fmap (access_key_id . assumedRoleSessionCredentials) result
          `shouldBe` Right "ASIAFAKE"
        fmap (session_token . assumedRoleSessionCredentials) result
          `shouldBe` Right (Just "tmpToken")
      it "carries the STS expiry as POSIX microseconds so it compares with Authority time" $ do
        -- Red on 0268f5d: the session discarded the expiry it was given, so
        -- nothing downstream could bound a child by what the session had left.
        let sts = newStsClient baseHandle (respond 200 assumeRoleBody)
        result <- assumeRole sts (AssumeRoleRequest "arn:aws:iam::123:role/r" "sess" 900)
        fmap assumedRoleSessionExpiresAtMicros result `shouldBe` Right (1784332800 * 1000000)
      it "refuses a session whose expiry cannot be read, because it cannot be bounded" $ do
        let unreadable =
              "<AssumeRoleResponse><AssumeRoleResult><Credentials>"
                <> "<AccessKeyId>ASIAFAKE</AccessKeyId><SecretAccessKey>tmpSecret</SecretAccessKey>"
                <> "<SessionToken>tmpToken</SessionToken><Expiration>soon</Expiration>"
                <> "</Credentials></AssumeRoleResult></AssumeRoleResponse>"
            sts = newStsClient baseHandle (respond 200 unreadable)
        result <- assumeRole sts (AssumeRoleRequest "arn:aws:iam::123:role/r" "sess" 900)
        void result `shouldSatisfy` isParseFailure
      it "the session handle signs with the temporary secret (signature equality)" $ do
        let sts = newStsClient baseHandle (respond 200 assumeRoleBody)
        result <- assumeRole sts (AssumeRoleRequest "arn:aws:iam::123:role/r" "sess" 900)
        let reference =
              either
                (error . show)
                id
                (mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1))
        case result of
          Left err -> expectationFailure ("assumeRole failed: " <> show err)
          Right session -> do
            let sessionHandle = assumedRoleSessionHandle session
            probeSign sessionHandle `shouldBe` probeSign reference
            elem ("x-amz-security-token", "tmpToken") (shrHeaders (probeSign sessionHandle))
              `shouldBe` True
      it "proves the assumed caller with the session token rather than the base handle" $ do
        let sessionHandle =
              either
                (error . show)
                id
                (mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1))
        captured <- newIORef Nothing
        let sender request = do
              writeIORef captured (Just request)
              pure (Right (HttpOutcome 200 [] callerIdentityBody))
        result <- getCallerIdentityForSession sessionHandle sender
        fmap callerIdentityAccount result `shouldBe` Right "123456789012"
        request <- readIORef captured
        fmap (elem ("x-amz-security-token", "tmpToken") . shrHeaders) request
          `shouldBe` Just True
      it "parses and dispatches GetCallerIdentity without inventing the account coordinate" $ do
        parseGetCallerIdentityResponse callerIdentityBody
          `shouldBe` Right
            (CallerIdentity "123456789012" "arn:aws:iam::123456789012:user/prodbox" "AIDFAKE")
        encodeGetCallerIdentityForm
          `shouldBe` [("Action", "GetCallerIdentity"), ("Version", "2011-06-15")]
        captured <- newIORef Nothing
        let sender request = do
              writeIORef captured (Just request)
              pure (Right (HttpOutcome 200 [] callerIdentityBody))
            sts = newStsClient baseHandle sender
        result <- getCallerIdentity sts
        fmap callerIdentityAccount result `shouldBe` Right "123456789012"
        request <- readIORef captured
        fmap shrMethod request `shouldBe` Just "POST"
        fmap shrBody request
          `shouldBe` Just "Action=GetCallerIdentity&Version=2011-06-15"

    describe "XML character data is read back as the characters that were written" $ do
      it "decodes the five predefined entities" $
        xmlUnescape "&amp;&lt;&gt;&quot;&apos;" `shouldBe` "&<>\"'"
      it "decodes in a single pass, so an escaped ampersand never becomes the character after it" $ do
        xmlUnescape "&amp;quot;" `shouldBe` "&quot;"
        xmlUnescape "&amp;amp;" `shouldBe` "&amp;"
        xmlUnescape "&amp;#34;" `shouldBe` "&#34;"
      it "decodes decimal and hexadecimal character references, including above the basic plane" $ do
        xmlUnescape "&#34;a&#34;" `shouldBe` "\"a\""
        xmlUnescape "&#x22;&#X22;" `shouldBe` "\"\""
        xmlUnescape "&#233;" `shouldBe` BS.pack [0xC3, 0xA9]
        xmlUnescape "&#x1F600;" `shouldBe` BS.pack [0xF0, 0x9F, 0x98, 0x80]
      it "leaves anything that is not a reference exactly as it came" $ do
        xmlUnescape "plain" `shouldBe` "plain"
        xmlUnescape "a & b" `shouldBe` "a & b"
        xmlUnescape "&amp" `shouldBe` "&amp"
        xmlUnescape "&unknown;" `shouldBe` "&unknown;"
        xmlUnescape "&;" `shouldBe` "&;"
        xmlUnescape "&#;" `shouldBe` "&#;"
        xmlUnescape "&#xZZ;" `shouldBe` "&#xZZ;"
        xmlUnescape "&#0;" `shouldBe` "&#0;"
        xmlUnescape "&#xD800;" `shouldBe` "&#xD800;"
        xmlUnescape "&#x110000;" `shouldBe` "&#x110000;"
        xmlUnescape "&#0000000034;" `shouldBe` "&#0000000034;"
        xmlUnescape "&&amp;&" `shouldBe` "&&&"
      it "does not pair a stray ampersand with a semicolon beyond a reference's length" $
        xmlUnescape "& and then, much later;" `shouldBe` "& and then, much later;"
      propertyTest "xmlUnescape is the inverse of xmlEscape for every byte string" $
        \bytes -> let value = BS.pack bytes in xmlUnescape (xmlEscape value) == value
      it "gives an AWS error message its apostrophes and ampersands back" $
        classifyOutcome
          "op"
          Idempotent
          XmlErrorFormat
          ( Right
              ( HttpOutcome
                  403
                  []
                  "<ErrorResponse><Error><Code>AccessDenied</Code><Message>User: &apos;x&apos; is not authorized &amp; denied</Message></Error></ErrorResponse>"
              )
          )
          `shouldBe` Left
            ( AwsServiceError
                (AwsServiceFault 403 "AccessDenied" "User: 'x' is not authorized & denied" Nothing)
            )

    describe "Route 53 change-batch XML is a deterministic function of the desired records" $ do
      it "renders a single A UPSERT with a trailing dot" $
        renderChangeBatchXml
          [(Upsert, ResourceRecordSet "demo.example.test" RecordA 60 ["192.0.2.1"])]
          `shouldBe` singleAExpected
      it "renders multiple values in list order" $
        renderChangeBatchXml
          [(Upsert, ResourceRecordSet "demo.example.test" RecordA 60 ["192.0.2.1", "192.0.2.2"])]
          `shouldBe` multiAExpected
      it "escapes quotes in a TXT value" $
        renderChangeBatchXml
          [(Upsert, ResourceRecordSet "demo.example.test" RecordTXT 300 ["\"v=spf1 -all\""])]
          `shouldBe` txtExpected
      it "renders the exact regional SES MX value" $ do
        let rendered =
              renderChangeBatchXml
                [
                  ( Upsert
                  , ResourceRecordSet
                      "inbox.example.test"
                      RecordMX
                      300
                      [("10 inbound-smtp." <> (fixtureAwsRegion FixtureUsWest2) <> ".amazonaws.com.")]
                  )
                ]
        rendered `shouldSatisfy` (BS8.isInfixOf "<Type>MX</Type>")
        rendered
          `shouldSatisfy` ( BS8.isInfixOf
                              ("<Value>10 inbound-smtp." <> (fixtureAwsRegion FixtureUsWest2) <> ".amazonaws.com.</Value>")
                          )
      it "normalizes a hosted-zone path with or without the /hostedzone/ prefix" $ do
        changeRecordSetsPath "/hostedzone/Z123" `shouldBe` "/2013-04-01/hostedzone/Z123/rrset/"
        changeRecordSetsPath "Z123" `shouldBe` "/2013-04-01/hostedzone/Z123/rrset/"
      it "parses a ChangeInfo response" $
        parseChangeInfoResponse
          "<ChangeResourceRecordSetsResponse><ChangeInfo><Id>/change/C123</Id><Status>PENDING</Status></ChangeInfo></ChangeResourceRecordSetsResponse>"
          `shouldBe` Right (ChangeId "/change/C123", ChangePending)
      it "parses a GetChange INSYNC status" $
        parseGetChangeResponse
          "<GetChangeResponse><ChangeInfo><Id>/change/C123</Id><Status>INSYNC</Status></ChangeInfo></GetChangeResponse>"
          `shouldBe` Right ChangeInsync
      it "builds a one-record authoritative lookup query" $
        listRecordSetsQuery "demo.example.test" RecordA
          `shouldBe` [("name", "demo.example.test."), ("type", "A"), ("maxitems", "1")]
      it "uses the MX selector for an SES receive lookup" $
        listRecordSetsQuery "inbox.example.test" RecordMX
          `shouldBe` [("name", "inbox.example.test."), ("type", "MX"), ("maxitems", "1")]
      it "parses only an exact name/type record with TTL and values" $
        parseListResourceRecordSetsResponse "demo.example.test" RecordA listExactAResponse
          `shouldBe` Right (Just (ResourceRecordSet "demo.example.test" RecordA 60 ["192.0.2.1"]))
      it "reads a TXT value's quotation marks back as the characters that were written" $
        parseListResourceRecordSetsResponse "_amazonses.demo.example.test" RecordTXT listExactTxtResponse
          `shouldBe` Right
            ( Just
                ( ResourceRecordSet
                    "_amazonses.demo.example.test"
                    RecordTXT
                    300
                    ["\"KHdxb7q9I+PIBxsQts2EiN1yUjbppRQI6s1k2+uVaaI=\""]
                )
            )
      it "reads a scanned TXT value back the same way, and never reads escaped markup as markup" $ do
        parseScannedResourceRecordSetsResponse RecordTXT scanTxtPage
          `shouldBe` Right
            ( ScannedRecordSetPage
                [ ResourceRecordSet
                    "_amazonses.demo.example.test"
                    RecordTXT
                    300
                    ["\"KHdxb7q9I+PIBxsQts2EiN1yUjbppRQI6s1k2+uVaaI=\""]
                ]
                Nothing
                Nothing
            )
        parseScannedResourceRecordSetsResponse RecordTXT scanTxtMarkup
          `shouldBe` Right
            ( ScannedRecordSetPage
                [ResourceRecordSet "a.demo.example.test" RecordTXT 60 ["\"a & b </Value>\""]]
                Nothing
                Nothing
            )
      it "reads back exactly the value the change batch wrote" $ do
        let written = "\"v=spf1 include:a&b <x> 'y' -all\""
            body =
              renderChangeBatchXml
                [(Upsert, ResourceRecordSet "demo.example.test" RecordTXT 300 [written])]
        map (decodeUtf8 . xmlUnescape) (extractAll "<Value>" "</Value>" body)
          `shouldBe` [written]
      it "reports a lexicographically subsequent first record as exact absence" $
        parseListResourceRecordSetsResponse "demo.example.test" RecordA listSubsequentResponse
          `shouldBe` Right Nothing
      it "fails closed on an exact alias record" $
        parseListResourceRecordSetsResponse
          "next.example.test"
          RecordA
          listSubsequentResponse
          `shouldBe` Left "Route53: exact record uses an unsupported alias or routing policy"
      it "dispatches ListResourceRecordSets with the canonical bounded query" $ do
        captured <- newIORef Nothing
        let sender request = do
              writeIORef captured (Just request)
              pure (Right (HttpOutcome 200 [] listExactAResponse))
            r53 = newRoute53Client baseHandle sender
        result <- listExactResourceRecordSet r53 "Z123" "demo.example.test" RecordA
        result
          `shouldBe` Right
            (Just (ResourceRecordSet "demo.example.test" RecordA 60 ["192.0.2.1"]))
        request <- readIORef captured
        fmap shrMethod request `shouldBe` Just "GET"
        fmap shrUrl request
          `shouldBe` Just
            "https://route53.amazonaws.com/2013-04-01/hostedzone/Z123/rrset/?maxitems=1&name=demo.example.test.&type=A"
      it "Sprint 7.36 scans a record-set family by prefix and stops at its edge" $ do
        -- The exact lookup answers about one known coordinate. A family's
        -- members are not known before the scan, so a cleanup that must prove a
        -- record family absent needs this instead.
        parseScannedResourceRecordSetsResponse RecordTXT scanFirstPage
          `shouldBe` Right
            ( ScannedRecordSetPage
                [ ResourceRecordSet "_acme-challenge.a.example.test" RecordTXT 60 ["token-a"]
                ]
                (Just "_acme-challenge.b.example.test.")
                (Just "TXT")
            )
        -- A record of another type inside the page is not a family member and
        -- is dropped rather than refused.
        parseScannedResourceRecordSetsResponse RecordA scanFirstPage
          `shouldBe` Right (ScannedRecordSetPage [] (Just "_acme-challenge.b.example.test.") (Just "TXT"))
        -- An untruncated page carries no cursor, so the scan ends.
        parseScannedResourceRecordSetsResponse RecordTXT scanLastPage
          `shouldBe` Right
            ( ScannedRecordSetPage
                [ ResourceRecordSet "_acme-challenge.b.example.test" RecordTXT 60 ["token-b"]
                ]
                Nothing
                Nothing
            )

      it "Sprint 7.36 refuses a truncated scan page with no continuation cursor" $
        -- Following a truncated response with no cursor would silently end the
        -- scan early, and a short family answer reads as absence.
        parseScannedResourceRecordSetsResponse RecordTXT scanTruncatedNoCursor
          `shouldBe` Left "Route53: truncated scan response carries no continuation cursor"

      it "Sprint 7.36 follows the scan cursor and bounds its page count" $ do
        pages <- newIORef (0 :: Int)
        let sender _ = do
              modifyIORef' pages (+ 1)
              -- Always truncated with the same cursor: an unbounded follow loop
              -- would never return.
              pure (Right (HttpOutcome 200 [] scanFirstPage))
            r53 = newRoute53Client baseHandle sender
        result <- scanResourceRecordSetsByPrefix r53 "Z123" "_acme-challenge." RecordTXT
        result
          `shouldBe` Left
            (AwsResponseParseFailure "Route53: record-set scan exceeded its page bound")
        readIORef pages `shouldReturn` maximumScannedRecordSetPages

      it "Sprint 7.36 returns only records inside the requested prefix" $ do
        let r53 = newRoute53Client baseHandle (respond 200 scanLeavesPrefix)
        result <- scanResourceRecordSetsByPrefix r53 "Z123" "_acme-challenge." RecordTXT
        result
          `shouldBe` Right
            [ResourceRecordSet "_acme-challenge.a.example.test" RecordTXT 60 ["token-a"]]

      it "refuses an empty change set before signing" $ do
        let r53 = newRoute53Client baseHandle (respond 200 "")
        result <- changeResourceRecordSets r53 "Z123" []
        result `shouldBe` Left (AwsSigningError "refusing to write empty Route 53 change set")

    describe "S3 long-lived bucket hardening is exact and read back" $ do
      it "renders region-correct create bodies and the five fixed hardening documents" $ do
        renderCreateBucketXml (fixtureAwsRegion FixtureUsEast1) `shouldBe` ""
        renderCreateBucketXml (fixtureAwsRegion FixtureCaCentral1)
          `shouldBe` ( "<CreateBucketConfiguration xmlns=\"http://s3.amazonaws.com/doc/2006-03-01/\"><LocationConstraint>"
                         <> (fixtureAwsRegion FixtureCaCentral1)
                         <> "</LocationConstraint></CreateBucketConfiguration>"
                     )
        renderBucketVersioningXml `shouldSatisfy` BS8.isInfixOf "<Status>Enabled</Status>"
        renderBucketEncryptionXml `shouldSatisfy` BS8.isInfixOf "<SSEAlgorithm>AES256</SSEAlgorithm>"
        renderPublicAccessBlockXml
          `shouldSatisfy` BS8.isInfixOf "<RestrictPublicBuckets>true</RestrictPublicBuckets>"
        renderBucketTaggingXml longLivedPulumiStateBucketTags
          `shouldSatisfy` BS8.isInfixOf "<Key>prodbox.io/managed-by</Key>"
        renderBucketLifecycleXml `shouldSatisfy` BS8.isInfixOf "<NoncurrentDays>90</NoncurrentDays>"
      it "parses each authoritative hardening projection" $ do
        parseBucketVersioning renderBucketVersioningXml `shouldBe` Right True
        parseBucketEncryption renderBucketEncryptionXml `shouldBe` Right True
        parsePublicAccessBlock renderPublicAccessBlockXml `shouldBe` Right True
        parseBucketTagging (renderBucketTaggingXml longLivedPulumiStateBucketTags)
          `shouldBe` Right
            [ ("prodbox.io/managed-by", "prodbox")
            , ("prodbox.io/role", "long-lived-pulumi-state")
            ]
        parseBucketLifecycle renderBucketLifecycleXml `shouldBe` Right (Just 90)
      it "maps a HEAD 404 to positive absence" $ do
        let s3 = newS3Client baseHandle (respond 404 "")
        observeBucket s3 "prodbox-long-lived" `shouldReturn` Right S3BucketAbsent
      it "signs every S3 request with its required payload-hash header" $ do
        requests <- newIORef []
        let sender request = do
              modifyIORef' requests (<> [request])
              pure (Right (HttpOutcome 200 [] ""))
            s3 = newS3Client baseHandle sender
        observeBucket s3 "prodbox-long-lived" `shouldReturn` Right S3BucketPresent
        putBucketHardening s3 "prodbox-long-lived" `shouldReturn` Right ()
        captured <- readIORef requests
        length captured `shouldBe` 6
        map (lookup "x-amz-content-sha256" . shrHeaders) captured
          `shouldBe` map (Just . hexSha256 . shrBody) captured
        map
          ( maybe
              False
              (BS8.isInfixOf "x-amz-content-sha256")
              . lookup "Authorization"
              . shrHeaders
          )
          captured
          `shouldBe` replicate 6 True
      it "reads the complete expected hardening state from five bounded GETs" $ do
        let sender request
              | "?versioning=" `isSuffixOf` shrUrl request =
                  pure (Right (HttpOutcome 200 [] renderBucketVersioningXml))
              | "?encryption=" `isSuffixOf` shrUrl request =
                  pure (Right (HttpOutcome 200 [] renderBucketEncryptionXml))
              | "?publicAccessBlock=" `isSuffixOf` shrUrl request =
                  pure (Right (HttpOutcome 200 [] renderPublicAccessBlockXml))
              | "?tagging=" `isSuffixOf` shrUrl request =
                  pure
                    ( Right
                        ( HttpOutcome
                            200
                            []
                            (renderBucketTaggingXml longLivedPulumiStateBucketTags)
                        )
                    )
              | "?lifecycle=" `isSuffixOf` shrUrl request =
                  pure (Right (HttpOutcome 200 [] renderBucketLifecycleXml))
              | otherwise = pure (Left (TransportFailure "unexpected S3 request" DefinitelyNotSent))
            s3 = newS3Client baseHandle sender
        observeBucketHardening s3 "prodbox-long-lived"
          `shouldReturn` Right expectedLongLivedBucketHardening
      it "PUTs every hardening document with a signed content MD5" $ do
        requests <- newIORef []
        let sender request = do
              existing <- readIORef requests
              writeIORef requests (existing ++ [request])
              pure (Right (HttpOutcome 200 [] ""))
            s3 = newS3Client baseHandle sender
        putBucketHardening s3 "prodbox-long-lived" `shouldReturn` Right ()
        captured <- readIORef requests
        length captured `shouldBe` 5
        all ((== "PUT") . shrMethod) captured `shouldBe` True
        all (maybe False (not . BS8.null) . lookup "content-md5" . shrHeaders) captured
          `shouldBe` True

    describe "Phase 5 storage-canary native ownership" $ do
      it "signs creation with the account namespace and exact tags in the same request" $ do
        let capture request = do
              shrMethod request `shouldBe` "PUT"
              lookup "x-amz-bucket-namespace" (shrHeaders request) `shouldBe` Just "account-regional"
              lookup "Authorization" (shrHeaders request)
                `shouldSatisfy` maybe False (BS8.isInfixOf "x-amz-bucket-namespace")
              shrUrl request `shouldSatisfy` isSuffixOf ("/" <> showBucket)
              shrBody request `shouldSatisfy` BS8.isInfixOf "<Tags><Tag>"
              shrBody request `shouldSatisfy` BS8.isInfixOf "<Key>prodbox.io/generation</Key>"
              shrBody request `shouldSatisfy` BS8.isInfixOf "<Value>01234567890123456789012345678901</Value>"
              dropAfterSend request
            showBucket = BS8.unpack (encodeUtf8 (s3BucketNameText (Canary.canaryBucket storageCanaryFixture)))
        result <- createStorageCanaryBucket baseHandle capture storageCanaryFixture
        result
          `shouldBe` Left (AwsAmbiguousOutcome (AmbiguousDispatchFailure "s3:CreateBucket" "reset after write"))
      it "classifies only the exact owned tags or a positive bucket absence" $ do
        let observe status body = observeStorageCanaryOwnership baseHandle send storageCanaryFixture
             where
              send request = do
                lookup "x-amz-expected-bucket-owner" (shrHeaders request) `shouldBe` Just "123456789012"
                respond status body request
        observe 200 (renderBucketTaggingXml (Canary.canaryOwnershipTags storageCanaryFixture))
          `shouldReturn` Right S3CanaryBucketOwned
        observe 404 "<Error><Code>NoSuchBucket</Code></Error>" `shouldReturn` Right S3CanaryBucketAbsent
        observe 404 "<Error><Code>NoSuchTagSet</Code></Error>"
          `shouldReturn` Right S3CanaryBucketOwnershipMismatch
        observe 403 "<Error><Code>AccessDenied</Code></Error>" >>= (`shouldSatisfy` isLeft)
        observe 404 "" >>= (`shouldSatisfy` isLeft)
        observe 200 "<Unrelated><Tag><Key>key</Key><Value>value</Value></Tag></Unrelated>"
          >>= (`shouldSatisfy` isLeft)
      it "reads the whole owned bucket and preserves version and delete-marker identity" $ do
        let inventory =
              storageCanaryVersionInventory
                ( versionEntry "Version" "outside-canary-keys" "payload-version"
                    <> versionEntry "DeleteMarker" "fixture%2Fsample" "deletion-version"
                )
            send request = do
              shrUrl request `shouldSatisfy` isSuffixOf "?encoding-type=url&max-keys=100&prefix=&versions="
              respond 200 inventory request
        observeStorageCanaryVersions baseHandle send storageCanaryFixture
          `shouldReturn` Right
            ( S3VersionPage
                [ S3ObjectVersion "outside-canary-keys" "payload-version" S3StoredObject
                , S3ObjectVersion "fixture/sample" "deletion-version" S3DeleteMarker
                ]
            )
      forM_ [("an unsent", refuseConnect), ("an unanswered", dropAfterSend)] $ \(label, failedRead) ->
        it ("retries " <> label <> " ownership read and requires actual owned-bucket evidence") $ do
          attempts <- newIORef (0 :: Int)
          let session =
                requireFixture $
                  mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1)
              send request
                | "Action=GetCallerIdentity" `BS8.isInfixOf` shrBody request =
                    respond 200 callerIdentityBody request
                | "?tagging=" `isSuffixOf` shrUrl request
                , shrMethod request == "GET" = do
                    count <- readIORef attempts
                    writeIORef attempts (count + 1)
                    if count == 0 then failedRead request else respond 200 storageCanaryTags request
                | otherwise =
                    expectationFailure "unexpected request in the canary ownership observation" >> refuseConnect request
          observeStorageCanaryGoal session send storageCanaryFixture StorageCanaryAbsent
            `shouldReturn` ProviderEffectNeedsApply "the owned storage-canary bucket remains"
          readIORef attempts `shouldReturn` 2
      it "leaves the effect pending after the last unanswered ownership read" $ do
        attempts <- newIORef (0 :: Int)
        let session =
              requireFixture $
                mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1)
            send request
              | "Action=GetCallerIdentity" `BS8.isInfixOf` shrBody request =
                  respond 200 callerIdentityBody request
              | "?tagging=" `isSuffixOf` shrUrl request
              , shrMethod request == "GET" = do
                  modifyIORef' attempts (+ 1)
                  dropAfterSend request
              | otherwise =
                  expectationFailure "an unanswered ownership observation must never send an effect"
                    >> refuseConnect request
        observeStorageCanaryGoal session send storageCanaryFixture StorageCanaryAbsent
          `shouldReturn` ProviderEffectUnobservable "bucket ownership: the storage-canary AWS observation did not answer"
        readIORef attempts `shouldReturn` 3
      it "removes the exact owned bucket after complete empty inventories" $ do
        removed <- newIORef False
        let send request
              | "Action=GetCallerIdentity" `BS8.isInfixOf` shrBody request =
                  respond 200 callerIdentityBody request
              | "?tagging=" `isSuffixOf` shrUrl request =
                  respond 200 storageCanaryTags request
              | "&uploads=" `isSuffixOf` shrUrl request =
                  respond 200 storageCanaryEmptyMultipartInventory request
              | "&versions=" `isSuffixOf` shrUrl request =
                  respond 200 (storageCanaryVersionInventory "") request
              | shrMethod request == "DELETE"
                  && BS8.unpack ("/" <> storageCanaryBucketText) `isSuffixOf` shrUrl request =
                  writeIORef removed True >> respond 204 "" request
              | otherwise = respond 400 "<Error><Code>UnexpectedRequest</Code></Error>" request
            session =
              requireFixture $
                mkSessionCredentialHandle "ASIAFAKE" "tmpSecret" "tmpToken" (fixtureAwsRegion FixtureUsEast1)
        result <- applyStorageCanaryGoal session send storageCanaryFixture StorageCanaryAbsent
        delivered <- readIORef removed
        assertMutationInvariant "delete.requires_resource_absence" (result == Right () && delivered)
      it "independently retains a reported owned version in the audit" $ do
        let retained = versionEntry "Version" "retained-residue" "residue-version"
            send request
              | "?tagging=" `isSuffixOf` shrUrl request = respond 200 storageCanaryTags request
              | otherwise = respond 200 (storageCanaryVersionInventory retained) request
        observed <- observeCanaryInventory baseHandle send storageCanaryFixture
        assertMutationInvariant
          "observer.rejects_residue"
          ( observed
              == Right (S3CanaryInventoryOwned [S3ObjectVersion "retained-residue" "residue-version" S3StoredObject])
          )
      it "refuses positive inventory evidence from a truncated version page" $ do
        let sample = versionEntry "Version" "storage-canary/retained" "sample-version"
            send request
              | "?tagging=" `isSuffixOf` shrUrl request = respond 200 storageCanaryTags request
              | otherwise = respond 200 (storageCanaryVersionPage sample "true") request
        observeCanaryInventory baseHandle send storageCanaryFixture >>= (`shouldSatisfy` isLeft)
      it "keeps denied and unanswered inventory unobservable even after an absent ownership read" $ do
        let observe inventory = observeCanaryInventory baseHandle send storageCanaryFixture
             where
              send request
                | "?tagging=" `isSuffixOf` shrUrl request =
                    respond 404 "<Error><Code>NoSuchBucket</Code></Error>" request
                | otherwise = inventory request
        denied <- observe (respond 403 "<Error><Code>AccessDenied</Code></Error>")
        unanswered <- observe dropAfterSend
        assertMutationInvariant "observer.unanswered_is_unobservable" (isLeft denied && isLeft unanswered)

      it "requires an answered refusal of the actual foreign-owner version query" $ do
        let observe respondToQuery = do
              let send request = do
                    shrMethod request `shouldBe` "GET"
                    shrUrl request `shouldSatisfy` isSuffixOf "&versions="
                    lookup "x-amz-expected-bucket-owner" (shrHeaders request) `shouldBe` Just "000000000000"
                    respondToQuery request
              foreignCanaryInventoryDenied
                <$> observeStorageCanaryVersionsWithForeignOwner baseHandle send storageCanaryFixture
        observe (respond 403 "") `shouldReturn` True
        observe (respond 401 "<Error><Code>AccessDenied</Code></Error>") `shouldReturn` False
        observe (respond 200 (storageCanaryVersionInventory "")) `shouldReturn` False
        observe dropAfterSend `shouldReturn` False

      it "requires a complete independent inventory after retrying an unanswered read" $ do
        attempts <- newIORef (0 :: Int)
        let send request
              | "?tagging=" `isSuffixOf` shrUrl request = respond 200 storageCanaryTags request
              | otherwise = do
                  modifyIORef' attempts (+ 1)
                  attempt <- readIORef attempts
                  if attempt == 1
                    then dropAfterSend request
                    else respond 200 (storageCanaryVersionInventory "") request
        retryUnansweredCanaryRead (observeCanaryInventory baseHandle send storageCanaryFixture)
          `shouldReturn` Right (S3CanaryInventoryOwned [])
        readIORef attempts `shouldReturn` 2

    describe "Phase 4 Authority backup exact S3 version retirement" $ do
      it "binds the owner and exact prefix in a positive version inventory" $ do
        let answer request = do
              lookup "x-amz-expected-bucket-owner" (shrHeaders request) `shouldBe` Just "123456789012"
              lookup "Authorization" (shrHeaders request)
                `shouldSatisfy` maybe False (BS8.isInfixOf "x-amz-expected-bucket-owner")
              shrUrl request
                `shouldSatisfy` isSuffixOf
                  "/prodbox-shared-backup?encoding-type=url&max-keys=100&prefix=authority-backup-store%2Frun-owned%2F&versions="
              respond 200 (versionInventory "" "false") request
        observeS3VersionedPrefix baseHandle answer backupVersionPrefix
          `shouldReturn` Right S3VersionedPrefixEmpty

      it "distinguishes exact missing bucket from an ambiguous or forbidden read" $ do
        let observe status body =
              observeS3VersionedPrefix baseHandle (respond status body) backupVersionPrefix
        observe 404 "<Error><Code>NoSuchBucket</Code></Error>" `shouldReturn` Right S3VersionedBucketAbsent
        observe 404 "" >>= (`shouldSatisfy` isLeft)
        observe 403 "<Error><Code>AccessDenied</Code></Error>" >>= (`shouldSatisfy` isLeft)

      it "refuses invalid, foreign and incomplete inventories before deletion" $ do
        requests <- newIORef []
        let validVersion = versionEntry "Version" "authority-backup-store/run-owned/blob" "version-a"
            foreignVersion = versionEntry "Version" "authority-backup-store/run-owned-other/blob" "version-b"
            invalidResponses =
              [ versionInventory foreignVersion "false"
              , versionInventory (validVersion <> validVersion) "false"
              , versionInventory "" "true"
              , versionInventory (validVersion <> "<DeleteMarker>") "false"
              , versionInventory (versionEntry "Version" "authority-backup-store/run-owned/%zz" "version-a") "false"
              , versionInventory
                  (versionEntry "DeleteMarker" "authority-backup-store/run-owned/../neighbor" "version-b")
                  "false"
              ]
        forM_ invalidResponses $ \body -> do
          let answer request = do
                modifyIORef' requests (shrMethod request :)
                respond 200 body request
          result <- removeS3VersionedPrefixBatch baseHandle answer backupVersionPrefix
          result `shouldSatisfy` isLeft
        readIORef requests `shouldReturn` replicate (length invalidResponses) "GET"

      it "removes exact versions and delete markers and checks again after a lost reply" $ do
        let versions =
              versionInventory
                ( versionEntry "Version" "authority-backup-store/run-owned/copy%2B1" "version/a+"
                    <> versionEntry "DeleteMarker" "authority-backup-store/run-owned/copy%2B1" "null"
                )
                "true"
            lostReply = TransportFailure "reply lost" PossiblySent
            successful body = Right (HttpOutcome 200 [] body)
        responses <-
          newIORef
            [successful versions, Left lostReply, successful "", successful (versionInventory "" "false")]
        requests <- newIORef []
        let answer request = do
              modifyIORef' requests (<> [request])
              history <- readIORef responses
              case history of
                [] -> fail "unexpected S3 request"
                firstResponse : rest -> do
                  writeIORef responses rest
                  case (shrMethod request, rest) of
                    ("GET", []) -> pure (successful (versionInventory "" "false"))
                    _ -> pure firstResponse
        removeS3VersionedPrefixBatch baseHandle answer backupVersionPrefix
          `shouldReturn` Right (S3PrefixCleanup 2 [AwsTransportError "reply lost"] (Right S3VersionedPrefixEmpty))
        sent <- readIORef requests
        map shrMethod sent `shouldBe` ["GET", "DELETE", "DELETE", "GET"]
        let versionUrls = map shrUrl (filter ((== "DELETE") . shrMethod) sent)
        zipWith
          isSuffixOf
          [ "/prodbox-shared-backup/authority-backup-store/run-owned/copy%2B1?versionId=version%2Fa%2B"
          , "/prodbox-shared-backup/authority-backup-store/run-owned/copy%2B1?versionId=null"
          ]
          versionUrls
          `shouldBe` [True, True]
        map (lookup "x-amz-expected-bucket-owner" . shrHeaders) sent
          `shouldBe` replicate 4 (Just "123456789012")

    describe "Service Quotas request / status read-back" $ do
      it "renders a deterministic request body and target" $ do
        renderQuotaIncreaseBody (QuotaIncreaseRequest "ec2" "L-1216C47A" 64)
          `shouldBe` "{\"ServiceCode\":\"ec2\",\"QuotaCode\":\"L-1216C47A\",\"DesiredValue\":64.0}"
        quotaTarget "RequestServiceQuotaIncrease"
          `shouldBe` "ServiceQuotasV20190624.RequestServiceQuotaIncrease"
      it "submits a request then reads its status back" $ do
        let submit =
              newServiceQuotasClient
                baseHandle
                (respond 200 "{\"RequestedQuota\":{\"Id\":\"req-1\",\"Status\":\"PENDING\"}}")
        submitted <- requestServiceQuotaIncrease submit (QuotaIncreaseRequest "ec2" "L-1216C47A" 64)
        submitted `shouldBe` Right (RequestedQuotaChange "req-1" QuotaPending)
        let poll =
              newServiceQuotasClient
                baseHandle
                (respond 200 "{\"RequestedQuota\":{\"Id\":\"req-1\",\"Status\":\"CASE_OPENED\"}}")
        polled <- getRequestedServiceQuotaChange poll "req-1"
        polled `shouldBe` Right (RequestedQuotaChange "req-1" QuotaCaseOpened)
      it "reads a service quota value" $ do
        let sq =
              newServiceQuotasClient
                baseHandle
                (respond 200 "{\"Quota\":{\"QuotaCode\":\"L-1216C47A\",\"Value\":32.0}}")
        result <- getServiceQuota sq "ec2" "L-1216C47A"
        result `shouldBe` Right (ServiceQuotaValue "L-1216C47A" 32.0)
      it "reads a default only after AWS reports an explicit missing applied quota" $ do
        requests <- newIORef []
        let send request = do
              let target = lookup "x-amz-target" (shrHeaders request)
              modifyIORef' requests (<> [target])
              if target == Just (quotaTarget "GetServiceQuota")
                then respond 400 "{\"__type\":\"NoSuchResourceException\"}" request
                else respond 200 "{\"Quota\":{\"QuotaCode\":\"L-1216C47A\",\"Value\":32.0}}" request
        getServiceQuotaWithDefault baseHandle send "ec2" "L-1216C47A"
          `shouldReturn` Right (ServiceQuotaValue "L-1216C47A" 32.0, "default")
        readIORef requests
          `shouldReturn` map (Just . quotaTarget) ["GetServiceQuota", "GetAWSDefaultServiceQuota"]
      it "does not treat a denied quota read as a default quota" $ do
        requests <- newIORef []
        let send request = do
              modifyIORef' requests (<> [lookup "x-amz-target" (shrHeaders request)])
              respond 403 "{\"__type\":\"AccessDeniedException\"}" request
        getServiceQuotaWithDefault baseHandle send "ec2" "L-1216C47A" >>= (`shouldSatisfy` isLeft)
        readIORef requests `shouldReturn` [Just (quotaTarget "GetServiceQuota")]
      it "rejects another quota's otherwise valid value" $ do
        let send = respond 200 "{\"Quota\":{\"QuotaCode\":\"L-DEADBEEF\",\"Value\":32.0}}"
        getServiceQuotaWithDefault baseHandle send "ec2" "L-1216C47A" >>= (`shouldSatisfy` isLeft)
      it "maps a throttling JSON fault" $ do
        let sq =
              newServiceQuotasClient
                baseHandle
                (respond 400 "{\"__type\":\"com.amazon.coral.service#ThrottlingException\",\"message\":\"rate\"}")
        result <- getServiceQuota sq "ec2" "L-1216C47A"
        result `shouldBe` Left (AwsServiceError (AwsServiceFault 400 "ThrottlingException" "rate" Nothing))

    describe "SigV4 signing conformance" $
      it "IAM signs content-type;host;x-amz-date under the iam credential scope" $ do
        let signed =
              buildSignedRequest
                (toSigV4Credentials baseHandle)
                (credentialHandleSecurityToken baseHandle)
                (AwsScope (fixtureAwsRegion FixtureUsEast1) "iam")
                (AwsEndpoint "https://iam.amazonaws.com" "iam.amazonaws.com")
                fixedTs
                "POST"
                "/"
                []
                (renderFormBody (encodeCreateAccessKeyForm "prodbox"))
                formContentType
            authorization = maybe "" BS8.unpack (lookup "Authorization" (shrHeaders signed))
        (("/20260718/" <> (fixtureAwsRegion FixtureUsEast1) <> "/iam/aws4_request") `isInfixOf` authorization)
          `shouldBe` True
        ("SignedHeaders=content-type;host;x-amz-date" `isInfixOf` authorization) `shouldBe` True

    describe "no native module carries a credential seam" $
      it "none of the native modules contains an env/profile/temp-file/subprocess reference" $ do
        repoRoot <- getCurrentDirectory
        scanned <- forM nativeModulePaths $ \path -> do
          contents <- readFile (repoRoot </> path)
          pure (path, filter (`isInfixOf` contents) bannedSeams)
        filter (not . null . snd) scanned `shouldBe` []

-- | Sign a fixed probe request under any credential handle, exercising the
-- secret + session token through 'toSigV4Credentials'. Two handles carrying the
-- same credentials produce identical signed requests, so signature equality
-- proves the temporary secret propagated.
probeSign :: CredentialHandle origin -> SignedHttpRequest
probeSign handle =
  buildSignedRequest
    (toSigV4Credentials handle)
    (credentialHandleSecurityToken handle)
    (AwsScope (fixtureAwsRegion FixtureUsEast1) "sts")
    ( AwsEndpoint
        ("https://sts." <> (fixtureAwsRegion FixtureUsEast1) <> ".amazonaws.com")
        ("sts." <> (fixtureAwsRegion FixtureUsEast1) <> ".amazonaws.com")
    )
    fixedTs
    "POST"
    "/"
    []
    "probe"
    formContentType

responseLimit :: Int -> NativeAwsResponseByteLimit
responseLimit bytes =
  either
    (error . ("invalid native AWS response test limit: " ++))
    id
    (mkNativeAwsResponseByteLimit bytes)

fragmentedBodyReader :: [ByteString] -> IO (IO ByteString, IO [ByteString])
fragmentedBodyReader initialFragments = do
  fragmentsRef <- newIORef initialFragments
  let readChunk = do
        fragments <- readIORef fragmentsRef
        case fragments of
          [] -> pure ""
          chunk : remaining -> do
            writeIORef fragmentsRef remaining
            pure chunk
  pure (readChunk, readIORef fragmentsRef)
