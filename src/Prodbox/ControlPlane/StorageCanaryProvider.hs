{-# LANGUAGE OverloadedStrings #-}

-- | Scope-bound convergence used within an admitted Provider Worker action.
-- The worker separately observes the goal again after every apply attempt.
module Prodbox.ControlPlane.StorageCanaryProvider
  ( StorageCanaryGoal (..)
  , observeStorageCanaryGoal
  , applyStorageCanaryGoal
  )
where

import Control.Concurrent (threadDelay)
import Control.Monad (forM_, unless, when)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), except, runExceptT, throwE)
import Data.Bifunctor (first)
import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.Aws.CredentialHandle (SessionCredentialHandle)
import Prodbox.Aws.Native.S3
  ( S3CanaryOwnership (..)
  , createStorageCanaryBucket
  , observeStorageCanaryOwnership
  )
import Prodbox.Aws.Native.S3Canary qualified as S3
import Prodbox.Aws.Native.S3Versions qualified as S3
import Prodbox.Aws.Native.Sts (CallerIdentity (callerIdentityAccount), getCallerIdentityForSession)
import Prodbox.Aws.Native.Wire
  ( AwsClientError (..)
  , AwsServiceFault (awsFaultCode)
  , DispatchPhase (PossiblySent)
  , HttpOutcome (httpStatus)
  , NativeAwsSender
  , TransportFailure (TransportFailure)
  )
import Prodbox.ControlPlane.ProviderNarrowSession
  ( ApplyFailure (..)
  , ProviderEffectObservation (..)
  )
import Prodbox.Lifecycle.DnsRecord (awsAccountIdText)
import Prodbox.Lifecycle.StorageCanary qualified as Canary

data StorageCanaryGoal
  = StorageCanaryPresent
  | StorageCanaryAbsent
  | StorageCanaryPresentAfterLostCreateReply
  | StorageCanaryRetainedTestVersion
  deriving (Eq, Show)

data CanaryProviderFailure
  = CanaryAwsFailure !AwsClientError
  | CanaryReadFailure !Text !AwsClientError
  | CanaryAccountMismatch
  | CanaryOwnershipMismatch
  | CanaryBucketChanged
  | CanaryProtectionUnconfirmed
  | CanarySampleMismatch
  | CanaryRetirementPageLimit
  | CanaryTestScopeRequired
  | CanaryTestCreateReplyLost

data CanarySamples = CanarySamples
  { retainedVersion :: !(Maybe Text)
  , deletedVersion :: !(Maybe Text)
  , deleteMarker :: !Bool
  }

observeStorageCanaryGoal
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> StorageCanaryGoal
  -> IO ProviderEffectObservation
observeStorageCanaryGoal handle send scope goal = do
  observed <- runExceptT $ do
    requireTestGoal scope goal
    observedOwnership <- ownership handle send scope
    case (goal, observedOwnership) of
      (StorageCanaryAbsent, S3CanaryBucketAbsent) ->
        pure (ProviderEffectSatisfied Canary.storageCanaryAbsentEvidence)
      (StorageCanaryAbsent, S3CanaryBucketOwned) ->
        pure (ProviderEffectNeedsApply "the owned storage-canary bucket remains")
      (_, S3CanaryBucketOwnershipMismatch) -> throwE CanaryOwnershipMismatch
      (StorageCanaryRetainedTestVersion, S3CanaryBucketAbsent) -> throwE CanaryBucketChanged
      (StorageCanaryRetainedTestVersion, S3CanaryBucketOwned) -> observeTestVersion handle send scope
      (_, S3CanaryBucketAbsent) -> pure (ProviderEffectNeedsApply Canary.storageCanaryAbsentEvidence)
      (_, S3CanaryBucketOwned) -> observePresent handle send scope
  pure (either (ProviderEffectUnobservable . renderCanaryFailure) id observed)

