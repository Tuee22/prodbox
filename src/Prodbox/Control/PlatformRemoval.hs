{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Control.PlatformRemoval
  ( requireRedisDependantsSettled
  , observeRedisRemovalBindings
  , removeSelectedRedis
  , observeRedisRemovalComplete
  , observeWebsocketRemovalBindings
  , removeSelectedWebsocket
  , observeWebsocketRemovalComplete
  ) where

import Control.Concurrent (threadDelay)
import Control.Monad (forM_, unless, (>=>))
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.Aeson (Value, eitherDecodeStrict, encode, object, withObject, (.:), (.:?), (.=))
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.ByteString.Lazy qualified as Lazy
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformKeycloak, PlatformRedis, PlatformWebsocket)
  , componentName
  , componentNamespace
  )
import Prodbox.Control.PlatformReconcile (ReconcileContext, runPlatformKubectl)
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformResourceBinding (..)
  )

data RedisResource = RedisDeployment | RedisService
  deriving (Eq)

redisNamespace :: String
redisNamespace = componentNamespace PlatformRedis

redisResources :: [RedisResource]
redisResources = [RedisDeployment, RedisService]

resourceName :: RedisResource -> Text
resourceName RedisDeployment = "deployment"
resourceName RedisService = "service"

resourcePath :: RedisResource -> String
resourcePath resource = prefix ++ "/namespaces/" ++ redisNamespace ++ suffix
 where
  (prefix, suffix) = case resource of
    RedisDeployment -> ("/apis/apps/v1", "/deployments/redis")
    RedisService -> ("/api/v1", "/services/redis")

-- An authored selection can drop a component before its workload is removed.
-- An existing websocket controller can still start a Redis consumer.
requireRedisDependantsSettled :: ReconcileContext -> IO (Either String ())
requireRedisDependantsSettled ctx = runExceptT $ do
  before <- ExceptT observeNamespace
  case before of
    Nothing -> pure ()
    Just namespaceUid -> do
      deployment <-
        ExceptT $
          observePlatformIdentity
            ctx
            ["get", "deployment", workload, "--namespace", namespace]
            (readIdentity workload (Just namespace))
      unless (deployment == Nothing) (throwE "The websocket Deployment still depends on Redis.")
      observeWebsocketPodsAbsent ctx
      closing <- ExceptT observeNamespace
      unless (closing == Just namespaceUid) (throwE "The websocket namespace changed during observation.")
 where
  namespace = websocketNamespace
  workload = componentName PlatformWebsocket
  observeNamespace =
    observePlatformIdentity ctx ["get", "namespace", namespace] (readIdentity namespace Nothing)
  readIdentity :: String -> Maybe String -> Value -> Parser Text
  readIdentity expectedName expectedNamespace = withObject "websocket dependency" $ \resource -> do
    metadata <- resource .: "metadata"
    name <- metadata .: "name"
    observedNamespace <- metadata .:? "namespace"
    deletion <- metadata .:? "deletionTimestamp" :: Parser (Maybe Text)
    uid <- metadata .: "uid"
    unless
      ( name == expectedName
          && observedNamespace == expectedNamespace
          && deletion == Nothing
          && not (Text.null uid)
      )
      (fail "The selected websocket dependency identity is unobservable.")
    pure uid

observeRedisRemovalBindings :: ReconcileContext -> IO (Either String [LocalPlatformResourceBinding])
observeRedisRemovalBindings ctx = runExceptT $ do
  namespace <- ExceptT (observeRedisNamespace ctx)
  resources <- case namespace of
    Nothing -> pure [LocalPlatformResourceBinding (resourceName resource) Nothing | resource <- redisResources]
    Just uid -> do
      observed <- traverse (ExceptT . observeRedisChild ctx) redisResources
      closing <- ExceptT (observeRedisNamespace ctx)
      unless (closing == Just uid) (throwE "the selected Redis namespace changed during observation")
      pure observed
  pure (LocalPlatformResourceBinding "namespace" namespace : resources)

