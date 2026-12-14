{-# LANGUAGE OverloadedStrings #-}

-- | Read-only inventory of the retained test roots under @.test-data@. It
-- never follows a symbolic link and never removes anything.
module Prodbox.Control.TestStorageInventory
  ( TestRootEntry (..)
  , inventoryTestStorage
  , renderTestStorage
  , isRunRootName
  , writeRetentionRecord
  , retentionReviewBy
  , retentionBlocksRetirement
  , runIsCited
  , citesRun
  , renderHeadroom
  , retainedCapRefusal
  , admitRetainedBytes
  ) where

import Control.Exception (IOException, try)
import Data.Aeson ((.:), (.=))
import Data.Aeson qualified as Aeson
import Data.Aeson.Types qualified as Aeson
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.ByteString.Lazy qualified as LazyByteString
import Data.List (isInfixOf, isSuffixOf, sortOn)
import Data.Ord (Down (Down))
import Data.Time.Calendar (Day)
import Numeric.Natural (Natural)
import System.Directory (doesPathExist, listDirectory)
import System.FilePath ((</>))
import System.IO.Error (isDoesNotExistError)
import System.Posix.Files qualified as Posix
import Text.Read (readMaybe)

data TestRootEntry = TestRootEntry
  { testRootName :: !String
  , testRootBytes :: !Natural
  , testRootComplete :: !Bool
  -- ^ 'False' when some directory could not be listed, so bytes are a floor
  , testRootRegistered :: !Bool
  -- ^ a retirement record exists, so @test cleanup@ can be attempted
  , testRootRetainedUntil :: !(Maybe String)
  -- ^ the review date of a retention record
  }
  deriving (Eq, Show)

isRunRootName :: String -> Bool
isRunRootName name = case splitAt 4 name of
  ("run-", identity) ->
    length identity == 32 && all (`elem` (['0' .. '9'] ++ ['a' .. 'f'])) identity
  _ -> False

inventoryTestStorage :: FilePath -> IO (Either String [TestRootEntry])
inventoryTestStorage testData = do
  listed <- try (listDirectory testData) :: IO (Either IOException [FilePath])
  case listed of
    Left _ -> pure (Left ("the test storage directory is unreadable: " ++ testData))
    Right names -> Right <$> mapM entry (filter isRunRootName names)
 where
  entry name = do
    let root = testData </> name
    (bytes, complete) <- allocatedBytes root
    registered <- regularFile (root </> "test-run-retirement.json")
    retained <- readRetention (root </> retentionName)
    pure (TestRootEntry name bytes complete registered retained)
  readRetention path = do
    present <- regularFile path
    if not present
      then pure Nothing
      else do
        contents <- try (ByteString.readFile path) :: IO (Either IOException ByteString.ByteString)
        pure $ Just (either (const "unreadable") (maybe "malformed" id . retentionReviewBy) contents)
  regularFile path = do
    status <- try (Posix.getSymbolicLinkStatus path) :: IO (Either IOException Posix.FileStatus)
    pure (either (const False) Posix.isRegularFile status)

-- | Bytes of every entry's apparent size at and below a path.
allocatedBytes :: FilePath -> IO (Natural, Bool)
allocatedBytes path = do
  observed <- try (Posix.getSymbolicLinkStatus path) :: IO (Either IOException Posix.FileStatus)
  case observed of
    Left _ -> pure (0, False)
    Right status -> do
      let own = fromIntegral (max 0 (Posix.fileSize status))
      if not (Posix.isDirectory status)
        then pure (own, True)
        else do
          listed <- try (listDirectory path) :: IO (Either IOException [FilePath])
          case listed of
            Left _ -> pure (own, False)
            Right names -> do
              below <- mapM (allocatedBytes . (path </>)) names
              pure (own + sum (map fst below), all snd below)

renderTestStorage :: [TestRootEntry] -> String
renderTestStorage entries =
  unlines $
    [ testRootName item
        ++ " "
        ++ (if testRootComplete item then "" else "at-least ")
        ++ show (testRootBytes item)
        ++ " bytes "
        ++ (if testRootRegistered item then "registered" else "unregistered")
        ++ maybe "" (" retained-until " ++) (testRootRetainedUntil item)
    | item <- sortOn (Down . testRootBytes) entries
    ]
      ++ [ "roots "
             ++ show (length entries)
             ++ ", registered "
             ++ show (length (filter testRootRegistered entries))
             ++ ", total "
             ++ (if all testRootComplete entries then "" else "at-least ")
             ++ show (sum (map testRootBytes entries))
             ++ " bytes"
         ]

retentionName :: FilePath
retentionName = "test-run-retention.json"

-- | Record why a root is kept and when to review it. Refuses to replace an
-- existing record.
writeRetentionRecord :: FilePath -> String -> String -> Day -> IO Bool
writeRetentionRecord root owner reason reviewBy = do
  let path = root </> retentionName
  present <- doesPathExist path
  if present
    then pure False
    else do
      written <-
        try
          ( LazyByteString.writeFile
              path
              ( Aeson.encode
                  ( Aeson.object
                      [ "schema_version" .= (1 :: Int)
                      , "kind" .= ("retained-test-run" :: String)
                      , "owner" .= owner
                      , "reason" .= reason
                      , "review_by" .= show reviewBy
                      ]
                  )
              )
          )
          :: IO (Either IOException ())
      pure (either (const False) (const True) written)

-- | Any entry under the retention record's name, readable or not and of any
-- file type, blocks retirement.
retentionBlocksRetirement :: FilePath -> IO Bool
retentionBlocksRetirement root = do
  observed <-
    try (Posix.getSymbolicLinkStatus (root </> retentionName))
      :: IO (Either IOException Posix.FileStatus)
  pure $ case observed of
    Right _ -> True
    Left failure -> not (isDoesNotExistError failure)

retentionReviewBy :: ByteString.ByteString -> Maybe String
retentionReviewBy bytes = do
  value <- Aeson.decodeStrict' bytes
  Aeson.parseMaybe (Aeson.withObject "retention record" (.: "review_by")) value

renderHeadroom :: Either String (Natural, Natural) -> String
renderHeadroom observed = case observed of
  Left _ -> "filesystem headroom unobservable\n"
  Right (total, available) ->
    "filesystem " ++ show available ++ " bytes available of " ++ show total ++ "\n"

-- | Why admission refuses under a retained-bytes cap. Only roots other than the
-- run's own count, and nothing is deleted to make room.
retainedCapRefusal :: Natural -> String -> [TestRootEntry] -> Maybe String
retainedCapRefusal cap own entries
  | total <= cap && all testRootComplete retained = Nothing
  | otherwise =
      Just
        ( "retained test data is "
            ++ (if all testRootComplete retained then "" else "at least ")
            ++ show total
            ++ " bytes, over the cap of "
            ++ show cap
            ++ " or not fully measured. Retire runs with `prodbox test cleanup RUN_ID`.\n"
            ++ renderTestStorage retained
        )
 where
  retained = filter ((/= own) . testRootName) entries
  total = sum (map testRootBytes retained)

-- | The operator authors the cap as a decimal byte count in
-- @.test-data/retained-bytes-cap@. No file means no cap; an unusable file
-- refuses.
admitRetainedBytes :: FilePath -> String -> IO (Either String ())
admitRetainedBytes testData own = do
  let path = testData </> "retained-bytes-cap"
  observed <-
    try (Posix.getSymbolicLinkStatus path) :: IO (Either IOException Posix.FileStatus)
  case observed of
    Left failure | isDoesNotExistError failure -> pure (Right ())
    Right status | Posix.isRegularFile status -> do
      contents <- try (ByteString.readFile path) :: IO (Either IOException ByteString.ByteString)
      case either (const Nothing) (readMaybe . ByteString8.unpack) contents of
        Nothing -> pure (Left unusable)
        Just cap -> do
          inventory <- inventoryTestStorage testData
          pure $ case inventory of
            Left reason -> Left reason
            Right entries -> maybe (Right ()) Left (retainedCapRefusal cap own entries)
    _ -> pure (Left unusable)
 where
  unusable = "the retained-bytes cap file is unreadable or not a byte count"

-- | A run is cited when its full identifier, or its @run-@ and first eight hex
-- digits, appears in the text of a record that outlives it.
citesRun :: String -> String -> Bool
citesRun run text = any (`isInfixOf` text) [run, take 12 run]

-- | Whether any Markdown file under the plan or the documents cites the run. An
-- unreadable file or directory counts as a citation, so uncertainty refuses.
runIsCited :: FilePath -> String -> IO Bool
runIsCited project run = or <$> mapM scan ["DEVELOPMENT_PLAN", "documents"]
 where
  scan directory = do
    listed <- try (listDirectory (project </> directory)) :: IO (Either IOException [FilePath])
    case listed of
      Left failure -> pure (not (isDoesNotExistError failure))
      Right names -> or <$> mapM (visit directory) names
  visit directory name
    | ".md" `isSuffixOf` name = do
        content <-
          try (ByteString.readFile (project </> directory </> name))
            :: IO (Either IOException ByteString.ByteString)
        pure $ case content of
          Left _ -> True
          Right bytes -> citesRun run (ByteString8.unpack bytes)
    | '.' `elem` name = pure False
    | otherwise = scan (directory </> name)
