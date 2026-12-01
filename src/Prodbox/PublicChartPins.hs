-- | Checksums of the public Helm chart archives the canonical local platform
-- installs (phase 6 task P06-T01). A chart is retained locally after its archive
-- checksum matches the pin here, so an install never depends on the chart source
-- being reachable or unchanged. Like the image pins, a row is a claim about that
-- source at the recorded time: re-measure before changing one.
module Prodbox.PublicChartPins
  ( PublicChartPin (..)
  , publicChartPins
  , publicChartPinFor
  , isArchiveChecksum
  ) where

import Data.Char (isHexDigit)

data PublicChartPin = PublicChartPin
  { chartPinReference :: String
  -- ^ The chart reference passed to @helm pull@.
  , chartPinRepository :: Maybe String
  -- ^ The classic chart repository URL, or 'Nothing' for an OCI reference.
  , chartPinVersion :: String
  , chartPinSha256 :: String
  -- ^ SHA-256 of the chart archive (64 lowercase hexadecimal digits).
  }
  deriving (Eq, Show)

-- | Measured 2026-11-27 with @helm pull@ (Helm 4.3.0), with private Helm
-- directories. The cert-manager archive is
-- the single chart layer of the OCI artifact whose manifest digest was
-- @sha256:be0fbcfc39960d0393d6cad446fce654f3e6a8ee5a44bc7d601dda6813f230e0@.
publicChartPins :: [PublicChartPin]
publicChartPins =
  [ PublicChartPin
      "oci://quay.io/jetstack/charts/cert-manager"
      Nothing
      "v1.17.1"
      "48707f6e8937290da96065dc7de8b4f5a95d9707798d4b5a0d560f78c12996f7"
  , PublicChartPin
      "metallb"
      (Just "https://metallb.github.io/metallb")
      "0.14.9"
      "e808428c9047d0c218634bc0f7cc92b8545d4c207470b3b563cfcbb46ab31ae9"
  , PublicChartPin
      "pg-operator"
      (Just "https://percona.github.io/percona-helm-charts/")
      "2.9.0"
      "5010bdf5851d388c1095837bd6bff0e147ed6b963407b80b5c4704894e354cf1"
  , PublicChartPin
      "oci://docker.io/envoyproxy/gateway-helm"
      Nothing
      "v1.7.2"
      "42ad90ab261e58650ba1bfb7965b8b06b2c5ba79a7932418bc8574daab303378"
  ]

publicChartPinFor :: String -> Maybe PublicChartPin
publicChartPinFor reference = case [pin | pin <- publicChartPins, chartPinReference pin == reference] of
  [pin] -> Just pin
  _ -> Nothing

-- | Exactly 64 lowercase hexadecimal digits.
isArchiveChecksum :: String -> Bool
isArchiveChecksum text = length text == 64 && all isLowerHex text
 where
  isLowerHex c = isHexDigit c && c `notElem` ['A' .. 'F']
