{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE RankNTypes #-}

-- | Qualification of the complete application projection on an explicit,
-- disposable local kind scope. The operator binary owns lifecycle effects.
module Prodbox.Test.Phase06Runner (runPhase06Scenario) where

import Control.Exception (IOException, try)
import Control.Monad (forM, unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.Char (isAsciiLower, isDigit)
import Data.IORef (newIORef, readIORef, writeIORef)
import Data.List (isPrefixOf, nub, sort)
import Data.Text qualified as Text
import Data.Time.Calendar (addDays)
import Data.Time.Clock (getCurrentTime, utctDay)
import GHC.Clock (getMonotonicTimeNSec)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.CLI.Output (writeOutputLine)
import Prodbox.Config.BootstrapProjection
  ( ArtifactDeclaration (artifactDigest)
  , BootstrapProjection
  , bootstrapKindPlan
  , bootstrapKindTool
  , bootstrapNodeArtifact
  , bootstrapRootGeneration
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , scopeEnvironment
  , scopeIdentifier
  , scopeKindName
  , scopeProjectAnchor
  , scopeRoot
  )
import Prodbox.Config.KindPlan
  ( PublicationMapping (publicationHostPort)
  , kindPlanMappings
  , kindPlanRegistryMapping
  , renderKindConfig
  )
import Prodbox.Config.LocalPlatformSpec
  ( LocalPlatformSpec
  , localPlatformBootstrap
  , localPlatformCanonical
  , localPlatformComponents
  , readLocalPlatformSpec
  )
import Prodbox.Control.DiskReservationLedger (cleanupReserveBytes, withRunDiskReservation)
import Prodbox.Control.KindIntent
  ( observeKindOwnerFamilyIntent
  )
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.OperatorInput (readSecretLine)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformApi)
  , PlatformNamespaceQuota (quotaPods)
  , allPlatformComponents
  , componentName
  , platformNamespaceQuota
  )
import Prodbox.Control.PlatformObserve (observeReadyComponentIdentity)
import Prodbox.Control.PlatformReconcile
  ( ReconcileContext (ctxKubeconfig, ctxScopeCurrent)
  , runPlatformKubectl
  , withScopedPlatformContext
  )
import Prodbox.Control.PlatformRetainedStorage (admitRunDiskReservation)
import Prodbox.Control.ScopePlatformAuthority (withScopePlatformAuthority)
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.Control.TestRunCleanup (registerSettledTestRun)
import Prodbox.Control.TestStorageInventory (admitRetainedBytes, writeRetentionRecord)
import Prodbox.ControlPlane.LocalPlatformOperationClient (submitLocalPlatformOperation)
import Prodbox.ControlPlane.LocalPlatformOperationProtocol
  ( LocalPlatformOperationRequest (LocalPlatformOperationObserveState)
  , LocalPlatformOperationResponse (LocalPlatformOperationState)
  , LocalPlatformOperationView (LocalPlatformPendingView, LocalPlatformSettledView)
  )
import Prodbox.Lifecycle.AdmissionLedgerProjection (ledgerOperationName)
import Prodbox.Test.Phase01Runner
  ( containerId
  , digest
  , hex32
  , independentAbsence
  , independentClusterReady
  , independentHostData
  , publishScenario
  , readRandomBytes
  , scenarioReport
  )
import Prodbox.Test.Phase06Dependency
  ( observeApplicationIsolation
  , observeFittedQuota
  , observeQuotaBurst
  , observeRedisPolicy
  , redisOutage
  )
import Prodbox.Test.Phase06DiskReadings
  ( admitEveryFilesystem
  , filesystemMountOf
  , renderDiskReadings
  , withDiskReadings
  )
import Prodbox.Test.Phase06Edge (observeAuthenticatedRoutes, withSelectedLocalEdge)
import Prodbox.Test.Phase06Endpoints
  ( observeLoadBalancerEndpoint
  , observeRegistryEndpoint
  , observeRegistryLoad
  )
