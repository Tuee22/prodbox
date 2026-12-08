{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Test.Phase06Postgres
  ( DatabaseFixture
  , DatabaseBinding
  , databaseFixture
  , seedDatabaseFixture
  , verifyDatabaseFixture
  , retireDatabaseFixture
  )
where

import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:), (.:?))
import Data.Aeson.Types (Parser, parseEither)
import Data.ByteString qualified as BS
import Data.ByteString.Char8 qualified as BS8
import Data.Char (isAsciiLower, isDigit)
import Data.List (sortOn)
import Data.Text qualified as Text

type Kubectl = [String] -> BS.ByteString -> IO (Either String (Int, String, String))

data DatabaseFixture = DatabaseFixture !String !String

data DatabaseBinding = DatabaseBinding !String !String
  deriving (Eq, Show)

databaseFixture :: String -> Either String DatabaseFixture
databaseFixture nonce
  | length nonce == 32
      && all (\character -> isDigit character || isAsciiLower character && character <= 'f') nonce =
      Right (DatabaseFixture ("phase06_" ++ nonce) ("persistent-sql-" ++ nonce))
  | otherwise = Left "the SQL fixture identity is invalid"

seedDatabaseFixture :: Kubectl -> DatabaseFixture -> IO (Either String DatabaseBinding)
seedDatabaseFixture kube fixture = runExceptT $ do
  binding <- observeDatabaseBinding kube
  executeFixture
    kube
    fixture
    binding
    [ "BEGIN;"
    , "CREATE TABLE public.:\"fixture\" (payload TEXT PRIMARY KEY);"
    , "INSERT INTO public.:\"fixture\" VALUES (:'marker');"
    , "COMMIT;"
    , "SELECT 'fixture-committed:' || (count(*) = 1 AND bool_and(payload = :'marker'))::text FROM public.:\"fixture\";"
    ]
    ["fixture-committed:true"]
  pure binding

verifyDatabaseFixture :: Kubectl -> DatabaseFixture -> DatabaseBinding -> IO (Either String ())
verifyDatabaseFixture kube fixture (DatabaseBinding _ beforeUid) = runExceptT $ do
  after@(DatabaseBinding _ afterUid) <- observeDatabaseBinding kube
  unless (afterUid /= beforeUid) (throwE "the SQL read-back still used the original Pod")
  executeFixture
    kube
    fixture
    after
    [ "SELECT 'fixture-retained:' || (count(*) = 1 AND bool_and(payload = :'marker'))::text FROM public.:\"fixture\";"
    , "SELECT 'realm-retained:' || (count(*) = 1)::text FROM kc.realm WHERE name = 'prodbox';"
    ]
    ["fixture-retained:true", "realm-retained:true"]

retireDatabaseFixture :: Kubectl -> DatabaseFixture -> IO (Either String ())
retireDatabaseFixture kube fixture = runExceptT $ do
  binding <- observeDatabaseBinding kube
  executeFixture
    kube
    fixture
    binding
    [ "BEGIN;"
    , "SELECT (to_regclass('public.' || :'fixture') IS NOT NULL) AS fixture_exists \\gset"
    , "\\if :fixture_exists"
    , "  LOCK TABLE public.:\"fixture\" IN ACCESS EXCLUSIVE MODE;"
    , "  SELECT (count(*) = 1 AND bool_and(payload = :'marker')) AS exact_fixture FROM public.:\"fixture\" \\gset"
    , "  \\if :exact_fixture"
    , "    DROP TABLE public.:\"fixture\";"
    , "  \\else"
    , "    ROLLBACK;"
    , "    \\quit"
    , "  \\endif"
    , "\\endif"
    , "COMMIT;"
    , "SELECT 'fixture-absent:' || (to_regclass('public.' || :'fixture') IS NULL)::text;"
    ]
    ["fixture-absent:true"]

executeFixture
  :: Kubectl -> DatabaseFixture -> DatabaseBinding -> [String] -> [String] -> ExceptT String IO ()
executeFixture kube (DatabaseFixture key marker) (DatabaseBinding pod expected) commands assertions = do
  result <-
    kubeResult
      kube
      [ "--namespace"
      , "keycloak"
      , "exec"
      , "--stdin"
      , pod
      , "--container"
      , "database"
      , "--"
      , "psql"
      , "-X"
      , "-A"
      , "-t"
      , "-v"
      , "ON_ERROR_STOP=1"
      , "-v"
      , "fixture=" ++ key
      , "-v"
      , "marker=" ++ marker
      , "-U"
      , "postgres"
      , "-d"
      , "kc"
      ]
      (BS8.pack (unlines commands))
  unless (all (`elem` lines result) assertions) (throwE "the exact SQL fixture assertion failed")
  observedUid <-
    kubeResult
      kube
      ["--namespace", "keycloak", "get", "pod", pod, "-o", "jsonpath={.metadata.uid}"]
      BS.empty
  unless (observedUid == expected) (throwE "the SQL Pod identity changed during observation")

