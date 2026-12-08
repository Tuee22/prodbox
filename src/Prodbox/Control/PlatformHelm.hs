{-# LANGUAGE OverloadedStrings #-}

-- | Helm delivery of pinned public charts onto a selected kind control plane
-- (phase 6 task P06-T01). A chart archive is used only after its checksum matches
-- "Prodbox.PublicChartPins" and is then retained, so installs do not depend on the
-- chart source. Helm's cache, config and data directories are private to the
-- caller's root; nothing reads the operator's own Helm state or kubeconfig.
module Prodbox.Control.PlatformHelm
  ( ensureChartArchive
  , helmUpgradeInstall
  , helmUninstall
  ) where

import Control.Exception (IOException, try)
import Data.Aeson (Value, encode)
import Data.ByteString qualified as ByteString
import Data.ByteString.Lazy qualified as LazyByteString
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import Prodbox.PublicChartPins (PublicChartPin (..))
import System.Directory (createDirectoryIfMissing, doesFileExist, renameFile)
import System.FilePath ((<.>), (</>))

helmEnvironment :: FilePath -> [(String, String)]
helmEnvironment home =
  [ ("PATH", "/usr/bin:/bin:/usr/sbin")
  , ("HOME", home)
  , ("HELM_CACHE_HOME", home </> "cache")
  , ("HELM_CONFIG_HOME", home </> "config")
  , ("HELM_DATA_HOME", home </> "data")
  ]

-- | The retained archive for a pin, fetching and verifying it when absent or
-- when the retained copy no longer matches.
ensureChartArchive :: FilePath -> PublicChartPin -> IO (Either String FilePath)
ensureChartArchive root pin = do
  createDirectoryIfMissing True root
  let archive = root </> chartPinSha256 pin <.> "tgz"
  present <- doesFileExist archive
  intact <- if present then (== Right (chartPinSha256 pin)) <$> sha256Of archive else pure False
  if intact
    then pure (Right archive)
    else do
      let staging = root </> ("pull-" ++ chartPinSha256 pin)
      createDirectoryIfMissing True staging
      pulled <-
        runWithEnvironment
          (helmEnvironment (root </> "helm-home"))
          300
          "/usr/sbin/helm"
          ( ["pull", chartPinReference pin, "--version", chartPinVersion pin, "--destination", staging]
              ++ maybe [] (\url -> ["--repo", url]) (chartPinRepository pin)
          )
          ByteString.empty
      case pulled of
        Right (0, _, _) -> do
          let fetched = staging </> (lastSegment (chartPinReference pin) ++ "-" ++ chartPinVersion pin <.> "tgz")
          measured <- sha256Of fetched
          case measured of
            Right sum' | sum' == chartPinSha256 pin -> do
              moved <- try (renameFile fetched archive)
              pure $ case moved :: Either IOException () of
                Right () -> Right archive
                Left failure -> Left ("could not retain the chart archive: " ++ show failure)
            Right sum' ->
              pure
                (Left ("the pulled chart archive has checksum " ++ sum' ++ ", not the pinned " ++ chartPinSha256 pin))
            Left failure -> pure (Left failure)
        Right (_, _, err) -> pure (Left ("helm pull failed: " ++ take 300 err))
        Left failure -> pure (Left ("helm pull failed: " ++ failure))
 where
  lastSegment reference = reverse (takeWhile (/= '/') (reverse reference))

-- | @helm upgrade --install@ the verified archive with values on standard input,
-- waiting for readiness. @home@ holds Helm's private directories.
helmUpgradeInstall
  :: FilePath -> FilePath -> String -> String -> FilePath -> Value -> Int -> IO (Either String String)
helmUpgradeInstall home kubeconfig release namespace archive values waitSeconds = do
  installed <-
    runWithEnvironment
      (helmEnvironment home)
      (waitSeconds + 120)
      "/usr/sbin/helm"
      [ "upgrade"
      , "--install"
      , release
      , archive
      , "--namespace"
      , namespace
      , "--create-namespace"
      , "--kubeconfig"
      , kubeconfig
      , "--values"
      , "-"
      , "--force-conflicts"
      , "--wait"
      , "--timeout"
      , show waitSeconds ++ "s"
      ]
      (LazyByteString.toStrict (encode values))
  pure $ case installed of
    Right (0, out, _) -> Right out
    Right (_, out, err) -> Left ("helm upgrade failed: " ++ take 400 (err ++ out))
    Left failure -> Left ("helm upgrade failed: " ++ failure)

-- | Retire a named release and wait for its foreground dependants.
helmUninstall
  :: FilePath -> FilePath -> String -> String -> Int -> IO (Either String ())
helmUninstall home kubeconfig release namespace waitSeconds = do
  removed <-
    runWithEnvironment
      (helmEnvironment home)
      (waitSeconds + 120)
      "/usr/sbin/helm"
      [ "uninstall"
      , release
      , "--namespace"
      , namespace
      , "--kubeconfig"
      , kubeconfig
      , "--ignore-not-found"
      , "--cascade"
      , "foreground"
      , "--wait"
      , "--timeout"
      , show waitSeconds ++ "s"
      ]
      ByteString.empty
  pure $ case removed of
    Right (0, _, _) -> Right ()
    Right (_, out, err) -> Left ("helm uninstall failed: " ++ take 400 (err ++ out))
    Left failure -> Left ("helm uninstall failed: " ++ failure)

sha256Of :: FilePath -> IO (Either String String)
sha256Of path = do
  result <-
    runWithEnvironment [("PATH", "/usr/bin:/bin")] 300 "/usr/bin/sha256sum" [path] ByteString.empty
  pure $ case result of
    Right (0, out, _) -> case words out of
      (sum' : _) | length sum' == 64 -> Right sum'
      _ -> Left ("unreadable checksum output for " ++ path)
    Right (_, _, err) -> Left ("checksum failed for " ++ path ++ ": " ++ take 200 err)
    Left failure -> Left ("checksum failed for " ++ path ++ ": " ++ failure)
