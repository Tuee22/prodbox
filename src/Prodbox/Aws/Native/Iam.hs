{-# LANGUAGE OverloadedStrings #-}

-- | Sprint 1.62 deliverable 3 (IAM): native @CreateUser@ \/ @CreateAccessKey@ \/
-- @PutUserPolicy@ (query protocol, XML responses). The interpreter is
-- origin-polymorphic (signs under a base OR a session handle).
--
-- The headline correctness asymmetry: @CreateAccessKey@ is the ONE 'Mutating' op
-- (unrepeatable payload — the secret is returned exactly once). A transport
-- failure whose bytes may have reached AWS, OR a 2xx whose one-time secret cannot
-- be parsed, becomes 'AwsAmbiguousOutcome' — NEVER a false "created" or a blind
-- retry. @CreateUser@\/@PutUserPolicy@ are 'Idempotent'; a parse failure there is
-- an ordinary retry-safe 'AwsResponseParseFailure'.
--
-- Downstream (NOTE, not 1.62 work): replaces @Aws.hs@'s @ensureOperationalIamUser@
-- \/ @installOperationalIamPolicyForConfig@ \/ access-key CLI sites.
module Prodbox.Aws.Native.Iam
  ( IamClient (..)
  , CreateUserResult (..)
  , CreateAccessKeyResult (..)
  , IamUserObservation (..)
  , IamUserPolicyObservation (..)
  , IamRoleObservation (..)
  , IamRolePolicyObservation (..)
  , AccessKeyStatus (..)
  , AccessKeyMetadata (..)
  , IamTag (..)
  , newIamClient
  , PolicyDecision (..)
  , simulatePrincipalPolicy
  , simulatePrincipalPolicyPausing
  , encodeSimulatePrincipalPolicyForm
  , parseSimulatePrincipalPolicyResponse
  , iamListUsersAction
  , probeListUsersPermission
  , iamEndpoint
  , iamScope
  , encodeCreateUserForm
  , encodeGetUserForm
  , encodeCreateAccessKeyForm
  , encodeListAccessKeysForm
  , encodeDeleteAccessKeyForm
  , encodePutUserPolicyForm
  , encodeGetUserPolicyForm
  , encodeListUserPoliciesForm
  , encodeDeleteUserPolicyForm
  , encodeDeleteUserForm
  , encodeTagUserForm
  , encodeListUserTagsForm
  , encodeCreateRoleForm
  , encodeGetRoleForm
  , encodeUpdateRoleMaxSessionDurationForm
  , encodeUpdateAssumeRolePolicyForm
  , encodePutRolePolicyForm
  , encodeGetRolePolicyForm
  , encodeDeleteRolePolicyForm
  , encodeDeleteRoleForm
  , parseCreateUserResponse
  , parseGetUserResponse
  , parseCreateAccessKeyResponse
  , parseListAccessKeysResponse
  , parseGetUserPolicyResponse
  , parseListUserTagsResponse
  , parseListRoleTagsResponse
  , parseGetRoleResponse
  , parseGetRolePolicyResponse
  )
where

import Control.Applicative ((<|>))
import Control.Concurrent (threadDelay)
import Control.Monad (guard, unless, void)
import Data.Bifunctor (first)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.Char (isSpace)
import Data.List (nub, sort)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8, decodeUtf8', encodeUtf8)
import Network.HTTP.Types.URI (urlDecode)
import Numeric.Natural (Natural)
import Prodbox.Aws.CredentialHandle
  ( CredentialHandle
  , SecretString (SecretString)
  , SessionCredentialHandle
  , credentialHandleSecurityToken
  , toSigV4Credentials
  )
import Prodbox.Aws.Native.Wire
  ( AmbiguityCause (AmbiguousLostResult)
  , AwsClientError
    ( AwsAmbiguousOutcome
    , AwsResponseParseFailure
    , AwsServiceError
    )
  , AwsEndpoint (AwsEndpoint)
  , AwsErrorFormat (XmlErrorFormat)
  , AwsScope (AwsScope)
  , AwsServiceFault (awsFaultCode)
  , AwsTimestamp
  , Idempotency (Idempotent, Mutating)
  , NativeAwsSender
  , SignedHttpRequest
  , buildSignedRequest
  , formContentType
  , performAwsRequest
  , renderFormBody
  )
import Prodbox.Aws.Native.Xml (extractAll, extractFirst, xmlUnescape)
import Prodbox.Aws.Region (awsGlobalServiceRegion)
import Text.Read (readMaybe)

data CreateUserResult = CreateUserResult
  { createUserName :: !Text
  , createUserArn :: !Text
  , createUserId :: !Text
  }
  deriving (Eq, Show)

-- | The one-time access key. 'Show' redacts the secret via 'SecretString'.
data CreateAccessKeyResult = CreateAccessKeyResult
  { createdAccessKeyId :: !Text
  , createdSecretAccessKey :: !SecretString
  , createdAccessKeyUser :: !Text
  }
  deriving (Eq, Show)

-- | Exact user observation.  A missing user is a successful authoritative
-- absence result, not a transport or decoding failure.
data IamUserObservation
  = IamUserAbsent
  | IamUserPresent !CreateUserResult
  deriving (Eq, Show)

data IamUserPolicyObservation
  = IamUserPolicyAbsent
  | IamUserPolicyPresent !Text
  deriving (Eq, Show)

data IamRoleObservation
  = IamRoleAbsent
  | IamRolePresent
      { iamRoleName :: !Text
      , iamRoleArn :: !Text
      , iamRoleAssumePolicyDocument :: !Text
      , iamRoleMaxSessionDuration :: !(Maybe Natural)
      }
  deriving (Eq, Show)

data IamRolePolicyObservation
  = IamRolePolicyAbsent
  | IamRolePolicyPresent !Text
  deriving (Eq, Show)

data AccessKeyStatus
  = AccessKeyActive
  | AccessKeyInactive
  deriving (Eq, Show)

data AccessKeyMetadata = AccessKeyMetadata
  { accessKeyMetadataId :: !Text
  , accessKeyMetadataStatus :: !AccessKeyStatus
  }
  deriving (Eq, Show)

data IamTag = IamTag
  { iamTagKey :: !Text
  , iamTagValue :: !Text
  }
  deriving (Eq, Ord, Show)

data IamClient = IamClient
  { createUser :: Text -> IO (Either AwsClientError CreateUserResult)
  , createUserWithTags :: Text -> [IamTag] -> IO (Either AwsClientError CreateUserResult)
  , observeUser :: Text -> IO (Either AwsClientError IamUserObservation)
  , createAccessKey :: Text -> IO (Either AwsClientError CreateAccessKeyResult)
  , listAccessKeys :: Text -> IO (Either AwsClientError [AccessKeyMetadata])
  , deleteAccessKey :: Text -> Text -> IO (Either AwsClientError ())
  , putUserInlinePolicy :: Text -> Text -> Text -> IO (Either AwsClientError ())
  , observeUserInlinePolicy
      :: Text
      -> Text
      -> IO (Either AwsClientError IamUserPolicyObservation)
  , deleteUserInlinePolicy :: Text -> Text -> IO (Either AwsClientError ())
  , listUserInlinePolicies :: Text -> IO (Either AwsClientError [Text])
  -- ^ Every inline policy attached to the principal, by name.
  --
  -- The destroy path enumerates rather than addressing one authored name:
  -- a creator and a destroyer that disagree about the name leave the policy
  -- attached, and IAM then refuses to delete the principal forever.
  , tagUser :: Text -> [IamTag] -> IO (Either AwsClientError ())
  , listUserTags :: Text -> IO (Either AwsClientError [IamTag])
  , observeUserHasNoExternalAccess :: Text -> IO (Either AwsClientError Bool)
  , deleteUser :: Text -> IO (Either AwsClientError ())
  , createRole :: Text -> Text -> Natural -> IO (Either AwsClientError ())
  , createRoleWithTags :: Text -> Text -> Natural -> [IamTag] -> IO (Either AwsClientError ())
  , observeRole :: Text -> IO (Either AwsClientError IamRoleObservation)
  , listRoleTags :: Text -> IO (Either AwsClientError [IamTag])
  , updateRoleMaxSessionDuration :: Text -> Natural -> IO (Either AwsClientError ())
  , updateAssumeRolePolicy :: Text -> Text -> IO (Either AwsClientError ())
  , putRoleInlinePolicy :: Text -> Text -> Text -> IO (Either AwsClientError ())
  , observeRoleInlinePolicy
      :: Text
      -> Text
      -> IO (Either AwsClientError IamRolePolicyObservation)
  , deleteRoleInlinePolicy :: Text -> Text -> IO (Either AwsClientError ())
  , deleteRole :: Text -> IO (Either AwsClientError ())
  }

newIamClient :: CredentialHandle origin -> NativeAwsSender -> IamClient
newIamClient handle sender =
  IamClient
    { createUser = \name -> runCreateUser handle sender name []
    , createUserWithTags = runCreateUser handle sender
    , observeUser = runObserveUser handle sender
    , createAccessKey = runCreateAccessKey handle sender
    , listAccessKeys = runListAccessKeys handle sender
    , deleteAccessKey = runDeleteAccessKey handle sender
    , putUserInlinePolicy = runPutUserPolicy handle sender
    , observeUserInlinePolicy = runObserveUserPolicy handle sender
    , deleteUserInlinePolicy = runDeleteUserPolicy handle sender
    , listUserInlinePolicies = runListUserPolicies handle sender
    , tagUser = runTagUser handle sender
    , listUserTags = runListUserTags handle sender
    , observeUserHasNoExternalAccess = runObserveUserHasNoExternalAccess handle sender
    , deleteUser = runDeleteUser handle sender
    , createRole = \name trust seconds -> runCreateRole handle sender name trust seconds []
    , createRoleWithTags = runCreateRole handle sender
    , observeRole = runObserveRole handle sender
    , listRoleTags = runListRoleTags handle sender
    , updateRoleMaxSessionDuration = runUpdateRoleMaxSessionDuration handle sender
    , updateAssumeRolePolicy = runUpdateAssumeRolePolicy handle sender
    , putRoleInlinePolicy = runPutRolePolicy handle sender
    , observeRoleInlinePolicy = runObserveRolePolicy handle sender
    , deleteRoleInlinePolicy = runDeleteRolePolicy handle sender
    , deleteRole = runDeleteRole handle sender
    }

iamEndpoint :: AwsEndpoint
iamEndpoint = AwsEndpoint "https://iam.amazonaws.com" "iam.amazonaws.com"

-- | IAM is a global service and signs under AWS's fixed global-service region.
iamScope :: AwsScope
iamScope = AwsScope awsGlobalServiceRegion "iam"

iamListUsersAction :: Text
iamListUsersAction = "iam:ListUsers"

-- | Request a bounded IAM read using the assumed-role session. Only the API
-- result matters to the permissions probe, so no user records are decoded.
probeListUsersPermission
  :: SessionCredentialHandle -> NativeAwsSender -> IO (Either AwsClientError ())
probeListUsersPermission handle sender =
  fmap void $
    performAwsRequest
      sender
      ( \timestamp ->
          signIamForm handle timestamp [("Action", "ListUsers"), ("Version", "2010-05-08"), ("MaxItems", "1")]
      )
      iamListUsersAction
      Idempotent
      XmlErrorFormat

encodeCreateUserForm :: Text -> [(ByteString, ByteString)]
encodeCreateUserForm userName =
  [("Action", "CreateUser"), ("Version", "2010-05-08"), ("UserName", encodeUtf8 userName)]

encodeGetUserForm :: Text -> [(ByteString, ByteString)]
encodeGetUserForm userName =
  [("Action", "GetUser"), ("Version", "2010-05-08"), ("UserName", encodeUtf8 userName)]

encodeCreateAccessKeyForm :: Text -> [(ByteString, ByteString)]
encodeCreateAccessKeyForm userName =
  [("Action", "CreateAccessKey"), ("Version", "2010-05-08"), ("UserName", encodeUtf8 userName)]

-- | Ask for one more than IAM's documented two-key user bound.  A future
-- service-side drift therefore becomes an explicit over-bound inventory in
-- the Provisioner instead of a silently truncated response.
encodeListAccessKeysForm :: Text -> [(ByteString, ByteString)]
encodeListAccessKeysForm userName =
  [ ("Action", "ListAccessKeys")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("MaxItems", "3")
  ]

-- | Ask for one more than IAM's documented per-user inline-policy bound, so a
-- service-side drift becomes an explicit truncation refusal rather than a
-- silently short list the destroy would then read as "no policies left".
encodeListUserPoliciesForm :: Text -> [(ByteString, ByteString)]
encodeListUserPoliciesForm userName =
  [ ("Action", "ListUserPolicies")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("MaxItems", "101")
  ]

encodeDeleteAccessKeyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeDeleteAccessKeyForm userName accessKeyId =
  [ ("Action", "DeleteAccessKey")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("AccessKeyId", encodeUtf8 accessKeyId)
  ]

encodePutUserPolicyForm :: Text -> Text -> Text -> [(ByteString, ByteString)]
encodePutUserPolicyForm userName policyName policyDocument =
  [ ("Action", "PutUserPolicy")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("PolicyName", encodeUtf8 policyName)
  , ("PolicyDocument", encodeUtf8 policyDocument)
  ]

encodeGetUserPolicyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeGetUserPolicyForm userName policyName =
  [ ("Action", "GetUserPolicy")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("PolicyName", encodeUtf8 policyName)
  ]

encodeDeleteUserPolicyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeDeleteUserPolicyForm userName policyName =
  [ ("Action", "DeleteUserPolicy")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("PolicyName", encodeUtf8 policyName)
  ]

encodeDeleteUserForm :: Text -> [(ByteString, ByteString)]
encodeDeleteUserForm userName =
  [("Action", "DeleteUser"), ("Version", "2010-05-08"), ("UserName", encodeUtf8 userName)]

encodeTagUserForm :: Text -> [IamTag] -> [(ByteString, ByteString)]
encodeTagUserForm userName tags =
  [ ("Action", "TagUser")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  ]
    <> encodeTags tags

encodeTags :: [IamTag] -> [(ByteString, ByteString)]
encodeTags = concatMap encodeTag . zip [(1 :: Int) ..]
 where
  encodeTag (index, IamTag key value) =
    [ (member index "Key", encodeUtf8 key)
    , (member index "Value", encodeUtf8 value)
    ]
  member index field =
    BS8.pack ("Tags.member." <> show index <> "." <> field)

encodeListUserTagsForm :: Text -> [(ByteString, ByteString)]
encodeListUserTagsForm userName =
  [ ("Action", "ListUserTags")
  , ("Version", "2010-05-08")
  , ("UserName", encodeUtf8 userName)
  , ("MaxItems", "100")
  ]

encodeCreateRoleForm :: Text -> Text -> Natural -> [(ByteString, ByteString)]
encodeCreateRoleForm roleName trustPolicy maximumSeconds =
  [ ("Action", "CreateRole")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("AssumeRolePolicyDocument", encodeUtf8 trustPolicy)
  , ("MaxSessionDuration", BS8.pack (show maximumSeconds))
  ]

encodeGetRoleForm :: Text -> [(ByteString, ByteString)]
encodeGetRoleForm roleName =
  [("Action", "GetRole"), ("Version", "2010-05-08"), ("RoleName", encodeUtf8 roleName)]

encodeUpdateRoleMaxSessionDurationForm :: Text -> Natural -> [(ByteString, ByteString)]
encodeUpdateRoleMaxSessionDurationForm roleName maximumSeconds =
  [ ("Action", "UpdateRole")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("MaxSessionDuration", BS8.pack (show maximumSeconds))
  ]

encodeUpdateAssumeRolePolicyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeUpdateAssumeRolePolicyForm roleName trustPolicy =
  [ ("Action", "UpdateAssumeRolePolicy")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("PolicyDocument", encodeUtf8 trustPolicy)
  ]

encodePutRolePolicyForm :: Text -> Text -> Text -> [(ByteString, ByteString)]
encodePutRolePolicyForm roleName policyName policyDocument =
  [ ("Action", "PutRolePolicy")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("PolicyName", encodeUtf8 policyName)
  , ("PolicyDocument", encodeUtf8 policyDocument)
  ]

encodeGetRolePolicyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeGetRolePolicyForm roleName policyName =
  [ ("Action", "GetRolePolicy")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("PolicyName", encodeUtf8 policyName)
  ]

encodeDeleteRolePolicyForm :: Text -> Text -> [(ByteString, ByteString)]
encodeDeleteRolePolicyForm roleName policyName =
  [ ("Action", "DeleteRolePolicy")
  , ("Version", "2010-05-08")
  , ("RoleName", encodeUtf8 roleName)
  , ("PolicyName", encodeUtf8 policyName)
  ]

encodeDeleteRoleForm :: Text -> [(ByteString, ByteString)]
encodeDeleteRoleForm roleName =
  [("Action", "DeleteRole"), ("Version", "2010-05-08"), ("RoleName", encodeUtf8 roleName)]

signIamForm
  :: CredentialHandle origin -> AwsTimestamp -> [(ByteString, ByteString)] -> SignedHttpRequest
signIamForm handle ts pairs =
  buildSignedRequest
    (toSigV4Credentials handle)
    (credentialHandleSecurityToken handle)
    iamScope
    iamEndpoint
    ts
    "POST"
    "/"
    []
    (renderFormBody pairs)
    formContentType

parseCreateUserResponse :: ByteString -> Either String CreateUserResult
parseCreateUserResponse body = do
  user <- note "CreateUser: missing <User>" (extractFirst "<User>" "</User>" body)
  parseUser user

parseGetUserResponse :: ByteString -> Either String CreateUserResult
parseGetUserResponse body = do
  user <- note "GetUser: missing <User>" (extractFirst "<User>" "</User>" body)
  parseUser user

parseUser :: ByteString -> Either String CreateUserResult
parseUser user = do
  name <- elementText "UserName" user
  arn <- elementText "Arn" user
  userId <- elementText "UserId" user
  pure (CreateUserResult name arn userId)

parseCreateAccessKeyResponse :: ByteString -> Either String CreateAccessKeyResult
parseCreateAccessKeyResponse body = do
  accessKey <-
    note "CreateAccessKey: missing <AccessKey>" (extractFirst "<AccessKey>" "</AccessKey>" body)
  keyId <- elementText "AccessKeyId" accessKey
  secret <- elementBytes "SecretAccessKey" accessKey
  userName <- elementText "UserName" accessKey
  pure (CreateAccessKeyResult keyId (SecretString secret) userName)

parseListAccessKeysResponse :: ByteString -> Either String [AccessKeyMetadata]
parseListAccessKeysResponse body = do
  result <-
    note
      "ListAccessKeys: missing <ListAccessKeysResult>"
      (extractFirst "<ListAccessKeysResult>" "</ListAccessKeysResult>" body)
  truncated <- elementText "IsTruncated" result
  if truncated == "false"
    then traverse parseMetadata (extractAll "<member>" "</member>" result)
    else
      if truncated == "true"
        then Left "ListAccessKeys: bounded inventory was truncated"
        else Left "ListAccessKeys: invalid <IsTruncated> value"
 where
  parseMetadata member = do
    keyId <- elementText "AccessKeyId" member
    statusText <- elementText "Status" member
    status <- case statusText of
      "Active" -> Right AccessKeyActive
      "Inactive" -> Right AccessKeyInactive
      _ -> Left "ListAccessKeys: unsupported key status"
    pure AccessKeyMetadata {accessKeyMetadataId = keyId, accessKeyMetadataStatus = status}

-- | A truncated listing is refused rather than shortened: the destroy's whole
-- claim is that the principal owns no inline policy, and a short list is
-- exactly how that claim goes wrong.
parseListUserPoliciesResponse :: ByteString -> Either String [Text]
parseListUserPoliciesResponse body = do
  result <-
    note
      "ListUserPolicies: missing <ListUserPoliciesResult>"
      (extractFirst "<ListUserPoliciesResult>" "</ListUserPoliciesResult>" body)
  truncated <- elementText "IsTruncated" result
  case truncated of
    "false" -> do
      names <- note "ListUserPolicies: missing <PolicyNames>" (takeIamCollection "PolicyNames" result)
      policies <-
        note "ListUserPolicies: invalid inline-policy inventory" (parseIamMembers 101 nonemptyLeaf names)
      if length (nub policies) == length policies
        then Right policies
        else Left "ListUserPolicies: duplicate inline policy"
    "true" -> Left "ListUserPolicies: bounded inline-policy listing was truncated"
    _ -> Left "ListUserPolicies: invalid <IsTruncated> value"
 where
  nonemptyLeaf raw = do
    name <- parseIamLeaf raw
    guard (not (Text.null name))
    pure name

parseGetUserPolicyResponse :: ByteString -> Either String Text
parseGetUserPolicyResponse body = do
  result <-
    note
      "GetUserPolicy: missing <GetUserPolicyResult>"
      (extractFirst "<GetUserPolicyResult>" "</GetUserPolicyResult>" body)
  encodedDocument <- elementBytes "PolicyDocument" result
  pure (decodeUtf8 (urlDecode True encodedDocument))

parseListUserTagsResponse :: ByteString -> Either String [IamTag]
parseListUserTagsResponse = parseListIamTagsResponse "ListUserTags"

parseListRoleTagsResponse :: ByteString -> Either String [IamTag]
parseListRoleTagsResponse = parseListIamTagsResponse "ListRoleTags"

parseListIamTagsResponse :: ByteString -> ByteString -> Either String [IamTag]
parseListIamTagsResponse action body = do
  result <-
    note
      (label ++ ": missing result")
      (extractFirst ("<" <> resultTag <> ">") ("</" <> resultTag <> ">") body)
  truncated <- elementText "IsTruncated" result
  case truncated of
    "false" -> do
      tagBody <-
        note
          (label ++ ": missing tag inventory")
          (takeIamCollection "Tags" result)
      tags <- note (label ++ ": invalid tag inventory") (parseIamMembers 50 parseTag tagBody)
      if length (nub (map iamTagKey tags)) == length tags
        then Right tags
        else Left (label ++ ": invalid tag inventory")
    "true" -> Left (label ++ ": bounded tag inventory was truncated")
    _ -> Left (label ++ ": invalid <IsTruncated> value")
 where
  label = BS8.unpack action
  resultTag = action <> "Result"
  parseTag member =
    parseFields "Key" "Value" IamTag member <|> parseFields "Value" "Key" (flip IamTag) member
  parseFields firstName secondName combine input = do
    (firstField, secondField) <- takeIamElement firstName input
    (secondValue, rest) <- takeIamElement secondName secondField
    guard (BS8.all isSpace rest)
    tag <- combine <$> parseIamLeaf firstField <*> parseIamLeaf secondValue
    guard (not (Text.null (iamTagKey tag)))
    pure tag

parseIamMembers :: Int -> (ByteString -> Maybe value) -> ByteString -> Maybe [value]
parseIamMembers remaining parseMember input
  | ByteString.null content = Just []
  | remaining <= 0 = Nothing
  | otherwise = do
      (member, rest) <- takeIamElement "member" content
      (:) <$> parseMember member <*> parseIamMembers (remaining - 1) parseMember rest
 where
  content = BS8.dropWhile isSpace input

parseIamLeaf :: ByteString -> Maybe Text
parseIamLeaf raw = do
  guard (not (BS8.elem '<' raw))
  either (const Nothing) Just (decodeUtf8' (xmlUnescape raw))

-- Require an explicit, unique list wrapper even when it has no members.
takeIamCollection :: ByteString -> ByteString -> Maybe ByteString
takeIamCollection name input = do
  let prefix = "<" <> name
      (_, matching) = ByteString.breakSubstring prefix input
  (collection, rest) <- takeIamElement name matching
  guard (not (prefix `ByteString.isInfixOf` rest))
  pure collection

takeIamElement :: ByteString -> ByteString -> Maybe (ByteString, ByteString)
takeIamElement name input
  | Just rest <- ByteString.stripPrefix ("<" <> name <> "/>") content = Just ("", rest)
  | Just rest <- ByteString.stripPrefix ("<" <> name <> " />") content = Just ("", rest)
  | otherwise = do
      afterOpen <- ByteString.stripPrefix ("<" <> name <> ">") content
      let closing = "</" <> name <> ">"
          (bodyBytes, closeAndRest) = ByteString.breakSubstring closing afterOpen
      (bodyBytes,) <$> ByteString.stripPrefix closing closeAndRest
 where
  content = BS8.dropWhile isSpace input

parseGetRoleResponse :: ByteString -> Either String IamRoleObservation
parseGetRoleResponse body = do
  role <- note "GetRole: missing <Role>" (extractFirst "<Role>" "</Role>" body)
  roleName <- elementText "RoleName" role
  roleArn <- elementText "Arn" role
  encodedTrust <- elementBytes "AssumeRolePolicyDocument" role
  maximumSeconds <-
    traverse parseMaximumSeconds (extractFirst "<MaxSessionDuration>" "</MaxSessionDuration>" role)
  pure
    IamRolePresent
      { iamRoleName = roleName
      , iamRoleArn = roleArn
      , iamRoleAssumePolicyDocument = decodeUtf8 (urlDecode True encodedTrust)
      , iamRoleMaxSessionDuration = maximumSeconds
      }
 where
  parseMaximumSeconds encoded =
    case readMaybe (BS8.unpack encoded) of
      Just seconds | seconds >= 3600 && seconds <= 43200 -> Right seconds
      _ -> Left "GetRole: invalid MaxSessionDuration"

parseGetRolePolicyResponse :: ByteString -> Either String Text
parseGetRolePolicyResponse body = do
  result <-
    note
      "GetRolePolicy: missing <GetRolePolicyResult>"
      (extractFirst "<GetRolePolicyResult>" "</GetRolePolicyResult>" body)
  encodedDocument <- elementBytes "PolicyDocument" result
  pure (decodeUtf8 (urlDecode True encodedDocument))

runCreateUser
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> [IamTag]
  -> IO (Either AwsClientError CreateUserResult)
runCreateUser handle sender userName tags = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeCreateUserForm userName <> encodeTags tags))
      "iam:CreateUser"
      Idempotent
      XmlErrorFormat
  pure (raw >>= first AwsResponseParseFailure . parseCreateUserResponse)

