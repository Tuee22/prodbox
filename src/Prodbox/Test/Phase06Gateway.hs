{-# LANGUAGE OverloadedStrings #-}

-- | Read the running Gateway daemon's own state over a loopback port-forward: the selected node must own an active claim as the single member, and
-- an unregistered path must be refused.
module Prodbox.Test.Phase06Gateway
  ( observeGatewayClaim
  , gatewayClaimHolds
  ) where

import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:))
import Data.Aeson.Types (parseEither)
import Data.ByteString (ByteString)
import Prodbox.Control.PlatformCatalog (PlatformComponent (PlatformGateway), componentNamespace)
import Prodbox.Http.Client (defaultHttpConfig, httpRequestRawBounded)
import Prodbox.Test.Phase06PortForward (withApplicationPortForward)

observeGatewayClaim :: FilePath -> FilePath -> IO (Either String ())
observeGatewayClaim kubeconfig cache =
  withApplicationPortForward
    kubeconfig
    cache
    (componentNamespace PlatformGateway)
    "pod/gateway-node-a-0"
    [8443]
    observeForwarded
 where
  observeForwarded [port] = do
    state <- get port "/v1/state"
    unknown <- get port "/v1/unregistered"
    pure $ case (state, unknown) of
      (Right (200, body), Right (404, _)) -> gatewayClaimHolds body
      _ ->
        Left
          ( "the Gateway endpoint answered unexpectedly: state "
              ++ describe state
              ++ ", unregistered "
              ++ describe unknown
          )
  observeForwarded _ = pure (Left "the selected Gateway port mapping was unavailable")
  get port path =
    httpRequestRawBounded
      defaultHttpConfig
      262144
      "GET"
      []
      ("http://127.0.0.1:" ++ show (port :: Int) ++ path)
      Nothing
  describe = either (const "unobservable") (show . fst)

-- | The pure claim assertion over the daemon's state document.
gatewayClaimHolds :: ByteString -> Either String ()
gatewayClaimHolds bytes = do
  document <- eitherDecodeStrict' bytes :: Either String Value
  (node, owner, active, members) <-
    parseEither
      ( withObject "gateway state" $ \value ->
          (,,,)
            <$> value .: "node_id"
            <*> value .: "gateway_owner"
            <*> value .: "has_active_claim"
            <*> value .: "semantic_member_count"
      )
      document
  if node == ("node-a" :: String)
    && owner == Just ("node-a" :: String)
    && active
    && members == (1 :: Int)
    then Right ()
    else Left "the Gateway does not hold the single active claim"
