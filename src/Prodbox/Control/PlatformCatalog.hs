{-# LANGUAGE OverloadedStrings #-}

-- | The canonical local platform component catalog (phase 6 task P06-T01): one
-- typed list of components, each naming its namespace, the pinned public images
-- it needs, and a pure manifest renderer. Effects (loading, publishing,
-- applying, observing) live in the control modules; nothing here runs a process.
--
-- Components start here with the registry and Redis and grow one at a time. A
-- component's images must all be pinned in "Prodbox.PublicImagePins"; the unit
-- tests hold that.
module Prodbox.Control.PlatformCatalog
  ( PlatformComponent (..)
  , allPlatformComponents
  , componentName
  , componentNamespace
  , ComponentImageSource (..)
  , componentImageInputs
  , componentImageSources
  , componentImages
  , redisManifest
  , certManagerValues
  , certManagerRelease
  , certManagerChartReference
  , metalLbValues
  , metalLbChartReference
  , metalLbRelease
  , kindMetalLbPool
  , metalLbPoolManifest
  , componentHelm
  , envoyGatewayValues
  , envoyGatewayChartReference
  , envoyGatewayRelease
  , envoyEdgeManifest
  , envoyKindEdgeManifest
  , kindEdgePublishedHost
  , postgresOperatorValues
  , postgresOperatorChartReference
  , postgresClusterManifest
  , pulsarManifest
  , applicationMinioVolumeName
  , applicationMinioRetainedVolume
  , applicationVscodeVolumeName
  , applicationVscodeRetainedVolume
  , governanceManifest
  , governanceManifestFor
  , fitNamespaceQuota
  , parseAllocatable
  , PlatformNamespaceQuota (..)
  , platformNamespaceQuota
  , redisNetworkPolicyManifest
  , redisAccessLabel
  , retainedStorageClass
  , pulsarRetainedVolumes
  , postgresRetainedVolumes
  , postgresRetainedClusterManifest
  , ownDirectoriesPodManifest
  , pulsarNetworkPolicyManifest
  , pulsarAccessLabel
  , renderServiceCatalog
  , lookupComponent
  , componentDependencies
  , dependencyOrder
  , postgresBackupManifest
  , postgresRestoreManifest
  , registryNetworkPolicyManifest
  , controlPlaneIngressPolicyManifest
  ) where

import Data.Aeson (Value, object, (.=))
import Data.ByteString qualified as ByteString
import Data.Char (isDigit)
import Data.Text qualified as Text
import Numeric.Natural (Natural)
import Prodbox.Config.KindPlan (PublicationMapping (..))
import Prodbox.ContainerImage qualified as ContainerImage
import Prodbox.Control.PlatformRegistry
  ( platformRegistryNamespace
  )
import Prodbox.Infra.BootstrapImageArchive
  ( BootstrapImageComponent (BootstrapMinioClient, BootstrapMinioServer)
  , bootstrapImageComponentRelease
  , bootstrapImageRepository
  )
import Prodbox.PublicImagePins (publicImagePinFor)
import Prodbox.Settings.Coordinate (ipLiteralText)

data PlatformComponent
  = PlatformRegistry
  | PlatformRedis
  | PlatformCertManager
  | PlatformMetalLb
  | PlatformEnvoyGateway
  | PlatformPostgresOperator
  | PlatformKeycloak
  | PlatformPulsar
  | PlatformMinio
  | PlatformGateway
  | PlatformApi
  | PlatformWebsocket
  | PlatformVscode
  deriving (Eq, Show, Enum, Bounded)

allPlatformComponents :: [PlatformComponent]
allPlatformComponents = [minBound .. maxBound]

componentName :: PlatformComponent -> String
componentName component = case component of
  PlatformRegistry -> "registry"
  PlatformRedis -> "redis"
  PlatformCertManager -> "cert-manager"
  PlatformMetalLb -> "metallb"
  PlatformEnvoyGateway -> "envoy-gateway"
  PlatformPostgresOperator -> "postgres-operator"
  PlatformKeycloak -> "keycloak"
  PlatformPulsar -> "pulsar"
  PlatformGateway -> "gateway"
  PlatformMinio -> "minio"
  PlatformApi -> "api"
  PlatformWebsocket -> "websocket"
  PlatformVscode -> "vscode"

componentNamespace :: PlatformComponent -> String
componentNamespace component = case component of
  PlatformRegistry -> platformRegistryNamespace
  PlatformRedis -> "platform-redis"
  PlatformCertManager -> "cert-manager"
  PlatformMetalLb -> "metallb-system"
  PlatformEnvoyGateway -> "envoy-gateway-system"
  PlatformPostgresOperator -> "postgres-operator"
  PlatformKeycloak -> "keycloak"
  PlatformPulsar -> "platform-pulsar"
  PlatformGateway -> "gateway"
  PlatformMinio -> "platform-minio"
  PlatformApi -> "api"
  PlatformWebsocket -> "websocket"
  PlatformVscode -> "vscode"

data ComponentImageSource
  = PinnedPublicImage !String
  | ScopedRuntimeImage
  | SourceBuiltImage !BootstrapImageComponent
  deriving (Eq, Show)

componentImageInputs :: PlatformComponent -> [ComponentImageSource]
componentImageInputs component = case component of
  PlatformRegistry -> pinned ["docker.io/library/registry:2"]
  PlatformRedis -> pinned ["docker.io/library/redis:7.4.2"]
  PlatformCertManager ->
    pinned
      [ "quay.io/jetstack/cert-manager-controller:v1.17.1"
      , "quay.io/jetstack/cert-manager-webhook:v1.17.1"
      , "quay.io/jetstack/cert-manager-cainjector:v1.17.1"
      , "quay.io/jetstack/cert-manager-acmesolver:v1.17.1"
      , "quay.io/jetstack/cert-manager-startupapicheck:v1.17.1"
      ]
  PlatformMetalLb ->
    pinned ["quay.io/metallb/controller:v0.14.9", "quay.io/metallb/speaker:v0.14.9"]
  PlatformEnvoyGateway ->
    pinned ["docker.io/envoyproxy/gateway:v1.7.2", "docker.io/envoyproxy/envoy:distroless-v1.37.0"]
  PlatformPostgresOperator ->
    pinned
      [ "docker.io/percona/percona-postgresql-operator:2.9.0"
      , "docker.io/percona/percona-distribution-postgresql:17.9-1"
      , "docker.io/percona/percona-pgbackrest:2.58.0-1"
      ]
  PlatformKeycloak -> pinned ["quay.io/keycloak/keycloak:26.0.0"]
  PlatformPulsar -> pinned ["docker.io/apachepulsar/pulsar:4.0.2"]
  PlatformGateway -> [ScopedRuntimeImage]
  PlatformMinio -> [SourceBuiltImage BootstrapMinioServer, SourceBuiltImage BootstrapMinioClient]
  PlatformApi -> [ScopedRuntimeImage]
  PlatformWebsocket -> [ScopedRuntimeImage]
  PlatformVscode -> pinned ["ghcr.io/coder/code-server:4.98.2", "docker.io/curlimages/curl:8.11.0"]
 where
  pinned = map PinnedPublicImage

-- | The primary-source references keyed by the public image pins.
componentImageSources :: PlatformComponent -> [String]
componentImageSources component = [source | PinnedPublicImage source <- componentImageInputs component]

-- | @(pinned source, registry reference)@ for each image a component runs: the
-- reference the workload pulls from the platform registry, from the shared
-- mirror list. The registry itself loads its bootstrap image into the node.
componentImages :: PlatformComponent -> Either String [(String, String)]
componentImages PlatformRegistry = Right []
componentImages component = traverse mirroredImage (componentImageSources component)
 where
  mirroredImage source = case lookup source ContainerImage.requiredPublicImagePairs of
    Nothing -> Left (componentName component ++ " has no registry reference for " ++ source)
    Just target -> Right (source, target)

-- | Redis for the application projection: one replica, no persistence by design
-- (the chart it replaces is a cache), TCP probes, and the image the kubelet pulls
-- from the platform registry by its published reference.
redisManifest :: String -> ByteString.ByteString
redisManifest imageReference =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: " ++ componentNamespace PlatformRedis ++ ", labels: {prodbox.io/plane: platform}}"
    , "---"
    , "apiVersion: apps/v1"
    , "kind: Deployment"
    , "metadata: {name: redis, namespace: " ++ componentNamespace PlatformRedis ++ "}"
    , "spec:"
    , "  replicas: 1"
    , "  selector: {matchLabels: {app: redis}}"
    , "  template:"
    , "    metadata: {labels: {app: redis, prodbox.io/plane: platform}}"
    , "    spec:"
    , "      containers:"
    , "      - name: redis"
    , "        image: " ++ imageReference
    , "        imagePullPolicy: IfNotPresent"
    , "        args: [redis-server, --save, \"\", --appendonly, \"no\"]"
    , "        ports: [{name: redis, containerPort: 6379}]"
    , "        readinessProbe: {tcpSocket: {port: redis}, initialDelaySeconds: 2, periodSeconds: 3}"
    , "        livenessProbe: {tcpSocket: {port: redis}, initialDelaySeconds: 10, periodSeconds: 10}"
    , "        resources: {requests: {cpu: 50m, memory: 64Mi}, limits: {cpu: 500m, memory: 256Mi}}"
    , "---"
    , "apiVersion: v1"
    , "kind: Service"
    , "metadata: {name: redis, namespace: " ++ componentNamespace PlatformRedis ++ "}"
    , "spec:"
    , "  selector: {app: redis}"
    , "  ports: [{name: redis, port: 6379, targetPort: redis}]"
    ]

