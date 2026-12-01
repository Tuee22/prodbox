{-# LANGUAGE OverloadedStrings #-}

-- | The retained-kind management plane's Vault Pod, as one pure value shared by
-- the host's service reconcile and the Bootstrap Broker's audited
-- ambiguous-initialization reset. In this topology Vault is a bare Pod on a
-- hostPath directory, not a StatefulSet over a PVC, so nothing but this
-- builder can recreate it after the reset effect removes it; two spellings
-- would let the recreated Pod drift from the one the host applied.
module Prodbox.Bootstrap.VaultManagementPod
  ( vaultReference
  , vaultDigest
  , vaultTagged
  , vaultManagementPodName
  , vaultManagementDataHostPath
  , vaultManagementPodManifest
  ) where

import Data.Aeson (Value, object, (.=))
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Control.ManagementPolicy (managementNamespace)

vaultReference, vaultDigest, vaultTagged :: String
vaultReference = "docker.io/hashicorp/vault"
vaultDigest = "sha256:8f1ba670da547c6af67be55609bd285c3ee3d8b73f88021adbfc43c82ca409e8"
vaultTagged = vaultReference ++ ":1.18.3"

vaultManagementPodName :: Text
vaultManagementPodName = "vault"

-- | The node-local directory that holds Vault's file storage. It is the
-- retained storage whose identity an audited reset binds to.
vaultManagementDataHostPath :: Text
vaultManagementDataHostPath = "/var/lib/prodbox/vault-data"

vaultManagementPodManifest :: Value
vaultManagementPodManifest =
  object
    [ "apiVersion" .= ("v1" :: Text)
    , "kind" .= ("Pod" :: Text)
    , "metadata"
        .= object
          [ "name" .= vaultManagementPodName
          , "namespace" .= Text.pack managementNamespace
          , "labels"
              .= object
                [ "prodbox.io/plane" .= ("management" :: Text)
                , "app" .= ("vault" :: Text)
                ]
          ]
    , "spec"
        .= object
          [ "serviceAccountName" .= ("vault" :: Text)
          , "securityContext" .= object ["runAsUser" .= (1000 :: Int), "runAsGroup" .= (1000 :: Int)]
          , "containers"
              .= [ object
                     [ "name" .= ("vault" :: Text)
                     , "image" .= Text.pack vaultTagged
                     , "imagePullPolicy" .= ("Never" :: Text)
                     , "command" .= (["vault", "server", "-config=/vault/config/vault.hcl"] :: [Text])
                     , "resources"
                         .= object
                           [ "requests" .= object ["cpu" .= ("100m" :: Text), "memory" .= ("128Mi" :: Text)]
                           , "limits" .= object ["cpu" .= ("1" :: Text), "memory" .= ("512Mi" :: Text)]
                           ]
                     , "env" .= [object ["name" .= ("HOME" :: Text), "value" .= ("/tmp" :: Text)]]
                     , "volumeMounts"
                         .= [ object ["name" .= ("data" :: Text), "mountPath" .= ("/vault/file" :: Text)]
                            , object ["name" .= ("config" :: Text), "mountPath" .= ("/vault/config" :: Text)]
                            ]
                     , "readinessProbe"
                         .= object
                           [ "httpGet"
                               .= object
                                 [ "path" .= ("/v1/sys/health?standbyok=true&sealedcode=204&uninitcode=204" :: Text)
                                 , "port" .= (8200 :: Int)
                                 ]
                           , "periodSeconds" .= (2 :: Int)
                           ]
                     ]
                 ]
          , "volumes"
              .= [ object
                     [ "name" .= ("data" :: Text)
                     , "hostPath" .= object ["path" .= vaultManagementDataHostPath, "type" .= ("Directory" :: Text)]
                     ]
                 , object ["name" .= ("config" :: Text), "configMap" .= object ["name" .= ("vault-config" :: Text)]]
                 ]
          ]
    ]
