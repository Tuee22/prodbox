{-# LANGUAGE OverloadedStrings #-}

-- | Install the Lifecycle-provider credential on one selected kind scope
-- through the attested Credential Provisioner.
--
-- This is the scope-bound counterpart of the cascade-era harness flow in
-- @CLI/Cluster@: every input that flow took from the home cluster (the
-- Authority's scope, the Vault the caller signs through, the kubectl
-- environment that starts the Job, the Kubernetes API egress coordinate and
-- the runtime image) comes from the scope instead. The elevated credential is
-- read through the ephemeral ingress, used for one STS identity read and the
-- Job's stdin, and never stored.
module Prodbox.Control.ScopeCredentialProvisioning
  ( provisionLifecycleProvider
  , observeLifecycleProviderTarget
  , renderLifecycleProviderTargetVerdict
  ) where

import Control.Monad (void)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT)
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import Numeric.Natural (Natural)
import Prodbox.Aws.AdminCredentials (acquireAdminAwsCredentials, validateAdminAwsRegion)
import Prodbox.Aws.CredentialHandle (baseCredentialHandleFromSettings)
import Prodbox.Aws.Native.Sts qualified as NativeSts
import Prodbox.Aws.Native.Wire (httpSend)
import Prodbox.Config.BootstrapProjection (BootstrapProjection, bootstrapScope)
import Prodbox.Config.DeploymentScope (scopeKindName)
import Prodbox.Control.ScopeVaultAlias (applyScopeVaultAlias)
import Prodbox.Control.ScopeVaultTransport
  ( ScopeVault (..)
  , renderScopeVaultTransportError
  , withScopeVault
  )
import Prodbox.ControlPlane.AuthorityBackupReconcileProduction
  ( GenesisAwsAdminIntentParameters (..)
  )
import Prodbox.ControlPlane.AwsAdminProvisionerClient (awsAdminProvisionerClient)
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller (LifecycleAuthorityOperator)
  , LifecycleAuthorityAuthentication
  , externalCallerKubernetesSubject
  , renderLifecycleAuthorityAuthenticationError
  , withLifecycleAuthorityAuthenticatedTransportAt
  , withLifecycleAuthorityAuthenticationAtVault
  , withSelectedTargetSecretAgentAuthenticatedTransport
  )
import Prodbox.ControlPlane.ListenPort (controlPlaneListenPort)
import Prodbox.ControlPlane.ProviderAssumedRoleSession (lifecycleProviderRoleName)
import Prodbox.ControlPlane.TargetMaterialClient
  ( observeRegisteredTargetMaterial
  , targetMaterialClient
  )
import Prodbox.ControlPlane.TargetMaterialEndpoint
  ( TargetMaterialObservation (..)
  )
import Prodbox.ControlPlane.TargetMaterialRegistry
  ( AwsCredentialIdentity (AwsLifecycleProvider)
  , TargetSecretId (TargetAwsCredential)
  )
