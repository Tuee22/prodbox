{-# LANGUAGE OverloadedStrings #-}

-- | An exact Pulsar fixture whose message and topic remain bound across a
-- supported node recreation. A transport failure leaves the evidence pending.
module Prodbox.Test.Phase06Pulsar
  ( PulsarFixture
  , pulsarFixture
  , writePulsarFixture
  , readPulsarFixture
  , retirePulsarFixture
  ) where

import Control.Concurrent (threadDelay)
import Control.Monad (unless, when)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString.Char8 qualified as BS8
import Data.Text qualified as Text
import Prodbox.Cbor (CborPayload (..))
import Prodbox.Pulsar.Admin
  ( PulsarAdminConfig (..)
  , pulsarTopicDeleteAdmin
  , pulsarTopicEnsureAdmin
  , pulsarTopicExistsAdmin
  )
import Prodbox.Pulsar.Client
  ( AckRequest (..)
  , ConsumeRequest (..)
  , ConsumedMessage (..)
  , MessageId (..)
  , ProduceReceipt (produceReceiptMessageId)
  , ProduceRequest (..)
  , PulsarClientConfig (..)
  , PulsarClientError
  , PulsarLookupStrategy (StayOnConnectedBroker)
  , SubscriptionName (..)
  , ack
  , connect
  , consumeMessage
  , produce
  )
import Prodbox.Pulsar.Protocol (MessageIdData (..), decodeMessageIdText)
import Prodbox.Pulsar.Topic
  ( Phase (Command)
  , TopicName
  , Workflow (Reconcile)
  , mkLane
  , mkNamespace
  , mkTenant
  , topicFor
  )
import Prodbox.Test.Phase06PortForward (withApplicationPortForward)

data PulsarFixture = PulsarFixture !TopicName !Text.Text !CborPayload

pulsarFixture :: String -> Either String PulsarFixture
pulsarFixture nonce = do
  tenant <- toResult "the fixture Pulsar tenant was invalid" (mkTenant "public")
  namespace <- toResult "the fixture Pulsar namespace was invalid" (mkNamespace "default")
  let label = Text.pack ("validation-" ++ nonce)
  lane <- toResult "the fixture Pulsar lane was invalid" (mkLane label)
  pure
    ( PulsarFixture
        (topicFor tenant namespace Reconcile Command lane)
        label
        (CborPayload (BS8.pack ("phase-06:" ++ nonce)))
    )

writePulsarFixture :: FilePath -> FilePath -> PulsarFixture -> IO (Either String MessageId)
writePulsarFixture kubeconfig cache (PulsarFixture topic label payload) =
  withSelectedPulsar kubeconfig cache $ \admin client -> do
    present <- observePresence admin topic
    when present (throwE "the fixture Pulsar topic already exists")
    protocol "Pulsar topic create" (pulsarTopicEnsureAdmin admin topic)
    visible <- observePresence admin topic
    unless visible (throwE "the created fixture topic was unavailable")
    connection <- protocol "Pulsar producer connect" (connect (client label))
    receipt <- protocol "Pulsar produce" (produce connection (ProduceRequest topic payload))
    pure (produceReceiptMessageId receipt)

readPulsarFixture :: FilePath -> FilePath -> PulsarFixture -> MessageId -> IO (Either String ())
readPulsarFixture kubeconfig cache (PulsarFixture topic label payload) expected =
  withSelectedPulsar kubeconfig cache $ \admin client -> do
    present <- observePresence admin topic
    unless present (throwE "the retained fixture topic was absent")
    connection <- protocol "Pulsar consumer connect" (connect (client label))
    let subscription = SubscriptionName label
    delivered <-
      protocol "Pulsar consume" (consumeMessage connection (ConsumeRequest topic subscription))
    case delivered of
      Just message
        | consumedPayload message == payload
        , sameUnpartitionedEntry (consumedMessageId message) expected ->
            protocol
              "Pulsar acknowledgement"
              (ack connection (AckRequest topic subscription (consumedMessageId message)))
      _ -> throwE "Pulsar did not return the exact stored payload and ledger entry"

retirePulsarFixture :: FilePath -> FilePath -> PulsarFixture -> IO (Either String ())
retirePulsarFixture kubeconfig cache (PulsarFixture topic _ _) =
  withSelectedPulsar kubeconfig cache $ \admin _ -> do
    visible <- observePresence admin topic
    when visible (protocol "Pulsar topic deletion" (pulsarTopicDeleteAdmin admin topic))
    residue <- observePresence admin topic
    when residue (throwE "the exact fixture Pulsar topic remains present")

withSelectedPulsar
  :: FilePath
  -> FilePath
  -> (PulsarAdminConfig -> (Text.Text -> PulsarClientConfig) -> ExceptT String IO result)
  -> IO (Either String result)
withSelectedPulsar kubeconfig cache action =
  withApplicationPortForward
    kubeconfig
    cache
    "platform-pulsar"
    "service/pulsar"
    [6650, 8080]
    observePorts
 where
  observePorts [brokerPort, adminPort] =
    runExceptT $
      action
        (PulsarAdminConfig "127.0.0.1" adminPort)
        (\label -> PulsarClientConfig "127.0.0.1" brokerPort label StayOnConnectedBroker)
  observePorts _ = pure (Left "the selected Pulsar port mappings were unavailable")

observePresence :: PulsarAdminConfig -> TopicName -> ExceptT String IO Bool
observePresence admin topic = ExceptT (readPresence (10 :: Int))
 where
  readPresence attempts = do
    observed <- pulsarTopicExistsAdmin admin topic
    case observed of
      Right present -> pure (Right present)
      Left _ | attempts > 1 -> threadDelay 250000 >> readPresence (attempts - 1)
      Left _ -> pure (Left "exact Pulsar topic presence could not be observed")

protocol :: String -> IO (Either PulsarClientError result) -> ExceptT String IO result
protocol label action = ExceptT (toResult (label ++ " failed") <$> action)

toResult :: String -> Either err result -> Either String result
toResult failure = either (const (Left failure)) Right

sameUnpartitionedEntry :: MessageId -> MessageId -> Bool
sameUnpartitionedEntry (MessageId left) (MessageId right) =
  case (decodeMessageIdText left, decodeMessageIdText right) of
    (Right observed, Right produced) ->
      messageIdLedgerId observed == messageIdLedgerId produced
        && messageIdEntryId observed == messageIdEntryId produced
        && all unpartitioned [observed, produced]
    _ -> False
 where
  unpartitioned message =
    messageIdPartition message `elem` [Nothing, Just (-1)]
      && messageIdBatchIndex message `elem` [Nothing, Just (-1)]
