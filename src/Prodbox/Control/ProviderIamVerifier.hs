{-# LANGUAGE OverloadedStrings #-}

-- | Independent read-back of the Lifecycle-provider IAM family.
--
-- The Credential Provisioner's own receipt says it revoked; this asks AWS
-- directly, with the elevated credential from the ephemeral ingress and the
-- native IAM client, in process and with nothing placed in an environment or
-- argv, whether the principal, its keys and inline policies and its role still
-- exist. It reads and never mutates.
module Prodbox.Control.ProviderIamVerifier
  ( ProviderIamState (..)
  , providerIamClean
  , renderProviderIamState
  , observeProviderIam
  ) where

import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentials)
import Prodbox.Aws.CredentialHandle (baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.Iam
  ( IamRoleObservation (..)
  , IamUserObservation (..)
  , listAccessKeys
  , listUserInlinePolicies
  , newIamClient
  , observeRole
  , observeUser
  )
import Prodbox.Aws.Native.Sts qualified as NativeSts
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.ControlPlane.ProviderAssumedRoleSession (lifecycleProviderRoleName)
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam
  ( credentialIamProgramPrincipal
  , mkScopedLifecycleProviderIamProgram
  )
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)

-- | What AWS holds for the Lifecycle-provider family right now.
data ProviderIamState = ProviderIamState
  { providerUserPresent :: !Bool
  , providerAccessKeys :: !Int
  , providerInlinePolicies :: ![Text]
  , providerRolePresent :: !Bool
  }
  deriving (Eq, Show)

-- | The family is gone exactly when nothing of it is observed.
providerIamClean :: ProviderIamState -> Bool
providerIamClean state =
  not (providerUserPresent state)
    && providerAccessKeys state == 0
    && null (providerInlinePolicies state)
    && not (providerRolePresent state)

renderProviderIamState :: ProviderIamState -> String
renderProviderIamState state =
  "user "
    ++ (if providerUserPresent state then "present" else "absent")
    ++ ", access keys "
    ++ show (providerAccessKeys state)
    ++ ", inline policies "
    ++ show (map Text.unpack (providerInlinePolicies state))
    ++ ", role "
    ++ (if providerRolePresent state then "present" else "absent")

-- | Ask AWS. Any read that fails is a failure of the verification, never an
-- assumed absence.
observeProviderIam :: FilePath -> IO (Either String ProviderIamState)
observeProviderIam repoRoot = do
  secrets <- loadTestSecrets repoRoot
  admin <- acquireAdminAwsCredentials repoRoot
  case (secrets, admin) of
    (Nothing, _) -> pure (Left "verification needs the test-secrets.dhall fixture")
    (Just (Left refusal), _) -> pure (Left refusal)
    (_, Left refusal) -> pure (Left refusal)
    (Just (Right fixture), Right credentials) ->
      case baseCredentialHandleFromSettings credentials of
        Left failure -> pure (Left ("elevated credential refused: " ++ show failure))
        Right handle -> do
          identity <- NativeSts.getCallerIdentity (NativeSts.newStsClient handle httpSend)
          case identity of
            Left failure -> pure (Left ("STS identity read failed: " ++ show failure))
            Right who ->
              case mkScopedLifecycleProviderIamProgram
                (Text.strip (pulumi_state_backend_region fixture))
                (NativeSts.callerIdentityAccount who)
                lifecycleProviderRoleName
                Nothing of
                Left failure -> pure (Left ("the provider IAM program is invalid: " ++ show failure))
                Right program -> do
                  let client = newIamClient handle httpSend
                      principal = credentialIamProgramPrincipal program
                  user <- observeUser client principal
                  role <- observeRole client lifecycleProviderRoleName
                  case (user, role) of
                    (Left failure, _) -> pure (Left ("read the provider user: " ++ show failure))
                    (_, Left failure) -> pure (Left ("read the provider role: " ++ show failure))
                    (Right IamUserAbsent, Right observedRole) ->
                      pure (Right (ProviderIamState False 0 [] (rolePresent observedRole)))
                    (Right (IamUserPresent _), Right observedRole) -> do
                      keys <- listAccessKeys client principal
                      policies <- listUserInlinePolicies client principal
                      pure $ case (keys, policies) of
                        (Left failure, _) -> Left ("read the provider keys: " ++ show failure)
                        (_, Left failure) -> Left ("read the provider policies: " ++ show failure)
                        (Right ks, Right ps) -> Right (ProviderIamState True (length ks) ps (rolePresent observedRole))
 where
  rolePresent observed = case observed of
    IamRoleAbsent -> False
    _ -> True
