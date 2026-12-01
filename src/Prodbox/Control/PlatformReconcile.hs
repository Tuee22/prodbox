{-# LANGUAGE OverloadedStrings #-}

-- | The effects that bring one platform component up on a selected kind control
-- plane (phase 6 tasks P06-T01 and P06-T03), and the ordered run over a selection.
-- Every effect is addressed to the selected deployment: its own kubeconfig, its own
-- Docker network and node, a private Helm home. Nothing reads an ambient
-- kubeconfig, Helm state or Docker context, and nothing here records a request in
-- the Authority; a caller that exposes this publicly owes that record first.
module Prodbox.Control.PlatformReconcile
  ( ReconcileContext (..)
  , reconcileComponent
  , reconcileSelection
  , publishComponentImages
  ) where

import Control.Exception (IOException, try)
import Control.Monad (void)
import Data.Aeson (Value)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.List (isPrefixOf)
import Prodbox.Control.PlatformCatalog
import Prodbox.Control.PlatformHelm (ensureChartArchive, helmUpgradeInstall)
import Prodbox.Control.PlatformImages (ensurePinnedImage, pinnedImageReference)
import Prodbox.Control.PlatformRegistry
  ( loadImageIntoNode
  , nodeImageReference
  , platformRegistryManifest
  , publishImage
  )
import Prodbox.Control.ServiceSupport (ServiceStep (..), runWithEnvironment)
import Prodbox.PublicChartPins (publicChartPinFor)
import Prodbox.PublicImagePins (publicImagePinFor)
import System.Directory (doesFileExist)
import System.FilePath ((</>))
import System.IO (IOMode (ReadMode), withBinaryFile)
import System.Posix.Files (setFileMode)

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
  , ctxStagingTar :: !FilePath
  , ctxScopeRoot :: !FilePath
  -- ^ The deployment's retained root; the Keycloak administrator password lives here.
  }

docker
  :: ReconcileContext
  -> Int
  -> [String]
  -> ByteString.ByteString
  -> IO (Either String (Int, String, String))
