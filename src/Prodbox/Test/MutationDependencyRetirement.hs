-- | Retire a settled mutation campaign's dependency copy, keeping its
-- receipts (P06-T10). A campaign is settled when every case record it holds
-- is qualified, which requires its workers and workspace to be retired, no
-- case workspace remains, and no mutation container for it exists. Anything
-- unreadable or unknown keeps the copy.
module Prodbox.Test.MutationDependencyRetirement
  ( dependenciesRetirable
  , retireSettledDependencies
  ) where

import Control.Exception (IOException, try)
import Data.Aeson qualified as Aeson
import Data.Aeson.Key qualified as Key
import Data.Aeson.Types qualified as Aeson
import Data.ByteString qualified as ByteString
import Data.List (isPrefixOf, isSuffixOf)
import Prodbox.Control.ServiceSupport (runWithEnvironment)
import System.Directory (doesDirectoryExist, listDirectory, removePathForcibly)
import System.FilePath (takeFileName, (</>))

-- | The pure decision over a campaign's root entries, the @qualified@ flag of
-- each case record (@Nothing@ when unreadable) and its container count.
dependenciesRetirable :: [FilePath] -> [Maybe Bool] -> Int -> Bool
dependenciesRetirable entries qualified containers =
  "dependencies" `elem` entries
    && not (null qualified)
    && all (== Just True) qualified
    && containers == 0
    && all keptEntry entries
 where
  keptEntry name = name == "dependencies" || "." `isPrefixOf` name

-- | 'Right True' when the copy was removed, 'Right False' when the campaign
-- is not settled or holds no copy.
retireSettledDependencies :: FilePath -> FilePath -> IO (Either String Bool)
retireSettledDependencies socket root = do
  result <- try $ do
    present <- doesDirectoryExist root
    if not present
      then pure (Right False)
      else do
        entries <- listDirectory root
        flags <-
          mapM
            (caseQualified . (root </>))
            [name | name <- entries, ".mutation-case-" `isPrefixOf` name, ".json" `isSuffixOf` name]
        containers <- campaignContainers socket (takeFileName root)
        case containers of
          Left failure -> pure (Left failure)
          Right count
            | dependenciesRetirable entries flags count -> do
                removePathForcibly (root </> "dependencies")
                pure (Right True)
            | otherwise -> pure (Right False)
  pure $ case result of
    Left (failure :: IOException) -> Left ("campaign dependency retirement: " ++ show failure)
    Right value -> value

caseQualified :: FilePath -> IO (Maybe Bool)
caseQualified path = do
  bytes <- ByteString.readFile path
  pure $
    Aeson.decodeStrict bytes
      >>= Aeson.parseMaybe (Aeson.withObject "mutation case" (Aeson..: Key.fromString "qualified"))

campaignContainers :: FilePath -> String -> IO (Either String Int)
campaignContainers socket runId = do
  outcome <-
    runWithEnvironment
      [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")]
      30
      "/usr/bin/docker"
      [ "--host"
      , "unix://" ++ socket
      , "ps"
      , "--all"
      , "--quiet"
      , "--filter"
      , "name=prodbox-mutant-" ++ runId ++ "-"
      ]
      ByteString.empty
  pure $ case outcome of
    Right (0, output, _) -> Right (length (lines output))
    _ -> Left "the mutation containers are unobservable"
