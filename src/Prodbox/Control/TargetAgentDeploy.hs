{-# LANGUAGE OverloadedStrings #-}

-- | Deploy the Target Secret Agent runtime into a test environment, next to the
-- Authority. The agent registers and observes the Vault Target that receives
-- generated operational material, so the Credential Provisioner's delivery step
-- needs it running.
--
-- It reuses the locally imported runtime image (pull policy @Never@, no
-- registry), renders the role's Dhall configuration with the repository's own
-- generator, points its Vault address at the management Vault and applies the
-- namespace, ServiceAccounts, ConfigMap, Deployment, Service and the chart's
-- worker-controller and recovery-observer roles. Readiness is read from the
-- Pod; on failure the tail of the container log is reported. The chart's
-- isolation NetworkPolicy is not applied by this slice.
module Prodbox.Control.TargetAgentDeploy
  ( deployTargetAgent
  , targetAgentNamespace
  , roleDhall
  , rolloutFields
  , replaceAll
  , waitDeploymentReady
  ) where

import Data.Aeson qualified as Aeson
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.List (isPrefixOf)
import Data.Text qualified as Text
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Control.BrokerDeploy (runtimeImageTag, runtimeRepository)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.ServiceSupport (ServiceStep (..), run)
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage (..), valuesForTargetSecretAgent)
import System.FilePath ((</>))

targetAgentNamespace :: String
targetAgentNamespace = "target-secret-agent"

deployTargetAgent :: BootstrapProjection -> IO [ServiceStep]
deployTargetAgent bootstrap = do
  let scope = bootstrapScope bootstrap
      kubeconfig = scopeRoot scope </> "control" </> "kubeconfig"
      socket = bootstrapRuntimeSocket bootstrap
      clusterId = Text.pack (scopeKindName scope)
      docker arguments = run 60 "/usr/bin/docker" (["--host", "unix://" ++ socket] ++ arguments) ByteString.empty
      kubectl seconds arguments input =
        run
          seconds
          "/usr/bin/kubectl"
          (["--kubeconfig", kubeconfig, "--request-timeout=60s"] ++ arguments)
          input
  tag <- runtimeImageTag
  identified <- docker ["inspect", "--format", "{{.Id}}", tag]
  case identified of
    Right (0, out, _) ->
      deployWithImage clusterId tag (filter (`notElem` ("\n\r " :: String)) out) kubectl
    _ ->
      pure
        [ ServiceStep
            "target-agent-image"
            False
            "the runtime image is not present locally; run `control services` first"
        ]