certManagerRelease :: String
certManagerRelease = "cert-manager"

-- | The chart reference pinned in "Prodbox.PublicChartPins".
certManagerChartReference :: String
certManagerChartReference = "oci://quay.io/jetstack/charts/cert-manager"

-- | Helm values for cert-manager: CRDs installed with the chart, every image taken
-- from the platform registry, and small resource requests. The leader-election
-- namespace is the release namespace.
certManagerValues :: Value
certManagerValues =
  object
    [ "crds" .= object ["enabled" .= True]
    , "image" .= imageValue ContainerImage.harborCertManagerControllerImage
    , "webhook" .= object ["image" .= imageValue ContainerImage.harborCertManagerWebhookImage]
    , "cainjector" .= object ["image" .= imageValue ContainerImage.harborCertManagerCainjectorImage]
    , "acmesolver" .= object ["image" .= imageValue ContainerImage.harborCertManagerAcmesolverImage]
    , "startupapicheck"
        .= object ["image" .= imageValue ContainerImage.harborCertManagerStartupApiCheckImage]
    , "global"
        .= object ["leaderElection" .= object ["namespace" .= componentNamespace PlatformCertManager]]
    , "resources"
        .= object ["requests" .= object ["cpu" .= ("50m" :: String), "memory" .= ("64Mi" :: String)]]
    ]
 where
  imageValue image =
    object
      [ "repository" .= (ContainerImage.imageRegistry image ++ "/" ++ ContainerImage.imageRepository image)
      , "tag" .= ContainerImage.imageTag image
      ]

metalLbRelease :: String
metalLbRelease = "metallb"

-- | The chart reference pinned in "Prodbox.PublicChartPins" (a classic
-- repository chart, named without a scheme).
metalLbChartReference :: String
metalLbChartReference = "metallb"

-- | Helm values for MetalLB in layer-2 mode: both images from the platform
-- registry, FRR (BGP) off, and the chart's own CRDs.
metalLbValues :: Value
metalLbValues =
  object
    [ "crds" .= object ["enabled" .= True]
    , "controller" .= object ["image" .= imageValue ContainerImage.harborMetallbControllerImage]
    , "speaker"
        .= object
          [ "image" .= imageValue ContainerImage.harborMetallbSpeakerImage
          , "frr" .= object ["enabled" .= False]
          ]
    ]
 where
  imageValue image =
    object
      [ "repository" .= (ContainerImage.imageRegistry image ++ "/" ++ ContainerImage.imageRepository image)
      , "tag" .= ContainerImage.imageTag image
      ]

-- | The address range MetalLB may hand out, taken from the kind Docker network's
-- IPv4 subnet so the addresses are on the network the node and the host share.
-- A /16 uses @A.B.255.200@ to @A.B.255.210@ and a /24 uses @A.B.C.200@ to
-- @A.B.C.210@; any other prefix is refused rather than guessed.
kindMetalLbPool :: String -> Either String (String, String)
kindMetalLbPool subnet = case break (== '/') subnet of
  (address, '/' : prefix) -> case (splitOn '.' address, prefix) of
    ([a, b, _, _], "16") | all numeric [a, b] -> Right (join [a, b, "255", "200"], join [a, b, "255", "210"])
    ([a, b, c, _], "24") | all numeric [a, b, c] -> Right (join [a, b, c, "200"], join [a, b, c, "210"])
    _ -> Left ("unsupported kind network subnet: " ++ subnet)
  _ -> Left ("not a CIDR subnet: " ++ subnet)
 where
  numeric text = not (null text) && length text <= 3 && all (`elem` ['0' .. '9']) text
  join = foldr1 (\part rest -> part ++ "." ++ rest)
  splitOn separator text = case break (== separator) text of
    (chunk, _ : rest) -> chunk : splitOn separator rest
    (chunk, []) -> [chunk]

