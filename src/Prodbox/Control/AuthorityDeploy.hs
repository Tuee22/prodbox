{-# LANGUAGE OverloadedStrings #-}

-- | Deploy the repository's real Lifecycle Authority runtime into a test
-- environment next to the pinned MinIO, Vault and Bootstrap Broker. It reuses
-- the Broker's locally built runtime image (already imported into the node, so
-- no registry is involved), renders the role's Dhall configuration with the
-- repository's own generator and points its Vault address at the management
-- Vault, and applies a namespace, ServiceAccount, ConfigMap, Deployment and
-- Service. Readiness is read from the Pod itself; on failure the tail of the
-- container log is reported so the next precondition can be read directly.
module Prodbox.Control.AuthorityDeploy
  ( deployAuthority
  , deployAuthorityWithAdmission
  , deployPublishedAuthority
  , renderPublishedAuthority
  , authorityNamespace
  , RetainedAuthorityJournal (..)
  , observeRetainedAuthorityJournal
  , retainedAuthorityCustody
  , authorityJournalDirectoryName
  ) where

import Control.Concurrent (threadDelay)
import Control.Exception (IOException, bracket, try)
import Data.Aeson ((.=))
import Data.Aeson qualified as Aeson
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types qualified as AesonTypes
import Data.Bits ((.&.))
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.List (isInfixOf)
import Data.Text qualified as Text
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapRootGeneration
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope
  ( ScopeGenerationObservation (ScopeGenerationMatches)
  , observeScopeGeneration
  , scopeKindName
  , scopeRoot
  , withScopeRootDescriptor
  )
import Prodbox.Control.AuthorityBackupDeploy (authorityBackupObserverManifest)
import Prodbox.Control.BrokerDeploy (runtimeImageTag, runtimeRepository)
import Prodbox.Control.KindArchiveTransaction (kindArchivePendingAbsent)
import Prodbox.Control.KindIntent
  ( KindIntentObservation (KindIntentMissing)
  , observeKindTeardownAdmission
  )
import Prodbox.Control.KindKubeconfigFile (withKindKubeconfigSnapshot)
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.KindNodeBootstrap
  ( JournalRecordObservation (..)
  , observeJournalRecord
  , writeJournalRecord
  )
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.ManagementRestore (managementRestoreIdle)
import Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage
  , observeRecordedRuntimeImage
  , publishedTag
  , resolvePublishedRuntimeImage
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..), run, stageDaemonImageStep)
import Prodbox.Control.TargetAgentDeploy (rolloutFields, waitDeploymentReady)
import Prodbox.ControlPlane.AdmissionJournalMirror
  ( JournalRemovalFence (JournalRemovalFenceAbsent)
  , journalCustodyMountDirectory
  , journalMountDirectory
  , observeJournalRemovalFence
  , withJournalCustodyLease
  )
import Prodbox.ControlPlane.AuthorityJournalReadServer (journalReadServiceAccount)
import Prodbox.ControlPlane.ListenPort (authorityJournalReadPort, controlPlaneListenPort)
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage (..), valuesForLifecycleAuthority)
import Prodbox.Minio.ObjectStoreTypes (defaultObjectStoreBucket)
import System.FilePath ((</>))
import System.IO.Error (isDoesNotExistError)
import System.Posix.Directory qualified as PosixDirectory
import System.Posix.Files (FileStatus, deviceID, fileID, fileMode, fileOwner, getFdStatus)
import System.Posix.IO qualified as Posix
import System.Posix.Types (Fd (..))
import System.Posix.Unistd (fileSynchronise)
import System.Posix.User (getEffectiveGroupID, getEffectiveUserID)
import System.Timeout (timeout)

authorityNamespace :: String
authorityNamespace = "lifecycle-authority"

deployAuthority :: BootstrapProjection -> IO [ServiceStep]
deployAuthority bootstrap = deployAuthorityWithAdmission bootstrap (pure True)

