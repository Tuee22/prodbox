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
  , withVerifiedProviderIamProgram
  ) where

import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Aws.CredentialHandle (BaseCredentialHandle, baseCredentialHandleFromSettings)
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
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( CredentialIamParameters
  , credentialIamParametersProgram
  , credentialIamParametersProviderAccount
  , credentialIamParametersRegion
  )
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam
  ( CredentialIamProgram
  , credentialIamProgramPrincipal
  , credentialIamProgramRoleName
  )
import Prodbox.Settings (Credentials (region))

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
observeProviderIam :: Credentials -> CredentialIamParameters -> IO (Either String ProviderIamState)
observeProviderIam credentials parameters =
  withVerifiedProviderIamProgram credentials parameters observeProgram
 where
  observeProgram handle _ program =
    case credentialIamProgramRoleName program of
      Nothing -> pure (Left "the recorded Provider IAM program has no role")
      Just roleName -> do
        let client = newIamClient handle httpSend
            principal = credentialIamProgramPrincipal program
        user <- observeUser client principal
        role <- observeRole client roleName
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
  rolePresent observed = case observed of
    IamRoleAbsent -> False
    _ -> True

-- | Bind the observer to the account and region in the recorded IAM program
-- before querying the principal by name.
withVerifiedProviderIamProgram
  :: Credentials
  -> CredentialIamParameters
  -> (BaseCredentialHandle -> Text -> CredentialIamProgram -> IO (Either String a))
  -> IO (Either String a)
withVerifiedProviderIamProgram credentials parameters query =
  case baseCredentialHandleFromSettings credentials of
    Left failure -> pure (Left ("elevated credential refused: " ++ show failure))
    Right handle -> do
      identity <- NativeSts.getCallerIdentity (NativeSts.newStsClient handle httpSend)
      case identity of
        Left failure -> pure (Left ("STS identity read failed: " ++ show failure))
        Right who
          | Just (NativeSts.callerIdentityAccount who) /= credentialIamParametersProviderAccount parameters
              || region credentials /= credentialIamParametersRegion parameters ->
              pure (Left "the elevated IAM verifier names a different account or region")
          | otherwise -> case credentialIamParametersProgram parameters of
              Left failure -> pure (Left ("the provider IAM program is invalid: " ++ show failure))
              Right program -> query handle (NativeSts.callerIdentityAccount who) program