removeSelectedRedis
  :: ReconcileContext -> [LocalPlatformResourceBinding] -> IO (Either String ByteString)
removeSelectedRedis ctx expected = runExceptT $ do
  witnessed <- ExceptT (observeRedisRemovalBindings ctx)
  case (witnessed, expected) of
    (observedNamespace : children, proposedNamespace : proposedChildren)
      | observedNamespace == proposedNamespace
      , map localPlatformResourceName children == map localPlatformResourceName proposedChildren -> do
          forM_ (zip3 redisResources proposedChildren children) removeChild
          final <- ExceptT (observeRedisRemovalComplete ctx)
          unless
            (take 1 final == [observedNamespace])
            (throwE "the selected Redis namespace changed after removal")
          pure
            ( Lazy.toStrict
                (encode [(localPlatformResourceName binding, localPlatformResourceUid binding) | binding <- final])
            )
    _ -> throwE "the Redis removal bindings do not match the selected scope"
 where
  removeChild (resource, admitted, observed) = case localPlatformResourceUid observed of
    Nothing -> pure ()
    Just uid
      | observed == admitted -> do
          attempted <-
            liftIO $
              runPlatformKubectl
                ctx
                45
                ["delete", "--raw=" ++ resourcePath resource, "--filename=-"]
                (deleteOptions uid)
          confirmRemoval resource uid (failureDetail attempted) (24 :: Int)
      | otherwise -> throwE "the selected Redis object identity changed since admission"
  failureDetail result = case result of
    Right (0, _, _) -> ""
    Right (_, _, failure) -> ". Kubernetes reported " ++ take 160 failure
    Left failure -> ". The deletion call reported " ++ failure
  confirmRemoval resource expectedUid primary retries = do
    LocalPlatformResourceBinding _ uid <- ExceptT (observeRedisChild ctx resource)
    case uid of
      Nothing -> pure ()
      Just actual
        | actual /= expectedUid ->
            throwE ("a different Redis resource now occupies the admitted name" ++ primary)
        | retries <= 1 -> throwE ("the admitted Redis resource remains present" ++ primary)
        | otherwise ->
            liftIO (threadDelay 2000000) >> confirmRemoval resource expectedUid primary (retries - 1)

observeRedisRemovalComplete :: ReconcileContext -> IO (Either String [LocalPlatformResourceBinding])
observeRedisRemovalComplete ctx = runExceptT $ do
  seen <- ExceptT (observeRedisRemovalBindings ctx)
  case seen of
    namespace : children
      | all ((== Nothing) . localPlatformResourceUid) children ->
          case localPlatformResourceUid namespace of
            Nothing -> pure seen
            Just uid -> do
              result <-
                liftIO $
                  runPlatformKubectl
                    ctx
                    40
                    ["get", "pods", "--namespace", redisNamespace, "-l", "app=redis", "-o", "json"]
                    ByteString.empty
              unless (decodeKubectlObject noPods result == Right True) (throwE "Redis Pod absence is unconfirmed")
              closing <- ExceptT (observeRedisNamespace ctx)
              unless (closing == Just uid) (throwE "the selected Redis namespace changed during Pod observation")
              pure seen
    _ -> throwE "Redis removal is unconfirmed"
 where
  noPods = withObject "Redis Pod list" $ \listing -> null <$> (listing .: "items" :: Parser [Value])

observeRedisNamespace :: ReconcileContext -> IO (Either String (Maybe Text))
observeRedisNamespace ctx =
  observePlatformIdentity ctx ["get", "namespace", redisNamespace] $ withObject "Redis namespace" $ \resource -> do
    metadata <- resource .: "metadata"
    withObject "Redis namespace identity" decodeMetadata metadata
 where
  decodeMetadata fields = do
    name <- fields .: "name"
    labels <- fields .: "labels"
    plane <- withObject "namespace labels" (.: "prodbox.io/plane") labels :: Parser Text
    if plane == "platform" && name == Text.pack redisNamespace
      then fields .: "uid"
      else fail "Redis namespace ownership differs from the selected platform"