runObserveUser
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError IamUserObservation)
runObserveUser handle sender userName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeGetUserForm userName))
      "iam:GetUser"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right IamUserAbsent
      | otherwise -> Left err
    Right body ->
      IamUserPresent
        <$> first AwsResponseParseFailure (parseGetUserResponse body)

runCreateAccessKey
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError CreateAccessKeyResult)
runCreateAccessKey handle sender userName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeCreateAccessKeyForm userName))
      "iam:CreateAccessKey"
      Mutating
      XmlErrorFormat
  pure $ case raw of
    Left err -> Left err
    Right body -> case parseCreateAccessKeyResponse body of
      Right result -> Right result
      Left parseError ->
        Left (AwsAmbiguousOutcome (AmbiguousLostResult "iam:CreateAccessKey" (lostSecretDetail parseError)))
 where
  lostSecretDetail parseError =
    "2xx received but the one-time secret could not be parsed; the access key WAS created and its "
      ++ "secret is unrecoverable — reconcile by listing and deleting the orphaned key for user "
      ++ show userName
      ++ ". "
      ++ parseError

runListAccessKeys
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError [AccessKeyMetadata])
runListAccessKeys handle sender userName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeListAccessKeysForm userName))
      "iam:ListAccessKeys"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right []
      | otherwise -> Left err
    Right body -> first AwsResponseParseFailure (parseListAccessKeysResponse body)