deployAuthorityWithAdmission :: BootstrapProjection -> IO Bool -> IO [ServiceStep]
deployAuthorityWithAdmission bootstrap authorized = do
  outcome <- withKindLease bootstrap $ \stable -> do
    checkpoint <- observeKindTeardownAdmission bootstrap
    archive <- withScopeRootDescriptor (bootstrapScope bootstrap) $ \root sameRoot ->
      (&&) <$> kindArchivePendingAbsent root <*> sameRoot
    idle <- managementRestoreIdle bootstrap
    held <- stable
    admitted <- authorized
    if checkpoint == KindIntentMissing && archive == Right True && idle && held && admitted
      then do
        journal <- prepareRetainedJournal bootstrap
        ready <- stable
        if journal && ready
          then do
            permitted <- retainedJournalAllowsDeployment bootstrap stable
            if permitted
              then deployUnderLease bootstrap stable
              else
                pure
                  [ ServiceStep
                      "authority-admission"
                      False
                      "a control removal is retained or the journal lease is unavailable"
                  ]
          else pure [ServiceStep "authority-journal" False "the retained journal root could not be confirmed"]
      else
        pure
          [ ServiceStep "authority-admission" False "the selected Authority deployment admission is unconfirmed"
          ]
  pure $ case outcome of
    Right (KindLeaseCompleted steps) -> steps
    _ ->
      [ ServiceStep
          "authority-admission"
          False
          "the scope lease or deployment closing observation is unconfirmed"
      ]

-- | Refresh the already-enrolled Authority while the credential flow holds
-- the scope lease. The Agent and the provisioner's outbox use the same
-- published manifest for their selected Target identity.
deployPublishedAuthority
  :: BootstrapProjection -> IO Bool -> PublishedRuntimeImage -> IO [ServiceStep]
deployPublishedAuthority bootstrap stable published = do
  checkpoint <- observeKindTeardownAdmission bootstrap
  archive <- withScopeRootDescriptor (bootstrapScope bootstrap) $ \root sameRoot ->
    (&&) <$> kindArchivePendingAbsent root <*> sameRoot
  idle <- managementRestoreIdle bootstrap
  permitted <- retainedJournalAllowsDeployment bootstrap stable
  if checkpoint == KindIntentMissing && archive == Right True && idle && permitted
    then
      applyPublishedAuthorityDeployment
        bootstrap
        stable
        published
        ( \kubectl -> do
            ready <- waitDeploymentReady authorityNamespace "lifecycle-authority" "authority-ready" kubectl
            pure [ready]
        )
    else
      pure
        [ ServiceStep "authority-admission" False "the selected Authority deployment admission is unconfirmed"
        ]

retainedJournalAllowsDeployment :: BootstrapProjection -> IO Bool -> IO Bool
retainedJournalAllowsDeployment bootstrap stable = do
  permitted <- withJournalCustodyLease (retainedAuthorityCustody bootstrap) $ \custody custodyStable -> do
    fence <- observeJournalRemovalFence custody ByteString.empty
    valid <- (&&) <$> custodyStable <*> stable
    retained <- observeRetainedAuthorityJournal bootstrap
    pure (fence == JournalRemovalFenceAbsent && valid && retained == RetainedAuthorityJournalBound)
  pure (permitted == Just True)

data RetainedAuthorityJournal
  = RetainedAuthorityJournalAbsent
  | RetainedAuthorityJournalReserved
  | RetainedAuthorityJournalBound
  | RetainedAuthorityJournalUnconfirmed
  deriving (Eq, Show)

journalDirectoryName, journalCustodyName, journalIntentName, journalBindingName :: FilePath
journalDirectoryName = "authority-journal"

authorityJournalDirectoryName :: FilePath
authorityJournalDirectoryName = journalDirectoryName
journalCustodyName = "authority-journal-custody"
journalIntentName = "authority-journal-intent.json"
journalBindingName = "authority-journal-binding.json"

retainedAuthorityCustody :: BootstrapProjection -> FilePath
retainedAuthorityCustody bootstrap = scopeRoot (bootstrapScope bootstrap) </> journalCustodyName

journalIntent :: BootstrapProjection -> Aeson.Value
journalIntent bootstrap =
  Aeson.object
    [ "schema_version" .= (2 :: Int)
    , "kind_name" .= scopeKindName (bootstrapScope bootstrap)
    , "root_generation" .= bootstrapRootGeneration bootstrap
    ]

journalBinding :: BootstrapProjection -> FileStatus -> FileStatus -> Aeson.Value
journalBinding bootstrap directory custody =
  Aeson.object
    [ "intent" .= journalIntent bootstrap
    , "journal" .= directoryIdentity directory
    , "custody" .= directoryIdentity custody
    ]