-- | The address pool and layer-2 advertisement MetalLB serves, as manifests.
metalLbPoolManifest :: (String, String) -> ByteString.ByteString
metalLbPoolManifest (first, lastAddress) =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: metallb.io/v1beta1"
    , "kind: IPAddressPool"
    , "metadata: {name: kind-pool, namespace: " ++ componentNamespace PlatformMetalLb ++ "}"
    , "spec: {addresses: [\"" ++ first ++ "-" ++ lastAddress ++ "\"]}"
    , "---"
    , "apiVersion: metallb.io/v1beta1"
    , "kind: L2Advertisement"
    , "metadata: {name: kind-l2, namespace: " ++ componentNamespace PlatformMetalLb ++ "}"
    , "spec: {ipAddressPools: [kind-pool]}"
    ]

-- | The Helm delivery of a component, if it has one: its chart reference, release
-- name and values.
componentHelm :: PlatformComponent -> Maybe (String, String, Value)
componentHelm component = case component of
  PlatformCertManager -> Just (certManagerChartReference, certManagerRelease, certManagerValues)
  PlatformMetalLb -> Just (metalLbChartReference, metalLbRelease, metalLbValues)
  PlatformEnvoyGateway -> Just (envoyGatewayChartReference, envoyGatewayRelease, envoyGatewayValues)
  PlatformPostgresOperator -> Just (postgresOperatorChartReference, "pg-operator", postgresOperatorValues)
  _ -> Nothing

envoyGatewayRelease :: String
envoyGatewayRelease = "envoy-gateway"

envoyGatewayChartReference :: String
envoyGatewayChartReference = "oci://docker.io/envoyproxy/gateway-helm"

-- | Helm values for Envoy Gateway: the control-plane image from the platform
-- registry. The data-plane image is chosen by the 'EnvoyProxy' resource in
-- 'envoyEdgeManifest', not by chart values.
envoyGatewayValues :: Value
envoyGatewayValues =
  object
    [ "deployment"
        .= object
          [ "envoyGateway"
              .= object
                [ "image"
                    .= object
                      [ "repository" .= (ContainerImage.imageRegistry image ++ "/" ++ ContainerImage.imageRepository image)
                      , "tag" .= ContainerImage.imageTag image
                      ]
                ]
          ]
    ]
 where
  image = ContainerImage.harborEnvoyGatewayImage

-- | A GatewayClass bound to an EnvoyProxy that runs the registry data-plane
-- image, one HTTP Gateway in @namespace@ and a route sending every path to
-- @backendService:backendPort@ there.
envoyEdgeManifest :: String -> String -> Int -> ByteString.ByteString
envoyEdgeManifest namespace backendService backendPort =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    envoyProxyManifest []
      ++ [ "---"
         , "apiVersion: gateway.networking.k8s.io/v1"
         , "kind: Gateway"
         , "metadata: {name: edge, namespace: " ++ namespace ++ "}"
         , "spec:"
         , "  gatewayClassName: prodbox-edge"
         , "  listeners: [{name: http, protocol: HTTP, port: 80, allowedRoutes: {namespaces: {from: Same}}}]"
         , "---"
         , "apiVersion: gateway.networking.k8s.io/v1"
         , "kind: HTTPRoute"
         , "metadata: {name: edge-route, namespace: " ++ namespace ++ "}"
         , "spec:"
         , "  parentRefs: [{name: edge}]"
         , "  rules: [{backendRefs: [{name: " ++ backendService ++ ", port: " ++ show backendPort ++ "}]}]"
         ]

-- | The kind node's selected HTTP and HTTPS NodePorts are preserved on the
-- MetalLB Service created by Envoy Gateway. The certificate is issued inside
-- the selected scope and is intended for use with explicit local trust.
envoyKindEdgeManifest :: PublicationMapping -> PublicationMapping -> ByteString.ByteString
envoyKindEdgeManifest http https =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    envoyProxyManifest service
      ++ [ "---"
         , "apiVersion: cert-manager.io/v1"
         , "kind: Issuer"
         , "metadata: {name: local-edge, namespace: " ++ ns ++ "}"
         , "spec: {selfSigned: {}}"
         , "---"
         , "apiVersion: cert-manager.io/v1"
         , "kind: Certificate"
         , "metadata: {name: local-edge-root, namespace: " ++ ns ++ "}"
         , "spec:"
         , "  secretName: local-edge-ca-tls"
         , "  commonName: Prodbox local edge CA"
         , "  isCA: true"
         , "  issuerRef: {name: local-edge, kind: Issuer}"
         , "---"
         , "apiVersion: cert-manager.io/v1"
         , "kind: Issuer"
         , "metadata: {name: local-edge-ca, namespace: " ++ ns ++ "}"
         , "spec: {ca: {secretName: local-edge-ca-tls}}"
         , "---"
         , "apiVersion: cert-manager.io/v1"
         , "kind: Certificate"
         , "metadata: {name: local-edge, namespace: " ++ ns ++ "}"
         , "spec:"
         , "  secretName: local-edge-tls"
         , "  commonName: localhost"
         , "  issuerRef: {name: local-edge-ca, kind: Issuer}"
         , "  dnsNames: [localhost]"
         , "  ipAddresses: " ++ show addresses
         , "---"
         , "apiVersion: gateway.networking.k8s.io/v1"
         , "kind: Gateway"
         , "metadata: {name: edge, namespace: " ++ ns ++ "}"
         , "spec:"
         , "  gatewayClassName: prodbox-edge"
         , "  listeners:"
         , "  - {name: http, protocol: HTTP, port: 80, allowedRoutes: " ++ routes ++ "}"
         , "  - name: https"
         , "    protocol: HTTPS"
         , "    port: 443"
         , "    tls: {mode: Terminate, certificateRefs: [{kind: Secret, name: local-edge-tls}]}"
         , "    allowedRoutes: " ++ routes
         ]
 where
  ns = componentNamespace PlatformEnvoyGateway
  routes = "{namespaces: {from: Selector, selector: {matchLabels: {prodbox.io/plane: platform}}}}"
  listen = Text.unpack (ipLiteralText (publicationListenAddress https))
  addresses = case listen of
    "127.0.0.1" -> ["127.0.0.1"]
    "0.0.0.0" -> ["127.0.0.1"]
    "::" -> ["127.0.0.1", "::1"]
    _ -> ["127.0.0.1", listen]
  service =
    [ "      envoyService:"
    , "        type: LoadBalancer"
    , "        patch:"
    , "          type: StrategicMerge"
    , "          value:"
    , "            spec:"
    , "              ports:"
    , "              - {port: 80, nodePort: " ++ show (publicationNodePort http) ++ "}"
    , "              - {port: 443, nodePort: " ++ show (publicationNodePort https) ++ "}"
    ]