import Prodbox.Test.Phase06Gateway (observeGatewayClaim)
import Prodbox.Test.Phase06Persistence (ApplicationKubernetes, observeApplicationPersistence)
import Prodbox.Test.Phase06ServiceDeletion
  ( ServiceDeletion (..)
  , observeServiceDeletion
  , observeServiceDiagnostics
  , reportsRetainedLocalScope
  )
import Prodbox.Test.Qualification.SourceManifest (captureSourceIdentity)
import Prodbox.Test.RunRegistration (settledRunOperation)
import Prodbox.Test.ScenarioEvidence
  ( ScenarioBinding (..)
  , ScenarioBudget (..)
  , ScenarioCleanup (..)
  , ScenarioPrimary (..)
  , ScenarioTiming (..)
  )
import System.Directory (makeAbsolute)
import System.Environment (getExecutablePath, unsetEnv)
import System.Exit (ExitCode (..))
import System.FilePath ((</>))
import System.IO (hFlush, stdout)
import System.IO.Error (isDoesNotExistError)
import System.Posix.Files (getSymbolicLinkStatus)
import System.Posix.User (getEffectiveUserID)
import System.Timeout (timeout)

writePhaseProgress :: String -> IO ()
writePhaseProgress message = writeOutputLine message >> hFlush stdout

runPhase06Scenario :: FilePath -> IO ExitCode
runPhase06Scenario selected = do
  absolute <- makeAbsolute selected
  loaded <- readLocalPlatformSpec absolute
  case loaded of
    Left failure -> refuse ("selected platform specification is unavailable: " ++ show failure)
    Right spec
      | scopeEnvironment (bootstrapScope (localPlatformBootstrap spec)) /= Test ->
          refuse "select a disposable test deployment"
      | absolute
          /= scopeRoot (bootstrapScope (localPlatformBootstrap spec)) </> "config" </> "prodbox.dhall" ->
          refuse "select the test deployment's retained configuration path"
      | kindPlanRegistryMapping (bootstrapKindPlan (localPlatformBootstrap spec)) == Nothing ->
          refuse "select kind ingress with a dedicated registry publication"
      | sort (map componentName (localPlatformComponents spec)) /= catalog ->
          refuse "select the complete local catalog"
      | otherwise -> do
          let bootstrap = localPlatformBootstrap spec
              scope = bootstrapScope bootstrap
              root = scopeRoot scope
          pathsVacant <-
            and
              <$> traverse
                (pathAbsent . (root </>))
                [ "authority"
                , "authority-journal"
                , "authority-journal-custody"
                , "authority-journal-intent.json"
                , "authority-journal-binding.json"
                , "control"
                , "history"
                , "kind-intent.json"
                ]
          runtimeVacant <-
            independentAbsence (bootstrapRuntimeSocket bootstrap) (scopeKindName scope)
          if pathsVacant && runtimeVacant
            then do
              outcome <-
                withRunDiskReservation
                  (scopeProjectAnchor scope </> ".test-data" </> ".disk-reservations")
                  (scopeKindName scope)
                  coldLaunchDrawBytes
                  cleanupReserveBytes
                  ( \reserved -> do
                      retainedCap <-
                        admitRetainedBytes
                          (scopeProjectAnchor scope </> ".test-data")
                          (scopeIdentifier scope)
                      dockerFilesystem <- filesystemMountOf "/var/lib/docker"
                      -- The Docker data root may be a filesystem of its own, as
                      -- may the one holding the shared store and evidence.
                      written <-
                        admitEveryFilesystem
                          (\path -> admitRunDiskReservation path reserved coldLaunchDrawBytes)
                          [root, dockerFilesystem, scopeProjectAnchor scope </> ".build"]
                      pure (retainedCap >> written)
                  )
                  $ do
                    unlock <- readSecretLine "Vault operator password for the disposable test deployment: "
                    maybe
                      (refuse "provide the test Vault operator password before starting")
                      (runCatalog absolute spec)
                      unlock
              either refuse pure outcome
            else
              refuse
                "the selected deployment already has runtime or lifecycle records, or absence is unobservable"
 where
  catalog = sort (map componentName allPlatformComponents)
  refuse message = writePhaseProgress ("phase-06 scenario refused: " ++ message) >> pure (ExitFailure 2)