-- | What IAM's own evaluator decides for one action against one principal.
-- Anything other than an explicit allow is a refusal; the two denial forms are
-- kept apart because only an explicit deny is a statement the policy made.
data PolicyDecision
  = PolicyAllowed
  | PolicyImplicitDeny
  | PolicyExplicitDeny
  deriving (Eq, Show)

-- | One simulated evaluation of several actions against one resource: the
-- principal's policies are decided by IAM itself, so no generated secret is
-- ever used. The caller's own identity needs @iam:SimulatePrincipalPolicy@.
-- A throttled call is retried a few times with a pause, then reported as the
-- failure it is; it is never read as a decision.
simulatePrincipalPolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> [Text]
  -> IO (Either AwsClientError [(Text, PolicyDecision)])
simulatePrincipalPolicy = simulatePrincipalPolicyPausing 3000000

-- | The same, with the pause between throttled attempts (microseconds) given.
simulatePrincipalPolicyPausing
  :: Int
  -> CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> [Text]
  -> IO (Either AwsClientError [(Text, PolicyDecision)])
simulatePrincipalPolicyPausing pause handle sender principalArn resource actions = attempt (4 :: Int)
 where
  attempt retries = do
    raw <-
      performAwsRequest
        sender
        (\ts -> signIamForm handle ts (encodeSimulatePrincipalPolicyForm principalArn resource actions))
        "iam:SimulatePrincipalPolicy"
        Idempotent
        XmlErrorFormat
    case raw of
      Left err
        | retries > 0 && isThrottled err -> threadDelay pause >> attempt (retries - 1)
        | otherwise -> pure (Left err)
      Right body -> pure (first AwsResponseParseFailure (parseSimulatePrincipalPolicyResponse actions body))
  isThrottled err = case err of
    AwsServiceError fault -> awsFaultCode fault `elem` ["Throttling", "ThrottlingException"]
    _ -> False