directoryIdentity :: FileStatus -> (Integer, Integer)
directoryIdentity status = (toInteger (deviceID status), toInteger (fileID status))

journalDirectoryFlags :: Posix.OpenFileFlags
journalDirectoryFlags =
  Posix.defaultFileFlags {Posix.nofollow = True, Posix.cloexec = True, Posix.directory = True}

observeRetainedAuthorityJournal :: BootstrapProjection -> IO RetainedAuthorityJournal
observeRetainedAuthorityJournal bootstrap = do
  let scope = bootstrapScope bootstrap
  observed <- timeout 15000000 $ withScopeRootDescriptor scope $ \root sameRoot -> do
    intent <- observeJournalRecord bootstrap journalIntentName
    binding <- observeJournalRecord bootstrap journalBindingName
    let observeDirectory name = do
          let open = Posix.openFdAt (Just root) name Posix.ReadOnly journalDirectoryFlags
          try $ bracket open Posix.closeFd $ \directory -> do
            original <- getFdStatus directory
            named <- bracket open Posix.closeFd getFdStatus
            pure (if directoryIdentity original == directoryIdentity named then Just named else Nothing)
    status <- observeDirectory journalDirectoryName
    custody <- observeDirectory journalCustodyName
    generation <- observeScopeGeneration scope (Text.unpack (bootstrapRootGeneration bootstrap))
    confirmed <- sameRoot
    owner <- getEffectiveUserID
    let safeDirectory entry = fileOwner entry == owner && fileMode entry .&. 0o7777 == 0o700
    pure $ case (confirmed && generation == Right ScopeGenerationMatches, intent, binding, status, custody) of
      (True, JournalRecordMissing, JournalRecordMissing, Left failure, Left custodyFailure)
        | isDoesNotExistError failure && isDoesNotExistError custodyFailure ->
            RetainedAuthorityJournalAbsent
      (True, JournalRecordObserved intended, JournalRecordMissing, Left failure, Left custodyFailure)
        | intended == journalIntent bootstrap
        , isDoesNotExistError failure && isDoesNotExistError custodyFailure ->
            RetainedAuthorityJournalReserved
      ( True
        , JournalRecordObserved intended
        , JournalRecordObserved bound
        , Right (Just directory)
        , Right (Just floorDirectory)
        )
          | intended == journalIntent bootstrap
          , bound == journalBinding bootstrap directory floorDirectory
          , safeDirectory directory
          , safeDirectory floorDirectory ->
              RetainedAuthorityJournalBound
      _ -> RetainedAuthorityJournalUnconfirmed
  pure $ case observed of
    Just (Right result) -> result
    _ -> RetainedAuthorityJournalUnconfirmed

-- Reserve both retained directories before applying the Authority. The binding
-- survives loss of either directory so deploy cannot silently recreate it.
prepareRetainedJournal :: BootstrapProjection -> IO Bool
prepareRetainedJournal bootstrap = do
  initial <- observeRetainedAuthorityJournal bootstrap
  case initial of
    RetainedAuthorityJournalBound -> pure True
    RetainedAuthorityJournalUnconfirmed -> pure False
    RetainedAuthorityJournalReserved -> bindDirectories
    RetainedAuthorityJournalAbsent -> do
      written <- writeJournalRecord bootstrap journalIntentName (journalIntent bootstrap)
      reserved <- observeRetainedAuthorityJournal bootstrap
      if written && reserved == RetainedAuthorityJournalReserved then bindDirectories else pure False
 where
  bindDirectories = do
    prepared <- withScopeRootDescriptor (bootstrapScope bootstrap) $ \root@(Fd descriptor) sameRoot -> do
      created <- try $ do
        let create name = do
              PosixDirectory.createDirectory ("/proc/self/fd" </> show descriptor </> name) 0o700
              bracket
                (Posix.openFdAt (Just root) name Posix.ReadOnly journalDirectoryFlags)
                Posix.closeFd
                $ \directory -> fileSynchronise directory >> getFdStatus directory
        journal <- create journalDirectoryName
        custody <- create journalCustodyName
        fileSynchronise root
        held <- sameRoot
        if held
          then writeJournalRecord bootstrap journalBindingName (journalBinding bootstrap journal custody)
          else pure False
      pure (either (const False) id (created :: Either IOException Bool))
    confirmed <- observeRetainedAuthorityJournal bootstrap
    pure (prepared == Right True && confirmed == RetainedAuthorityJournalBound)

