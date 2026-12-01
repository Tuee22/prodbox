{-# LANGUAGE OverloadedStrings #-}

-- | The operator-facing flow behind @admin aws credentials reconcile@ and
-- @revoke@ for one selected kind scope.
--
-- Reconcile composes, in dependency order, what each step needs from the one
-- before it: the scope's registry, the runtime image published there (its
-- digest is the Job's image), the Target Secret Agent and Authority Backup
-- adapter runtimes, the Authority backup genesis (member zero of the
-- first-reconcile plan) and then the Lifecycle-provider credential through the
-- attested Credential Provisioner. Revoke runs the supported revocation of that
-- credential in the same Job path.
--
-- The invocation lineage that names the credential's operations is generated
-- once, held in a private file inside the scope's retained root, and reused, so
-- a revoke names exactly the operations a reconcile created.
module Prodbox.Control.AwsCredentialFlow
  ( reconcileLifecycleProviderCredential
  , revokeLifecycleProviderCredential
  , deleteLifecycleProviderCredential
  , lineageFilePath
  , imageRecordFilePath
  , parseImageRecord
  , renderImageRecord
  , parseLineageFile
  , renderLineageFile
  ) where

import Control.Exception (IOException, try)
import Data.ByteString qualified as ByteString
import Data.Char (digitToInt, isHexDigit, toLower)
import Data.Text qualified as Text
import Numeric (showHex)
import Prodbox.Config.BootstrapProjection
  ( BootstrapProjection
  , bootstrapRuntimeSocket
  , bootstrapScope
  )
import Prodbox.Config.DeploymentScope (scopeKindName, scopeRoot)
import Prodbox.Control.AuthorityBackupDeploy (deployAuthorityBackup)
import Prodbox.Control.BrokerDeploy (runtimeImageTag)
import Prodbox.Control.PlatformCatalog (PlatformComponent (PlatformRegistry))
import Prodbox.Control.PlatformReconcile (ReconcileContext (..), reconcileSelection)
import Prodbox.Control.ProviderIamVerifier
  ( observeProviderIam
  , providerIamClean
  , renderProviderIamState
  )
import Prodbox.Control.RuntimeImagePublication
  ( PublishedRuntimeImage (..)
  , manifestDigestFromHeader
  , publishRuntimeImage
  , readManifestDigest
  )
import Prodbox.Control.ScopeAuthorityGenesis (establishAuthorityBackup)
import Prodbox.Control.ScopeCredentialProvisioning (provisionLifecycleProvider)
import Prodbox.Control.ServiceSupport (ServiceStep (..), run)
import Prodbox.Control.TargetAgentDeploy (deployTargetAgent)
import Prodbox.Lib.ChartPlatform (ResolvedCustomImage (..))
import Prodbox.Lifecycle.CredentialProvisioner.HarnessCredential
  ( HarnessCredentialLineage
  , HarnessCredentialSlot (HarnessCredentialInstall, HarnessCredentialRevoke)
  , harnessCredentialConfirmationGeneration
  , mkHarnessCredentialLineage
  )
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)
import System.Directory (createDirectoryIfMissing, doesFileExist)
import System.FilePath ((</>))
import System.IO (IOMode (ReadMode), hGetLine, hIsEOF, withBinaryFile, withFile)
import System.Posix.Files (setFileCreationMask, setFileMode)

-- | Where the scope keeps its credential lineage: private, inside the retained
-- root, never in a repository file.
lineageFilePath :: BootstrapProjection -> FilePath
lineageFilePath projection =
  scopeRoot (bootstrapScope projection) </> "credentials" </> "lifecycle-provider-lineage"

renderLineageFile :: String -> ByteString.ByteString -> String
renderLineageFile suite nonce = suite ++ "\n" ++ concatMap hexByte (ByteString.unpack nonce) ++ "\n"
 where
  hexByte byte = let digits = showHex byte "" in if length digits == 1 then '0' : digits else digits

-- | A lineage file is exactly a suite line and a 64-hex-digit nonce line.
parseLineageFile :: String -> Either String (String, ByteString.ByteString)
parseLineageFile raw = case lines raw of
  [suite, nonceHex]
    | not (null suite)
    , length nonceHex == 64
    , all isHexDigit nonceHex ->
        Right (suite, ByteString.pack (pairs (map toLower nonceHex)))
  _ -> Left "the credential lineage file is not a suite line and a 64-digit hexadecimal nonce"
 where
  pairs (a : b : rest) = fromIntegral (digitToInt a * 16 + digitToInt b) : pairs rest
  pairs _ = []

