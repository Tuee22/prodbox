{-# LANGUAGE OverloadedStrings #-}

-- | The effects that bring one platform component up on a selected kind control
-- plane (phase 6 tasks P06-T01 and P06-T03), and the ordered run over a selection.
-- Every effect is addressed to the selected deployment: its own kubeconfig, its own
-- Docker network and node, a private Helm home. Nothing reads an ambient
-- kubeconfig, Helm state or Docker context, and nothing here records a request in
-- the Authority; a caller that exposes this publicly owes that record first.
module Prodbox.Control.PlatformReconcile
  ( ReconcileContext (..)
  , PlatformReconcileFailure (..)
  , withScopedPlatformContext
  , reconcileComponent
  , reconcileSelection
  , publishComponentImages
  , runPlatformKubectl
  , verifyFixedReplicaDeployment
  ) where

import Control.Exception (IOException, try)
import Control.Monad (unless, void)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Aeson (Value, eitherDecodeStrict, withObject, (.!=), (.:), (.:?))
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.List (stripPrefix)
import Data.Text qualified as Text
import Numeric.Natural (Natural)
import Prodbox.Bootstrap.VaultManagementPod (vaultTagged)
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapKindPlan
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Config.KindPlan
  ( PublicationMapping (publicationNodePort)
  , kindPlanMappings
  , kindPlanRegistryMapping
  )
import Prodbox.Config.RetainedArtifacts (isCanonicalSha256Digest)
import Prodbox.Control.BrokerDeploy (ensureHostRuntimeImage, runtimeImageTag)
import Prodbox.Control.KindIntent
  ( KindIntentObservation (KindIntentMatches)
  , observeKindOwnerFamilyIntent
  )
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshotBound)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.PlatformCatalog
import Prodbox.Control.PlatformHelm (ensureChartArchive, helmUpgradeInstall)
import Prodbox.Control.PlatformImages
  ( ensurePinnedImage
  , observeRetainedPlatformImage
  , pinnedImageReference
  , platformAcquiredImageId
  )
import Prodbox.Control.PlatformRegistry
  ( loadImageIntoNode
  , nodeImageReference
  , platformRegistryManifest
  , platformRegistryNodePort
  , publishImage
  , verifyPublishedPlatformImage
  , verifyStoredPlatformImage
  )
import Prodbox.Control.PlatformRegistryMirror (configurePlatformRegistryMirror)
import Prodbox.Control.PlatformRetainedStorage (admitLocalPulsarStorage, admitStageHeadroom)
import Prodbox.Control.PlatformSelection (SelectionError, validateComponentSelection)
import Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage (publishedManifestDigest)
  , observedRegistryHostPort
  , publishRuntimeImage
  , runtimeImageNodeReference
  , runtimeImageTargetReference
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..), runWithEnvironment)
import Prodbox.Control.Status (observeNodeCaBindingUnderLease)
import Prodbox.Gateway.RoleConfig (localGatewayChartValues)
import Prodbox.Infra.BootstrapImageArchive
  ( BootstrapImageArchitecture (BootstrapImageAmd64)
  , BootstrapImageComponent (BootstrapMinioClient, BootstrapMinioServer)
  , bootstrapImageRepository
  , bootstrapImageTag
  )
import Prodbox.Infra.BootstrapImageSourceNative
  ( BootstrapSourceArtifact
  , BootstrapSourceEffects (..)
  , bootstrapSourceArtifactIdentity
  , bootstrapSourceArtifactReference
  , ensureBootstrapSourceArtifactsWith
  )
import Prodbox.Lib.ChartPlatform
  ( LocalApplicationEdge (..)
  , valuesForLocalKeycloak
  , valuesForLocalMinio
  , valuesForLocalRuntime
  , valuesForLocalVscode
  )
import Prodbox.PublicChartPins (publicChartPinFor)
import Prodbox.PublicImagePins (publicImagePinFor)
import Prodbox.Subprocess
  ( Subprocess (subprocessArguments, subprocessPath)
  , captureSubprocessBounded
  )
import Prodbox.Workload.Settings qualified as Workload
import System.FilePath ((</>))

-- | Everything an effect needs, all belonging to one selected deployment.
data ReconcileContext = ReconcileContext
  { ctxDockerSocket :: !FilePath
  , ctxImagesRoot :: !FilePath
  -- ^ Retained image archives.
  , ctxChartsRoot :: !FilePath
  -- ^ Retained chart archives.
  , ctxHelmHome :: !FilePath
  , ctxKubeconfig :: !FilePath
  , ctxNode :: !String
  -- ^ The kind node's container name.
  , ctxDockerNetwork :: !String
  -- ^ The Docker network the node is on (for the MetalLB pool).
  , ctxRegistryHostPort :: !Int
  -- ^ The host port that reaches the registry's node port.
  , ctxRegistryMirrorNode :: !(Maybe String)
  -- ^ A version 4 scope binds the mirror write to its exact observed node ID.
  , ctxKindIngress :: !(Maybe (PublicationMapping, PublicationMapping))
  , ctxBootstrap :: !(Maybe BootstrapProjection)
  , ctxPlatformSelection :: ![PlatformComponent]
  , ctxRuntimeReplicas :: ![(PlatformComponent, Natural)]
  , ctxRepoRoot :: !FilePath
  , ctxStagingTar :: !FilePath
  , ctxScopeRoot :: !FilePath
  -- ^ The deployment's retained root; the Keycloak administrator password lives here.
  , ctxScopeCurrent :: !(IO Bool)
  -- ^ Recheck the authored scope under the caller's lease before an effect.
  }

