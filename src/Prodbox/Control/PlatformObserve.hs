{-# LANGUAGE OverloadedStrings #-}

-- | Read-only observation of the platform components of a selected deployment
-- (phase 6 task P06-T05). Each component is reported as one of three states that
-- are never conflated: its namespace is absent (not deployed), its Pods were read
-- (with how many are ready), or the cluster could not be read at all. The
-- observation reads only the selected deployment's own cluster credential.
module Prodbox.Control.PlatformObserve
  ( ComponentObservation (..)
  , observeComponent
  , observeReadyComponentIdentity
  , podReadiness
  , readReadyPlatformPods
  , renderComponentObservation
  , renderSelectedObservation
  , renderServiceStatus
  , observeComponentLogs
  ) where

import Control.Monad ((>=>))
import Data.Aeson (Value (..), eitherDecodeStrict, withObject, (.:), (.:?))
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.Foldable (toList)
import Data.List (isInfixOf, sort)
import Data.Set qualified as Set
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent
  , componentName
  , componentNamespace
  )
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.Retry (PollOutcome (..), deploymentRevisionObservationRetryPolicy, pollUntilReady)
import System.Timeout (timeout)

data ComponentObservation
  = NamespaceAbsent
  | -- | Pods counted as running work, and the names of those not ready.
    PodsRead !Int ![String]
  | Unobservable !String
  deriving (Eq, Show)

-- | From the JSON of @kubectl get pods@: how many Pods are doing work (completed
-- Pods are not counted) and the names of those that are not Ready.
podReadiness :: ByteString.ByteString -> Either String (Int, [String])
podReadiness bytes = do
  document <- eitherDecodeStrict bytes
  items <- case document of
    Object fields -> case KeyMap.lookup (Key.fromString "items") fields of
      Just (Array values) -> Right (toList values)
      _ -> Left "the pod list has no items array"
    _ -> Left "the pod list is not an object"
  let working = [pod | pod <- items, phaseOf pod `notElem` ["Succeeded", "Failed"]]
  pure (length working, [nameOf pod | pod <- working, not (readyOf pod)])
 where
  field name (Object fields) = KeyMap.lookup (Key.fromString name) fields
  field _ _ = Nothing
  textAt path value = case foldl (\acc name -> acc >>= field name) (Just value) path of
    Just (String text) -> Text.unpack text
    _ -> ""
  phaseOf = textAt ["status", "phase"]
  nameOf = textAt ["metadata", "name"]
  readyOf pod = case field "status" pod >>= field "conditions" of
    Just (Array conditions) ->
      or
        [ textAt ["type"] condition == "Ready" && textAt ["status"] condition == "True"
        | condition <- toList conditions
        ]
    _ -> False

observeComponent :: FilePath -> FilePath -> PlatformComponent -> IO ComponentObservation
observeComponent kubeconfig cache component = do
  let kubectl = observeKubectl kubeconfig cache 40 20
      namespace = componentNamespace component
  namespaceRead <- kubectl ["get", "namespace", namespace, "-o", "name"]
  case namespaceRead of
    Left failure -> pure (Unobservable failure)
    Right (0, _, _) -> do
      pods <- kubectl ["get", "pods", "--namespace", namespace, "-o", "json"]
      pure $ case pods of
        Right (0, out, _) -> either Unobservable (uncurry PodsRead) (podReadiness (BS8.pack out))
        Right (_, _, err) -> Unobservable (take 160 err)
        Left failure -> Unobservable failure
    Right (_, _, err)
      | "NotFound" `isInfixOf` err -> pure NamespaceAbsent
      | otherwise -> pure (Unobservable (take 160 err))

-- | Read the same non-terminating namespace on both sides of the Pod list.
-- The settlement records the namespace and actual Ready Pod identities.
observeReadyComponentIdentity
  :: IO Bool -> FilePath -> FilePath -> PlatformComponent -> IO (Either String (Text, [(Text, Text)]))
