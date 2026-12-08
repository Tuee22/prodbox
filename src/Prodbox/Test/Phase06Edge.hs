{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}

-- | Independently read the selected kind public edge using the deployment's
-- cert-manager CA and the validated numeric host address.
module Prodbox.Test.Phase06Edge
  ( AuthenticatedLoadObservation (..)
  , withSelectedLocalEdge
  , observeAuthenticatedRoutes
  ) where

import Control.Concurrent.Async (mapConcurrently)
import Control.Exception (IOException, try)
import Control.Monad (replicateM, unless)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.Aeson (Value, eitherDecodeStrict', withObject, (.:))
import Data.Aeson.Types (parseEither)
import Data.Bits (shiftR)
import Data.ByteString qualified as BS
import Data.ByteString.Base64 qualified as Base64
import Data.ByteString.Char8 qualified as BS8
import Data.ByteString.Lazy qualified as BL
import Data.PEM (PEM (..), pemParseBS)
import Data.Text qualified as Text
import Data.Word (Word64)
import Data.X509
  ( AltName (AltNameIP)
  , ExtSubjectAltName (..)
  , HashALG (HashSHA256)
  , SignedCertificate
  , certExtensions
  , decodeSignedCertificate
  , extensionGet
  )
import Data.X509.CertificateStore (makeCertificateStore)
import Data.X509.Validation
  ( FailedReason (NameMismatch)
  , ValidationHooks (hookValidateName)
  , defaultChecks
  , defaultHooks
  , validate
  )
import GHC.Clock (getMonotonicTimeNSec)
import Network.Connection (TLSSettings (TLSSettings))
import Network.HTTP.Client
  ( Manager
  , ManagerSettings (managerConnCount, managerIdleConnectionCount, managerRetryableException)
  , managerSetMaxHeaderLength
  , managerSetMaxNumberHeaders
  , managerSetProxy
  , newManager
  , noProxy
  )
import Network.HTTP.Client.TLS (mkManagerSettings)
import Network.HTTP.Types (Header, Method, renderSimpleQuery)
import Network.Socket
  ( AddrInfo (addrAddress, addrFlags, addrSocketType)
  , AddrInfoFlag (AI_NUMERICHOST)
  , SockAddr (SockAddrInet, SockAddrInet6)
  , SocketType (Stream)
  , defaultHints
  , getAddrInfo
  , hostAddress6ToTuple
  , hostAddressToTuple
  )
import Network.TLS
  ( ClientHooks (onServerCertificate)
  , ClientParams (clientDebug, clientHooks, clientShared)
  , DebugParams (debugKeyLogger, debugTraceKey)
  , Shared (sharedCAStore)
  , defaultParamsClient
  )
import Prodbox.Config.KindPlan (PublicationMapping (publicationListenAddress))
import Prodbox.Control.PlatformCatalog (kindEdgePublishedHost)
import Prodbox.Http.Client (defaultHttpConfig, httpRequestRawBoundedWithManager)
import Prodbox.Settings.Coordinate (ipLiteralText)
import System.Timeout (timeout)

withSelectedLocalEdge
  :: PublicationMapping
  -> BS.ByteString
  -> (Manager -> String -> IO value)
  -> IO (Either String value)
withSelectedLocalEdge publication encodedCa action = do
  addresses <-
    try
      ( getAddrInfo
          (Just defaultHints {addrFlags = [AI_NUMERICHOST], addrSocketType = Stream})
          (Just host)
          Nothing
      )
  case ( concatMap addressBytes (either (const []) id (addresses :: Either IOException [AddrInfo]))
       , readCa encodedCa
       ) of
    ([ip], Right authority) -> do
      let base = defaultParamsClient host ""
          checkName observed certificate
            | unbracket observed == host
            , Just (ExtSubjectAltName names) <- extensionGet (certExtensions certificate)
            , AltNameIP ip `elem` names =
                []
            | otherwise = [NameMismatch observed]
          hooks =
            (clientHooks base)
              { onServerCertificate =
                  validate HashSHA256 (defaultHooks {hookValidateName = checkName}) defaultChecks
              }
          params =
            base
              { clientShared = (clientShared base) {sharedCAStore = makeCertificateStore [authority]}
              , clientHooks = hooks
              , clientDebug = (clientDebug base) {debugKeyLogger = const (pure ()), debugTraceKey = const (pure ())}
              }
          settings =
            managerSetProxy noProxy $
              managerSetMaxHeaderLength 4096 $
                managerSetMaxNumberHeaders 100 $
                  (mkManagerSettings (TLSSettings params) Nothing)
                    { managerConnCount = 4
                    , managerIdleConnectionCount = 0
                    , managerRetryableException = const False
                    }
      client <- try (newManager settings)
      case client of
        Left (_ :: IOException) -> pure (Left "could not open the scoped TLS manager")
        Right manager -> Right <$> action manager ("https://" ++ kindEdgePublishedHost publication)
    _ -> pure (Left "the selected public address or cert-manager CA is unobservable")
 where
  host = case Text.unpack (ipLiteralText (publicationListenAddress publication)) of
    "0.0.0.0" -> "127.0.0.1"
    "::" -> "::1"
    address -> address
  unbracket address = case address of
    '[' : rest | not (null rest) && last rest == ']' -> init rest
    _ -> address

readCa :: BS.ByteString -> Either String SignedCertificate
readCa encoded = do
  bytes <-
    Base64.decode (BS8.takeWhile (\character -> character /= '\r' && character /= '\n') encoded)
  if BS.length bytes > 16384 then Left "local CA certificate is too large" else pure ()
  blocks <- pemParseBS bytes
  case blocks of
    [PEM "CERTIFICATE" [] contents] -> decodeSignedCertificate contents
    _ -> Left "expected one local CA certificate"

addressBytes :: AddrInfo -> [BS.ByteString]
addressBytes info = case addrAddress info of
  SockAddrInet _ address ->
    let (a, b, c, d) = hostAddressToTuple address in [BS.pack [a, b, c, d]]
  SockAddrInet6 _ _ address _ ->
    let (a, b, c, d, e, f, g, h) = hostAddress6ToTuple address
        bytes word = [fromIntegral (shiftR word 8), fromIntegral word]
     in [BS.pack (concatMap bytes [a, b, c, d, e, f, g, h])]
  _ -> []

data AuthenticatedLoadObservation = AuthenticatedLoadObservation
  { authenticatedApiReads :: !Int
  , authenticatedSessionReads :: !Int
  , authenticatedConcurrency :: !Int
  , authenticatedElapsedMicros :: !Word64
  , authenticatedLongestRequestMicros :: !Word64
  }
  deriving (Eq, Show)

-- | Exercise real Keycloak password grants and the application protocols that
-- validate the issued audience. All inputs are created for the selected test
-- scope. Diagnostics carry only the failed assertion name.
observeAuthenticatedRoutes
  :: Manager
  -> String
  -> BS.ByteString
  -> BS.ByteString
  -> IO (Either String AuthenticatedLoadObservation)
observeAuthenticatedRoutes manager origin credentials sessionId = runExceptT $ do
  require "the test session identifier is invalid" $
    BS.length sessionId == 32
      && BS.all (\byte -> byte >= 48 && byte <= 57 || byte >= 97 && byte <= 102) sessionId
  (password, apiSecret, websocketSecret) <- case BS.split 0 credentials of
    [user, api, websocket, trailing]
      | BS.null trailing
          && all (\value -> not (BS.null value) && BS.length value < 512) [user, api, websocket] ->
          pure (user, api, websocket)
    _ -> throwE "the scoped Keycloak credential projection had an unexpected shape"
  apiToken <- grant "prodbox-api" password apiSecret
  websocketToken <- grant "prodbox-websocket" password websocketSecret
  let apiHeaders = [("Authorization", "Bearer " <> apiToken)]
      websocketHeaders = [("Authorization", "Bearer " <> websocketToken)]
      apiPath = "/api/phase-six"
      sessionPath = "?session=" ++ BS8.unpack sessionId
      payload = "phase-six-" <> sessionId
  unauthenticated <- call "GET" [] apiPath Nothing
  require "API accepted an unauthenticated request" (status unauthenticated `elem` [401, 403])
  wrongAudience <- call "GET" websocketHeaders apiPath Nothing
  require "API accepted a websocket token" (status wrongAudience `elem` [401, 403])
  checkApi apiHeaders apiPath
  websocketDenied <- call "GET" apiHeaders ("/ws/state" ++ sessionPath) Nothing
  require "websocket accepted the API audience" (status websocketDenied `elem` [401, 403])
  connected <- call "POST" websocketHeaders ("/ws/connect" ++ sessionPath ++ "&reset=true") Nothing
  require "websocket did not open the scoped Redis session" (status connected == 200)
  published <- call "POST" websocketHeaders ("/ws/publish" ++ sessionPath) (Just payload)
  require "websocket did not publish the scoped payload" (status published == 200)
  let readSession = checkSession websocketHeaders sessionPath payload
  readSession
  observeLoad (checkApi apiHeaders apiPath) readSession
 where
  checkApi headers path = do
    response <- call "GET" headers path Nothing
    require "the real API token was refused" (status response == 200)
    document <- bodyJson response
    case parseEither
      ( withObject
          "authenticated API result"
          (\value -> (,,) <$> value .: "mode" <*> value .: "path" <*> value .: "pod")
      )
      document of
      Right (mode, observedPath, pod) ->
        require
          "the authenticated API result had a different workload or path"
          (mode == ("api" :: String) && observedPath == path && not (null (pod :: String)))
      Left _ -> throwE "the authenticated API result was unavailable"
  checkSession headers sessionPath payload = do
    response <- call "GET" headers ("/ws/state" ++ sessionPath) Nothing
    require "websocket could not read back the scoped Redis session" (status response == 200)
    document <- bodyJson response
    case parseEither
      ( withObject
          "websocket session"
          (\value -> (,,) <$> value .: "session" <*> value .: "messages" <*> value .: "connectedBy")
      )
      document of
      Right (session, messages, pod) ->
        require
          "the Redis session did not return the exact websocket payload"
          (session == BS8.unpack sessionId && messages == [BS8.unpack payload] && not (null (pod :: String)))
      Left _ -> throwE "the websocket session result was unavailable"
  call
    :: Method
    -> [Header]
    -> String
    -> Maybe BS.ByteString
    -> ExceptT String IO (Int, [Header], BS.ByteString)
  call verb headers path payload =
    ExceptT $
      either (const (Left "the selected HTTPS request was unobservable")) Right
        <$> httpRequestRawBoundedWithManager
          manager
          defaultHttpConfig
          262144
          verb
          headers
          (origin ++ path)
          (BL.fromStrict <$> payload)
  status (code, _, _) = code
  bodyJson (_, _, body) =
    either
      (const (throwE "the scoped HTTP response was not JSON"))
      pure
      (eitherDecodeStrict' body :: Either String Value)
  grant client password secret = do
    let form =
          renderSimpleQuery
            False
            [ ("grant_type", "password")
            , ("client_id", client)
            , ("client_secret", secret)
            , ("username", "demo-user")
            , ("password", password)
            ]
    response <-
      call
        "POST"
        [("Content-Type", "application/x-www-form-urlencoded")]
        "/auth/realms/prodbox/protocol/openid-connect/token"
        (Just form)
    require "the scoped Keycloak grant was refused" (status response == 200)
    document <- bodyJson response
    case parseEither (withObject "Keycloak access token" (.: "access_token")) document of
      Right token | not (Text.null token) -> pure (BS8.pack (Text.unpack token))
      _ -> throwE "the scoped Keycloak grant returned no access token"
  require message condition = unless condition (throwE message)

observeLoad
  :: ExceptT String IO () -> ExceptT String IO () -> ExceptT String IO AuthenticatedLoadObservation
observeLoad api session = do
  let requestsPerWorker = 24
      worker action = runExceptT (replicateM requestsPerWorker (elapsedRequest action))
      scheduled = [api, session, api, session]
      readsPerRoute = 2 * requestsPerWorker
  started <- liftIO getMonotonicTimeNSec
  outcomes <- liftIO (timeout 30000000 (mapConcurrently worker scheduled))
  finished <- liftIO getMonotonicTimeNSec
  samples <- case outcomes of
    Nothing -> throwE "the authenticated edge load exceeded its 30 second deadline"
    Just completed -> either throwE (pure . concat) (sequence completed)
  pure $
    AuthenticatedLoadObservation
      readsPerRoute
      readsPerRoute
      (length scheduled)
      ((finished - started) `div` 1000)
      (maximum (0 : samples))
 where
  elapsedRequest :: ExceptT String IO () -> ExceptT String IO Word64
  elapsedRequest action = do
    started <- liftIO getMonotonicTimeNSec
    action
    finished <- liftIO getMonotonicTimeNSec
    pure ((finished - started) `div` 1000)
