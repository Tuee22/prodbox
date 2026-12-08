{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | One retained local operation under the accepted application configuration.
module Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformRequest (..)
  , LocalPlatformResourceBinding (..)
  , LocalRemovalTarget (..)
  , localRemovalTargetName
  , localRemovalBindingNames
  , RegistryRestartTarget (..)
  , LocalPlatformJournal (..)
  , LocalPlatformReadBack (..)
  , localPlatformRequestEffectDigest
  , localPlatformJournalOperation
  , localPlatformJournalSequence
  , localPlatformClient
  , localPlatformRequestDigest
  , localPlatformRequestCurrent
  , localPlatformRequestIsMaintenance
  , localPlatformReadBackMatches
  ) where

import Codec.Serialise (Serialise, serialise)
import Data.ByteString.Lazy qualified as Lazy
import Data.Char (isAsciiLower, isDigit)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as Text
import GHC.Generics (Generic)
import Numeric.Natural (Natural)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.DeploymentScope (validRootGeneration)
import Prodbox.Config.RetainedArtifacts (isCanonicalSha256Digest)
import Prodbox.ControlPlane.CallerPrincipal (CallerPrincipal, callerPrincipalText)
import Prodbox.ControlPlane.Coordinate (AuthorityScope, authorityScopeText)
import Prodbox.Lifecycle.Authority.ClientRegistry (ClientSubmissionKey)
import Prodbox.Lifecycle.Authority.Config
  ( ConfigDigest
  , ConfigGeneration
  , ConfigSchemaVersion (..)
  , ConfigState (..)
  , InForceConfig (..)
  )
import Prodbox.Lifecycle.Authority.Submission
  ( ClientId (..)
  , ClientSequence (..)
  , OperationId (operationIdSequence)
  , RequestDigest (..)
  )

data LocalRemovalTarget = RemoveLocalRedis | RemoveLocalWebsocket
  deriving stock (Eq, Show)

localRemovalTargetName :: LocalRemovalTarget -> Text
localRemovalTargetName target = case target of
  RemoveLocalRedis -> "redis"
  RemoveLocalWebsocket -> "websocket"

localRemovalBindingNames :: LocalRemovalTarget -> [Text]
localRemovalBindingNames target = case target of
  RemoveLocalRedis -> ["namespace", "deployment", "service"]
  RemoveLocalWebsocket ->
    [ "namespace"
    , "identity-namespace"
    , "vault-namespace"
    , "http-route"
    , "oidc-route"
    , "jwt-policy"
    , "deployment"
    , "service"
    , "identity-grant"
    , "vault-ingress"
    , "network-policy"
    , "config"
    , "service-account"
    ]