-- | Several actions against one resource per call, each decision attributable
-- by its action name.
encodeSimulatePrincipalPolicyForm :: Text -> Text -> [Text] -> [(ByteString, ByteString)]
encodeSimulatePrincipalPolicyForm principalArn resource actions =
  [ ("Action", "SimulatePrincipalPolicy")
  , ("Version", "2010-05-08")
  , ("PolicySourceArn", encodeUtf8 principalArn)
  , ("ResourceArns.member.1", encodeUtf8 resource)
  ]
    <> [ (encodeUtf8 ("ActionNames.member." <> Text.pack (show index)), encodeUtf8 action)
       | (index, action) <- zip [1 :: Int ..] actions
       ]

-- | Exactly one result for each asked action and no other; a missing, extra,
-- repeated or unrecognised decision is a parse failure, never an assumed allow
-- or deny.
parseSimulatePrincipalPolicyResponse
  :: [Text] -> ByteString -> Either String [(Text, PolicyDecision)]
parseSimulatePrincipalPolicyResponse expected body = do
  _ <-
    note
      "SimulatePrincipalPolicy: missing <EvaluationResults>"
      (extractFirst "<EvaluationResults>" "</EvaluationResults>" body)
  let names = map decodeUtf8 (extractAll "<EvalActionName>" "</EvalActionName>" body)
      decisions = map decodeUtf8 (extractAll "<EvalDecision>" "</EvalDecision>" body)
  if length names /= length decisions || sort names /= sort expected || length names /= length expected
    then Left "SimulatePrincipalPolicy: the evaluated actions are not exactly the asked actions"
    else mapM decide (zip names decisions)
 where
  decide (name, decision)
    | decision == "allowed" = Right (name, PolicyAllowed)
    | decision == "implicitDeny" = Right (name, PolicyImplicitDeny)
    | decision == "explicitDeny" = Right (name, PolicyExplicitDeny)
    | otherwise = Left "SimulatePrincipalPolicy: unrecognised <EvalDecision>"

