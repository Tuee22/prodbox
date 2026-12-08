{-# LANGUAGE DataKinds #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Scope-bound client for a retained local application operation.
module Prodbox.ControlPlane.LocalPlatformOperationClient (submitLocalPlatformOperation) where

import Data.Bifunctor (first)
import Data.ByteString.Lazy qualified as Lazy
import Prodbox.ControlPlane.AuthenticatedTransport
  ( AuthenticatedClientTransport
  , callAuthenticatedClientTransport
  )
import Prodbox.ControlPlane.AuthorityAdmissionEndpoint
  ( AuthorityOperationSubmitPayload (AuthorityOperationSubmitLocalPlatform)
  , authorityOperationResponseMaximumBytes
  )
import Prodbox.ControlPlane.Client
  ( ControlPlaneResponse (..)
  , ControlPlaneRouteFor (LifecycleOperationSubmitRoute)
  )
import Prodbox.ControlPlane.Codec (decodeControlPlaneResponse, encodeControlPlaneRequest)
import Prodbox.ControlPlane.LocalPlatformOperationEndpoint (localPlatformOperationResponseStatus)
import Prodbox.ControlPlane.LocalPlatformOperationProtocol
import Prodbox.Http.ReplyStatus (replyStatusCode)
import Prodbox.Lifecycle.Authority.LocalPlatformOperation (localPlatformRequestDigest)
import Prodbox.Lifecycle.Authority.Submission (operationIdDigest)
import Prodbox.Runtime.Role (RuntimeRole (LifecycleAuthorityRuntime))

submitLocalPlatformOperation
  :: AuthenticatedClientTransport 'LifecycleAuthorityRuntime
  -> LocalPlatformOperationRequest
  -> IO (Either String LocalPlatformOperationResponse)
submitLocalPlatformOperation transport request = do
  attempted <- callAuthenticatedClientTransport transport LifecycleOperationSubmitRoute wire
  pure $ do
    ControlPlaneResponse status body <- first show attempted
    response <-
      first
        show
        (decodeControlPlaneResponse authorityOperationResponseMaximumBytes (Lazy.fromStrict body))
    if status == replyStatusCode (localPlatformOperationResponseStatus response) && bound response
      then Right response
      else Left "local platform Authority response binding did not match the request"
 where
  wire = Lazy.toStrict (encodeControlPlaneRequest (AuthorityOperationSubmitLocalPlatform request))
  bound response = case (request, response) of
    (LocalPlatformOperationAdmit _ _ selected, LocalPlatformOperationReady operation) ->
      operationIdDigest operation == localPlatformRequestDigest selected
    (LocalPlatformOperationAdmit _ _ selected, LocalPlatformOperationRecorded operation) ->
      operationIdDigest operation == localPlatformRequestDigest selected
    (LocalPlatformOperationSettle expected _, LocalPlatformOperationRecorded operation) -> expected == operation
    (_, LocalPlatformOperationRefused _) -> True
    (_, LocalPlatformOperationUnobservable _) -> True
    (LocalPlatformOperationAdmit {}, LocalPlatformOperationBusy _) -> True
    (LocalPlatformOperationObserve, LocalPlatformOperationObserved _) -> True
    (LocalPlatformOperationObserveState, LocalPlatformOperationState _) -> True
    _ -> False