data LocalPlatformRequest
  = LocalPlatformRequest
      { localPlatformAuthority :: !Text
      , localPlatformRootGeneration :: !Text
      , localPlatformNodeId :: !Text
      , localPlatformAuthoredDigest :: !Text
      , localPlatformConfigGeneration :: !ConfigGeneration
      , localPlatformConfigDigest :: !ConfigDigest
      }
  | LocalPlatformDeleteRequest
      { localPlatformAuthority :: !Text
      , localPlatformRootGeneration :: !Text
      , localPlatformNodeId :: !Text
      , localPlatformAuthoredDigest :: !Text
      , localPlatformConfigGeneration :: !ConfigGeneration
      , localPlatformConfigDigest :: !ConfigDigest
      , localPlatformRemovalComponent :: !Text
      , localPlatformRemovalAuthoredDigest :: !Text
      , localPlatformRemovalResources :: ![LocalPlatformResourceBinding]
      }
  | LocalPlatformRegistryRestartRequest
      { localPlatformAuthority :: !Text
      , localPlatformRootGeneration :: !Text
      , localPlatformNodeId :: !Text
      , localPlatformAuthoredDigest :: !Text
      , localPlatformConfigGeneration :: !ConfigGeneration
      , localPlatformConfigDigest :: !ConfigDigest
      , localPlatformRegistryRestartTarget :: !RegistryRestartTarget
      }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data LocalPlatformResourceBinding = LocalPlatformResourceBinding
  { localPlatformResourceName :: !Text
  , localPlatformResourceUid :: !(Maybe Text)
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data RegistryRestartTarget = RegistryRestartTarget
  { registryRestartNamespaceUid :: !Text
  , registryRestartServiceUid :: !Text
  , registryRestartDeploymentUid :: !Text
  , registryRestartPodName :: !Text
  , registryRestartPodUid :: !Text
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data LocalPlatformReadBack = LocalPlatformReadBack
  { observedLocalPlatformNodeId :: !Text
  , observedLocalPlatformAuthoredDigest :: !Text
  , observedLocalPlatformResourcesDigest :: !Text
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data LocalPlatformJournal
  = LocalPlatformPending !OperationId !ClientSubmissionKey !LocalPlatformRequest
  | LocalPlatformSettled !OperationId !ClientSubmissionKey !LocalPlatformRequest !LocalPlatformReadBack
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

localPlatformJournalOperation :: LocalPlatformJournal -> OperationId
localPlatformJournalOperation journal = case journal of
  LocalPlatformPending operation _ _ -> operation
  LocalPlatformSettled operation _ _ _ -> operation

localPlatformJournalSequence :: Maybe LocalPlatformJournal -> Natural
localPlatformJournalSequence = maybe 0 sequenceValue
 where
  sequenceValue journal = case operationIdSequence (localPlatformJournalOperation journal) of
    ClientSequence sequenceNumber -> sequenceNumber

localPlatformClient :: CallerPrincipal -> ClientId
localPlatformClient = ClientId . ("local-platform:" <>) . callerPrincipalText

localPlatformRequestEffectDigest :: LocalPlatformRequest -> Text
localPlatformRequestEffectDigest request = case request of
  LocalPlatformRequest {} -> localPlatformAuthoredDigest request
  LocalPlatformDeleteRequest {localPlatformRemovalAuthoredDigest = next} -> next
  LocalPlatformRegistryRestartRequest {} -> localPlatformAuthoredDigest request

localPlatformRequestIsMaintenance :: LocalPlatformRequest -> Bool
localPlatformRequestIsMaintenance request = case request of
  LocalPlatformRequest {} -> False
  LocalPlatformDeleteRequest {} -> True
  LocalPlatformRegistryRestartRequest {} -> True

localPlatformRequestDigest :: LocalPlatformRequest -> RequestDigest
localPlatformRequestDigest request =
  RequestDigest
    (Text.decodeUtf8 (hexSha256 ("prodbox-local-platform-v1\0" <> Lazy.toStrict (serialise request))))

localPlatformRequestCurrent :: AuthorityScope -> ConfigState -> LocalPlatformRequest -> Bool
localPlatformRequestCurrent authority current request =
  localPlatformAuthority request == authorityScopeText authority
    && validRootGeneration (Text.unpack (localPlatformRootGeneration request))
    && validDigest (localPlatformNodeId request)
    && validDigest (localPlatformAuthoredDigest request)
    && validAction
    && case current of
      ConfigUnseeded -> False
      ConfigInForce accepted ->
        inForceSchema accepted == ConfigSchemaVersion 2
          && inForceGeneration accepted == localPlatformConfigGeneration request
          && inForceDigest accepted == localPlatformConfigDigest request
 where
  validAction = case request of
    LocalPlatformRequest {} -> True
    LocalPlatformDeleteRequest
      { localPlatformRemovalComponent = component
      , localPlatformRemovalAuthoredDigest = next
      , localPlatformRemovalResources = bindings
      } ->
        validDigest next
          && next /= localPlatformAuthoredDigest request
          && any (matchesRemoval targetNames component) [RemoveLocalRedis, RemoveLocalWebsocket]
          && all (maybe True validResourceUid . localPlatformResourceUid) bindings
       where
        targetNames = map localPlatformResourceName bindings
    LocalPlatformRegistryRestartRequest {localPlatformRegistryRestartTarget = target} ->
      Text.isPrefixOf "registry-" (registryRestartPodName target)
        && all
          validResourceUid
          [ registryRestartNamespaceUid target
          , registryRestartServiceUid target
          , registryRestartDeploymentUid target
          , registryRestartPodName target
          , registryRestartPodUid target
          ]
  validResourceUid uid =
    Text.length uid > 0
      && Text.length uid <= 63
      && Text.all (\c -> isAsciiLower c || (isDigit c && c <= '9') || c == '-') uid
  matchesRemoval names component target =
    component == localRemovalTargetName target && names == localRemovalBindingNames target

localPlatformReadBackMatches :: LocalPlatformRequest -> LocalPlatformReadBack -> Bool
localPlatformReadBackMatches request observed =
  observedLocalPlatformNodeId observed == localPlatformNodeId request
    && observedLocalPlatformAuthoredDigest observed == localPlatformRequestEffectDigest request
    && validDigest (observedLocalPlatformResourcesDigest observed)

validDigest :: Text -> Bool
validDigest = isCanonicalSha256Digest . ("sha256:" ++) . Text.unpack