runListUserPolicies
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError [Text])
runListUserPolicies handle sender userName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeListUserPoliciesForm userName))
      "iam:ListUserPolicies"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right []
      | otherwise -> Left err
    Right body -> first AwsResponseParseFailure (parseListUserPoliciesResponse body)

-- | Prove that a user has neither attached managed policies nor group
-- membership. An unavailable or truncated inventory cannot prove isolation.
runObserveUserHasNoExternalAccess
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError Bool)
runObserveUserHasNoExternalAccess handle sender userName = do
  attached <- readMembership "ListAttachedUserPolicies" "AttachedPolicies"
  groups <- readMembership "ListGroupsForUser" "Groups"
  pure ((&&) <$> attached <*> groups)
 where
  readMembership operation collection = do
    response <-
      performAwsRequest
        sender
        ( \timestamp ->
            signIamForm
              handle
              timestamp
              [("Action", operation), ("Version", "2010-05-08"), ("UserName", encodeUtf8 userName)]
        )
        ("iam:" <> decodeUtf8 operation)
        Idempotent
        XmlErrorFormat
    pure (response >>= first AwsResponseParseFailure . parseMembership operation collection)

  parseMembership operation collection body = do
    let tag = operation <> "Result"
    result <-
      note
        "IAM membership response is missing its result"
        (extractFirst ("<" <> tag <> ">") ("</" <> tag <> ">") body)
    truncated <- elementText "IsTruncated" result
    unless (truncated == "false") (Left "IAM membership inventory is incomplete")
    members <-
      note "IAM membership response is missing its inventory" (takeIamCollection collection result)
    pure (ByteString.null (BS8.dropWhile isSpace members))

