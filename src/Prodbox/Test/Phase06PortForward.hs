{-# LANGUAGE ImportQualifiedPost #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | Keep the loopback forward owned by the selected Kubernetes observation.
-- A successful TCP connection on its own is no evidence that kubectl bound it.
module Prodbox.Test.Phase06PortForward (withApplicationPortForward) where

import Control.Exception (IOException, bracket, try)
import Data.ByteString qualified as ByteString
import Data.ByteString.Char8 qualified as BS8
import Data.List (delete)
import Network.Socket qualified as Socket
import Prodbox.Subprocess
  ( BackgroundProcess (backgroundStdoutHandle)
  , Subprocess (..)
  , startBackgroundProcess
  , stopBackgroundProcess
  )
import System.IO (Handle)
import System.Timeout (timeout)

withApplicationPortForward
  :: FilePath
  -> FilePath
  -> String
  -> String
  -> [Int]
  -> ([Int] -> IO (Either String result))
  -> IO (Either String result)
withApplicationPortForward kubeconfig cache namespace target ports observe = do
  result <- try $ timeout 120000000 $ do
    locals <- reserve (length ports)
    let coordinates = zip locals ports
        forwards = map (\(local, remote) -> show local ++ ":" ++ show remote) coordinates
        expected =
          [ BS8.pack ("Forwarding from 127.0.0.1:" ++ show local ++ " -> " ++ show remote)
          | (local, remote) <- coordinates
          ]
        spec =
          Subprocess
            "/usr/bin/kubectl"
            ( [ "--kubeconfig"
              , kubeconfig
              , "--cache-dir"
              , cache
              , "--request-timeout=15s"
              , "--namespace"
              , namespace
              , "port-forward"
              , "--address=127.0.0.1"
              , target
              ]
                ++ forwards
            )
            (Just [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")])
            Nothing
    bracket
      (startBackgroundProcess spec)
      (either (const (pure ())) stopBackgroundProcess)
      (observeForward locals expected)
  pure $ case result of
    Left (_ :: IOException) -> Left "the selected Kubernetes port-forward was unobservable"
    Right Nothing -> Left "the selected Kubernetes port-forward deadline expired"
    Right (Just value) -> value
 where
  observeForward locals expected (Right process)
    | Just output <- backgroundStdoutHandle process = do
        ready <- timeout 20000000 (awaitForwards output expected)
        if ready == Just True
          then observe locals
          else pure (Left "kubectl did not acknowledge the selected loopback mappings")
  observeForward _ _ _ = pure (Left "the selected Kubernetes port-forward could not start")
  reserve 0 = pure []
  reserve count = bracket open Socket.close $ \socket -> do
    Socket.bind socket (Socket.SockAddrInet 0 (Socket.tupleToHostAddress (127, 0, 0, 1)))
    port <- Socket.socketPort socket
    remaining <- reserve (count - 1)
    pure (fromIntegral port : remaining)
  open = Socket.socket Socket.AF_INET Socket.Stream Socket.defaultProtocol

awaitForwards :: Handle -> [ByteString.ByteString] -> IO Bool
awaitForwards _ [] = pure True
awaitForwards output possible = do
  line <- readLine 64 []
  case line of
    Just observed | observed `elem` possible -> awaitForwards output (delete observed possible)
    _ -> pure False
 where
  readLine :: Int -> [ByteString.ByteString] -> IO (Maybe ByteString.ByteString)
  readLine 0 _ = pure Nothing
  readLine remaining chunks = do
    next <- ByteString.hGet output 1
    case BS8.unpack next of
      "" -> pure Nothing
      "\n" -> pure (Just (ByteString.concat (reverse chunks)))
      _ -> readLine (remaining - 1) (next : chunks)
