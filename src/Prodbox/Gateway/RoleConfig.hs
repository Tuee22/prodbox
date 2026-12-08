{-# LANGUAGE OverloadedStrings #-}

-- | The local Gateway role's mounted, non-secret configuration.
module Prodbox.Gateway.RoleConfig
  ( localGatewayNodeId
  , localGatewayRoleConfig
  , localGatewayChartValues
  , renderGatewayRoleConfig
  , publishLocalGatewayRoleConfig
  ) where

import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (Value, object, (.=))
import Data.Maybe (fromMaybe)
import Data.Text (Text)
import Data.Text qualified as Text
import Dhall qualified
import Dhall.Core qualified as Core
import Prodbox.Capacity.Config qualified as Capacity
import Prodbox.Capacity.RuntimeMemory (runtimeMemoryRtsArguments)
import Prodbox.Cluster.Topology (mkSingleMachineKindTopology, renderTopologyError)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Config.LocalPlatformSpec
  ( localPlatformAuthored
  , localPlatformBootstrap
  , localPlatformComponents
  , readLocalPlatformSpec
  )
import Prodbox.Config.SelectedDhall
  ( SelectedDhallPublication (SelectedDhallPublished)
  , publishNewSelectedDhall
  , readSelectedDhall
  )
import Prodbox.Config.Tier0 qualified as Tier0
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.PlatformCatalog (PlatformComponent (PlatformMinio), componentNamespace)
import Prodbox.ControlPlane.ListenPort (controlPlaneClusterServiceUrlText, controlPlaneListenPort)
import Prodbox.Gateway.ChartStatics (gatewayChartStaticsPortsValue)
import Prodbox.Gateway.Routes (kubeletProbeRoutePattern, readyzProbeRoute)
import Prodbox.Gateway.Settings
  ( DaemonBootDhall (..)
  , DaemonConfigDhall (..)
  , DaemonLiveDhall (..)
  , EventKeyDhall (..)
  , LifecycleAuthorityDhall (..)
  , MinioCredsDhall (..)
  , VaultKubernetesAuthDhall (..)
  , toDaemonConfigPreVault
  )
import Prodbox.Gateway.Types (supportedDaemonConfigSchemaVersion)
import Prodbox.Lib.ChartPlatform (chartResourcesValue)
import Prodbox.Lifecycle.Authority.ChartStatics
  ( lifecycleAuthorityChartStatics
  , lifecycleAuthorityStaticNamespace
  )
import Prodbox.Settings.SecretRef (SecretRef (SecretRefVault), VaultSecretRef (..))
import System.Directory (makeAbsolute)
import System.FilePath ((</>))

localGatewayNodeId :: Text
localGatewayNodeId = "node-a"

localGatewayVaultAddress :: Text
localGatewayVaultAddress = "http://vault." <> Text.pack managementNamespace <> ".svc.cluster.local:8200"

-- | The selected deployment owns the Authority endpoint. Optional application
-- object access uses its own service and the Gateway's scoped Vault reference.
localGatewayRoleConfig :: BootstrapProjection -> Maybe Text -> DaemonConfigDhall
localGatewayRoleConfig projection objectEndpoint =
  DaemonConfigDhall
    { schemaVersion = fromIntegral supportedDaemonConfigSchemaVersion
    , vault =
        Just
          VaultKubernetesAuthDhall
            { address = localGatewayVaultAddress
            , auth_path = "kubernetes"
            , role = "local-gateway"
            , service_account_token_file = Just "/var/run/secrets/kubernetes.io/serviceaccount/token"
            }
    , boot =
        DaemonBootDhall
          { node_id = localGatewayNodeId
          , cert_file = "/tls/tls.crt"
          , key_file = "/tls/tls.key"
          , ca_file = "/ca/ca.crt"
          , orders_file = "/etc/gateway/orders.dhall"
          , event_keys =
              [ EventKeyDhall
                  localGatewayNodeId
                  (reference ("gateway/gateway/" <> localGatewayNodeId <> "/event-key") "key")
              ]
          , lifecycle_authority =
              Just
                LifecycleAuthorityDhall
                  { authority_scope = Text.pack (scopeKindName (bootstrapScope projection))
                  , endpoint =
                      controlPlaneClusterServiceUrlText
                        "lifecycle-authority"
                        (lifecycleAuthorityStaticNamespace lifecycleAuthorityChartStatics)
                  }
          , dns_write_gate = Nothing
          , aws_creds = Nothing
          , minio_creds =
              MinioCredsDhall (objectReference "minio_access_key") (objectReference "minio_secret_key")
                <$ objectEndpoint
          , minio_endpoint_url = objectEndpoint
          }
    , live =
        DaemonLiveDhall
          { heartbeat_interval_seconds = 1
          , reconnect_interval_seconds = 1
          , sync_interval_seconds = 5
          , max_clock_skew_seconds = 10
          , drain_deadline_seconds = Just 30
          , log_level = Just "info"
          }
    }
 where
  reference path field = SecretRefVault (VaultSecretRef "secret" path field)
  objectReference = reference "gateway/gateway/minio"

renderGatewayRoleConfig :: DaemonConfigDhall -> Text
renderGatewayRoleConfig = (<> "\n") . Core.pretty . Core.denote . Dhall.embed Dhall.inject

localGatewayChartValues
  :: BootstrapProjection -> [PlatformComponent] -> String -> Either String Value
localGatewayChartValues projection selection image = do
  topology <- either (Left . renderTopologyError) Right (mkSingleMachineKindTopology clusterId)
  let base = Tier0.defaultDaemonProjectConfig
      parameters = (Tier0.parameters base) {Tier0.cluster_topology = topology}
      capacity = Tier0.capacity parameters
      tier0 =
        base
          { Tier0.parameters = parameters
          , Tier0.context =
              Tier0.defaultDaemonContext
                { Tier0.cluster_id = clusterId
                , Tier0.vault_address = localGatewayVaultAddress
                , Tier0.minio_endpoint = fromMaybe "" objectEndpoint
                , Tier0.capabilities = [Tier0.VaultAuth]
                }
          }
  memory <- Capacity.runtimeMemoryPlanForProfile capacity "gateway"
  resources <- chartResourcesValue (Capacity.resource_plan capacity) "gateway"
  pure $
    object $
      [ "localRoleConfig" .= renderGatewayRoleConfig (localGatewayRoleConfig projection objectEndpoint)
      , "localVaultNamespace" .= managementNamespace
      , "localObjectNamespace" .= maybe "" (const (componentNamespace PlatformMinio)) objectEndpoint
      , "localAuthorityNamespace" .= lifecycleAuthorityStaticNamespace lifecycleAuthorityChartStatics
      , "localAuthorityPort" .= controlPlaneListenPort
      , "tier0" .= object ["prodboxDhall" .= Tier0.renderProjectConfigDhall tier0]
      , "ports" .= gatewayChartStaticsPortsValue
      , "image" .= object ["reference" .= image, "pullPolicy" .= ("IfNotPresent" :: Text)]
      , "nodes" .= object ["rankedIds" .= [localGatewayNodeId]]
      , "serviceAccount" .= object ["name" .= ("prodbox-local-gateway" :: Text)]
      , "externalCallers" .= object ["serviceAccounts" .= ([] :: [Text])]
      , "runtime" .= object ["rtsArguments" .= runtimeMemoryRtsArguments memory]
      , "rbac" .= object ["targetNamespaces" .= ([] :: [Text])]
      , "resources" .= resources
      , "resourceGuardrails" .= object ["enabled" .= False]
      ]
        ++ [ "probes" .= object ["readiness" .= object ["path" .= kubeletProbeRoutePattern readyzProbeRoute]]
           | Just _ <- [objectEndpoint]
           ]
 where
  clusterId = Text.pack (scopeKindName (bootstrapScope projection))
  objectEndpoint = localGatewayObjectEndpoint selection

localGatewayObjectEndpoint :: [PlatformComponent] -> Maybe Text
localGatewayObjectEndpoint selection
  | PlatformMinio `elem` selection =
      Just ("http://minio." <> Text.pack (componentNamespace PlatformMinio) <> ".svc.cluster.local:9000")
  | otherwise = Nothing

-- | Validate that the authored source belongs to the same retained root before
-- exclusively publishing the operator's explicit destination.
publishLocalGatewayRoleConfig :: FilePath -> FilePath -> Maybe String -> IO (Either String ())
publishLocalGatewayRoleConfig selected destination requestedNode = runExceptT $ do
  unless (maybe True ((== localGatewayNodeId) . Text.pack) requestedNode) $
    throwE "the requested Gateway node is outside the selected local topology"
  selectedPath <- liftIO (makeAbsolute selected)
  spec <- ExceptT (either (Left . show) Right <$> readLocalPlatformSpec selectedPath)
  let projection = localPlatformBootstrap spec
      authored = localPlatformAuthored spec
  unless (selectedPath == scopeRoot (bootstrapScope projection) </> "config" </> "prodbox.dhall") $
    throwE "select the retained deployment's config/prodbox.dhall for Gateway configuration"
  let config = localGatewayRoleConfig projection (localGatewayObjectEndpoint (localPlatformComponents spec))
      contents = renderGatewayRoleConfig config
  _ <- except (toDaemonConfigPreVault config)
  acquired <- liftIO $ withKindLease projection $ \rootCurrent -> runExceptT $ do
    current <- liftIO rootCurrent
    selectedAgain <- liftIO (readSelectedDhall selectedPath)
    unless (current && selectedAgain == Right authored) $
      throwE "the selected Gateway specification changed before publication"
    published <- liftIO (publishNewSelectedDhall destination contents)
    unless (published == SelectedDhallPublished) $
      throwE ("Gateway configuration publication refused " ++ show published)
    verified <- liftIO (readSelectedDhall destination)
    closingSource <- liftIO (readSelectedDhall selectedPath)
    stillBound <- liftIO rootCurrent
    unless (verified == Right contents && closingSource == Right authored && stillBound) $
      throwE "Gateway configuration publication could not be confirmed"
  case acquired of
    Right (KindLeaseCompleted result) -> except result
    other -> throwE ("Gateway configuration scope is unconfirmed " ++ show other)