runDeleteAccessKey
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runDeleteAccessKey handle sender userName accessKeyId =
  runIdempotentVoidAllowNoSuchEntity
    handle
    sender
    "iam:DeleteAccessKey"
    (encodeDeleteAccessKeyForm userName accessKeyId)

runPutUserPolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runPutUserPolicy handle sender userName policyName policyDocument = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodePutUserPolicyForm userName policyName policyDocument))
      "iam:PutUserPolicy"
      Idempotent
      XmlErrorFormat
  pure (void raw)

runObserveUserPolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError IamUserPolicyObservation)
runObserveUserPolicy handle sender userName policyName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeGetUserPolicyForm userName policyName))
      "iam:GetUserPolicy"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right IamUserPolicyAbsent
      | otherwise -> Left err
    Right body ->
      IamUserPolicyPresent
        <$> first AwsResponseParseFailure (parseGetUserPolicyResponse body)

runDeleteUserPolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runDeleteUserPolicy handle sender userName policyName =
  runIdempotentVoidAllowNoSuchEntity
    handle
    sender
    "iam:DeleteUserPolicy"
    (encodeDeleteUserPolicyForm userName policyName)

runTagUser
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> [IamTag]
  -> IO (Either AwsClientError ())
runTagUser handle sender userName tags
  | null tags = pure (Right ())
  | otherwise = do
      raw <-
        performAwsRequest
          sender
          (\ts -> signIamForm handle ts (encodeTagUserForm userName tags))
          "iam:TagUser"
          Idempotent
          XmlErrorFormat
      pure (void raw)

