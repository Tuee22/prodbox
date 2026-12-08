{-# LANGUAGE DataKinds #-}
{-# LANGUAGE DerivingStrategies #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Host-side entrypoint for normal provider work.  Every supported caller
-- authenticates as an explicitly selected Lifecycle Authority client and asks
-- that Authority to journal, sign, dispatch, and settle the closed intent.
-- There is deliberately no host-to-Provider-Worker transport in this module.
module Prodbox.ControlPlane.ProviderCaller
  ( ProviderCallerError (..)
  , renderProviderCallerError
  , dispatchHostProviderIntent
  , dispatchHostProviderIntentOwnedBy
  , dispatchHostProviderIntentExecutedOwnedBy
  , dispatchHostProviderIntentFresh
  , dispatchAuthenticatedProviderIntent
  , dispatchAuthenticatedProviderIntentFresh
  , dispatchAuthenticatedProviderIntentFreshWithOperation
  , dispatchAuthenticatedProviderIntentAt
  , freshProviderSubmissionKey
  , admitAuthenticatedProviderIntentAt
  , executeAdmittedProviderIntentAt
  )
where

import Data.Text (Text)
import Data.Text qualified as Text
import Data.Time.Clock.POSIX (getPOSIXTime)
import Prodbox.ControlPlane.AuthenticatedTransport (AuthenticatedClientTransport)
import Prodbox.ControlPlane.AuthorityProviderEndpoint
  ( AuthorityProviderClientError
  , ProviderExecutionOutcome
  , admitAuthorityProviderIntentOwnedBy
  , dispatchAuthorityProviderIntent
  , dispatchAuthorityProviderIntentExecutedOwnedBy
  , dispatchAuthorityProviderIntentOwnedBy
  , dispatchAuthorityProviderIntentWithOperation
  , renderAuthorityProviderClientError
  )
import Prodbox.ControlPlane.LifecycleAuthorityAuthentication
  ( ExternalLifecycleAuthorityCaller
  , LifecycleAuthorityAuthentication
  , LifecycleAuthorityAuthenticationError
  , renderLifecycleAuthorityAuthenticationError
  , withHostLifecycleAuthorityAuthentication
  , withLifecycleAuthorityAuthenticatedTransport
  , withLifecycleAuthorityProviderAuthenticatedTransport
  , withLifecycleAuthorityProviderAuthenticatedTransportAt
  )
import Prodbox.Lifecycle.Authority.Admission
  ( ProviderOperationCleanupOwner (ProviderOperationUnownedByCleanupRun)
  )
import Prodbox.Lifecycle.Authority.ClientRegistry
  ( ClientSubmissionKeyError
  , mkClientSubmissionKey
  )
import Prodbox.Lifecycle.Authority.Submission (OperationId)
import Prodbox.Lifecycle.ProviderWorker.ProviderWork (ProviderIntent)
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))

data ProviderCallerError
  = ProviderCallerSubmissionKeyInvalid !ClientSubmissionKeyError
  | ProviderCallerAuthenticationFailed !LifecycleAuthorityAuthenticationError
  | ProviderCallerDispatchFailed !AuthorityProviderClientError
  deriving stock (Eq, Show)

renderProviderCallerError :: ProviderCallerError -> String
renderProviderCallerError err = case err of
  ProviderCallerSubmissionKeyInvalid detail ->
    "validate Provider submission key: " ++ show detail
  ProviderCallerAuthenticationFailed detail ->
    renderLifecycleAuthorityAuthenticationError detail
  ProviderCallerDispatchFailed detail ->
    "Lifecycle Authority Provider dispatch failed: "
      ++ Text.unpack (renderAuthorityProviderClientError detail)

dispatchHostProviderIntent
  :: ExternalLifecycleAuthorityCaller
  -> FilePath
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError Text)
dispatchHostProviderIntent caller repoRoot rawSubmissionKey intent =
  dispatchHostProviderIntentOwnedBy
    caller
    repoRoot
    rawSubmissionKey
    intent
    ProviderOperationUnownedByCleanupRun