observeReadyComponentIdentity current kubeconfig cache component = do
  before <- observeNamespace
  case before of
    Left failure -> pure (Left failure)
    Right uid -> do
      result <-
        timeout 60_000_000 (pollUntilReady deploymentRevisionObservationRetryPolicy (observePods uid))
      pure $ case result of
        Nothing -> Left "the application Pod settlement deadline expired"
        Just (Left failure) -> Left (Text.unpack failure)
        Just (Right pods) -> Right (uid, pods)
 where
  namespace = componentNamespace component
  kubectl = observeKubectl kubeconfig cache 40 20
  observeNamespace = namespaceIdentity <$> kubectl ["get", "namespace", namespace, "-o", "json"]
  observePods uid = do
    stable <- current
    if stable
      then do
        listed <- kubectl ["get", "pods", "--namespace", namespace, "-o", "json"]
        after <- observeNamespace
        pure $ case after of
          Left failure -> PollFailed (Text.pack failure)
          Right confirmed
            | confirmed /= uid -> PollFailed "the namespace identity changed during application read-back"
            | otherwise -> either (PollFailed . Text.pack) id (decode readReadyPlatformPods listed)
      else pure (PollFailed "the selected scope changed during application read-back")
  namespaceIdentity = decode (eitherDecodeStrict >=> parseEither namespaceMetadata)
  namespaceMetadata = withObject "Namespace" $ \object -> do
    ((name, uid), deleting) <- object .: "metadata" >>= resourceIdentity
    if name == Text.pack namespace && not deleting
      then pure uid
      else fail "the selected namespace identity did not match"
  decode readBody result = case result of
    Left failure -> Left failure
    Right (0, out, _) -> readBody (BS8.pack out)
    Right (_, _, err) -> Left (take 160 err)

resourceIdentity :: Value -> Parser ((Text, Text), Bool)
resourceIdentity = withObject "resource metadata" $ \metadata -> do
  name <- metadata .: "name"
  uid <- metadata .: "uid"
  deleting <- metadata .:? "deletionTimestamp" :: Parser (Maybe Text)
  if Text.null name || Text.null uid
    then fail "a resource lacks identity"
    else pure ((name, uid), deleting /= Nothing)

readReadyPlatformPods :: ByteString.ByteString -> Either String (PollOutcome [(Text, Text)])
readReadyPlatformPods bytes = eitherDecodeStrict bytes >>= parseEither podIdentities

podIdentities :: Value -> Parser (PollOutcome [(Text, Text)])
podIdentities = withObject "Pod list" $ \document -> do
  items <- document .: "items" :: Parser [Value]
  active <- concat <$> traverse (withObject "Pod" activePod) items
  let identities = map fst active
  if null identities
    || Set.size (Set.fromList (map fst identities)) /= length identities
    || Set.size (Set.fromList (map snd identities)) /= length identities
    then fail "the platform Pod list lacks unique active identities"
    else
      pure $
        if all snd active
          then PollReady (sort identities)
          else PollPending "application Pods are still becoming Ready or terminating"
 where
  activePod pod = do
    status <- pod .: "status"
    withObject "Pod status" (activeStatus pod) status
  activeStatus pod status = do
    phase <- status .: "phase" :: Parser Text
    case phase of
      "Succeeded" -> pure []
      "Failed" -> pure []
      "Pending" -> do
        (identity, _) <- pod .: "metadata" >>= resourceIdentity
        pure [(identity, False)]
      "Running" -> do
        conditions <- status .: "conditions" :: Parser [Value]
        ready <- or <$> traverse isReady conditions
        (identity, deleting) <- pod .: "metadata" >>= resourceIdentity
        pure [(identity, ready && not deleting)]
      _ -> fail "an application Pod's phase is unobservable"
  isReady = withObject "Pod condition" $ \condition -> do
    kind <- condition .: "type" :: Parser Text
    value <- condition .: "status" :: Parser Text
    pure (kind == "Ready" && value == "True")