runListUserTags
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError [IamTag])
runListUserTags handle sender userName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeListUserTagsForm userName))
      "iam:ListUserTags"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right []
      | otherwise -> Left err
    Right body -> first AwsResponseParseFailure (parseListUserTagsResponse body)

runListRoleTags
  :: CredentialHandle origin -> NativeAwsSender -> Text -> IO (Either AwsClientError [IamTag])
runListRoleTags handle sender roleName = do
  let form =
        [ ("Action", "ListRoleTags")
        , ("Version", "2010-05-08")
        , ("RoleName", encodeUtf8 roleName)
        , ("MaxItems", "100")
        ]
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts form)
      "iam:ListRoleTags"
      Idempotent
      XmlErrorFormat
  pure (raw >>= first AwsResponseParseFailure . parseListRoleTagsResponse)

runDeleteUser
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError ())
runDeleteUser handle sender userName =
  runIdempotentVoidAllowNoSuchEntity
    handle
    sender
    "iam:DeleteUser"
    (encodeDeleteUserForm userName)

runCreateRole
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> Natural
  -> [IamTag]
  -> IO (Either AwsClientError ())
runCreateRole handle sender roleName trustPolicy maximumSeconds tags = do
  raw <-
    performAwsRequest
      sender
      ( \ts ->
          signIamForm handle ts (encodeCreateRoleForm roleName trustPolicy maximumSeconds <> encodeTags tags)
      )
      "iam:CreateRole"
      Idempotent
      XmlErrorFormat
  pure (void raw)

