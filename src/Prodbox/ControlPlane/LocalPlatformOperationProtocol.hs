{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE DerivingStrategies #-}

module Prodbox.ControlPlane.LocalPlatformOperationProtocol
  ( LocalPlatformOperationRequest (..)
  , LocalPlatformOperationResponse (..)
  , LocalPlatformOperationView (..)
  ) where

import Codec.Serialise (Serialise)
import Data.Text (Text)
import GHC.Generics (Generic)
import Numeric.Natural (Natural)
import Prodbox.Lifecycle.Authority.LocalPlatformOperation
  ( LocalPlatformReadBack
  , LocalPlatformRequest
  )
import Prodbox.Lifecycle.Authority.Submission (OperationId)

data LocalPlatformOperationRequest
  = LocalPlatformOperationAdmit !Natural !Text !LocalPlatformRequest
  | LocalPlatformOperationSettle !OperationId !LocalPlatformReadBack
  | LocalPlatformOperationObserve
  | LocalPlatformOperationObserveState
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data LocalPlatformOperationResponse
  = LocalPlatformOperationReady !OperationId
  | LocalPlatformOperationRecorded !OperationId
  | LocalPlatformOperationBusy !OperationId
  | LocalPlatformOperationRefused !Text
  | LocalPlatformOperationUnobservable !Text
  | LocalPlatformOperationObserved !Natural
  | LocalPlatformOperationState !(Maybe LocalPlatformOperationView)
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)

data LocalPlatformOperationView
  = LocalPlatformPendingView !OperationId !LocalPlatformRequest
  | LocalPlatformSettledView !OperationId !LocalPlatformRequest
  deriving stock (Eq, Show, Generic)
  deriving anyclass (Serialise)
