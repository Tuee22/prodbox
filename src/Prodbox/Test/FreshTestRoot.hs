{-# LANGUAGE OverloadedStrings #-}

-- | The default fresh-root workflow of the Phase 4, Phase 5 and Phase 6 scenarios: allocate a new disposable test identity,
-- enroll it through the public fresh-test setup, acquire the pinned node
-- archive and kind tool through the reviewed preparation paths, import both
-- through the public importer, declare the full platform catalog, and then run
-- the scenario against that root. It replaces the hand-written launchers: every
-- step is a public command or a reviewed preparation, and a failed
-- preparation retains the exact selected root for observation.
module Prodbox.Test.FreshTestRoot
  ( FreshTestRoot (..)
  , phase06Root
  , runFreshTestScenario
  ) where

import Control.Exception (IOException, try)
import Control.Monad (when)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.Text qualified as Text
import Prodbox.CLI.Output (writeOutputLine)
import Prodbox.Config.BootstrapProjection (readBootstrapProjection)
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , ScopeRootObservation (ScopeRootAbsent)
  , deploymentScope
  , observeScopeRoot
  , scopeRoot
  )
import Prodbox.Test.NodeRegistryPreparation
  ( PreparationResult (..)
  , pinnedNodeImage
  , prepareFreshNodeArchive
  )
import Prodbox.Test.Phase01Runner (hex32, prepareKind, run, runWithInput)
import System.Directory (canonicalizePath, renameFile)
import System.Environment (getExecutablePath, lookupEnv, setEnv)
import System.Exit (ExitCode (..))
import System.FilePath (takeDirectory, (</>))
import System.IO (IOMode (ReadMode), hFlush, stdout, withBinaryFile)
import System.Posix.Files (setFileMode)
import System.Posix.User (getEffectiveUserID)

socketPath :: FilePath
socketPath = "/var/run/docker.sock"

kindDigest :: String
kindDigest = "sha256:50030de23cf40a18505f20426f6a8506bedf13c6e509244bd1fa9463721b0f54"

catalogDeclaration :: String
catalogDeclaration =
  "\n// { platform = { components = [ \"registry\", \"redis\", \"cert-manager\", \"metallb\", \"envoy-gateway\", \"postgres-operator\", \"keycloak\", \"pulsar\", \"gateway\", \"minio\", \"api\", \"websocket\", \"vscode\" ] } }\n"

-- | What differs between scenarios that prepare a fresh root.
data FreshTestRoot = FreshTestRoot
  { freshLabel :: String
  , freshRegistry :: Bool
  -- ^ Reserve a dedicated loopback registry port and use the kind HTTP
  -- node port that leaves the registry's node port free.
  , freshCatalog :: Bool
  -- ^ Declare the complete platform catalog in the retained configuration.
  }

phase06Root :: FreshTestRoot
phase06Root = FreshTestRoot "phase-06" True True

refuse :: FreshTestRoot -> String -> IO ExitCode
refuse root message =
  writeOutputLine (freshLabel root ++ " fresh preparation refused: " ++ message)
    >> pure (ExitFailure 2)

-- | Prepare a new test root and run the Phase 6 catalog against it. Ports are
-- derived from fresh entropy on the loopback address; a physical LAN address
-- is the separate Phase 6 LAN case, not this workflow.
runFreshTestScenario :: FreshTestRoot -> FilePath -> (FilePath -> IO ExitCode) -> IO ExitCode
runFreshTestScenario root repository scenario = do
  -- The scoped Provider and Authority workers start through the user service
  -- manager, which is reached through the runtime directory.
  runtimeDirectory <- lookupEnv "XDG_RUNTIME_DIR"
  operator <- getEffectiveUserID
  when (runtimeDirectory == Nothing) $ setEnv "XDG_RUNTIME_DIR" ("/run/user/" ++ show operator)
  anchorResult <- try (canonicalizePath repository) :: IO (Either IOException FilePath)
  entropyResult <-
    try (withBinaryFile "/dev/urandom" ReadMode (\handle -> ByteString.hGet handle 40))
      :: IO (Either IOException ByteString.ByteString)
  case (anchorResult, entropyResult) of
    (Right anchor, Right entropy) | ByteString.length entropy == 40 -> start root scenario anchor entropy
    _ -> refuse root "cannot establish the repository anchor or a fresh random identity"

start
  :: FreshTestRoot -> (FilePath -> IO ExitCode) -> FilePath -> ByteString.ByteString -> IO ExitCode