deployUnderLease :: BootstrapProjection -> IO Bool -> IO [ServiceStep]
deployUnderLease bootstrap stable = do
  retained <- observeRecordedRuntimeImage bootstrap
  case retained of
    Left refusal -> pure [ServiceStep "authority-image" False refusal]
    Right Nothing -> deployLocal
    Right (Just published) -> applyPublishedAuthorityDeployment bootstrap stable published seedAndWait
 where
  scope = bootstrapScope bootstrap
  clusterId = Text.pack (scopeKindName scope)
  deployLocal = do
    let socket = bootstrapRuntimeSocket bootstrap
        docker arguments = run 60 "/usr/bin/docker" (["--host", "unix://" ++ socket] ++ arguments) ByteString.empty
    tag <- runtimeImageTag
    uid <- getEffectiveUserID
    gid <- getEffectiveGroupID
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
        applyAuthorityDeployment
          bootstrap
          (renderAuthorityDeployment clusterId image tag (toInteger uid) (toInteger gid))
          seedAndWait
      _ ->
        pure
          [ ServiceStep
              "authority-image"
              False
              "the runtime image is not present locally; run `control services` first"
          ]
  seedAndWait kubectl = do
    seeded <- seedStore kubectl
    if serviceStepOk seeded
      then do
        _ <-
          kubectl
            60
            [ "-n"
            , authorityNamespace
            , "delete"
            , "pod"
            , "-l"
            , "app.kubernetes.io/name=prodbox-lifecycle-authority"
            , "--wait=true"
            ]
            ByteString.empty
        ready <- waitReady kubectl
        pure [seeded, ready]
      else pure [seeded]

