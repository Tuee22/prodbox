{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Control.ScopePlatformReconcile
  ( reconcileScopePlatform
  , removeScopeComponent
  , restartScopeRegistry
  ) where

import Control.Monad (forM, unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Crypto.Random (getRandomBytes)
import Data.Aeson (encode)
import Data.ByteString (ByteString)
import Data.ByteString.Lazy qualified as Lazy
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.BootstrapProjection (bootstrapRootGeneration, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Config.LocalPlatformSpec
  ( LocalPlatformSpec
  , localPlatformAuthored
  , localPlatformBootstrap
  , localPlatformComponents
  , localPlatformReplicaCount
  , localPlatformSourceDigest
  , readLocalPlatformSpec
  , withLocalPlatformComponents
  )
import Prodbox.Config.SelectedDhall
  ( SelectedDhallPublication (SelectedDhallAlreadyMatches, SelectedDhallPublished)
  , readSelectedDhall
  , replaceSelectedDhall
  )
import Prodbox.Control.KindLease (KindLeaseOutcome (KindLeaseCompleted), withKindLease)
import Prodbox.Control.PlatformCapacity (admitLocalRuntimeReplicas)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformApi, PlatformPulsar, PlatformRedis, PlatformRegistry, PlatformWebsocket)
  , componentName
  )
import Prodbox.Control.PlatformObserve (observeReadyComponentIdentity)
import Prodbox.Control.PlatformReconcile
  ( PlatformReconcileFailure (..)
  , ReconcileContext (ctxKubeconfig, ctxNode, ctxRuntimeReplicas, ctxScopeCurrent, ctxScopeRoot)
  , reconcileSelection
  , withScopedPlatformContext
  )
import Prodbox.Control.PlatformRegistryRestart (observeRegistryRestartTarget, restartBoundRegistry)
import Prodbox.Control.PlatformRemoval
  ( observeRedisRemovalBindings
  , observeRedisRemovalComplete
  , observeWebsocketRemovalBindings
  , observeWebsocketRemovalComplete
  , removeSelectedRedis
  , removeSelectedWebsocket
  , requireRedisDependantsSettled
  )
import Prodbox.Control.PlatformRetainedStorage (admitLocalPulsarStorage)
import Prodbox.Control.PlatformSelection (renderSelectionError)
import Prodbox.Control.ScopePlatformAuthority
  ( proposeSelectedPlatformConfiguration
  , withScopePlatformAuthority
  )
import Prodbox.ControlPlane.AuthenticatedTransport (AuthenticatedClientTransport)
import Prodbox.ControlPlane.LocalPlatformOperationClient (submitLocalPlatformOperation)
import Prodbox.ControlPlane.LocalPlatformOperationProtocol
import Prodbox.Lifecycle.AdmissionLedgerProjection (ledgerOperationName)
import Prodbox.Lifecycle.Authority.Config (InForceConfig (..))
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformReadBack (..)
  , LocalPlatformRequest (..)
  , LocalRemovalTarget (..)
  , localPlatformRequestEffectDigest
  , localRemovalTargetName
  )
import Prodbox.Lifecycle.Authority.Submission
  ( ClientSequence (..)
  , OperationId (operationIdSequence)
  )
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))
import System.Directory (makeAbsolute)
import System.FilePath ((</>))

data SelectedPlatform = SelectedPlatform
  { selectedPath :: !FilePath
  , selectedSpec :: !LocalPlatformSpec
  , selectedContext :: !ReconcileContext
  , selectedExpectedSource :: !(IORef ByteString)
  }

withSelectedPlatform
  :: (Show result)
  => FilePath
  -> FilePath
  -> ( SelectedPlatform
       -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
       -> IO (Either String result)
     )
  -> IO (Either String result)