-- | Sprint 4.85: dispatch and name the cleanup operation that authorized it.
--
-- Desired-present provisioning work keeps the unowned form above and says so
-- explicitly; a teardown dispatch names its cleanup operation, so the retained
-- Provider record can be attributed to the run that authorized it.
dispatchHostProviderIntentOwnedBy
  :: ExternalLifecycleAuthorityCaller
  -> FilePath
  -> Text
  -> ProviderIntent
  -> ProviderOperationCleanupOwner
  -> IO (Either ProviderCallerError Text)
dispatchHostProviderIntentOwnedBy caller repoRoot rawSubmissionKey intent owner =
  case mkClientSubmissionKey rawSubmissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right submissionKey -> do
      authenticated <-
        withHostLifecycleAuthorityAuthentication caller repoRoot $ \authentication ->
          withLifecycleAuthorityProviderAuthenticatedTransport authentication $ \transport ->
            fmap snd
              <$> dispatchAuthorityProviderIntentOwnedBy
                transport
                submissionKey
                intent
                owner
      pure $ case authenticated of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerAuthenticationFailed err)
        Right (Right (Left err)) -> Left (ProviderCallerDispatchFailed err)
        Right (Right (Right evidence)) -> Right evidence

-- | Sprint 4.97: the same dispatch, keeping the whole outcome.
--
-- The form above returns the evidence text, which is what a caller that only
-- narrates a receipt needs. A caller that has to tell a destroy that ran from a
-- destroy that found nothing needs the execution kind and the coordinate the
-- Provider Worker produced, and this is the only route that carries them.
dispatchHostProviderIntentExecutedOwnedBy
  :: ExternalLifecycleAuthorityCaller
  -> FilePath
  -> Text
  -> ProviderIntent
  -> ProviderOperationCleanupOwner
  -> IO (Either ProviderCallerError ProviderExecutionOutcome)
dispatchHostProviderIntentExecutedOwnedBy caller repoRoot rawSubmissionKey intent owner =
  case mkClientSubmissionKey rawSubmissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right submissionKey -> do
      authenticated <-
        withHostLifecycleAuthorityAuthentication caller repoRoot $ \authentication ->
          withLifecycleAuthorityProviderAuthenticatedTransport authentication $ \transport ->
            fmap snd
              <$> dispatchAuthorityProviderIntentExecutedOwnedBy
                transport
                submissionKey
                intent
                owner
      pure $ case authenticated of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerAuthenticationFailed err)
        Right (Right (Left err)) -> Left (ProviderCallerDispatchFailed err)
        Right (Right (Right outcome)) -> Right outcome

dispatchAuthenticatedProviderIntent
  :: LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError Text)
dispatchAuthenticatedProviderIntent authentication rawSubmissionKey intent =
  case mkClientSubmissionKey rawSubmissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right submissionKey -> do
      dispatched <-
        withLifecycleAuthorityProviderAuthenticatedTransport authentication $ \transport ->
          dispatchAuthorityProviderIntent transport submissionKey intent
      pure $ case dispatched of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerDispatchFailed err)
        Right (Right evidence) -> Right evidence

-- | Allocate one bounded invocation key for a provider effect whose retry is
-- safe.  Public commands currently have no operation-id flag; the microsecond
-- suffix prevents an old completed observation/reconcile from suppressing a
-- later invocation, so the safety of a lost-response retry is the Provider
-- read-back's, and it is only as good as that read-back's consistency.  The
-- retained-EBS ensure is the caller to read that carefully: its read-back is a
-- tag listing that lags a create by seconds, so a retry inside that window can
-- create a second volume (the ensure names the volumes it created in its failures
-- for that reason, and Sprint `5.53` owns closing the window).
dispatchHostProviderIntentFresh
  :: ExternalLifecycleAuthorityCaller
  -> FilePath
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError Text)
dispatchHostProviderIntentFresh caller repoRoot prefix intent = do
  submissionKey <- freshProviderSubmissionKey prefix
  dispatchHostProviderIntent caller repoRoot submissionKey intent

dispatchAuthenticatedProviderIntentFresh
  :: LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError Text)
dispatchAuthenticatedProviderIntentFresh authentication prefix intent =
  fmap
    (fmap snd)
    (dispatchAuthenticatedProviderIntentFreshWithOperation authentication prefix intent)