applyPublishedAuthorityDeployment
  :: BootstrapProjection
  -> IO Bool
  -> PublishedRuntimeImage
  -> ( (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
       -> IO [ServiceStep]
     )
  -> IO [ServiceStep]
applyPublishedAuthorityDeployment bootstrap stable published finish = do
  uid <- getEffectiveUserID
  gid <- getEffectiveGroupID
  case renderPublishedAuthority clusterId reference (toInteger uid) (toInteger gid) published of
    Left refusal -> pure [ServiceStep "authority-config" False refusal]
    Right rendered -> do
      staged <- stageDaemonImageStep docker (scopeRoot scope) "authority-image-import" reference node
      held <- stable
      if serviceStepOk staged && held
        then (staged :) <$> applyAuthorityDeployment bootstrap (Right rendered) finish
        else
          pure
            [staged, ServiceStep "authority-apply" False "the runtime image or selected scope is unconfirmed"]
 where
  scope = bootstrapScope bootstrap
  clusterId = Text.pack (scopeKindName scope)
  node = scopeKindName scope ++ "-control-plane"
  reference = runtimeRepository ++ ":" ++ publishedTag published
  socket = bootstrapRuntimeSocket bootstrap
  docker seconds arguments = run seconds "/usr/bin/docker" (["--host", "unix://" ++ socket] ++ arguments)

renderPublishedAuthority
  :: Text.Text -> String -> Integer -> Integer -> PublishedRuntimeImage -> Either String String
renderPublishedAuthority clusterId localReference uid gid published = do
  image <- resolvePublishedRuntimeImage published
  rendered <- renderAuthorityDeployment clusterId image localReference uid gid
  pure (rendered ++ "---\n" ++ authorityBackupObserverManifest)

renderAuthorityDeployment
  :: Text.Text -> ResolvedCustomImage -> String -> Integer -> Integer -> Either String String
renderAuthorityDeployment clusterId image reference uid gid = do
  values <-
    valuesForLifecycleAuthority
      clusterId
      (Text.pack ("http://minio." ++ managementNamespace ++ ".svc:9000"))
      authorityNamespace
      "lifecycle-authority"
      (Just image)
  dhall <- maybe (Left "the generated values carry no role configuration") Right (roleDhall values)
  (identity, _) <-
    maybe (Left "the Authority has no registered Target Agent identity") Right (rolloutFields values)
  let patched =
        replaceAll
          "vault.vault.svc.cluster.local"
          ("vault." ++ managementNamespace ++ ".svc.cluster.local")
          dhall
  pure (manifest reference identity patched uid gid)

applyAuthorityDeployment
  :: BootstrapProjection
  -> Either String String
  -> ( (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
       -> IO [ServiceStep]
     )
  -> IO [ServiceStep]
applyAuthorityDeployment bootstrap rendered finish = case rendered of
  Left refusal -> pure [ServiceStep "authority-config" False refusal]
  Right source -> do
    selected <- withKindKubeconfigSnapshot bootstrap $ \kubeconfig -> do
      let kubectl seconds arguments input =
            run
              seconds
              "/usr/bin/kubectl"
              (["--kubeconfig", kubeconfig, "--request-timeout=60s"] ++ arguments)
              input
      applied <- kubectl 90 ["apply", "-f", "-"] (ByteString8.pack source)
      case applied of
        Right (0, _, _) -> do
          completed <- finish kubectl
          pure
            ( ServiceStep "authority-config" True "role configuration rendered"
                : ServiceStep "authority-apply" True "manifests applied"
                : completed
            )
        Right (code, _, err) ->
          pure
            [ServiceStep "authority-apply" False ("kubectl apply exit " ++ show code ++ ": " ++ take 300 err)]
        Left failure -> pure [ServiceStep "authority-apply" False failure]
    pure
      ( either
          (const [ServiceStep "authority-apply" False "the selected kubeconfig is unavailable"])
          id
          selected
      )

roleDhall :: Aeson.Value -> Maybe String
roleDhall (Aeson.Object top) = do
  Aeson.Object config <- KeyMap.lookup (Key.fromString "config") top
  Aeson.String text <- KeyMap.lookup (Key.fromString "roleDhall") config
  pure (Text.unpack text)
roleDhall _ = Nothing

replaceAll :: String -> String -> String -> String
replaceAll needle replacement = go
 where
  go [] = []
  go text@(c : rest)
    | needle `isInfixOf` take (length needle) text && take (length needle) text == needle =
        replacement ++ go (drop (length needle) text)
    | otherwise = c : go rest

manifest :: String -> String -> String -> Integer -> Integer -> String
manifest tag targetAgentIdentity dhall uid gid =
  unlines
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: " ++ authorityNamespace ++ "}"
    , "---"
    , "apiVersion: v1"
    , "kind: ServiceAccount"
    , "metadata: {name: prodbox-lifecycle-authority, namespace: " ++ authorityNamespace ++ "}"
    , "---"
    , "apiVersion: v1"
    , "kind: ConfigMap"
    , "metadata: {name: lifecycle-authority-config, namespace: " ++ authorityNamespace ++ "}"
    , "data:"
    , "  config.dhall: |"
    ]
    ++ unlines (map ("    " ++) (lines dhall))
    ++ unlines
      [ "---"
      , "apiVersion: apps/v1"
      , "kind: Deployment"
      , "metadata: {name: lifecycle-authority, namespace: "
          ++ authorityNamespace
          ++ ", labels: "
          ++ labels
          ++ "}"
      , "spec:"
      , "  replicas: 1"
      , "  strategy: {type: Recreate}"
      , "  selector: {matchLabels: {app.kubernetes.io/name: prodbox-lifecycle-authority}}"
      , "  template:"
      , "    metadata: {labels: "
          ++ labels
          ++ ", annotations: {prodbox.io/image-build-id: \""
          ++ tag
          ++ "\", prodbox.io/target-agent-identity: \""
          ++ targetAgentIdentity
          ++ "\"}}"
      , "    spec:"
      , "      serviceAccountName: prodbox-lifecycle-authority"
      , "      securityContext: {runAsUser: " ++ show uid ++ ", runAsGroup: " ++ show gid ++ "}"
      , "      containers:"
      , "      - name: lifecycle-authority"
      , "        image: " ++ tag
      , "        imagePullPolicy: Never"
      , "        args: [lifecycle-authority, start, --config, /etc/lifecycle-authority/config/config.dhall]"
      , "        ports: [{name: authority, containerPort: "
          ++ show controlPlaneListenPort
          ++ ", protocol: TCP}, {name: journal-read, containerPort: "
          ++ show authorityJournalReadPort
          ++ ", protocol: TCP}]"
      , "        readinessProbe: {httpGet: {path: /readyz, port: authority}, periodSeconds: 5, failureThreshold: 6}"
      , "        resources: {requests: {cpu: 50m, memory: 128Mi}, limits: {cpu: 500m, memory: 512Mi}}"
      , "        volumeMounts:"
      , "        - {name: config, mountPath: /etc/lifecycle-authority/config, readOnly: true}"
      , "        - {name: journal, mountPath: " ++ journalMountDirectory ++ "}"
      , "        - {name: journal-custody, mountPath: " ++ journalCustodyMountDirectory ++ "}"
      , "      volumes:"
      , "      - {name: config, configMap: {name: lifecycle-authority-config}}"
      , "      - {name: journal, hostPath: {path: "
          ++ ("/var/lib/prodbox" </> journalDirectoryName)
          ++ ", type: Directory}}"
      , "      - {name: journal-custody, hostPath: {path: "
          ++ ("/var/lib/prodbox" </> journalCustodyName)
          ++ ", type: Directory}}"
      , "---"
      , "apiVersion: v1"
      , "kind: Service"
      , "metadata: {name: lifecycle-authority, namespace: " ++ authorityNamespace ++ "}"
      , "spec: {selector: {app.kubernetes.io/name: prodbox-lifecycle-authority}, ports: [{name: authority, port: "
          ++ show controlPlaneListenPort
          ++ ", targetPort: authority}, {name: journal-read, port: "
          ++ show authorityJournalReadPort
          ++ ", targetPort: journal-read}]}"
      , "---"
      , "apiVersion: v1"
      , "kind: ServiceAccount"
      , "metadata: {name: "
          ++ Text.unpack journalReadServiceAccount
          ++ ", namespace: "
          ++ authorityNamespace
          ++ "}"
      , "---"
      , "apiVersion: rbac.authorization.k8s.io/v1"
      , "kind: ClusterRoleBinding"
      , "metadata: {name: " ++ authorityNamespace ++ "-token-reviewer}"
      , "roleRef: {apiGroup: rbac.authorization.k8s.io, kind: ClusterRole, name: system:auth-delegator}"
      , "subjects: [{kind: ServiceAccount, name: prodbox-lifecycle-authority, namespace: "
          ++ authorityNamespace
          ++ "}]"
      ]
 where
  labels = "{app.kubernetes.io/name: prodbox-lifecycle-authority, app.kubernetes.io/managed-by: prodbox}"

