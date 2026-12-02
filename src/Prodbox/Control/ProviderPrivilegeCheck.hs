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
  ) where

import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentials)
import Prodbox.Aws.CredentialHandle (baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.Iam
  ( PolicyDecision (..)
  , simulatePrincipalPolicy
  )
import Prodbox.Aws.Native.Sts qualified as NativeSts
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.ControlPlane.ProviderAssumedRoleSession (lifecycleProviderRoleName)
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam
  ( credentialIamProgramPrincipal
  , mkScopedLifecycleProviderIamProgram
  )
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)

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
privilegeProbes :: Text -> Text -> [PrivilegeProbe]
privilegeProbes account userName =
  [ PrivilegeProbe userArn "sts:AssumeRole" roleArn MustAllow
  , PrivilegeProbe userArn "sts:AssumeRole" (rolePrefix <> "some-other-role") MustDeny
  , PrivilegeProbe userArn "iam:CreateUser" "*" MustDeny
  , PrivilegeProbe userArn "ec2:RunInstances" "*" MustDeny
  , PrivilegeProbe userArn "s3:DeleteBucket" "*" MustDeny
  , PrivilegeProbe roleArn "ec2:DescribeInstances" "*" MustAllow
  , PrivilegeProbe roleArn "route53:ListHostedZones" "*" MustAllow
  , PrivilegeProbe roleArn "iam:CreateUser" "*" MustDeny
  , PrivilegeProbe roleArn "iam:CreateAccessKey" "*" MustDeny
  , PrivilegeProbe roleArn "organizations:DeleteOrganization" "*" MustDeny
  ]
 where
  rolePrefix = "arn:aws:iam::" <> account <> ":role/"
  roleArn = rolePrefix <> lifecycleProviderRoleName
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
observeProviderPrivileges :: FilePath -> IO (Either String [PrivilegeResult])
observeProviderPrivileges repoRoot = do
  secrets <- loadTestSecrets repoRoot
  admin <- acquireAdminAwsCredentials repoRoot
  case (secrets, admin) of
    (Nothing, _) -> pure (Left "the check needs the test-secrets.dhall fixture")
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
                  let probes = privilegeProbes (NativeSts.callerIdentityAccount who) (credentialIamProgramPrincipal program)
                  decided <- mapM (simulateGroup handle probes) (probeGroups probes)
                  pure (concat <$> sequence decided)
 where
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
