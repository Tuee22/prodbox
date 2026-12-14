{-# LANGUAGE OverloadedStrings #-}

-- | A VS Code workspace marker, written in the running pod and read back
-- after node recreation. The write requires the marker to be absent first,
-- and retirement requires it to be gone.
module Prodbox.Test.Phase06Workspace
  ( seedWorkspaceMarker
  , verifyWorkspaceMarker
  , retireWorkspaceMarker
  ) where

import Data.ByteString (ByteString)
import Data.ByteString qualified as ByteString
import Prodbox.Control.PlatformCatalog (PlatformComponent (PlatformVscode), componentNamespace)

type Kubectl = [String] -> ByteString -> IO (Either String (Int, String, String))

markerPath :: String
markerPath = "/workspace/.prodbox-phase-06-marker"

seedWorkspaceMarker :: Kubectl -> String -> IO (Either String ())
seedWorkspaceMarker kubectl nonce
  | not (safeNonce nonce) = pure (Left "the workspace marker value is unsafe")
  | otherwise =
      expect kubectl ["/bin/sh", "-ec", script] "" "the workspace marker was not written"
 where
  script =
    "test ! -e " ++ markerPath ++ " && printf %s " ++ nonce ++ " > " ++ markerPath ++ " && sync"

verifyWorkspaceMarker :: Kubectl -> String -> IO (Either String ())
verifyWorkspaceMarker kubectl nonce =
  expect kubectl ["cat", markerPath] nonce "the workspace marker did not survive recreation"

retireWorkspaceMarker :: Kubectl -> IO (Either String ())
retireWorkspaceMarker kubectl =
  expect
    kubectl
    ["/bin/sh", "-ec", "rm -f " ++ markerPath ++ " && test ! -e " ++ markerPath]
    ""
    "the workspace marker was not retired"

safeNonce :: String -> Bool
safeNonce value = not (null value) && all (`elem` (['a' .. 'z'] ++ ['0' .. '9'] ++ "-")) value

expect :: Kubectl -> [String] -> String -> String -> IO (Either String ())
expect kubectl command output failure = do
  result <- kubectl (exec ++ command) ByteString.empty
  pure $ case result of
    Right (0, observed, _) | observed == output -> Right ()
    _ -> Left failure
 where
  exec =
    [ "--namespace"
    , componentNamespace PlatformVscode
    , "exec"
    , "vscode-0"
    , "--container"
    , "vscode"
    , "--"
    ]
