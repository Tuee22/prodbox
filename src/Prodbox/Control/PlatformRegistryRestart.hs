{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Control.PlatformRegistryRestart
  ( observeRegistryRestartTarget
  , restartBoundRegistry
  ) where

import Control.Concurrent (threadDelay)
import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE, withExceptT)
import Data.Aeson
  ( Object
  , Value
  , eitherDecodeStrict
  , encode
  , object
  , withObject
  , (.!=)
  , (.:)
  , (.:?)
  , (.=)
  )
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as Char8
import Data.ByteString.Lazy qualified as Lazy
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Control.PlatformReconcile (ReconcileContext, runPlatformKubectl)
import Prodbox.Control.PlatformRegistry
  ( platformRegistryDataDirectory
  , platformRegistryNamespace
  , platformRegistryNodePort
  )
import Prodbox.Lifecycle.Authority.LocalPlatformOperation (RegistryRestartTarget (..))
import System.Timeout (timeout)

data RegistryObjects = RegistryObjects
  { namespaceUid :: !Text
  , serviceUid :: !Text
  , deploymentUid :: !Text
  , pods :: ![RegistryPod]
  }
  deriving (Eq, Show)

data RegistryPod = RegistryPod
  { podName :: !Text
  , podUid :: !Text
  , podOwner :: !Text
  , podReady :: !Bool
  , podTerminating :: !Bool
  }
  deriving (Eq, Show)

observeRegistryRestartTarget :: ReconcileContext -> IO (Either String RegistryRestartTarget)
observeRegistryRestartTarget context = runExceptT $ do
  observed <- observeObjects context
  case pods observed of
    [pod]
      | podReady pod && not (podTerminating pod) ->
          pure
            RegistryRestartTarget
              { registryRestartNamespaceUid = namespaceUid observed
              , registryRestartServiceUid = serviceUid observed
              , registryRestartDeploymentUid = deploymentUid observed
              , registryRestartPodName = podName pod
              , registryRestartPodUid = podUid pod
              }
    _ -> throwE "Registry restart requires one Ready pod owned by the selected deployment."

restartBoundRegistry :: ReconcileContext -> RegistryRestartTarget -> IO (Either String ByteString)
restartBoundRegistry context expected = do
  settled <- timeout 240000000 (runExceptT restart)
  pure (maybe (Left "The selected Registry restart exceeded its observation deadline.") id settled)
 where
  restart = do
    current <- observeBound
    case filter ((== registryRestartPodUid expected) . podUid) (pods current) of
      [] -> observeReplacement 90
      [original]
        | podNameBound original current ->
            if podTerminating original
              then observeReplacement 90
              else requestDelete
      _ -> throwE "The admitted Registry pod identity or ownership changed."
  requestDelete = do
    result <-
      liftIO $
        runPlatformKubectl
          context
          45
          ["delete", "--raw=" ++ podPath, "--filename=-"]
          (Lazy.toStrict (encode options))
    let report failure = case result of
          Right (0, _, _) -> failure
          Right (code, _, _) -> "The conditional Registry pod deletion returned exit " ++ show code ++ ". " ++ failure
          Left _ -> "The conditional Registry pod deletion was unobservable. " ++ failure
    withExceptT report (observeReplacement 90)
  podNameBound original current =
    podName original == registryRestartPodName expected
      && all ((== podUid original) . podUid) (pods current)
  observeBound = do
    observed <- observeObjects context
    unless
      ( namespaceUid observed == registryRestartNamespaceUid expected
          && serviceUid observed == registryRestartServiceUid expected
          && deploymentUid observed == registryRestartDeploymentUid expected
      )
      (throwE "The Registry namespace, Deployment or Service changed since admission.")
    pure observed
  observeReplacement :: Int -> ExceptT String IO ByteString
  observeReplacement remaining = do
    observed <- observeBound
    case pods observed of
      [replacement]
        | podReady replacement
        , not (podTerminating replacement)
        , podUid replacement /= registryRestartPodUid expected -> do
            original <-
              readOptional
                context
                ["get", "pod", Text.unpack (registryRestartPodName expected), "-n", platformRegistryNamespace]
            case original of
              Nothing -> pure ()
              Just objectValue -> do
                projected <- except (parseEither podMetadata objectValue)
                unless (projected == podUid replacement && podName replacement == registryRestartPodName expected) $
                  throwE "The original Registry pod name has an unrelated occupant."
            let result =
                  [ registryRestartNamespaceUid expected
                  , registryRestartDeploymentUid expected
                  , registryRestartServiceUid expected
                  , registryRestartPodUid expected
                  , podUid replacement
                  ]
            pure (Lazy.toStrict (encode result))
      _
        | remaining <= 1 -> throwE "The selected Registry replacement is still unconfirmed."
        | otherwise -> liftIO (threadDelay 2000000) >> observeReplacement (remaining - 1)
  podPath =
    "/api/v1/namespaces/"
      ++ platformRegistryNamespace
      ++ "/pods/"
      ++ Text.unpack (registryRestartPodName expected)
  options =
    object
      [ "apiVersion" .= ("v1" :: Text)
      , "kind" .= ("DeleteOptions" :: Text)
      , "preconditions" .= object ["uid" .= registryRestartPodUid expected]
      ]