-- | Ask the Authority's own readiness route from inside its Pod (the loopback
-- listener), retrying while it starts; otherwise report the log tail.
waitReady
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO ServiceStep
waitReady kubectl = go (40 :: Int) ""
 where
  go attempts lastState = do
    state <-
      kubectl
        30
        [ "-n"
        , authorityNamespace
        , "exec"
        , "deploy/lifecycle-authority"
        , "--"
        , "/bin/bash"
        , "-c"
        , "exec 3<>/dev/tcp/127.0.0.1/"
            ++ show controlPlaneListenPort
            ++ "; printf 'GET /readyz HTTP/1.0\\r\\nHost: x\\r\\n\\r\\n' >&3; cat <&3"
        ]
        ByteString.empty
    case state of
      Right (0, out, _)
        | "200" `isInfixOf` take 20 out -> do
            -- The Pod's own Ready condition (its readiness probe) must agree.
            conditioned <-
              kubectl
                90
                [ "-n"
                , authorityNamespace
                , "wait"
                , "--for=condition=Ready"
                , "pod"
                , "-l"
                , "app.kubernetes.io/name=prodbox-lifecycle-authority"
                , "--timeout=80s"
                ]
                ByteString.empty
            pure $ case conditioned of
              Right (0, _, _) ->
                ServiceStep
                  "authority-ready"
                  True
                  ( "the Authority's own readiness route answers and the Pod is Ready: "
                      ++ take 100 (reverse (takeWhile (/= '\n') (reverse (filter (/= '\r') out))))
                  )
              _ ->
                ServiceStep
                  "authority-ready"
                  False
                  "the readiness route answers but the Pod's Ready condition did not hold"
      Right (_, out, err) | attempts > 0 -> threadDelay 3000000 >> go (attempts - 1) (take 120 (out ++ err))
      Left failure | attempts > 0 -> threadDelay 3000000 >> go (attempts - 1) failure
      _ -> do
        logs <-
          kubectl
            30
            ["-n", authorityNamespace, "logs", "deploy/lifecycle-authority", "--tail=12"]
            ByteString.empty
        pure
          ( ServiceStep
              "authority-ready"
              False
              ( "the Authority is not ready ("
                  ++ lastState
                  ++ "); log tail: "
                  ++ either id (\(_, out, err) -> take 1500 (out ++ err)) logs
              )
          )

