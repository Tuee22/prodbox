{-# LANGUAGE OverloadedStrings #-}

-- | The Phase 4 scenario runner (first slice): drive the built public binary
-- against one explicitly selected, freshly set-up test identity.
--
-- Case 1 (A04-01 and A04-02) prepares the management services and the
-- Authority through the public verbs, then installs the generated
-- Lifecycle-provider credential, asks IAM's own evaluator about least
-- privilege, retires the credential through the ordinary delete and checks
-- that the credential is no longer evaluable and that management survives.
-- Case 2 (A04-04, pre-effect part) checks, in a scratch directory holding only
-- a synthetic non-secret placeholder, that the elevated ingress refuses an
-- unsafe fixture or an ambient credential before any effect and never repairs
-- a mode. The real elevated fixture is never copied. The report is non-secret.
module Prodbox.Test.Phase04Runner
  ( runPhase04Scenario
  ) where

import Control.Exception (IOException, try)
import Data.Bits ((.&.))
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.List (isInfixOf)
import Data.Text qualified as Text
import GHC.Clock (getMonotonicTimeNSec)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.CLI.Output (writeOutputLine)
import Prodbox.Config.BootstrapProjection
  ( ArtifactDeclaration (artifactDigest)
  , BootstrapProjection
  , bootstrapKindPlan
  , bootstrapKindTool
  , bootstrapNodeArtifact
  , bootstrapRootGeneration
  , bootstrapRuntimeSocket
  , bootstrapScope
  , readBootstrapProjection
  )
import Prodbox.Config.DeploymentScope
  ( DeploymentEnvironment (Test)
  , scopeEnvironment
  , scopeKindName
  , scopeRoot
  )
import Prodbox.Config.KindPlan (renderKindConfig)
import Prodbox.Subprocess
  ( BoundedSubprocessLimits (..)
  , ProcessOutput (..)
  , Subprocess (..)
  , captureSubprocessWithInputBounded
  )
import Prodbox.Test.Phase01Runner
  ( digest
  , hex32
  , independentAbsence
  , independentClusterReady
  , independentHostData
  , publishScenario
  , readRandomBytes
  , scenarioReport
  )
import Prodbox.Test.Qualification.SourceManifest (captureSourceIdentity)
import Prodbox.Test.ScenarioEvidence
  ( ScenarioBinding (..)
  , ScenarioBudget (..)
  , ScenarioCleanup (..)
  , ScenarioPrimary (..)
  , ScenarioTiming (..)
  )
import System.Directory
  ( createDirectoryIfMissing
  , doesDirectoryExist
  , removePathForcibly
  )
import System.Environment (getExecutablePath)
import System.Exit (ExitCode (..))
import System.FilePath (takeDirectory, (</>))
import System.Posix.Files
  ( createSymbolicLink
  , fileMode
  , getFileStatus
  , setFileMode
  )
import System.Posix.Types (FileMode)

type Outcome = Either String (Int, String, String)

runPhase04Scenario :: FilePath -> IO ExitCode
runPhase04Scenario selected = do
  loaded <- readBootstrapProjection selected
  case loaded of
    Left failure -> refuse ("cannot read the selected config: " ++ show failure)
    Right projection
      | scopeEnvironment (bootstrapScope projection) /= Test ->
          refuse "the scenario runner accepts only a test identity"
      | otherwise -> do
          let root = scopeRoot (bootstrapScope projection)
          vacant <-
            and
              <$> traverse
                (fmap not . doesDirectoryExist . (root </>))
                ["authority", "authority-journal", "control"]
          if vacant
            then scenario selected projection
            else
              refuse
                "the selected identity already has control or Authority state; use a freshly set-up test identity (config setup --fresh-test)"
 where
  refuse message = writeOutputLine ("phase-04 scenario refused: " ++ message) >> pure (ExitFailure 2)

scenario :: FilePath -> BootstrapProjection -> IO ExitCode
scenario selected projection = do
  let scope = bootstrapScope projection
      cluster = scopeKindName scope
      root = scopeRoot scope
      project = takeDirectory (takeDirectory root)
      generation = Text.unpack (bootstrapRootGeneration projection)
  executable <- getExecutablePath
  binaryBytes <- ByteString8.readFile executable
  sourceResult <- captureSourceIdentity "." []
  randomResult <- readRandomBytes
  started <- getMonotonicTimeNSec
  case (sourceResult, randomResult) of
    (Left failure, _) -> writeOutputLine ("source identity refused: " ++ show failure) >> pure (ExitFailure 2)
    (_, Left failure) -> writeOutputLine ("scenario entropy refused: " ++ failure) >> pure (ExitFailure 2)
    (Right source, Right randomBytes) -> do
      let second = 1000000000
          budget = ScenarioBudget (started + 2400 * second) (started + 3000 * second) (1024 * 1048576) 1200000000 0
          artifacts =
            [ ("kind.tool", digest (maybe "" artifactDigest (bootstrapKindTool projection)))
            , ("node.archive", digest (maybe "" artifactDigest (bootstrapNodeArtifact projection)))
            ]
          bindingFor caseNumber label =
            ScenarioBinding
              4
              caseNumber
              scope
              generation
              (hex32 (randomBytes <> "run"))
              (hex32 (randomBytes <> "operation" <> ByteString8.pack label))
              (hex32 "phase-04-boot")
              source
              (digest (ByteString8.unpack (hexSha256 binaryBytes)))
              artifacts
              (digest (show (renderKindConfig (bootstrapKindPlan projection))))
              ( digest
                  ("admin aws credentials reconcile; privileges; status; delete; ingress refusals; case " ++ label)
              )
              budget
          -- The brokers' test password is generated per run and only piped.
          brokerPassword = hex32 (randomBytes <> "broker") ++ "\n"
          capture arguments input environment directory = do
            result <-
              captureSubprocessWithInputBounded
                (BoundedSubprocessLimits (64 * 1024) (1024 * 1024) (256 * 1024) 900000000)
                input
                (Subprocess executable arguments (Just environment) directory)
            pure $ case result of
              Right output ->
                Right
                  ( case processExitCode output of ExitSuccess -> 0; ExitFailure code -> code
                  , processStdout output
                  , processStderr output
                  )
              Left failure -> Left (show failure)
          baseEnvironment = [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent"), ("XDG_RUNTIME_DIR", "/run/user/1000")]
          public args = capture (["--config", selected] ++ args) ByteString.empty baseEnvironment Nothing
          publicWithPassword args =
            capture (["--config", selected] ++ args) (ByteString8.pack brokerPassword) baseEnvironment Nothing
          textOf :: Outcome -> String
          textOf = either (const "") (\(_, out, err) -> out ++ err)
          ok :: Outcome -> Bool
          ok = either (const False) (\(code, _, _) -> code == 0)
          mentions needle = isInfixOf needle . textOf
      -- Case 1: install, evaluate least privilege, retire.
      setup <- public ["config", "validate"]
      reconcile <- public ["control", "reconcile"]
      services <- public ["control", "services"]
      brokerInit <- publicWithPassword ["control", "broker-init"]
      brokerUnseal <- publicWithPassword ["control", "broker-unseal"]
      brokerBaseline <- publicWithPassword ["control", "broker-baseline"]
      authority <- public ["control", "authority-deploy"]
      installed <- public ["admin", "aws", "credentials", "reconcile"]
      privileges <- public ["admin", "aws", "credentials", "privileges"]
      statusHeld <- public ["admin", "aws", "credentials", "status"]
      deleted <- public ["delete", "--yes"]
      privilegesAfter <- public ["admin", "aws", "credentials", "privileges"]
      deletedAgain <- public ["delete", "--yes"]
      survives <- independentClusterReady (bootstrapRuntimeSocket projection) root cluster
      -- Settle the local runtime through the supported lane; an admitted scope
      -- is refused until decommission exists, which is reported, not forced.
      controlDelete <- public ["control", "delete", "--yes"]
      absent <- independentAbsence (bootstrapRuntimeSocket projection) cluster
      retained <- independentHostData root generation (bootstrapNodeArtifact projection)
      case1Done <- getMonotonicTimeNSec
      -- Case 2: ingress refusals before effects, with no secret in the scratch.
      let scratch = project </> ".build" </> ("phase4-ingress-" ++ hex32 (randomBytes <> "scratch"))
          fixture = scratch </> "test-secrets.dhall"
          inScratch args environment = capture args ByteString.empty environment (Just scratch)
          verifyArgs = ["admin", "aws", "credentials", "verify"]
          modeOf path = (try ((.&. 0o777) . fileMode <$> getFileStatus path) :: IO (Either IOException FileMode))
      createDirectoryIfMissing True scratch
      setFileMode scratch 0o700
      ByteString8.writeFile (scratch </> "placeholder.dhall") "{=}"
      setFileMode (scratch </> "placeholder.dhall") 0o600
      ByteString8.writeFile fixture "{=}"
      setFileMode fixture 0o640
      groupReadable <- inScratch verifyArgs baseEnvironment
      modeAfterRefusal <- modeOf fixture
      removePathForcibly fixture
      createSymbolicLink (scratch </> "placeholder.dhall") fixture
      symlinked <- inScratch verifyArgs baseEnvironment
      removePathForcibly fixture
      ambient <-
        inScratch
          verifyArgs
          ( baseEnvironment
              ++ [ ("AWS_ACCESS_KEY_ID", "AKIAAAAAAAAAAAAAAAAA")
                 , ("AWS_SECRET_ACCESS_KEY", "synthetic")
                 , ("AWS_PROFILE", "default")
                 ]
          )
      removePathForcibly scratch
      scratchGone <- not <$> doesDirectoryExist scratch
      case2Done <- getMonotonicTimeNSec
      let prepared = all ok [setup, reconcile, services, brokerInit, brokerUnseal, brokerBaseline, authority]
          settled = absent && retained
          case1Cleanup = if settled && ok controlDelete then CleanupConfirmed else CleanupUnobservable
          case1 =
            scenarioReport
              (bindingFor 1 "credential-lifecycle")
              (ScenarioTiming started case1Done case1Done)
              (if prepared && ok installed && ok deleted then PrimarySucceeded else PrimaryFailed)
              case1Cleanup
              [ "credentials.installs-the-generated-key-after-intent"
              , "credentials.least-privilege-holds-by-iam-evaluator"
              , "credentials.status-reports-the-recorded-lineage"
              , "credentials.delete-retires-iam-and-vault-material"
              , "credentials.retired-principal-is-no-longer-evaluable"
              , "credentials.second-delete-is-idempotent"
              , "credentials.management-survives-delete"
              ]
              [ prepared && ok installed && mentions "lifecycle-provider-credential: ok" installed
              , ok privileges && mentions "Least privilege holds" privileges
              , ok statusHeld && mentions "lineage" statusHeld
              , ok deleted
                  && mentions "revoked; the IAM principal and Target material are absent" deleted
                  && mentions "independent-verification: ok" deleted
              , not (ok privilegesAfter)
              , ok deletedAgain
              , survives
              ]
              [ prepared && ok installed
              , ok privileges && not (mentions "VIOLATED" privileges)
              , ok statusHeld
              , ok deleted && mentions "independent-verification: ok" deleted
              , not (ok privilegesAfter)
              , ok deletedAgain
              , survives
              ]
          case2 =
            scenarioReport
              (bindingFor 2 "ingress-refusals")
              (ScenarioTiming case1Done case2Done case2Done)
              (if scratchGone then PrimarySucceeded else PrimaryFailed)
              (if scratchGone then CleanupConfirmed else CleanupFailed)
              [ "ingress.refuses-a-group-readable-fixture-and-keeps-its-mode"
              , "ingress.refuses-a-symlinked-fixture"
              , "ingress.ambient-credentials-are-not-an-ingress"
              ]
              [ refusedWith "no group or other permissions" groupReadable
                  && modeAfterRefusal == Right (fileModeOf 0o640)
              , refusedWith "no group or other permissions" symlinked
              , refusedWith "no admin AWS credential available" ambient
              ]
              [ either (const False) (\(code, _, _) -> code /= 0) groupReadable
                  && modeAfterRefusal == Right (fileModeOf 0o640)
              , either (const False) (\(code, _, _) -> code /= 0) symlinked
              , either (const False) (\(code, _, _) -> code /= 0) ambient
              ]
      writeOutputLine
        ( "phase-04 preparation: "
            ++ show (map ok [setup, reconcile, services, brokerInit, brokerUnseal, brokerBaseline, authority])
            ++ "; local runtime settled="
            ++ show settled
            ++ " (control delete accepted="
            ++ show (ok controlDelete)
            ++ ")"
        )
      reports <- mapM (publishScenario project) [case1, case2]
      writeOutputLine (unlines (map fst reports))
      pure (if all snd reports then ExitSuccess else ExitFailure 1)
 where
  refusedWith needle outcome =
    either (const False) (\(code, out, err) -> code /= 0 && needle `isInfixOf` (out ++ err)) outcome
  fileModeOf = fromIntegral :: Int -> FileMode
