{-# LANGUAGE OverloadedStrings #-}

-- | Deploy the Authority Backup adapter runtime into a test environment.
--
-- The adapter is the single writer that backs the Authority's envelope and
-- blob state up to its S3 prefix, and it is member zero of the first-reconcile
-- plan: the Authority admits no other AWS-admin request until the backup
-- credential and first copy exist. It reuses the locally imported runtime image
-- (pull policy @Never@), takes its bucket and region from the caller (the test
-- fixture's backend coordinates), points its Vault address at the management
-- Vault and applies the namespace, ServiceAccount, ConfigMap, Deployment,
-- Service and the recovery-observer role. The chart's isolation NetworkPolicy is
-- not applied by this slice.
module Prodbox.Control.AuthorityBackupDeploy
  ( deployAuthorityBackup
  , authorityBackupNamespace
  , authorityBackupObserverManifest
  ) where

import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.BrokerDeploy (runtimeImageTag, runtimeRepository)
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshot)
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.ServiceSupport (ServiceStep (..), run)
import Prodbox.Control.TargetAgentDeploy (replaceAll, roleDhall)
import Prodbox.ControlPlane.AuthorityBackupWriterInventory (authorityBackupNamespace)
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage (..), valuesForAuthorityBackupAt)

-- | Deploy against the given backend (bucket and region).
deployAuthorityBackup :: BootstrapProjection -> Text -> Text -> IO [ServiceStep]
deployAuthorityBackup bootstrap bucket region = do
  selected <- withKindKubeconfigSnapshot bootstrap (applyBackup bootstrap bucket region)
  pure $ case selected of
    Left _ ->
      [ServiceStep "authority-backup-kubeconfig" False "the selected control kubeconfig was refused"]
    Right steps -> steps

applyBackup :: BootstrapProjection -> Text -> Text -> FilePath -> IO [ServiceStep]
applyBackup bootstrap bucket region kubeconfig = do
  let scope = bootstrapScope bootstrap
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
    Right (0, out, _) -> do
      let imageId = filter (`notElem` ("\n\r " :: String)) out
          image =
            ResolvedCustomImage
              runtimeRepository
              (drop 1 (dropWhile (/= ':') (drop (length runtimeRepository) tag)))
              (Just imageId)
              (Just imageId)
      case valuesForAuthorityBackupAt
        bucket
        region
        clusterId
        authorityBackupNamespace
        "authority-backup"
        (Just image) of
        Left refusal -> pure [ServiceStep "authority-backup-config" False refusal]
        Right values -> case roleDhall values of
          Nothing ->
            pure
              [ServiceStep "authority-backup-config" False "the generated values carry no role configuration"]
          Just dhall -> do
            let patched =
                  replaceAll
                    "vault.vault.svc.cluster.local"
                    ("vault." ++ managementNamespace ++ ".svc.cluster.local")
                    dhall
            applied <- kubectl 90 ["apply", "-f", "-"] (ByteString8.pack (manifest tag imageId patched))
            case applied of
              Right (0, _, _) -> do
                ready <- waitRunning kubectl
                pure
                  [ ServiceStep "authority-backup-config" True "role configuration rendered"
                  , ServiceStep "authority-backup-apply" True "manifests applied"
                  , ready
                  ]
              Right (code, _, err) ->
                pure
                  [ ServiceStep
                      "authority-backup-apply"
                      False
                      ("kubectl apply exit " ++ show code ++ ": " ++ take 300 err)
                  ]
              Left failure -> pure [ServiceStep "authority-backup-apply" False failure]
    _ ->
      pure
        [ ServiceStep
            "authority-backup-image"
            False
            "the runtime image is not present locally; run `control services` first"
        ]

-- | The adapter's readiness is withheld until its store credential exists, and
-- first-reconcile genesis creates that credential, so a freshly deployed
-- adapter is Running and not Ready. Deploy accepts exactly that state and says
-- so; it never reports Ready.
waitRunning
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO ServiceStep
waitRunning kubectl = do
  running <-
    kubectl
      240
      [ "-n"
      , authorityBackupNamespace
      , "wait"
      , "--for=jsonpath={.status.phase}=Running"
      , "pod"
      , "-l"
      , "app.kubernetes.io/name=prodbox-authority-backup"
      , "--timeout=200s"
      ]
      ByteString.empty
  case running of
    Right (0, _, _) ->
      pure
        ( ServiceStep
            "authority-backup-running"
            True
            "the Pod is Running; readiness is withheld until first-reconcile genesis creates its store credential"
        )
    _ -> do
      logs <-
        kubectl
          60
          ["-n", authorityBackupNamespace, "logs", "deploy/authority-backup", "--tail=40"]
          ByteString.empty
      pure
        ( ServiceStep
            "authority-backup-running"
            False
            ( "the Pod did not reach Running; log tail: "
                ++ either id (\(_, out, err) -> take 1500 (out ++ err)) logs
            )
        )

