{-# LANGUAGE OverloadedStrings #-}

-- | The files that make up the host's systemd manager and bus router. The
-- profile names where each lives; it does not pin their content, so an ordinary
-- distribution update never invalidates it. These paths describe a provider
-- contract, not aggregate deployment qualification or arbitrary loaded libraries.
module Prodbox.Subprocess.SystemdProviderProfile
  ( ProviderProfile (..)
  , ProviderImage (..)
  , selectProviderProfile
  , providerImagePath
  , providerContractReference
  ) where

import Codec.Serialise (serialise)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.ByteString (ByteString)
import Data.ByteString.Lazy qualified as Lazy
import Data.Text (Text)
import Data.Word (Word8)

data ProviderProfile = ProviderAmd64 | ProviderArm64
  deriving (Bounded, Enum, Eq, Show)

data ProviderImage = ManagerExecutable | ManagerCore | ManagerBus | RouterExecutable | RouterBus
  deriving (Bounded, Enum, Eq, Show)

selectProviderProfile :: String -> String -> Maybe ProviderProfile
selectProviderProfile platform architecture = case (platform, architecture) of
  ("linux", "x86_64") -> Just ProviderAmd64
  ("linux", "aarch64") -> Just ProviderArm64
  _ -> Nothing

providerImagePath :: ProviderProfile -> ProviderImage -> FilePath
providerImagePath profile image = case (profile, image) of
  (ProviderAmd64, ManagerExecutable) -> "/usr/lib/systemd/systemd"
  (ProviderAmd64, ManagerCore) -> "/usr/lib/x86_64-linux-gnu/systemd/libsystemd-core-255.so"
  (ProviderAmd64, ManagerBus) -> "/usr/lib/x86_64-linux-gnu/systemd/libsystemd-shared-255.so"
  (ProviderAmd64, RouterExecutable) -> "/usr/bin/dbus-daemon"
  (ProviderAmd64, RouterBus) -> "/usr/lib/x86_64-linux-gnu/libdbus-1.so.3.32.4"
  (ProviderArm64, ManagerExecutable) -> "/usr/lib/systemd/systemd"
  (ProviderArm64, ManagerCore) -> "/usr/lib/aarch64-linux-gnu/systemd/libsystemd-core-255.so"
  (ProviderArm64, ManagerBus) -> "/usr/lib/aarch64-linux-gnu/systemd/libsystemd-shared-255.so"
  (ProviderArm64, RouterExecutable) -> "/usr/bin/dbus-daemon"
  (ProviderArm64, RouterBus) -> "/usr/lib/aarch64-linux-gnu/libdbus-1.so.3.32.4"

-- Bump this closed policy whenever its normative conditions/program contract
-- change. The image paths and architecture participate, preventing build relabeling.
providerContractReference :: ProviderProfile -> ByteString
providerContractReference profile = SHA256.hash (Lazy.toStrict (serialise policy))
 where
  policy =
    ( "prodbox-native-systemd-provider/1" :: Text
    , fromIntegral (fromEnum profile) :: Word8
    ,
      [ "nonroot-same-uid-zero-permitted-effective-ambient-capabilities" :: Text
      , "same-mount-namespace-selinuxfs-absent-apparmor-unconfined"
      , "root-owned-same-descriptor-images-and-executable-mappings"
      , "systemd-synchronous-same-uid-start-transient"
      , "dbus-disconnect-after-queued-frames-fifo"
      , "pinned-api-owner-reexec-disconnection-and-closing-domain"
      , "prodbox-closed-host-operation-family/1"
      ]
    , [ (fromIntegral (fromEnum role) :: Word8, providerImagePath profile role)
      | role <- [minBound .. maxBound]
      ]
    )