renderComponentObservation :: ComponentObservation -> String
renderComponentObservation observation = case observation of
  NamespaceAbsent -> "not deployed (namespace absent)"
  PodsRead 0 _ -> "namespace present, no running Pods"
  PodsRead total [] -> show total ++ "/" ++ show total ++ " Pods ready"
  PodsRead total notReady ->
    show (total - length notReady)
      ++ "/"
      ++ show total
      ++ " Pods ready; not ready: "
      ++ unwords notReady
  Unobservable reason -> "unobservable: " ++ reason

-- | An observation read against whether the specification selects the component:
-- an unselected component that is absent is simply not wanted; one that is still
-- deployed is reported as such, because the specification and the cluster disagree.
renderSelectedObservation :: Bool -> ComponentObservation -> String
renderSelectedObservation selected observation
  | selected = renderComponentObservation observation
  | otherwise = case observation of
      NamespaceAbsent -> "not selected; not deployed"
      PodsRead 0 _ -> "not selected; namespace present, no running Pods"
      PodsRead _ _ -> "NOT SELECTED but deployed: " ++ renderComponentObservation observation
      Unobservable _ -> renderComponentObservation observation

-- | One line per catalog component, with whether the selection wants it.
renderServiceStatus :: [(PlatformComponent, Bool, ComponentObservation)] -> String
renderServiceStatus observed =
  unlines
    ( "Platform components of the selected deployment:"
        : [ "  "
              ++ componentName component
              ++ " ("
              ++ componentNamespace component
              ++ "): "
              ++ renderSelectedObservation selected observation
          | (component, selected, observation) <- observed
          ]
    )

observeKubectl
  :: FilePath -> FilePath -> Int -> Int -> [String] -> IO (Either String (Int, String, String))
observeKubectl kubeconfig cache seconds requestSeconds arguments =
  runWithEnvironment
    [("PATH", "/usr/bin:/bin")]
    seconds
    "/usr/bin/kubectl"
    ( [ "--kubeconfig"
      , kubeconfig
      , "--cache-dir"
      , cache
      , "--request-timeout=" ++ show requestSeconds ++ "s"
      ]
        ++ arguments
    )
    ByteString.empty

-- | The last @tailLines@ lines of every container of every Pod in a component's
-- namespace, each line prefixed with its Pod and container. An absent namespace
-- and an unreadable cluster are errors, never empty output.
observeComponentLogs
  :: FilePath -> FilePath -> PlatformComponent -> Int -> IO (Either String String)
observeComponentLogs kubeconfig cache component tailLines = do
  let kubectl = observeKubectl kubeconfig cache 60 30
      namespace = componentNamespace component
  namespaceRead <- kubectl ["get", "namespace", namespace, "-o", "name"]
  case namespaceRead of
    Left failure -> pure (Left ("cannot read the cluster: " ++ failure))
    Right (0, _, _) -> do
      pods <- kubectl ["get", "pods", "--namespace", namespace, "-o", "name"]
      case pods of
        Right (0, out, _) | null (lines out) -> pure (Right ("No Pods in namespace " ++ namespace ++ ".\n"))
        Right (0, out, _) -> do
          logs <- mapM (podLogs kubectl namespace) (lines out)
          pure (Right (concat logs))
        Right (_, _, err) -> pure (Left ("cannot list Pods: " ++ take 200 err))
        Left failure -> pure (Left ("cannot list Pods: " ++ failure))
    Right (_, _, err)
      | "NotFound" `isInfixOf` err ->
          pure
            ( Left
                ( "component "
                    ++ componentName component
                    ++ " is not deployed (namespace "
                    ++ namespace
                    ++ " is absent)"
                )
            )
      | otherwise -> pure (Left ("cannot read the cluster: " ++ take 200 err))
 where
  podLogs kubectl namespace pod = do
    result <-
      kubectl
        [ "logs"
        , "--namespace"
        , namespace
        , pod
        , "--all-containers=true"
        , "--prefix=true"
        , "--tail=" ++ show tailLines
        ]
    pure $ case result of
      Right (0, out, _) -> out
      Right (_, _, err) -> pod ++ ": logs unavailable: " ++ take 160 err ++ "\n"
      Left failure -> pod ++ ": logs unavailable: " ++ failure ++ "\n"