-- | HTTPS host and port used by the local browser-facing applications.
kindEdgePublishedHost :: PublicationMapping -> String
kindEdgePublishedHost mapping = host ++ ":" ++ show (publicationHostPort mapping)
 where
  address = Text.unpack (ipLiteralText (publicationListenAddress mapping))
  host = case address of
    "0.0.0.0" -> "127.0.0.1"
    "::" -> "[::1]"
    _
      | ':' `elem` address -> "[" ++ address ++ "]"
      | otherwise -> address

envoyProxyManifest :: [String] -> [String]
envoyProxyManifest service =
  [ "apiVersion: gateway.envoyproxy.io/v1alpha1"
  , "kind: EnvoyProxy"
  , "metadata: {name: prodbox-edge, namespace: " ++ ns ++ "}"
  , "spec:"
  , "  provider:"
  , "    type: Kubernetes"
  , "    kubernetes:"
  , "      envoyDeployment:"
  , "        container: {image: " ++ renderImage ContainerImage.harborEnvoyProxyImage ++ "}"
  ]
    ++ service
    ++ [ "---"
       , "apiVersion: gateway.networking.k8s.io/v1"
       , "kind: GatewayClass"
       , "metadata: {name: prodbox-edge}"
       , "spec:"
       , "  controllerName: gateway.envoyproxy.io/gatewayclass-controller"
       , "  parametersRef: {group: gateway.envoyproxy.io, kind: EnvoyProxy, name: prodbox-edge, namespace: "
           ++ ns
           ++ "}"
       ]
 where
  ns = componentNamespace PlatformEnvoyGateway
  renderImage image =
    ContainerImage.imageRegistry image
      ++ "/"
      ++ ContainerImage.imageRepository image
      ++ ":"
      ++ ContainerImage.imageTag image

postgresOperatorChartReference :: String
postgresOperatorChartReference = "pg-operator"

-- | Helm values for the Percona PostgreSQL operator: its image from the platform
-- registry, telemetry off, watching all namespaces.
postgresOperatorValues :: Value
postgresOperatorValues =
  object
    [ "operatorImageRepository"
        .= (ContainerImage.imageRegistry image ++ "/" ++ ContainerImage.imageRepository image)
    , "imagePullPolicy" .= ("IfNotPresent" :: String)
    , "watchAllNamespaces" .= True
    , "disableTelemetry" .= True
    , "fullnameOverride" .= ("percona-postgresql-operator" :: String)
    ]
 where
  image = ContainerImage.harborPostgresOperatorImage

-- | One single-instance PostgreSQL cluster (no proxy) in @namespace@: the database
-- image and the pgBackRest image from the platform registry, backups on the
-- repository volume the operator requires. @storageClass@ names the class the
-- data and repository volumes use.
postgresClusterManifest :: String -> String -> String -> ByteString.ByteString
postgresClusterManifest namespace name storageClass =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: pgv2.percona.com/v2"
    , "kind: PerconaPGCluster"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  crVersion: \"" ++ ContainerImage.imageTag ContainerImage.harborPostgresOperatorImage ++ "\""
    , "  image: " ++ render ContainerImage.harborPostgresDatabaseImage
    , "  imagePullPolicy: IfNotPresent"
    , "  postgresVersion: 17"
    , "  instances:"
    , "  - name: instance1"
    , "    replicas: 1"
    , "    dataVolumeClaimSpec: {storageClassName: "
        ++ storageClass
        ++ ", accessModes: [ReadWriteOnce], resources: {requests: {storage: 1Gi}}}"
    , "  backups:"
    , "    pgbackrest:"
    , "      image: " ++ render ContainerImage.harborPostgresPgbackrestImage
    , "      repos:"
    , "      - name: repo1"
    , "        volume: {volumeClaimSpec: {storageClassName: "
        ++ storageClass
        ++ ", accessModes: [ReadWriteOnce], resources: {requests: {storage: 1Gi}}}}"
    ]
 where
  render image =
    ContainerImage.imageRegistry image
      ++ "/"
      ++ ContainerImage.imageRepository image
      ++ ":"
      ++ ContainerImage.imageTag image

