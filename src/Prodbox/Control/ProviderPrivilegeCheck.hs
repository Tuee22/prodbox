{-# LANGUAGE OverloadedStrings #-}

-- | Independent least-privilege check of the generated Lifecycle-provider
-- family.
--
-- IAM's own evaluator decides, for fixed actions, whether the generated user and
-- its role may do them. The elevated credential from the ephemeral ingress asks
-- (read-only, in process, nothing in an environment or argv), so the generated
-- secret is never needed or touched. Allowed actions must be allowed and the
-- forbidden ones must not be: an action the policy never granted is an implicit
-- deny, and anything but an explicit allow counts as refused.
module Prodbox.Control.ProviderPrivilegeCheck
  ( PrivilegeExpectation (..)
  , PrivilegeProbe (..)
  , PrivilegeResult (..)
  , privilegeProbes
  , probeGroups
  , privilegeHolds
  , renderPrivilegeResult
  , observeProviderPrivileges
  , observeProviderPolicies
  ) where

import Control.Concurrent.Async (concurrently)
import Control.Monad (unless)
import Data.Aeson qualified as Aeson
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (encodeUtf8)
import Prodbox.Aws.Native.Iam
  ( IamRoleObservation (..)
  , IamRolePolicyObservation (..)
  , IamUserPolicyObservation (..)
  , PolicyDecision (..)
  , newIamClient
  , observeRole
  , observeRoleInlinePolicy
  , observeUserInlinePolicy
  , simulatePrincipalPolicy
  )
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.Control.ProviderIamVerifier (withVerifiedProviderIamProgram)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit (CredentialIamParameters)
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam
  ( credentialIamProgramPolicyDocument
  , credentialIamProgramPolicyName
  , credentialIamProgramPrincipal
  , credentialIamProgramRoleName
  , credentialIamProgramRolePolicyDocument
  , credentialIamProgramRolePolicyName
  , credentialIamProgramRoleTrustPolicy
  , trustPoliciesEqual
  )
import Prodbox.Settings (Credentials)

-- | Confirm the exact persisted policies after verifying the operator's
-- account and region against the selected Authority's credential install.
observeProviderPolicies :: Credentials -> CredentialIamParameters -> IO (Either String Aeson.Value)
observeProviderPolicies credentials parameters =
  withVerifiedProviderIamProgram credentials parameters observePolicy
 where
  observePolicy handle account program =
    case ( credentialIamProgramRoleName program
         , credentialIamProgramRolePolicyName program
         , credentialIamProgramRolePolicyDocument program
         , credentialIamProgramRoleTrustPolicy program
         ) of
      (Just role, Just policy, Just expectedRole, Just expectedTrust) -> do
        let client = newIamClient handle httpSend
            user = credentialIamProgramPrincipal program
        (observedUser, (observedRolePolicy, observedRole)) <-
          concurrently
            (observeUserInlinePolicy client user (credentialIamProgramPolicyName program))
            (concurrently (observeRoleInlinePolicy client role policy) (observeRole client role))
        pure $ do
          userRead <- either (const (Left "the provider identity policy is unobservable")) Right observedUser
          roleRead <-
            either (const (Left "the provider role policy is unobservable")) Right observedRolePolicy
          trustRead <- either (const (Left "the provider role is unobservable")) Right observedRole
          case (userRead, roleRead, trustRead) of
            ( IamUserPolicyPresent identityText
              , IamRolePolicyPresent roleText
              , IamRolePresent {iamRoleAssumePolicyDocument = observedTrust}
              ) -> do
                identityPolicy <- matchPolicy identityText (credentialIamProgramPolicyDocument program)
                rolePolicy <- matchPolicy roleText expectedRole
                unless
                  (trustPoliciesEqual observedTrust expectedTrust)
                  (Left "AWS role trust differs from the selected Provider install")
                trustPolicy <- decodePolicy observedTrust
                pure $
                  Aeson.object
                    [ "account" Aeson..= account
                    , "identity" Aeson..= user
                    , "role" Aeson..= role
                    , "identity_policy" Aeson..= identityPolicy
                    , "role_policy" Aeson..= rolePolicy
                    , "role_trust_policy" Aeson..= trustPolicy
                    ]
            _ -> Left "the selected Provider identity or policy is absent"
      _ -> pure (Left "the selected Provider install has no recorded role policy")

  matchPolicy :: Text -> Text -> Either String Aeson.Value
  matchPolicy observed expected = do
    actual <- decodePolicy observed
    bound <- decodePolicy expected
    unless (actual == bound) (Left "AWS policy read-back differs from the selected Provider install")
    pure actual

  decodePolicy =
    either (const (Left "AWS returned an invalid policy document")) Right
      . Aeson.eitherDecodeStrict'
      . encodeUtf8

data PrivilegeExpectation = MustAllow | MustDeny
  deriving (Eq, Show)

data PrivilegeProbe = PrivilegeProbe
  { probePrincipalArn :: !Text
  , probeAction :: !Text
  , probeResource :: !Text
  , probeExpectation :: !PrivilegeExpectation
  }
  deriving (Eq, Show)

data PrivilegeResult = PrivilegeResult
  { resultProbe :: !PrivilegeProbe
  , resultDecision :: !PolicyDecision
  }
  deriving (Eq, Show)

-- | Anything but an explicit allow is a refusal.
privilegeHolds :: PrivilegeExpectation -> PolicyDecision -> Bool
privilegeHolds expectation decision = case expectation of
  MustAllow -> decision == PolicyAllowed
  MustDeny -> decision /= PolicyAllowed

-- | The user may only assume the one provider role; the role may do the
-- registered compute, DNS and role work and nothing about users or keys.
privilegeProbes :: Text -> Text -> Text -> [PrivilegeProbe]
privilegeProbes account userName roleName =
  [ PrivilegeProbe userArn "sts:AssumeRole" roleArn MustAllow
  , PrivilegeProbe userArn "sts:AssumeRole" (rolePrefix <> "some-other-role") MustDeny
  , PrivilegeProbe userArn "iam:CreateUser" "*" MustDeny
  , PrivilegeProbe userArn "ec2:RunInstances" "*" MustDeny
  , PrivilegeProbe userArn "s3:DeleteBucket" "*" MustDeny
  , PrivilegeProbe roleArn "ec2:DescribeInstances" "*" MustAllow
  , PrivilegeProbe roleArn "route53:ListHostedZones" "*" MustAllow
  , PrivilegeProbe roleArn "iam:CreateUser" "*" MustDeny
  , PrivilegeProbe roleArn "iam:CreateAccessKey" "*" MustDeny
  , PrivilegeProbe roleArn "iam:ListUsers" "*" MustDeny
  , PrivilegeProbe roleArn "organizations:DeleteOrganization" "*" MustDeny
  ]
 where
  rolePrefix = "arn:aws:iam::" <> account <> ":role/"
  roleArn = rolePrefix <> roleName
  userArn = "arn:aws:iam::" <> account <> ":user/" <> userName

renderPrivilegeResult :: PrivilegeResult -> String
renderPrivilegeResult (PrivilegeResult probe decision) =
  (if privilegeHolds (probeExpectation probe) decision then "ok" else "VIOLATED")
    ++ " "
    ++ Text.unpack (lastSegment (probePrincipalArn probe))
    ++ " "
    ++ Text.unpack (probeAction probe)
    ++ " on "
    ++ Text.unpack (probeResource probe)
    ++ ": "
    ++ show decision
    ++ " (expected "
    ++ (case probeExpectation probe of MustAllow -> "allowed"; MustDeny -> "not allowed")
    ++ ")"
 where
  lastSegment = Text.takeWhileEnd (/= ':')

-- | Ask IAM. A failed simulation is a failure of the check, never a verdict.
observeProviderPrivileges
  :: Credentials -> CredentialIamParameters -> IO (Either String [PrivilegeResult])
observeProviderPrivileges credentials parameters =
  withVerifiedProviderIamProgram credentials parameters simulateProgram
 where
  simulateProgram handle account program =
    case credentialIamProgramRoleName program of
      Nothing -> pure (Left "the recorded Provider IAM program has no role")
      Just roleName -> do
        let probes = privilegeProbes account (credentialIamProgramPrincipal program) roleName
        decided <- mapM (simulateGroup handle probes) (probeGroups probes)
        pure (concat <$> sequence decided)
  simulateGroup handle probes (principalArn, resource) = do
    let group = [p | p <- probes, probePrincipalArn p == principalArn, probeResource p == resource]
    answer <-
      simulatePrincipalPolicy handle httpSend principalArn resource (map probeAction group)
    pure $ case answer of
      Left failure ->
        Left
          ("simulate " ++ Text.unpack principalArn ++ " on " ++ Text.unpack resource ++ ": " ++ show failure)
      Right decisions ->
        mapM (resultFor decisions) group

  resultFor decisions probe =
    maybe
      (Left ("no decision for " ++ Text.unpack (probeAction probe)))
      (Right . PrivilegeResult probe)
      (lookup (probeAction probe) decisions)

-- | The distinct (principal, resource) pairs, in first-seen order: one
-- simulation call each keeps the request rate low.
probeGroups :: [PrivilegeProbe] -> [(Text, Text)]
probeGroups = foldr keep [] . reverse . map (\p -> (probePrincipalArn p, probeResource p))
 where
  keep pair seen = if pair `elem` seen then seen else seen ++ [pair]
