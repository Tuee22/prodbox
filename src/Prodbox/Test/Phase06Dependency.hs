{-# LANGUAGE OverloadedStrings #-}

-- | Take away the websocket service's Redis dependency and give it back, and
-- check that Redis's isolation policy admits only its declared caller.
module Prodbox.Test.Phase06Dependency
  ( DependencyOutage (..)
  , redisOutage
  , observeRedisPolicy
  , policyVerdict
  , observeApplicationIsolation
  , isolationVerdict
  , observeQuotaBurst
  , observeFittedQuota
  , quotaBurstVerdict
  ) where

import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.Char (isDigit)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent
      ( PlatformApi
      , PlatformCertManager
      , PlatformEnvoyGateway
      , PlatformGateway
      , PlatformKeycloak
      , PlatformMetalLb
      , PlatformMinio
      , PlatformPulsar
      , PlatformRedis
      , PlatformRegistry
      , PlatformVscode
      , PlatformWebsocket
      )
  , componentNamespace
  )

type Kubectl = [String] -> ByteString -> IO (Either String (Int, String, String))

data DependencyOutage = DependencyOutage
  { loseDependency :: IO (Either String ())
  , restoreDependency :: IO (Either String ())
  }

redisOutage :: Kubectl -> DependencyOutage
redisOutage kubectl =
  DependencyOutage
    { loseDependency = scale "0"
    , restoreDependency = scale "1"
    }
 where
  scale replicas = runExceptT $ do
    run ["scale", "deployment/redis", "--replicas=" ++ replicas]
    run ["rollout", "status", "deployment/redis", "--timeout=20s"]
  run arguments = ExceptT $ do
    result <- kubectl (["--namespace", componentNamespace PlatformRedis] ++ arguments) ByteString.empty
    pure $ case result of
      Right (0, _, _) -> Right ()
      _ -> Left "the Redis replica change was not applied"

-- | The same address and probe from the admitted pod and from another one.
observeRedisPolicy :: Kubectl -> IO (Either String ())
observeRedisPolicy kubectl = runExceptT $ do
  found <-
    ExceptT $
      kubectl
        [ "--namespace"
        , componentNamespace PlatformRedis
        , "get"
        , "service"
        , "redis"
        , "-o"
        , "jsonpath={.spec.clusterIP}"
        ]
        ByteString.empty
  address <- case found of
    (0, output, _)
      | not (null output) && all (\c -> isDigit c || c == '.') output -> pure output
    _ -> throwE "the Redis Service address was unavailable"
  admitted <- probe address "6379" PlatformWebsocket "deployment/websocket" "websocket"
  -- The outsider's probe must be able to report an open port at all.
  control <- probe "127.0.0.1" "8080" PlatformKeycloak "deployment/keycloak" "keycloak"
  refused <- probe address "6379" PlatformKeycloak "deployment/keycloak" "keycloak"
  ExceptT (pure (policyVerdict admitted control refused))
 where
  probe address port component workload container = ExceptT $ do
    result <-
      kubectl
        [ "--namespace"
        , componentNamespace component
        , "exec"
        , workload
        , "--container"
        , container
        , "--"
        , "/bin/bash"
        , "-c"
        , "if timeout 5 bash -c 'exec 3<>/dev/tcp/"
            ++ address
            ++ "/"
            ++ port
            ++ "'; then echo open; else echo closed; fi"
        ]
        ByteString.empty
    pure $ case result of
      Right (0, output, _) -> Right (words output)
      _ -> Left "the Redis connection probe did not run"

policyVerdict :: [String] -> [String] -> [String] -> Either String ()
policyVerdict admitted control refused
  | admitted /= ["open"] = Left "the admitted caller could not reach Redis"
  | control /= ["open"] = Left "the outsider's probe could not report an open port"
  | refused /= ["closed"] = Left "an undeclared caller reached Redis"
  | otherwise = Right ()

-- | Every application namespace carries a network policy, and the registry Pod,
-- which needs no outbound connection, cannot open one.
observeApplicationIsolation :: Kubectl -> IO (Either String ())
observeApplicationIsolation kubectl = runExceptT $ do
  covered <- mapM policies coveredComponents
  address <-
    ExceptT $
      kubectl
        [ "--namespace"
        , componentNamespace PlatformRedis
        , "get"
        , "service"
        , "redis"
        , "-o"
        , "jsonpath={.spec.clusterIP}"
        ]
        ByteString.empty
  clusterAddress <- case address of
    (0, output, _)
      | not (null output) && all (\c -> isDigit c || c == '.') output -> pure output
    _ -> throwE "the Redis Service address was unavailable"
  control <- probe "127.0.0.1" "5000"
  outbound <- probe clusterAddress "6379"
  ExceptT (pure (isolationVerdict covered control outbound))
 where
  coveredComponents =
    [ PlatformRegistry
    , PlatformMinio
    , PlatformRedis
    , PlatformPulsar
    , PlatformGateway
    , PlatformKeycloak
    , PlatformVscode
    , PlatformApi
    , PlatformWebsocket
    , PlatformCertManager
    , PlatformMetalLb
    , PlatformEnvoyGateway
    ]
  policies component = ExceptT $ do
    result <-
      kubectl
        ["--namespace", componentNamespace component, "get", "networkpolicy", "-o", "name"]
        ByteString.empty
    pure $ case result of
      Right (0, output, _) -> Right (componentNamespace component, length (words output))
      _ -> Left "a network policy list was unavailable"
  probe address port = ExceptT $ do
    result <-
      kubectl
        [ "--namespace"
        , componentNamespace PlatformRegistry
        , "exec"
        , "deployment/registry"
        , "--"
        , "/bin/sh"
        , "-c"
        , "if nc -w 5 "
            ++ address
            ++ " "
            ++ port
            ++ " </dev/null; then echo open; else echo closed; fi"
        ]
        ByteString.empty
    pure $ case result of
      Right (0, output, _) -> Right (words output)
      _ -> Left "the registry connection probe did not run"