import Prodbox.Lib.ChartPlatform
  ( ResolvedCustomImage (..)
  , readKubernetesApiEgressCoordinateAt
  , resolvedCustomImageTargetAgentIdentity
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminCoordinator (coordinateAwsAdminProvisioning)
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminExecution
  ( AwsAdminWorkerReceiptKind (AwsAdminInstalled, AwsAdminRevoked)
  , awsAdminWorkerReceiptKind
  , awsAdminWorkerReceiptTarget
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminKubernetes
  ( oneShotAwsAdminJobResources
  , productionAwsAdminKubernetesBoundary
  )
import Prodbox.Lifecycle.CredentialProvisioner.AwsAdminPermit
  ( mkScopedLifecycleProviderIamParameters
  )
import Prodbox.Lifecycle.CredentialProvisioner.HarnessCredential
  ( HarnessCredentialConfirmation
  , HarnessCredentialLineage
  , HarnessCredentialResolution (..)
  , HarnessCredentialSlot (HarnessCredentialInstall, HarnessCredentialRevoke)
  , confirmHarnessCredentialOutcome
  , resolveHarnessCredentialSlot
  , resumePendingHarnessCredentialOperation
  )
import Prodbox.Lifecycle.CredentialProvisioner.KubernetesJob
  ( CredentialProvisionerJobConnection (..)
  )
import Prodbox.Lifecycle.CredentialProvisioner.Substrate
  ( kindScopeVaultEgress
  , productionCredentialProvisionerSubstrateBoundaryAt
  , reconcileCredentialProvisionerSubstrateWith
  )
import Prodbox.Lifecycle.Lease (authorityTimeFromMicros)
import Prodbox.Settings (Credentials)
import Prodbox.Settings.Coordinate (mkAwsRegion)
import Prodbox.Vault.Host (TestSecrets (..), loadTestSecrets)

-- | Install or revoke the credential in the given slot. Returns the confirmed Target
-- generation read back independently of the Job's receipt.
provisionLifecycleProvider
  :: BootstrapProjection
  -> FilePath
  -> ResolvedCustomImage
  -> HarnessCredentialLineage
  -> HarnessCredentialSlot
  -> IO (Either String HarnessCredentialConfirmation)
provisionLifecycleProvider projection repoRoot image lineage slot = runExceptT $ do
  secrets <- ExceptT (maybe (Left "no test-secrets.dhall fixture") id <$> loadTestSecrets repoRoot)
  admin <- ExceptT (acquireAdminAwsCredentials repoRoot)
  backendRegion <-
    except (first show (mkAwsRegion (Text.strip (pulumi_state_backend_region secrets))))
  checked <- except (validateAdminAwsRegion (Just backendRegion) admin)
  accountId <- ExceptT (accountOf checked)
  iam <-
    except
      ( first
          show
          ( mkScopedLifecycleProviderIamParameters
              (Text.strip (pulumi_state_backend_region secrets))
              accountId
              lifecycleProviderRoleName
              (nonEmptyText (ses_capture_bucket secrets))
          )
      )
  digest <-
    except
      ( maybe
          (Left "the runtime image has no immutable repository manifest digest")
          Right
          (resolvedCustomImageManifestDigest image)
      )
  agent <- except (resolvedCustomImageTargetAgentIdentity cluster image)
  now <- liftIO currentMicros
  let parameters =
        GenesisAwsAdminIntentParameters
          { genesisIntentIamParameters = iam
          , genesisIntentImageDigest = Text.pack digest
          , genesisIntentAuthorityScope = cluster
          , genesisIntentAuthorityEndpoint =
              Text.pack ("http://lifecycle-authority.lifecycle-authority.svc:" ++ show controlPlaneListenPort)
          , genesisIntentSelectedAgent = agent
          , genesisIntentDeadline = authorityTimeFromMicros (now + 30 * 60 * 1000000)
          }
  ExceptT
    ( flatten
        <$> withScopeVault
          projection
          (inScope parameters iam checked now)
    )
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  target = TargetAwsCredential AwsLifecycleProvider
  expectedKind = case slot of
    HarnessCredentialInstall -> AwsAdminInstalled
    HarnessCredentialRevoke -> AwsAdminRevoked
  imageReference = Text.pack (resolvedCustomImageRepository image ++ ":" ++ resolvedCustomImageTag image)

  inScope parameters iam admin now sv = do
    let environment = scopeVaultKubectlEnvironment sv
    authenticated <-
      withLifecycleAuthorityAuthenticationAtVault
        LifecycleAuthorityOperator
        repoRoot
        cluster
        (scopeVaultAddress sv)
        environment
        (\authentication -> runWith authentication environment parameters iam admin now)
    pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)

  runWith authentication environment parameters iam admin now = runExceptT $ do
    ExceptT (applyScopeVaultAlias environment)
    coordinate <- ExceptT (readKubernetesApiEgressCoordinateAt environment)
    _ <-
      ExceptT
        ( first (("substrate: " ++) . show)
            <$> reconcileCredentialProvisionerSubstrateWith
              kindScopeVaultEgress
              coordinate
              (productionCredentialProvisionerSubstrateBoundaryAt environment repoRoot)
        )
    observedBefore <- ExceptT (observeTarget authentication environment)
    let connection =
          CredentialProvisionerJobConnection
            { credentialProvisionerJobEnvironment = Just environment
            , credentialProvisionerJobWorkingDirectory = repoRoot
            , credentialProvisionerJobControllerSubject =
                Just (externalCallerKubernetesSubject LifecycleAuthorityOperator)
            }
        kubernetes =
          productionAwsAdminKubernetesBoundary
            connection
            imageReference
            oneShotAwsAdminJobResources
            (Right . fromIntegral <$> currentMicros)
    receipt <-
      ExceptT $
        flattenAuth
          <$> withLifecycleAuthorityAuthenticatedTransportAt
            environment
            authentication
            ( \transport -> runExceptT $ do
                let client = awsAdminProvisionerClient transport
                -- A reserved Lifecycle-provider operation from an interrupted run is
                -- finished first, exactly as the home flow does, and the Target is
                -- observed again before a new slot is resolved.
                recovered <-
                  ExceptT
                    ( resumePendingHarnessCredentialOperation client parameters iam observedBefore now $ \retained ->
                        fmap
                          (first (("resume reserved operation: " ++) . show) . void)
                          (coordinateAwsAdminProvisioning client kubernetes admin retained)
                    )
                observedNow <-
                  if recovered
                    then ExceptT (observeTarget authentication environment)
                    else pure observedBefore
                resolved <-
                  ExceptT
                    ( first (("resolve: " ++) . show)
                        <$> resolveHarnessCredentialSlot client parameters iam lineage slot observedNow now
                    )
                case resolved of
                  HarnessCredentialRevocationAlreadyProven proven -> pure proven
                  RepairHarnessCredentialTarget _ ->
                    ExceptT (pure (Left "the slot resolved to a repair, not an ordinary invocation"))
                  SubmitHarnessCredentialIntent intent -> do
                    coordinated <-
                      ExceptT
                        ( first (("coordinate: " ++) . show)
                            <$> coordinateAwsAdminProvisioning client kubernetes admin intent
                        )
                    if awsAdminWorkerReceiptKind coordinated == expectedKind
                      && awsAdminWorkerReceiptTarget coordinated == target
                      then pure coordinated
                      else ExceptT (pure (Left "the Provisioner returned a receipt for a different operation"))
            )
    readBack <- ExceptT (observeTarget authentication environment)
    ExceptT
      (pure (first (("read-back refused: " ++) . show) (confirmHarnessCredentialOutcome receipt readBack)))

  observeTarget
    :: LifecycleAuthorityAuthentication
    -> [(String, String)]
    -> IO (Either String (Maybe TargetMaterialObservation))
  observeTarget authentication environment = do
    observed <-
      withSelectedTargetSecretAgentAuthenticatedTransport authentication environment $ \transport ->
        observeRegisteredTargetMaterial (targetMaterialClient transport) target
    pure $ case observed of
      Left failure -> Left (renderLifecycleAuthorityAuthenticationError failure)
      Right (Left failure) -> Left ("observe Target: " ++ show failure)
      Right (Right metadata) -> Right metadata

  flattenAuth (Left failure) = Left (renderLifecycleAuthorityAuthenticationError failure)
  flattenAuth (Right inner) = inner

  flatten (Left failure) = Left (renderScopeVaultTransportError failure)
  flatten (Right inner) = inner

accountOf :: Credentials -> IO (Either String Text)
accountOf credentials =
  case baseCredentialHandleFromSettings credentials of
    Left failure -> pure (Left ("elevated credential refused: " ++ show failure))
    Right handle -> do
      identity <- NativeSts.getCallerIdentity (NativeSts.newStsClient handle httpSend)
      pure
        ( either
            (Left . ("STS identity read failed: " ++) . show)
            (Right . NativeSts.callerIdentityAccount)
            identity
        )

nonEmptyText :: Text -> Maybe Text
nonEmptyText raw = if Text.null (Text.strip raw) then Nothing else Just (Text.strip raw)

currentMicros :: IO Natural
currentMicros = do
  posix <- getPOSIXTime
  pure (fromInteger (max 0 (floor (toRational posix * 1000000) :: Integer)))

-- | One read-only, value-free observation of the Lifecycle-provider Target on the
-- selected scope, through the same authenticated route the provisioning flow reads
-- it with. It never returns the stored value or its commitment, and a failed read is
-- an error, never an absence.
observeLifecycleProviderTarget
  :: BootstrapProjection
  -> FilePath
  -> IO (Either String (Maybe TargetMaterialObservation))
observeLifecycleProviderTarget projection repoRoot =
  flatten <$> withScopeVault projection inScope
 where
  cluster = Text.pack (scopeKindName (bootstrapScope projection))
  target = TargetAwsCredential AwsLifecycleProvider

  inScope sv = do
    let environment = scopeVaultKubectlEnvironment sv
    aliased <- applyScopeVaultAlias environment
    case aliased of
      Left failure -> pure (Left failure)
      Right _ -> do
        authenticated <-
          withLifecycleAuthorityAuthenticationAtVault
            LifecycleAuthorityOperator
            repoRoot
            cluster
            (scopeVaultAddress sv)
            environment
            ( \authentication -> do
                observed <-
                  withSelectedTargetSecretAgentAuthenticatedTransport authentication environment $ \transport ->
                    observeRegisteredTargetMaterial (targetMaterialClient transport) target
                pure $ case observed of
                  Left failure -> Left (renderLifecycleAuthorityAuthenticationError failure)
                  Right (Left failure) -> Left ("observe Target: " ++ show failure)
                  Right (Right metadata) -> Right metadata
            )
        pure (first renderLifecycleAuthorityAuthenticationError authenticated >>= id)

  flatten (Left failure) = Left (renderScopeVaultTransportError failure)
  flatten (Right inner) = inner

-- | The status line for one Target observation. Only the generation and the Vault
-- version are shown: the stored value and its commitment never leave the Target, and
-- an unobservable Target is reported as unobservable, never as absent.
renderLifecycleProviderTargetVerdict
  :: Either String (Maybe TargetMaterialObservation) -> String
renderLifecycleProviderTargetVerdict observed = case observed of
  Left reason ->
    "Lifecycle-provider Target: unobservable (" ++ reason ++ "); no absence is inferred.\n"
  Right Nothing ->
    "Lifecycle-provider Target: no material at the registered location.\n"
  Right (Just observation) ->
    "Lifecycle-provider Target: material present at generation "
      ++ show (targetMaterialObservedGeneration observation)
      ++ ", Vault version "
      ++ show (targetMaterialObservedVaultVersion observation)
      ++ " (the value and its commitment are not shown).\n"