withSelectedPlatform selected repoRoot action = runExceptT $ do
  spec <- ExceptT (readSpec selected)
  let bootstrap = localPlatformBootstrap spec
      expectedPath = scopeRoot (bootstrapScope bootstrap) </> "config" </> "prodbox.dhall"
  absolute <- liftIO (makeAbsolute selected)
  unless
    (absolute == expectedPath)
    (throwE "select the retained deployment's config/prodbox.dhall for local reconciliation")
  expectedSource <- liftIO (newIORef (localPlatformSourceDigest spec))
  leased <- liftIO $ withKindLease bootstrap $ \rootStable ->
    let stable = (&&) <$> rootStable <*> selectedStillMatches absolute expectedSource
     in withScopedPlatformContext bootstrap repoRoot stable $ \context ->
          withScopePlatformAuthority
            bootstrap
            repoRoot
            (ctxKubeconfig context)
            (action (SelectedPlatform absolute spec context expectedSource))
  case leased of
    Right (KindLeaseCompleted result) -> except result
    Left failure -> throwE ("local platform scope lease refused " ++ show failure)
    Right other -> throwE ("local platform scope outcome is unconfirmed " ++ show other)

readSpec :: FilePath -> IO (Either String LocalPlatformSpec)
readSpec path = either (Left . show) Right <$> readLocalPlatformSpec path

selectedStillMatches :: FilePath -> IORef ByteString -> IO Bool
selectedStillMatches path expectedSource = do
  expected <- readIORef expectedSource
  fresh <- readSelectedDhall path
  pure (fmap (hexSha256 . TextEncoding.encodeUtf8) fresh == Right expected)

-- | Admit the selected configuration and exact healthy kind node before
-- applying application resources.
reconcileScopePlatform :: FilePath -> FilePath -> IO (Either String OperationId)
reconcileScopePlatform selected repoRoot = withSelectedPlatform selected repoRoot reconcilePlatform

reconcilePlatform
  :: SelectedPlatform
  -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> IO (Either String OperationId)
reconcilePlatform selected transport = runExceptT $ do
  let spec = selectedSpec selected
      runtimeReplicas =
        [ (component, localPlatformReplicaCount spec component)
        | component <- localPlatformComponents spec
        , component `elem` [PlatformApi, PlatformWebsocket]
        ]
      context = (selectedContext selected) {ctxRuntimeReplicas = runtimeReplicas}
      stable = ctxScopeCurrent context
      bootstrap = localPlatformBootstrap spec
      pulsarSelected = PlatformPulsar `elem` localPlatformComponents spec
      checkPulsarStorage = admitLocalPulsarStorage (ctxScopeRoot context)
  ensureStable stable
  ExceptT (admitLocalRuntimeReplicas context runtimeReplicas)
  when pulsarSelected (ExceptT checkPulsarStorage)
  configuration <- ExceptT (proposeSelectedPlatformConfiguration transport spec)
  let expected =
        LocalPlatformRequest
          { localPlatformAuthority = Text.pack (scopeKindName (bootstrapScope bootstrap))
          , localPlatformRootGeneration = bootstrapRootGeneration bootstrap
          , localPlatformNodeId = Text.pack (ctxNode context)
          , localPlatformAuthoredDigest = authoredDigest spec
          , localPlatformConfigGeneration = inForceGeneration configuration
          , localPlatformConfigDigest = inForceDigest configuration
          }
  observedCursor <- ExceptT (submitLocalPlatformOperation transport LocalPlatformOperationObserve)
  prior <- case observedCursor of
    LocalPlatformOperationObserved current -> pure current
    refused -> throwE (responseFailure "the Authority did not confirm the local operation cursor" refused)
  operation <- admitPlatform context transport (ClientSequence prior) expected
  let reportPending = operationFailure operation
  ensureOperationStable stable operation
  response <- liftIO (reconcileSelection context (localPlatformComponents spec))
  case response of
    Left (PlatformSelectionRefused failure) -> throwE (reportPending (renderSelectionError failure))
    Left (PlatformComponentFailed component failure) -> throwE (reportPending (componentName component ++ " " ++ failure))
    Right () -> pure ()
  observed <- forM (localPlatformComponents spec) $ \component -> do
    observation <-
      liftIO $
        observeReadyComponentIdentity
          stable
          (ctxKubeconfig context)
          (ctxScopeRoot context </> "platform-kube-cache")
          component
    case observation of
      Right identity -> pure (componentName component, identity)
      Left failure -> throwE (reportPending (componentName component ++ " " ++ failure))
  ensureOperationStable stable operation
  when pulsarSelected $ do
    storage <- liftIO checkPulsarStorage
    either (throwE . reportPending) pure storage
    ensureOperationStable stable operation
  settlePlatform transport expected operation (Lazy.toStrict (encode observed))