pathAbsent :: FilePath -> IO Bool
pathAbsent path = do
  observed <- try (getSymbolicLinkStatus path)
  pure (either (isDoesNotExistError :: IOException -> Bool) (const False) observed)

runCatalog :: FilePath -> LocalPlatformSpec -> ByteString.ByteString -> IO ExitCode
runCatalog selected spec unlock = do
  -- The scenario process owns the signed MinIO and Pulsar observers. Its
  -- loopback forwards are meaningful only when those clients connect directly.
  mapM_ unsetEnv ["http_proxy", "HTTP_PROXY", "https_proxy", "HTTPS_PROXY", "all_proxy", "ALL_PROXY"]
  executable <- getExecutablePath
  binary <- ByteString.readFile executable
  source <- captureSourceIdentity project []
  entropy <- readRandomBytes
  operator <- getEffectiveUserID
  started <- getMonotonicTimeNSec
  case (source, entropy) of
    (Right identity, Right randomBytes) -> do
      let second = 1000000000
          binding =
            ScenarioBinding
              6
              1
              scope
              generation
              (hex32 (randomBytes <> "run"))
              (hex32 (randomBytes <> "catalog"))
              (hex32 "phase-06-boot")
              identity
              (digest (BS8.unpack (hexSha256 binary)))
              [ ("kind.tool", digest (artifactIdentity bootstrapKindTool))
              , ("node.archive", digest (artifactIdentity bootstrapNodeArtifact))
              ]
              (digest (show (renderKindConfig (bootstrapKindPlan bootstrap), localPlatformCanonical spec)))
              ( digest
                  "config validate; control reconcile; control services; test broker setup; authority deploy; reconcile --target local; app observations; control delete"
              )
              ( ScenarioBudget
                  (started + 3000 * second)
                  (started + 3300 * second)
                  (1024 * 1048576)
                  1200000000
                  0
                  coldLaunchDrawBytes
              )
          environment =
            [ ("PATH", "/usr/bin:/bin")
            , ("HOME", "/nonexistent")
            , ("XDG_RUNTIME_DIR", "/run/user/" ++ show operator)
            ]
          public seconds input arguments =
            runWithEnvironment environment seconds executable (["--config", selected] ++ arguments) input
          step label seconds input arguments = ExceptT $ do
            outcome <- public seconds input arguments
            let succeeded = publicSucceeded outcome
            writePhaseProgress ("phase-06 " ++ label ++ if succeeded then " completed" else " failed")
            unless succeeded $ writePhaseProgress ("phase-06 " ++ label ++ " detail: " ++ failureDetail outcome)
            pure (if succeeded then Right () else Left label)
          command label seconds = step label seconds ByteString.empty
          password = unlock <> "\n"
          session = BS8.pack (hex32 (randomBytes <> "websocket"))
          fixtureNonce = hex32 (randomBytes <> "application-storage")
      validated <- public 60 ByteString.empty ["config", "validate"]
      if not (publicSucceeded validated)
        then writePhaseProgress "phase-06 selected config validation failed" >> pure (ExitFailure 2)
        else do
          expectedComponents <- newIORef (localPlatformComponents spec)
          let readComponents = do
                current <- readLocalPlatformSpec selected
                pure (either (const Nothing) (Just . localPlatformComponents) current)
              -- The service-deletion step is the only writer of the
              -- expected selection, and only after a public delete.
              sameSpecification = do
                current <- readLocalPlatformSpec selected
                expected <- readIORef expectedComponents
                pure $ either (const False) (matchesExpected expected) current
              -- Until a public delete the selection must be byte-for-byte the
              -- original; afterwards the same bootstrap with exactly the
              -- expected components.
              matchesExpected expected current
                | expected == localPlatformComponents spec = current == spec
                | otherwise =
                    localPlatformBootstrap current == localPlatformBootstrap spec
                      && localPlatformComponents current == expected
          recoveryRequired <- newIORef False
          applicationPending <- newIORef False
          let withKubernetes :: ApplicationKubernetes
              withKubernetes action =
                observeLocalScope bootstrap project sameSpecification $ \context ->
                  action (ctxKubeconfig context) (runPlatformKubectl context 25)
              reconcileApplication label = do
                liftIO (writeIORef applicationPending True)
                ExceptT $ do
                  outcome <- public 1200 ByteString.empty ["reconcile", "--target", "local"]
                  case outcome of
                    Right (_, output, diagnostic) -> do
                      let operations = nub (filter localOperationRef (words (output ++ "\n" ++ diagnostic)))
                      case operations of
                        [operation] -> writePhaseProgress ("phase-06 application operation " ++ operation)
                        _ -> pure ()
                    Left _ -> pure ()
                  let succeeded = publicSucceeded outcome
                  writePhaseProgress ("phase-06 " ++ label ++ if succeeded then " completed" else " failed")
                  pure (if succeeded then Right () else Left label)
                liftIO (writeIORef applicationPending False)
              recreate = runExceptT $ do
                oldNode <- liftIO (containerId socket (cluster ++ "-control-plane"))
                unless (oldNode /= Nothing) (throwE "The original kind node identity is unavailable.")
                command "first control removal" 300 ["control", "delete", "--yes"]
                absentBeforeRecreation <- liftIO (independentAbsence socket cluster)
                unless absentBeforeRecreation (throwE "The original kind runtime absence is unconfirmed.")
                command "kind recreation" 600 ["control", "reconcile"]
                newNode <- liftIO (containerId socket (cluster ++ "-control-plane"))
                unless (newNode /= Nothing && newNode /= oldNode) $
                  throwE "The recreated kind node identity is unconfirmed."
                stillReady <- liftIO (independentClusterReady socket root cluster)
                unless stillReady (throwE "The recreated Kubernetes API did not independently answer.")
                command "recreated management services" 600 ["control", "services"]
                step "recreated Vault unseal" 120 password ["control", "broker-unseal"]
                step "recreated broker baseline" 180 password ["control", "broker-baseline"]
                command "recreated Authority deploy" 180 ["control", "authority-deploy"]
                reconcileApplication "recreated local application"
          -- Run root, Docker data root and evidence location.
          dockerFilesystem <- filesystemMountOf "/var/lib/docker"
          (attempted, diskReadings) <- withDiskReadings [root, dockerFilesystem, project </> ".build"] $ timeout 3000000000 $ runExceptT $ do
            command "kind reconcile" 600 ["control", "reconcile"]
            ready <- liftIO (independentClusterReady socket root cluster)
            if ready then pure () else throwE "independent kind observation"
            command "management services" 600 ["control", "services"]
            step "broker initialize" 120 password ["control", "broker-init"]
            step "broker unseal" 120 password ["control", "broker-unseal"]
            step "broker baseline" 180 password ["control", "broker-baseline"]
            command "Authority deploy" 180 ["control", "authority-deploy"]
            reconcileApplication "local platform reconcile"
            componentObservations <- ExceptT $
              observeLocalScope bootstrap project sameSpecification $ \context ->
                Right
                  <$> forM
                    allPlatformComponents
                    ( \component -> do
                        observed <-
                          observeReadyComponentIdentity (ctxScopeCurrent context) (ctxKubeconfig context) cache component
                        pure (either (const False) (const True) observed)
                    )
            gatewayClaim <-
              liftIO $
                withKubernetes $ \kubeconfig _ ->
                  observeGatewayClaim kubeconfig (root </> "platform-kube-cache")
            liftIO $ writePhaseProgress $ case gatewayClaim of
              Left failure -> "phase-06 Gateway claim: " ++ failure
              Right () -> "phase-06 Gateway holds the single active claim"
            platformEndpoints <- liftIO $ do
              registry <-
                case kindPlanRegistryMapping (bootstrapKindPlan bootstrap) of
                  Just mapping -> do
                    answered <- observeRegistryEndpoint (publicationHostPort mapping)
                    either (pure . Left) (const (observeRegistryLoad (publicationHostPort mapping) 64)) answered
                  Nothing -> pure (Left "no registry publication was selected")
              balancer <- withKubernetes $ \_ kube -> observeLoadBalancerEndpoint kube
              pure (registry >> balancer)
            liftIO $ writePhaseProgress $ case platformEndpoints of
              Left failure -> "phase-06 platform endpoints: " ++ failure
              Right () -> "phase-06 registry and load-balancer endpoints answered"
            redisPolicy <- liftIO (withKubernetes $ \_ kube -> observeRedisPolicy kube)
            liftIO $ writePhaseProgress $ case redisPolicy of
              Left failure -> "phase-06 Redis policy: " ++ failure
              Right () -> "phase-06 Redis admits its caller and refuses another namespace"
            isolation <- liftIO (withKubernetes $ \_ kube -> observeApplicationIsolation kube)
            liftIO $ writePhaseProgress $ case isolation of
              Left failure -> "phase-06 application isolation: " ++ failure
              Right () -> "phase-06 application namespaces carry policies and the registry has no egress"
            fitted <- liftIO (withKubernetes $ \_ kube -> observeFittedQuota kube)
            liftIO $ writePhaseProgress $ case fitted of
              Left failure -> "phase-06 fitted quota: " ++ failure
              Right reading -> "phase-06 fitted quota: " ++ reading
            quotaBurst <-
              liftIO
                (withKubernetes $ \_ kube -> observeQuotaBurst kube (fromIntegral (quotaPods platformNamespaceQuota)))
            liftIO $ writePhaseProgress $ case quotaBurst of
              Left failure -> "phase-06 transient worker burst: " ++ failure
              Right () -> "phase-06 simultaneous transient workers were refused at the namespace quota"
            edge <- liftIO $
              withKubernetes $ \_ kube -> runExceptT $ do
                ca <-
                  scopedRead
                    kube
                    "cert-manager trust root observation"
                    [ "--namespace"
                    , "envoy-gateway-system"
                    , "get"
                    , "secret"
                    , "local-edge-ca-tls"
                    , "-o"
                    , "jsonpath={.data.tls\\.crt}"
                    ]
                credentials <-
                  scopedRead
                    kube
                    "Keycloak scoped test credential observation"
                    [ "--namespace"
                    , "keycloak"
                    , "exec"
                    , "deployment/keycloak"
                    , "-c"
                    , "keycloak"
                    , "--"
                    , "/bin/sh"
                    , "-ec"
                    , ". /vault-materialized/keycloak.env; printf '%s\\000' \"$PRODBOX_DEMO_USER_PASSWORD\" \"$PRODBOX_API_CLIENT_SECRET\" \"$PRODBOX_WEBSOCKET_CLIENT_SECRET\""
                    ]
                let (_, https) = kindPlanMappings (bootstrapKindPlan bootstrap)
                ExceptT $
                  either Left id
                    <$> withSelectedLocalEdge
                      https
                      ca
                      ( \manager origin ->
                          observeAuthenticatedRoutes (redisOutage kube) manager origin credentials session
                      )
            let protocol =
                  either (const False) (const True) edge
                    && gatewayClaim == Right ()
                    && platformEndpoints == Right ()
                    && redisPolicy == Right ()
                    && isolation == Right ()
                    && quotaBurst == Right ()
            liftIO $ writePhaseProgress $ case edge of
              Left failure -> "phase-06 authenticated edge: " ++ failure
              Right measured -> "phase-06 authenticated load " ++ show measured
            (storage, fixtureCleanup) <-
              if and componentObservations && protocol
                then liftIO $ do
                  writeIORef recoveryRequired True
                  writePhaseProgress ("phase-06 storage fixture identity " ++ fixtureNonce)
                  (primary, fixture) <-
                    observeApplicationPersistence withKubernetes root fixtureNonce recreate
                  case fixture of
                    Left failure -> writePhaseProgress ("phase-06 retained fixture cleanup: " ++ failure)
                    Right () -> writeIORef recoveryRequired False
                  pure (primary, fixture)
                else pure (Left "the catalog or authenticated protocol observation failed before seeding", Right ())
            liftIO $ case storage of
              Left failure -> writePhaseProgress ("phase-06 persistence observer: " ++ failure)
              Right () -> writePhaseProgress "phase-06 PostgreSQL, MinIO and Pulsar data survived kind recreation"
            diagnostics <-
              if storage == Right ()
                then liftIO $ observeServiceDiagnostics $ \arguments -> do
                  outcome <- public 600 ByteString.empty (["admin", "services"] ++ arguments)
                  pure $ case outcome of
                    Right (_, output, _) | publicSucceeded outcome -> Just output
                    _ -> Nothing
                else pure (Left "service diagnostics were not attempted")
            liftIO $ writePhaseProgress $ case diagnostics of
              Left failure -> "phase-06 service diagnostics: " ++ failure
              Right () -> "phase-06 service diagnostics and explicit Registry restart answered"
            deletion <-
              if storage == Right ()
                then liftIO $ do
                  writeIORef applicationPending True
                  observeServiceDeletion
                    ServiceDeletion
                      { deletionDelete = \name ->
                          publicSucceeded
                            <$> public 600 ByteString.empty ["admin", "services", "delete", name, "--yes"]
                      , deletionReconcile =
                          either (const False) (const True)
                            <$> runExceptT (reconcileApplication "repeat reconcile after removal")
                      , deletionSelected = readComponents
                      , deletionAccept = \expected -> do
                          current <- readComponents
                          let matches = current == Just expected
                          when matches (writeIORef expectedComponents expected)
                          pure matches
                      , deletionKubectl = \arguments input ->
                          withKubernetes $ \_ kube -> kube arguments input
                      , deletionApiReady =
                          either (const False) (const True)
                            <$> observeLocalScope
                              bootstrap
                              project
                              sameSpecification
                              ( \context ->
                                  either (Left . show) (const (Right ()))
                                    <$> observeReadyComponentIdentity
                                      (ctxScopeCurrent context)
                                      (ctxKubeconfig context)
                                      cache
                                      PlatformApi
                              )
                      }
                else pure (Left "service removal was not attempted")
            liftIO $ writePhaseProgress $ case deletion of
              Left failure -> "phase-06 service removal: " ++ failure
              Right () -> "phase-06 removed services stayed absent after repeat reconcile"
            ordinaryDelete <-
              if deletion == Right ()
                then liftIO $ do
                  outcome <- public 600 ByteString.empty ["delete", "--yes"]
                  stillReady <- independentClusterReady socket root cluster
                  pure $ case outcome of
                    Right (_, output, _)
                      | publicSucceeded outcome && reportsRetainedLocalScope output && stillReady ->
                          Right ()
                    _ -> Left "ordinary delete did not report and keep the local scope"
                else pure (Left "ordinary delete was not attempted")
            liftIO $ writePhaseProgress $ case ordinaryDelete of
              Left failure -> "phase-06 ordinary delete: " ++ failure
              Right () -> "phase-06 ordinary delete reported and kept the local scope"
            pure
              ( componentObservations
              , protocol && diagnostics == Right () && deletion == Right () && ordinaryDelete == Right ()
              , storage == Right ()
              , fixtureCleanup == Right ()
              )
          mapM_ (writePhaseProgress . ("phase-06 " ++) . renderDiskReadings) diskReadings
          let result = maybe (Left "catalog scenario deadline") id attempted
          primaryEnd <- getMonotonicTimeNSec
          stable <- sameSpecification
          fixturesHeld <- readIORef recoveryRequired
          applicationUncertain <- readIORef applicationPending
          quiescent <-
            if stable && not fixturesHeld && applicationUncertain
              then observeApplicationQuiescence bootstrap project sameSpecification
              else pure (not applicationUncertain)
          let held = fixturesHeld || not quiescent
          removalOperation <- observeKindOwnerFamilyIntent bootstrap
          cleanup <-
            if stable && not held
              then public 300 ByteString.empty ["control", "delete", "--yes"]
              else pure (Left "the selected scope must retain fixture custody")
          absent <- if stable && not held then independentAbsence socket cluster else pure False
          retained <- independentHostData root generation (bootstrapNodeArtifact bootstrap)
          finished <- getMonotonicTimeNSec
          let componentObservations = either (const (map (const False) allPlatformComponents)) (\(values, _, _, _) -> values) result
              protocolObserved = either (const False) (\(_, checked, _, _) -> checked) result
              storageObserved = either (const False) (\(_, _, checked, _) -> checked) result
              fixtureRetired = either (const False) (\(_, _, _, checked) -> checked) result
              complete = and componentObservations && protocolObserved && storageObserved
              primary
                | complete = PrimarySucceeded
                | Nothing <- attempted = PrimaryIncomplete
                | otherwise = PrimaryFailed
              cleanupStatus
                | held || not stable = CleanupUnobservable
                | publicSucceeded cleanup && absent && retained = CleanupConfirmed
                | otherwise = CleanupFailed
              observationNames = map (Text.pack . ("catalog.ready." ++) . componentName) allPlatformComponents
          case result of
            Left failure -> writePhaseProgress ("phase-06 stopped at " ++ failure)
            Right _ -> pure ()
          (message, ok) <-
            publishScenario project $
              scenarioReport
                binding
                (ScenarioTiming started primaryEnd finished)
                primary
                cleanupStatus
                ( observationNames
                    ++ [ "catalog.authenticated-routes"
                       , "catalog.retained-application-data"
                       , "catalog.fixture-data-retired"
                       , "catalog.absent-after-removal"
                       , "catalog.host-data-retained"
                       ]
                )
                ( map (const (either (const False) (const True) result)) allPlatformComponents
                    ++ [protocolObserved, storageObserved, fixtureRetired, publicSucceeded cleanup, stable]
                )
                (componentObservations ++ [protocolObserved, storageObserved, fixtureRetired, absent, retained])
          writePhaseProgress message
          registered <- case settledRunOperation ok removalOperation of
            Just operation -> registerSettledTestRun bootstrap operation (scenarioRunId binding)
            Nothing -> pure False
          unless ok $ do
            today <- utctDay <$> getCurrentTime
            retentionRecorded <-
              writeRetentionRecord
                root
                "phase-06"
                (show primary ++ " " ++ show cleanupStatus)
                (addDays 14 today)
            unless retentionRecorded $
              writePhaseProgress "phase-06 could not record why its failed test root is retained"
          unless (not ok || registered) $
            writePhaseProgress "phase-06 passed but did not register its exact test root for cleanup"
          pure (if ok && registered then ExitSuccess else ExitFailure 1)
    _ ->
      writePhaseProgress "phase-06 could not bind the source, executable and test identity"
        >> pure (ExitFailure 2)
 where
  bootstrap = localPlatformBootstrap spec
  scope = bootstrapScope bootstrap
  root = scopeRoot scope
  cluster = scopeKindName scope
  project = scopeProjectAnchor scope
  socket = bootstrapRuntimeSocket bootstrap
  generation = Text.unpack (bootstrapRootGeneration bootstrap)
  cache = root </> "platform-kube-cache"
  artifactIdentity :: (BootstrapProjection -> Maybe ArtifactDeclaration) -> String
  artifactIdentity select = maybe "" artifactDigest (select bootstrap)

