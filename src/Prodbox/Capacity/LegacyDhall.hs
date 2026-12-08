{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

module Prodbox.Capacity.LegacyDhall
  ( PlatformPlanLocation (..)
  , DhallFileProjection (..)
  , decodeDhallWithLegacyPlatformDemand
  , decodeDhallFileWithLegacyPlatformDemand
  , decodeDhallSourceWithLegacyPlatformDemand
  , decodeProjectParametersFileWithLegacyPlatformDemand
  , decodeDhallFileProjection
  , decodeDhallSourceProjection
  , decodeDhallRecordFieldFromSource
  , decodeDhallProjectedRecordFieldFromSource
  , matchesRetainedAwsEncoding
  )
where

import Control.Exception (SomeAsyncException, SomeException, fromException, toException, tryJust)
import Data.Functor.Identity (Identity (..))
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.IO qualified as TextIO
import Data.Void (Void)
import Dhall qualified
import Dhall.Core qualified as Core
import Dhall.Map qualified as DhallMap
import Dhall.Src (Src)
import GHC.Generics (Generic)
import Prodbox.Capacity.Config (ResourceVector, WorkloadResourceProfile)
import Prodbox.Config.SelectedDhall (validateSelectedDhallSource)
import Prodbox.Settings.SecretRef (SecretRef (SecretRefVault))
import System.Directory (makeAbsolute)
import System.FilePath (takeDirectory)
import System.IO (IOMode (ReadMode), hSetEncoding, utf8, withFile)

data PlatformPlanLocation = ProjectParameters | StandaloneParameters
  deriving (Eq, Show)

data DhallFileProjection
  = CompleteDocument
  | ParametersFromProject
  | ContextCoordinates
  | ContextFromProject
  deriving (Eq, Show)

data LegacyResourcePlan
  = LegacyResourcePlan
      !ResourceVector
      !ResourceVector
      !ResourceVector
      ![WorkloadResourceProfile]

legacyResourcePlanDecoder :: Dhall.Decoder LegacyResourcePlan
legacyResourcePlanDecoder =
  Dhall.record
    ( LegacyResourcePlan
        <$> Dhall.field "host_capacity" Dhall.auto
        <*> Dhall.field "rke2_reserved" Dhall.auto
        <*> Dhall.field "eviction_floor" Dhall.auto
        <*> Dhall.field "workload_profiles" Dhall.auto
    )

-- A legacy omission gains an explicit non-authorizing Nothing in memory.
-- Exact old-record decoding prevents this path from replacing a present bad
-- declaration. Neither decode changes the file or mints a capacity proof.
decodeDhallWithLegacyPlatformDemand
  :: Dhall.Decoder value
  -> PlatformPlanLocation
  -> Text
  -> IO (Either SomeException value)
decodeDhallWithLegacyPlatformDemand = decodeWithSettings Dhall.defaultInputSettings

decodeWithSettings
  :: Dhall.InputSettings
  -> Dhall.Decoder value
  -> PlatformPlanLocation
  -> Text
  -> IO (Either SomeException value)
decodeWithSettings settings decoder location expression = do
  current <- trySynchronous (Dhall.inputWithSettings settings decoder expression)
  case current of
    Right value -> pure (Right value)
    Left originalError -> do
      regionOnly <- projectLegacyAwsRegion settings location expression
      case regionOnly of
        Left refusal -> pure (Left refusal)
        Right Nothing -> decodeLegacyPlatformDemand originalError expression
        Right (Just projected) -> do
          migrated <- trySynchronous (Dhall.inputWithSettings settings decoder projected)
          either (`decodeLegacyPlatformDemand` projected) (pure . Right) migrated
 where
  decodeLegacyPlatformDemand originalError source = do
    legacy <-
      trySynchronous
        (Dhall.inputWithSettings settings legacyResourcePlanDecoder (legacyProjection location source))
    case legacy of
      Left _ -> pure (Left originalError)
      Right _ -> do
        migrated <-
          trySynchronous (Dhall.inputWithSettings settings decoder (withExplicitMissing location source))
        pure $ case migrated of
          Left _ -> Left originalError
          Right value -> Right value

-- Retained documents may carry the original exact aws record. Verify that
-- its three retired fields are Vault coordinates, then project only the
-- authored region from the resolved value. The coordinates are never
-- interpreted and malformed retired fields never enter a decode diagnostic.
-- LEGACY-ESCAPE[retained-aws-region-projection]: Phase 10 retires the input
-- shape after completing original-install migration.
projectLegacyAwsRegion
  :: Dhall.InputSettings
  -> PlatformPlanLocation
  -> Text
  -> IO (Either SomeException (Maybe Text))
projectLegacyAwsRegion settings location source = do
  loaded <- trySynchronous (Dhall.inputExprWithSettings settings source)
  case loaded of
    Right expression -> fmap (fmap (fmap Core.pretty)) (projectShape (Core.normalize expression))
    Left _ -> pure (Right Nothing)
 where
  projectShape expression = case location of
    ProjectParameters -> projectField "parameters" projectParameters expression
    StandaloneParameters -> projectParameters expression

  projectParameters = projectField "aws" projectAwsRecord

  projectAwsRecord expression = do
    inspected <- inspectRetainedAwsRecord expression
    pure $ do
      legacy <- inspected
      traverse (const (onlyRegion expression)) legacy

  onlyRegion expression = case expression of
    Core.RecordLit fields
      | Just value <- DhallMap.lookup "region" fields ->
          Right (Core.RecordLit (DhallMap.fromList [("region", value)]))
    _ -> Left (legacyAwsRegionRefusal "aws.region")

-- An already digest-bound in-force projection can still be read if its exact
-- bytes are the retired canonical encoding of the independently decoded
-- current parameters. Reconstitute just the old record to check those bytes.
matchesRetainedAwsEncoding :: Core.Expr Src Void -> Text -> IO Bool
matchesRetainedAwsEncoding _ supplied | Left _ <- validateSelectedDhallSource supplied = pure False
matchesRetainedAwsEncoding current supplied = do
  loaded <- trySynchronous (Dhall.inputExpr supplied)
  case loaded of
    Right expression -> do
      inspected <- inspectRetainedAwsRecordField (Core.normalize expression)
      case inspected of
        Right (Just retained) -> do
          reconstructed <-
            projectField "aws" (pure . Right . restoreSameRegion retained) current
          pure $ case reconstructed of
            Right (Just value) -> Core.pretty value <> "\n" == supplied
            _ -> False
        _ -> pure False
    Left _ -> pure False
 where
  inspectRetainedAwsRecordField expression = case expression of
    Core.RecordLit fields
      | Just field <- DhallMap.lookup "aws" fields ->
          inspectRetainedAwsRecord (Core.recordFieldValue field)
    _ -> pure (Right Nothing)
  restoreSameRegion retained expression = case expression of
    Core.RecordLit fields
      | Just currentRegion <- DhallMap.lookup "region" fields
      , Core.recordFieldValue currentRegion == Core.denote (Dhall.embed Dhall.inject (region retained)) ->
          Just (Core.denote (Dhall.embed Dhall.inject retained))
    _ -> Nothing

inspectRetainedAwsRecord
  :: Core.Expr Src Void -> IO (Either SomeException (Maybe RetainedAwsRegionRecord))
inspectRetainedAwsRecord expression = case expression of
  Core.RecordLit fields
    | any (`elem` DhallMap.keys fields) retiredAwsFields -> do
        decoded <- trySynchronous (Dhall.input Dhall.auto (Core.pretty expression))
        pure $ case decoded of
          Left _ -> Left (legacyAwsRegionRefusal "aws credential fields")
          Right record -> do
            requireVault "aws.access_key_id" (access_key_id record)
            requireVault "aws.secret_access_key" (secret_access_key record)
            mapM_ (requireVault "aws.session_token") (session_token record)
            Right (Just record)
  _ -> pure (Right Nothing)
 where
  requireVault field ref = case ref of
    SecretRefVault _ -> Right ()
    _ -> Left (legacyAwsRegionRefusal field)

projectField
  :: Text
  -> (Core.Expr Src Void -> IO (Either SomeException (Maybe (Core.Expr Src Void))))
  -> Core.Expr Src Void
  -> IO (Either SomeException (Maybe (Core.Expr Src Void)))
projectField fieldName project expression = case expression of
  Core.RecordLit fields -> case DhallMap.lookup fieldName fields of
    Nothing -> pure (Right Nothing)
    Just field -> do
      projected <- project (Core.recordFieldValue field)
      let replace replacement =
            Core.RecordLit . DhallMap.fromList $
              [ (name, if name == fieldName then original {Core.recordFieldValue = replacement} else original)
              | (name, original) <- DhallMap.toList fields
              ]
      pure (fmap (fmap replace) projected)
  _ -> pure (Right Nothing)

data RetainedAwsRegionRecord = RetainedAwsRegionRecord
  { access_key_id :: SecretRef
  , secret_access_key :: SecretRef
  , session_token :: Maybe SecretRef
  , region :: Text
  }
  deriving (Generic, Dhall.FromDhall, Dhall.ToDhall)

retiredAwsFields :: [Text]
retiredAwsFields = ["access_key_id", "secret_access_key", "session_token"]

legacyAwsRegionRefusal :: String -> SomeException
legacyAwsRegionRefusal field =
  toException
    (userError ("Retained " ++ field ++ " must have the original SecretRef.Vault coordinate shape."))

decodeDhallFileWithLegacyPlatformDemand
  :: Dhall.Decoder value
  -> PlatformPlanLocation
  -> FilePath
  -> IO (Either SomeException value)
decodeDhallFileWithLegacyPlatformDemand decoder location path =
  withFileInput path $ \settings source -> decodeWithSettings settings decoder location source

-- Host publication decodes the exact descriptor-opened source snapshot rather
-- than reopening a path that may have changed. Relative imports keep their
-- original directory and diagnostic source name.
decodeDhallSourceWithLegacyPlatformDemand
  :: Dhall.Decoder value
  -> PlatformPlanLocation
  -> FilePath
  -> Text
  -> IO (Either SomeException value)
decodeDhallSourceWithLegacyPlatformDemand decoder location path source = do
  absolute <- trySynchronous (makeAbsolute path)
  case absolute of
    Left failure -> pure (Left failure)
    Right absolutePath -> decodeWithSettings (fileInputSettings absolutePath) decoder location source

decodeProjectParametersFileWithLegacyPlatformDemand
  :: Dhall.Decoder value -> FilePath -> IO (Either SomeException value)
decodeProjectParametersFileWithLegacyPlatformDemand decoder path =
  withFileInput path $ \settings source ->
    decodeWithSettings
      settings
      decoder
      StandaloneParameters
      (projectSource ParametersFromProject source)

decodeDhallFileProjection
  :: Dhall.Decoder value -> DhallFileProjection -> FilePath -> IO (Either SomeException value)
decodeDhallFileProjection decoder projection path =
  withFileInput path $ \settings source ->
    trySynchronous (Dhall.inputWithSettings settings decoder (projectSource projection source))

decodeDhallSourceProjection
  :: Dhall.Decoder value -> DhallFileProjection -> FilePath -> Text -> IO (Either SomeException value)
decodeDhallSourceProjection decoder projection path source = do
  absolute <- trySynchronous (makeAbsolute path)
  case absolute of
    Left failure -> pure (Left failure)
    Right absolutePath ->
      trySynchronous
        (Dhall.inputWithSettings (fileInputSettings absolutePath) decoder (projectSource projection source))

-- | Resolve the supplied snapshot once, then inspect its normalized record
-- keys and decode one field from that same resolved value. This does not
-- reopen the selected top-level file or resolve its imports a second time.
decodeDhallRecordFieldFromSource
  :: Dhall.Decoder value
  -> Text
  -> FilePath
  -> Text
  -> IO (Either SomeException (Maybe ([Text], Maybe value)))
decodeDhallRecordFieldFromSource decoder = decodeDhallRecordFieldWith id decoder

-- | Select named fields of a nested record before decoding. Required field
-- validation remains with the caller's decoder.
decodeDhallProjectedRecordFieldFromSource
  :: Dhall.Decoder value
  -> [Text]
  -> Text
  -> FilePath
  -> Text
  -> IO (Either SomeException (Maybe ([Text], Maybe value)))
decodeDhallProjectedRecordFieldFromSource decoder wanted = decodeDhallRecordFieldWith project decoder
 where
  project expression = case expression of
    Core.RecordLit fields ->
      Core.RecordLit (DhallMap.fromList (filter ((`elem` wanted) . fst) (DhallMap.toList fields)))
    other -> other

decodeDhallRecordFieldWith
  :: (Core.Expr Src Void -> Core.Expr Src Void)
  -> Dhall.Decoder value
  -> Text
  -> FilePath
  -> Text
  -> IO (Either SomeException (Maybe ([Text], Maybe value)))
decodeDhallRecordFieldWith project decoder fieldName path source = do
  absolute <- trySynchronous (makeAbsolute path)
  case absolute of
    Left failure -> pure (Left failure)
    Right absolutePath -> trySynchronous $ do
      expression <- Dhall.inputExprWithSettings (fileInputSettings absolutePath) source
      case Core.normalize expression of
        Core.RecordLit fields -> do
          decoded <- case DhallMap.lookup fieldName fields of
            Nothing -> pure Nothing
            Just field -> do
              result <- trySynchronous (Dhall.input decoder (Core.pretty (project (Core.recordFieldValue field))))
              pure (either (const Nothing) Just result)
          pure (Just (DhallMap.keys fields, decoded))
        _ -> pure Nothing

-- Paths remain filesystem values. Parsing retains the file's source name and
-- relative-import directory, including spaces and quoted path components.
withFileInput
  :: FilePath
  -> (Dhall.InputSettings -> Text -> IO (Either SomeException value))
  -> IO (Either SomeException value)
withFileInput path action = do
  loaded <- trySynchronous $ do
    absolutePath <- makeAbsolute path
    source <- withFile absolutePath ReadMode $ \handle -> do
      hSetEncoding handle utf8
      TextIO.hGetContents handle
    pure (absolutePath, source)
  case loaded of
    Left failure -> pure (Left failure)
    Right (absolutePath, source) -> do
      action (fileInputSettings absolutePath) source

fileInputSettings :: FilePath -> Dhall.InputSettings
fileInputSettings absolutePath =
  let directorySettings =
        runIdentity
          (Dhall.rootDirectory (const (Identity (takeDirectory absolutePath))) Dhall.defaultInputSettings)
   in runIdentity (Dhall.sourceName (const (Identity absolutePath)) directorySettings)

projectSource :: DhallFileProjection -> Text -> Text
projectSource projection source = case projection of
  CompleteDocument -> source
  ParametersFromProject -> parenthesize source <> ".parameters"
  ContextFromProject -> parenthesize source <> ".context"
  ContextCoordinates ->
    "let context = "
      <> parenthesize source
      <> ".context in context.{ cluster_id, vault_address, minio_endpoint, rpc_registration }"

parenthesize :: Text -> Text
parenthesize source = "(\n" <> source <> "\n)"

trySynchronous :: IO value -> IO (Either SomeException value)
trySynchronous = tryJust synchronous
 where
  synchronous failure = case fromException failure :: Maybe SomeAsyncException of
    Just _ -> Nothing
    Nothing -> Just failure

legacyProjection :: PlatformPlanLocation -> Text -> Text
legacyProjection location expression =
  parenthesize expression <> "." <> case location of
    ProjectParameters -> "parameters.capacity.resource_plan"
    StandaloneParameters -> "capacity.resource_plan"

withExplicitMissing :: PlatformPlanLocation -> Text -> Text
withExplicitMissing location expression =
  Text.unlines
    ( [ "let legacy = " <> expression
      , "let RV = { milli_cpu : Natural, memory_mib : Natural, ephemeral_storage_mib : Natural, durable_storage_mib : Natural }"
      ]
        ++ case location of
          ProjectParameters ->
            [ "in legacy // { parameters = legacy.parameters // { capacity = legacy.parameters.capacity // { resource_plan = legacy.parameters.capacity.resource_plan // { platform_scheduler_requests = None RV } } } }"
            ]
          StandaloneParameters ->
            [ "in legacy // { capacity = legacy.capacity // { resource_plan = legacy.capacity.resource_plan // { platform_scheduler_requests = None RV } } }"
            ]
    )
