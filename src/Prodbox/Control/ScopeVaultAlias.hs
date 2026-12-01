{-# LANGUAGE OverloadedStrings #-}

-- | Make the scope's management Vault answer to the name the one-shot Job
-- workers carry.
--
-- The Credential Provisioner and Target Secret workers address Vault at the
-- fixed name @vault.vault.svc.cluster.local@ on purpose: it is compiled in so a
-- permit cannot redirect a worker's credential to another endpoint. A kind
-- scope runs Vault in the management namespace, so the scope publishes an
-- ExternalName Service under the compiled name that resolves to it. The Job's
-- NetworkPolicy already allows the real destination, so the alias grants no new
-- path.
module Prodbox.Control.ScopeVaultAlias
  ( scopeVaultAliasManifest
  , applyScopeVaultAlias
  ) where

import Data.ByteString.Char8 qualified as ByteString8
import Prodbox.Control.ManagementPolicy (managementNamespace)
import Prodbox.Control.ServiceSupport (runWithEnvironment)

scopeVaultAliasManifest :: String
scopeVaultAliasManifest =
  unlines
    [ "apiVersion: v1"
    , "kind: Namespace"
    , "metadata: {name: vault}"
    , "---"
    , "apiVersion: v1"
    , "kind: Service"
    , "metadata: {name: vault, namespace: vault}"
    , "spec: {type: ExternalName, externalName: vault." ++ managementNamespace ++ ".svc.cluster.local}"
    ]

-- | Apply the alias through a scope-bound kubectl environment.
applyScopeVaultAlias :: [(String, String)] -> IO (Either String ())
applyScopeVaultAlias environment = do
  applied <-
    runWithEnvironment
      (environment ++ [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")])
      60
      "/usr/bin/kubectl"
      ["apply", "-f", "-"]
      (ByteString8.pack scopeVaultAliasManifest)
  pure $ case applied of
    Right (0, _, _) -> Right ()
    Right (code, _, err) -> Left ("vault alias: kubectl apply exit " ++ show code ++ ": " ++ take 300 err)
    Left failure -> Left ("vault alias: " ++ failure)