docker ctx seconds arguments =
  runWithEnvironment
    [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent"), ("DOCKER_CONFIG", "/nonexistent")]
    seconds
    "/usr/bin/docker"
    (["--host", "unix://" ++ ctxDockerSocket ctx] ++ arguments)

kubectl
  :: ReconcileContext
  -> Int
  -> [String]
  -> ByteString.ByteString
  -> IO (Either String (Int, String, String))
kubectl ctx seconds arguments =
  runWithEnvironment
    [("PATH", "/usr/bin:/bin")]
    seconds
    "/usr/bin/kubectl"
    (["--kubeconfig", ctxKubeconfig ctx, "--request-timeout=60s"] ++ arguments)

step :: String -> Either String (Int, String, String) -> Either String ()
step name result = case result of
  Right (0, _, _) -> Right ()
  Right (_, out, err) -> Left (name ++ " failed: " ++ take 300 (err ++ out))
  Left failure -> Left (name ++ " failed: " ++ failure)

apply :: ReconcileContext -> String -> ByteString.ByteString -> IO (Either String ())
apply ctx name manifest = step ("apply " ++ name) <$> kubectl ctx 120 ["apply", "-f", "-"] manifest

rollout :: ReconcileContext -> String -> String -> IO (Either String ())
rollout ctx namespace resource =
  step ("rollout " ++ resource)
    <$> kubectl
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

-- | Acquire each of the component's pinned images locally and push it to the
-- registry through the host port, under the reference its workload pulls.
publishComponentImages :: ReconcileContext -> PlatformComponent -> IO (Either String ())
publishComponentImages ctx component = sequenceEffects (map publishOne (componentImages component))
 where
  -- The registry's host port can lag its rollout, so a failed push is retried.
  publishWithRetry attempts local target = do
    published <- publishImage (docker ctx) local target
    if serviceStepOk published || attempts <= 1
      then pure published
      else sleepSeconds 2 >> publishWithRetry (attempts - 1 :: Int) local target
  publishOne (source, mirrored)
    | not ("127.0.0.1:30080" `isPrefixOf` mirrored) =
        pure (Left ("unexpected mirror host in " ++ mirrored))
    | otherwise = case publicImagePinFor source of
        Nothing -> pure (Left ("no pinned digest for " ++ source))
        Just digest -> do
          acquired <- ensurePinnedImage (ctxDockerSocket ctx) (ctxImagesRoot ctx) (source, digest)
          case (acquired, pinnedImageReference source digest) of
            (Left failure, _) -> pure (Left ("acquiring " ++ source ++ ": " ++ failure))
            (_, Left failure) -> pure (Left failure)
            (Right _, Right local) -> do
              let target =
                    "127.0.0.1:"
                      ++ show (ctxRegistryHostPort ctx)
                      ++ drop (length ("127.0.0.1:30080" :: String)) mirrored
              published <- publishWithRetry (30 :: Int) local target
              pure
                ( if serviceStepOk published
                    then Right ()
                    else Left (serviceStepName published ++ ": " ++ serviceStepDetail published)
                )

helmInstall
  :: ReconcileContext -> PlatformComponent -> String -> String -> Value -> IO (Either String ())
helmInstall ctx component chartReference release values = case publicChartPinFor chartReference of
  Nothing -> pure (Left ("no pinned chart for " ++ chartReference))
  Just pin -> do
    archive <- ensureChartArchive (ctxChartsRoot ctx) pin
    case archive of
      Left failure -> pure (Left failure)
      Right path -> do
        installed <-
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
    [ reconcileComponentEffects ctx component
    , apply
        ctx
        (componentName component ++ " governance")
        (governanceManifest (componentNamespace component))
    ]

-- | The effects proper, before the namespace's quota and default limits.
reconcileComponentEffects :: ReconcileContext -> PlatformComponent -> IO (Either String ())
reconcileComponentEffects ctx component = case component of
  PlatformRegistry -> case publicImagePinFor "docker.io/library/registry:2" of
    Nothing -> pure (Left "no pinned digest for the registry image")
    Just digest -> do
      let source = "docker.io/library/registry:2"
      acquired <- ensurePinnedImage (ctxDockerSocket ctx) (ctxImagesRoot ctx) (source, digest)
      case (acquired, pinnedImageReference source digest, nodeImageReference source digest) of
        (Left failure, _, _) -> pure (Left failure)
        (_, Left failure, _) -> pure (Left failure)
        (_, _, Left failure) -> pure (Left failure)
        (Right _, Right local, Right nodeRef) -> do
          loaded <- loadImageIntoNode (docker ctx) (ctxNode ctx) (ctxStagingTar ctx) local nodeRef
          if not (serviceStepOk loaded)
            then pure (Left ("loading the registry image: " ++ serviceStepDetail loaded))
            else
              sequenceEffects
                [ apply ctx "registry" (platformRegistryManifest nodeRef)
                , rollout ctx "platform-registry" "deployment/registry"
                ]
  PlatformRedis ->
    sequenceEffects
      [ publishComponentImages ctx component
      , apply ctx "redis" (redisManifest "127.0.0.1:30080/prodbox/redis-mirror:7.4.2")
      , rollout ctx (componentNamespace component) "deployment/redis"
      ]
  PlatformCertManager -> viaHelm
  PlatformEnvoyGateway -> viaHelm
  PlatformPostgresOperator -> viaHelm
  PlatformMetalLb -> do
    pool <- poolFromNetwork
    case pool of
      Left failure -> pure (Left failure)
      Right range ->
        sequenceEffects
          [ viaHelm
          , poolApplied range
          ]
  PlatformPulsar ->
    sequenceEffects
      [ publishComponentImages ctx component
      , apply ctx "pulsar namespace" (namespaceManifest (componentNamespace component))
      , apply ctx "pulsar volumes" (pulsarRetainedVolumes (componentNamespace component))
      , apply ctx "pulsar" (pulsarManifest (componentNamespace component) retainedStorageClass)
      , rollout ctx (componentNamespace component) "statefulset/zookeeper"
      , rollout ctx (componentNamespace component) "statefulset/bookie"
      , rollout ctx (componentNamespace component) "statefulset/pulsar-broker"
      ]
  PlatformKeycloak -> reconcileKeycloak ctx component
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
  :: ReconcileContext -> [PlatformComponent] -> IO (Either (PlatformComponent, String) ())
reconcileSelection ctx selected = go (dependencyOrder selected)
 where
  go [] = pure (Right ())
  go (component : rest) = do
    result <- reconcileComponent ctx component
    case result of
      Left failure -> pure (Left (component, failure))
      Right () -> go rest

-- | Keycloak and what it stands on: its namespace, a PostgreSQL cluster on the
-- retained volumes (data directories owned by PostgreSQL's uid first), an
-- administrator Secret created once with a random password and kept thereafter,
-- then Keycloak itself reading the operator's user Secret for its database.
reconcileKeycloak :: ReconcileContext -> PlatformComponent -> IO (Either String ())
reconcileKeycloak ctx component =
  sequenceEffects
    [ publishComponentImages ctx PlatformPostgresOperator
    , publishComponentImages ctx component
    , apply ctx "keycloak namespace" (namespaceManifest namespace)
    , apply ctx "postgres volumes" postgresRetainedVolumes
    , ownDirectory "own-data" "/var/lib/prodbox/postgres/data"
    , ownDirectory "own-repo" "/var/lib/prodbox/postgres/repo"
    , apply ctx "postgres cluster" (postgresRetainedClusterManifest namespace databaseName)
    , waitClusterReady (90 :: Int)
    , ensureAdminSecret
    , apply ctx "keycloak" (keycloakManifest namespace ("kc-pguser-" ++ databaseName) adminSecret)
    , rollout ctx namespace "deployment/keycloak"
    ]
 where
  namespace = componentNamespace component
  databaseName = "kc"
  adminSecret = "kc-admin"
  databaseImage = "127.0.0.1:30080/prodbox/percona-distribution-postgresql-mirror:17.9-1"
  ownDirectory name path = do
    _ <-
      kubectl
        ctx
        60
        ["--namespace", namespace, "delete", "pod", name, "--ignore-not-found=true", "--wait=true"]
        ByteString.empty
    applied <- apply ctx name (ownDirectoriesPodManifest namespace name databaseImage 26 26 path)
    case applied of
      Left failure -> pure (Left failure)
      Right () ->
        step ("wait " ++ name)
          <$> kubectl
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
      kubectl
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
  -- The password is kept in a private file of the retained scope root, created
  -- once, so a recreated node gets the same administrator password the retained
  -- database already holds. The Secret is applied from standard input, never argv.
  ensureAdminSecret = do
    password <- retainedPassword (ctxScopeRoot ctx </> "keycloak-admin-password")
    case password of
      Left failure -> pure (Left failure)
      Right value ->
        apply
          ctx
          "administrator Secret"
          ( BS8.pack
              ( unlines
                  [ "apiVersion: v1"
                  , "kind: Secret"
                  , "metadata: {name: " ++ adminSecret ++ ", namespace: " ++ namespace ++ "}"
                  , "stringData: {username: admin, password: " ++ value ++ "}"
                  ]
              )
          )

-- | The password stored at @path@; created with 24 random bytes (hexadecimal) and
-- mode 0600 when the file does not exist yet. An unreadable or malformed file is
-- an error, never a reason to generate a different password.
retainedPassword :: FilePath -> IO (Either String String)
retainedPassword path = do
  present <- doesFileExist path
  if present
    then do
      content <- try (readFileStrictString path) :: IO (Either IOException String)
      pure $ case content of
        Right text
          | length (trim text) == 48 && all (`elem` ("0123456789abcdef" :: String)) (trim text) ->
              Right (trim text)
        Right _ -> Left (path ++ " does not hold a 48-digit hexadecimal password")
        Left failure -> Left ("cannot read " ++ path ++ ": " ++ show failure)
    else do
      password <- randomPassword
      written <- try (createPrivate password) :: IO (Either IOException ())
      pure
        ( either
            (\failure -> Left ("cannot create " ++ path ++ ": " ++ show failure))
            (const (Right password))
            written
        )
 where
  trim = filter (`notElem` ("\n\r " :: String))
  createPrivate password = do
    writeFile path ""
    setFileMode path 0o600
    writeFile path (password ++ "\n")
  readFileStrictString file = do
    bytes <- ByteString.readFile file
    pure (BS8.unpack bytes)

-- | 24 random bytes as hexadecimal, from the kernel's random source.
randomPassword :: IO String
randomPassword = do
  bytes <- withBinaryFile "/dev/urandom" ReadMode (\handle -> ByteString.hGet handle 24)
  pure (concatMap hexByte (ByteString.unpack bytes))
 where
  hexByte byte = [digits !! fromIntegral (byte `div` 16), digits !! fromIntegral (byte `mod` 16)]
  digits = "0123456789abcdef"