observeDatabaseBinding :: Kubectl -> ExceptT String IO DatabaseBinding
observeDatabaseBinding kube = do
  readyPrimary <-
    observeJson
      kube
      [ "--namespace"
      , "keycloak"
      , "get"
      , "pods"
      , "-l"
      , "postgres-operator.crunchydata.com/cluster=kc,postgres-operator.crunchydata.com/role=primary"
      ]
      (parseList primaryBinding)
  claims <- observeJson kube ["--namespace", "keycloak", "get", "pvc"] (parseList claimBinding)
  volumes <- observesStorage
  case (readyPrimary, sortOn fst claims, sortOn (\(name, _, _) -> name) volumes) of
    ( [primary]
      , [("postgres-data", dataClaim), ("postgres-repo", repoClaim)]
      , [ ("postgres-data", "/var/lib/prodbox/postgres/data", volumeDataClaim)
          , ("postgres-repo", "/var/lib/prodbox/postgres/repo", volumeRepoClaim)
          ]
      )
        | dataClaim == volumeDataClaim && repoClaim == volumeRepoClaim -> pure primary
    _ -> throwE "the exact PostgreSQL primary and storage claims were unavailable"
 where
  observesStorage = observeJson kube ["get", "pv", "postgres-data", "postgres-repo"] (parseList volumeBinding)

observeJson :: Kubectl -> [String] -> (Value -> Parser result) -> ExceptT String IO result
observeJson kube arguments parse = do
  output <- kubeResult kube (arguments ++ ["-o", "json"]) BS.empty
  case eitherDecodeStrict' (BS8.pack output) >>= parseEither parse of
    Left _ -> throwE "a scoped PostgreSQL Kubernetes observation was invalid"
    Right value -> pure value

kubeResult :: Kubectl -> [String] -> BS.ByteString -> ExceptT String IO String
kubeResult kube arguments input = ExceptT $ do
  result <- kube arguments input
  pure $ case result of
    Right (0, output, _) -> Right output
    _ -> Left "the scoped PostgreSQL Kubernetes observation was unobservable"

parseList :: (Value -> Parser result) -> Value -> Parser [result]
parseList parse = withObject "Kubernetes list" (\document -> document .: "items" >>= traverse parse)

primaryBinding :: Value -> Parser DatabaseBinding
primaryBinding = withObject "PostgreSQL primary Pod" $ \pod -> do
  identity <- pod .: "metadata"
  namespace <- identity .: "namespace"
  name <- identity .: "name"
  uid <- identity .: "uid"
  deletion <- identity .:? "deletionTimestamp"
  status <- pod .: "status"
  conditions <- (status .: "conditions" :: Parser [Value]) >>= traverse parseCondition
  unless
    ( namespace == ("keycloak" :: Text.Text)
        && not (null name)
        && not (null uid)
        && deletion == (Nothing :: Maybe Text.Text)
        && ("Ready", "True") `elem` conditions
    )
    $ fail "the selected PostgreSQL Pod was not Ready"
  pure (DatabaseBinding name uid)
 where
  parseCondition =
    withObject "Pod condition" (\object -> (,) <$> object .: "type" <*> object .: "status")
      :: Value -> Parser (Text.Text, Text.Text)

claimBinding :: Value -> Parser (Text.Text, Text.Text)
claimBinding = withObject "PostgreSQL persistent claim" $ \claim -> do
  metadata <- claim .: "metadata"
  namespace <- metadata .: "namespace"
  uid <- metadata .: "uid"
  status <- claim .: "status"
  phase <- status .: "phase"
  spec <- claim .: "spec"
  volume <- spec .: "volumeName"
  unless
    (namespace == ("keycloak" :: Text.Text) && phase == ("Bound" :: Text.Text) && not (Text.null uid))
    $ fail "the PostgreSQL claim was not bound"
  pure (volume, uid)

volumeBinding :: Value -> Parser (Text.Text, Text.Text, Text.Text)
volumeBinding = withObject "PostgreSQL persistent volume" $ \volume -> do
  metadata <- volume .: "metadata"
  name <- metadata .: "name"
  spec <- volume .: "spec"
  reclaim <- spec .: "persistentVolumeReclaimPolicy"
  hostPath <- spec .: "hostPath"
  path <- hostPath .: "path"
  claim <- spec .: "claimRef"
  ns <- claim .: "namespace"
  uid <- claim .: "uid"
  unless
    (ns == ("keycloak" :: Text.Text) && reclaim == ("Retain" :: Text.Text) && not (Text.null uid))
    $ fail "the PostgreSQL volume did not retain the exact namespace claim"
  pure (name, path, uid)