-- | Create the MinIO user the Authority's store credentials name. The
-- credentials already exist in Vault KV (written by the baseline); they are
-- read with the Authority's own Kubernetes identity, held only in memory and
-- passed on standard input to the management client Pod, which creates the
-- bucket, the user and a policy scoped to that bucket.
seedStore
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> IO ServiceStep
seedStore kubectl = do
  minted <-
    kubectl
      60
      ["-n", authorityNamespace, "create", "token", "prodbox-lifecycle-authority", "--duration", "600s"]
      ByteString.empty
  case minted of
    Right (0, token, _) -> do
      let loginScript =
            "read -r JWT; export VAULT_ADDR=http://127.0.0.1:8200; "
              ++ "TOK=$(vault write -field=token auth/kubernetes/login role=prodbox-lifecycle-authority jwt=\"$JWT\") && "
              ++ "VAULT_TOKEN=$TOK vault kv get -format=json secret/minio/lifecycle-authority"
      fetched <-
        kubectl
          60
          ["-n", managementNamespace, "exec", "-i", "vault", "--", "/bin/sh", "-c", loginScript]
          (ByteString8.pack (filter (/= '\n') token ++ "\n"))
      case fetched of
        Right (0, out, _) -> case credentials out of
          Nothing ->
            pure (ServiceStep "authority-store" False "Vault answered but the credential fields are missing")
          Just (user, password) -> do
            let bucket = defaultObjectStoreBucket
                policy =
                  "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"s3:*\"],\"Resource\":[\"arn:aws:s3:::"
                    ++ bucket
                    ++ "\",\"arn:aws:s3:::"
                    ++ bucket
                    ++ "/*\"]}]}"
                script =
                  "read -r U; read -r P; "
                    ++ "mc alias set local http://minio:9000 \"$MINIO_USER\" \"$MINIO_PASSWORD\" >/dev/null 2>&1 && "
                    ++ ("mc mb --ignore-existing local/" ++ bucket ++ " >/dev/null && ")
                    ++ "mc admin user add local \"$U\" \"$P\" >/dev/null && "
                    ++ ("printf '%s' '" ++ policy ++ "' > /tmp/authority-policy.json && ")
                    ++ "(mc admin policy create local authority-store /tmp/authority-policy.json >/dev/null 2>&1 || true) && "
                    ++ "mc admin policy attach local authority-store --user \"$U\" >/dev/null"
            created <-
              kubectl
                90
                ["-n", managementNamespace, "exec", "-i", "mc", "--", "/bin/sh", "-c", script]
                (ByteString8.pack (user ++ "\n" ++ password ++ "\n"))
            pure $ case created of
              Right (0, _, _) ->
                ServiceStep
                  "authority-store"
                  True
                  ("the store user and a bucket-scoped policy exist in MinIO for bucket " ++ bucket)
              Right (code, _, err) -> ServiceStep "authority-store" False ("mc exit " ++ show code ++ ": " ++ take 200 err)
              Left failure -> ServiceStep "authority-store" False failure
        Right (code, _, err) ->
          pure
            ( ServiceStep
                "authority-store"
                False
                ("reading the credential from Vault exit " ++ show code ++ ": " ++ take 200 err)
            )
        Left failure -> pure (ServiceStep "authority-store" False failure)
    _ -> pure (ServiceStep "authority-store" False "a ServiceAccount token could not be minted")
 where
  credentials out = do
    value <- Aeson.decodeStrict (ByteString8.pack out)
    AesonTypes.parseMaybe
      ( Aeson.withObject "kv" $ \top -> do
          outer <- top Aeson..: Key.fromString "data"
          inner <- outer Aeson..: Key.fromString "data"
          user <- inner Aeson..: Key.fromString "minio_access_key"
          password <- inner Aeson..: Key.fromString "minio_secret_key"
          pure (Text.unpack user, Text.unpack password)
      )
      value