observeRedisChild
  :: ReconcileContext -> RedisResource -> IO (Either String LocalPlatformResourceBinding)
observeRedisChild ctx resource = do
  let label = resourceName resource
  observed <-
    observePlatformIdentity
      ctx
      ["get", Text.unpack label, "redis", "--namespace", redisNamespace]
      decodeIdentity
  pure (LocalPlatformResourceBinding label <$> observed)
 where
  decodeIdentity = withObject "Redis workload" $ \workload -> do
    metadata <- workload .: "metadata"
    spec <- workload .: "spec"
    selector <- withObject "Redis workload spec" (.: "selector") spec
    labels <- case resource of
      RedisDeployment -> withObject "Redis Deployment selector" (.: "matchLabels") selector
      RedisService -> pure selector
    app <- withObject "Redis selector labels" (.: "app") labels :: Parser Text
    withObject "Redis workload identity" (decodeMetadata app) metadata
  decodeMetadata app fields = do
    name <- fields .: "name" :: Parser Text
    namespace <- fields .: "namespace"
    if app == "redis" && name == "redis" && namespace == Text.pack redisNamespace
      then fields .: "uid"
      else fail "Redis workload ownership differs from the selected platform"

data WebsocketResource = WebsocketResource
  { websocketBindingName :: !Text
  , websocketResourceNamespace :: !String
  , websocketResourceApi :: !String
  , websocketResourcePlural :: !String
  , websocketResourceName :: !String
  }

websocketNamespace, identityNamespace, vaultNamespace :: String
websocketNamespace = componentNamespace PlatformWebsocket
identityNamespace = componentNamespace PlatformKeycloak
vaultNamespace = managementNamespace

websocketNamespaces :: [(Text, String)]
websocketNamespaces =
  [ ("namespace", websocketNamespace)
  , ("identity-namespace", identityNamespace)
  , ("vault-namespace", vaultNamespace)
  ]

websocketResources :: [WebsocketResource]
websocketResources =
  [ owned "http-route" routes "httproutes" "websocket"
  , owned "oidc-route" routes "httproutes" "websocket-oidc"
  , owned "jwt-policy" "gateway.envoyproxy.io/v1alpha1" "securitypolicies" "websocket-jwt"
  , owned "deployment" "apps/v1" "deployments" "websocket"
  , owned "service" "v1" "services" "websocket"
  , WebsocketResource
      "identity-grant"
      identityNamespace
      "gateway.networking.k8s.io/v1beta1"
      "referencegrants"
      "websocket-keycloak-jwks"
  , WebsocketResource "vault-ingress" vaultNamespace policies "networkpolicies" "vault-local-websocket"
  , owned "network-policy" policies "networkpolicies" "websocket-isolation"
  , owned "config" "v1" "configmaps" "websocket-config"
  , owned "service-account" "v1" "serviceaccounts" "websocket"
  ]
 where
  owned name = WebsocketResource name websocketNamespace
  routes = "gateway.networking.k8s.io/v1"
  policies = "networking.k8s.io/v1"

observeWebsocketRemovalBindings
  :: ReconcileContext -> IO (Either String [LocalPlatformResourceBinding])
observeWebsocketRemovalBindings ctx = runExceptT $ do
  before <- observeWebsocketNamespaces ctx
  resources <- traverse (observeWebsocketResource ctx before) websocketResources
  after <- observeWebsocketNamespaces ctx
  unless (before == after) (throwE "A websocket resource namespace changed during observation.")
  pure (map snd before ++ resources)

observeWebsocketNamespaces
  :: ReconcileContext -> ExceptT String IO [(String, LocalPlatformResourceBinding)]