observeObjects :: ReconcileContext -> ExceptT String IO RegistryObjects
observeObjects context = do
  ns <-
    resource
      ["get", "namespace", platformRegistryNamespace]
      (resourceMetadata "Namespace" (Text.pack platformRegistryNamespace) Nothing)
  deploy <-
    resource
      ["get", "deployment", "registry", "-n", platformRegistryNamespace]
      (registryDeployment scoped)
  svc <-
    resource
      ["get", "service", "registry", "-n", platformRegistryNamespace]
      (registryService scoped)
  controllers <-
    resource
      ["get", "replicasets", "-l", "app=registry", "-n", platformRegistryNamespace]
      (ownedRegistryReplicaSets deploy)
  seenPods <-
    resource
      ["get", "pods", "-l", "app=registry", "-n", platformRegistryNamespace]
      (ownedRegistryPods controllers)
  closing <-
    resource
      ["get", "namespace", platformRegistryNamespace]
      (resourceMetadata "Namespace" (Text.pack platformRegistryNamespace) Nothing)
  unless (ns == closing) (throwE "The Registry namespace changed during observation.")
  pure RegistryObjects {namespaceUid = ns, deploymentUid = deploy, serviceUid = svc, pods = seenPods}
 where
  scoped = Just (Text.pack platformRegistryNamespace)
  resource :: [String] -> (Value -> Parser a) -> ExceptT String IO a
  resource arguments decoder = do
    observed <- readOptional context arguments
    decoded <- maybe (throwE "A required Registry resource is absent.") pure observed
    except (parseEither decoder decoded)

registryDeployment :: Maybe Text -> Value -> Parser Text
registryDeployment namespace resource = do
  identity <- resourceMetadata "Deployment" "registry" namespace resource
  withObject "Registry Deployment" (.: "spec") resource
    >>= withObject "Registry Deployment spec" validate
  pure identity
 where
  validate spec = do
    replicas <- spec .: "replicas"
    unless (replicas == (1 :: Int)) (fail "The selected Registry Deployment must have one replica.")
    template <- spec .: "template" >>= (.: "spec")
    volumes <- template .: "volumes"
    observed <- traverse registryVolume volumes
    unless
      (observed == [Just platformRegistryDataDirectory])
      (fail "The selected Registry Deployment has foreign retained storage.")
  registryVolume = withObject "Registry volume" $ \volume -> do
    name <- volume .: "name" :: Parser Text
    registryVolumePath name volume
  registryVolumePath "data" volume = Just <$> (volume .: "hostPath" >>= (.: "path"))
  registryVolumePath _ _ = pure Nothing

registryService :: Maybe Text -> Value -> Parser Text
registryService namespace resource = do
  identity <- resourceMetadata "Service" "registry" namespace resource
  withObject "Registry Service" (.: "spec") resource >>= withObject "Registry Service spec" validate
  pure identity
 where
  validate spec = do
    serviceType <- spec .: "type"
    ports <- spec .: "ports" >>= traverse (withObject "Registry service port" (.: "nodePort"))
    unless
      (serviceType == ("NodePort" :: Text) && ports == [platformRegistryNodePort])
      (fail "The selected Registry Service has a foreign publication.")