-- | A restart leaves the selected specification in force. The retained
-- request names the original Pod, so retries can observe its successor
-- without stopping the successor a second time.
restartScopeRegistry :: FilePath -> FilePath -> Maybe String -> IO (Either String OperationId)
restartScopeRegistry selected repoRoot requested =
  withSelectedPlatform selected repoRoot $ \scope transport ->
    runExceptT (restartRegistry scope transport requested)

restartRegistry
  :: SelectedPlatform
  -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> Maybe String
  -> ExceptT String IO OperationId
restartRegistry scope transport requested = do
  ensureStable stable
  unless (PlatformRegistry `elem` localPlatformComponents spec) $
    throwE "Registry is outside the selected application specification."
  state <- ExceptT (submitLocalPlatformOperation transport LocalPlatformOperationObserveState)
  retained <- case state of
    LocalPlatformOperationState current -> pure current
    refused -> throwE (responseFailure "the Registry restart journal is unavailable" refused)
  case retained of
    Just (LocalPlatformPendingView operation request@LocalPlatformRegistryRestartRequest {})
      | matchesRequested operation -> finish operation request
    Just (LocalPlatformPendingView operation _) ->
      throwE (operationFailure operation "the prior operation must settle before restarting Registry")
    Just (LocalPlatformSettledView operation request@LocalPlatformRegistryRestartRequest {})
      | Just name <- requested
      , name == Text.unpack (ledgerOperationName operation) -> do
          verifyScope operation request
          pure operation
    _ | Just _ <- requested -> throwE "No retained Registry restart matches the requested operation ID."
    _ -> do
      accepted <- ExceptT (proposeSelectedPlatformConfiguration transport spec)
      target <- ExceptT (observeRegistryRestartTarget context)
      let request =
            LocalPlatformRegistryRestartRequest
              { localPlatformAuthority = authority
              , localPlatformRootGeneration = bootstrapRootGeneration bootstrap
              , localPlatformNodeId = Text.pack (ctxNode context)
              , localPlatformAuthoredDigest = authoredDigest spec
              , localPlatformConfigGeneration = inForceGeneration accepted
              , localPlatformConfigDigest = inForceDigest accepted
              , localPlatformRegistryRestartTarget = target
              }
          prior = case retained of
            Just (LocalPlatformSettledView operation _) -> operationIdSequence operation
            _ -> ClientSequence 0
      operation <- admitPlatform context transport prior request
      finish operation request
 where
  context = selectedContext scope
  stable = ctxScopeCurrent context
  spec = selectedSpec scope
  bootstrap = localPlatformBootstrap spec
  authority = Text.pack (scopeKindName (bootstrapScope bootstrap))
  matchesRequested operation = maybe True (== Text.unpack (ledgerOperationName operation)) requested
  verifyScope operation request = do
    ensureOperationStable stable operation
    unless
      ( localPlatformAuthority request == authority
          && localPlatformRootGeneration request == bootstrapRootGeneration bootstrap
          && localPlatformNodeId request == Text.pack (ctxNode context)
          && localPlatformAuthoredDigest request == authoredDigest spec
      )
      (throwE (operationFailure operation "the selected Registry restart scope changed"))
  finish operation request = case request of
    LocalPlatformRegistryRestartRequest {localPlatformRegistryRestartTarget = target} -> do
      verifyScope operation request
      observed <- ExceptT (mapFailure (operationFailure operation) (restartBoundRegistry context target))
      ensureOperationStable stable operation
      settlePlatform transport request operation observed
    _ -> throwE (operationFailure operation "the retained request is outside the Registry restart")

-- | Remove a selected component through its original Authority request.
-- The specification is durable before the workload is retired.
removeScopeComponent
  :: LocalRemovalTarget -> FilePath -> FilePath -> IO (Either String (Maybe OperationId))
removeScopeComponent target selected repoRoot =
  withSelectedPlatform selected repoRoot $ \scope transport ->
    runExceptT (removeComponent target scope transport)

