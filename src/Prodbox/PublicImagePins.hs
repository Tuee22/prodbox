-- | Immutable digests for the public images the canonical local platform pulls
-- (phase 6 task P06-T02). The mirror list in "Prodbox.ContainerImage" names tags,
-- which a registry can re-point; these digests are the manifest-list digests
-- observed from each primary source on 2026-11-27 and retained in
-- @.build/phase6-image-audit-20261127.log@. A pin is a claim about that source at
-- that time, not a statement that the image is trustworthy or still published:
-- re-measure before changing one, and treat a source that stops resolving as the
-- reason the local image store exists, not as a reason to unpin.
module Prodbox.PublicImagePins
  ( publicImagePins
  , publicImagePinFor
  , isImageDigest
  ) where

import Data.Char (isHexDigit)
import Data.List (isPrefixOf)

-- | @(primary source reference, manifest digest)@, keyed by the rendered
-- @registry/repository:tag@ form that "Prodbox.ContainerImage" uses.
publicImagePins :: [(String, String)]
publicImagePins =
  [
    ( "docker.io/percona/percona-postgresql-operator:2.9.0"
    , "sha256:18a9ccd287edd48f5caaed0ce93fe96b44829920df2d836c2d7817b5c9975a77"
    )
  ,
    ( "docker.io/percona/percona-distribution-postgresql:17.9-1"
    , "sha256:bfe072031eab446e4768a94136d00e68cec5e4d75368b92999ee9620e36450f3"
    )
  ,
    ( "docker.io/percona/percona-pgbackrest:2.58.0-1"
    , "sha256:4f0591d73c2e048f808e2b22821e023cf759bc88300e9130b1462b8c5d5df725"
    )
  ,
    ( "docker.io/percona/percona-pgbouncer:1.25.1-1"
    , "sha256:cc9968bdb4997ef379c368364ff952a7fbe240c23c95d6580e7db4d34932464e"
    )
  ,
    ( "ghcr.io/coder/code-server:4.98.2"
    , "sha256:9ed588a05d4e81aa464e753a409bc3b2b93267323d1c3975fbddf6f9aef84c26"
    )
  ,
    ( "quay.io/keycloak/keycloak:26.0.0"
    , "sha256:db0d0f2c2eee8618a37a50e04affb69823e56687b4d1b676a847a4b85de62178"
    )
  ,
    ( "docker.io/curlimages/curl:8.11.0"
    , "sha256:83a505ba2ba62f208ed6e410c268b7b9aa48f0f7b403c8108b9773b44199dbba"
    )
  ,
    ( "docker.io/library/redis:7.4.2"
    , "sha256:fbdbaea47b9ae4ecc2082ecdb4e1cea81e32176ffb1dcf643d422ad07427e5d9"
    )
  ,
    ( "docker.io/apachepulsar/pulsar:4.0.2"
    , "sha256:8c0729055f56a8e30dec5d3cc7f85bd1aea9485858e95da57b96b9e43833b910"
    )
  ,
    ( "quay.io/metallb/controller:v0.14.9"
    , "sha256:86261567e5ff03978893bf03ea865275283ad1e3f0f20dd342ed501b651fdf78"
    )
  ,
    ( "quay.io/metallb/speaker:v0.14.9"
    , "sha256:b09a1dfcf330938950b65115cd58f6989108c0c21d3c096040e7fe9a25a92993"
    )
  ,
    ( "quay.io/frrouting/frr:9.1.0"
    , "sha256:f310c2ebb3827fa03b9674ee05e70a7d5eef2123bcc3b475eb2ef14dafcb52b4"
    )
  ,
    ( "quay.io/brancz/kube-rbac-proxy:v0.12.0"
    , "sha256:12b82e47da1a2f5094966d4239811a5ae5c37b47e4224b1b35e57a7f02edd57a"
    )
  ,
    ( "quay.io/jetstack/cert-manager-controller:v1.17.1"
    , "sha256:9339837eaaa7852509fa4c89c12543721d79d7facf57f29adec7c96fffe408d6"
    )
  ,
    ( "quay.io/jetstack/cert-manager-webhook:v1.17.1"
    , "sha256:2933ec670a99524a6860f641ef3720289d784b0bef35bd0b74fc3eb093e71596"
    )
  ,
    ( "quay.io/jetstack/cert-manager-cainjector:v1.17.1"
    , "sha256:a8319ee78e94abb11c4fe0b35197a57848ae7eec6c526e369187dc57b2961116"
    )
  ,
    ( "quay.io/jetstack/cert-manager-acmesolver:v1.17.1"
    , "sha256:a076f72f33a22dfd3a23727f1e1a069817819406b39e5b0fd9cb97d3338cb8d8"
    )
  ,
    ( "quay.io/jetstack/cert-manager-startupapicheck:v1.17.1"
    , "sha256:ac8ef0a934ae456d10d2ff5ee492b0a816bf55752f61354bde1739054c2c2c68"
    )
  ,
    ( "docker.io/library/registry:2"
    , "sha256:a3d8aaa63ed8681a604f1dea0aa03f100d5895b6a58ace528858a7b332415373"
    )
  ,
    ( "docker.io/envoyproxy/gateway:v1.7.2"
    , "sha256:62b7313374dde9e3db69896a37b424593a1b70210cfcd04e3535761684308a19"
    )
  ,
    ( "docker.io/envoyproxy/envoy:distroless-v1.37.0"
    , "sha256:92fdb97b9fdb47da82fbe3651b83bd1419e544966d264632af4864004652685f"
    )
  ]

publicImagePinFor :: String -> Maybe String
publicImagePinFor source = lookup source publicImagePins

-- | A well-formed @sha256:@ digest: exactly 64 lowercase hexadecimal digits.
isImageDigest :: String -> Bool
isImageDigest digest =
  "sha256:" `isPrefixOf` digest && length hex == 64 && all isLowerHex hex
 where
  hex = drop 7 digest
  isLowerHex c = isHexDigit c && c `notElem` ['A' .. 'F']