-- | Pulsar as three workloads so that a restart is survivable: ZooKeeper
-- (metadata), one bookie that identifies itself by host name, and the broker. The
-- embedded standalone launcher registers its bookie by Pod IP and a random port,
-- so a rescheduled Pod could not read its own ledgers (measured; see the phase 6
-- plan). Each StatefulSet has a data volume on @storageClass@; the registry image
-- is the only image. The broker initialises the cluster metadata once.
pulsarManifest :: String -> String -> ByteString.ByteString
pulsarManifest namespace storageClass =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines . concat $
    [ headless "zookeeper" [("client", 2181)]
    , statefulSet
        "zookeeper"
        [ "        command: [bin/pulsar, zookeeper]"
        , "        env: [{name: PULSAR_MEM, value: \"-Xms128m -Xmx256m\"}]"
        , "        ports: [{name: client, containerPort: 2181}]"
        , "        readinessProbe: {tcpSocket: {port: client}, initialDelaySeconds: 10, periodSeconds: 5}"
        , "        resources: {requests: {cpu: 100m, memory: 384Mi}, limits: {memory: 640Mi}}"
        ]
    , headless "bookie" [("bookie", 3181)]
    , statefulSet
        "bookie"
        [ "        command: [sh, -ec]"
        , "        args:"
        , "        - |"
        , "          bin/apply-config-from-env.py conf/bookkeeper.conf"
        , "          bin/bookkeeper shell metaformat -nonInteractive || true"
        , "          exec bin/pulsar bookie"
        , "        env:"
        , "        - {name: PULSAR_MEM, value: \"-Xms128m -Xmx256m -XX:MaxDirectMemorySize=256m\"}"
        , "        - {name: PULSAR_PREFIX_zkServers, value: \"zookeeper:2181\"}"
        , "        - {name: PULSAR_PREFIX_metadataServiceUri, value: \"zk+null://zookeeper:2181/ledgers\"}"
        , "        - {name: PULSAR_PREFIX_useHostNameAsBookieID, value: \"true\"}"
        , "        - {name: PULSAR_PREFIX_journalDirectory, value: /pulsar/data/bookkeeper/journal}"
        , "        - {name: PULSAR_PREFIX_ledgerDirectories, value: /pulsar/data/bookkeeper/ledgers}"
        , "        ports: [{name: bookie, containerPort: 3181}]"
        , "        readinessProbe: {tcpSocket: {port: bookie}, initialDelaySeconds: 20, periodSeconds: 5}"
        , "        resources: {requests: {cpu: 100m, memory: 512Mi}, limits: {memory: 896Mi}}"
        ]
    , headless "pulsar-headless" [("broker", 6650), ("http", 8080)]
    ,
      [ "apiVersion: v1"
      , "kind: Service"
      , "metadata: {name: pulsar, namespace: " ++ namespace ++ "}"
      , "spec: {selector: {app: pulsar-broker}, ports: [{name: broker, port: 6650, targetPort: broker}, {name: http, port: 8080, targetPort: http}]}"
      , "---"
      ]
    , statefulSetNamed
        "pulsar-broker"
        "pulsar-headless"
        [ "        command: [sh, -ec]"
        , "        args:"
        , "        - |"
        , "          until bin/pulsar zookeeper-shell -server zookeeper:2181 ls / >/dev/null 2>&1; do sleep 2; done"
        , "          bin/pulsar zookeeper-shell -server zookeeper:2181 ls /admin/clusters 2>/dev/null | grep -q prodbox || \\"
        , "            bin/pulsar initialize-cluster-metadata --cluster prodbox --metadata-store zk:zookeeper:2181 \\"
        , "              --configuration-metadata-store zk:zookeeper:2181 --web-service-url http://pulsar:8080 \\"
        , "              --broker-service-url pulsar://pulsar:6650"
        , "          export PULSAR_PREFIX_advertisedAddress=\"$(hostname -f)\""
        , "          bin/apply-config-from-env.py conf/broker.conf"
        , "          exec bin/pulsar broker"
        , "        env:"
        , "        - {name: PULSAR_MEM, value: \"-Xms256m -Xmx512m -XX:MaxDirectMemorySize=256m\"}"
        , "        - {name: PULSAR_PREFIX_metadataStoreUrl, value: \"zk:zookeeper:2181\"}"
        , "        - {name: PULSAR_PREFIX_configurationMetadataStoreUrl, value: \"zk:zookeeper:2181\"}"
        , "        - {name: PULSAR_PREFIX_clusterName, value: prodbox}"
        , "        - {name: PULSAR_PREFIX_managedLedgerDefaultEnsembleSize, value: \"1\"}"
        , "        - {name: PULSAR_PREFIX_managedLedgerDefaultWriteQuorum, value: \"1\"}"
        , "        - {name: PULSAR_PREFIX_managedLedgerDefaultAckQuorum, value: \"1\"}"
        , "        ports: [{name: broker, containerPort: 6650}, {name: http, containerPort: 8080}]"
        , "        readinessProbe: {httpGet: {path: /admin/v2/brokers/health, port: http}, initialDelaySeconds: 30, periodSeconds: 10}"
        , "        livenessProbe: {httpGet: {path: /admin/v2/brokers/health, port: http}, initialDelaySeconds: 120, periodSeconds: 20, failureThreshold: 6}"
        , "        resources: {requests: {cpu: 250m, memory: 768Mi}, limits: {memory: 1280Mi}}"
        ]
    ]
 where
  headless :: String -> [(String, Int)] -> [String]
  headless name ports =
    [ "apiVersion: v1"
    , "kind: Service"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec: {clusterIP: None, publishNotReadyAddresses: true, selector: {app: "
        ++ selectorFor name
        ++ "}, ports: ["
        ++ intercalateComma
          ["{name: " ++ portName ++ ", port: " ++ show portNumber ++ "}" | (portName, portNumber) <- ports]
        ++ "]}"
    , "---"
    ]
  selectorFor name = if name == "pulsar-headless" then "pulsar-broker" else name
  intercalateComma = foldr1 (\item rest -> item ++ ", " ++ rest)
  statefulSet name containerLines = statefulSetNamed name name containerLines
  statefulSetNamed name service containerLines =
    [ "apiVersion: apps/v1"
    , "kind: StatefulSet"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  serviceName: " ++ service
    , "  replicas: 1"
    , "  podManagementPolicy: Parallel"
    , "  selector: {matchLabels: {app: " ++ name ++ "}}"
    , "  template:"
    , "    metadata: {labels: {app: " ++ name ++ ", prodbox.io/plane: platform}}"
    , "    spec:"
    , "      securityContext: {runAsUser: 10000, runAsGroup: 10000, fsGroup: 10000}"
    , "      initContainers:"
    , "      - name: own-data"
    , "        image: " ++ image
    , "        imagePullPolicy: IfNotPresent"
    , "        securityContext: {runAsUser: 0}"
    , "        command: [sh, -ec, \"chown -R 10000:10000 /pulsar/data\"]"
    , "        volumeMounts: [{name: data, mountPath: /pulsar/data}]"
    , "      containers:"
    , "      - name: " ++ name
    , "        image: " ++ image
    , "        imagePullPolicy: IfNotPresent"
    ]
      ++ containerLines
      ++ [ "        volumeMounts: [{name: data, mountPath: /pulsar/data}]"
         , "  volumeClaimTemplates:"
         , "  - metadata: {name: data}"
         , "    spec: {accessModes: [ReadWriteOnce], storageClassName: "
             ++ storageClass
             ++ ", resources: {requests: {storage: 2Gi}}}"
         , "---"
         ]
  image =
    ContainerImage.imageRegistry ContainerImage.harborPulsarImage
      ++ "/"
      ++ ContainerImage.imageRepository ContainerImage.harborPulsarImage
      ++ ":"
      ++ ContainerImage.imageTag ContainerImage.harborPulsarImage

data PlatformNamespaceQuota = PlatformNamespaceQuota
  { quotaPods :: !Natural
  , quotaCpuRequestsMilli :: !Natural
  , quotaMemoryRequestsMiB :: !Natural
  , quotaMemoryLimitsMiB :: !Natural
  }

platformNamespaceQuota :: PlatformNamespaceQuota
platformNamespaceQuota = PlatformNamespaceQuota 12 4000 4096 8192

-- | Resource governance for a component namespace: a quota bounding the sum of
-- requests and limits and the Pod count, and a LimitRange giving every container
-- a default request and limit so nothing runs unbounded.
governanceManifest :: String -> ByteString.ByteString
governanceManifest = governanceManifestFor platformNamespaceQuota

-- | The quota never exceeds what the cluster's nodes can allocate, so a small
-- host is not promised more than it has.
fitNamespaceQuota :: Maybe (Natural, Natural) -> PlatformNamespaceQuota
fitNamespaceQuota allocatable = case allocatable of
  Nothing -> platformNamespaceQuota
  Just (cpuMilli, memoryMiB) ->
    platformNamespaceQuota
      { quotaCpuRequestsMilli = min (quotaCpuRequestsMilli platformNamespaceQuota) cpuMilli
      , quotaMemoryRequestsMiB = min (quotaMemoryRequestsMiB platformNamespaceQuota) memoryMiB
      , quotaMemoryLimitsMiB = min (quotaMemoryLimitsMiB platformNamespaceQuota) memoryMiB
      }

-- | Sum of node allocatable CPU (milli) and memory (MiB) from lines of
-- @CPU MEMORY@ quantities; Nothing when any line is unreadable or none exist.
parseAllocatable :: String -> Maybe (Natural, Natural)
parseAllocatable output = do
  let rows = filter (not . null) (lines output)
  parsed <- traverse row rows
  if null parsed then Nothing else Just (sum (map fst parsed), sum (map snd parsed))
 where
  row line = case words line of
    [cpu, memory] -> (,) <$> cpuMilli cpu <*> memoryMiB memory
    _ -> Nothing
  cpuMilli quantity = case span isDigit quantity of
    (digits@(_ : _), "m") -> Just (read digits)
    (digits@(_ : _), "") -> Just (read digits * 1000)
    _ -> Nothing
  memoryMiB quantity = case span isDigit quantity of
    (digits@(_ : _), suffix) -> case suffix of
      "Ki" -> Just (read digits `div` 1024)
      "Mi" -> Just (read digits)
      "Gi" -> Just (read digits * 1024)
      "" -> Just (read digits `div` 1048576)
      _ -> Nothing
    _ -> Nothing

governanceManifestFor :: PlatformNamespaceQuota -> String -> ByteString.ByteString
governanceManifestFor quota namespace =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: v1"
    , "kind: ResourceQuota"
    , "metadata: {name: platform-quota, namespace: " ++ namespace ++ "}"
    , "spec: {hard: {pods: \""
        ++ show (quotaPods quota)
        ++ "\", requests.cpu: "
        ++ show (quotaCpuRequestsMilli quota)
        ++ "m, requests.memory: "
        ++ show (quotaMemoryRequestsMiB quota)
        ++ "Mi, limits.memory: "
        ++ show (quotaMemoryLimitsMiB quota)
        ++ "Mi}}"
    , "---"
    , "apiVersion: v1"
    , "kind: LimitRange"
    , "metadata: {name: platform-limits, namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  limits:"
    , "  - type: Container"
    , "    defaultRequest: {cpu: 50m, memory: 64Mi}"
    , "    default: {memory: 512Mi}"
    ]

-- | The namespace label that grants a namespace's Pods access to Redis.
redisAccessLabel :: String
redisAccessLabel = "prodbox.io/redis-access"

-- | The selected websocket workload and explicitly labelled client
-- namespaces can reach the cache on its service port. Redis opens no
-- outbound connections.
redisNetworkPolicyManifest :: ByteString.ByteString
redisNetworkPolicyManifest =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: redis-isolation, namespace: " ++ componentNamespace PlatformRedis ++ "}"
    , "spec:"
    , "  podSelector: {matchLabels: {app: redis}}"
    , "  policyTypes: [Ingress, Egress]"
    , "  ingress:"
    , "  - from:"
    , "    - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: "
        ++ componentNamespace PlatformWebsocket
        ++ "}}"
    , "      podSelector: {matchLabels: {app.kubernetes.io/name: websocket, app.kubernetes.io/instance: websocket}}"
    , "    - namespaceSelector: {matchLabels: {" ++ redisAccessLabel ++ ": \"true\"}}"
    , "    ports: [{protocol: TCP, port: 6379}]"
    , "  egress: []"
    ]