manifest :: String -> String -> String -> String
manifest tag imageId dhall =
  authorityBackupObserverManifest
    ++ unlines
      [ "---"
      , "apiVersion: v1"
      , "kind: ServiceAccount"
      , "metadata: {name: prodbox-authority-backup, namespace: " ++ authorityBackupNamespace ++ "}"
      , "---"
      , "apiVersion: v1"
      , "kind: ConfigMap"
      , "metadata: {name: authority-backup-config, namespace: " ++ authorityBackupNamespace ++ "}"
      , "data:"
      , "  config.dhall: |"
      ]
    ++ unlines (map ("    " ++) (lines dhall))
    ++ unlines
      [ "---"
      , "apiVersion: apps/v1"
      , "kind: Deployment"
      , "metadata: {name: authority-backup, namespace: "
          ++ authorityBackupNamespace
          ++ ", labels: "
          ++ labels
          ++ "}"
      , "spec:"
      , "  replicas: 1"
      , "  strategy: {type: Recreate}"
      , "  selector: {matchLabels: {app.kubernetes.io/name: prodbox-authority-backup}}"
      , "  template:"
      , "    metadata:"
      , "      labels: " ++ labels
      , "      annotations: {prodbox.io/image-build-id: \"" ++ imageId ++ "\"}"
      , "    spec:"
      , "      serviceAccountName: prodbox-authority-backup"
      , "      containers:"
      , "      - name: authority-backup"
      , "        image: " ++ tag
      , "        imagePullPolicy: Never"
      , "        args: [authority-backup, start, --config, /etc/authority-backup/config/config.dhall]"
      , "        ports: [{name: authority, containerPort: "
          ++ show controlPlaneListenPort
          ++ ", protocol: TCP}]"
      , "        livenessProbe: {httpGet: {path: /healthz, port: authority}, initialDelaySeconds: 5, periodSeconds: 15, timeoutSeconds: 1, failureThreshold: 3}"
      , "        readinessProbe: {httpGet: {path: /readyz, port: authority}, initialDelaySeconds: 3, periodSeconds: 10, timeoutSeconds: 1, failureThreshold: 6}"
      , "        resources: {requests: {cpu: 100m, memory: 256Mi}, limits: {cpu: 100m, memory: 256Mi}}"
      , "        volumeMounts:"
      , "        - {name: config, mountPath: /etc/authority-backup/config, readOnly: true}"
      , "      volumes:"
      , "      - {name: config, configMap: {name: authority-backup-config}}"
      , "---"
      , "apiVersion: v1"
      , "kind: Service"
      , "metadata: {name: authority-backup, namespace: "
          ++ authorityBackupNamespace
          ++ ", labels: "
          ++ labels
          ++ "}"
      , "spec: {type: ClusterIP, selector: {app.kubernetes.io/name: prodbox-authority-backup}, ports: [{name: authority, port: "
          ++ show controlPlaneListenPort
          ++ ", targetPort: authority, protocol: TCP}]}"
      ]
 where
  labels = "{app.kubernetes.io/name: prodbox-authority-backup, app.kubernetes.io/part-of: prodbox}"

-- | This Role can be reconciled while the original writer stays unchanged.
authorityBackupObserverManifest :: String
authorityBackupObserverManifest =
  unlines
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: " ++ authorityBackupNamespace ++ "}"
    , "---"
    , "apiVersion: rbac.authorization.k8s.io/v1"
    , "kind: Role"
    , "metadata: {name: authority-backup-recovery-observer, namespace: "
        ++ authorityBackupNamespace
        ++ "}"
    , "rules:"
    , "- {apiGroups: [apps], resources: [deployments], resourceNames: [authority-backup], verbs: [get]}"
    , "- {apiGroups: [apps], resources: [deployments, replicasets], verbs: [list]}"
    , "- {apiGroups: [\"\"], resources: [pods], verbs: [list]}"
    , "---"
    , "apiVersion: rbac.authorization.k8s.io/v1"
    , "kind: RoleBinding"
    , "metadata: {name: authority-backup-recovery-observer, namespace: "
        ++ authorityBackupNamespace
        ++ "}"
    , "roleRef: {apiGroup: rbac.authorization.k8s.io, kind: Role, name: authority-backup-recovery-observer}"
    , "subjects: [{kind: ServiceAccount, name: prodbox-lifecycle-authority, namespace: lifecycle-authority}]"
    ]
