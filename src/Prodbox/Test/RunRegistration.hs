-- | Which kind operation, if any, a finished scenario may register for
-- retirement. A failed, incomplete or unpublished run, and a removal whose
-- owner operation is not positively observed, register nothing.
module Prodbox.Test.RunRegistration
  ( settledRunOperation
  ) where

import Prodbox.Control.KindIntent (KindIntentObservation (..))

-- | @published@ is true only for a validated, published report whose primary
-- and cleanup results both passed.
settledRunOperation :: Bool -> KindIntentObservation -> Maybe String
settledRunOperation published observed = case observed of
  KindIntentMatches operation
    | published -> Just operation
  _ -> Nothing