-- | The StorageClass of volumes that live under the scope root on the node and so
-- outlive the node.
retainedStorageClass :: String
retainedStorageClass = "prodbox-retained"

applicationMinioVolumeName :: String
applicationMinioVolumeName = "application-minio-data"

applicationMinioRetainedVolume :: String -> ByteString.ByteString
applicationMinioRetainedVolume size =
  applicationRetainedVolume
    PlatformMinio
    applicationMinioVolumeName
    "data-minio-0"
    "application-minio"
    size

applicationVscodeRetainedVolume :: String -> ByteString.ByteString
applicationVscodeRetainedVolume size =
  applicationRetainedVolume PlatformVscode applicationVscodeVolumeName "data-vscode-0" "vscode" size

applicationVscodeVolumeName :: String
applicationVscodeVolumeName = "application-vscode-data"

applicationRetainedVolume
  :: PlatformComponent -> String -> String -> String -> String -> ByteString.ByteString
applicationRetainedVolume component volume claim directory size =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: storage.k8s.io/v1"
    , "kind: StorageClass"
    , "metadata: {name: " ++ retainedStorageClass ++ "}"
    , "provisioner: kubernetes.io/no-provisioner"
    , "reclaimPolicy: Retain"
    , "volumeBindingMode: WaitForFirstConsumer"
    , "---"
    , "apiVersion: v1"
    , "kind: PersistentVolume"
    , "metadata: {name: " ++ volume ++ "}"
    , "spec:"
    , "  capacity: {storage: " ++ size ++ "}"
    , "  accessModes: [ReadWriteOnce]"
    , "  persistentVolumeReclaimPolicy: Retain"
    , "  storageClassName: " ++ retainedStorageClass
    , "  claimRef: {namespace: " ++ componentNamespace component ++ ", name: " ++ claim ++ "}"
    , "  hostPath: {path: /var/lib/prodbox/" ++ directory ++ ", type: DirectoryOrCreate}"
    ]

-- | Static retained volumes for Pulsar's three StatefulSets: a no-provisioner
-- StorageClass and one hostPath PersistentVolume per claim
-- (@data-zookeeper-0@, @data-bookie-0@, @data-pulsar-broker-0@), each bound to its
-- claim by name and rooted under @/var/lib/prodbox/pulsar@, the node's mount of
-- the scope root. Reclaim policy is Retain: deleting a claim never deletes data.
pulsarRetainedVolumes :: String -> ByteString.ByteString
pulsarRetainedVolumes namespace =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: storage.k8s.io/v1"
    , "kind: StorageClass"
    , "metadata: {name: " ++ retainedStorageClass ++ "}"
    , "provisioner: kubernetes.io/no-provisioner"
    , "reclaimPolicy: Retain"
    , "volumeBindingMode: WaitForFirstConsumer"
    ]
      ++ concatMap volume ["zookeeper", "bookie", "pulsar-broker"]
 where
  volume name =
    [ "---"
    , "apiVersion: v1"
    , "kind: PersistentVolume"
    , "metadata: {name: pulsar-" ++ name ++ "}"
    , "spec:"
    , "  capacity: {storage: 2Gi}"
    , "  accessModes: [ReadWriteOnce]"
    , "  persistentVolumeReclaimPolicy: Retain"
    , "  storageClassName: " ++ retainedStorageClass
    , "  claimRef: {namespace: " ++ namespace ++ ", name: data-" ++ name ++ "-0}"
    , "  hostPath: {path: /var/lib/prodbox/pulsar/" ++ name ++ ", type: DirectoryOrCreate}"
    ]