observePresent
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO ProviderEffectObservation
observePresent handle send scope = do
  protection <-
    awsRead "bucket protection" (S3.observeCanaryProtection handle (retryCanaryRead send) scope)
  if not (protectionReady protection)
    then pure (ProviderEffectNeedsApply "the owned storage-canary bucket needs hardening")
    else do
      uploads <-
        awsRead "multipart inventory" (S3.observeCanaryMultipartUploads handle (retryCanaryRead send) scope)
      unless (null uploads) (throwE CanarySampleMismatch)
      samples <- readSamples handle send scope
      pure $ case (retainedVersion samples, deletedVersion samples, deleteMarker samples) of
        (Just _, Just _, True) ->
          ProviderEffectSatisfied Canary.storageCanaryPresentEvidence
        _ -> ProviderEffectNeedsApply "storage-canary sample versions or delete marker are missing"

applyStorageCanaryGoal
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> StorageCanaryGoal
  -> IO (Either ApplyFailure ())
applyStorageCanaryGoal handle send scope goal = fmap (first (ApplyFailed . renderCanaryFailure)) $ runExceptT $ do
  requireTestGoal scope goal
  initial <- ownership handle send scope
  case (goal, initial) of
    (_, S3CanaryBucketOwnershipMismatch) -> throwE CanaryOwnershipMismatch
    (StorageCanaryAbsent, S3CanaryBucketAbsent) -> pure ()
    (StorageCanaryAbsent, S3CanaryBucketOwned) -> retireBucket handle send scope
    (StorageCanaryRetainedTestVersion, S3CanaryBucketAbsent) -> throwE CanaryBucketChanged
    (StorageCanaryRetainedTestVersion, S3CanaryBucketOwned) -> aws (S3.putCanarySample handle send scope S3.TestResidueSample)
    (_, S3CanaryBucketOwned) -> prepareSamples handle send scope
    (_, S3CanaryBucketAbsent) -> do
      let loseReply = goal == StorageCanaryPresentAfterLostCreateReply
      attempted <-
        liftIO
          (createStorageCanaryBucket handle (if loseReply then dropSuccessfulCreateReply send else send) scope)
      independent <- ownership handle send scope
      case independent of
        S3CanaryBucketOwned | loseReply, Left AwsAmbiguousOutcome {} <- attempted -> throwE CanaryTestCreateReplyLost
        S3CanaryBucketOwned -> prepareSamples handle send scope
        S3CanaryBucketOwnershipMismatch -> throwE CanaryOwnershipMismatch
        S3CanaryBucketAbsent -> either (throwE . CanaryAwsFailure) (const (throwE CanaryBucketChanged)) attempted

dropSuccessfulCreateReply :: NativeAwsSender -> NativeAwsSender
dropSuccessfulCreateReply send request = do
  result <- send request
  pure $ case result of
    Right response
      | httpStatus response >= 200 && httpStatus response < 300 ->
          Left (TransportFailure "test dropped the acknowledged storage-canary create response" PossiblySent)
    _ -> result

-- Read-only call sites can repeat a lost response within the Worker budget.
retryCanaryRead :: NativeAwsSender -> NativeAwsSender
retryCanaryRead send request = observe [500000, 1500000]
 where
  observe delays = do
    observed <- send request
    case (observed, delays) of
      (Left _, delay : remaining) -> threadDelay delay >> observe remaining
      _ -> pure observed

requireTestGoal
  :: Canary.StorageCanaryScope -> StorageCanaryGoal -> ExceptT CanaryProviderFailure IO ()
requireTestGoal scope goal =
  when
    ( goal `elem` [StorageCanaryPresentAfterLostCreateReply, StorageCanaryRetainedTestVersion]
        && not ("prodbox-t-" `Text.isPrefixOf` Canary.canaryAuthorityScope scope)
    )
    (throwE CanaryTestScopeRequired)

observeTestVersion
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO ProviderEffectObservation
observeTestVersion handle send scope = do
  inventory <-
    awsRead "version inventory" (S3.observeStorageCanaryVersions handle (retryCanaryRead send) scope)
  versions <- case inventory of
    S3.S3VersionBucketMissing -> throwE CanaryBucketChanged
    S3.S3VersionPage entries -> pure entries
    S3.S3VersionPartialPage _ -> throwE CanarySampleMismatch
  let testSample = S3.TestResidueSample
  case filter ((== S3.canarySampleKey testSample) . S3.s3VersionKey) versions of
    [] -> pure (ProviderEffectNeedsApply "the registered test version is absent")
    [version]
      | S3.s3VersionKind version == S3.S3StoredObject
      , S3.s3VersionId version /= "null" -> do
          observed <-
            awsRead
              "retained test version"
              ( S3.observeCanarySampleVersion
                  handle
                  (retryCanaryRead send)
                  scope
                  testSample
                  (S3.s3VersionId version)
              )
          unless observed (throwE CanarySampleMismatch)
          pure (ProviderEffectSatisfied Canary.storageCanaryResidueEvidence)
    _ -> throwE CanarySampleMismatch

