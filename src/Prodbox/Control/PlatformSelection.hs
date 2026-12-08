{-# LANGUAGE OverloadedStrings #-}

-- | Which platform components the selected specification wants (phase 6 task
-- P06-T05). The selection is the optional top-level @platform@ field of the
-- selected Dhall: @platform = { components = [ "registry", "redis" ] }@ lists
-- exactly the wanted components. An absent field means the whole catalog, so a
-- specification that never mentions components behaves as before; a present field
-- is validated against the catalog (known names, no duplicates) and for closure
-- (every selected component's dependencies are selected). A malformed field is an
-- error, never silently the default.
module Prodbox.Control.PlatformSelection
  ( PlatformSelection (..)
  , SelectionError (..)
  , renderSelectionError
  , selectionFromNames
  , validateComponentSelection
  , selectedComponents
  , readPlatformSelection
  , decodePlatformSelectionSource
  ) where

import Control.Exception (SomeException)
import Data.List (nub, (\\))
import Data.Text (Text)
import Data.Text qualified as Text
import Dhall qualified
import Prodbox.Capacity.LegacyDhall qualified as LegacyDhall
import Prodbox.Config.SelectedDhall (readSelectedDhall, validateSelectedDhallSource)
import Prodbox.Control.PlatformCatalog
  ( PlatformComponent
  , allPlatformComponents
  , componentDependencies
  , componentName
  , lookupComponent
  )

-- | Whether the specification chose components explicitly.
data PlatformSelection
  = SelectionDefault
  | SelectionExplicit ![PlatformComponent]
  deriving (Eq, Show)

data SelectionError
  = SelectionUnreadable !String
  | SelectionMalformed
  | SelectionUnknownName !String
  | SelectionDuplicate !String
  | SelectionMissingDependency !PlatformComponent ![PlatformComponent]
  deriving (Eq, Show)

renderSelectionError :: SelectionError -> String
renderSelectionError failure = case failure of
  SelectionUnreadable reason -> "the selected specification cannot be read: " ++ reason
  SelectionMalformed -> "the `platform` field is present but is not { components : List Text }"
  SelectionUnknownName name ->
    "unknown platform component "
      ++ show name
      ++ "; the catalog has: "
      ++ unwords (map componentName allPlatformComponents)
  SelectionDuplicate name -> "platform component " ++ show name ++ " is listed more than once"
  SelectionMissingDependency component missing ->
    "platform component "
      ++ componentName component
      ++ " needs "
      ++ unwords (map componentName missing)
      ++ ", which the selection does not include"

-- | Validate an explicit list of names.
selectionFromNames :: [String] -> Either SelectionError PlatformSelection
selectionFromNames names = do
  components <-
    traverse (\name -> maybe (Left (SelectionUnknownName name)) Right (lookupComponent name)) names
  validateComponentSelection components
  pure (SelectionExplicit components)

validateComponentSelection :: [PlatformComponent] -> Either SelectionError ()
validateComponentSelection components = do
  case [component | component <- nub components, length (filter (== component) components) > 1] of
    (duplicate : _) -> Left (SelectionDuplicate (componentName duplicate))
    [] -> pure ()
  case [ (component, missing)
       | component <- components
       , let missing = componentDependencies component \\ components
       , not (null missing)
       ] of
    ((component, missing) : _) -> Left (SelectionMissingDependency component missing)
    [] -> pure ()

-- | The components a selection wants.
selectedComponents :: PlatformSelection -> [PlatformComponent]
selectedComponents selection = case selection of
  SelectionDefault -> allPlatformComponents
  SelectionExplicit components -> components

-- | Read the optional @platform@ field of the selected Dhall.
readPlatformSelection :: FilePath -> IO (Either SelectionError PlatformSelection)
readPlatformSelection path = do
  source <- readSelectedDhall path
  case source of
    Left failure -> pure (Left (SelectionUnreadable (show failure)))
    Right text -> decodePlatformSelectionSource path text

-- | Decode the selection against the same snapshot as the surrounding
-- bootstrap and desired-state checks.
decodePlatformSelectionSource :: FilePath -> Text -> IO (Either SelectionError PlatformSelection)
decodePlatformSelectionSource path source = case validateSelectedDhallSource source of
  Left failure -> pure (Left (SelectionUnreadable (show failure)))
  Right () -> do
    decoded <- LegacyDhall.decodeDhallRecordFieldFromSource platformDecoder "platform" path source
    pure (interpret decoded)
 where
  interpret
    :: Either SomeException (Maybe ([Text], Maybe [Text])) -> Either SelectionError PlatformSelection
  interpret decoded = case decoded of
    Left failure -> Left (SelectionUnreadable (show failure))
    Right Nothing -> Left (SelectionUnreadable "the selected specification is not a record")
    Right (Just (fields, value))
      | "platform" `notElem` fields -> Right SelectionDefault
      | otherwise -> maybe (Left SelectionMalformed) (selectionFromNames . map Text.unpack) value

platformDecoder :: Dhall.Decoder [Text]
platformDecoder = Dhall.record (Dhall.field "components" (Dhall.list Dhall.strictText))