observeWebsocketNamespaces ctx = traverse observe websocketNamespaces
 where
  observe (binding, namespace) = do
    uid <-
      ExceptT $
        observePlatformIdentity
          ctx
          ["get", "namespace", namespace]
          (withObject "websocket resource namespace" (.: "metadata") >=> namespaceIdentity namespace)
    pure (namespace, LocalPlatformResourceBinding binding uid)
  namespaceIdentity namespace = withObject "namespace identity" $ \metadata -> do
    name <- metadata .: "name"
    deleting <- metadata .:? "deletionTimestamp" :: Parser (Maybe Text)
    unless (name == namespace && deleting == Nothing) (fail "The websocket namespace identity changed.")
    metadata .: "uid"

observeWebsocketResource
  :: ReconcileContext
  -> [(String, LocalPlatformResourceBinding)]
  -> WebsocketResource
  -> ExceptT String IO LocalPlatformResourceBinding
observeWebsocketResource ctx namespaces resource =
  case lookup namespace namespaces of
    Nothing -> throwE "The websocket resource namespace binding is missing."
    Just namespaceBinding -> do
      uid <- case localPlatformResourceUid namespaceBinding of
        Nothing -> pure Nothing
        Just _ ->
          ExceptT $
            observePlatformIdentity
              ctx
              ["get", resourceType, websocketResourceName resource, "--namespace", namespace]
              (withObject "websocket release resource" decodeResource)
      pure (LocalPlatformResourceBinding (websocketBindingName resource) uid)
 where
  namespace = websocketResourceNamespace resource
  resourceType =
    websocketResourcePlural resource ++ case websocketResourceApi resource of
      "v1" -> ""
      group -> "." ++ takeWhile (/= '/') group
  decodeResource item = do
    metadata <- item .: "metadata"
    withObject "websocket resource metadata" decodeMetadata metadata
  decodeMetadata metadata = do
    name <- metadata .: "name"
    observedNamespace <- metadata .: "namespace"
    annotations <- metadata .: "annotations"
    (release, releaseNamespace) <-
      withObject
        "the websocket release annotation"
        ( \fields -> (,) <$> fields .: "meta.helm.sh/release-name" <*> fields .: "meta.helm.sh/release-namespace"
        )
        annotations
    unless
      ( name == websocketResourceName resource
          && observedNamespace == namespace
          && release == ("websocket" :: String)
          && releaseNamespace == websocketNamespace
      )
      (fail "The websocket resource is owned by another release.")
    metadata .: "uid"

websocketResourcePath :: WebsocketResource -> String
websocketResourcePath resource =
  prefix
    ++ "/namespaces/"
    ++ websocketResourceNamespace resource
    ++ "/"
    ++ websocketResourcePlural resource
    ++ "/"
    ++ websocketResourceName resource
 where
  prefix = case websocketResourceApi resource of
    "v1" -> "/api/v1"
    group -> "/apis/" ++ group

removeSelectedWebsocket
  :: ReconcileContext -> [LocalPlatformResourceBinding] -> IO (Either String ByteString)
