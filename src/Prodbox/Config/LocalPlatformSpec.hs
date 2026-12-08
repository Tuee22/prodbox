{-# LANGUAGE OverloadedStrings #-}

-- | Decode the local application's desired state from one bounded selected
-- source. The same canonical projection is sent to the Lifecycle Authority.
module Prodbox.Config.LocalPlatformSpec
  ( LocalPlatformSpec
  , LocalPlatformSpecError (..)
  , readLocalPlatformSpec
  , decodeLocalPlatformSpec
  , localPlatformBootstrap
  , localPlatformComponents
  , localPlatformReplicaCount
  , localPlatformCanonical
  , localPlatformAuthored
  , localPlatformSourceDigest
  , withLocalPlatformComponents
  ) where

import Data.Bifunctor (first)
import Data.ByteString (ByteString)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as Text
import Dhall qualified
import Dhall.Core qualified as Core
import Numeric.Natural (Natural)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Capacity.LegacyDhall (decodeDhallProjectedRecordFieldFromSource)
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , BootstrapProjectionError
  , bootstrapKindPlan
  , decodeOptionalBootstrapSource
  , renderBootstrapProjection
  )
import Prodbox.Config.KindPlan (kindPlanRegistryMapping)
import Prodbox.Config.SelectedDhall (SelectedDhallError, readSelectedDhall)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent (PlatformApi, PlatformWebsocket)
  , allPlatformComponents
  , componentName
  )
import Prodbox.Control.PlatformSelection
  ( SelectionError
  , decodePlatformSelectionSource
  , selectedComponents
  , validateComponentSelection
  )
import Prodbox.Substrate
  ( ScalingPolicyBySubstrate
  , Substrate (SubstrateHomeLocal)
  , replicasForSubstrate
  , validateScalingPolicyBySubstrate
  )

data LocalRuntimeScaling = LocalRuntimeScaling
  { apiPolicy :: !ScalingPolicyBySubstrate
  , websocketPolicy :: !ScalingPolicyBySubstrate
  }
  deriving (Eq)

data LocalPlatformSpec = LocalPlatformSpec
  { localPlatformBootstrap :: !BootstrapProjection
  , localPlatformComponents :: ![PlatformComponent]
  , localPlatformScaling :: !(Maybe LocalRuntimeScaling)
  , localPlatformCanonical :: !ByteString
  , localPlatformAuthored :: !Text
  , localPlatformSourceDigest :: !ByteString
  }
  deriving (Eq)

instance Show LocalPlatformSpec where
  show spec =
    "LocalPlatformSpec "
      ++ show (localPlatformComponents spec)
      ++ " "
      ++ show (localPlatformSourceDigest spec)

data LocalPlatformSpecError
  = LocalPlatformSourceUnavailable !SelectedDhallError
  | LocalPlatformBootstrapUnavailable !BootstrapProjectionError
  | LocalPlatformBootstrapMissing
  | LocalPlatformRegistryReservationMissing
  | LocalPlatformSelectionInvalid !SelectionError
  | LocalPlatformScalingInvalid !String
  deriving (Eq, Show)

readLocalPlatformSpec :: FilePath -> IO (Either LocalPlatformSpecError LocalPlatformSpec)
readLocalPlatformSpec path = do
  selected <- readSelectedDhall path
  case selected of
    Left failure -> pure (Left (LocalPlatformSourceUnavailable failure))
    Right source -> decodeLocalPlatformSpec path source

decodeLocalPlatformSpec :: FilePath -> Text -> IO (Either LocalPlatformSpecError LocalPlatformSpec)
decodeLocalPlatformSpec path source = do
  bootstrap <- decodeOptionalBootstrapSource path source
  case bootstrap of
    Left failure -> pure (Left (LocalPlatformBootstrapUnavailable failure))
    Right Nothing -> pure (Left LocalPlatformBootstrapMissing)
    Right (Just projection) -> do
      selection <- decodePlatformSelectionSource path source
      scaling <- decodeRuntimeScaling path source
      pure $ do
        components <- first LocalPlatformSelectionInvalid (selectedComponents <$> selection)
        policies <- scaling
        buildLocalPlatformSpec projection components source policies

