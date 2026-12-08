{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Production config payload validation and least-information projection.
module Prodbox.ControlPlane.ConfigPayload
  ( RuntimeConfigProjection (..)
  , productionConfigPayloadCompiler
  )
where

import Codec.Serialise (Serialise, serialise)
import Data.ByteString.Lazy qualified as LazyByteString
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding qualified as TextEncoding
import GHC.Generics (Generic)
import Prodbox.Aws.SigV4 (hexSha256)
import Prodbox.Config.BootstrapProjection (bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Config.LocalPlatformSpec
  ( decodeLocalPlatformSpec
  , localPlatformBootstrap
  , localPlatformCanonical
  )
import Prodbox.ControlPlane.ConfigEndpoint
  ( ConfigPayloadCompiler (..)
  , ConfigProjectionScope (..)
  )
import Prodbox.ControlPlane.Coordinate (AuthorityScope, authorityScopeText)
import Prodbox.Lifecycle.Authority.Config (ConfigSchemaVersion (..))
import Prodbox.Settings (decodeConfigDhallBytes, renderConfigDhall)
import System.Environment (getExecutablePath)
import System.FilePath (takeDirectory)

-- | Standing services receive only a generation-bound public projection here;
-- their exact SecretRef coordinates remain in their dedicated mounted role
-- config.  Operator and harness callers receive canonical ConfigFile bytes so
-- Settings can decode the complete non-secret authoring projection.
data RuntimeConfigProjection = RuntimeConfigProjection
  { runtimeConfigProjectionVersion :: !Word
  , runtimeConfigProjectionScope :: !ConfigProjectionScope
  , runtimeConfigProjectionCanonicalDigest :: !Text
  }
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

productionConfigPayloadCompiler :: AuthorityScope -> ConfigPayloadCompiler IO
productionConfigPayloadCompiler authority =
  ConfigPayloadCompiler
    { compileCanonicalConfig = canonicalize
    , compileConfigProjection = project
    }
 where
  canonicalize schema bytes = case schema of
    ConfigSchemaVersion 1 -> do
      executable <- getExecutablePath
      decoded <- decodeConfigDhallBytes (takeDirectory executable) bytes
      pure $ case decoded of
        Left detail -> Left (Text.pack detail)
        Right config -> Right (TextEncoding.encodeUtf8 (Text.pack (renderConfigDhall config)))
    ConfigSchemaVersion 2 -> case TextEncoding.decodeUtf8' bytes of
      Left _ -> pure (Left "local platform configuration must be UTF-8")
      Right source -> do
        decoded <- decodeLocalPlatformSpec "/run/prodbox/local-platform.dhall" source
        pure $ case decoded of
          Left failure -> Left (Text.pack (show failure))
          Right spec
            | Text.pack (scopeKindName (bootstrapScope (localPlatformBootstrap spec)))
                == authorityScopeText authority ->
                Right (localPlatformCanonical spec)
            | otherwise -> Left "local platform configuration belongs to another Authority scope"
    ConfigSchemaVersion _ -> pure (Right bytes)

  project scope canonicalBytes = case scope of
    ConfigProjectionOperator -> pure (Right canonicalBytes)
    ConfigProjectionTestHarness -> pure (Right canonicalBytes)
    _ ->
      pure
        ( Right
            ( LazyByteString.toStrict
                ( serialise
                    RuntimeConfigProjection
                      { runtimeConfigProjectionVersion = 1
                      , runtimeConfigProjectionScope = scope
                      , runtimeConfigProjectionCanonicalDigest =
                          TextEncoding.decodeUtf8 (hexSha256 canonicalBytes)
                      }
                )
            )
        )