data PlatformReconcileFailure
  = PlatformSelectionRefused !SelectionError
  | PlatformComponentFailed !PlatformComponent !String
  deriving (Eq, Show)

-- | Bind one local interpreter to its admitted scope. The supplied check
-- belongs to the caller's retained operation and must remain live throughout
-- the callback. Older publications keep their original management bootstrap.
withScopedPlatformContext
  :: BootstrapProjection
  -> FilePath
  -> IO Bool
  -> (ReconcileContext -> IO (Either String value))
  -> IO (Either String value)
withScopedPlatformContext projection repoRoot stable action =
  case kindPlanRegistryMapping plan of
    Nothing -> runFor nodeName (root </> "control" </> "kubeconfig") Nothing
    Just _ -> do
      snapshot <- withKindKubeconfigSnapshotBound projection $ \config kubeconfig -> runExceptT $ do
        observed <-
          ExceptT
            ( dockerCall
                socket
                30
                ["inspect", "--type=container", "--format", "{{.Id}}", nodeName]
                ByteString.empty
            )
        node <- except $ case observed of
          (0, output, _) -> case lines output of
            [identifier] | isCanonicalSha256Digest ("sha256:" ++ identifier) -> Right identifier
            _ -> Left "the selected kind node did not report its exact ID"
          _ -> Left "the selected kind node is unobservable"
        observedIntent <- liftIO (observeKindOwnerFamilyIntent projection)
        owner <- case observedIntent of
          KindIntentMatches operation -> pure operation
          _ -> throwE "the selected kind node has no matching owner operation"
        bound <- liftIO (observeNodeCaBindingUnderLease projection owner node config stable)
        unless bound (throwE "the kind node and Kubernetes CA binding could not be verified")
        ExceptT (runFor node kubeconfig (Just node))
      pure (either (Left . ("the selected kubeconfig is unavailable: " ++) . show) id snapshot)
 where
  scope = bootstrapScope projection
  plan = bootstrapKindPlan projection
  root = scopeRoot scope
  network = scopeKindName scope
  nodeName = network ++ "-control-plane"
  socket = bootstrapRuntimeSocket projection
  runFor node kubeconfig mirror = runExceptT $ do
    current <- liftIO stable
    unless current (throwE "the selected scope changed")
    observed <-
      ExceptT
        (dockerCall socket 30 ["port", node, show platformRegistryNodePort ++ "/tcp"] ByteString.empty)
    case observed of
      (0, output, _)
        | Just port <- observedRegistryHostPort plan output ->
            ExceptT $
              action
                ReconcileContext
                  { ctxDockerSocket = socket
                  , ctxImagesRoot = repoRoot </> ".build" </> "platform-images-v1"
                  , ctxChartsRoot = repoRoot </> ".build" </> "platform-charts-v1"
                  , ctxHelmHome = root </> "helm-home"
                  , ctxKubeconfig = kubeconfig
                  , ctxNode = node
                  , ctxDockerNetwork = network
                  , ctxRegistryHostPort = port
                  , ctxRegistryMirrorNode = mirror
                  , ctxKindIngress = kindPlanMappings plan <$ mirror
                  , ctxBootstrap = projection <$ mirror
                  , ctxPlatformSelection = []
                  , ctxRuntimeReplicas = []
                  , ctxRepoRoot = repoRoot
                  , ctxStagingTar = root </> "platform-load.tar"
                  , ctxScopeRoot = root
                  , ctxScopeCurrent = stable
                  }
      _ -> throwE "the selected node's registry port is unobservable"

docker
  :: ReconcileContext
  -> Int
  -> [String]
  -> ByteString.ByteString
  -> IO (Either String (Int, String, String))
docker ctx seconds arguments input =
  withCurrentScope ctx (dockerCall (ctxDockerSocket ctx) seconds arguments input)

dockerCall
  :: FilePath
  -> Int
  -> [String]
  -> ByteString.ByteString
  -> IO (Either String (Int, String, String))