removeComponent
  :: LocalRemovalTarget
  -> SelectedPlatform
  -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> ExceptT String IO (Maybe OperationId)
removeComponent target scope transport = do
  ensureStable stable
  cursor <- ExceptT (submitLocalPlatformOperation transport LocalPlatformOperationObserveState)
  retained <- case cursor of
    LocalPlatformOperationState current -> pure current
    refused -> throwE (responseFailure "the local removal journal is unavailable" refused)
  case retained of
    Just
      ( LocalPlatformPendingView
          operation
          request@LocalPlatformDeleteRequest {}
        )
        | localPlatformRemovalComponent request == name ->
            Just <$> finishRemoval operation request
    Just (LocalPlatformPendingView operation _) ->
      throwE (operationFailure operation "the prior operation must settle before component removal")
    _
      | component `elem` localPlatformComponents spec -> do
          desired <- replacement
          ExceptT checkDependants
          accepted <- ExceptT (proposeSelectedPlatformConfiguration transport spec)
          bindings <- ExceptT observeBindings
          let bootstrap = localPlatformBootstrap spec
              request =
                LocalPlatformDeleteRequest
                  { localPlatformAuthority = Text.pack (scopeKindName (bootstrapScope bootstrap))
                  , localPlatformRootGeneration = bootstrapRootGeneration bootstrap
                  , localPlatformNodeId = Text.pack (ctxNode context)
                  , localPlatformAuthoredDigest = authoredDigest spec
                  , localPlatformConfigGeneration = inForceGeneration accepted
                  , localPlatformConfigDigest = inForceDigest accepted
                  , localPlatformRemovalComponent = name
                  , localPlatformRemovalAuthoredDigest = authoredDigest desired
                  , localPlatformRemovalResources = bindings
                  }
              prior = case retained of
                Just (LocalPlatformSettledView operation _) -> operationIdSequence operation
                _ -> ClientSequence 0
          operation <- admitPlatform context transport prior request
          Just <$> finishRemoval operation request
      | otherwise -> do
          _ <- ExceptT observeComplete
          _ <- ExceptT (proposeSelectedPlatformConfiguration transport spec)
          pure $ case retained of
            Just (LocalPlatformSettledView operation request@LocalPlatformDeleteRequest {})
              | localPlatformRemovalComponent request == name
              , localPlatformRequestEffectDigest request == authoredDigest spec ->
                  Just operation
            _ -> Nothing
 where
  name = localRemovalTargetName target
  (component, checkDependants, observeBindings, observeComplete, removeResources) = case target of
    RemoveLocalRedis ->
      ( PlatformRedis
      , requireRedisDependantsSettled context
      , observeRedisRemovalBindings context
      , observeRedisRemovalComplete context
      , removeSelectedRedis context
      )
    RemoveLocalWebsocket ->
      ( PlatformWebsocket
      , pure (Right ())
      , observeWebsocketRemovalBindings context
      , observeWebsocketRemovalComplete context
      , removeSelectedWebsocket context
      )
  context = selectedContext scope
  stable = ctxScopeCurrent context
  spec = selectedSpec scope
  path = selectedPath scope
  replacement =
    except $
      either (Left . show) Right $
        withLocalPlatformComponents spec (filter (/= component) (localPlatformComponents spec))
  finishRemoval operation request@LocalPlatformDeleteRequest {} = do
    let pending = operationFailure operation
        bootstrap = localPlatformBootstrap spec
    ensureOperationStable stable operation
    unless
      ( localPlatformAuthority request == Text.pack (scopeKindName (bootstrapScope bootstrap))
          && localPlatformRootGeneration request == bootstrapRootGeneration bootstrap
          && localPlatformNodeId request == Text.pack (ctxNode context)
      )
      (throwE (pending "the selected kind identity differs from the retained removal request"))
    ExceptT (mapFailure pending checkDependants)
    desired <-
      if authoredDigest spec == localPlatformRequestEffectDigest request
        then pure spec
        else do
          next <- replacement
          unless
            ( authoredDigest spec == localPlatformAuthoredDigest request
                && authoredDigest next == localPlatformRequestEffectDigest request
            )
            (throwE (pending "the selected source differs from both retained removal specifications"))
          published <-
            liftIO (replaceSelectedDhall path (localPlatformSourceDigest spec) (localPlatformAuthored next))
          unless (published `elem` [SelectedDhallPublished, SelectedDhallAlreadyMatches]) $
            throwE (pending ("the selected component change is unconfirmed " ++ show published))
          liftIO (writeIORef (selectedExpectedSource scope) (localPlatformSourceDigest next))
          pure next
    observed <- ExceptT (mapFailure pending (readSpec path))
    unless (observed == desired && component `notElem` localPlatformComponents observed) $
      throwE (pending "the authored selection still includes the removed component")
    actual <-
      ExceptT (mapFailure pending (removeResources (localPlatformRemovalResources request)))
    ensureOperationStable stable operation
    confirmed <- settlePlatform transport request operation actual
    _ <- ExceptT (proposeSelectedPlatformConfiguration transport observed)
    pure confirmed
  finishRemoval operation LocalPlatformRequest {} =
    throwE (operationFailure operation "the retained request is a reconcile")
  finishRemoval operation LocalPlatformRegistryRestartRequest {} =
    throwE (operationFailure operation "the retained request is a Registry restart")