runObserveRole
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError IamRoleObservation)
runObserveRole handle sender roleName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeGetRoleForm roleName))
      "iam:GetRole"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right IamRoleAbsent
      | otherwise -> Left err
    Right body -> first AwsResponseParseFailure (parseGetRoleResponse body)

runUpdateRoleMaxSessionDuration
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Natural
  -> IO (Either AwsClientError ())
runUpdateRoleMaxSessionDuration handle sender roleName maximumSeconds =
  fmap void $
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeUpdateRoleMaxSessionDurationForm roleName maximumSeconds))
      "iam:UpdateRole"
      Idempotent
      XmlErrorFormat

runUpdateAssumeRolePolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runUpdateAssumeRolePolicy handle sender roleName trustPolicy = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeUpdateAssumeRolePolicyForm roleName trustPolicy))
      "iam:UpdateAssumeRolePolicy"
      Idempotent
      XmlErrorFormat
  pure (void raw)

runPutRolePolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runPutRolePolicy handle sender roleName policyName policyDocument = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodePutRolePolicyForm roleName policyName policyDocument))
      "iam:PutRolePolicy"
      Idempotent
      XmlErrorFormat
  pure (void raw)

runObserveRolePolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError IamRolePolicyObservation)
runObserveRolePolicy handle sender roleName policyName = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts (encodeGetRolePolicyForm roleName policyName))
      "iam:GetRolePolicy"
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right IamRolePolicyAbsent
      | otherwise -> Left err
    Right body ->
      IamRolePolicyPresent
        <$> first AwsResponseParseFailure (parseGetRolePolicyResponse body)

runDeleteRolePolicy
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> Text
  -> IO (Either AwsClientError ())
runDeleteRolePolicy handle sender roleName policyName =
  runIdempotentVoidAllowNoSuchEntity
    handle
    sender
    "iam:DeleteRolePolicy"
    (encodeDeleteRolePolicyForm roleName policyName)

runDeleteRole
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> IO (Either AwsClientError ())
runDeleteRole handle sender roleName =
  runIdempotentVoidAllowNoSuchEntity
    handle
    sender
    "iam:DeleteRole"
    (encodeDeleteRoleForm roleName)

runIdempotentVoidAllowNoSuchEntity
  :: CredentialHandle origin
  -> NativeAwsSender
  -> Text
  -> [(ByteString, ByteString)]
  -> IO (Either AwsClientError ())
runIdempotentVoidAllowNoSuchEntity handle sender label form = do
  raw <-
    performAwsRequest
      sender
      (\ts -> signIamForm handle ts form)
      label
      Idempotent
      XmlErrorFormat
  pure $ case raw of
    Left err
      | isNoSuchEntity err -> Right ()
      | otherwise -> Left err
    Right _ -> Right ()

isNoSuchEntity :: AwsClientError -> Bool
isNoSuchEntity err = case err of
  AwsServiceError fault -> awsFaultCode fault == "NoSuchEntity"
  _ -> False

elementText :: String -> ByteString -> Either String Text
elementText name hay = decodeUtf8 <$> elementBytes name hay

elementBytes :: String -> ByteString -> Either String ByteString
elementBytes name hay =
  note
    ("IAM: missing <" ++ name ++ ">")
    (extractFirst (BS8.pack ("<" ++ name ++ ">")) (BS8.pack ("</" ++ name ++ ">")) hay)

note :: String -> Maybe a -> Either String a
note message = maybe (Left message) Right