deployWithImage
  :: Text.Text
  -> String
  -> String
  -> (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO [ServiceStep]
deployWithImage clusterId tag imageId kubectl =
  case valuesForTargetSecretAgent clusterId targetAgentNamespace "target-secret-agent" (Just image) of
    Left refusal -> pure [ServiceStep "target-agent-config" False refusal]
    Right values -> case (roleDhall values, rolloutFields values) of
      (Just dhall, Just (identity, rollout)) -> do
        let patched =
              replaceAll
                "vault.vault.svc.cluster.local"
                ("vault." ++ managementNamespace ++ ".svc.cluster.local")
                dhall
        applied <-
          kubectl 90 ["apply", "-f", "-"] (ByteString8.pack (manifest tag patched identity rollout))
        case applied of
          Right (0, _, _) -> do
            ready <- waitReady kubectl
            pure
              [ ServiceStep "target-agent-config" True "role configuration rendered"
              , ServiceStep "target-agent-apply" True "manifests applied"
              , ready
              ]
          Right (code, _, err) ->
            pure
              [ ServiceStep "target-agent-apply" False ("kubectl apply exit " ++ show code ++ ": " ++ take 300 err)
              ]
          Left failure -> pure [ServiceStep "target-agent-apply" False failure]
      _ ->
        pure
          [ ServiceStep
              "target-agent-config"
              False
              "the generated values carry no role configuration or identity"
          ]
 where
  repository = runtimeRepository
  image =
    ResolvedCustomImage
      repository
      (drop 1 (dropWhile (/= ':') (drop (length repository) tag)))
      (Just imageId)
      (Just imageId)

roleDhall :: Aeson.Value -> Maybe String
roleDhall values = field ["config", "roleDhall"] values

rolloutFields :: Aeson.Value -> Maybe (String, String)
rolloutFields values =
  (,)
    <$> field ["global", "targetAgentIdentity"] values
    <*> field ["global", "targetAgentRolloutDigest"] values

field :: [String] -> Aeson.Value -> Maybe String
field [] (Aeson.String text) = Just (Text.unpack text)
field (key : rest) (Aeson.Object object) = KeyMap.lookup (Key.fromString key) object >>= field rest
field _ _ = Nothing

replaceAll :: String -> String -> String -> String
replaceAll needle replacement = go
 where
  go [] = []
  go text@(c : rest)
    | needle `isPrefixOf` text = replacement ++ go (drop (length needle) text)
    | otherwise = c : go rest

waitReady
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO ServiceStep
waitReady = waitDeploymentReady targetAgentNamespace "target-secret-agent" "target-agent-ready"

-- | Wait for one Deployment's rollout and, on failure, report its log tail.
waitDeploymentReady
  :: String
  -> String
  -> String
  -> (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO ServiceStep
waitDeploymentReady namespace deployment stepName kubectl = do
  rolled <-
    kubectl
      240
      ["-n", namespace, "rollout", "status", "deployment/" ++ deployment, "--timeout=200s"]
      ByteString.empty
  case rolled of
    Right (0, _, _) ->
      pure (ServiceStep stepName True "the Deployment rolled out and its Pod is Ready")
    _ -> do
      logs <-
        kubectl
          60
          ["-n", namespace, "logs", "deploy/" ++ deployment, "--tail=40"]
          ByteString.empty
      pure
        ( ServiceStep
            stepName
            False
            ( "the Pod did not become Ready; log tail: "
                ++ either id (\(_, out, err) -> take 1500 (out ++ err)) logs
            )
        )

manifest :: String -> String -> String -> String -> String
manifest tag dhall identity rollout =
  unlines
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: " ++ targetAgentNamespace ++ "}"
    , "---"
    , "apiVersion: v1"
    , "kind: ServiceAccount"
    , "metadata: {name: prodbox-target-secret-agent, namespace: " ++ targetAgentNamespace ++ "}"
    , "---"
    , "apiVersion: v1"
    , "kind: ServiceAccount"
    , "metadata: {name: prodbox-target-secret-worker, namespace: " ++ targetAgentNamespace ++ "}"
    , "---"
    , "apiVersion: v1"
    , "kind: ConfigMap"
    , "metadata: {name: target-secret-agent-config, namespace: " ++ targetAgentNamespace ++ "}"
    , "data:"
    , "  config.dhall: |"
    ]
    ++ unlines (map ("    " ++) (lines dhall))
    ++ unlines
      [ "---"
      , "apiVersion: apps/v1"
      , "kind: Deployment"
      , "metadata:"
      , "  name: target-secret-agent"
      , "  namespace: " ++ targetAgentNamespace
      , "  labels: " ++ labels
      , "  annotations: {prodbox.io/target-agent-identity: \""
          ++ identity
          ++ "\", prodbox.io/target-agent-rollout-digest: \""
          ++ rollout
          ++ "\"}"
      , "spec:"
      , "  replicas: 1"
      , "  strategy: {type: Recreate}"
      , "  selector: {matchLabels: {app.kubernetes.io/name: prodbox-target-secret-agent}}"
      , "  template:"
      , "    metadata:"
      , "      labels: " ++ labels
      , "      annotations: {prodbox.io/target-agent-identity: \""
          ++ identity
          ++ "\", prodbox.io/target-agent-rollout-digest: \""
          ++ rollout
          ++ "\", prodbox.io/image-build-id: \""
          ++ rollout
          ++ "\"}"
      , "    spec:"
      , "      serviceAccountName: prodbox-target-secret-agent"
      , "      containers:"
      , "      - name: target-secret-agent"
      , "        image: " ++ tag
      , "        imagePullPolicy: Never"
      , "        args: [target-secret-agent, start, --config, /etc/target-secret-agent/config/config.dhall]"
      , "        ports: [{name: target, containerPort: "
          ++ show controlPlaneListenPort
          ++ ", protocol: TCP}]"
      , "        livenessProbe: {httpGet: {path: /healthz, port: target}, initialDelaySeconds: 5, periodSeconds: 15, timeoutSeconds: 1, failureThreshold: 3}"
      , "        readinessProbe: {httpGet: {path: /readyz, port: target}, initialDelaySeconds: 3, periodSeconds: 10, timeoutSeconds: 1, failureThreshold: 6}"
      , "        resources: {requests: {cpu: 100m, memory: 256Mi}, limits: {cpu: 100m, memory: 256Mi}}"
      , "        volumeMounts:"
      , "        - {name: config, mountPath: /etc/target-secret-agent/config, readOnly: true}"
      , "        - {name: controller-auditor-identity, mountPath: /var/run/secrets/prodbox-target-controller, readOnly: true}"
      , "      volumes:"
      , "      - {name: config, configMap: {name: target-secret-agent-config}}"
      , "      - name: controller-auditor-identity"
      , "        projected:"
      , "          sources:"
      , "          - serviceAccountToken: {path: token, audience: prodbox-control-plane, expirationSeconds: 600}"
      , "---"
      , "apiVersion: v1"
      , "kind: Service"
      , "metadata: {name: target-secret-agent, namespace: "
          ++ targetAgentNamespace
          ++ ", labels: "
          ++ labels
          ++ "}"
      , "spec: {type: ClusterIP, selector: {app.kubernetes.io/name: prodbox-target-secret-agent}, ports: [{name: target, port: "
          ++ show controlPlaneListenPort
          ++ ", targetPort: target, protocol: TCP}]}"
      , "---"
      , "apiVersion: rbac.authorization.k8s.io/v1"
      , "kind: Role"
      , "metadata: {name: prodbox-target-secret-worker-controller, namespace: "
          ++ targetAgentNamespace
          ++ "}"
      , "rules:"
      , "- {apiGroups: [batch], resources: [jobs], verbs: [create, get, list, watch, delete]}"
      , "- {apiGroups: [\"\"], resources: [pods], verbs: [get, list, watch, delete]}"
      , "- {apiGroups: [\"\"], resources: [serviceaccounts], resourceNames: [prodbox-target-secret-worker], verbs: [get]}"
      , "- {apiGroups: [\"\"], resources: [pods/attach], verbs: [create, get]}"
      , "- {apiGroups: [apps], resources: [deployments], resourceNames: [target-secret-agent], verbs: [get]}"
      , "---"
      , "apiVersion: rbac.authorization.k8s.io/v1"
      , "kind: RoleBinding"
      , "metadata: {name: prodbox-target-secret-worker-controller, namespace: "
          ++ targetAgentNamespace
          ++ "}"
      , "roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: prodbox-target-secret-worker-controller}"
      , "subjects:"
      , "- {kind: ServiceAccount, name: prodbox-target-secret-agent, namespace: "
          ++ targetAgentNamespace
          ++ "}"
      , "- {kind: ServiceAccount, name: prodbox-credential-provisioner, namespace: credential-provisioner}"
      , "- {kind: ServiceAccount, name: prodbox-external-material-ingress, namespace: credential-provisioner}"
      , "- {kind: ServiceAccount, name: prodbox-lifecycle-authority, namespace: lifecycle-authority}"
      , "---"
      , "apiVersion: rbac.authorization.k8s.io/v1"
      , "kind: Role"
      , "metadata: {name: target-secret-agent-recovery-observer, namespace: " ++ targetAgentNamespace ++ "}"
      , "rules: [{apiGroups: [apps], resources: [deployments], resourceNames: [target-secret-agent], verbs: [get]}]"
      , "---"
      , "apiVersion: rbac.authorization.k8s.io/v1"
      , "kind: RoleBinding"
      , "metadata: {name: target-secret-agent-recovery-observer, namespace: " ++ targetAgentNamespace ++ "}"
      , "roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: target-secret-agent-recovery-observer}"
      , "subjects: [{kind: ServiceAccount, name: prodbox-lifecycle-authority, namespace: lifecycle-authority}]"
      ]
 where
  labels = "{app.kubernetes.io/name: prodbox-target-secret-agent, app.kubernetes.io/part-of: prodbox}"