-- | A bounded, single-line account of a failed public command: its exit code
-- and the start of its diagnostic stream, never its standard output.
failureDetail :: Either String (Int, String, String) -> String
failureDetail result = case result of
  Right (code, _, diagnostic) -> "exit " ++ show code ++ ": " ++ take 400 (map flatten diagnostic)
  Left failure -> "unavailable: " ++ take 400 failure
 where
  flatten character = if character == '\n' || character == '\r' then ' ' else character

publicSucceeded :: Either String (Int, String, String) -> Bool
publicSucceeded result = case result of
  Right (0, _, _) -> True
  _ -> False

-- A refused or dropped reconcile reply is compatible with either an empty
-- journal or an admitted obligation. Hold the scope whenever the Authority
-- cannot independently settle that distinction.
observeApplicationQuiescence :: BootstrapProjection -> FilePath -> IO Bool -> IO Bool
observeApplicationQuiescence bootstrap project sameSpecification = do
  found <-
    observeLocalScope bootstrap project sameSpecification $ \context ->
      withScopePlatformAuthority bootstrap project (ctxKubeconfig context) $ \transport ->
        submitLocalPlatformOperation transport LocalPlatformOperationObserveState
  case found of
    Right (LocalPlatformOperationState Nothing) -> pure True
    Right (LocalPlatformOperationState (Just LocalPlatformSettledView {})) -> pure True
    Right (LocalPlatformOperationState (Just (LocalPlatformPendingView operation _))) -> do
      writePhaseProgress
        ("phase-06 retained application operation " ++ Text.unpack (ledgerOperationName operation))
      pure False
    _ -> do
      writePhaseProgress "phase-06 application journal is unobservable during cleanup"
      pure False