-- | Retained volumes for a PostgreSQL cluster: the StorageClass and two hostPath
-- volumes of different sizes, one for data (1Gi) and one for the pgBackRest
-- repository (2Gi), rooted under the node's mount of the scope root. The cluster
-- manifest binds its claims to them by name ('postgresRetainedClusterManifest'),
-- so nothing depends on which claim a volume would otherwise match.
postgresRetainedVolumes :: ByteString.ByteString
postgresRetainedVolumes =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: storage.k8s.io/v1"
    , "kind: StorageClass"
    , "metadata: {name: " ++ retainedStorageClass ++ "}"
    , "provisioner: kubernetes.io/no-provisioner"
    , "reclaimPolicy: Retain"
    , "volumeBindingMode: WaitForFirstConsumer"
    ]
      ++ concatMap volume [("postgres-data", "1Gi", "data"), ("postgres-repo", "2Gi", "repo")]
 where
  volume (name, size, directory) =
    [ "---"
    , "apiVersion: v1"
    , "kind: PersistentVolume"
    , "metadata: {name: " ++ name ++ "}"
    , "spec:"
    , "  capacity: {storage: " ++ size ++ "}"
    , "  accessModes: [ReadWriteOnce]"
    , "  persistentVolumeReclaimPolicy: Retain"
    , "  storageClassName: " ++ retainedStorageClass
    , "  hostPath: {path: /var/lib/prodbox/postgres/" ++ directory ++ ", type: DirectoryOrCreate}"
    ]

-- | 'postgresClusterManifest' with its data and repository claims bound to the
-- volumes of 'postgresRetainedVolumes' by name.
postgresRetainedClusterManifest :: String -> String -> ByteString.ByteString
postgresRetainedClusterManifest namespace name =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: pgv2.percona.com/v2"
    , "kind: PerconaPGCluster"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  crVersion: \"" ++ ContainerImage.imageTag ContainerImage.harborPostgresOperatorImage ++ "\""
    , "  image: " ++ render ContainerImage.harborPostgresDatabaseImage
    , "  imagePullPolicy: IfNotPresent"
    , "  postgresVersion: 17"
    , "  instances:"
    , "  - name: instance1"
    , "    replicas: 1"
    , "    dataVolumeClaimSpec: {storageClassName: "
        ++ retainedStorageClass
        ++ ", volumeName: postgres-data, accessModes: [ReadWriteOnce], resources: {requests: {storage: 1Gi}}}"
    , "  backups:"
    , "    pgbackrest:"
    , "      image: " ++ render ContainerImage.harborPostgresPgbackrestImage
    , "      repos:"
    , "      - name: repo1"
    , "        volume: {volumeClaimSpec: {storageClassName: "
        ++ retainedStorageClass
        ++ ", volumeName: postgres-repo, accessModes: [ReadWriteOnce], resources: {requests: {storage: 2Gi}}}}"
    ]
 where
  render image =
    ContainerImage.imageRegistry image
      ++ "/"
      ++ ContainerImage.imageRepository image
      ++ ":"
      ++ ContainerImage.imageTag image

-- | A one-shot root Pod that makes @hostDirectory@ (a directory of the node's
-- scope-root mount) and everything below it owned by @uid:gid@, for workloads
-- whose containers cannot do it themselves and whose hostPath volumes ignore
-- @fsGroup@. @image@ is any registry image with @sh@ and @chown@.
ownDirectoriesPodManifest
  :: String -> String -> String -> Int -> Int -> FilePath -> ByteString.ByteString
ownDirectoriesPodManifest namespace name image uid gid hostDirectory =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: v1"
    , "kind: Pod"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  restartPolicy: Never"
    , "  containers:"
    , "  - name: own"
    , "    image: " ++ image
    , "    imagePullPolicy: IfNotPresent"
    , "    securityContext: {runAsUser: 0}"
    , "    command: [sh, -ec, \"mkdir -p /mnt/target && chown -R "
        ++ show uid
        ++ ":"
        ++ show gid
        ++ " /mnt/target && chmod -R u+rwX /mnt/target\"]"
    , "    volumeMounts: [{name: target, mountPath: /mnt/target}]"
    , "  volumes:"
    , "  - {name: target, hostPath: {path: " ++ hostDirectory ++ ", type: DirectoryOrCreate}}"
    ]

-- | The namespace label that grants a namespace's Pods access to the Pulsar broker.
pulsarAccessLabel :: String
pulsarAccessLabel = "prodbox.io/pulsar-access"

-- | Isolation for the three Pulsar workloads in @namespace@: everything is denied
-- in both directions, then only the paths the cluster needs are opened.
-- ZooKeeper accepts the broker and the bookie; the bookie accepts the broker and
-- reaches ZooKeeper; the broker accepts namespaces labelled 'pulsarAccessLabel'
-- on its two ports and reaches ZooKeeper and the bookie. Every workload may
-- resolve names (port 53); nothing else leaves the namespace.
pulsarNetworkPolicyManifest :: String -> ByteString.ByteString
pulsarNetworkPolicyManifest namespace =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines . concat $
    [ policy "pulsar-default-deny" "{}" [] []
    , policy
        "pulsar-zookeeper"
        "{matchLabels: {app: zookeeper}}"
        [from (podsOf ["pulsar-broker", "bookie"]) 2181]
        [dns]
    , policy
        "pulsar-bookie"
        "{matchLabels: {app: bookie}}"
        [from (podsOf ["pulsar-broker"]) 3181]
        [dns, to "zookeeper" 2181]
    , policy
        "pulsar-broker"
        "{matchLabels: {app: pulsar-broker}}"
        [ "  - from: [{namespaceSelector: {matchLabels: {" ++ pulsarAccessLabel ++ ": \"true\"}}}]"
        , "    ports: [{protocol: TCP, port: 6650}, {protocol: TCP, port: 8080}]"
        ]
        [dns, to "zookeeper" 2181, to "bookie" 3181]
    ]
 where
  podsOf apps =
    "["
      ++ foldr1
        (\item rest -> item ++ ", " ++ rest)
        ["{podSelector: {matchLabels: {app: " ++ app ++ "}}}" | app <- apps]
      ++ "]"
  from selectors port = "  - from: " ++ selectors ++ "\n    ports: [{protocol: TCP, port: " ++ show (port :: Int) ++ "}]"
  to app port =
    "  - to: [{podSelector: {matchLabels: {app: "
      ++ app
      ++ "}}}]\n    ports: [{protocol: TCP, port: "
      ++ show (port :: Int)
      ++ "}]"
  dns = "  - ports: [{protocol: UDP, port: 53}, {protocol: TCP, port: 53}]"
  policy :: String -> String -> [String] -> [String] -> [String]
  policy name selector ingress egress =
    [ "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  podSelector: " ++ selector
    , "  policyTypes: [Ingress, Egress]"
    , "  ingress:" ++ (if null ingress then " []" else "")
    ]
      ++ ingress
      ++ ["  egress:" ++ (if null egress then " []" else "")]
      ++ egress
      ++ ["---"]