removeSelectedWebsocket ctx expected = runExceptT $ do
  before <- ExceptT (observeWebsocketRemovalBindings ctx)
  let namespaceCount = length websocketNamespaces
      (namespaces, resources) = splitAt namespaceCount before
      (admittedNamespaces, admittedResources) = splitAt namespaceCount expected
  unless
    ( namespaces == admittedNamespaces
        && map localPlatformResourceName resources == map localPlatformResourceName admittedResources
    )
    $ throwE "The websocket removal bindings do not match the selected scope."
  unless (and (zipWith sameOrAbsent admittedResources resources)) $
    throwE "A replacement websocket object occupies an admitted name."
  forM_ (zip websocketResources resources) (removeResource admittedNamespaces)
  final <- ExceptT (observeWebsocketRemovalComplete ctx)
  unless (take namespaceCount final == admittedNamespaces) $
    throwE "A websocket resource namespace changed after removal."
  pure
    ( Lazy.toStrict
        (encode [(localPlatformResourceName binding, localPlatformResourceUid binding) | binding <- final])
    )
 where
  removeResource admittedNamespaces (resource, observed) = case localPlatformResourceUid observed of
    Nothing -> pure ()
    Just uid -> do
      attempted <-
        liftIO $
          runPlatformKubectl
            ctx
            45
            ["delete", "--raw=" ++ websocketResourcePath resource, "--filename=-"]
            (deleteOptions uid)
      confirmAbsent admittedNamespaces resource uid (failureDetail attempted) (24 :: Int)
  sameOrAbsent admitted observed = admitted == observed || localPlatformResourceUid observed == Nothing
  failureDetail result = case result of
    Right (0, _, _) -> ""
    Right (_, _, failure) -> " Kubernetes reported " ++ take 160 failure
    Left failure -> " The deletion call reported " ++ failure
  confirmAbsent admittedNamespaces resource uid primary attempts = do
    currentNamespaces <- observeWebsocketNamespaces ctx
    unless (map snd currentNamespaces == admittedNamespaces) $
      throwE "A websocket resource namespace changed after a deletion."
    current <- observeWebsocketResource ctx currentNamespaces resource
    case localPlatformResourceUid current of
      Nothing -> pure ()
      Just seen
        | seen /= uid -> throwE ("A replacement websocket object appeared after a deletion." ++ primary)
        | attempts <= 1 -> throwE ("The admitted websocket object remains present." ++ primary)
        | otherwise ->
            liftIO (threadDelay 2000000) >> confirmAbsent admittedNamespaces resource uid primary (attempts - 1)

observeWebsocketRemovalComplete
  :: ReconcileContext -> IO (Either String [LocalPlatformResourceBinding])
observeWebsocketRemovalComplete ctx = runExceptT $ do
  observed <- ExceptT (observeWebsocketRemovalBindings ctx)
  let (namespaces, resources) = splitAt (length websocketNamespaces) observed
  unless (all ((== Nothing) . localPlatformResourceUid) resources) $
    throwE "Websocket resource absence is unconfirmed."
  case namespaces of
    own : _ | localPlatformResourceUid own /= Nothing -> do
      observeWebsocketPodsAbsent ctx
      closing <- observeWebsocketNamespaces ctx
      unless (map snd closing == namespaces) $
        throwE "A websocket namespace changed during the Pod observation."
    _ -> pure ()
  pure observed

observeWebsocketPodsAbsent :: ReconcileContext -> ExceptT String IO ()
observeWebsocketPodsAbsent ctx = do
  pods <-
    liftIO $
      runPlatformKubectl
        ctx
        40
        [ "get"
        , "pods"
        , "--namespace"
        , websocketNamespace
        , "-l"
        , "app.kubernetes.io/name=websocket,app.kubernetes.io/instance=websocket"
        , "-o"
        , "json"
        ]
        ByteString.empty
  unless (decodeKubectlObject noPods pods == Right True) $
    throwE "Websocket Pod absence is unconfirmed."
 where
  noPods = withObject "websocket Pod list" $ \listing -> null <$> (listing .: "items" :: Parser [Value])

deleteOptions :: Text -> ByteString
deleteOptions uid =
  Lazy.toStrict . encode $
    object
      [ "apiVersion" .= ("v1" :: Text)
      , "kind" .= ("DeleteOptions" :: Text)
      , "preconditions" .= object ["uid" .= uid]
      , "propagationPolicy" .= ("Foreground" :: Text)
      ]

observePlatformIdentity
  :: ReconcileContext -> [String] -> (Value -> Parser Text) -> IO (Either String (Maybe Text))
observePlatformIdentity ctx arguments parser = do
  result <-
    runPlatformKubectl ctx 40 (arguments ++ ["--ignore-not-found=true", "-o", "json"]) ByteString.empty
  pure $ case result of
    Right (0, "", _) -> Right Nothing
    _ -> Just <$> decodeKubectlObject parser result

decodeKubectlObject
  :: (Value -> Parser value) -> Either String (Int, String, String) -> Either String value
decodeKubectlObject parser result = case result of
  Left failure -> Left failure
  Right (0, out, _) -> eitherDecodeStrict (BS8.pack out) >>= parseEither parser
  Right (_, _, err) -> Left (take 200 err)
