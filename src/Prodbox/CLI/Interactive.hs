module Prodbox.CLI.Interactive
  ( InteractiveGuard (..)
  , allowNonTtyInteractiveEnvVar
  , awsSesMigrateBackendGuard
  , chartsDeleteGuard
  , configSetupGuard
  , renderNonTtyError
  , requireInteractiveTty
  )
where

import Prodbox.CLI.Output (writeDiagnosticLine)
import System.Environment (lookupEnv)
import System.Exit (ExitCode (ExitFailure), exitWith)
import System.IO (hIsTerminalDevice, stdin)

-- | Test-only opt-in env var. Integration tests that exercise the
-- interactive surface with controlled stdin input set this to bypass
-- the TTY check. **Production agents must never set this.** Setting it
-- defeats the doctrine-required automation/operator-interactive split
-- documented in @documents/engineering/cli_command_surface.md@.
allowNonTtyInteractiveEnvVar :: String
allowNonTtyInteractiveEnvVar = "PRODBOX_ALLOW_NON_TTY_INTERACTIVE"

data InteractiveGuard = InteractiveGuard
  { guardCommand :: String
  , guardAutomationHint :: String
  }
  deriving (Eq, Show)

requireInteractiveTty :: InteractiveGuard -> IO ()
requireInteractiveTty guard = do
  isTty <- hIsTerminalDevice stdin
  bypass <- lookupEnv allowNonTtyInteractiveEnvVar
  case (isTty, bypass) of
    (True, _) -> pure ()
    (_, Just "1") -> pure ()
    _ -> do
      writeDiagnosticLine (renderNonTtyError guard)
      exitWith (ExitFailure 1)

renderNonTtyError :: InteractiveGuard -> String
renderNonTtyError guard =
  unlines
    [ guardCommand guard ++ " requires an interactive terminal but stdin is not a TTY."
    , ""
    , "For non-interactive automation (CI, agents, scripted workflows):"
    , guardAutomationHint guard
    , ""
    , "See documents/engineering/cli_command_surface.md "
        ++ "\"Interactive vs Non-Interactive Surfaces\"."
    ]

configSetupGuard :: InteractiveGuard
configSetupGuard =
  InteractiveGuard
    { guardCommand = "prodbox config setup"
    , guardAutomationHint =
        unlines
          [ "Edit prodbox.dhall directly against the"
          , "prodbox-config-types.dhall schema. The test harness reads it as-is."
          ]
    }

chartsDeleteGuard :: InteractiveGuard
chartsDeleteGuard =
  InteractiveGuard
    { guardCommand = "prodbox charts delete (interactive confirmation)"
    , guardAutomationHint =
        unlines
          [ "Pass --yes to skip the confirmation prompt:"
          , "  prodbox charts delete <chart> --yes"
          ]
    }

awsSesMigrateBackendGuard :: InteractiveGuard
awsSesMigrateBackendGuard =
  InteractiveGuard
    { guardCommand = "prodbox aws stack aws-ses migrate-backend"
    , guardAutomationHint =
        unlines
          [ "prodbox aws stack aws-ses migrate-backend is a one-shot operator"
          , "migration. There is no automation equivalent. The original workflow is"
          , "preserved in Git: git show 583443f:DEVELOPMENT_PLAN/phase-4-lifecycle-canonical-paths.md"
          ]
    }
