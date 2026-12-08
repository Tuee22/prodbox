{-# LANGUAGE OverloadedStrings #-}

-- | Native operator observation and permit-bound quota reconciliation for
-- the delivered S3 family.
module Prodbox.Control.ScopeStorageQuota
  ( inspectScopeStorageQuota
  , runScopeStorageQuotaRequest
  )
where

import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (Value, object, (.=))
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Data.Time.Clock.POSIX (getPOSIXTime)
import Numeric.Natural (Natural)
import Prodbox.Aws.CredentialHandle (BaseCredentialHandle, baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.ServiceQuotas
  ( RequestStatus (..)
  , RequestedQuotaChange (..)
  , RequestedQuotaChangeHistoryItem (..)
  , ServiceQuotaValue (..)
  , ServiceQuotasClient (..)
  , getServiceQuotaWithDefault
  , newServiceQuotasClient
  , storageCanaryQuotaCode
  , storageCanaryQuotaRegion
  , storageCanaryQuotaService
  )
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage (..)
  , runtimeImageNodeReference
  )
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.ControlPlane.AdminActionClient (AdminActionClient, observeAdminActionClient)
import Prodbox.ControlPlane.ListenPort (controlPlaneClusterServiceUrlText, controlPlaneListenPort)
import Prodbox.Lifecycle.AdminAction.Authority (AdminActionPrepareRequest (..))
import Prodbox.Lifecycle.AdminAction.Coordinator (coordinateAdminAction)
import Prodbox.Lifecycle.AdminAction.KubernetesJob
  ( AdminActionJobConnection (..)
  , adminActionKubernetesBoundary
  )
import Prodbox.Lifecycle.AdminAction.Protocol
  ( AdminActionExecutionState (..)
  , AdminActionPlan (AdminReconcileQuotaPlanAction)
  , AdminActionReadBack (AdminReconcileQuotaReadBack)
  , AdminActionReceipt
  , AdminQuotaItemReadBack (..)
  , AdminQuotaRequest (..)
  , adminActionPermitDeadline
  , adminActionPermitImageDigest
  , adminActionPermitPlan
  , adminActionReceiptReadBack
  , signedAdminActionPermitCore
  )
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros, authorityTimeMicros)
import Prodbox.Settings (Credentials (region))

inspectScopeStorageQuota :: Text -> Text -> Credentials -> IO (Either String Value)
inspectScopeStorageQuota scope account credentials = runExceptT $ do
  handle <- except (quotaHandle credentials)
  (quota, source) <-
    ExceptT $
      first (const "the S3 quota could not be observed")
        <$> getServiceQuotaWithDefault handle httpSend storageCanaryQuotaService storageCanaryQuotaCode
  requested <-
    ExceptT $
      first (const "the S3 quota request history could not be observed")
        <$> listRequestedServiceQuotaChangeHistoryByQuota
          (newServiceQuotasClient handle httpSend)
          storageCanaryQuotaService
          storageCanaryQuotaCode
  pure $
    object
      [ "scope" .= scope
      , "account" .= account
      , "quota_region" .= storageCanaryQuotaRegion
      , "quota_code" .= storageCanaryQuotaCode
      , "current" .= serviceQuotaValue quota
      , "source" .= source
      , "requests" .= map renderRequest requested
      ]
 where
  renderRequest item =
    object
      [ "id" .= requestedHistoryId item
      , "desired" .= requestedHistoryDesiredValue item
      , "status" .= show (requestedHistoryStatus item)
      ]

runScopeStorageQuotaRequest
  :: AdminActionClient IO
  -> [(String, String)]
  -> FilePath
  -> PublishedRuntimeImage
  -> Text
  -> Text
  -> Text
  -> Natural
  -> Credentials
  -> IO (Either String Value)
runScopeStorageQuotaRequest client environment root published scope generation account desired credentials =
  runExceptT $ do
    unless
      (desired >= 1 && desired <= 1000000)
      (throwE "the S3 bucket quota must be between 1 and 1000000")
    now <- liftIO (authorityTimeFromMicros . floor . (* 1000000) <$> getPOSIXTime)
    let plan = AdminReconcileQuotaPlanAction [request]
        image = Text.pack (publishedManifestDigest published)
        operationId = "s3-quota-" <> account <> "-" <> operationFingerprint
        newPrepare =
          AdminActionPrepareRequest operationId plan (authorityTimeMicros now + 240000000) image
        retainedPrepare core = do
          unless
            (adminActionPermitPlan core == plan && adminActionPermitImageDigest core == image)
            (throwE "the quota operation is bound to a different plan or retained runtime image")
          pure
            newPrepare {adminActionPrepareDeadlineMicros = authorityTimeMicros (adminActionPermitDeadline core)}
    state <- ExceptT (first show <$> observeAdminActionClient client operationId)
    receipt <- case state of
      AdminActionExecutionCompleted permit completed -> do
        unless
          (adminActionPermitPlan (signedAdminActionPermitCore permit) == plan)
          (throwE "the completed quota operation belongs to another plan")
        pure completed
      _ -> do
        prepare <- case state of
          AdminActionExecutionPrepared core _ -> retainedPrepare core
          AdminActionExecutionAuthorized permit -> retainedPrepare (signedAdminActionPermitCore permit)
          _ -> pure newPrepare
        unless
          (authorityTimeMicros now < adminActionPrepareDeadlineMicros prepare)
          ( throwE
              ( "the pending quota permit expired; inspect its AWS request history using operation "
                  ++ Text.unpack operationId
              )
          )
        ExceptT (ensureQuotaRunner environment)
        ExceptT $
          first show
            <$> coordinateAdminAction
              client
              (adminActionKubernetesBoundary (AdminActionJobConnection (Just environment) root))
              now
              240
              (Text.pack (runtimeImageNodeReference (publishedManifestDigest published)))
              credentials
              prepare
    ExceptT (verifyQuotaReceipt credentials operationId desired receipt)
 where
  operationFingerprint =
    Text.take 32 . decodeUtf8 . hexSha256 . encodeUtf8 $
      Text.intercalate ":" [scope, generation, Text.pack (show desired)]
  request =
    AdminQuotaRequest
      scope
      (controlPlaneClusterServiceUrlText "lifecycle-authority" "lifecycle-authority")
      storageCanaryQuotaService
      storageCanaryQuotaCode
      storageCanaryQuotaRegion
      (Text.pack (show desired))