-- | One block per component with its namespace and its image inputs.
renderServiceCatalog :: String
renderServiceCatalog =
  unlines $
    "Platform components of this build (name, namespace, image inputs):"
      : concatMap block allPlatformComponents
 where
  block component =
    (componentName component ++ "  namespace " ++ componentNamespace component)
      : map imageDescription (componentImageInputs component)
  imageDescription (PinnedPublicImage source) =
    "  " ++ source ++ maybe "  (unpinned)" ("@" ++) (publicImagePinFor source)
  imageDescription ScopedRuntimeImage = "  Prodbox runtime image built for the selected deployment"
  imageDescription (SourceBuiltImage component) =
    "  "
      ++ Text.unpack
        (bootstrapImageRepository component <> " built from " <> bootstrapImageComponentRelease component)

-- | The component with exactly this catalog name.
lookupComponent :: String -> Maybe PlatformComponent
lookupComponent requested = case [component | component <- allPlatformComponents, componentName component == requested] of
  [component] -> Just component
  _ -> Nothing

-- | The components that must be selected, and ready, before this one: every
-- workload pulls its images from the registry, Envoy Gateway needs MetalLB for its
-- address, and Keycloak needs its PostgreSQL operator.
componentDependencies :: PlatformComponent -> [PlatformComponent]
componentDependencies component = case component of
  PlatformRegistry -> []
  PlatformRedis -> [PlatformRegistry]
  PlatformCertManager -> [PlatformRegistry]
  PlatformMetalLb -> [PlatformRegistry]
  PlatformEnvoyGateway -> [PlatformRegistry, PlatformCertManager, PlatformMetalLb]
  PlatformPostgresOperator -> [PlatformRegistry]
  PlatformKeycloak -> [PlatformRegistry, PlatformPostgresOperator, PlatformEnvoyGateway]
  PlatformPulsar -> [PlatformRegistry]
  PlatformGateway -> [PlatformRegistry, PlatformCertManager]
  PlatformMinio -> [PlatformRegistry]
  PlatformApi -> [PlatformRegistry, PlatformEnvoyGateway, PlatformKeycloak]
  PlatformWebsocket -> [PlatformRegistry, PlatformEnvoyGateway, PlatformKeycloak, PlatformRedis]
  PlatformVscode -> [PlatformRegistry, PlatformEnvoyGateway, PlatformKeycloak]

-- | The given components, each after everything it depends on, in a stable order
-- (catalog order among components that do not depend on each other). Components
-- the list does not contain are not added; the caller has validated closure.
dependencyOrder :: [PlatformComponent] -> [PlatformComponent]
dependencyOrder selected = go [] [component | component <- allPlatformComponents, component `elem` selected]
 where
  go done [] = reverse done
  go done pending =
    case [ component
         | component <- pending
         , all
             (\dependency -> dependency `elem` done || dependency `notElem` pending)
             (componentDependencies component)
         ] of
      [] -> reverse done ++ pending
      (next : _) -> go (next : done) (filter (/= next) pending)

-- | A full pgBackRest backup of the named cluster to its first repository.
postgresBackupManifest :: String -> String -> String -> ByteString.ByteString
postgresBackupManifest namespace cluster name =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: pgv2.percona.com/v2"
    , "kind: PerconaPGBackup"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec: {pgCluster: " ++ cluster ++ ", repoName: repo1}"
    ]

-- | An in-place restore of the named cluster from its first repository to the end
-- of the backup (@--type=immediate@), so changes made after the backup are not
-- replayed.
postgresRestoreManifest :: String -> String -> String -> ByteString.ByteString
postgresRestoreManifest namespace cluster name =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: pgv2.percona.com/v2"
    , "kind: PerconaPGRestore"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec: {pgCluster: " ++ cluster ++ ", repoName: repo1, options: [\"--type=immediate\"]}"
    ]

-- | The registry accepts connections only on its own port and opens none. Its
-- clients are the host (through the node port, whose traffic arrives from the node
-- or bridge address, not from a Pod) and the kubelet (host network); neither is
-- subject to a Pod policy, so the policy constrains Pod-to-Pod reach and the
-- registry's own egress, and nothing else.
registryNetworkPolicyManifest :: ByteString.ByteString
registryNetworkPolicyManifest =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: registry-isolation, namespace: " ++ componentNamespace PlatformRegistry ++ "}"
    , "spec:"
    , "  podSelector: {matchLabels: {app: registry}}"
    , "  policyTypes: [Ingress, Egress]"
    , "  ingress:"
    , "  - ports: [{protocol: TCP, port: 5000}]"
    , "  egress: []"
    ]

-- | Ingress-only policy for an operator component's control-plane Pods: only the
-- listed TCP ports accept connections. Egress is left open because these Pods
-- must reach the API server and, for cert-manager, the issuers; node-network
-- clients (the API server calling a webhook, the kubelet) are not subject to a
-- Pod policy. The selector excludes data-plane Pods, whose listener ports are
-- set at run time.
controlPlaneIngressPolicyManifest :: String -> String -> String -> [Int] -> ByteString.ByteString
controlPlaneIngressPolicyManifest namespace name selector ports =
  ByteString.pack . map (fromIntegral . fromEnum) . unlines $
    [ "apiVersion: networking.k8s.io/v1"
    , "kind: NetworkPolicy"
    , "metadata: {name: " ++ name ++ ", namespace: " ++ namespace ++ "}"
    , "spec:"
    , "  podSelector: " ++ selector
    , "  policyTypes: [Ingress]"
    , "  ingress:"
    , "  - ports: [" ++ concatMap' ["{protocol: TCP, port: " ++ show port ++ "}" | port <- ports] ++ "]"
    ]
 where
  concatMap' items = case items of
    [] -> ""
    [item] -> item
    item : rest -> item ++ ", " ++ concatMap' rest
