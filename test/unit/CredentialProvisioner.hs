{-# LANGUAGE DataKinds #-}
{-# LANGUAGE GADTs #-}
{-# LANGUAGE OverloadedStrings #-}

module CredentialProvisioner (credentialProvisionerSuite) where

import Control.Monad (foldM, forM_)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as ByteString8
import Data.ByteString.Lazy.Char8 qualified as BL8
import Data.Either (isRight)
import Data.IORef
  ( IORef
  , modifyIORef'
  , newIORef
  , readIORef
  , writeIORef
  )
import Data.List (isInfixOf, nub)
import Data.Map.Strict qualified as Map
import Data.Maybe (isJust)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Text.Encoding (decodeUtf8, encodeUtf8)
import Network.HTTP.Types.URI (urlDecode, urlEncode)
import Options.Applicative
  ( ParserResult (..)
  , defaultPrefs
  , execParserPure
  )
import Prodbox.Aws.Native.Iam (IamTag (..))
import Prodbox.Aws.Native.Sts (AssumeRoleRequest (..))
import Prodbox.Aws.Native.Wire
  ( DispatchPhase (PossiblySent)
  , HttpOutcome (HttpOutcome)
  , SignedHttpRequest (shrBody, shrHeaders, shrMethod)
  , TransportFailure (TransportFailure)
  )
import Prodbox.CLI.Command
  ( CommandRequest (..)
  , CredentialProvisionerCommand (..)
  , NativeCommand (..)
  , PlanOptions (..)
  )
import Prodbox.CLI.Parser (Options (..), parserInfo)
import Prodbox.Capacity.ProviderWorkerBudget
  ( ProviderWorkerResourceEnvelope (providerWorkerEnvelopeCpuMillicores)
  )
import Prodbox.CheckCode
  ( checkProviderCliIamCoverage
  , providerCliIamCoverageViolations
  , providerCliSites
  )
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( normalAwsAdminOperationIdForScope
  )
import Prodbox.ControlPlane.Coordinate (mkAuthorityScope)
import Prodbox.ControlPlane.ProviderAssumedRoleSession
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( AwsCredentialIdentity (..)
  , TargetSecretId (..)
  , targetSecretIdVaultLogicalPath
  , targetSecretPayloadToVaultFields
  )
import Prodbox.Lifecycle.Authority.BackupRetirement
  ( digestLegacyBackupKeyId
  , mkLegacyBackupRetirementClaim
  )
import Prodbox.Lifecycle.Authority.Genesis
  ( GenesisPlan (..)
  , TargetAgentGenerationReceipt (..)
  )
import Prodbox.Lifecycle.CheckpointAuthority
  ( ModelBCasAdapter (..)
  , ModelBCasRequest (..)
  , ModelBCasResult (..)
  , ModelBObjectCoordinate
  , ModelBObjectVersion
  , ModelBObservation (..)
  , StoreLifetime (ClusterRetained)
  , mkClusterRetainedCoordinate
  , mkLongLivedCheckpointAuthority
  , mkModelBObjectVersion
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminRetainedCustody
  ( sesSmtpPayloadForIdentity
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminWorker
  ( AwsAdminWorkerMode (AwsAdminNormalMode)
  , AwsAdminWorkerOptions (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.Execution
import Prodbox.Lifecycle.CredentialProvisioner.ExternalMaterialWorker
  ( ExternalMaterialWorkerError (..)
  , ExternalMaterialWorkerOptions (..)
  , finishExternalMaterialWorkerSession
  )
import Prodbox.Lifecycle.CredentialProvisioner.FirstReconcileJournal
import Prodbox.Lifecycle.CredentialProvisioner.JointIamDisposition
  ( jointIamDispositionPrincipal
  , jointIamDispositionRole
  )
import Prodbox.Lifecycle.CredentialProvisioner.Kubernetes
import Prodbox.Lifecycle.CredentialProvisioner.OperatorMaterial
import Prodbox.Lifecycle.CredentialProvisioner.ProductionIam
import Prodbox.Lifecycle.CredentialProvisioner.ProviderCliActions
import Prodbox.Lifecycle.CredentialProvisioner.ProviderRolePolicyOperationScope
import Prodbox.Lifecycle.CredentialProvisioner.ProviderRoute53Policy
import Prodbox.Lifecycle.CredentialProvisioner.TargetMaterial
import Prodbox.Lifecycle.DnsRecord (mkAwsAccountId)
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Lifecycle.ProviderWorker.ProviderWork (ProviderIntent (..))
import Prodbox.Lifecycle.TargetCommitIntent
  ( CredentialGeneration
  , mkCredentialGeneration
  )
import Prodbox.Native
  ( awsAdminCredentialProvisionerRunPlan
  , credentialProvisionerRunPlan
  )
import Prodbox.Settings qualified as Settings
import System.Directory (doesFileExist, getCurrentDirectory)
import System.FilePath ((</>))
import TestSupport

credentialProvisionerSuite :: SuiteBuilder ()
credentialProvisionerSuite =
  describe "Sprint 4.50 Credential Provisioner" $ do
    it
      "registers one distinct deterministic identity, policy, target, and two-key bound per AWS credential family"
      $ do
        let descriptors = managedAwsCredentialInventory
            principals = awsCredentialDescriptorPrincipal <$> descriptors
            policies = awsCredentialDescriptorPolicy <$> descriptors
            targets = awsCredentialDescriptorTarget <$> descriptors
        length descriptors `shouldBe` length ([minBound .. maxBound] :: [AwsCredentialClass])
        length principals `shouldBe` length (nub principals)
        length policies `shouldBe` length (nub policies)
        length targets `shouldBe` length (nub targets)
        (awsCredentialDescriptorMaximumAccessKeys <$> descriptors)
          `shouldBe` replicate (length descriptors) 2

    it "Sprint 4.85 admits exactly one of twelve revocation observation pairs" $ do
      -- The production revoke path used to take the revoke response itself as
      -- evidence that the target generation was gone, so an applied-but-
      -- unconfirmed revoke and a confirmed one were the same value. Both paths
      -- now decide through this one function, and it mints a read-back only
      -- from two independent absences.
      let generation = must (mkCredentialGeneration 3)
          table =
            credentialRevocationReadBackDecisionTable
              LifecycleProviderTarget
              generation
      length table `shouldBe` 12
      [pair | (pair, minted) <- table, minted]
        `shouldBe` [(RevokedTargetAbsent, RevokedIdentityAbsent)]
      canonicalTargetRevocationReadBackProtocolExists `shouldBe` True

      -- Each refusal is distinct, so an unobservable target can never be read
      -- as an absent one and an unattempted identity step can never be read as
      -- an observed absence.
      let refusalFor targetObservation identityObservation =
            either
              Just
              (const Nothing)
              ( decideCredentialRevocationReadBack
                  LifecycleProviderTarget
                  generation
                  targetObservation
                  identityObservation
              )
      refusalFor RevokedTargetUnobservable RevokedIdentityNotReached
        `shouldBe` Just RevocationTargetUnobservable
      refusalFor RevokedTargetStillPresent RevokedIdentityNotReached
        `shouldBe` Just RevocationTargetStillPresent
      refusalFor RevokedTargetAbsent RevokedIdentityNotReached
        `shouldBe` Just RevocationIdentityNotReached
      refusalFor RevokedTargetAbsent RevokedIdentityUnobservable
        `shouldBe` Just RevocationIdentityUnobservable
      refusalFor RevokedTargetAbsent RevokedIdentityStillPresent
        `shouldBe` Just RevocationIdentityStillPresent

      -- The minted read-back carries both absences and the exact target and
      -- generation it was decided for.
      case decideCredentialRevocationReadBack
        LifecycleProviderTarget
        generation
        RevokedTargetAbsent
        RevokedIdentityAbsent of
        Left refusal -> expectationFailure ("unexpected refusal: " ++ show refusal)
        Right readBack -> do
          operatorMaterialRevocationTarget readBack `shouldBe` LifecycleProviderTarget
          operatorMaterialRevocationGeneration readBack `shouldBe` generation

    it "constructs only the seven closed least-privilege production IAM programs" $ do
      let programs =
            [ must
                ( mkLifecycleProviderIamProgram
                    (fixtureAwsRegion FixtureUsWest2)
                    "123456789012"
                    "prodbox-provider-role"
                )
            , must
                ( mkAuthorityBackupIamProgram
                    (fixtureAwsRegion FixtureUsWest2)
                    "prodbox-pulumi-state-long-lived"
                    ["authority-backup-store/home"]
                )
            , must
                ( mkTlsRetentionIamProgram
                    (fixtureAwsRegion FixtureUsWest2)
                    "prodbox-pulumi-state-long-lived"
                    ["public-edge-tls/home-local/certificates"]
                )
            , must (mkGatewayDnsIamProgram (fixtureAwsRegion FixtureUsWest2) "Z123ABC")
            , must (mkHomeDns01IamProgram (fixtureAwsRegion FixtureUsWest2) "Z123ABC")
            , must (mkAwsRunDns01IamProgram (fixtureAwsRegion FixtureUsWest2) "Z123ABC")
            , must (mkSesSmtpIamProgram (fixtureAwsRegion FixtureUsWest2) "123456789012" "mail.example.com")
            ]
          documents = credentialIamProgramPolicyDocument <$> programs
          lifecycleProgram = case programs of
            firstProgram : _ -> firstProgram
            [] -> error "compiled credential program inventory is empty"
      (credentialIamProgramClass <$> programs)
        `shouldBe` ([minBound .. maxBound] :: [AwsCredentialClass])
      (credentialIamProgramPrincipal <$> programs)
        `shouldBe` (awsCredentialDescriptorPrincipal . awsCredentialDescriptor <$> [minBound .. maxBound])
      all (not . Text.isInfixOf "iam:*") documents `shouldBe` True
      all (not . Text.isInfixOf "s3:*") documents `shouldBe` True
      all (not . Text.isInfixOf "route53:*") documents `shouldBe` True
      all (not . Text.isInfixOf "ses:*") documents `shouldBe` True
      credentialIamProgramRoleName lifecycleProgram
        `shouldBe` Just "prodbox-provider-role"
      credentialIamProgramRoleTrustPolicy lifecycleProgram
        `shouldSatisfy` maybe
          False
          (Text.isInfixOf "arn:aws:iam::123456789012:user/prodbox-lifecycle-provider")
      credentialIamProgramRolePolicyDocument lifecycleProgram
        `shouldSatisfy` maybe False (not . Text.isInfixOf "iam:CreateAccessKey")
      credentialIamProgramRolePolicyDocument lifecycleProgram
        `shouldSatisfy` maybe False (not . Text.isInfixOf "iam:CreateUser")

    it "derives the complete retained SMTP schema from its registered identity" $ do
      targetSecretPayloadToVaultFields
        ( sesSmtpPayloadForIdentity
            "mail.example.com"
            (fixtureAwsRegion FixtureCaCentral1)
            "AKIAEXAMPLE"
            "derived-password"
        )
        `shouldBe` Right
          ( Map.fromList
              [ ("host", ("email-smtp." <> (fixtureAwsRegion FixtureCaCentral1) <> ".amazonaws.com"))
              , ("port", "587")
              , ("from", "noreply@mail.example.com")
              , ("from_display_name", "prodbox")
              , ("reply_to", "noreply@mail.example.com")
              , ("username", "AKIAEXAMPLE")
              , ("password", "derived-password")
              ]
          )

    it
      "binds the deployment's IAM program, Worker session and joint retirement to one physical identity"
      $ do
        let scope = must (mkAuthorityScope "prodbox-t-first")
            sibling = DeploymentProviderIamIdentity (must (mkAuthorityScope "prodbox-t-second"))
            identity = DeploymentProviderIamIdentity scope
            principal = providerIamPrincipal identity
            account = must (mkAwsAccountId "123456789012")
            region = fixtureAwsRegion FixtureUsWest2
            program = must (mkDeploymentLifecycleProviderIamProgram scope region "123456789012" Nothing)
            credentials = adminCredentials region
            accountRead observed _ =
              pure
                ( Right
                    ( HttpOutcome
                        200
                        []
                        ( "<GetCallerIdentityResponse><GetCallerIdentityResult><Arn>arn:aws:iam::"
                            <> observed
                            <> ":user/test-operator</Arn><UserId>test-operator</UserId><Account>"
                            <> observed
                            <> "</Account></GetCallerIdentityResult></GetCallerIdentityResponse>"
                        )
                    )
                )
            sessionFor observed =
              must (openProductionIamSessionWithSender program credentials (accountRead observed))
            authorization = must (productionIamJointAuthorization (sessionFor "123456789012"))
        principal `shouldNotBe` providerIamPrincipal sibling
        principal `shouldNotBe` providerIamPrincipal LegacyProviderIamIdentity
        Text.length principal `shouldSatisfy` (<= 64)
        credentialIamProgramPrincipal program `shouldBe` principal
        credentialIamProgramRoleName program `shouldBe` Just principal
        credentialIamProgramPolicyDocument program
          `shouldSatisfy` Text.isInfixOf (providerIamRoleArn identity account)
        credentialIamProgramRoleTrustPolicy program
          `shouldSatisfy` maybe False (Text.isInfixOf (providerIamBaseUserArn identity account))
        assumeRoleArn (lifecycleProviderAssumeRoleRequest identity account)
          `shouldBe` providerIamRoleArn identity account
        jointIamDispositionPrincipal authorization `shouldBe` principal
        jointIamDispositionRole authorization `shouldBe` Just principal
        verifyProductionIamSessionAccount (sessionFor "123456789012") `shouldReturn` True
        verifyProductionIamSessionAccount (sessionFor "987654321098") `shouldReturn` False

    it
      "Phase 4 binds shared backup access to its account and refuses a foreign bucket before IAM writes"
      $ do
        let build scope =
              must
                ( mkDeploymentSharedBackupIamProgram
                    (must (mkAuthorityScope scope))
                    (fixtureAwsRegion FixtureUsWest2)
                    "123456789012"
                    "prodbox-shared-backup"
                )
            program = build "run-owned"
            rendered = credentialIamProgramPolicyDocument program
        credentialIamProgramPrincipal program
          `shouldNotBe` credentialIamProgramPrincipal (build "run-sibling")
        credentialIamProgramRoleName program `shouldBe` Nothing
        rendered `shouldSatisfy` Text.isInfixOf "\"s3:ResourceAccount\":\"123456789012\""
        rendered `shouldSatisfy` Text.isInfixOf "prodbox-shared-backup/authority-backup-store/run-owned/*"
        requests <- newIORef []
        let sender request = do
              modifyIORef' requests (<> [request])
              pure $ Right $ case (shrMethod request, formValue "Action" request) of
                ("POST", Just "GetUser") -> scopedIamMissing
                _ -> HttpOutcome 403 [] "<Error><Code>AccessDenied</Code></Error>"
            session =
              must
                ( openProductionIamSessionWithSender
                    program
                    (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                    sender
                )
        refused <- ensureProductionIamPrerequisites session
        case refused of
          Left (ProductionIamAwsFailed "observe required long-lived bucket" _) -> pure ()
          _ -> expectationFailure "expected the shared bucket's owner check to refuse"
        sent <- readIORef requests
        map shrMethod sent `shouldBe` ["POST", "GET"]
        map (lookup "x-amz-expected-bucket-owner" . shrHeaders) sent
          `shouldBe` [Nothing, Just "123456789012"]

    describe "Phase 4 scoped IAM ownership" $ do
      it
        "refuses an exact-name user with a foreign owner before reconciliation, key creation or retirement"
        $ do
          let readsForUser =
                [ ("GetUser", scopedIamUser)
                , ("ListUserTags", scopedIamTagInventory "ListUserTags" "foreign-scope")
                ]
          (session, _, checkFinished) <- scopedIamSession (concat (replicate 3 readsForUser))
          ensureProductionIamPrerequisites session
            `shouldReturn` Left (ProductionIamScopeOwnershipUnproven ScopedIamUser)
          created <- createProductionAccessKey session
          case created of
            AwsAccessKeyCreateFailed cause -> cause `shouldBe` "scope-owner-unproven/user"
            _ -> expectationFailure "expected ownership refusal before access-key creation"
          let authorization = must (productionIamJointAuthorization session)
          retired <- destroyProductionIamIdentity authorization session
          either Just (const Nothing) retired
            `shouldBe` Just (ProductionIamScopeOwnershipUnproven ScopedIamUser)
          checkFinished

      it "refuses a foreign role before creating the missing user" $ do
        (session, _, checkFinished) <-
          scopedIamSession
            [ ("GetUser", scopedIamMissing)
            , ("GetRole", scopedIamRole)
            , ("ListRoleTags", scopedIamTagInventory "ListRoleTags" "foreign-scope")
            ]
        ensureProductionIamPrerequisites session
          `shouldReturn` Left (ProductionIamScopeOwnershipUnproven ScopedIamRole)
        checkFinished

      it "creates both members with their owner and refuses to adopt a role that raced creation" $ do
        let userPolicy = urlEncode True (encodeUtf8 (credentialIamProgramPolicyDocument scopedIamProgram))
            alreadyExists =
              HttpOutcome 409 [] "<ErrorResponse><Error><Code>EntityAlreadyExists</Code></Error></ErrorResponse>"
        (session, requests, checkFinished) <-
          scopedIamSession
            [ ("GetUser", scopedIamMissing)
            , ("GetRole", scopedIamMissing)
            , ("GetUser", scopedIamMissing)
            , ("CreateUser", scopedIamUser)
            , ("ListUserTags", scopedIamTagInventory "ListUserTags" scopedIamOwner)
            , ("PutUserPolicy", HttpOutcome 200 [] "<PutUserPolicyResponse/>")
            ,
              ( "GetUserPolicy"
              , HttpOutcome
                  200
                  []
                  ("<GetUserPolicyResult><PolicyDocument>" <> userPolicy <> "</PolicyDocument></GetUserPolicyResult>")
              )
            , ("GetRole", scopedIamMissing)
            , ("CreateRole", alreadyExists)
            , ("GetRole", scopedIamRole)
            , ("ListRoleTags", scopedIamTagInventory "ListRoleTags" "foreign-scope")
            ]
        ensureProductionIamPrerequisites session
          `shouldReturn` Left (ProductionIamScopeOwnershipUnproven ScopedIamRole)
        sent <- requests
        let assertCreationField action field = do
              let creates = filter ((== Just action) . formValue "Action") sent
              map (formValue field) creates `shouldBe` [Just (credentialIamProgramPrincipal scopedIamProgram)]
              map (formValue "Tags.member.3.Key") creates `shouldBe` [Just "prodbox.io/authority-scope"]
              map (formValue "Tags.member.3.Value") creates `shouldBe` [Just (decodeUtf8 scopedIamOwner)]
        assertCreationField "CreateUser" "UserName"
        assertCreationField "CreateRole" "RoleName"
        checkFinished

      it "waits for an acknowledged scoped role to become visible before writing its policy" $ do
        let userPolicy = urlEncode True (encodeUtf8 (credentialIamProgramPolicyDocument scopedIamProgram))
            rolePolicy =
              urlEncode True (encodeUtf8 (maybe "" id (credentialIamProgramRolePolicyDocument scopedIamProgram)))
        pauses <- newIORef (0 :: Int)
        (session, _, checkFinished) <-
          scopedIamSession
            [ ("GetUser", scopedIamMissing)
            , ("GetRole", scopedIamMissing)
            , ("GetUser", scopedIamMissing)
            , ("CreateUser", scopedIamUser)
            , ("ListUserTags", scopedIamTagInventory "ListUserTags" scopedIamOwner)
            , ("PutUserPolicy", HttpOutcome 200 [] "<PutUserPolicyResponse/>")
            ,
              ( "GetUserPolicy"
              , HttpOutcome
                  200
                  []
                  ("<GetUserPolicyResult><PolicyDocument>" <> userPolicy <> "</PolicyDocument></GetUserPolicyResult>")
              )
            , ("GetRole", scopedIamMissing)
            , ("CreateRole", HttpOutcome 200 [] "<CreateRoleResponse/>")
            , ("GetRole", scopedIamMissing)
            , ("GetRole", scopedIamRole)
            , ("ListRoleTags", scopedIamTagInventory "ListRoleTags" scopedIamOwner)
            , ("GetRole", scopedIamMissing)
            , ("GetRole", scopedIamRole)
            , ("ListRoleTags", scopedIamTagInventory "ListRoleTags" scopedIamOwner)
            , ("GetRole", scopedIamRole)
            , ("PutRolePolicy", HttpOutcome 200 [] "<PutRolePolicyResponse/>")
            ,
              ( "GetRolePolicy"
              , HttpOutcome
                  200
                  []
                  ("<GetRolePolicyResult><PolicyDocument>" <> rolePolicy <> "</PolicyDocument></GetRolePolicyResult>")
              )
            ]
        ensureProductionIamPrerequisitesWith (modifyIORef' pauses (+ 1)) session
          `shouldReturn` Right ()
        readIORef pauses `shouldReturn` 2
        checkFinished

      it "settles retirement of an already absent family through independent reads only" $ do
        (session, _, checkFinished) <-
          scopedIamSession
            [ (action, scopedIamMissing)
            | action <-
                ["GetUser", "GetRole", "ListAccessKeys", "ListUserPolicies", "GetUser", "GetRolePolicy", "GetRole"]
            ]
        retired <- destroyProductionIamIdentity (must (productionIamJointAuthorization session)) session
        retired `shouldSatisfy` isRight
        checkFinished

    describe "Phase 4 legacy backup IAM retirement" $ do
      let key = "fixture-retained-key"
          userId = "AIDAFIXTUREUSERIDENTITY"
          claim = must (mkLegacyBackupRetirementClaim "123456789012" (Just userId) (digestLegacyBackupKeyId key))
          program =
            must
              ( mkLegacyBackupRetirementIamProgram
                  (must (mkAuthorityScope "prodbox-t-run-0123456789abcdef0123456789abcdef"))
                  claim
                  (fixtureAwsRegion FixtureUsWest2)
                  "prodbox-shared-backup"
              )
          principal = encodeUtf8 (credentialIamProgramPrincipal program)
          policyName = encodeUtf8 (credentialIamProgramPolicyName program)
          ok = HttpOutcome 200 []
          user =
            ok $
              "<User><UserId>"
                <> encodeUtf8 userId
                <> "</UserId><UserName>"
                <> principal
                <> "</UserName><Arn>arn:aws:iam::123456789012:user/"
                <> principal
                <> "</Arn></User>"
          membership =
            [
              ( "ListAttachedUserPolicies"
              , ok
                  "<ListAttachedUserPoliciesResult><AttachedPolicies/><IsTruncated>false</IsTruncated></ListAttachedUserPoliciesResult>"
              )
            ,
              ( "ListGroupsForUser"
              , ok "<ListGroupsForUserResult><Groups/><IsTruncated>false</IsTruncated></ListGroupsForUserResult>"
              )
            ]
          listedKey identifier =
            ok $
              "<ListAccessKeysResult><AccessKeyMetadata><member><AccessKeyId>"
                <> encodeUtf8 identifier
                <> "</AccessKeyId><Status>Active</Status></member></AccessKeyMetadata><IsTruncated>false</IsTruncated></ListAccessKeysResult>"
          retire session = destroyProductionIamIdentity (must (productionIamJointAuthorization session)) session
      it "limits the original-name retirement program to a fresh test scope" $ do
        let production = must (mkAuthorityScope "prodbox-p-home")
        mkLegacyBackupRetirementIamProgram
          production
          claim
          (fixtureAwsRegion FixtureUsWest2)
          "prodbox-shared-backup"
          `shouldBe` Left (ProductionIamFieldInvalid "legacy backup retirement test scope")

      it "preserves the legacy user when the exact name and user ID have a sibling key" $ do
        (session, _, complete) <-
          scriptedIamSession program $
            ("GetUser", user) : membership ++ [("ListAccessKeys", listedKey "fixture-sibling-key")]
        refused <- retire session
        either Just (const Nothing) refused
          `shouldBe` Just (ProductionIamScopeOwnershipUnproven ScopedIamUser)
        complete

      it "refuses before deletion when an attachment inventory is incomplete" $ do
        let truncated =
              ok
                "<ListAttachedUserPoliciesResult><AttachedPolicies/><IsTruncated>true</IsTruncated></ListAttachedUserPoliciesResult>"
        (session, _, complete) <-
          scriptedIamSession program $
            ("GetUser", user) : ("ListAttachedUserPolicies", truncated) : drop 1 membership
        refused <- retire session
        refused `shouldSatisfy` (not . isRight)
        complete

      it "retires only the proven key, policy and user and independently checks absence" $ do
        let policy = urlEncode True (encodeUtf8 (credentialIamProgramPolicyDocument program))
        (session, sent, complete) <-
          scriptedIamSession program $
            ("GetUser", user)
              : membership
              ++ [ ("ListAccessKeys", listedKey key)
                 ,
                   ( "ListUserPolicies"
                   , ok
                       ( "<ListUserPoliciesResult><PolicyNames><member>"
                           <> policyName
                           <> "</member></PolicyNames><IsTruncated>false</IsTruncated></ListUserPoliciesResult>"
                       )
                   )
                 ,
                   ( "GetUserPolicy"
                   , ok ("<GetUserPolicyResult><PolicyDocument>" <> policy <> "</PolicyDocument></GetUserPolicyResult>")
                   )
                 , ("GetUser", user)
                 , ("DeleteAccessKey", ok "<DeleteAccessKeyResponse/>")
                 , ("DeleteUserPolicy", ok "<DeleteUserPolicyResponse/>")
                 , ("DeleteUser", ok "<DeleteUserResponse/>")
                 , ("ListAccessKeys", scopedIamMissing)
                 , ("ListUserPolicies", scopedIamMissing)
                 , ("GetUser", scopedIamMissing)
                 ]
        retired <- retire session
        retired `shouldSatisfy` isRight
        requests <- sent
        [ formValue "AccessKeyId" request
          | request <- requests
          , formValue "Action" request == Just "DeleteAccessKey"
          ]
          `shouldBe` [Just key]
        [ formValue "PolicyName" request
          | request <- requests
          , formValue "Action" request == Just "DeleteUserPolicy"
          ]
          `shouldBe` [Just (decodeUtf8 policyName)]
        complete

    it "rejects cross-class S3 prefixes and credential-region drift" $ do
      case mkAuthorityBackupIamProgram
        (fixtureAwsRegion FixtureUsWest2)
        "prodbox-pulumi-state-long-lived"
        ["public-edge-tls/certificates"] of
        Left _ -> pure ()
        Right _ -> expectationFailure "Authority Backup accepted a TLS-owned S3 prefix"
      let iamProgram =
            must
              ( mkLifecycleProviderIamProgram
                  (fixtureAwsRegion FixtureUsWest2)
                  "123456789012"
                  "prodbox-provider-role"
              )
      case openProductionIamSession iamProgram (adminCredentials (fixtureAwsRegion FixtureUsEast1)) of
        Left err ->
          err
            `shouldBe` ProductionIamCredentialRegionMismatch
              (fixtureAwsRegion FixtureUsWest2)
              (fixtureAwsRegion FixtureUsEast1)
        Right _ -> expectationFailure "production IAM session accepted credential-region drift"

    it "requires the shared TLS bucket to preexist and never creates it on absence" $ do
      requests <- newIORef []
      let iamProgram =
            must
              ( mkTlsRetentionIamProgram
                  (fixtureAwsRegion FixtureUsWest2)
                  "prodbox-pulumi-state-long-lived"
                  ["public-edge-tls/home-local/certificates"]
              )
          sender request = do
            modifyIORef' requests (<> [shrMethod request])
            pure
              ( Right
                  ( HttpOutcome
                      404
                      []
                      "<Error><Code>NoSuchBucket</Code><Message>absent</Message></Error>"
                  )
              )
          session =
            must
              ( openProductionIamSessionWithSender
                  iamProgram
                  (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                  sender
              )
      ensureProductionIamPrerequisites session
        `shouldReturn` Left ProductionIamBucketReadBackMismatch
      readIORef requests `shouldReturn` ["HEAD"]

    it "retries a role creation IAM refuses as malformed until the new user is visible" $ do
      (session, refusalsLeft, pauses) <- malformedRoleSession 2
      ensureProductionIamPrerequisitesWith (modifyIORef' pauses (+ 1)) session
        `shouldReturn` Right ()
      readIORef refusalsLeft `shouldReturn` 0
      readIORef pauses `shouldReturn` (2 :: Int)

    it "gives up after a bounded number of refusals with the same error" $ do
      (session, _, pauses) <- malformedRoleSession 1000
      result <- ensureProductionIamPrerequisitesWith (modifyIORef' pauses (+ 1)) session
      case result of
        Left (ProductionIamAwsFailed "create Lifecycle-provider role" _) -> pure ()
        other -> expectationFailure ("expected the role-creation failure, got " ++ show other)
      readIORef pauses `shouldReturn` (9 :: Int)

    it "creates and exactly reads back the Lifecycle-provider role and policies" $ do
      trustRef <- newIORef Nothing
      userPolicyRef <- newIORef Nothing
      rolePolicyRef <- newIORef Nothing
      let iamProgram =
            must
              ( mkLifecycleProviderIamProgram
                  (fixtureAwsRegion FixtureUsWest2)
                  "123456789012"
                  "prodbox-lifecycle-provider"
              )
          sender request =
            Right <$> roleFixtureOutcome trustRef userPolicyRef rolePolicyRef request
          session =
            must
              ( openProductionIamSessionWithSender
                  iamProgram
                  (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                  sender
              )
      ensureProductionIamPrerequisites session `shouldReturn` Right ()
      trustPolicy <- readIORef trustRef
      userPolicy <- readIORef userPolicyRef
      rolePolicy <- readIORef rolePolicyRef
      trustPolicy `shouldSatisfy` maybe False (Text.isInfixOf "TrustLifecycleProviderIdentity")
      userPolicy `shouldSatisfy` maybe False (Text.isInfixOf "sts:AssumeRole")
      rolePolicy `shouldSatisfy` maybe False (Text.isInfixOf "RegisteredIamRoleEffects")

    it
      "reconciles a divergent role session maximum and requires AWS read-back before installing the role policy"
      $ do
        let reconcileMaximum observeInitial reflectsUpdate = do
              trustRef <- newIORef Nothing
              userPolicyRef <- newIORef Nothing
              rolePolicyRef <- newIORef Nothing
              duration <- newIORef observeInitial
              updates <- newIORef []
              let iamProgram =
                    must
                      ( mkLifecycleProviderIamProgram
                          (fixtureAwsRegion FixtureUsWest2)
                          "123456789012"
                          "prodbox-lifecycle-provider"
                      )
                  sender request = case formValue "Action" request of
                    Just "UpdateRole" -> do
                      let requested = formValue "MaxSessionDuration" request
                      modifyIORef' updates (<> [requested])
                      if reflectsUpdate then writeIORef duration requested else pure ()
                      pure (Right (HttpOutcome 200 [] "<UpdateRoleResponse/>"))
                    _ ->
                      Right
                        <$> roleFixtureOutcomeWithReadBack
                          id
                          (readIORef duration)
                          trustRef
                          userPolicyRef
                          rolePolicyRef
                          request
                  session =
                    must
                      ( openProductionIamSessionWithSender
                          iamProgram
                          (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                          sender
                      )
              result <- ensureProductionIamPrerequisites session
              (,,) result <$> readIORef updates <*> (maybe False (const True) <$> readIORef rolePolicyRef)
        reconcileMaximum (Just "7200") True
          `shouldReturn` (Right (), [Just "3600"], True)
        reconcileMaximum (Just "7200") False
          `shouldReturn` ( Left (ProductionIamRoleReadBackMismatch ProductionIamRoleReadBackSessionDurationMismatch)
                         , [Just "3600"]
                         , False
                         )
        reconcileMaximum Nothing False
          `shouldReturn` ( Left (ProductionIamRoleReadBackMismatch ProductionIamRoleReadBackSessionDurationMissing)
                         , []
                         , False
                         )

    it "freezes and closes the registered subzone Route 53 policy counterexample" $ do
      let counterexample = frozenProviderRoute53PolicyCounterexample
          expectedActions =
            [ "route53:ChangeResourceRecordSets"
            , "route53:GetChange"
            , "route53:GetHostedZone"
            , "route53:ListResourceRecordSets"
            , "route53:ChangeTagsForResource"
            , "route53:CreateHostedZone"
            , "route53:DeleteHostedZone"
            , "route53:ListHostedZones"
            , "route53:ListTagsForResource"
            ]
      providerRoute53PolicyIdentity counterexample
        `shouldBe` "LIFECYCLE-PROVIDER-ROUTE53-HOSTED-ZONE-CREATE-DENIED-2026-09-05"
      providerRoute53Actions `shouldBe` expectedActions
      validateProviderRoute53PolicyCounterexample counterexample
        `shouldBe` Right
          ProviderRoute53PolicyClosure
            { providerRoute53PolicyOldToNewEnvelope =
                ( providerRoute53PolicySupersededEnvelope counterexample
                , providerRoute53PolicyReplacementEnvelope counterexample
                )
            , providerRoute53PolicySupersededDisposition =
                ProviderRoute53HostedZoneCreateDenied
            , providerRoute53PolicyReplacementDisposition =
                ProviderRoute53RegisteredSubzoneAuthorized expectedActions
            }
      credentialIamProgramRolePolicyDocument
        ( must
            ( mkLifecycleProviderIamProgram
                (fixtureAwsRegion FixtureUsWest2)
                "123456789012"
                "prodbox-lifecycle-provider"
            )
        )
        `shouldSatisfy` maybe
          False
          ( \document ->
              all (`Text.isInfixOf` document) expectedActions
                && not ("route53:*" `Text.isInfixOf` document)
          )

    it "rejects every policy or resource-envelope mutation of the Route 53 reproducer" $ do
      let counterexample = frozenProviderRoute53PolicyCounterexample
          deleteCreateHostedZone = filter (/= "route53:CreateHostedZone")
          widenedActions = "route53:*" : providerRoute53Actions
      validateProviderRoute53PolicyCounterexample
        counterexample
          { providerRoute53PolicyRegisteredSubzoneActions =
              deleteCreateHostedZone
                (providerRoute53PolicyRegisteredSubzoneActions counterexample)
          }
        `shouldBe` Left ProviderRoute53PolicyRegisteredActionsDrift
      validateProviderRoute53PolicyCounterexample
        counterexample
          { providerRoute53PolicySupersededActions =
              providerRoute53Actions
          }
        `shouldBe` Left ProviderRoute53PolicySupersededActionsDrift
      validateProviderRoute53PolicyCounterexample
        counterexample
          { providerRoute53PolicyReplacementActions = widenedActions
          }
        `shouldBe` Left ProviderRoute53PolicyReplacementActionsDrift
      validateProviderRoute53PolicyCounterexample
        counterexample
          { providerRoute53PolicyReplacementEnvelope =
              (providerRoute53PolicyReplacementEnvelope counterexample)
                { providerWorkerEnvelopeCpuMillicores = 101
                }
          }
        `shouldBe` Left ProviderRoute53PolicyEnvelopeChanged

    it "reads an identity's tags as carrying the program's own and judges no others" $ do
      let owned =
            [ IamTag "prodbox.io/managed-by" "prodbox"
            , IamTag "prodbox.io/credential-class" "ses-smtp-retained-custody"
            ]
          predating =
            [ IamTag "prodbox.io/substrate" "shared"
            , IamTag "prodbox.io/purpose" "ses-smtp"
            , IamTag "Name" "aws-ses"
            ]
      userCarriesProgramTags owned owned `shouldBe` True
      -- The SMTP user the Pulumi program created, after the program tagged it.
      userCarriesProgramTags owned (predating <> owned) `shouldBe` True
      userCarriesProgramTags owned predating `shouldBe` False
      -- The right key with another value is a tag the program does not carry.
      userCarriesProgramTags
        owned
        [ IamTag "prodbox.io/managed-by" "someone-else"
        , IamTag "prodbox.io/credential-class" "ses-smtp-retained-custody"
        ]
        `shouldBe` False
      userCarriesProgramTags owned [] `shouldBe` False
      userCarriesProgramTags [] predating `shouldBe` True
    it "revisions the durable credential operation when the Provider role policy changes" $ do
      let counterexample = frozenProviderRolePolicyOperationCounterexample
          supersededScope = providerRolePolicyOperationSupersededScope counterexample
          replacementScope = providerRolePolicyOperationScope supersededScope
          oldOperation =
            normalAwsAdminOperationIdForScope
              supersededScope
              LifecycleProviderCredential
              2
          replacementOperation =
            normalAwsAdminOperationIdForScope
              replacementScope
              LifecycleProviderCredential
              2
      providerRolePolicyOperationIdentity counterexample
        `shouldBe` "LIFECYCLE-PROVIDER-ASSUMED-ROLE-ROUTE53-CREATE-DENIED-2026-09-06"
      providerRolePolicyOperationRevision
        `shouldBe` "77fe1c831cd0d0535146ece2d6e5e73015d9a296b6b520bf841da8b4273bfd5d"
      providerRolePolicyOperationReplacementRevision counterexample
        `shouldBe` providerRolePolicyOperationRevision
      providerRolePolicyOperationReplacementScope counterexample
        `shouldBe` replacementScope
      oldOperation `shouldSatisfy` isRight
      replacementOperation `shouldSatisfy` isRight
      replacementOperation `shouldNotBe` oldOperation
      providerRolePolicyOperationRevisionFor
        (providerRolePolicyOperationMutatedDocument counterexample)
        `shouldNotBe` providerRolePolicyOperationRevision
      rke2Source <- readFile "src/Prodbox/CLI/Cluster.hs"
      lineageSource <- readFile "src/Prodbox/Lifecycle/CredentialProvisioner/HarnessCredential.hs"
      lineageSource
        `shouldContain` "providerRolePolicyOperationScope"
      rke2Source
        `shouldContain` "reconcileHarnessLifecycleProviderSlot repoRoot lineage HarnessCredentialInstall"
      -- The Lifecycle-provider request is built with the revisioned scope, and the
      -- shared resolver keys the durable operation on the scope its request carries.
      rke2Source
        `shouldContain` "(TargetAwsCredential AwsLifecycleProvider)\n          (harnessCredentialSlotScope lineage slot)"
      rke2Source
        `shouldContain` "operationScope = harnessCredentialScope request"
      validateProviderRolePolicyOperationCounterexample counterexample
        `shouldBe` Right
          ProviderRolePolicyOperationClosure
            { providerRolePolicyOperationOldToNewEnvelope =
                ( providerRolePolicyOperationSupersededEnvelope counterexample
                , providerRolePolicyOperationReplacementEnvelope counterexample
                )
            , providerRolePolicyOperationSupersededDisposition =
                ProviderCompletedCredentialReceiptReplayed supersededScope
            , providerRolePolicyOperationReplacementDisposition =
                ProviderRevisedIamProgramScheduled replacementScope
            }

    it "allows every action the Provider's AWS CLI verbs are authorized by" $ do
      -- Red before the policy was completed: the SES receipt-rule and DKIM
      -- observers, the capture-bucket tagging calls and the owned-resource tag
      -- listing each needed an action the policy did not allow, and a live run
      -- would have been denied at the first call that reached one of them.
      repoRoot <- getCurrentDirectory
      findings <- checkProviderCliIamCoverage repoRoot
      findings `shouldBe` []

    it "names the actions those verbs were missing" $
      mapM_
        (\action -> (action `elem` lifecycleProviderRolePolicyActions) `shouldBe` True)
        [ "ses:GetIdentityDkimAttributes"
        , "ses:DescribeReceiptRule"
        , "ses:DescribeActiveReceiptRuleSet"
        , "ses:UpdateReceiptRule"
        , "s3:GetBucketTagging"
        , "s3:PutBucketTagging"
        , "tag:GetResources"
        ]

    it "fails the coverage rule on a verb the action table does not name" $ do
      let findings =
            providerCliIamCoverageViolations
              lifecycleProviderRolePolicyActions
              (withDynamicSite [("src/Prodbox/Lifecycle/Probe.hs", True, "x = [\"ses\", \"list-identities\"]")])
      any ("list-identities" `isInfixOf`) findings `shouldBe` True
      any ("does not name" `isInfixOf`) findings `shouldBe` True

    it "accepts the native probe while the Provider policy refuses it" $ do
      ("iam:ListUsers" `elem` lifecycleProviderRolePolicyActions) `shouldBe` False
      providerCliIamCoverageViolations lifecycleProviderRolePolicyActions (withDynamicSite [])
        `shouldBe` []

    it "fails the coverage rule when the policy grants the denied native permission" $
      forM_ ["iam:ListUsers", "IAM:listusers", "iam:*", "*"] $ \grant -> do
        let findings =
              providerCliIamCoverageViolations
                (lifecycleProviderRolePolicyActions ++ [grant])
                (withDynamicSite [])
        any ("iam:ListUsers, which is denied by design" `isInfixOf`) findings `shouldBe` True

    it
      "fails the coverage rule on a verb whose action the policy does not allow, and passes once it does"
      $ do
        let site = [("src/Prodbox/Lifecycle/Probe.hs", True, "x = [\"ses\", \"update-receipt-rule\"]")]
            withoutAction = filter (/= "ses:UpdateReceiptRule") lifecycleProviderRolePolicyActions
            denied = providerCliIamCoverageViolations withoutAction (withDynamicSite site)
            allowed = providerCliIamCoverageViolations lifecycleProviderRolePolicyActions (withDynamicSite site)
        any ("ses:UpdateReceiptRule" `isInfixOf`) denied `shouldBe` True
        allowed `shouldBe` []

    it "reads a service-wide wildcard as authorizing every verb of its service, and no other service" $ do
      policyGrantsAction ["ec2:*"] "ec2:DeleteVpc" `shouldBe` True
      policyGrantsAction ["eks:*"] "ec2:DeleteVpc" `shouldBe` False
      policyGrantsAction ["ses:CreateReceiptRule"] "ses:UpdateReceiptRule" `shouldBe` False
      policyGrantsAction ["ses:UpdateReceiptRule"] "ses:UpdateReceiptRule" `shouldBe` True
      let ec2Site = [("src/Prodbox/Lifecycle/Probe.hs", True, "x = [\"ec2\", \"delete-vpc\"]")]
      providerCliIamCoverageViolations lifecycleProviderRolePolicyActions (withDynamicSite ec2Site)
        `shouldBe` []
      any
        ("ec2:*" `isInfixOf`)
        ( providerCliIamCoverageViolations
            (filter (/= "ec2:*") lifecycleProviderRolePolicyActions)
            (withDynamicSite ec2Site)
        )
        `shouldBe` True

    it "refuses an undeclared dynamic-verb site and a count that disagrees with the declaration" $ do
      let undeclared =
            providerCliIamCoverageViolations
              lifecycleProviderRolePolicyActions
              ( withDynamicSite
                  [("src/Prodbox/Lifecycle/Probe.hs", True, "x = [\"s3api\", verb, \"--bucket\"]")]
              )
          extra =
            providerCliIamCoverageViolations
              lifecycleProviderRolePolicyActions
              [(providerProductionPath, True, dynamicSiteText ++ "\n" ++ dynamicSiteText)]
      any ("chooses the verb at run time" `isInfixOf`) undeclared `shouldBe` True
      any ("declares 1" `isInfixOf`) extra `shouldBe` True

    it "reads a verb only from code, never from a comment, and never invents a site from a flag" $ do
      providerCliSites
        ["ses", "s3api"]
        "-- aws ses bogus-verb\nx = [\"s3api\", \"head-bucket\", \"--bucket\"] -- [\"ses\", \"also-bogus\"]"
        `shouldBe` [("s3api", Just "head-bucket")]
      providerCliSites ["ses"] "x = [\"ses\", verb, \"--rule-set-name\"]"
        `shouldBe` [("ses", Nothing)]

    it "keys the action table by service and verb, each action by its service" $ do
      let keys = [(providerCliService entry, providerCliVerb entry) | entry <- providerCliActionTable]
      length keys `shouldBe` length (nub keys)
      forM_ providerCliActionTable $ \entry ->
        forM_ (providerCliActions entry) $ \action ->
          (":" `isInfixOf` Text.unpack action) `shouldBe` True

    it "rejects policy-revision, operation-scope, mutation, and envelope drift" $ do
      let counterexample = frozenProviderRolePolicyOperationCounterexample
      validateProviderRolePolicyOperationCounterexample
        counterexample
          { providerRolePolicyOperationReplacementRevision = "different"
          }
        `shouldBe` Left ProviderRolePolicyOperationRevisionDrift
      validateProviderRolePolicyOperationCounterexample
        counterexample
          { providerRolePolicyOperationReplacementScope =
              providerRolePolicyOperationSupersededScope counterexample
          }
        `shouldBe` Left ProviderRolePolicyOperationReplacementScopeDrift
      validateProviderRolePolicyOperationCounterexample
        counterexample
          { providerRolePolicyOperationMutatedDocument =
              lifecycleProviderRolePolicyDocument
          }
        `shouldBe` Left ProviderRolePolicyOperationMutationNotDetected
      validateProviderRolePolicyOperationCounterexample
        counterexample
          { providerRolePolicyOperationReplacementEnvelope =
              (providerRolePolicyOperationReplacementEnvelope counterexample)
                { providerWorkerEnvelopeCpuMillicores = 101
                }
          }
        `shouldBe` Left ProviderRolePolicyOperationEnvelopeChanged

    it "freezes the base-user failure and derives the one registered role from closed intents" $ do
      let counterexample = frozenProviderAssumedRoleCounterexample
          account = must (mkAwsAccountId "751103452346")
          request = providerAssumeRoleRequest ObserveProviderAwsScope account
      providerAssumedRoleIdentity counterexample
        `shouldBe` "LIFECYCLE-PROVIDER-ASSUME-ROLE-SESSION-NOT-BOUND-2026-09-06"
      providerRoleForIntent ObserveProviderAwsScope `shouldBe` LifecycleProviderRole
      providerRoleForIntent ObserveOperationalIdentity `shouldBe` LifecycleProviderRole
      request
        `shouldBe` AssumeRoleRequest
          { assumeRoleArn =
              "arn:aws:iam::751103452346:role/prodbox-lifecycle-provider"
          , assumeRoleSessionName = "prodbox-provider-worker"
          , assumeRoleDurationSeconds = 900
          }
      expectedLifecycleProviderBaseUserArn account
        `shouldBe` "arn:aws:iam::751103452346:user/prodbox-lifecycle-provider"
      expectedLifecycleProviderAssumedRoleArn account
        `shouldBe` "arn:aws:sts::751103452346:assumed-role/prodbox-lifecycle-provider/prodbox-provider-worker"
      case validateProviderAssumedRoleCounterexample counterexample of
        Left err -> expectationFailure ("unexpected assumed-role closure refusal: " <> show err)
        Right closure -> do
          providerAssumedRoleOldToNewEnvelope closure
            `shouldBe` ( providerAssumedRoleSupersededEnvelope counterexample
                       , providerAssumedRoleReplacementEnvelope counterexample
                       )
          providerAssumedRoleSupersededDisposition closure
            `shouldBe` ProviderBaseUserSignedEffects
              "arn:aws:iam::751103452346:user/prodbox-lifecycle-provider"
          providerAssumedRoleReplacementDisposition closure
            `shouldBe` ProviderRegisteredRoleSignedEffects
              "arn:aws:sts::751103452346:assumed-role/prodbox-lifecycle-provider/prodbox-provider-worker"
          providerAssumedRoleClosedRequest closure `shouldBe` request

    it "rejects role, session, identity, and resource-envelope drift in the assumed-role reproducer" $ do
      let counterexample = frozenProviderAssumedRoleCounterexample
      validateProviderAssumedRoleCounterexample
        counterexample
          { providerAssumedRoleRequestedRoleArn =
              "arn:aws:iam::751103452346:role/different"
          }
        `shouldBe` Left ProviderAssumedRoleRequestedRoleDrift
      validateProviderAssumedRoleCounterexample
        counterexample
          { providerAssumedRoleSessionName = "different-session"
          }
        `shouldBe` Left ProviderAssumedRoleSessionNameDrift
      validateProviderAssumedRoleCounterexample
        counterexample
          { providerAssumedRoleReplacementCallerArn =
              providerAssumedRoleBaseCallerArn counterexample
          }
        `shouldBe` Left ProviderAssumedRoleReplacementCallerDrift
      validateProviderAssumedRoleCounterexample
        counterexample
          { providerAssumedRoleReplacementEnvelope =
              (providerAssumedRoleReplacementEnvelope counterexample)
                { providerWorkerEnvelopeCpuMillicores = 101
                }
          }
        `shouldBe` Left ProviderAssumedRoleEnvelopeChanged

    it "binds production native and subprocess capabilities to the same verified role session" $ do
      productionSource <- readFile "src/Prodbox/ControlPlane/ProviderProduction.hs"
      -- One mint per operation, whose lifetime is derived from the signed
      -- deadline rather than fixed at the STS floor.
      productionSource `shouldContain` "assumeProviderRoleSession"
      productionSource `shouldContain` "providerAssumeRoleRequestFor"
      productionSource `shouldContain` "planSessionDuration"
      productionSource
        `shouldContain` "NativeSts.assumedRoleSessionCredentials roleSession"
      productionSource
        `shouldContain` "NativeSts.assumedRoleSessionHandle roleSession"
      productionSource
        `shouldContain` "(productionSessionCredentialHandle session)"
      productionSource
        `shouldNotContain` "route53ClientForSession session =\n  case baseCredentialHandleFromSettings"

    it "keeps equivalent IAM role trust and verifies a repair before installing the role policy" $ do
      let iamProgram =
            must
              ( mkLifecycleProviderIamProgram
                  (fixtureAwsRegion FixtureUsWest2)
                  "123456789012"
                  "prodbox-lifecycle-provider"
              )
          runWithTrustReadBack initialTrust transform updateRefusal = do
            trustRef <- newIORef initialTrust
            userPolicyRef <- newIORef Nothing
            rolePolicyRef <- newIORef Nothing
            updates <- newIORef (0 :: Int)
            let sender request = do
                  let fixture =
                        roleFixtureOutcomeWithTrustReadBack
                          transform
                          trustRef
                          userPolicyRef
                          rolePolicyRef
                          request
                  fmap Right $ case formValue "Action" request of
                    Just "UpdateAssumeRolePolicy" -> do
                      modifyIORef' updates (+ 1)
                      maybe fixture pure updateRefusal
                    _ -> fixture
                session =
                  must
                    ( openProductionIamSessionWithSender
                        iamProgram
                        (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                        sender
                    )
            outcome <- ensureProductionIamPrerequisites session
            updateCount <- readIORef updates
            installed <- readIORef rolePolicyRef
            pure (outcome, updateCount, isJust installed)
          singletonAction =
            Text.replace
              "\"Action\":[\"sts:AssumeRole\"]"
              "\"Action\":\"sts:AssumeRole\""
          changedAction = Text.replace "sts:AssumeRole" "sts:TagSession"
          malformedPolicy =
            HttpOutcome
              400
              []
              "<ErrorResponse><Error><Code>MalformedPolicyDocument</Code></Error></ErrorResponse>"
      runWithTrustReadBack Nothing singletonAction (Just malformedPolicy)
        `shouldReturn` (Right (), 0, True)
      runWithTrustReadBack (changedAction <$> credentialIamProgramRoleTrustPolicy iamProgram) id Nothing
        `shouldReturn` (Right (), 1, True)
      runWithTrustReadBack Nothing changedAction Nothing
        `shouldReturn` ( Left
                           ( ProductionIamRoleReadBackMismatch
                               (ProductionIamRoleReadBackTrustPolicyMismatch ProductionIamTrustPolicyOther)
                           )
                       , 1
                       , False
                       )
      runWithTrustReadBack Nothing (const "invalid") Nothing
        `shouldReturn` ( Left
                           ( ProductionIamRoleReadBackMismatch
                               (ProductionIamRoleReadBackTrustPolicyMismatch ProductionIamTrustPolicyInvalid)
                           )
                       , 0
                       , False
                       )

    it "classifies a possibly-sent one-time IAM key response as ambiguous" $ do
      let iamProgram =
            must
              ( mkLifecycleProviderIamProgram
                  (fixtureAwsRegion FixtureUsWest2)
                  "123456789012"
                  "prodbox-provider-role"
              )
          sender _ = pure (Left (TransportFailure "lost after dispatch" PossiblySent))
          session =
            must
              ( openProductionIamSessionWithSender
                  iamProgram
                  (adminCredentials (fixtureAwsRegion FixtureUsWest2))
                  sender
              )
      result <- createProductionAccessKey session
      case result of
        AwsAccessKeyCreateResponseLost _ -> pure ()
        _ -> expectationFailure "possibly-sent CreateAccessKey was not classified as response-lost"

    it "pins the Phase-4.50 first-reconcile plan and excludes later AWS-run/SES live projections" $ do
      let actions = firstReconcilePlanMemberAction <$> firstReconcilePlanMembers plan
      actions
        `shouldBe` [ EstablishAuthorityBackupMember
                   , ProvisionAwsCredentialMember LifecycleProviderCredential
                   , ProvisionAwsCredentialMember TlsRetentionStoreCredential
                   , ProvisionAwsCredentialMember GatewayDnsCredential
                   , ProvisionAwsCredentialMember HomeCertManagerDns01Credential
                   ]
      actions
        `shouldSatisfy` (notElem (ProvisionAwsCredentialMember AwsRunCertManagerDns01Credential))
      actions
        `shouldSatisfy` (notElem (ProvisionAwsCredentialMember SesSmtpRetainedCustodyCredential))

    it "uses distinct doctrine-exact Target-Agent paths instead of the removed shared AWS object" $ do
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsLifecycleProvider)
        `shouldBe` "aws/lifecycle-provider"
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsAuthorityBackupStore)
        `shouldBe` "aws/authority-backup-store"
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsTlsRetentionStore)
        `shouldBe` "aws/tls-retention-store"
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsGatewayDns)
        `shouldBe` "aws/gateway-dns"
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsHomeCertManagerDns01)
        `shouldBe` "aws/cert-manager/home/dns01"
      targetSecretIdVaultLogicalPath (TargetAwsCredential AwsRunCertManagerDns01)
        `shouldBe` "aws/cert-manager/aws/dns01"

    it "round-trips canonical closed requests and keeps EAB outside the AWS schema" $ do
      case decodeOperatorMaterialRequest (encodeOperatorMaterialRequest lifecycleRequest) of
        Right (SomeOperatorMaterialRequest SAwsAdminProvisioningIngress decoded) ->
          operatorMaterialRequestAwsClass decoded `shouldBe` Just LifecycleProviderCredential
        other -> expectationFailure ("unexpected AWS request decode: " ++ show other)
      case decodeOperatorMaterialRequest (encodeOperatorMaterialRequest eabRequest) of
        Right (SomeOperatorMaterialRequest SExternalAcmeEabIngress decoded) -> do
          operatorMaterialRequestAwsClass decoded `shouldBe` Nothing
          operatorMaterialRequestTarget decoded `shouldBe` RetainedHomeAcmeEabSourceTarget
        other -> expectationFailure ("unexpected EAB request decode: " ++ show other)

    it "advances the finite plan only with the exact next member receipt and binds a separate permit" $ do
      let cursor0 = initialFirstReconcileCursor plan
          backupMember = headMember plan
          backupReceipt = must (mkFirstReconcileReceipt backupMember "vault-v1" "agent-ref-1")
          cursor1 = must (advanceFirstReconcileCursor plan cursor0 backupReceipt)
          lifecycleMember = nextMember plan cursor1
          lifecycleReceipt =
            must (mkFirstReconcileReceipt lifecycleMember "vault-v2" "agent-ref-2")
          binding =
            must (bindPermitToNextFirstReconcileMember plan cursor1 lifecycleRequest)
          boundPermit =
            must
              ( mkOperatorMaterialPermit
                  (must (mkOperatorMaterialPermitId "permit-plan-lifecycle"))
                  lifecycleRequest
                  (authorityTimeFromMicros 1000)
                  (Just binding)
                  "signed-plan-permit"
              )
      firstReconcilePlanMemberAction lifecycleMember
        `shouldBe` ProvisionAwsCredentialMember LifecycleProviderCredential
      bindPermitToNextFirstReconcileMember plan cursor1 lifecycleRequest
        `shouldSatisfy` either (const False) (const True)
      bindPermitToNextFirstReconcileMember plan cursor1 tlsRequest
        `shouldBe` Left FirstReconcileRequestClassMismatch
      validateFirstReconcileOperatorMaterialPermit
        (authorityTimeFromMicros 100)
        plan
        cursor1
        boundPermit
        `shouldBe` Right ()
      advanceFirstReconcileCursor plan cursor1 lifecycleReceipt
        `shouldSatisfy` either (const False) (const True)
      advanceFirstReconcileCursor plan cursor0 lifecycleReceipt
        `shouldBe` Left FirstReconcileReceiptWrongMember

    it "durably round-trips the exact first-reconcile cursor and prior receipt" $ do
      let firstMember = headMember plan
          firstReceipt = must (mkFirstReconcileReceipt firstMember "vault-v1" "target-ref-1")
          committed = must (appendFirstReconcileReceipt firstReceipt (initialFirstReconcileJournal plan))
          recovered = must (decodeFirstReconcileJournal (encodeFirstReconcileJournal committed))
      recovered `shouldBe` committed
      firstReconcileJournalReceipts recovered `shouldBe` [firstReceipt]
      firstReconcilePriorReceiptDigest (firstReconcileJournalCursor recovered)
        `shouldBe` Just (firstReconcileReceiptDigest firstReceipt)
      nextFirstReconcileMember plan (firstReconcileJournalCursor recovered)
        `shouldBe` Right (Just (firstReconcilePlanMembers plan !! 1))
      firstReconcileJournalComplete recovered `shouldBe` False

    it "makes exact journal replay idempotent and rejects divergent or out-of-order receipts" $ do
      let firstMember = headMember plan
          secondMember = firstReconcilePlanMembers plan !! 1
          firstReceipt = must (mkFirstReconcileReceipt firstMember "vault-v1" "target-ref-1")
          divergentReceipt = must (mkFirstReconcileReceipt firstMember "vault-v1" "different-ref")
          secondReceipt = must (mkFirstReconcileReceipt secondMember "vault-v2" "target-ref-2")
          initial = initialFirstReconcileJournal plan
          committed = must (appendFirstReconcileReceipt firstReceipt initial)
      appendFirstReconcileReceipt firstReceipt committed `shouldBe` Right committed
      appendFirstReconcileReceipt divergentReceipt committed
        `shouldBe` Left (FirstReconcileJournalReceiptConflict 0)
      appendFirstReconcileReceipt secondReceipt initial
        `shouldBe` Left (FirstReconcileJournalReceiptRejected FirstReconcileReceiptWrongMember)

    it "keeps recovery pending past the final member until an explicit settlement" $ do
      let complete = must (foldM appendMember (initialFirstReconcileJournal plan) (firstReconcilePlanMembers plan))
          appendMember journal member =
            appendFirstReconcileReceipt (must (mkFirstReconcileReceipt member "vault-v1" "target-ref")) journal
          recovered = must (decodeFirstReconcileJournal (encodeFirstReconcileJournal complete))
          settled = must (settleFirstReconcileJournal recovered)
      firstReconcileJournalComplete recovered `shouldBe` True
      firstReconcileJournalRecoveryPending recovered `shouldBe` True
      firstReconcileJournalRecoveryPending settled `shouldBe` False
      decodeFirstReconcileJournal (encodeFirstReconcileJournal settled) `shouldBe` Right settled
      settleFirstReconcileJournal settled `shouldBe` Right settled
      settleFirstReconcileJournal (initialFirstReconcileJournal plan)
        `shouldBe` Left FirstReconcileJournalRecoveryIncomplete

    it "preserves canonical v1 bytes and upgrades an unfinished legacy journal on its next receipt" $ do
      let initial = initialFirstReconcileJournal plan
          legacyBytes = ByteString.init (ByteString.drop 2 (encodeFirstReconcileJournal initial))
          legacy = must (decodeFirstReconcileJournal legacyBytes)
          receipt = must (mkFirstReconcileReceipt (headMember plan) "vault-v1" "target-ref")
          advanced = must (appendFirstReconcileReceipt receipt legacy)
      ByteString.take 2 (encodeFirstReconcileJournal initial) `shouldBe` ByteString.pack [131, 2]
      encodeFirstReconcileJournal legacy `shouldBe` legacyBytes
      firstReconcileJournalRecoveryPending legacy `shouldBe` True
      ByteString.take 2 (encodeFirstReconcileJournal advanced) `shouldBe` ByteString.pack [131, 2]
      firstReconcileJournalRecoveryPending
        (must (decodeFirstReconcileJournal (encodeFirstReconcileJournal advanced)))
        `shouldBe` True

    it "treats a completed v1 journal as settled without reminting retired credentials" $ do
      let complete = must (foldM appendMember (initialFirstReconcileJournal plan) (firstReconcilePlanMembers plan))
          appendMember journal member =
            appendFirstReconcileReceipt (must (mkFirstReconcileReceipt member "vault-v1" "target-ref")) journal
          legacyBytes = ByteString.init (ByteString.drop 2 (encodeFirstReconcileJournal complete))
          legacy = must (decodeFirstReconcileJournal legacyBytes)
      firstReconcileJournalComplete legacy `shouldBe` True
      firstReconcileJournalRecoveryPending legacy `shouldBe` False
      encodeFirstReconcileJournal legacy `shouldBe` legacyBytes
      settleFirstReconcileJournal legacy `shouldBe` Right legacy

    it "rejects a settled v2 envelope whose receipt cursor is incomplete" $ do
      let encoded = encodeFirstReconcileJournal (initialFirstReconcileJournal plan)
      decodeFirstReconcileJournal (ByteString.snoc (ByteString.init encoded) 245)
        `shouldBe` Left FirstReconcileJournalRecoveryIncomplete

    it "rejects corrupt, trailing, and over-bound journal bytes" $ do
      let encoded = encodeFirstReconcileJournal (initialFirstReconcileJournal plan)
      decodeFirstReconcileJournal (ByteString.snoc encoded 0)
        `shouldSatisfy` either (const True) (const False)
      decodeFirstReconcileJournal (ByteString.replicate (32 * 1024 + 1) 0)
        `shouldBe` Left (FirstReconcileJournalTooLarge (32 * 1024 + 1) (32 * 1024))

    it "initializes and advances the retained first-reconcile journal with CAS semantics" $ do
      store <- newIORef Nothing
      let adapter = fakeFirstReconcileJournalAdapter store
          coordinate = firstReconcileJournalCoordinate
          firstReceipt =
            must
              ( mkFirstReconcileReceipt
                  (headMember plan)
                  "vault-v1"
                  "target-ref-1"
              )
          expectedInitial = initialFirstReconcileJournal plan
          expectedAdvanced = must (appendFirstReconcileReceipt firstReceipt expectedInitial)
      initializeFirstReconcileJournalStore adapter coordinate plan
        `shouldReturn` Right (FirstReconcileJournalStoreApplied journalVersionOne expectedInitial)
      appendFirstReconcileJournalStore adapter coordinate firstReceipt
        `shouldReturn` Right (FirstReconcileJournalStoreApplied journalVersionTwo expectedAdvanced)
      appendFirstReconcileJournalStore adapter coordinate firstReceipt
        `shouldReturn` Right (FirstReconcileJournalStoreAlreadyCurrent expectedAdvanced)

    it "keeps journal CAS conflicts and endpoint-unready observations typed" $ do
      let conflictAdapter =
            ModelBCasAdapter
              { modelBObserve = \_ -> pure ModelBMissing
              , modelBCompareAndSwap = \_ -> pure (ModelBCasConflict ModelBMissing)
              }
          unreadyAdapter =
            ModelBCasAdapter
              { modelBObserve = \_ -> pure (ModelBEndpointUnready "authority endpoint warming")
              , modelBCompareAndSwap = \_ -> pure (ModelBCasEndpointUnready "authority endpoint warming")
              }
      initializeFirstReconcileJournalStore conflictAdapter firstReconcileJournalCoordinate plan
        `shouldReturn` Left FirstReconcileJournalStoreConcurrentWrite
      initializeFirstReconcileJournalStore unreadyAdapter firstReconcileJournalCoordinate plan
        `shouldReturn` Left (FirstReconcileJournalStoreEndpointUnready "authority endpoint warming")

    it
      "admits Authority-backup installation only through the member-zero genesis permit and returns typed establishment inputs"
      $ do
        let cursor0 = initialFirstReconcileCursor plan
            genesisPlan = GenesisPlan "genesis-plan-digest" "authority-backup-store/home"
            genesisPermit =
              must
                ( mkGenesisBackupPermit
                    genesisPlan
                    plan
                    cursor0
                    (must (mkOperatorMaterialPermitId "permit-genesis-backup"))
                    (must (mkOperatorMaterialOperationId "op-genesis-backup"))
                    generationOne
                    (authorityTimeFromMicros 1000)
                    "signed-genesis-permit"
                )
        genesisBackupPermitDescriptor genesisPermit
          `shouldBe` awsCredentialDescriptor AuthorityBackupStoreCredential
        firstReconcilePlanMemberAction (genesisBackupPermitFirstReconcileMember genesisPermit)
          `shouldBe` EstablishAuthorityBackupMember
        validateGenesisBackupPermit now genesisPermit `shouldBe` Right ()
        mkAwsOperatorMaterialRequest
          AuthorityBackupStoreCredential
          InstallOperatorMaterial
          (must (mkOperatorMaterialOperationId "forbidden-normal-backup"))
          generationOne
          `shouldBe` Left AuthorityBackupInstallRequiresGenesisPermit

        events <- newIORef []
        inventories <-
          newIORef
            [ observedAccessKeyInventory []
            , observedAccessKeyInventory []
            , observedAccessKeyInventory [replacementKey]
            ]
        createResults <-
          newIORef [AwsAccessKeyCreated replacementKey replacementMaterial]
        framed <-
          case withAwsAdminIngressFrame "bounded-admin-frame" id of
            Left err -> expectationFailure ("frame refused: " ++ show err) >> error "unreachable"
            Right frame -> pure frame
        result <-
          runGenesisBackupProvisioner
            (fakeBoundary events inventories createResults)
            (fakeTargetClient events)
            (fixtureAwsRegion FixtureUsEast1)
            now
            genesisPermit
            framed
        case result of
          Left err -> expectationFailure ("genesis provisioning failed: " ++ show err)
          Right provisioned -> do
            genesisBackupProvisioningTargetGenerationReceipt provisioned
              `shouldSatisfy` \(TargetAgentGenerationReceipt value) ->
                "authority-backup-store:1:7:" `Text.isPrefixOf` value
            let establishment = genesisBackupProvisioningEstablishmentInput provisioned
            genesisBackupEstablishmentPlan establishment `shouldBe` genesisPlan
            targetMaterialReceiptTarget
              (genesisBackupEstablishmentTargetReceipt establishment)
              `shouldBe` AuthorityBackupStoreTarget

    it "attests the exact UID/image/SA/permit/deadline/heartbeat and refuses stale heartbeat" $ do
      let intent = mkCredentialProvisionerJobIntent imageDigest lifecyclePermit
          observed = validPodObservation lifecyclePermit intent
      attestCredentialProvisionerPod now 20 intent observed
        `shouldSatisfy` either (const False) (const True)
      attestCredentialProvisionerPod
        now
        5
        intent
        observed
        `shouldBe` Left CredentialProvisionerHeartbeatStale
      attestCredentialProvisionerPod
        now
        20
        intent
        observed {rawCredentialProvisionerServiceAccount = "default"}
        `shouldBe` Left CredentialProvisionerServiceAccountMismatch

    it
      "persists intent, proves an empty inventory, and repairs only its own ambiguous create before remint"
      $ do
        events <- newIORef []
        inventories <-
          newIORef
            [ observedAccessKeyInventory []
            , observedAccessKeyInventory []
            , observedAccessKeyInventory [lostKey]
            , observedAccessKeyInventory []
            , observedAccessKeyInventory []
            , observedAccessKeyInventory []
            , observedAccessKeyInventory [replacementKey]
            ]
        createResults <-
          newIORef
            [ AwsAccessKeyCreateResponseLost AwsAccessKeyCreateDispatchAmbiguous
            , AwsAccessKeyCreated replacementKey replacementMaterial
            ]
        let boundary = fakeBoundary events inventories createResults
            client = fakeTargetClient events
        framed <-
          case withAwsAdminIngressFrame "bounded-admin-frame" id of
            Left err -> expectationFailure ("frame refused: " ++ show err) >> error "unreachable"
            Right frame -> pure frame
        result <-
          runAwsOperatorMaterialProvisioner
            boundary
            client
            (fixtureAwsRegion FixtureUsEast1)
            lifecyclePermit
            framed
        result `shouldSatisfy` either (const False) (const True)
        actualEvents <- readIORef events
        actualEvents
          `shouldBe` [ BeganSession
                     , PersistedIntent
                     , ObservedInventory
                     , WaitedVisibility
                     , ObservedInventory
                     , CreatedKey
                     , ObservedInventory
                     , DeletedKey "LOSTKEY1"
                     , WaitedVisibility
                     , ObservedInventory
                     , ObservedInventory
                     , WaitedVisibility
                     , ObservedInventory
                     , CreatedKey
                     , ObservedInventory
                     , HandedToAgent
                     , CommittedReceipt
                     , RevokedSession
                     , DeletedJob
                     , ObservedPodAbsence
                     ]

    it "refuses install when an existing principal key is observed and never deletes it" $ do
      events <- newIORef []
      inventories <- newIORef [observedAccessKeyInventory [oldKey]]
      createResults <- newIORef []
      result <-
        runAwsOperatorMaterialProvisioner
          (fakeBoundary events inventories createResults)
          (fakeTargetClient events)
          (fixtureAwsRegion FixtureUsEast1)
          lifecyclePermit
          awsFrame
      result `shouldBe` Left CredentialProvisionerInstallRequiresEmptyInventory
      readIORef events
        `shouldReturn` [ BeganSession
                       , PersistedIntent
                       , ObservedInventory
                       , RevokedSession
                       , DeletedJob
                       , ObservedPodAbsence
                       ]

    it "makes rotation unrepresentable until committed-generation retirement ordering exists" $ do
      events <- newIORef []
      inventories <- newIORef []
      createResults <- newIORef []
      result <-
        runAwsOperatorMaterialProvisioner
          (fakeBoundary events inventories createResults)
          (fakeTargetClient events)
          (fixtureAwsRegion FixtureUsEast1)
          rotationPermit
          awsFrame
      result `shouldBe` Left CredentialProvisionerRotationRequiresRetirementProtocol
      readIORef events
        `shouldReturn` [ BeganSession
                       , RevokedSession
                       , DeletedJob
                       , ObservedPodAbsence
                       ]

    it "rejects a create whose inventory identity disagrees with its secret response" $ do
      events <- newIORef []
      inventories <-
        newIORef
          [ observedAccessKeyInventory []
          , observedAccessKeyInventory []
          ]
      createResults <-
        newIORef [AwsAccessKeyCreated replacementKey mismatchedMaterial]
      result <-
        runAwsOperatorMaterialProvisioner
          (fakeBoundary events inventories createResults)
          (fakeTargetClient events)
          (fixtureAwsRegion FixtureUsEast1)
          lifecyclePermit
          awsFrame
      result `shouldBe` Left CredentialProvisionerCreatedAccessKeyIdMismatch
      readIORef events
        `shouldReturn` [ BeganSession
                       , PersistedIntent
                       , ObservedInventory
                       , WaitedVisibility
                       , ObservedInventory
                       , CreatedKey
                       , RevokedSession
                       , DeletedJob
                       , ObservedPodAbsence
                       ]

    it
      "revokes the worker token after every authenticated terminal path and requires exact absence before receipts"
      $ do
        forM_
          [ ExternalMaterialWorkerAuthorityKeyUnavailable
          , ExternalMaterialWorkerPermitRejected
          , ExternalMaterialWorkerCustodyHandoffUnavailable
          ]
          $ \workerError -> do
            revocations <- newIORef (0 :: Int)
            result <-
              finishExternalMaterialWorkerSession
                (pure (Left workerError :: Either ExternalMaterialWorkerError ()))
                (modifyIORef' revocations (+ 1) >> pure (Right ()))
                (pure (Right True))
            result `shouldBe` Left workerError
            readIORef revocations `shouldReturn` 1
        revocations <- newIORef (0 :: Int)
        result <-
          finishExternalMaterialWorkerSession
            (pure (Right () :: Either ExternalMaterialWorkerError ()))
            ( modifyIORef' revocations (+ 1)
                >> pure (Left ExternalMaterialWorkerSessionRevocationFailed)
            )
            (pure (Right True))
        -- The revoke response is provisional: an exact independent absence
        -- observation closes an applied-but-response-lost revoke safely.
        result `shouldBe` Right ()
        readIORef revocations `shouldReturn` 1
        finishExternalMaterialWorkerSession
          (pure (Right () :: Either ExternalMaterialWorkerError ()))
          (pure (Left ExternalMaterialWorkerSessionRevocationFailed))
          (pure (Right False))
          `shouldReturn` Left ExternalMaterialWorkerSessionRevocationFailed

    it "keeps plaintext ingress out of long-lived control-plane handlers" $ do
      targetMaterial <-
        readFile
          ( "src"
              </> "Prodbox"
              </> "Lifecycle"
              </> "CredentialProvisioner"
              </> "TargetMaterial.hs"
          )
      runtime <- readFile ("src" </> "Prodbox" </> "ControlPlane" </> "Runtime.hs")
      job <-
        readFile
          ( "src"
              </> "Prodbox"
              </> "Lifecycle"
              </> "CredentialProvisioner"
              </> "KubernetesJob.hs"
          )
      targetIngressEndpoint <-
        doesFileExist
          ( "src"
              </> "Prodbox"
              </> "ControlPlane"
              </> "ExternalMaterialTargetEndpoint.hs"
          )
      targetIngressClient <-
        doesFileExist
          ( "src"
              </> "Prodbox"
              </> "ControlPlane"
              </> "ExternalMaterialTargetClient.hs"
          )
      targetMaterial `shouldNotContain` "registeredTargetMaterialClient"
      runtime `shouldNotContain` "targetMaterialAuthenticatedHandler"
      job `shouldContain` "encodeExternalMaterialWorkerIngress"
      job `shouldNotContain` "data ExternalMaterialWorkerIngress"
      targetIngressEndpoint `shouldBe` False
      targetIngressClient `shouldBe` False

    it
      "parses each closed worker schema and binds every schema-specific attested metadata argument"
      $ do
        case execParserPure defaultPrefs parserInfo externalWorkerArgv of
          Success
            Options
              { optRequest =
                RunNative
                  ( NativeCredentialProvisioner
                      ( CredentialProvisionerExternalAcmeEabRun
                          options
                          PlanOptions {dryRun = True, planFile = Nothing}
                        )
                    )
              } -> do
              externalMaterialWorkerPermitId options `shouldBe` "permit-example"
              externalMaterialWorkerRequestDigest options `shouldBe` Text.replicate 64 "a"
              externalMaterialWorkerDeadlineMicros options `shouldBe` 123
              externalMaterialWorkerPodUidFile options `shouldBe` "/run/prodbox/pod-uid"
              externalMaterialWorkerServiceAccountTokenFile options
                `shouldBe` "/run/prodbox/token"
          _ -> expectationFailure "exact external-acme-eab worker argv did not parse"
        case execParserPure defaultPrefs parserInfo awsAdminWorkerArgv of
          Success
            Options
              { optRequest =
                RunNative
                  ( NativeCredentialProvisioner
                      ( CredentialProvisionerAwsAdminRun
                          options
                          PlanOptions {dryRun = True, planFile = Nothing}
                        )
                    )
              } -> do
              awsAdminWorkerExpectedMode options `shouldBe` AwsAdminNormalMode
              awsAdminWorkerExpectedOperationId options `shouldBe` "operation-example"
              awsAdminWorkerExpectedPermitId options `shouldBe` "permit-example"
              awsAdminWorkerExpectedRequestDigest options `shouldBe` Text.replicate 64 "a"
              awsAdminWorkerExpectedDeadlineMicros options `shouldBe` 123
              awsAdminWorkerExpectedImageDigest options
                `shouldBe` ("sha256:" <> Text.replicate 64 "b")
              awsAdminWorkerTargetImageRepository options
                `shouldBe` "registry.example.invalid/prodbox"
              awsAdminWorkerExpectedAuthorityScope options `shouldBe` "home"
              awsAdminWorkerExpectedAuthorityEndpoint options
                `shouldBe` "https://lifecycle-authority.example.invalid"
              awsAdminWorkerPodNameFile options `shouldBe` "/run/prodbox/pod-name"
              awsAdminWorkerPodUidFile options `shouldBe` "/run/prodbox/pod-uid"
              awsAdminWorkerServiceAccountTokenFile options `shouldBe` "/run/prodbox/token"
          Failure _ -> expectationFailure "exact aws-admin worker argv did not parse"
          CompletionInvoked _ -> expectationFailure "unexpected completion result"
          _ -> expectationFailure "AWS-admin worker parsed to the wrong closed command"

    goldenTest
      "renders the external-acme-eab dry-run plan without touching stdin"
      "test/golden/plans/credential-provisioner-external-acme-eab.txt"
      (pure (BL8.pack credentialProvisionerRunPlan))

    goldenTest
      "renders the AWS-admin dry-run plan without touching stdin"
      "test/golden/plans/credential-provisioner-aws-admin.txt"
      (pure (BL8.pack awsAdminCredentialProvisionerRunPlan))

    it
      "renders an inert-by-default, secret-free, digest-pinned one-shot chart with separate ingress identities"
      $ do
        values <- readFile (chartRoot </> "values.yaml")
        job <- readFile (chartRoot </> "templates" </> "job.yaml")
        serviceAccount <- readFile (chartRoot </> "templates" </> "serviceaccount.yaml")
        policy <- readFile (chartRoot </> "templates" </> "networkpolicy.yaml")
        authorityPolicy <-
          readFile
            ( "charts"
                </> "lifecycle-authority"
                </> "templates"
                </> "networkpolicy.yaml"
            )
        values `shouldContain` "enabled: false"
        job `shouldContain` "backoffLimit: 0"
        job `shouldContain` "@{{ .Values.image.digest }}"
        job `shouldContain` "stdin: true"
        job `shouldContain` "stdinOnce: true"
        job `shouldContain` "--mode"
        job `shouldContain` "--operation-id"
        job `shouldContain` "--authority-scope"
        job `shouldContain` "--authority-endpoint"
        job `shouldContain` "--target-worker-image-repository"
        job `shouldContain` "path: pod-name"
        job `shouldContain` "fieldPath: metadata.uid"
        job `shouldContain` "mountPath: /var/run/secrets/kubernetes.io/serviceaccount"
        job `shouldContain` "name: kube-root-ca.crt"
        job `shouldContain` "fieldPath: metadata.namespace"
        policy `shouldContain` "range .Values.kubernetesApiEgress.addresses"
        policy `shouldContain` ".Values.kubernetesApiEgress.port"
        job `shouldNotContain` "env:"
        job `shouldNotContain` "kind: Secret"
        serviceAccount `shouldContain` "automountServiceAccountToken: false"
        policy `shouldContain` "ingress: []"
        policy `shouldContain` "kubernetes.io/metadata.name: vault"
        -- Sprint 3.34: the Vault egress port is a values binding, not a
        -- restated literal.
        policy `shouldContain` "port: {{ .Values.ports.vault }}"
        policy `shouldContain` "metadata.name: target-secret-agent"
        policy `shouldContain` "app.kubernetes.io/name: prodbox-target-secret-agent"
        policy `shouldContain` "metadata.name: lifecycle-authority"
        policy `shouldContain` "app.kubernetes.io/name: prodbox-lifecycle-authority"
        authorityPolicy `shouldContain` "metadata.name: credential-provisioner"
        authorityPolicy `shouldContain` "app.kubernetes.io/name: prodbox-credential-provisioner"
        (values <> job <> serviceAccount <> policy)
          `shouldNotContain` legacySharedAwsPath
 where
  plan = defaultFirstReconcileProvisioningPlan (authorityTimeFromMicros 1000)
  now = authorityTimeFromMicros 100
  lifecycleRequest = awsRequest LifecycleProviderCredential InstallOperatorMaterial "op-lifecycle"
  tlsRequest = awsRequest TlsRetentionStoreCredential InstallOperatorMaterial "op-tls"
  eabRequest =
    mkExternalAcmeEabRequest
      InstallOperatorMaterial
      (must (mkOperatorMaterialOperationId "op-eab"))
      generationOne
  lifecyclePermit =
    must
      ( mkOperatorMaterialPermit
          (must (mkOperatorMaterialPermitId "permit-lifecycle"))
          lifecycleRequest
          (authorityTimeFromMicros 1000)
          Nothing
          "signed-permit"
      )
  rotationPermit =
    must
      ( mkOperatorMaterialPermit
          (must (mkOperatorMaterialPermitId "permit-lifecycle-rotation"))
          (awsRequest LifecycleProviderCredential RotateOperatorMaterial "op-lifecycle-rotation")
          (authorityTimeFromMicros 1000)
          Nothing
          "signed-rotation-permit"
      )
  imageDigest =
    must
      ( mkCredentialProvisionerImageDigest
          "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
      )

awsFrame :: OperatorMaterialIngressFrame 'AwsAdminProvisioningIngress
awsFrame =
  must (withAwsAdminIngressFrame "bounded-admin-frame" id)

awsRequest
  :: AwsCredentialClass
  -> OperatorMaterialAction
  -> Text
  -> OperatorMaterialRequest 'AwsAdminProvisioningIngress
awsRequest credentialClass action operationId =
  must
    ( mkAwsOperatorMaterialRequest
        credentialClass
        action
        (must (mkOperatorMaterialOperationId operationId))
        generationOne
    )

generationOne :: CredentialGeneration
generationOne = must (mkCredentialGeneration 1)

headMember :: FirstReconcileProvisioningPlan -> FirstReconcilePlanMember
headMember provisioningPlan = case firstReconcilePlanMembers provisioningPlan of
  member : _ -> member
  [] -> error "compiled first-reconcile plan is empty"

nextMember :: FirstReconcileProvisioningPlan -> FirstReconcileCursor -> FirstReconcilePlanMember
nextMember provisioningPlan cursor =
  case must (nextFirstReconcileMember provisioningPlan cursor) of
    Just member -> member
    Nothing -> error "compiled first-reconcile plan ended unexpectedly"

validPodObservation
  :: OperatorMaterialPermit 'AwsAdminProvisioningIngress
  -> CredentialProvisionerJobIntent 'AwsAdminProvisioningIngress
  -> RawCredentialProvisionerPodObservation
validPodObservation permit intent =
  RawCredentialProvisionerPodObservation
    { rawCredentialProvisionerJobName = credentialProvisionerJobName intent
    , rawCredentialProvisionerJobUid = "fixture-job-uid-1"
    , rawCredentialProvisionerPodUid = "fixture-pod-uid-1"
    , rawCredentialProvisionerImageDigest =
        "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    , rawCredentialProvisionerServiceAccount = "prodbox-credential-provisioner"
    , rawCredentialProvisionerServiceAccountUid =
        "fixture-service-account-uid-1"
    , rawCredentialProvisionerSchema = AwsAdminProvisioningIngress
    , rawCredentialProvisionerPermitId = "permit-lifecycle"
    , rawCredentialProvisionerRequestDigest = operatorMaterialPermitRequestDigest permit
    , rawCredentialProvisionerPlanBinding = Nothing
    , rawCredentialProvisionerDeadline = authorityTimeFromMicros 1000
    , rawCredentialProvisionerHeartbeat = authorityTimeFromMicros 90
    , rawCredentialProvisionerPhase = "Running"
    , rawCredentialProvisionerContainerReady = True
    , rawCredentialProvisionerRestartCount = 0
    , rawCredentialProvisionerDeletionTimestamp = Nothing
    }

data FakeEvent
  = BeganSession
  | PersistedIntent
  | ObservedInventory
  | DeletedKey !Text
  | WaitedVisibility
  | CreatedKey
  | HandedToAgent
  | CommittedReceipt
  | RevokedSession
  | DeletedJob
  | ObservedPodAbsence
  deriving (Eq, Show)

fakeBoundary
  :: IORef [FakeEvent]
  -> IORef [AccessKeyInventoryObservation]
  -> IORef [AwsAccessKeyCreateResult]
  -> CredentialProvisionerBoundary IO
fakeBoundary events inventories createResults =
  mkCredentialProvisionerBoundary
    (\_ -> append BeganSession >> pure (Right awsSession))
    (\_ -> pure (Right externalSession))
    (\_ -> append PersistedIntent >> pure (Right ()))
    (\_ -> append ObservedInventory >> pop inventories)
    (\_ keyId -> append (DeletedKey (provisionedAccessKeyIdText keyId)) >> pure (Right ()))
    (append WaitedVisibility >> pure (Right ()))
    (\_ -> append CreatedKey >> pop createResults)
    (\_ _ -> pure (Left "unexpected revoke"))
    (\_ _ -> pure (Left "unexpected external revoke"))
    (\_ -> append CommittedReceipt >> pure (Right ()))
    (\_ -> pure (Right ()))
    (\_ -> append RevokedSession >> pure (Right ()))
    (\_ -> pure (Right ()))
    (append DeletedJob >> pure (Right ()))
    (append ObservedPodAbsence >> pure (Right True))
 where
  append event = modifyIORef' events (<> [event])
  awsSession = must (mkProvisionerIngressSession "aws-session")
  externalSession = must (mkProvisionerIngressSession "eab-session")

fakeTargetClient :: IORef [FakeEvent] -> TargetMaterialClient IO
fakeTargetClient events =
  mkTargetMaterialClient $ \handoff -> do
    modifyIORef' events (<> [HandedToAgent])
    pure
      ( Right
          ( withTargetMaterialHandoff handoff $ \_ _ target generation _ ->
              mkTargetMaterialReceipt target generation 7
          )
      )

pop :: IORef [value] -> IO value
pop ref = do
  values <- readIORef ref
  case values of
    [] -> error "fake sequence exhausted"
    value : rest -> do
      modifyIORef' ref (const rest)
      pure value

oldKey, lostKey, replacementKey :: ProvisionedAccessKeyId
oldKey = must (mkProvisionedAccessKeyId "OLDKEY1")
lostKey = must (mkProvisionedAccessKeyId "LOSTKEY1")
replacementKey = must (mkProvisionedAccessKeyId "NEWKEY1")

replacementMaterial :: CreatedAwsAccessKey
replacementMaterial = must (mkCreatedAwsAccessKey "NEWKEY1" "one-time-secret")

mismatchedMaterial :: CreatedAwsAccessKey
mismatchedMaterial = must (mkCreatedAwsAccessKey "OTHERKEY1" "one-time-secret")

legacySharedAwsPath :: String
legacySharedAwsPath = "secret/gateway/" <> "gateway/aws"

chartRoot :: FilePath
chartRoot = "charts" </> "credential-provisioner"

externalWorkerArgv :: [String]
externalWorkerArgv =
  [ "credential-provisioner"
  , "run"
  , "--ingress-schema"
  , "external-acme-eab"
  , "--permit-id"
  , "permit-example"
  , "--request-digest"
  , replicate 64 'a'
  , "--deadline-micros"
  , "123"
  , "--pod-uid-file"
  , "/run/prodbox/pod-uid"
  , "--service-account-token-file"
  , "/run/prodbox/token"
  , "--dry-run"
  ]

awsAdminWorkerArgv :: [String]
awsAdminWorkerArgv =
  [ "credential-provisioner"
  , "run"
  , "--ingress-schema"
  , "aws-admin"
  , "--mode"
  , "normal"
  , "--operation-id"
  , "operation-example"
  , "--permit-id"
  , "permit-example"
  , "--request-digest"
  , replicate 64 'a'
  , "--deadline-micros"
  , "123"
  , "--image-digest"
  , "sha256:" <> replicate 64 'b'
  , "--target-worker-image-repository"
  , "registry.example.invalid/prodbox"
  , "--authority-scope"
  , "home"
  , "--authority-endpoint"
  , "https://lifecycle-authority.example.invalid"
  , "--pod-name-file"
  , "/run/prodbox/pod-name"
  , "--pod-uid-file"
  , "/run/prodbox/pod-uid"
  , "--service-account-token-file"
  , "/run/prodbox/token"
  , "--dry-run"
  ]

roleFixtureOutcome
  :: IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> SignedHttpRequest
  -> IO HttpOutcome
roleFixtureOutcome trustRef userPolicyRef rolePolicyRef request =
  roleFixtureOutcomeWithTrustReadBack
    id
    trustRef
    userPolicyRef
    rolePolicyRef
    request

roleFixtureOutcomeWithTrustReadBack
  :: (Text -> Text)
  -> IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> SignedHttpRequest
  -> IO HttpOutcome
roleFixtureOutcomeWithTrustReadBack transformTrust =
  roleFixtureOutcomeWithReadBack transformTrust (pure (Just "3600"))

roleFixtureOutcomeWithReadBack
  :: (Text -> Text)
  -> IO (Maybe Text)
  -> IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> IORef (Maybe Text)
  -> SignedHttpRequest
  -> IO HttpOutcome
roleFixtureOutcomeWithReadBack transformTrust observeMaximum trustRef userPolicyRef rolePolicyRef request =
  case formValue "Action" request of
    Just "GetUser" -> ok getUser
    Just "TagUser" -> ok "<TagUserResponse/>"
    Just "ListUserTags" -> ok listTags
    Just "PutUserPolicy" -> storePolicy userPolicyRef "<PutUserPolicyResponse/>"
    Just "GetUserPolicy" -> readPolicy userPolicyRef "GetUserPolicy"
    Just "GetRole" -> do
      trust <- readIORef trustRef
      case trust of
        Nothing -> pure noSuchEntity
        Just document -> do
          maximumSeconds <- observeMaximum
          ok (getRole (transformTrust document) maximumSeconds)
    Just "CreateRole"
      | formValue "MaxSessionDuration" request == Just "3600" ->
          storeNamedPolicy trustRef "AssumeRolePolicyDocument" "<CreateRoleResponse/>"
    Just "UpdateAssumeRolePolicy" ->
      storeNamedPolicy trustRef "PolicyDocument" "<UpdateAssumeRolePolicyResponse/>"
    Just "PutRolePolicy" -> storePolicy rolePolicyRef "<PutRolePolicyResponse/>"
    Just "GetRolePolicy" -> readPolicy rolePolicyRef "GetRolePolicy"
    other ->
      pure
        ( HttpOutcome
            500
            []
            ( "<Error><Code>UnexpectedAction</Code><Message>"
                <> encodeUtf8 (Text.pack (show other))
                <> "</Message></Error>"
            )
        )
 where
  ok body = pure (HttpOutcome 200 [] body)
  getUser =
    "<GetUserResponse><GetUserResult><User>"
      <> "<UserName>prodbox-lifecycle-provider</UserName>"
      <> "<UserId>AIDALIFECYCLE</UserId>"
      <> "<Arn>arn:aws:iam::123456789012:user/prodbox-lifecycle-provider</Arn>"
      <> "</User></GetUserResult></GetUserResponse>"
  listTags =
    "<ListUserTagsResponse><ListUserTagsResult><Tags>"
      <> "<member><Key>prodbox.io/managed-by</Key><Value>prodbox</Value></member>"
      <> "<member><Key>prodbox.io/credential-class</Key><Value>lifecycle-provider</Value></member>"
      <> "</Tags><IsTruncated>false</IsTruncated></ListUserTagsResult></ListUserTagsResponse>"
  noSuchEntity =
    HttpOutcome
      404
      []
      "<ErrorResponse><Error><Code>NoSuchEntity</Code><Message>missing</Message></Error></ErrorResponse>"
  storePolicy ref response = storeNamedPolicy ref "PolicyDocument" response
  storeNamedPolicy ref field response = case formValue field request of
    Nothing -> pure (HttpOutcome 400 [] "<Error><Code>MissingPolicy</Code></Error>")
    Just document -> writeIORef ref (Just document) >> ok response
  readPolicy ref action = do
    current <- readIORef ref
    case current of
      Nothing -> pure noSuchEntity
      Just document ->
        ok
          ( "<"
              <> action
              <> "Response><"
              <> action
              <> "Result><PolicyDocument>"
              <> urlEncode True (encodeUtf8 document)
              <> "</PolicyDocument></"
              <> action
              <> "Result></"
              <> action
              <> "Response>"
          )
  getRole trust maximumSeconds =
    "<GetRoleResponse><GetRoleResult><Role>"
      <> "<RoleName>prodbox-lifecycle-provider</RoleName>"
      <> "<Arn>arn:aws:iam::123456789012:role/prodbox-lifecycle-provider</Arn>"
      <> "<AssumeRolePolicyDocument>"
      <> urlEncode True (encodeUtf8 trust)
      <> "</AssumeRolePolicyDocument>"
      <> maybe
        ""
        (\seconds -> "<MaxSessionDuration>" <> encodeUtf8 seconds <> "</MaxSessionDuration>")
        maximumSeconds
      <> "</Role></GetRoleResult></GetRoleResponse>"

-- | A Lifecycle-provider session whose first @refusals@ CreateRole calls IAM
-- refuses as malformed, the way it refused a trust policy naming a user created
-- moments earlier, and which then behaves as the fixture does.
malformedRoleSession :: Int -> IO (ProductionIamSession, IORef Int, IORef Int)
malformedRoleSession refusals = do
  trustRef <- newIORef Nothing
  userPolicyRef <- newIORef Nothing
  rolePolicyRef <- newIORef Nothing
  refusalsLeft <- newIORef refusals
  pauses <- newIORef 0
  let iamProgram =
        must
          ( mkLifecycleProviderIamProgram
              (fixtureAwsRegion FixtureUsWest2)
              "123456789012"
              "prodbox-lifecycle-provider"
          )
      sender request = case formValue "Action" request of
        Just "CreateRole" -> do
          left <- readIORef refusalsLeft
          if left > 0
            then do
              writeIORef refusalsLeft (left - 1)
              pure
                ( Right
                    ( HttpOutcome
                        400
                        []
                        "<Error><Code>MalformedPolicyDocument</Code><Message>Invalid principal in policy</Message></Error>"
                    )
                )
            else Right <$> roleFixtureOutcome trustRef userPolicyRef rolePolicyRef request
        _ -> Right <$> roleFixtureOutcome trustRef userPolicyRef rolePolicyRef request
      session =
        must
          ( openProductionIamSessionWithSender
              iamProgram
              (adminCredentials (fixtureAwsRegion FixtureUsWest2))
              sender
          )
  pure (session, refusalsLeft, pauses)

scopedIamProgram :: CredentialIamProgram
scopedIamProgram =
  must
    ( mkDeploymentLifecycleProviderIamProgram
        (must (mkAuthorityScope "prodbox-t-owned"))
        (fixtureAwsRegion FixtureUsWest2)
        "123456789012"
        Nothing
    )

scopedIamOwner :: ByteString.ByteString
scopedIamOwner = "6afaae6262984f974cc2b8de5459cdbcb6376bdd745bc2b5905fc58d7fbd9c82"

scopedIamMissing :: HttpOutcome
scopedIamMissing = HttpOutcome 404 [] "<ErrorResponse><Error><Code>NoSuchEntity</Code></Error></ErrorResponse>"

scopedIamUser :: HttpOutcome
scopedIamUser =
  HttpOutcome 200 [] $
    "<User><UserName>"
      <> principal
      <> "</UserName><UserId>AIDAFIXTURE</UserId>"
      <> "<Arn>arn:aws:iam::123456789012:user/"
      <> principal
      <> "</Arn></User>"
 where
  principal = encodeUtf8 (credentialIamProgramPrincipal scopedIamProgram)

scopedIamRole :: HttpOutcome
scopedIamRole =
  HttpOutcome 200 [] $
    "<Role><RoleName>"
      <> principal
      <> "</RoleName>"
      <> "<Arn>arn:aws:iam::123456789012:role/"
      <> principal
      <> "</Arn>"
      <> "<AssumeRolePolicyDocument>"
      <> trust
      <> "</AssumeRolePolicyDocument>"
      <> "<MaxSessionDuration>3600</MaxSessionDuration></Role>"
 where
  principal = encodeUtf8 (credentialIamProgramPrincipal scopedIamProgram)
  trust = urlEncode True (encodeUtf8 (maybe "" id (credentialIamProgramRoleTrustPolicy scopedIamProgram)))

scopedIamTagInventory :: ByteString.ByteString -> ByteString.ByteString -> HttpOutcome
scopedIamTagInventory action owner =
  HttpOutcome 200 [] $
    "<"
      <> result
      <> "><Tags>"
      <> "<member><Key>prodbox.io/managed-by</Key><Value>prodbox</Value></member>"
      <> "<member><Key>prodbox.io/credential-class</Key><Value>lifecycle-provider</Value></member>"
      <> "<member><Key>prodbox.io/authority-scope</Key><Value>"
      <> owner
      <> "</Value></member>"
      <> "</Tags><IsTruncated>false</IsTruncated></"
      <> result
      <> ">"
 where
  result = action <> "Result"

scopedIamSession
  :: [(Text, HttpOutcome)]
  -> IO (ProductionIamSession, IO [SignedHttpRequest], Expectation)
scopedIamSession = scriptedIamSession scopedIamProgram

scriptedIamSession
  :: CredentialIamProgram
  -> [(Text, HttpOutcome)]
  -> IO (ProductionIamSession, IO [SignedHttpRequest], Expectation)
scriptedIamSession program responses = do
  script <- newIORef responses
  sent <- newIORef []
  let sender request = do
        modifyIORef' sent (request :)
        next <- readIORef script
        case next of
          (action, response) : rest -> do
            formValue "Action" request `shouldBe` Just action
            writeIORef script rest
            pure (Right response)
          [] -> do
            expectationFailure ("unexpected IAM request " <> show (formValue "Action" request))
            pure (Right scopedIamMissing)
      session =
        must
          ( openProductionIamSessionWithSender
              program
              (adminCredentials (fixtureAwsRegion FixtureUsWest2))
              sender
          )
      checkFinished = (map fst <$> readIORef script) `shouldReturn` []
  pure (session, reverse <$> readIORef sent, checkFinished)

formValue :: ByteString.ByteString -> SignedHttpRequest -> Maybe Text
formValue field request =
  decodeUtf8 . urlDecode True
    <$> lookup field (splitForm (shrBody request))
 where
  splitForm = fmap splitPair . ByteString8.split '&'
  splitPair pair =
    let (key, remainder) = ByteString8.break (== '=') pair
     in (key, ByteString.drop 1 remainder)

adminCredentials :: Text -> Settings.Credentials
adminCredentials regionValue =
  Settings.Credentials
    "AKIAADMINFORTEST"
    "admin-secret-for-test"
    Nothing
    regionValue

firstReconcileJournalCoordinate
  :: ModelBObjectCoordinate 'ClusterRetained
firstReconcileJournalCoordinate =
  must
    ( mkClusterRetainedCoordinate
        ( must
            ( mkLongLivedCheckpointAuthority
                "home-authority"
                "prodbox-retained"
                "authority"
                "secret/lifecycle"
            )
        )
        "credential-provisioner/first-reconcile"
    )

journalVersionOne, journalVersionTwo :: ModelBObjectVersion
journalVersionOne = must (mkModelBObjectVersion "journal-v1")
journalVersionTwo = must (mkModelBObjectVersion "journal-v2")

fakeFirstReconcileJournalAdapter
  :: IORef (Maybe (ModelBObjectVersion, FirstReconcileJournal))
  -> ModelBCasAdapter 'ClusterRetained IO FirstReconcileJournal
fakeFirstReconcileJournalAdapter store =
  ModelBCasAdapter
    { modelBObserve = \_ -> do
        current <- readIORef store
        pure $ case current of
          Nothing -> ModelBMissing
          Just (version, journal) -> ModelBObserved version journal
    , modelBCompareAndSwap = \request -> do
        current <- readIORef store
        case request of
          ModelBInitialize _ journal -> case current of
            Nothing -> apply journalVersionOne journal
            Just (version, existing) ->
              pure (ModelBCasConflict (ModelBObserved version existing))
          ModelBReplace _ expected journal -> case current of
            Just (actual, _)
              | actual == expected -> apply journalVersionTwo journal
            Nothing -> pure (ModelBCasConflict ModelBMissing)
            Just (actual, existing) ->
              pure (ModelBCasConflict (ModelBObserved actual existing))
          ModelBInitializeGuarded {} ->
            pure (ModelBCasRefusedCorrupt "guarded journal initialization is invalid")
          ModelBReplaceGuarded {} ->
            pure (ModelBCasRefusedCorrupt "guarded journal replacement is invalid")
    }
 where
  apply version journal = do
    modifyIORef' store (const (Just (version, journal)))
    pure (ModelBCasApplied version journal)

must :: (Show errorValue) => Either errorValue value -> value
must = either (error . show) id

providerProductionPath :: FilePath
providerProductionPath = "src/Prodbox/ControlPlane/ProviderProduction.hs"

-- | The one dynamic-verb site the real Provider module declares, so a synthetic
-- source set does not trip the declaration-count check for an unrelated reason.
dynamicSiteText :: String
dynamicSiteText = "x = [\"ses\", verb, \"--rule-set-name\"]"

withDynamicSite :: [(FilePath, Bool, String)] -> [(FilePath, Bool, String)]
withDynamicSite extra = (providerProductionPath, True, dynamicSiteText) : extra