localOperationRef :: String -> Bool
localOperationRef value =
  "local-platform:" `isPrefixOf` value
    && length value <= 100
    && all
      (\character -> isAsciiLower character || isDigit character || character `elem` (":/_-" :: String))
      value

observeLocalScope
  :: BootstrapProjection
  -> FilePath
  -> IO Bool
  -> (ReconcileContext -> IO (Either String value))
  -> IO (Either String value)
observeLocalScope bootstrap project sameSpecification action = do
  leased <- withKindLease bootstrap $ \rootCurrent -> do
    let stable = (&&) <$> rootCurrent <*> sameSpecification
    withScopedPlatformContext bootstrap project stable $ \context -> do
      observed <- action context
      closing <- stable
      pure
        (if closing then observed else Left "the selected application scope changed during observation")
  pure $ case leased of
    Right (KindLeaseCompleted result) -> result
    _ -> Left "the selected application observer could not hold the kind lease"

scopedRead
  :: ([String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> String
  -> [String]
  -> ExceptT String IO ByteString.ByteString
scopedRead kube label arguments = ExceptT $ do
  value <- kube arguments ByteString.empty
  pure $ case value of
    Right (0, output, _) -> Right (BS8.pack output)
    _ -> Left label

-- | The cold full-catalog draw recorded before BookKeeper stalled. Admission
-- adds BookKeeper's write floor, giving the 29,460,000,000-byte lower bound
-- recorded in the Phase 6 storage entry. It is a minimum until a complete cold
-- replay measures the peak (P06-T09).
coldLaunchDrawBytes :: (Num a) => a
coldLaunchDrawBytes = 16970000000