-- | Sprint 4.84: dispatch and keep the operation the Authority admitted.
--
-- A caller that must later /name/ what it submitted — the registered-stack
-- creation lane is the first — needs the 'OperationId', and it cannot derive
-- one: the epoch and client sequence are assigned at admission. This is the
-- form that carries it out.
dispatchAuthenticatedProviderIntentFreshWithOperation
  :: LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError (OperationId, Text))
dispatchAuthenticatedProviderIntentFreshWithOperation authentication prefix intent = do
  submissionKey <- freshProviderSubmissionKey prefix
  dispatchProviderIntentUsing
    (withLifecycleAuthorityProviderAuthenticatedTransport authentication)
    submissionKey
    intent

-- | Reuse the caller's exact submission key when retrying a scoped operation.
dispatchAuthenticatedProviderIntentAt
  :: [(String, String)]
  -> LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError (OperationId, Text))
dispatchAuthenticatedProviderIntentAt environment authentication =
  dispatchProviderIntentUsing
    (withLifecycleAuthorityProviderAuthenticatedTransportAt environment authentication)

dispatchProviderIntentUsing
  :: ( ( AuthenticatedClientTransport 'LifecycleAuthorityRuntime
         -> IO (Either AuthorityProviderClientError (OperationId, Text))
       )
       -> IO
            ( Either
                LifecycleAuthorityAuthenticationError
                (Either AuthorityProviderClientError (OperationId, Text))
            )
     )
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError (OperationId, Text))
dispatchProviderIntentUsing connect submissionKey intent =
  case mkClientSubmissionKey submissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right validated -> do
      dispatched <-
        connect $ \transport ->
          dispatchAuthorityProviderIntentWithOperation transport validated intent
      pure $ case dispatched of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerDispatchFailed err)
        Right (Right settled) -> Right settled

-- | Sprint 7.36: admit one Provider submission at an exact submission key and
-- stop, without executing it.
--
-- The key is the exact one, not a prefix: the whole point of the two-step lane
-- is that the /same/ key names the same operation in both calls, so allocating a
-- fresh one here would admit an operation the execute step could never reach.
-- Use 'freshProviderSubmissionKey' once and hold the result across both.
admitAuthenticatedProviderIntentAt
  :: LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError OperationId)
admitAuthenticatedProviderIntentAt authentication rawSubmissionKey intent =
  case mkClientSubmissionKey rawSubmissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right submissionKey -> do
      admitted <-
        withLifecycleAuthorityAuthenticatedTransport authentication $ \transport ->
          admitAuthorityProviderIntentOwnedBy
            transport
            submissionKey
            intent
            ProviderOperationUnownedByCleanupRun
      pure $ case admitted of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerDispatchFailed err)
        Right (Right operation) -> Right operation

-- | Sprint 7.36: execute the operation an earlier
-- 'admitAuthenticatedProviderIntentAt' admitted at this exact submission key.
--
-- The intent must be the one that was admitted; the Authority refuses a
-- divergent replay of a retained submission rather than executing it.
executeAdmittedProviderIntentAt
  :: LifecycleAuthorityAuthentication
  -> Text
  -> ProviderIntent
  -> IO (Either ProviderCallerError (OperationId, Text))
executeAdmittedProviderIntentAt authentication rawSubmissionKey intent =
  case mkClientSubmissionKey rawSubmissionKey of
    Left err -> pure (Left (ProviderCallerSubmissionKeyInvalid err))
    Right submissionKey -> do
      dispatched <-
        withLifecycleAuthorityProviderAuthenticatedTransport authentication $ \transport ->
          dispatchAuthorityProviderIntentWithOperation transport submissionKey intent
      pure $ case dispatched of
        Left err -> Left (ProviderCallerAuthenticationFailed err)
        Right (Left err) -> Left (ProviderCallerDispatchFailed err)
        Right (Right settled) -> Right settled

freshProviderSubmissionKey :: Text -> IO Text
freshProviderSubmissionKey prefix = do
  now <- getPOSIXTime
  let micros = floor (now * 1000000) :: Integer
      boundedPrefix = Text.take 88 prefix
  pure (boundedPrefix <> "-" <> Text.pack (show micros))
