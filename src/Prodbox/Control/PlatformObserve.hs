{-# LANGUAGE OverloadedStrings #-}

-- | Read-only observation of the platform components of a selected deployment
-- (phase 6 task P06-T05). Each component is reported as one of three states that
-- are never conflated: its namespace is absent (not deployed), its Pods were read
-- (with how many are ready), or the cluster could not be read at all. The
-- observation reads only the selected deployment's own cluster credential.
module Prodbox.Control.PlatformObserve
  ( ComponentObservation (..)
  , observeComponent
  , podReadiness
  , renderComponentObservation
  , renderSelectedObservation
  , renderServiceStatus
  , observeComponentLogs
  ) where

import Data.Aeson (Value (..), eitherDecodeStrict)
import Data.Aeson.Key qualified as Key
import Data.Aeson.KeyMap qualified as KeyMap
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.Foldable (toList)
import Data.List (isInfixOf)
import Data.Text qualified as Text
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent
  , componentName
  , componentNamespace
  )
import Prodbox.Control.ServiceSupport (runWithEnvironment)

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

observeComponent :: FilePath -> PlatformComponent -> IO ComponentObservation
observeComponent kubeconfig component = do
  let kubectl arguments =
        runWithEnvironment
          [("PATH", "/usr/bin:/bin")]
          40
          "/usr/bin/kubectl"
          (["--kubeconfig", kubeconfig, "--request-timeout=20s"] ++ arguments)
          ByteString.empty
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

-- | The last @tailLines@ lines of every container of every Pod in a component's
-- namespace, each line prefixed with its Pod and container. An absent namespace
-- and an unreadable cluster are errors, never empty output.
observeComponentLogs :: FilePath -> PlatformComponent -> Int -> IO (Either String String)
observeComponentLogs kubeconfig component tailLines = do
  let kubectl arguments =
        runWithEnvironment
          [("PATH", "/usr/bin:/bin")]
          60
          "/usr/bin/kubectl"
          (["--kubeconfig", kubeconfig, "--request-timeout=30s"] ++ arguments)
          ByteString.empty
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
