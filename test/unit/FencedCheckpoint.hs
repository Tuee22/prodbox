{-# LANGUAGE ImportQualifiedPost #-}
{-# LANGUAGE OverloadedStrings #-}

-- | The checkpoint commit decision. The hook-driven fenced transaction that this
-- module once exercised was deleted with the other pre-Authority persistence
-- helpers (ledger row B029); the pure decision that production still applies
-- stays pinned here.
module FencedCheckpoint
  ( fencedCheckpointSuite
  )
where

import Data.ByteString qualified as BS
import Data.List (isInfixOf)
import Prodbox.Pulumi.EncryptedBackend
  ( CheckpointActionOutcome (..)
  , CheckpointCommitDecision (..)
  , decideCheckpointCommit
  )
import TestSupport

fencedCheckpointSuite :: SuiteBuilder ()
fencedCheckpointSuite = checkpointRetirementSuite

validCheckpoint :: BS.ByteString
validCheckpoint = "{\"version\":3,\"checkpoint\":{}}"

-- | The 2026-09-07 post-mortem: a cascade retired the @aws-eks@ checkpoint after
-- a destroy that never removed anything, so every later run observed
-- @CheckpointAbsent@, mapped it to @ResidueAbsent@, skipped the destroy and
-- reported the phase clean while an EKS cluster and VPC stayed live. These pin
-- the rule that stops it: an empty scratch backend is a retirement only when the
-- action that emptied it succeeded.
checkpointRetirementSuite :: SuiteBuilder ()
checkpointRetirementSuite =
  describe "checkpoint retirement requires a successful action" $ do
    it "retires when retirement is permitted and the action succeeded" $
      decideCheckpointCommit True CheckpointActionSucceeded Nothing
        `shouldBe` CommitCheckpointRetirement

    it "REFUSES to retire when the action failed and left no checkpoint" $
      case decideCheckpointCommit
        True
        (CheckpointActionFailed "pulumi destroy exited 255")
        Nothing of
        RefuseRetirementAfterFailedAction detail -> do
          detail `shouldSatisfy` isInfixOf "pulumi destroy exited 255"
          detail `shouldSatisfy` isInfixOf "PRESERVED"
        other ->
          expectationFailure
            ("a failed action must never retire the checkpoint, got " ++ show other)

    -- Sprint 4.96.  An interrupted action could only be spelled `Nothing` while
    -- the outcome was a `Maybe String`, and `Nothing` is what a *success* looks
    -- like — the one input that authorizes retirement.  A cancelled action must
    -- refuse for a reason of its own: a failure decided something, a
    -- cancellation decided nothing at all.
    it "REFUSES to retire when the action never returned" $
      case decideCheckpointCommit
        True
        (CheckpointActionInterrupted "Timeout")
        Nothing of
        RefuseRetirementAfterInterruptedAction detail -> do
          detail `shouldSatisfy` isInfixOf "Timeout"
          detail `shouldSatisfy` isInfixOf "PRESERVED"
          detail `shouldSatisfy` isInfixOf "never returned"
        other ->
          expectationFailure
            ("an interrupted action must never retire the checkpoint, got " ++ show other)

    it "writes collected bytes back even when the action failed, so partial progress survives" $
      decideCheckpointCommit
        True
        (CheckpointActionFailed "destroy failed part-way")
        (Just validCheckpoint)
        `shouldBe` CommitCheckpointBytes validCheckpoint

    -- The load-bearing half of Sprint 4.96: the effects a cancelled action had
    -- already produced are recorded exactly as a failed one's are.
    it "writes collected bytes back when the action was interrupted mid-effect" $
      decideCheckpointCommit
        True
        (CheckpointActionInterrupted "Timeout")
        (Just validCheckpoint)
        `shouldBe` CommitCheckpointBytes validCheckpoint

    it "never retires when the transaction forbids retirement" $ do
      decideCheckpointCommit False CheckpointActionSucceeded Nothing
        `shouldSatisfy` isUnpermitted
      decideCheckpointCommit False (CheckpointActionFailed "boom") Nothing
        `shouldSatisfy` isUnpermitted
      decideCheckpointCommit False (CheckpointActionInterrupted "Timeout") Nothing
        `shouldSatisfy` isUnpermitted

    it "still commits bytes when retirement is forbidden" $
      decideCheckpointCommit False CheckpointActionSucceeded (Just validCheckpoint)
        `shouldBe` CommitCheckpointBytes validCheckpoint
 where
  isUnpermitted decision = case decision of
    RefuseRetirementUnpermitted _ -> True
    _ -> False