start root scenario anchor entropy = do
  let identifier = "run-" ++ hex32 (ByteString.take 16 entropy)
      generation = hex32 (ByteString.take 16 (ByteString.drop 16 entropy))
      seed = ByteString.foldl' (\acc value -> acc * 33 + fromIntegral value) (0 :: Integer) entropy
      apiPort = 40000 + fromInteger (seed `mod` 10000) :: Int
      httpPort = 20000 + fromInteger ((seed `div` 10000) `mod` 5000) :: Int
      httpsPort = 25000 + fromInteger ((seed `div` 50000000) `mod` 5000) :: Int
      registryPort = 50000 + fromInteger ((seed `div` 250000000000) `mod` 5000) :: Int
  case deploymentScope anchor Test identifier apiPort of
    Left failure -> refuse root ("invalid generated test scope: " ++ show failure)
    Right scope -> do
      executable <- getExecutablePath
      let selected = scopeRoot scope </> "config" </> "prodbox.dhall"
          setupInput digest size =
            ByteString8.pack $
              unlines
                [ anchor
                , socketPath
                , "test"
                , identifier
                , generation
                , show apiPort
                , pinnedNodeImage
                , show httpPort
                , (if freshRegistry root then "30081" else "30080")
                , show httpsPort
                , "30443"
                , "127.0.0.1"
                , "artifacts/node.tar"
                , Text.unpack digest
                , show size
                , "artifacts/kind"
                , kindDigest
                , "104857600"
                ]
          publish source digest size = do
            configured <-
              runWithInput
                executable
                ( [ "--config"
                  , selected
                  , "config"
                  , "setup"
                  , "--fresh-test"
                  ]
                    ++ ["--registry-host-port" | freshRegistry root]
                    ++ [show registryPort | freshRegistry root]
                )
                (setupInput digest size)
            case configured of
              Right (0, _, _) -> do
                imported <-
                  run executable ["--config", selected, "control", "import-artifact", "node-archive", source]
                pure $ case imported of
                  Right (0, _, _) -> Right selected
                  other -> Left ("node import did not complete: " ++ show other)
              other -> pure (Left ("fresh setup did not complete: " ++ show other))
      rootBefore <- observeScopeRoot scope
      case rootBefore of
        Right ScopeRootAbsent -> do
          writeOutputLine
            (freshLabel root ++ " test identity: " ++ identifier ++ "; selected config: " ++ selected)
          hFlush stdout
          outcome <- prepareFreshNodeArchive scope publish
          case outcome of
            PreparationResult (Right (Right configured)) True _ -> continue configured
            PreparationResult primary cleaned retained ->
              refuse
                root
                ( "test root path: "
                    ++ scopeRoot scope
                    ++ "; primary: "
                    ++ show primary
                    ++ "; staging cleanup confirmed: "
                    ++ show cleaned
                    ++ "; staging path: "
                    ++ show retained
                )
        _ -> refuse root "the generated test root is present or unobservable"
 where
  continue selected = do
    loaded <- readBootstrapProjection selected
    case loaded of
      Left failure -> refuse root ("cannot read the enrolled config: " ++ show failure)
      Right projection -> do
        kind <- prepareKind selected projection
        case kind of
          Left failure -> refuse root ("kind tool preparation did not complete: " ++ failure)
          Right () -> if freshCatalog root then declareCatalog selected else scenario selected

  -- The catalog is declared in the retained configuration, replaced atomically
  -- in its own directory with the same private mode, then validated publicly.
  declareCatalog selected = do
    current <- try (ByteString.readFile selected) :: IO (Either IOException ByteString.ByteString)
    case current of
      Left failure -> refuse root ("cannot read the enrolled config: " ++ show failure)
      Right bytes -> do
        let temporary = takeDirectory selected </> ".platform.declaration"
        written <-
          try
            ( ByteString.writeFile temporary (bytes <> ByteString8.pack catalogDeclaration)
                >> setFileMode temporary 0o600
                >> renameFile temporary selected
            )
            :: IO (Either IOException ())
        case written of
          Left failure -> refuse root ("cannot declare the platform catalog: " ++ show failure)
          Right () -> do
            executable <- getExecutablePath
            validated <- run executable ["--config", selected, "config", "validate"]
            case validated of
              Right (0, _, _) -> scenario selected
              other -> refuse root ("the declared catalog did not validate: " ++ show other)