prepareSamples
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO ()
prepareSamples handle send scope = do
  protection <-
    awsRead "bucket protection" (S3.observeCanaryProtection handle (retryCanaryRead send) scope)
  unless (S3.canaryEncryptionEnabled protection) (aws (S3.enableCanaryEncryption handle send scope))
  unless
    (S3.canaryPublicAccessBlocked protection)
    (aws (S3.blockCanaryPublicAccess handle send scope))
  unless (S3.canaryVersioningEnabled protection) (aws (S3.enableCanaryVersioning handle send scope))
  confirmed <-
    awsRead
      "bucket protection read-back"
      (S3.observeCanaryProtection handle (retryCanaryRead send) scope)
  unless (protectionReady confirmed) (throwE CanaryProtectionUnconfirmed)
  samples <- readSamples handle send scope
  -- AWS recommends allowing first-time versioning to propagate before an
  -- object write. A partial replay without a version also takes this wait.
  when (retainedVersion samples == Nothing || deletedVersion samples == Nothing) $
    liftIO (threadDelay (15 * 60 * 1000000))
  requireOwned handle send scope
  current <- readSamples handle send scope
  when
    (retainedVersion current == Nothing)
    (aws (S3.putCanarySample handle send scope S3.RetainedSample))
  when
    (deletedVersion current == Nothing)
    (aws (S3.putCanarySample handle send scope S3.DeletedSample))
  seeded <- readSamples handle send scope
  unless
    (retainedVersion seeded /= Nothing && deletedVersion seeded /= Nothing)
    (throwE CanarySampleMismatch)
  unless (deleteMarker seeded) (aws (S3.addCanaryDeleteMarker handle send scope))

readSamples
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO CanarySamples
readSamples handle send scope = do
  inventory <-
    awsRead "version inventory" (S3.observeStorageCanaryVersions handle (retryCanaryRead send) scope)
  versions <- case inventory of
    S3.S3VersionBucketMissing -> throwE CanaryBucketChanged
    S3.S3VersionPage found -> pure found
    S3.S3VersionPartialPage _ -> throwE CanarySampleMismatch
  let sampleKey = S3.canarySampleKey
      retained = S3.RetainedSample
      deleted = S3.DeletedSample
      forSample sample = filter ((== sampleKey sample) . S3.s3VersionKey) versions
  unless (all ((`elem` [sampleKey retained, sampleKey deleted]) . S3.s3VersionKey) versions) $
    throwE CanarySampleMismatch
  (retainedId, retainedMarkers) <- readSample retained (forSample retained)
  (deletedId, deletedMarkers) <- readSample deleted (forSample deleted)
  unless
    (retainedMarkers == 0 && deletedMarkers <= 1 && (deletedMarkers == 0 || deletedId /= Nothing))
    $ throwE CanarySampleMismatch
  pure (CanarySamples retainedId deletedId (deletedMarkers == 1))
 where
  readSample sample entries = do
    let stored = [S3.s3VersionId entry | entry <- entries, S3.s3VersionKind entry == S3.S3StoredObject]
        marks = length [() | entry <- entries, S3.s3VersionKind entry == S3.S3DeleteMarker]
    version <- case stored of
      [] -> pure Nothing
      [version] | version /= "null" -> do
        intact <-
          awsRead
            "sample version"
            (S3.observeCanarySampleVersion handle (retryCanaryRead send) scope sample version)
        unless intact (throwE CanarySampleMismatch)
        pure (Just version)
      _ -> throwE CanarySampleMismatch
    pure (version, marks)

