{-# LANGUAGE OverloadedStrings #-}

-- | Authenticated application admission and settlement through the same
-- exact-revision repository as all other Lifecycle Authority submissions.
module Prodbox.ControlPlane.LocalPlatformOperationEndpoint
  ( serveLocalPlatformOperation
  , localPlatformOperationResponseStatus
  ) where

import Data.Text (Text)
import Data.Text qualified as Text
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityAdmissionRepository (..)
  , AuthorityAdmissionSnapshot (..)
  , registeredGenerationForSlot
  )
import Prodbox.ControlPlane.Coordinate (mkAuthorityScope)
import Prodbox.ControlPlane.LocalPlatformOperationProtocol
import Prodbox.ControlPlane.RequestAuthentication (VerifiedCallerSlot, verifiedCallerSlotPrincipal)
import Prodbox.Http.ReplyStatus (ReplyStatus (..))
import Prodbox.Lifecycle.Authority.Admission
  ( LocalPlatformAdmissionDecision (..)
  , LocalPlatformSettlementDecision (..)
  , authorityAggregateLocalPlatform
  , authorizedLocalPlatformCaller
  , stepLocalPlatformAdmission
  , stepLocalPlatformSettlement
  )
import Prodbox.Lifecycle.Authority.AdmissionGate (authoritySubmissionGateRefusalToken)
import Prodbox.Lifecycle.Authority.ClientRegistry (mkClientSubmissionKey)
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformJournal (..)
  , localPlatformJournalSequence
  )

serveLocalPlatformOperation
  :: (Monad m)
  => Text
  -> AuthorityAdmissionRepository m revision
  -> VerifiedCallerSlot
  -> LocalPlatformOperationRequest
  -> m LocalPlatformOperationResponse
serveLocalPlatformOperation configuredScope repository callerSlot request =
  case (mkAuthorityScope configuredScope, registeredGenerationForSlot callerSlot) of
    (Left _, _) -> pure (LocalPlatformOperationUnobservable "Authority scope is unavailable")
    (_, Left _) -> pure (LocalPlatformOperationRefused "caller generation is unavailable")
    (Right authority, Right generation) -> case request of
      LocalPlatformOperationObserve ->
        observeJournal authority generation (LocalPlatformOperationObserved . localPlatformJournalSequence)
      LocalPlatformOperationObserveState ->
        observeJournal authority generation (LocalPlatformOperationState . fmap view)
      LocalPlatformOperationAdmit expectedPrior rawKey selected -> case mkClientSubmissionKey rawKey of
        Left _ -> pure (LocalPlatformOperationRefused "invalid local platform submission key")
        Right key -> consume $ \state -> do
          (decision, next) <-
            stepLocalPlatformAdmission authority caller generation expectedPrior key selected state
          pure
            ( case decision of
                LocalPlatformAdmitted operation -> LocalPlatformOperationReady operation
                LocalPlatformResume operation -> LocalPlatformOperationReady operation
                LocalPlatformAlreadySettled operation -> LocalPlatformOperationRecorded operation
                LocalPlatformAdmissionBusy operation -> LocalPlatformOperationBusy operation
                LocalPlatformAdmissionRefusedByGate refusal ->
                  LocalPlatformOperationRefused (authoritySubmissionGateRefusalToken refusal)
                LocalPlatformAdmissionRefused ->
                  LocalPlatformOperationRefused "local platform request binding refused"
            , next
            )
      LocalPlatformOperationSettle operation readBack -> consume $ \state -> do
        (decision, next) <- stepLocalPlatformSettlement authority caller generation operation readBack state
        pure
          ( case decision of
              LocalPlatformSettlementRecorded -> LocalPlatformOperationRecorded operation
              LocalPlatformSettlementAlreadyRecorded -> LocalPlatformOperationRecorded operation
              LocalPlatformSettlementRefused ->
                LocalPlatformOperationRefused "local platform settlement binding refused"
          , next
          )
 where
  caller = verifiedCallerSlotPrincipal callerSlot
  observeJournal authority generation render = do
    observed <- readAuthorityAdmission repository
    pure $ case observed of
      Left _ -> LocalPlatformOperationUnobservable "local platform journal is unavailable"
      Right snapshot
        | let state = authorityAdmissionSnapshotState snapshot
        , authorizedLocalPlatformCaller authority caller generation state ->
            render (authorityAggregateLocalPlatform state)
        | otherwise -> LocalPlatformOperationRefused "caller cannot observe the local platform journal"
  view journal = case journal of
    LocalPlatformPending operation _ selected -> LocalPlatformPendingView operation selected
    LocalPlatformSettled operation _ selected _ -> LocalPlatformSettledView operation selected
  consume transition = do
    observed <- readAuthorityAdmission repository
    case observed of
      Left _ -> pure (LocalPlatformOperationUnobservable "local platform journal is unavailable")
      Right snapshot -> case transition (authorityAdmissionSnapshotState snapshot) of
        Left cause -> pure (LocalPlatformOperationRefused (Text.pack (show cause)))
        Right (decision, next)
          | next == authorityAdmissionSnapshotState snapshot -> pure decision
          | otherwise -> do
              _ <- compareAndSwapAuthorityAdmission repository (authorityAdmissionRevision snapshot) next
              confirmed <- readAuthorityAdmission repository
              pure $ case confirmed of
                Right actual
                  | confirms decision (authorityAggregateLocalPlatform (authorityAdmissionSnapshotState actual)) ->
                      decision
                _ -> LocalPlatformOperationUnobservable "local platform journal update was not confirmed"
  confirms response journal = case (request, response, journal) of
    ( LocalPlatformOperationAdmit _ _ selected
      , LocalPlatformOperationReady operation
      , Just (LocalPlatformPending found _ retained)
      ) ->
        operation == found && selected == retained
    ( LocalPlatformOperationSettle intended observed
      , LocalPlatformOperationRecorded operation
      , Just (LocalPlatformSettled found _ _ retained)
      ) ->
        intended == operation && operation == found && observed == retained
    _ -> False

localPlatformOperationResponseStatus :: LocalPlatformOperationResponse -> ReplyStatus
localPlatformOperationResponseStatus response = case response of
  LocalPlatformOperationReady _ -> ReplyOk
  LocalPlatformOperationRecorded _ -> ReplyOk
  LocalPlatformOperationBusy _ -> ReplyConflict
  LocalPlatformOperationRefused _ -> ReplyForbidden
  LocalPlatformOperationUnobservable _ -> ReplyServiceUnavailable
  LocalPlatformOperationObserved _ -> ReplyOk
  LocalPlatformOperationState _ -> ReplyOk