-- | Read the scope's lineage, creating it (private, once) when asked to.
loadLineage
  :: Bool -> BootstrapProjection -> IO (Either String HarnessCredentialLineage)
loadLineage createIfAbsent projection = do
  let path = lineageFilePath projection
  present <- doesFileExist path
  if present
    then readExisting path
    else
      if createIfAbsent
        then create path
        else pure (Left "no credential lineage exists for this scope; nothing was reconciled")
 where
  suiteName = "admin-aws-credentials/" ++ scopeKindName (bootstrapScope projection)
  readExisting path = do
    raw <- readLineage path
    pure $ do
      contents <- raw
      (suite, nonce) <- parseLineageFile contents
      either (Left . show) Right (mkHarnessCredentialLineage (Text.pack suite) nonce)
  readLineage path = do
    read' <- try (withFile path ReadMode readAll) :: IO (Either IOException String)
    pure (either (const (Left "the credential lineage file could not be read")) Right read')
  readAll handle = do
    eof <- hIsEOF handle
    if eof then pure "" else (\l rest -> l ++ "\n" ++ rest) <$> hGetLine handle <*> readAll handle
  create path = do
    nonce <- withBinaryFile "/dev/urandom" ReadMode (`ByteString.hGet` 32)
    createDirectoryIfMissing True (scopeRoot (bootstrapScope projection) </> "credentials")
    previous <- setFileCreationMask 0o077
    written <- try (writeFile path (renderLineageFile suiteName nonce)) :: IO (Either IOException ())
    _ <- setFileCreationMask previous
    case written of
      Left _ -> pure (Left "the credential lineage file could not be written")
      Right () -> setFileMode path 0o600 >> readExisting path

-- | Bring up everything the Provisioner needs on the scope and install the
-- credential. Each step's outcome is reported; nothing is repaired by hand.
reconcileLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
reconcileLifecycleProviderCredential projection repoRoot = do
  secrets <- loadTestSecrets repoRoot
  case secrets of
    Nothing ->
      pure (Left "admin aws credentials needs a test-secrets.dhall fixture for the backend coordinates")
    Just (Left refusal) -> pure (Left refusal)
    Just (Right fixture) -> do
      prepared <- prepareScope projection repoRoot fixture
      case prepared of
        Left failure -> pure (Left failure)
        Right (steps, image) -> do
          genesis <- establishAuthorityBackup projection repoRoot image
          case genesis of
            Left failure -> pure (Left ("authority backup genesis: " ++ failure))
            Right outcome -> do
              lineage <- loadLineage True projection
              case lineage of
                Left failure -> pure (Left failure)
                Right l -> do
                  installed <- provisionLifecycleProvider projection repoRoot image l HarnessCredentialInstall
                  pure $ case installed of
                    Left failure -> Left ("Lifecycle-provider install: " ++ failure)
                    Right confirmation ->
                      Right
                        ( steps
                            ++ [ ServiceStep "authority-backup-genesis" True (show outcome)
                               , ServiceStep
                                   "lifecycle-provider-credential"
                                   True
                                   ( "installed and read back from the Target at generation "
                                       ++ show (harnessCredentialConfirmationGeneration confirmation)
                                   )
                               ]
                        )

-- | Revoke the credential this scope's lineage installed.
revokeLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
revokeLifecycleProviderCredential projection repoRoot = do
  lineage <- loadLineage False projection
  secrets <- loadTestSecrets repoRoot
  case (lineage, secrets) of
    (Left failure, _) -> pure (Left failure)
    (_, Nothing) ->
      pure (Left "admin aws credentials needs a test-secrets.dhall fixture for the backend coordinates")
    (_, Just (Left refusal)) -> pure (Left refusal)
    (Right l, Just (Right _)) -> do
      prepared <- recordedScopeImage projection
      case prepared of
        Left failure -> pure (Left failure)
        Right (steps, image) -> do
          revoked <- provisionLifecycleProvider projection repoRoot image l HarnessCredentialRevoke
          pure $ case revoked of
            Left failure -> Left ("Lifecycle-provider revoke: " ++ failure)
            Right confirmation ->
              Right
                ( steps
                    ++ [ ServiceStep
                           "lifecycle-provider-credential"
                           True
                           ( "revoked; the IAM principal and Target material are absent at generation "
                               ++ show (harnessCredentialConfirmationGeneration confirmation)
                           )
                       ]
                )

-- | The scope's registry, the runtime image published to it, and the two
-- runtimes the Provisioner delivers through. Returns the image by digest.
prepareScope
  :: BootstrapProjection
  -> FilePath
  -> TestSecrets
  -> IO (Either String ([ServiceStep], ResolvedCustomImage))
prepareScope projection repoRoot fixture = do
  let scope = bootstrapScope projection
      clusterName = scopeKindName scope
      node = clusterName ++ "-control-plane"
      socket = bootstrapRuntimeSocket projection
      docker seconds arguments = run seconds "/usr/bin/docker" (["--host", "unix://" ++ socket] ++ arguments)
      dockerNone seconds arguments = docker seconds arguments ByteString.empty
  port <- dockerNone 30 ["port", node, "30080/tcp"]
  case port of
    Right (0, out, _) | Just hostPort <- parsePort out -> do
      let context =
            ReconcileContext
              { ctxDockerSocket = socket
              , ctxImagesRoot = repoRoot </> ".build" </> "platform-images-v1"
              , ctxChartsRoot = repoRoot </> ".build" </> "platform-charts-v1"
              , ctxHelmHome = scopeRoot scope </> "helm-home"
              , ctxKubeconfig = scopeRoot scope </> "control" </> "kubeconfig"
              , ctxNode = node
              , ctxDockerNetwork = clusterName
              , ctxRegistryHostPort = hostPort
              , ctxStagingTar = scopeRoot scope </> "platform-load.tar"
              , ctxScopeRoot = scopeRoot scope
              }
      registry <- reconcileSelection context [PlatformRegistry]
      case registry of
        Left (_, failure) -> pure (Left ("registry: " ++ failure))
        Right () -> do
          local <- runtimeImageTag
          published <-
            publishRuntimeImage
              docker
              hostPort
              local
              (drop 1 (dropWhile (/= ':') (drop (length runtimeRepositoryPath) local)))
          case published of
            Left failure -> pure (Left ("runtime image: " ++ failure))
            Right image -> do
              agent <- deployTargetAgent projection
              adapter <-
                deployAuthorityBackup
                  projection
                  (Text.strip (pulumi_state_backend_bucket_name fixture))
                  (Text.strip (pulumi_state_backend_region fixture))
              let steps =
                    [ ServiceStep "registry" True "reconciled with its governance"
                    , ServiceStep
                        "runtime-image"
                        True
                        ( "published; manifest "
                            ++ publishedManifestDigest image
                            ++ " read back from the registry"
                        )
                    ]
                      ++ agent
                      ++ adapter
              recorded <- writeImageRecord projection (publishedTag image) (publishedManifestDigest image)
              if all serviceStepOk (agent ++ adapter) && recorded
                then
                  pure
                    ( Right
                        ( steps
                        , ResolvedCustomImage
                            runtimeRepositoryPath
                            (publishedTag image)
                            Nothing
                            (Just (publishedManifestDigest image))
                        )
                    )
                else
                  pure
                    ( Left
                        ( unlines
                            [serviceStepName s ++ ": " ++ serviceStepDetail s | s <- agent ++ adapter, not (serviceStepOk s)]
                        )
                    )
    _ ->
      pure
        ( Left
            ( "the scope's node "
                ++ node
                ++ " is not running; run `control reconcile` and `control services` first"
            )
        )
 where
  runtimeRepositoryPath = "127.0.0.1:30080/prodbox/prodbox-runtime"
  parsePort out =
    case reverse (takeWhile (/= ':') (reverse (filter (`notElem` ("\r\n " :: String)) (firstLine out)))) of
      digits | not (null digits), all (`elem` ['0' .. '9']) digits -> Just (read digits)
      _ -> Nothing
  firstLine = takeWhile (/= '\n')

-- | The ordinary delete's AWS step for the revocable credential family: retire
-- the Lifecycle-provider credential through the Provisioner (its IAM principal,
-- keys, policy and role, then the Vault Target generation), then ask AWS
-- directly, with the still-available elevated verifier, whether any of it
-- remains. A scope that never installed the credential has nothing to retire.
-- Retained-custody credentials, the Authority backup store among them, are not
-- part of this step: their retirement is decommission, which is not delivered.
deleteLifecycleProviderCredential
  :: BootstrapProjection -> FilePath -> IO (Either String [ServiceStep])
deleteLifecycleProviderCredential projection repoRoot = do
  present <- doesFileExist (lineageFilePath projection)
  if not present
    then
      pure
        ( Right
            [ ServiceStep
                "lifecycle-provider-credential"
                True
                "this deployment never installed one; nothing to retire"
            ]
        )
    else do
      revoked <- revokeLifecycleProviderCredential projection repoRoot
      case revoked of
        Left failure -> pure (Left failure)
        Right steps -> do
          observed <- observeProviderIam repoRoot
          pure $ case observed of
            Left failure -> Left ("independent verification of the retirement failed: " ++ failure)
            Right state
              | providerIamClean state ->
                  Right
                    ( steps
                        ++ [ServiceStep "independent-verification" True ("AWS reports " ++ renderProviderIamState state)]
                    )
              | otherwise ->
                  Left ("the credential is still present after revoke: " ++ renderProviderIamState state)

-- | The runtime image a reconcile published is recorded in the scope's retained
-- root (tag and manifest digest), so a later revoke or delete, possibly by a
-- different build of this binary, names the same attested image and does not
-- need that build's own image to exist.
imageRecordFilePath :: BootstrapProjection -> FilePath
imageRecordFilePath projection =
  scopeRoot (bootstrapScope projection) </> "credentials" </> "runtime-image"

renderImageRecord :: String -> String -> String
renderImageRecord tag digest = tag ++ "\n" ++ digest ++ "\n"

-- | A record is exactly a tag line and a well-formed sha256 digest line.
parseImageRecord :: String -> Either String (String, String)
parseImageRecord raw = case lines raw of
  [tag, digest]
    | not (null tag)
    , Right checked <- manifestDigestFromHeader digest ->
        Right (tag, checked)
  _ -> Left "the runtime image record is not a tag line and a sha256 digest line"

writeImageRecord :: BootstrapProjection -> String -> String -> IO Bool
writeImageRecord projection tag digest = do
  createDirectoryIfMissing True (scopeRoot (bootstrapScope projection) </> "credentials")
  previous <- setFileCreationMask 0o077
  written <-
    try (writeFile (imageRecordFilePath projection) (renderImageRecord tag digest))
      :: IO (Either IOException ())
  _ <- setFileCreationMask previous
  pure (either (const False) (const True) written)

-- | Reuse the recorded image after confirming the scope's registry still
-- serves that exact digest.
recordedScopeImage :: BootstrapProjection -> IO (Either String ([ServiceStep], ResolvedCustomImage))
recordedScopeImage projection = do
  let scope = bootstrapScope projection
      node = scopeKindName scope ++ "-control-plane"
      socket = bootstrapRuntimeSocket projection
  recorded <- try (readFile (imageRecordFilePath projection)) :: IO (Either IOException String)
  port <-
    run 30 "/usr/bin/docker" ["--host", "unix://" ++ socket, "port", node, "30080/tcp"] ByteString.empty
  case (recorded, port) of
    (Left _, _) ->
      pure
        (Left "no runtime image was recorded for this scope; run `admin aws credentials reconcile` first")
    (Right raw, Right (0, out, _))
      | Right (tag, digest) <- parseImageRecord raw
      , Just hostPort <- portFrom out -> do
          served <- readManifestDigest hostPort tag
          pure $ case served of
            Right observed
              | observed == digest ->
                  Right
                    (
                      [ ServiceStep
                          "runtime-image"
                          True
                          ("the recorded image " ++ digest ++ " is still served by the scope's registry")
                      ]
                    , ResolvedCustomImage "127.0.0.1:30080/prodbox/prodbox-runtime" tag Nothing (Just digest)
                    )
              | otherwise -> Left "the scope's registry serves a different digest than the recorded runtime image"
            Left failure -> Left ("the recorded runtime image is not served: " ++ failure)
    (Right _, Right (0, _, _)) -> pure (Left "the runtime image record or the registry port is malformed")
    _ -> pure (Left ("the scope's node " ++ node ++ " is not running"))
 where
  portFrom out =
    case reverse
      (takeWhile (/= ':') (reverse (filter (`notElem` ("\r\n " :: String)) (takeWhile (/= '\n') out)))) of
      digits | not (null digits), all (`elem` ['0' .. '9']) digits -> Just (read digits)
      _ -> Nothing