dockerCall socket seconds arguments =
  runWithEnvironment
    [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent"), ("DOCKER_CONFIG", "/nonexistent")]
    seconds
    "/usr/bin/docker"
    (["--host", "unix://" ++ socket] ++ arguments)

runPlatformKubectl
  :: ReconcileContext
  -> Int
  -> [String]
  -> ByteString.ByteString
  -> IO (Either String (Int, String, String))
runPlatformKubectl ctx seconds arguments input =
  withCurrentScope ctx $
    runWithEnvironment
      [("PATH", "/usr/bin:/bin")]
      seconds
      "/usr/bin/kubectl"
      ( [ "--kubeconfig"
        , ctxKubeconfig ctx
        , "--cache-dir"
        , ctxScopeRoot ctx </> "platform-kube-cache"
        , "--request-timeout=60s"
        ]
          ++ arguments
      )
      input

withCurrentScope :: ReconcileContext -> IO (Either String value) -> IO (Either String value)
withCurrentScope ctx action = do
  current <- ctxScopeCurrent ctx
  if current
    then action
    else pure (Left "the selected local platform scope or configuration changed")

step :: String -> Either String (Int, String, String) -> Either String ()
step name result = case result of
  Right (0, _, _) -> Right ()
  Right (_, out, err) -> Left (name ++ " failed: " ++ take 300 (err ++ out))
  Left failure -> Left (name ++ " failed: " ++ failure)

apply :: ReconcileContext -> String -> ByteString.ByteString -> IO (Either String ())
apply ctx name manifest = step ("apply " ++ name) <$> runPlatformKubectl ctx 120 ["apply", "-f", "-"] manifest

rollout :: ReconcileContext -> String -> String -> IO (Either String ())
rollout ctx namespace resource =
  step ("rollout " ++ resource)
    <$> runPlatformKubectl
      ctx
      480
      ["--namespace", namespace, "rollout", "status", resource, "--timeout=420s"]
      ByteString.empty

namespaceManifest :: String -> ByteString.ByteString
namespaceManifest namespace =
  BS8.pack
    ( "apiVersion: v1\nkind: Namespace\nmetadata: {name: "
        ++ namespace
        ++ ", labels: {prodbox.io/plane: platform}}\n"
    )

sequenceEffects :: [IO (Either String ())] -> IO (Either String ())
sequenceEffects [] = pure (Right ())
sequenceEffects (effect : rest) = do
  result <- effect
  either (pure . Left) (const (sequenceEffects rest)) result

-- | Verify the complete component image plan before acquiring or publishing
-- any image. Publish through the host port for the scoped node registry.
publishComponentImages :: ReconcileContext -> PlatformComponent -> IO (Either String ())
publishComponentImages ctx component =
  case componentImages component >>= traverse prepareImage of
    Left failure -> pure (Left failure)
    Right images -> sequenceEffects (map publishOne images)
 where
  prepareImage (source, mirrored) = do
    digest <- maybe (Left ("no pinned digest for " ++ source)) Right (publicImagePinFor source)
    void (pinnedImageReference source digest)
    path <-
      maybe (Left ("unexpected mirror host in " ++ mirrored)) Right (stripPrefix nodePrefix mirrored)
    pure ((source, digest), hostPrefix ++ path)
  nodePrefix = "127.0.0.1:" ++ show platformRegistryNodePort ++ "/"
  hostPrefix = "127.0.0.1:" ++ show (ctxRegistryHostPort ctx) ++ "/"

  -- The registry's host port can lag its rollout, so a failed push is retried.
  publishWithRetry attempts local target = do
    published <- publishImage (docker ctx) local target
    if serviceStepOk published || attempts <= 1
      then pure published
      else sleepSeconds 2 >> publishWithRetry (attempts - 1 :: Int) local target
  publishOne (sourcePin@(_, digest), target) = do
    retained <- withCurrentScope ctx (observeRetainedPlatformImage (ctxImagesRoot ctx) digest)
    case retained of
      Left failure -> pure (Left failure)
      Right Nothing -> acquireAndPublish sourcePin target
      Right (Just identifier) -> do
        existing <-
          withCurrentScope ctx $
            Right <$> verifyStoredPlatformImage (ctxRegistryHostPort ctx) target identifier
        case existing of
          Right (Right ()) -> pure (Right ())
          Right (Left _) -> acquireAndPublish sourcePin target
          Left failure -> pure (Left failure)
  acquireAndPublish sourcePin@(source, _) target = do
    acquired <-
      withCurrentScope ctx (ensurePinnedImage (ctxDockerSocket ctx) (ctxImagesRoot ctx) sourcePin)
    case acquired of
      Left failure -> pure (Left ("acquiring " ++ source ++ ": " ++ failure))
      Right image -> do
        published <- publishWithRetry (30 :: Int) (platformAcquiredImageId image) target
        if serviceStepOk published
          then do
            observed <-
              verifyPublishedPlatformImage (ctxRegistryHostPort ctx) target (platformAcquiredImageId image)
            pure $ case observed of
              Left failure -> Left ("registry read-back for " ++ target ++ " failed: " ++ show failure)
              Right () -> Right ()
          else pure (Left (serviceStepName published ++ ": " ++ serviceStepDetail published))

helmInstall
  :: ReconcileContext -> PlatformComponent -> String -> String -> Value -> IO (Either String ())
helmInstall ctx component chartReference release values = case publicChartPinFor chartReference of
  Nothing -> pure (Left ("no pinned chart for " ++ chartReference))
  Just pin -> do
    archive <- withCurrentScope ctx (ensureChartArchive (ctxChartsRoot ctx) pin)
    case archive of
      Left failure -> pure (Left failure)
      Right path -> do
        installed <-
          withCurrentScope ctx $
            helmUpgradeInstall
              (ctxHelmHome ctx)
              (ctxKubeconfig ctx)
              release
              (componentNamespace component)
              path
              values
              300
        pure (void installed)

-- | Bring one component up. Registry first on a fresh node: its image goes into the
-- node's containerd directly, since nothing can pull it from itself.
reconcileComponent :: ReconcileContext -> PlatformComponent -> IO (Either String ())
reconcileComponent ctx component =
  sequenceEffects
    [ admitStageHeadroom name (ctxScopeRoot ctx)
    , apply ctx (name ++ " namespace") (namespaceManifest namespace)
    , do
        nodes <-
          runPlatformKubectl
            ctx
            45
            [ "get"
            , "nodes"
            , "-o"
            , "jsonpath={range .items[*]}{.status.allocatable.cpu} {.status.allocatable.memory}{\"\\n\"}{end}"
            ]
            ByteString.empty
        let allocatable = case nodes of
              Right (0, output, _) -> parseAllocatable output
              _ -> Nothing
        apply ctx (name ++ " governance") (governanceManifestFor (fitNamespaceQuota allocatable) namespace)
    , awaitNamespaceQuota ctx namespace
    , reconcileComponentEffects ctx component
    ]
 where
  name = componentName component
  namespace = componentNamespace component

awaitNamespaceQuota :: ReconcileContext -> String -> IO (Either String ())
awaitNamespaceQuota ctx namespace =
  step ("observe " ++ namespace ++ " quota")
    <$> runPlatformKubectl
      ctx
      45
      [ "--namespace"
      , namespace
      , "wait"
      , "--for=jsonpath={.status.hard.pods}=" ++ show (quotaPods platformNamespaceQuota)
      , "resourcequota/platform-quota"
      , "--timeout=30s"
      ]
      ByteString.empty

-- | Workload effects after the namespace quota and default limits are in force.
reconcileComponentEffects :: ReconcileContext -> PlatformComponent -> IO (Either String ())
reconcileComponentEffects ctx component = case component of
  PlatformRegistry -> case publicImagePinFor "docker.io/library/registry:2" of
    Nothing -> pure (Left "no pinned digest for the registry image")
    Just digest -> do
      let source = "docker.io/library/registry:2"
      acquired <-
        withCurrentScope ctx (ensurePinnedImage (ctxDockerSocket ctx) (ctxImagesRoot ctx) (source, digest))
      case (acquired, nodeImageReference source digest) of
        (Left failure, _) -> pure (Left failure)
        (_, Left failure) -> pure (Left failure)
        (Right image, Right nodeRef) -> do
          loaded <-
            loadImageIntoNode
              (docker ctx)
              (ctxNode ctx)
              (ctxStagingTar ctx)
              (platformAcquiredImageId image)
              nodeRef
          if not (serviceStepOk loaded)
            then pure (Left ("loading the registry image: " ++ serviceStepDetail loaded))
            else
              sequenceEffects
                [ apply ctx "registry" (platformRegistryManifest nodeRef)
                , rollout ctx "platform-registry" "deployment/registry"
                , apply ctx "registry network policy" registryNetworkPolicyManifest
                , case ctxRegistryMirrorNode ctx of
                    Nothing -> pure (Right ())
                    Just node -> configurePlatformRegistryMirror (docker ctx) node (ctxDockerNetwork ctx)
                ]
  PlatformRedis ->
    sequenceEffects
      [ publishComponentImages ctx component
      , apply ctx "redis" (redisManifest "127.0.0.1:30080/prodbox/redis-mirror:7.4.2")
      , rollout ctx (componentNamespace component) "deployment/redis"
      , apply ctx "Redis network policy" redisNetworkPolicyManifest
      ]
  PlatformCertManager ->
    sequenceEffects
      [ viaHelm
      , apply
          ctx
          "cert-manager network policy"
          ( controlPlaneIngressPolicyManifest
              (componentNamespace component)
              "cert-manager-isolation"
              "{}"
              [9402, 10250]
          )
      ]
  PlatformEnvoyGateway ->
    sequenceEffects
      [ viaHelm
      , apply
          ctx
          "Envoy Gateway network policy"
          ( controlPlaneIngressPolicyManifest
              (componentNamespace component)
              "envoy-gateway-control-isolation"
              "{matchLabels: {control-plane: envoy-gateway}}"
              [8081, 9443, 18000, 18001, 18002, 19001]
          )
      , case ctxKindIngress ctx of
          Nothing -> pure (Right ())
          Just (http, https) -> reconcileKindEdge ctx http https
      ]
  PlatformPostgresOperator -> viaHelm
  PlatformMetalLb -> do
    pool <- poolFromNetwork
    case pool of
      Left failure -> pure (Left failure)
      Right range ->
        sequenceEffects
          [ viaHelm
          , apply
              ctx
              "MetalLB network policy"
              ( controlPlaneIngressPolicyManifest
                  (componentNamespace component)
                  "metallb-controller-isolation"
                  "{matchLabels: {app.kubernetes.io/component: controller}}"
                  [7472, 9443]
              )
          , poolApplied range
          ]
  PlatformPulsar ->
    sequenceEffects
      [ publishComponentImages ctx component
      , withCurrentScope ctx (admitLocalPulsarStorage (ctxScopeRoot ctx))
      , apply ctx "Pulsar network policy" (pulsarNetworkPolicyManifest (componentNamespace component))
      , apply ctx "pulsar volumes" (pulsarRetainedVolumes (componentNamespace component))
      , apply ctx "pulsar" (pulsarManifest (componentNamespace component) retainedStorageClass)
      , rollout ctx (componentNamespace component) "statefulset/zookeeper"
      , rollout ctx (componentNamespace component) "statefulset/bookie"
      , rollout ctx (componentNamespace component) "statefulset/pulsar-broker"
      ]
  PlatformKeycloak -> reconcileKeycloak ctx component
  PlatformGateway -> reconcileLocalGateway ctx
  PlatformMinio -> reconcileApplicationMinio ctx
  PlatformApi -> reconcileLocalRuntime ctx PlatformApi Workload.Api
  PlatformWebsocket -> reconcileLocalRuntime ctx PlatformWebsocket Workload.Websocket
  PlatformVscode -> reconcileLocalVscode ctx
 where
  viaHelm = case componentHelm component of
    Nothing -> pure (Left (componentName component ++ " has no Helm delivery"))
    Just (chartReference, release, values) ->
      sequenceEffects
        [ publishComponentImages ctx component
        , helmInstall ctx component chartReference release values
        ]
  poolFromNetwork = do
    inspected <-
      docker
        ctx
        60
        ["network", "inspect", ctxDockerNetwork ctx, "-f", "{{range .IPAM.Config}}{{.Subnet}} {{end}}"]
        ByteString.empty
    pure $ case inspected of
      Right (0, out, _) -> case [subnet | subnet <- words out, ':' `notElem` subnet] of
        (subnet : _) -> kindMetalLbPool subnet
        [] -> Left "the kind network has no IPv4 subnet"
      Right (_, _, err) -> Left ("reading the kind network failed: " ++ take 200 err)
      Left failure -> Left ("reading the kind network failed: " ++ failure)
  -- The pool resource's webhook may lag the Helm wait, so the apply is retried.
  poolApplied range = retry (30 :: Int)
   where
    retry attempts = do
      result <- apply ctx "metallb pool" (metalLbPoolManifest range)
      case result of
        Right () -> pure (Right ())
        Left failure
          | attempts <= 1 -> pure (Left failure)
          | otherwise -> sleepSeconds 4 >> retry (attempts - 1)

reconcileKindEdge
  :: ReconcileContext -> PublicationMapping -> PublicationMapping -> IO (Either String ())
reconcileKindEdge ctx http https =
  sequenceEffects
    [ apply ctx "kind Envoy edge" (envoyKindEdgeManifest http https)
    , waitFor "certificate/local-edge-root" "Ready"
    , waitFor "certificate/local-edge" "Ready"
    , waitFor "gateway/edge" "Programmed"
    , confirmService (30 :: Int)
    ]
 where
  namespace = componentNamespace PlatformEnvoyGateway
  run seconds args = runPlatformKubectl ctx seconds (["--namespace", namespace] ++ args) ByteString.empty
  waitFor target condition =
    step ("wait for " ++ target)
      <$> run 200 ["wait", "--for=condition=" ++ condition, target, "--timeout=180s"]
  confirmService remaining = do
    observed <-
      run
        30
        [ "get"
        , "services"
        , "-l"
        , "gateway.envoyproxy.io/owning-gateway-namespace="
            ++ namespace
            ++ ",gateway.envoyproxy.io/owning-gateway-name=edge"
        , "-o"
        , "json"
        ]
    case observed of
      Right (0, output, _)
        | Right () <- eitherDecodeStrict (BS8.pack output) >>= parseEither serviceMappings ->
            pure (Right ())
        | remaining > 1 -> sleepSeconds 2 >> confirmService (remaining - 1)
      _ ->
        pure (Left "the selected Envoy Service's MetalLB address and reserved NodePorts are unconfirmed")
  serviceMappings = withObject "Envoy Service list" $ \listing -> do
    services <- listing .: "items"
    case services of
      [service] -> withObject "Envoy Service" serviceMapping service
      _ -> fail "expected one Service for the selected Gateway"
  serviceMapping service = do
    spec <- service .: "spec"
    status <- service .: "status"
    (mode, ports) <-
      withObject
        "Envoy Service specification"
        (\fields -> (,) <$> fields .: "type" <*> (fields .: "ports" :: Parser [Value]))
        spec
    selected <-
      traverse
        (withObject "Envoy Service port" (\fields -> (,) <$> fields .: "port" <*> fields .: "nodePort"))
        ports
    loadBalancer <- withObject "Envoy Service status" (.: "loadBalancer") status
    ingress <- withObject "MetalLB status" (.: "ingress") loadBalancer
    addresses <- traverse (withObject "MetalLB ingress" (.: "ip")) ingress :: Parser [String]
    unless
      ( mode == ("LoadBalancer" :: String)
          && length selected == 2
          && (80 :: Int, publicationNodePort http) `elem` selected
          && (443, publicationNodePort https) `elem` selected
          && any (not . null) addresses
      )
      (fail "the Envoy Service differs from the selected HTTP and HTTPS mappings")

reconcileLocalGateway :: ReconcileContext -> IO (Either String ())
reconcileLocalGateway ctx = runExceptT $ do
  projection <-
    maybe (throwE "the Gateway requires a selected v4 kind deployment") pure (ctxBootstrap ctx)
  image <- ExceptT (publishScopedRuntimeImage ctx)
  values <- except (localGatewayChartValues projection (ctxPlatformSelection ctx) image)
  let namespace = componentNamespace PlatformGateway
  ExceptT (installLocalChart ctx PlatformGateway values)
  ExceptT (rollout ctx namespace "statefulset/gateway-node-a")

installLocalChart :: ReconcileContext -> PlatformComponent -> Value -> IO (Either String ())
installLocalChart ctx component values =
  fmap void $
    withCurrentScope ctx $
      helmUpgradeInstall
        (ctxHelmHome ctx)
        (ctxKubeconfig ctx)
        name
        (componentNamespace component)
        (ctxRepoRoot ctx </> "charts" </> name)
        values
        420
 where
  name = componentName component

reconcileLocalRuntime
  :: ReconcileContext -> PlatformComponent -> Workload.WorkloadModeDhall -> IO (Either String ())
reconcileLocalRuntime ctx component mode = runExceptT $ do
  edge <- except (localApplicationEdge ctx)
  let name = componentName component
      namespace = componentNamespace component
      replicas = maybe 1 id (lookup component (ctxRuntimeReplicas ctx))
  image <- ExceptT (publishScopedRuntimeImage ctx)
  values <-
    except
      ( valuesForLocalRuntime
          replicas
          mode
          edge
          managementNamespace
          (componentNamespace PlatformRedis)
          image
      )
  ExceptT (installLocalChart ctx component values)
  ExceptT (rollout ctx namespace ("deployment/" ++ name))
  checkRuntimeReplicaCount ctx namespace name replicas

checkRuntimeReplicaCount :: ReconcileContext -> String -> String -> Natural -> ExceptT String IO ()
checkRuntimeReplicaCount ctx namespace name desired = do
  readOwned ["get", "deployment", name] (verifyFixedReplicaDeployment namespace name desired)
  readOwned ["get", "hpa"] (parseEither (withObject "local autoscalers" autoscalers))
 where
  readOwned args decoder = do
    readBack <-
      liftIO (runPlatformKubectl ctx 30 (args ++ ["-n", namespace, "-o", "json"]) ByteString.empty)
    except $ case readBack of
      Right (0, output, _) -> eitherDecodeStrict (BS8.pack output) >>= decoder
      _ -> Left ("The selected " ++ name ++ " replica allocation is unobservable.")
  autoscalers value = do
    items <- value .: "items" :: Parser [Value]
    targeted <- traverse (withObject "local autoscaler" targetsDeployment) items
    if or targeted then fail "An autoscaler targets the fixed local Deployment." else pure ()
  targetsDeployment item = do
    spec <- item .: "spec"
    target <- spec .: "scaleTargetRef"
    kind <- target .: "kind"
    workload <- target .: "name"
    pure (kind == ("Deployment" :: String) && workload == name)

verifyFixedReplicaDeployment :: String -> String -> Natural -> Value -> Either String ()
verifyFixedReplicaDeployment namespace name desired =
  parseEither $ withObject "local workload Deployment" $ \deployment -> do
    metadata <- deployment .: "metadata"
    uid <- metadata .: "uid" :: Parser Text.Text
    deleting <- metadata .:? "deletionTimestamp" :: Parser (Maybe Text.Text)
    observedNamespace <- metadata .: "namespace"
    observedName <- metadata .: "name"
    generation <- metadata .: "generation" :: Parser Natural
    unless
      ( observedNamespace == namespace
          && observedName == name
          && not (Text.null uid)
          && deleting == Nothing
          && generation > 0
      )
      (fail "The local Deployment identity did not match the selected workload.")
    spec <- deployment .: "spec"
    status <- deployment .: "status"
    recorded <- spec .: "replicas"
    observed <- status .: "observedGeneration"
    counts <- traverse (status .:) ["replicas", "updatedReplicas", "readyReplicas", "availableReplicas"]
    unless
      (desired > 0 && recorded == desired && observed == generation && all (== desired) counts)
      (fail "The selected fixed replica count has not reached the observed Deployment generation.")

reconcileLocalVscode :: ReconcileContext -> IO (Either String ())
reconcileLocalVscode ctx = runExceptT $ do
  edge <- except (localApplicationEdge ctx)
  let component = PlatformVscode
      namespace = componentNamespace component
  (size, values) <-
    except
      (valuesForLocalVscode edge managementNamespace retainedStorageClass applicationVscodeVolumeName)
  ExceptT (publishComponentImages ctx component)
  ExceptT (apply ctx "retained VS Code workspace" (applicationVscodeRetainedVolume size))
  ExceptT (installLocalChart ctx component values)
  ExceptT (rollout ctx namespace "statefulset/vscode")

localApplicationEdge :: ReconcileContext -> Either String LocalApplicationEdge
localApplicationEdge ctx = do
  (_, https) <- maybe (Left "the workload requires selected kind ingress") Right (ctxKindIngress ctx)
  pure
    LocalApplicationEdge
      { localApplicationPublicHost = kindEdgePublishedHost https
      , localApplicationGatewayNamespace = componentNamespace PlatformEnvoyGateway
      , localApplicationKeycloakNamespace = componentNamespace PlatformKeycloak
      }

reconcileApplicationMinio :: ReconcileContext -> IO (Either String ())
reconcileApplicationMinio ctx = runExceptT $ do
  let component = PlatformMinio
      namespace = componentNamespace component
  artifacts <-
    ExceptT $
      withCurrentScope ctx $
        either (Left . show) Right
          <$> ensureBootstrapSourceArtifactsWith
            (BootstrapSourceEffects captureOnRuntime)
            (ctxRepoRoot ctx)
            BootstrapImageAmd64
  image <- publishApplicationMinioImage ctx artifacts BootstrapMinioServer "minio-mirror"
  gatewayAccess <-
    if PlatformGateway `elem` ctxPlatformSelection ctx
      then
        Just . (,) (componentNamespace PlatformGateway)
          <$> publishApplicationMinioImage ctx artifacts BootstrapMinioClient "mc-mirror"
      else pure Nothing
  (size, values) <-
    except $
      valuesForLocalMinio
        image
        gatewayAccess
        managementNamespace
        vaultTagged
        retainedStorageClass
        applicationMinioVolumeName
  ExceptT (apply ctx "retained application MinIO volume" (applicationMinioRetainedVolume size))
  ExceptT (installLocalChart ctx component values)
  ExceptT (rollout ctx namespace "statefulset/minio")
  case gatewayAccess of
    Nothing -> pure ()
    Just _ -> ExceptT (observeApplicationMinioGatewayAccess ctx)
 where
  captureOnRuntime limits process =
    captureSubprocessBounded limits $
      if subprocessPath process == "docker"
        then
          process
            { subprocessPath = "/usr/bin/docker"
            , subprocessArguments = ["--host", "unix://" ++ ctxDockerSocket ctx] ++ subprocessArguments process
            }
        else process

observeApplicationMinioGatewayAccess :: ReconcileContext -> IO (Either String ())
observeApplicationMinioGatewayAccess ctx = runExceptT $ do
  job <- readResource ["get", "job", jobName]
  uid <- except (parseEither jobIdentity job)
  pods <- readResource ["get", "pods", "-l", "batch.kubernetes.io/job-name=" ++ jobName]
  except (parseEither (readBack uid) pods)
 where
  namespace = componentNamespace PlatformMinio
  jobName = "application-minio-gateway-bootstrap"
  readResource args = do
    observed <-
      liftIO (runPlatformKubectl ctx 30 (args ++ ["-n", namespace, "-o", "json"]) ByteString.empty)
    except $ case observed of
      Right (0, output, _) -> eitherDecodeStrict (BS8.pack output)
      _ -> Left "the selected application MinIO bootstrap observation is unavailable"
  jobIdentity = withObject "MinIO bootstrap Job" $ \job -> do
    metadata <- job .: "metadata"
    status <- job .: "status"
    claimed <- withObject "MinIO bootstrap status" (.: "succeeded") status
    unless (claimed == (1 :: Int)) (fail "the MinIO bootstrap Job did not confirm completion")
    withObject "MinIO bootstrap identity" (.: "uid") metadata :: Parser Text.Text
  readBack :: Text.Text -> Value -> Parser ()
  readBack uid = withObject "MinIO bootstrap Pods" $ \listing -> do
    items <- listing .: "items" :: Parser [Value]
    replies <- concat <$> traverse (podReply uid) items
    case replies of
      [message] -> do
        account <- either fail pure (eitherDecodeStrict (BS8.pack message))
        withObject "MinIO Gateway user" confirmAccount account
      _ -> fail "expected one completed MinIO bootstrap container under the selected Job"
  podReply uid = withObject "MinIO bootstrap Pod" $ \pod -> do
    metadata <- pod .: "metadata"
    owners <- withObject "MinIO bootstrap Pod identity" (.: "ownerReferences") metadata
    owned <- traverse (withObject "MinIO bootstrap Pod owner" (.: "uid")) owners
    unless (owned == [uid]) (fail "the MinIO bootstrap Pod belongs to a different Job")
    status <- pod .: "status"
    containers <-
      withObject "MinIO bootstrap Pod status" (\fields -> fields .:? "containerStatuses" .!= []) status
    concat <$> traverse containerReply containers
  containerReply = withObject "MinIO bootstrap container" $ \container -> do
    name <- container .: "name"
    state <- container .: "state"
    terminated <- withObject "MinIO bootstrap container state" (.:? "terminated") state
    case (name :: String, terminated) of
      ("apply-gateway-access", Just result) ->
        withObject
          "MinIO bootstrap container exit"
          ( \fields -> do
              exit <- fields .: "exitCode"
              if exit == (0 :: Int) then (: []) <$> fields .: "message" else pure []
          )
          result
      _ -> pure []
  confirmAccount account = do
    status <- account .: "status"
    user <- account .: "accessKey"
    state <- account .: "userStatus"
    policy <- account .: "policyName"
    groups <- account .:? "memberOf" .!= ([] :: [Value])
    unless
      ( status == ("success" :: String)
          && user == ("prodbox-gateway" :: String)
          && state == ("enabled" :: String)
          && policy == ("prodbox-gateway-policy" :: String)
          && null groups
      )
      (fail "the Gateway user does not have the exact application object policy")

publishApplicationMinioImage
  :: ReconcileContext
  -> [BootstrapSourceArtifact]
  -> BootstrapImageComponent
  -> String
  -> ExceptT String IO String
publishApplicationMinioImage ctx artifacts component mirror = do
  let tag = bootstrapImageTag component
      exactSource = "docker.io/" <> bootstrapImageRepository component <> ":" <> tag
      repository = "/prodbox/" ++ mirror ++ ":" ++ Text.unpack tag
      hostPort = ctxRegistryHostPort ctx
      hostReference = "127.0.0.1:" ++ show hostPort ++ repository
  imageId <- case filter ((== exactSource) . bootstrapSourceArtifactReference) artifacts of
    [source] -> pure (Text.unpack (bootstrapSourceArtifactIdentity source))
    _ -> throwE ("the pinned MinIO image was not uniquely observed for " ++ mirror)
  published <- liftIO (publishImage (docker ctx) imageId hostReference)
  unless (serviceStepOk published) $
    throwE ("publishing the application MinIO image failed " ++ serviceStepDetail published)
  observed <- liftIO (verifyPublishedPlatformImage hostPort hostReference imageId)
  either (throwE . show) pure observed
  pure ("127.0.0.1:" ++ show platformRegistryNodePort ++ repository)

publishScopedRuntimeImage :: ReconcileContext -> IO (Either String String)
publishScopedRuntimeImage ctx = runExceptT $ do
  reference <- liftIO runtimeImageTag
  tag <-
    maybe
      (throwE "the compiled runtime image reference has an unexpected repository")
      pure
      (stripPrefix (runtimeImageTargetReference platformRegistryNodePort "") reference)
  ExceptT
    (withCurrentScope ctx (ensureHostRuntimeImage (ctxDockerSocket ctx) (ctxScopeRoot ctx) reference))
  inspected <-
    ExceptT $
      docker ctx 45 ["image", "inspect", "--format", "{{.Id}}", reference] ByteString.empty
  imageId <- except $ case inspected of
    (0, out, _) -> case lines out of
      [value] | isCanonicalSha256Digest value -> Right value
      _ -> Left "the generated runtime image address is unconfirmed"
    _ -> Left "the generated runtime image is unobservable"
  let port = ctxRegistryHostPort ctx
  published <- ExceptT (publishRuntimeImage (docker ctx) port imageId tag)
  observed <-
    liftIO $
      verifyPublishedPlatformImage port (runtimeImageTargetReference port tag) imageId
  case observed of
    Left failure -> throwE ("the generated runtime image was not confirmed " ++ show failure)
    Right () -> pure (runtimeImageNodeReference (publishedManifestDigest published))

sleepSeconds :: Int -> IO ()
sleepSeconds seconds = do
  _ <-
    try
      ( runWithEnvironment
          [("PATH", "/usr/bin:/bin")]
          (seconds + 5)
          "/usr/bin/sleep"
          [show seconds]
          ByteString.empty
      )
      :: IO (Either IOException (Either String (Int, String, String)))
  pure ()

-- | Reconcile a selection in dependency order, stopping at the first failure and
-- naming it. A component outside the selection is neither created nor touched.
reconcileSelection
  :: ReconcileContext -> [PlatformComponent] -> IO (Either PlatformReconcileFailure ())
reconcileSelection ctx selected = case validateComponentSelection selected of
  Left failure -> pure (Left (PlatformSelectionRefused failure))
  Right () -> go (dependencyOrder selected)
 where
  go [] = pure (Right ())
  go (component : rest) = do
    result <- reconcileComponent (ctx {ctxPlatformSelection = selected}) component
    case result of
      Left failure -> pure (Left (PlatformComponentFailed component failure))
      Right () -> go rest

-- | Keycloak and its Percona PostgreSQL cluster on retained volumes. The
-- selected kind chart resolves its application credentials through Vault.
reconcileKeycloak :: ReconcileContext -> PlatformComponent -> IO (Either String ())
reconcileKeycloak ctx component = runExceptT $ do
  edge <- except (localApplicationEdge ctx)
  values <-
    except $
      valuesForLocalKeycloak
        (localApplicationPublicHost edge)
        (localApplicationGatewayNamespace edge)
        managementNamespace
        databaseName
  ExceptT $
    sequenceEffects
      [ publishComponentImages ctx PlatformPostgresOperator
      , publishComponentImages ctx component
      , apply ctx "postgres volumes" postgresRetainedVolumes
      , ownDirectory "own-data" "/var/lib/prodbox/postgres/data"
      , ownDirectory "own-repo" "/var/lib/prodbox/postgres/repo"
      , apply ctx "postgres cluster" (postgresRetainedClusterManifest namespace databaseName)
      , waitClusterReady (90 :: Int)
      , installLocalChart ctx component values
      , rollout ctx namespace "deployment/keycloak"
      ]
 where
  namespace = componentNamespace component
  databaseName = "kc"
  databaseImage = "127.0.0.1:30080/prodbox/percona-distribution-postgresql-mirror:17.9-1"
  ownDirectory name path = do
    _ <-
      runPlatformKubectl
        ctx
        60
        ["--namespace", namespace, "delete", "pod", name, "--ignore-not-found=true", "--wait=true"]
        ByteString.empty
    applied <- apply ctx name (ownDirectoriesPodManifest namespace name databaseImage 26 26 path)
    case applied of
      Left failure -> pure (Left failure)
      Right () ->
        step ("wait " ++ name)
          <$> runPlatformKubectl
            ctx
            180
            [ "--namespace"
            , namespace
            , "wait"
            , "--for=jsonpath={.status.phase}=Succeeded"
            , "pod/" ++ name
            , "--timeout=150s"
            ]
            ByteString.empty
  waitClusterReady attempts = do
    state <-
      runPlatformKubectl
        ctx
        60
        [ "--namespace"
        , namespace
        , "get"
        , "perconapgcluster"
        , databaseName
        , "-o"
        , "jsonpath={.status.state}"
        ]
        ByteString.empty
    case state of
      Right (0, "ready", _) -> pure (Right ())
      _
        | attempts <= 1 -> pure (Left "the PostgreSQL cluster did not become ready")
        | otherwise -> sleepSeconds 5 >> waitClusterReady (attempts - 1)