authoredDigest :: LocalPlatformSpec -> Text
authoredDigest = TextEncoding.decodeUtf8 . localPlatformSourceDigest

admitPlatform
  :: ReconcileContext
  -> AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> ClientSequence
  -> LocalPlatformRequest
  -> ExceptT String IO OperationId
admitPlatform context transport (ClientSequence prior) request = do
  nonce <- liftIO (getRandomBytes 16 :: IO ByteString)
  let key = "local-platform-" <> Text.take 32 (TextEncoding.decodeUtf8 (hexSha256 nonce))
  ensureStable (ctxScopeCurrent context)
  response <-
    ExceptT (submitLocalPlatformOperation transport (LocalPlatformOperationAdmit prior key request))
  case response of
    LocalPlatformOperationReady operation -> pure operation
    LocalPlatformOperationBusy operation ->
      throwE (operationFailure operation "the prior operation must settle")
    other -> throwE (responseFailure "the Authority did not confirm local admission" other)

settlePlatform
  :: AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> LocalPlatformRequest
  -> OperationId
  -> ByteString
  -> ExceptT String IO OperationId
settlePlatform transport request operation resources = do
  let outcome =
        LocalPlatformReadBack
          { observedLocalPlatformNodeId = localPlatformNodeId request
          , observedLocalPlatformAuthoredDigest = localPlatformRequestEffectDigest request
          , observedLocalPlatformResourcesDigest = TextEncoding.decodeUtf8 (hexSha256 resources)
          }
      pending = operationFailure operation
  response <-
    ExceptT
      ( mapFailure
          pending
          (submitLocalPlatformOperation transport (LocalPlatformOperationSettle operation outcome))
      )
  case response of
    LocalPlatformOperationRecorded confirmed -> pure confirmed
    refused -> throwE (pending (responseFailure "the Authority did not confirm settlement" refused))

mapFailure :: (String -> String) -> IO (Either String result) -> IO (Either String result)
mapFailure describe = fmap (either (Left . describe) Right)

operationFailure :: OperationId -> String -> String
operationFailure operation reason =
  "local platform operation "
    ++ Text.unpack (ledgerOperationName operation)
    ++ " remains pending. "
    ++ reason

responseFailure :: String -> LocalPlatformOperationResponse -> String
responseFailure fallback response = case response of
  LocalPlatformOperationRefused reason -> Text.unpack reason
  LocalPlatformOperationUnobservable reason -> Text.unpack reason
  _ -> fallback

ensureOperationStable :: IO Bool -> OperationId -> ExceptT String IO ()
ensureOperationStable stable operation =
  ExceptT (mapFailure (operationFailure operation) (runExceptT (ensureStable stable)))

ensureStable :: IO Bool -> ExceptT String IO ()
ensureStable stable = do
  matches <- liftIO stable
  unless matches (throwE "the selected local platform scope or configuration changed")