isolationVerdict :: [(String, Int)] -> [String] -> [String] -> Either String ()
isolationVerdict covered control outbound
  | not (null uncovered) = Left ("no network policy in: " ++ unwords uncovered)
  | control /= ["open"] = Left "the registry probe could not report an open port"
  | outbound /= ["closed"] = Left "the registry Pod opened an outbound connection"
  | otherwise = Right ()
 where
  uncovered = [namespace | (namespace, count) <- covered, count == 0]

-- | More simultaneous transient workers than the namespace quota allows: the
-- surplus is refused at admission, the quota holds, and the workers are removed
-- afterwards. The workers name a private image that is never pulled, because the
-- quota counts a Pod from its admission.
observeQuotaBurst :: Kubectl -> Int -> IO (Either String ())
observeQuotaBurst kubectl quota = do
  created <- kubectl (namespaced ["create", "-f", "-"]) manifests
  settled <- kubectl (namespaced ["get", "pods", "-l", label, "-o", "name"]) ByteString.empty
  removed <-
    kubectl
      (namespaced ["delete", "pods", "-l", label, "--wait=true", "--timeout=60s"])
      ByteString.empty
  let remaining = case removed of
        Right (0, _, _) -> Right ()
        _ -> Left "the transient workers were not removed"
  pure $ case (created, settled) of
    (Right (_, out, err), Right (0, listed, _)) ->
      remaining
        >> quotaBurstVerdict
          quota
          workers
          (length (lines listed))
          (countOccurrences "exceeded quota" (out ++ err))
    _ -> Left "the transient worker burst did not run"
 where
  workers = quota + 4
  label = "prodbox.io/burst=quota"
  namespaced arguments = ["--namespace", componentNamespace PlatformRedis] ++ arguments
  manifests =
    ByteString.pack . map (fromIntegral . fromEnum) . unlines $
      concat
        [ [ "apiVersion: v1"
          , "kind: Pod"
          , "metadata: {name: burst-" ++ show n ++ ", labels: {prodbox.io/burst: quota}}"
          , "spec: {restartPolicy: Never, containers: [{name: w, image: 'registry.invalid/never-pulled:1', resources: {requests: {cpu: 10m, memory: 8Mi}, limits: {memory: 16Mi}}}]}"
          , "---"
          ]
        | n <- [1 .. workers]
        ]

countOccurrences :: String -> String -> Int
countOccurrences needle = go 0
 where
  go acc text = case text of
    [] -> acc
    _ : rest
      | take (length needle) text == needle -> go (acc + 1) rest
      | otherwise -> go acc rest

-- | The refused workers plus the admitted ones account for every request, at least
-- one is refused, and the admitted ones never exceed the quota.
quotaBurstVerdict :: Int -> Int -> Int -> Int -> Either String ()
quotaBurstVerdict quota requested admitted refused
  | refused < 1 = Left "no transient worker was refused at the quota"
  | admitted > quota = Left "more transient workers were admitted than the quota allows"
  | admitted + refused /= requested =
      Left "a transient worker was neither admitted nor refused for quota"
  | otherwise = Right ()

-- | The hard limits the Redis namespace's quota carries and the CPU and memory
-- the nodes can allocate, read independently of the reconcile that fitted them.
observeFittedQuota :: Kubectl -> IO (Either String String)
observeFittedQuota kubectl = do
  hard <-
    kubectl
      [ "--namespace"
      , componentNamespace PlatformRedis
      , "get"
      , "resourcequota"
      , "platform-quota"
      , "-o"
      , "jsonpath={.spec.hard}"
      ]
      ByteString.empty
  nodes <-
    kubectl
      [ "get"
      , "nodes"
      , "-o"
      , "jsonpath={range .items[*]}{.status.allocatable.cpu} {.status.allocatable.memory};{end}"
      ]
      ByteString.empty
  pure $ case (hard, nodes) of
    (Right (0, limits, _), Right (0, allocatable, _)) -> Right ("quota " ++ limits ++ " nodes " ++ allocatable)
    _ -> Left "the quota or node allocatable read failed"
