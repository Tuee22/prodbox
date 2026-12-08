{-# LANGUAGE OverloadedStrings #-}

-- | The registry configuration shared by kind bootstrap and the application
-- image mirror. Parse only the exact image plugin's scalar in containerd's
-- own normalized TOML dump. Other daemon configuration stays intact.
module Prodbox.Config.KindRegistry
  ( KindRegistryConfigError (..)
  , kindRegistryHostsDirectory
  , kindRegistryPathConfigured
  , enableKindRegistryPath
  ) where

import Data.Text (Text)
import Data.Text qualified as Text

data KindRegistryConfigError
  = KindRegistryTableUnavailable
  | KindRegistryPathUnavailable
  | KindRegistryPathConflicts
  deriving (Eq, Show)

kindRegistryHostsDirectory :: FilePath
kindRegistryHostsDirectory = "/etc/containerd/certs.d"

kindRegistryPathConfigured :: Text -> Bool
kindRegistryPathConfigured source = case registryPath source of
  Right (_, _, path, _) -> selectsKindRegistry path
  Left _ -> False

-- | The pinned node can leave config_path empty. Enable the dedicated route
-- in that case, or retain a configuration which already selects it first.
-- A configured foreign registry directory must be deliberately migrated.
enableKindRegistryPath :: Text -> Either KindRegistryConfigError Text
enableKindRegistryPath source = do
  (before, assignment, path, after) <- registryPath source
  if Text.null path
    then
      Right $
        Text.unlines $
          before
            ++ [ Text.takeWhile (== ' ') assignment
                   <> "config_path = '"
                   <> Text.pack kindRegistryHostsDirectory
                   <> "'"
               ]
            ++ after
    else
      if selectsKindRegistry path
        then Right source
        else Left KindRegistryPathConflicts

selectsKindRegistry :: Text -> Bool
selectsKindRegistry value = fst (Text.breakOn ":" value) == Text.pack kindRegistryHostsDirectory

registryPath :: Text -> Either KindRegistryConfigError ([Text], Text, Text, [Text])
registryPath source = case break isRegistryTable (Text.lines source) of
  (above, table : following)
    | not (any isRegistryTable following) ->
        let (registry, remainder) = break isTable following
         in case break (isConfigPath . Text.strip) registry of
              (before, assignment : after)
                | not (any (isConfigPath . Text.strip) after)
                , Just value <- parseAssignment assignment ->
                    Right (above ++ (table : before), assignment, value, after ++ remainder)
              _ -> Left KindRegistryPathUnavailable
  _ -> Left KindRegistryTableUnavailable
 where
  isTable = Text.isPrefixOf "[" . Text.strip
  isRegistryTable line =
    Text.filter (`notElem` ['"', '\'']) (Text.strip line)
      `elem` ["[plugins.io.containerd.cri.v1.images.registry]", "[plugins.io.containerd.grpc.v1.cri.registry]"]
  isConfigPath line = case Text.stripPrefix "config_path" line of
    Just rest -> Text.null rest || maybe False ((`elem` [' ', '\t', '=']) . fst) (Text.uncons rest)
    Nothing -> False
  parseAssignment line = do
    assignment <- Text.stripPrefix "config_path" (Text.strip line) >>= Text.stripPrefix "=" . Text.strip
    (first, body) <- Text.uncons (Text.strip assignment)
    (value, lastCharacter) <- Text.unsnoc body
    if first == lastCharacter && first `elem` ['"', '\''] then Just value else Nothing