retireBucket
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO ()
retireBucket handle send scope = retirePage 0
 where
  retirePage :: Int -> ExceptT CanaryProviderFailure IO ()
  retirePage pages = do
    requireOwned handle send scope
    uploads <-
      awsRead "multipart inventory" (S3.observeCanaryMultipartUploads handle (retryCanaryRead send) scope)
    if null uploads
      then do
        versions <-
          awsRead "version inventory" (S3.observeStorageCanaryVersions handle (retryCanaryRead send) scope)
        case versions of
          S3.S3VersionBucketMissing -> throwE CanaryBucketChanged
          S3.S3VersionPage [] -> aws (S3.deleteCanaryBucket handle send scope)
          S3.S3VersionPage (_ : _) -> retireVersions pages
          S3.S3VersionPartialPage _ -> retireVersions pages
      else do
        next <- nextPage pages
        forM_ uploads (aws . S3.abortCanaryMultipartUpload handle send scope)
        retirePage next

  retireVersions pages = do
    next <- nextPage pages
    removed <- aws (S3.removeStorageCanaryVersionBatch handle send scope)
    forM_ (S3.s3VersionRemovalFailures removed) (throwE . CanaryAwsFailure)
    _ <- except (first CanaryAwsFailure (S3.s3PrefixReadBack removed))
    retirePage next

  nextPage pages
    | pages >= 8 = throwE CanaryRetirementPageLimit
    | otherwise = pure (pages + 1)

protectionReady :: S3.S3CanaryProtection -> Bool
protectionReady observed =
  S3.canaryVersioningEnabled observed
    && S3.canaryEncryptionEnabled observed
    && S3.canaryPublicAccessBlocked observed

ownership
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO S3CanaryOwnership
ownership handle send scope = do
  caller <- awsRead "caller identity" (getCallerIdentityForSession handle (retryCanaryRead send))
  unless
    (callerIdentityAccount caller == awsAccountIdText (Canary.canaryAccount scope))
    (throwE CanaryAccountMismatch)
  awsRead "bucket ownership" (observeStorageCanaryOwnership handle (retryCanaryRead send) scope)

requireOwned
  :: SessionCredentialHandle
  -> NativeAwsSender
  -> Canary.StorageCanaryScope
  -> ExceptT CanaryProviderFailure IO ()
requireOwned handle send scope = do
  observed <- ownership handle send scope
  case observed of
    S3CanaryBucketOwned -> pure ()
    S3CanaryBucketAbsent -> throwE CanaryBucketChanged
    S3CanaryBucketOwnershipMismatch -> throwE CanaryOwnershipMismatch

aws :: IO (Either AwsClientError value) -> ExceptT CanaryProviderFailure IO value
aws = ExceptT . fmap (first CanaryAwsFailure)

awsRead :: Text -> IO (Either AwsClientError value) -> ExceptT CanaryProviderFailure IO value
awsRead subject = ExceptT . fmap (first (CanaryReadFailure subject))

renderCanaryFailure :: CanaryProviderFailure -> Text
renderCanaryFailure failure = case failure of
  CanaryReadFailure subject err -> subject <> ": " <> renderCanaryFailure (CanaryAwsFailure err)
  CanaryAwsFailure err -> case err of
    AwsSigningError _ -> "the storage-canary AWS request could not be signed"
    AwsTransportError _ -> "the storage-canary AWS observation did not answer"
    AwsServiceError fault -> "AWS refused the storage-canary request (" <> awsFaultCode fault <> ")"
    AwsResponseParseFailure _ -> "AWS returned an invalid storage-canary observation"
    AwsAmbiguousOutcome _ -> "the storage-canary AWS effect needs independent observation"
  CanaryAccountMismatch -> "the Provider session account does not match the storage-canary intent"
  CanaryOwnershipMismatch -> "the recorded storage-canary bucket tags do not match this deployment generation"
  CanaryBucketChanged -> "the storage-canary bucket changed during the provider observation"
  CanaryProtectionUnconfirmed -> "AWS did not confirm the storage-canary bucket protections"
  CanarySampleMismatch -> "the storage-canary version or multipart inventory differs from the expected samples"
  CanaryRetirementPageLimit -> "the storage-canary needs another bounded retirement attempt"
  CanaryTestScopeRequired -> "the storage-canary fault requires a disposable test scope"
  CanaryTestCreateReplyLost -> "the registered storage-canary create response was dropped after the AWS effect"