readOptional :: ReconcileContext -> [String] -> ExceptT String IO (Maybe Value)
readOptional context args = do
  response <-
    liftIO
      (runPlatformKubectl context 30 (args ++ ["--ignore-not-found", "-o", "json"]) ByteString.empty)
  except $ case response of
    Right (0, output, _)
      | null (words output) -> Right Nothing
      | otherwise -> Just <$> eitherDecodeStrict (Char8.pack output)
    _ -> Left "The selected Registry resource is unobservable."

resourceMetadata :: Text -> Text -> Maybe Text -> Value -> Parser Text
resourceMetadata kind name namespace = withObject "Registry resource" $ \resource -> do
  actualKind <- resource .: "kind"
  metadata <- resource .: "metadata"
  withObject
    "Registry resource metadata"
    ( \fields -> do
        actualName <- fields .: "name"
        actualNamespace <- fields .:? "namespace"
        unless (actualKind == kind && actualName == name && actualNamespace == namespace) $
          fail "The Registry resource has a foreign identity."
        whenNamespace fields
        fields .: "uid"
    )
    metadata
 where
  whenNamespace fields = case namespace of
    Just _ -> pure ()
    Nothing -> do
      labels <- fields .: "labels"
      plane <- withObject "Registry namespace labels" (.: "prodbox.io/plane") labels
      unless
        (plane == ("platform" :: Text))
        (fail "The Registry namespace is outside the selected platform.")

podMetadata :: Value -> Parser Text
podMetadata = withObject "Registry pod" $ \resource -> do
  metadata <- resource .: "metadata"
  withObject "Registry pod identity" (.: "uid") metadata

ownedRegistryReplicaSets :: Text -> Value -> Parser [Text]
ownedRegistryReplicaSets deployment = withObject "Registry ReplicaSets" $ \listing -> do
  members <- listing .: "items" :: Parser [Value]
  candidates <-
    traverse
      ( withObject "Registry ReplicaSet" $ \member -> do
          metadata <- member .: "metadata"
          withObject
            "Registry ReplicaSet metadata"
            ( \fields ->
                (,) <$> ownerUid "Deployment" fields <*> fields .: "uid"
            )
            metadata
      )
      members
  unless
    (all ((== deployment) . fst) candidates)
    (fail "A foreign ReplicaSet matches the Registry workload labels.")
  pure (map snd candidates)

ownedRegistryPods :: [Text] -> Value -> Parser [RegistryPod]
ownedRegistryPods controllers = withObject "Registry pods" $ \listing -> do
  items <- listing .: "items" :: Parser [Value]
  members <-
    traverse
      ( withObject "Registry pod" $ \pod -> do
          metadata <- pod .: "metadata"
          status <- pod .: "status"
          ready <-
            withObject
              "Registry pod status"
              ( \fields -> do
                  phase <- fields .: "phase"
                  conditions <- fields .:? "conditions" .!= ([] :: [Value])
                  readyConditions <-
                    traverse
                      ( withObject "Registry pod condition" $ \condition -> do
                          kind <- condition .: "type"
                          value <- condition .: "status"
                          pure (kind == ("Ready" :: Text) && value == ("True" :: Text))
                      )
                      conditions
                  pure (phase == ("Running" :: Text) && or readyConditions)
              )
              status
          withObject
            "Registry pod metadata"
            ( \fields ->
                RegistryPod
                  <$> fields .: "name"
                  <*> fields .: "uid"
                  <*> ownerUid "ReplicaSet" fields
                  <*> pure ready
                  <*> ((/= Nothing) <$> (fields .:? "deletionTimestamp" :: Parser (Maybe Text)))
            )
            metadata
      )
      items
  unless
    (all ((`elem` controllers) . podOwner) members)
    (fail "A foreign pod matches the Registry workload labels.")
  pure members

ownerUid :: Text -> Object -> Parser Text
ownerUid kind fields = do
  owners <- fields .: "ownerReferences" :: Parser [Value]
  case owners of
    [owner] ->
      withObject
        "Registry controller owner"
        ( \reference -> do
            actualKind <- reference .: "kind"
            controls <- reference .: "controller"
            unless
              (actualKind == kind && controls)
              (fail "The Registry workload controller differs from its admitted owner.")
            reference .: "uid"
        )
        owner
    _ -> fail "The Registry workload has no unique controller owner."