localPlatformReplicaCount :: LocalPlatformSpec -> PlatformComponent -> Natural
localPlatformReplicaCount spec component = case (component, localPlatformScaling spec) of
  (PlatformApi, Just scaling) -> replicasForSubstrate SubstrateHomeLocal (apiPolicy scaling)
  (PlatformWebsocket, Just scaling) -> replicasForSubstrate SubstrateHomeLocal (websocketPolicy scaling)
  _ -> 1

decodeRuntimeScaling
  :: FilePath -> Text -> IO (Either LocalPlatformSpecError (Maybe LocalRuntimeScaling))
decodeRuntimeScaling path source = do
  observed <-
    decodeDhallProjectedRecordFieldFromSource
      decoder
      ["api_scaling", "websocket_scaling"]
      "deployment"
      path
      source
  pure $ case observed of
    Left _ -> Left (LocalPlatformScalingInvalid "The deployment scaling policies could not be read.")
    Right (Just (names, _)) | "deployment" `notElem` names -> Right Nothing
    Right (Just (_, Just policies)) -> first LocalPlatformScalingInvalid $ do
      validateScalingPolicyBySubstrate "deployment.api_scaling" (apiPolicy policies)
      validateScalingPolicyBySubstrate "deployment.websocket_scaling" (websocketPolicy policies)
      pure (Just policies)
    _ ->
      Left
        ( LocalPlatformScalingInvalid
            "The deployment must declare valid api_scaling and websocket_scaling policies."
        )
 where
  decoder =
    Dhall.record
      ( LocalRuntimeScaling
          <$> Dhall.field "api_scaling" Dhall.auto
          <*> Dhall.field "websocket_scaling" Dhall.auto
      )

-- | Preserve the rest of the authored specification when changing selection.
-- The caller retains the prior specification as the publication precondition.
withLocalPlatformComponents
  :: LocalPlatformSpec -> [PlatformComponent] -> Either LocalPlatformSpecError LocalPlatformSpec
withLocalPlatformComponents prior components
  | components == localPlatformComponents prior = Right prior
  | otherwise =
      buildLocalPlatformSpec
        (localPlatformBootstrap prior)
        components
        ( "("
            <> localPlatformAuthored prior
            <> "\n) with platform.components = "
            <> componentList components
            <> "\n"
        )
        (localPlatformScaling prior)

buildLocalPlatformSpec
  :: BootstrapProjection
  -> [PlatformComponent]
  -> Text
  -> Maybe LocalRuntimeScaling
  -> Either LocalPlatformSpecError LocalPlatformSpec
buildLocalPlatformSpec bootstrap components authored scaling = do
  case kindPlanRegistryMapping (bootstrapKindPlan bootstrap) of
    Nothing -> Left LocalPlatformRegistryReservationMissing
    Just _ -> Right ()
  first LocalPlatformSelectionInvalid (validateComponentSelection components)
  bootstrapText <-
    maybe (Left LocalPlatformBootstrapMissing) Right (renderBootstrapProjection bootstrap)
  let ordered = filter (`elem` components) allPlatformComponents
      encodedNames = componentList ordered
      payload =
        Text.stripEnd bootstrapText
          <> " // { platform = { components = "
          <> encodedNames
          <> " }"
          <> renderScaling scaling
          <> " }\n"
  pure
    ( LocalPlatformSpec
        bootstrap
        ordered
        scaling
        (Text.encodeUtf8 payload)
        authored
        (hexSha256 (Text.encodeUtf8 authored))
    )

componentList :: [PlatformComponent] -> Text
componentList components = Core.pretty (Core.denote (Dhall.embed Dhall.inject (map (Text.pack . componentName) components)))

renderScaling :: Maybe LocalRuntimeScaling -> Text
renderScaling Nothing = ""
renderScaling (Just scaling) =
  ", deployment = { api_scaling = "
    <> render (apiPolicy scaling)
    <> ", websocket_scaling = "
    <> render (websocketPolicy scaling)
    <> " }"
 where
  render = Core.pretty . Core.denote . Dhall.embed Dhall.inject
