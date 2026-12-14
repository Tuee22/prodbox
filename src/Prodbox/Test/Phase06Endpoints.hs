{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | Call the registry on its published port and the edge on the address MetalLB
-- assigned to it.
module Prodbox.Test.Phase06Endpoints
  ( observeRegistryEndpoint
  , registryCatalogHolds
  , observeRegistryLoad
  , loadVerdict
  , observeLoadBalancerEndpoint
  , loadBalancerAddress
  ) where

import Control.Concurrent.Async (mapConcurrently)
import Control.Exception (SomeException, try)
import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:))
import Data.Aeson.Types (parseEither)
import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Data.Char (isDigit)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformEnvoyGateway)
  , componentNamespace
  )
import Prodbox.Http.Client (defaultHttpConfig, httpRequestRawBounded)

type Kubectl = [String] -> ByteString -> IO (Either String (Int, String, String))

observeRegistryEndpoint :: Int -> IO (Either String ())
observeRegistryEndpoint port = do
  listed <- get "/v2/_catalog"
  missing <- get "/v2/prodbox/absent/manifests/absent"
  pure $ case (listed, missing) of
    (Right (200, body), Right (404, _)) -> registryCatalogHolds body
    _ -> Left "the published registry endpoint answered unexpectedly"
 where
  get path =
    httpRequestRawBounded
      defaultHttpConfig
      262144
      "GET"
      []
      ("http://127.0.0.1:" ++ show port ++ path)
      Nothing

registryCatalogHolds :: ByteString -> Either String ()
registryCatalogHolds bytes = do
  document <- eitherDecodeStrict' bytes :: Either String Value
  repositories <- parseEither (withObject "registry catalog" (.: "repositories")) document
  if null (repositories :: [String])
    then Left "the registry catalog is empty"
    else Right ()

observeLoadBalancerEndpoint :: Kubectl -> IO (Either String ())
observeLoadBalancerEndpoint kubectl = do
  assigned <-
    kubectl
      [ "--namespace"
      , componentNamespace PlatformEnvoyGateway
      , "get"
      , "service"
      , "--selector"
      , "gateway.envoyproxy.io/owning-gateway-name=edge"
      , "-o"
      , "jsonpath={.items[*].status.loadBalancer.ingress[*].ip}"
      ]
      ByteString.empty
  case assigned of
    Right (0, output, _) | Right address <- loadBalancerAddress output -> do
      answered <-
        httpRequestRawBounded defaultHttpConfig 65536 "GET" [] ("http://" ++ address ++ "/") Nothing
      pure $ case answered of
        Right _ -> Right ()
        Left _ -> Left "the assigned load-balancer address did not answer"
    _ -> pure (Left "the edge Service has no single assigned load-balancer address")

-- | Exactly one dotted IPv4 address.
loadBalancerAddress :: String -> Either String String
loadBalancerAddress output = case words output of
  [address]
    | all (\c -> isDigit c || c == '.') address
    , length (filter (== '.') address) == 3 ->
        Right address
  _ -> Left "expected exactly one assigned address"

-- | Many simultaneous catalog reads of the published registry, then one more: the
-- registry must answer every request and still hold its catalog afterwards.
observeRegistryLoad :: Int -> Int -> IO (Either String ())
observeRegistryLoad port clients = do
  statuses <-
    mapConcurrently
      ( \_ -> do
          answered <- try (get "/v2/_catalog")
          pure $ case answered of
            Right (Right (status, _)) -> Just status
            Right (Left _) -> Nothing
            Left (_ :: SomeException) -> Nothing
      )
      [1 .. clients]
  after <- get "/v2/_catalog"
  pure $ case after of
    Right (200, body) -> loadVerdict clients statuses >> registryCatalogHolds body
    _ -> Left "the registry did not answer after the load"
 where
  get path =
    httpRequestRawBounded
      defaultHttpConfig
      262144
      "GET"
      []
      ("http://127.0.0.1:" ++ show port ++ path)
      Nothing

-- | Every one of the simultaneous requests was answered with 200.
loadVerdict :: Int -> [Maybe Int] -> Either String ()
loadVerdict clients statuses
  | length statuses /= clients = Left "a load client did not report"
  | any (/= Just 200) statuses = Left "the registry refused or dropped a simultaneous request"
  | otherwise = Right ()
