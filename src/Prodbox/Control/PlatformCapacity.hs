{-# LANGUAGE OverloadedStrings #-}

-- | Admission for fixed kind workload counts against namespace quotas and the
-- selected node's observed allocatable capacity.
module Prodbox.Control.PlatformCapacity
  ( admitLocalRuntimeReplicas
  ) where

import Control.Monad (unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT, except, runExceptT, throwE)
import Data.Aeson (Object, Value, eitherDecodeStrict, withObject, (.!=), (.:), (.:?))
import Data.Aeson.Key (fromText)
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.List (find, partition)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Read qualified as TextRead
import Numeric.Natural (Natural)
import Prodbox.Capacity.Config qualified as Capacity
import Prodbox.Config.BootstrapProjection (bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent
  , PlatformNamespaceQuota (..)
  , componentName
  , componentNamespace
  , platformNamespaceQuota
  )
import Prodbox.Control.PlatformReconcile
  ( ReconcileContext (ctxBootstrap)
  , runPlatformKubectl
  )

data ObservedPod = ObservedPod
  { podComponent :: !(Text, Maybe Text, Maybe Text)
  , podResources :: !Capacity.ResourceEnvelope
  }

data Allocation = Allocation
  { allocatedPods :: !Natural
  , allocatedRequests :: !Capacity.ResourceVector
  , allocatedLimits :: !Capacity.ResourceVector
  }

admitLocalRuntimeReplicas
  :: ReconcileContext -> [(PlatformComponent, Natural)] -> IO (Either String ())
admitLocalRuntimeReplicas _ [] = pure (Right ())
admitLocalRuntimeReplicas context desired = runExceptT $ do
  bootstrap <-
    maybe
      (throwE "Fixed local workloads require the selected kind node binding.")
      pure
      (ctxBootstrap context)
  let node = Text.pack (scopeKindName (bootstrapScope bootstrap) ++ "-control-plane")
  (podLimit, allocatable) <- readKube context ["get", "nodes"] (nodeCapacity node)
  observed <- readKube context ["get", "pods", "--all-namespaces"] (podAllocations node)
  let (currentApps, otherPods) = partition (\pod -> any (isComponent pod . fst) desired) observed
  planned <- traverse (applicationAllocation observed currentApps) desired
  let allocation = foldl' addAllocation (podAllocation otherPods) planned
  unless
    ( allocatedPods allocation <= podLimit
        && Capacity.resourceVectorFitsWithin (allocatedRequests allocation) allocatable
    )
    $ throwE
      ( "The local workload plan exceeds the observed kind node allocation. Requested "
          ++ show (allocatedRequests allocation)
          ++ ", allocatable "
          ++ show allocatable
          ++ "."
      )

applicationAllocation
  :: [ObservedPod] -> [ObservedPod] -> (PlatformComponent, Natural) -> ExceptT String IO Allocation
applicationAllocation observed applications (component, desired) = do
  let name = componentName component
      namespace = Text.pack (componentNamespace component)
      current = podAllocation (filter (`isComponent` component) applications)
      other =
        podAllocation
          (filter (\pod -> podNamespace pod == namespace && not (isComponent pod component)) observed)
  profile <-
    maybe (throwE ("Missing workload capacity profile for " ++ name ++ ".")) pure $
      find
        ((== Text.pack name) . Capacity.profile_id)
        (Capacity.workload_profiles Capacity.defaultResourcePlan)
  let envelope = Capacity.resources profile
      rollout =
        Allocation
          { allocatedPods = max (allocatedPods current) desired + 1
          , allocatedRequests =
              Capacity.plusResourceVector
                ( maxResources
                    (allocatedRequests current)
                    (Capacity.resourceVectorScale desired (Capacity.request envelope))
                )
                (Capacity.request envelope)
          , allocatedLimits =
              Capacity.plusResourceVector
                ( maxResources
                    (allocatedLimits current)
                    (Capacity.resourceVectorScale desired (Capacity.limit envelope))
                )
                (Capacity.limit envelope)
          }
      namespaceTotal = addAllocation other rollout
      requests = allocatedRequests namespaceTotal
      limits = allocatedLimits namespaceTotal
      quota = platformNamespaceQuota
  unless
    ( desired >= 1
        && allocatedPods namespaceTotal <= quotaPods quota
        && Capacity.milli_cpu requests <= quotaCpuRequestsMilli quota
        && Capacity.memory_mib requests <= quotaMemoryRequestsMiB quota
        && Capacity.memory_mib limits <= quotaMemoryLimitsMiB quota
    )
    ( throwE
        ( "The fixed "
            ++ name
            ++ " replica count exceeds the selected platform namespace quota, including its rolling replacement."
        )
    )
  pure rollout

isComponent :: ObservedPod -> PlatformComponent -> Bool
isComponent observed component = podComponent observed == (namespace, Just name, Just name)
 where
  namespace = Text.pack (componentNamespace component)
  name = Text.pack (componentName component)

podNamespace :: ObservedPod -> Text
podNamespace pod = case podComponent pod of
  (namespace, _, _) -> namespace

podAllocation :: [ObservedPod] -> Allocation
podAllocation =
  foldl'
    (\allocation pod -> addAllocation allocation (single (podResources pod)))
    (Allocation 0 zeroResources zeroResources)
 where
  single envelope = Allocation 1 (Capacity.request envelope) (Capacity.limit envelope)

addAllocation :: Allocation -> Allocation -> Allocation
addAllocation left right =
  Allocation
    (allocatedPods left + allocatedPods right)
    (Capacity.plusResourceVector (allocatedRequests left) (allocatedRequests right))
    (Capacity.plusResourceVector (allocatedLimits left) (allocatedLimits right))

zeroResources :: Capacity.ResourceVector
zeroResources = Capacity.ResourceVector 0 0 0 0

maxResources :: Capacity.ResourceVector -> Capacity.ResourceVector -> Capacity.ResourceVector
maxResources left right =
  Capacity.ResourceVector
    (max (Capacity.milli_cpu left) (Capacity.milli_cpu right))
    (max (Capacity.memory_mib left) (Capacity.memory_mib right))
    (max (Capacity.ephemeral_storage_mib left) (Capacity.ephemeral_storage_mib right))
    0

readKube :: ReconcileContext -> [String] -> (Value -> Parser a) -> ExceptT String IO a
readKube context arguments decoder = do
  response <- liftIO (runPlatformKubectl context 30 (arguments ++ ["-o", "json"]) ByteString.empty)
  except $ case response of
    Right (0, stdout, _) -> eitherDecodeStrict (BS8.pack stdout) >>= parseEither decoder
    _ -> Left "The capacity of the selected kind node is unobservable."

nodeCapacity :: Text -> Value -> Parser (Natural, Capacity.ResourceVector)
nodeCapacity expected = withObject "local nodes" $ \listing -> do
  items <- listing .: "items" :: Parser [Value]
  case items of
    [node] -> withObject "selected kind node" decodeNode node
    _ -> fail "The selected kind allocation requires exactly one node."
 where
  decodeNode node = do
    metadata <- node .: "metadata"
    name <- metadata .: "name"
    status <- node .: "status"
    conditions <- status .: "conditions" :: Parser [Value]
    ready <- or <$> traverse (withObject "node condition" nodeReady) conditions
    unless (name == expected && ready) (fail "The selected kind node is absent or unavailable.")
    allocatable <- status .: "allocatable"
    pods <- allocatable .: "pods" >>= quantity [("", (1, 1))] div
    requests <- resources parseRequired div allocatable
    pure (pods, requests)
  nodeReady condition = do
    conditionType <- condition .: "type"
    status <- condition .: "status"
    pure (conditionType == ("Ready" :: Text) && status == ("True" :: Text))

podAllocations :: Text -> Value -> Parser [ObservedPod]
podAllocations expected = withObject "local Pods" $ \listing -> do
  pods <- listing .: "items" :: Parser [Value]
  concat <$> traverse (withObject "local Pod allocation" readPod) pods
 where
  readPod pod = do
    status <- pod .: "status"
    phase <- status .:? "phase" .!= ("Pending" :: Text)
    if phase `elem` ["Succeeded", "Failed"]
      then pure []
      else do
        metadata <- pod .: "metadata"
        namespace <- metadata .: "namespace"
        labels <- metadata .:? "labels" .!= mempty
        app <- labels .:? "app.kubernetes.io/name"
        release <- labels .:? "app.kubernetes.io/instance"
        spec <- pod .: "spec"
        assigned <- spec .:? "nodeName" .!= expected
        unless (assigned == expected || Text.null assigned) (fail "A Pod is bound to an unexpected node.")
        envelope <- podEnvelope spec
        pure [ObservedPod (namespace, app, release) envelope]

podEnvelope :: Object -> Parser Capacity.ResourceEnvelope
podEnvelope spec = do
  ordinary <- spec .: "containers" :: Parser [Value]
  initContainers <- spec .:? "initContainers" .!= ([] :: [Value])
  podLevel <- spec .:? "resources" :: Parser (Maybe Object)
  unless
    (podLevel == Nothing)
    (fail "Pod-level resource overrides are outside the selected local capacity model.")
  (regularRequests, regularLimits) <-
    sumEnvelopes <$> traverse (withObject "container envelope" containerEnvelope) ordinary
  initialized <- traverse (withObject "init container envelope" initEnvelope) initContainers
  overhead <- spec .:? "overhead" .!= mempty >>= resources parseOptional roundUp
  let (residentRequests, residentLimits, peakRequests, peakLimits) =
        foldl' initPeak (zeroResources, zeroResources, zeroResources, zeroResources) initialized
      withPeak regular resident peak =
        Capacity.plusResourceVector
          overhead
          (maxResources (Capacity.plusResourceVector regular resident) peak)
  pure
    ( Capacity.ResourceEnvelope
        (withPeak regularRequests residentRequests peakRequests)
        (withPeak regularLimits residentLimits peakLimits)
    )
 where
  initEnvelope container = do
    policy <- container .:? "restartPolicy"
    envelope <- containerEnvelope container
    pure (policy == Just ("Always" :: Text), envelope)
  initPeak (residentRequests, residentLimits, peakRequests, peakLimits) (resident, envelope) =
    let nextRequests = Capacity.plusResourceVector residentRequests (Capacity.request envelope)
        nextLimits = Capacity.plusResourceVector residentLimits (Capacity.limit envelope)
     in ( if resident then nextRequests else residentRequests
        , if resident then nextLimits else residentLimits
        , maxResources nextRequests peakRequests
        , maxResources nextLimits peakLimits
        )
  sumEnvelopes = foldl' sumEnvelope (zeroResources, zeroResources)
  sumEnvelope (requests, limits) envelope =
    ( Capacity.plusResourceVector requests (Capacity.request envelope)
    , Capacity.plusResourceVector limits (Capacity.limit envelope)
    )

containerEnvelope :: Object -> Parser Capacity.ResourceEnvelope
containerEnvelope container = do
  envelope <- container .:? "resources" .!= mempty
  requests <- envelope .:? "requests" .!= mempty >>= resources parseOptional roundUp
  limits <- envelope .:? "limits" .!= mempty >>= resources parseOptional roundUp
  pure (Capacity.ResourceEnvelope requests limits)

type Rounding = Natural -> Natural -> Natural

roundUp :: Rounding
roundUp numerator denominator = (numerator + denominator - 1) `div` denominator

resources :: (Text -> Object -> Parser Text) -> Rounding -> Object -> Parser Capacity.ResourceVector
resources field rounding values = do
  cpu <- field "cpu" values >>= quantity cpuUnits rounding
  memory <- field "memory" values >>= quantity mibUnits rounding
  ephemeral <- field "ephemeral-storage" values >>= quantity mibUnits rounding
  pure (Capacity.ResourceVector cpu memory ephemeral 0)

parseRequired :: Text -> Object -> Parser Text
parseRequired name values = values .: fromText name

parseOptional :: Text -> Object -> Parser Text
parseOptional name values = values .:? fromText name .!= "0"

quantity :: [(Text, (Natural, Natural))] -> Rounding -> Text -> Parser Natural
quantity units rounding source = case TextRead.decimal source of
  Right (number, suffix)
    | Text.length source <= 32
    , Just (numerator, denominator) <- lookup suffix units ->
        pure (rounding (number * numerator) denominator)
  _ -> fail "A Kubernetes allocation quantity is unsupported or unobservable."

cpuUnits :: [(Text, (Natural, Natural))]
cpuUnits = [("", (1000, 1)), ("m", (1, 1)), ("u", (1, 1000)), ("n", (1, 1000000))]

mibUnits :: [(Text, (Natural, Natural))]
mibUnits =
  [ (suffix, (factor, 1048576))
  | (suffix, factor) <-
      [ ("", 1)
      , ("Ki", 1024)
      , ("Mi", 1048576)
      , ("Gi", 1073741824)
      , ("Ti", 1099511627776)
      , ("k", 1000)
      , ("M", 1000000)
      , ("G", 1000000000)
      , ("T", 1000000000000)
      ]
  ]
