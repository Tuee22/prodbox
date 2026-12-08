{-# LANGUAGE OverloadedStrings #-}

-- | Installation and independent read-back of the registry route in one kind
-- node's containerd configuration. The caller binds the node and network
-- to its selected scope and holds the lifecycle permit throughout the effect.
module Prodbox.Control.PlatformRegistryMirror
  ( configurePlatformRegistryMirror
  , registryMirrorHosts
  ) where

import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.Text qualified as Text
import Prodbox.Config.KindPlan (platformRegistryNodePort)
import Prodbox.Config.KindRegistry (kindRegistryHostsDirectory, kindRegistryPathConfigured)
import Prodbox.Config.RetainedArtifacts (isCanonicalSha256Digest)
import Prodbox.Settings.Coordinate (IpLiteral, ipLiteralText, mkIpLiteral)

configurePlatformRegistryMirror
  :: (Int -> [String] -> ByteString.ByteString -> IO (Either String (Int, String, String)))
  -> String
  -> String
  -> IO (Either String ())
configurePlatformRegistryMirror docker node network = runExceptT $ do
  unless (dockerId node) (throwE "the registry mirror requires the exact kind node ID")
  networkId <-
    observeLine "observe the kind network" ["network", "inspect", "--format", "{{.Id}}", network]
  unless (dockerId networkId) (throwE "the kind network did not report a full ID")
  let binding =
        "{{with index .NetworkSettings.Networks "
          ++ show network
          ++ "}}{{.NetworkID}} {{.IPAddress}}{{end}}"
  membership <-
    observeLine
      "observe the registry mirror backend"
      ["inspect", "--type=container", "--format", binding, node]
  address <- except $ case words membership of
    [observedNetwork, observedAddress]
      | observedNetwork == networkId ->
          either
            (const (Left "the kind node's network address is invalid"))
            Right
            (mkIpLiteral (Text.pack observedAddress))
    _ -> Left "the kind node has no address on the selected Docker network"
  let contents = registryMirrorHosts address
  configured <-
    run
      "read the containerd registry configuration"
      ["exec", node, "containerd", "config", "dump"]
      ByteString.empty
  unless
    (kindRegistryPathConfigured (Text.pack configured))
    (throwE "containerd does not declare the expected registry hosts directory")
  _ <-
    run
      "publish the kind registry mirror"
      ["exec", "-i", node, "sh", "-eu", "-c", publishMirror, "prodbox-registry-mirror", mirrorDirectory]
      contents
  observed <-
    run
      "read back the kind registry mirror"
      ["exec", node, "cat", mirrorDirectory ++ "/hosts.toml"]
      ByteString.empty
  unless
    (BS8.pack observed == contents)
    (throwE "the registry mirror read-back differs from the selected route")
 where
  dockerId value = isCanonicalSha256Digest ("sha256:" ++ value)
  run action arguments input = ExceptT $ do
    result <- docker 30 arguments input
    pure $ case result of
      Right (0, output, _) -> Right output
      Right (_, _, failure) -> Left (action ++ ": " ++ take 240 failure)
      Left failure -> Left (action ++ ": " ++ failure)
  observeLine action arguments = do
    result <- run action arguments ByteString.empty
    case lines result of
      [value] -> pure value
      _ -> throwE (action ++ ": expected a single record")

-- | Resolve the localhost image namespace through the node's private bridge
-- address. Keep the Docker host publication entirely outside the CRI route.
registryMirrorHosts :: IpLiteral -> ByteString.ByteString
registryMirrorHosts address =
  BS8.pack $
    unlines
      [ "server = \"" ++ backend ++ "\""
      , "capabilities = [\"pull\", \"resolve\"]"
      ]
 where
  ip = Text.unpack (ipLiteralText address)
  backend =
    "http://"
      ++ (if ':' `elem` ip then "[" ++ ip ++ "]" else ip)
      ++ ":"
      ++ show platformRegistryNodePort

mirrorDirectory :: FilePath
mirrorDirectory = kindRegistryHostsDirectory ++ "/127.0.0.1:" ++ show platformRegistryNodePort

-- The selected node image owns the base directory. A competing config, or
-- an unexpected path type, is left for observation and explicit recovery.
publishMirror :: String
publishMirror =
  unlines
    [ "directory=$1"
    , "destination=$directory/hosts.toml"
    , "parent=${directory%/*}"
    , "test -d \"$parent\" && test ! -L \"$parent\" || exit 1"
    , "test -d \"$directory\" || mkdir -- \"$directory\""
    , "test -d \"$directory\" && test ! -L \"$directory\" || exit 1"
    , "temporary=$(mktemp \"$directory/.hosts.toml.XXXXXXXX\")"
    , "trap 'rm -f -- \"$temporary\"' EXIT"
    , "cat > \"$temporary\""
    , "if test -e \"$destination\" || test -L \"$destination\"; then"
    , "  test -f \"$destination\" && test ! -L \"$destination\" && cmp -s \"$temporary\" \"$destination\""
    , "else"
    , "  ln --no-target-directory -- \"$temporary\" \"$destination\""
    , "fi"
    ]