quotaHandle :: Credentials -> Either String BaseCredentialHandle
quotaHandle credentials =
  first (const "the scoped AWS credential could not sign quota observations") $
    baseCredentialHandleFromSettings credentials {region = storageCanaryQuotaRegion}

verifyQuotaReceipt
  :: Credentials -> Text -> Natural -> AdminActionReceipt -> IO (Either String Value)
verifyQuotaReceipt credentials operation desired receipt = runExceptT $ do
  handle <- except (quotaHandle credentials)
  let client = newServiceQuotasClient handle httpSend
  item <- case adminActionReceiptReadBack receipt of
    AdminReconcileQuotaReadBack [result]
      | adminQuotaServiceCode result == storageCanaryQuotaService
      , adminQuotaCode result == storageCanaryQuotaCode
      , adminQuotaRegion result == storageCanaryQuotaRegion
      , adminQuotaDesiredValue result == Text.pack (show desired) ->
          pure result
    _ -> throwE "the Authority quota receipt did not describe the selected quota"
  let identity = adminQuotaProviderRequestIdentity item
      render status =
        object ["operation" .= operation, "desired" .= desired, "request" .= identity, "status" .= status]
  if adminQuotaStatus item == "CURRENT_SATISFIED"
    then do
      current <-
        ExceptT $
          first (const "the applied S3 quota could not be independently read back")
            <$> getServiceQuota client storageCanaryQuotaService storageCanaryQuotaCode
      unless
        (serviceQuotaValue current >= fromIntegral desired)
        (throwE "the applied S3 quota is still below the requested value")
      pure (render ("CURRENT_SATISFIED" :: Text))
    else do
      requested <-
        ExceptT $
          first (const "the recorded S3 quota request could not be independently read back")
            <$> getRequestedServiceQuotaChange client identity
      unless
        (requestedChangeId requested == identity && requestedChangeStatus requested /= QuotaDenied)
        (throwE "the recorded S3 quota request was denied or did not match its independent read-back")
      pure (render (Text.pack (show (requestedChangeStatus requested))))

ensureQuotaRunner :: [(String, String)] -> IO (Either String ())
ensureQuotaRunner environment = do
  applied <-
    runWithEnvironment
      environment
      45
      "/usr/bin/kubectl"
      ["apply", "--filename=-", "--request-timeout=30s"]
      (encodeUtf8 quotaRunnerManifest)
  pure $ case applied of
    Right (0, _, _) -> Right ()
    _ -> Left "the selected control cluster did not confirm Admin Action runner setup"

quotaRunnerManifest :: Text
quotaRunnerManifest =
  Text.unlines
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: admin-action-runner}"
    , "---"
    , "apiVersion: v1"
    , "kind: ServiceAccount"
    , "metadata: {name: prodbox-admin-action-runner, namespace: admin-action-runner}"
    , "automountServiceAccountToken: false"
    , "---"
    , "apiVersion: v1"
    , "kind: ConfigMap"
    , "metadata: {name: prodbox-admin-action-runner, namespace: admin-action-runner}"
    , "data:"
    , "  vault.dhall: |"
    , "    \"http://vault." <> management <> ".svc.cluster.local:8200\""
    , "---"
    , "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: admin-action-vault-ingress, namespace: " <> management <> "}"
    , "spec:"
    , "  podSelector: {matchLabels: {app: vault}}"
    , "  policyTypes: [Ingress]"
    , "  ingress:"
    , "  - from:"
    , "    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: admin-action-runner}}"
    , "      podSelector: {matchLabels: {app.kubernetes.io/name: prodbox-admin-action-runner}}"
    , "    ports: [{protocol: TCP, port: 8200}]"
    , "---"
    , "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: admin-action-egress, namespace: admin-action-runner}"
    , "spec:"
    , "  podSelector: {matchLabels: {app.kubernetes.io/name: prodbox-admin-action-runner}}"
    , "  policyTypes: [Ingress, Egress]"
    , "  egress:"
    , "  - to: [{namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: kube-system}}}]"
    , "    ports: [{protocol: UDP, port: 53}, {protocol: TCP, port: 53}]"
    , "  - to:"
    , "    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: " <> management <> "}}"
    , "      podSelector: {matchLabels: {app: vault}}"
    , "    ports: [{protocol: TCP, port: 8200}]"
    , "  - to:"
    , "    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: lifecycle-authority}}"
    , "      podSelector: {matchLabels: {app.kubernetes.io/name: prodbox-lifecycle-authority}}"
    , "    ports: [{protocol: TCP, port: " <> Text.pack (show controlPlaneListenPort) <> "}]"
    , "  - to: [{ipBlock: {cidr: 0.0.0.0/0, except: [10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16]}}]"
    , "    ports: [{protocol: TCP, port: 443}]"
    ]
 where
  management = Text.pack managementNamespace
