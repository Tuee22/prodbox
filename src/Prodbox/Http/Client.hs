{-# LANGUAGE OverloadedStrings #-}

-- | Native Haskell HTTP client wrapping 'Network.HTTP.Client' and
-- 'Network.HTTP.Client.TLS'. Replaces the legacy curl subprocess pattern
-- on the host side per Sprint 2.17 and the secret-derivation doctrine
-- (@documents/engineering/secret_derivation_doctrine.md at revision `583443f`@).
module Prodbox.Http.Client
  ( HttpError (..)
  , HttpBoundedError (..)
  , HttpResponseHeaderLimit (..)
  , httpBoundedResponseMaximumEarlyHintBlocks
  , httpBoundedResponseMaximumHeaderFields
  , httpBoundedResponseMaximumHeaderLineBytes
  , HttpConfig (..)
  , sharedTlsManager
  , defaultHttpConfig
  , httpGetText
  , httpGetJson
  , httpGetJsonWithHeaders
  , httpPostJsonResponseJson
  , httpPostJsonWithHeaders
  , httpPostJsonNoResponse
  , httpRequestRaw
  , httpRequestRawBounded
  , httpRequestRawBoundedWithHeaders
  , httpRequestRawBoundedWithManager
  , httpRequestRawBoundedNoIdle
  , httpRequestNoBody
  , HttpDownloadError (..)
  , HttpDownload (..)
  , renderHttpDownloadError
  , httpDownloadToFile
  , httpDownloadHttpsToFile
  , renderHttpError
  )
where

import Control.Exception (Exception, IOException, SomeException, throwIO, try)
import Control.Monad (when)
import Crypto.Hash.SHA256 qualified as SHA256
import Data.Aeson (FromJSON, ToJSON, eitherDecode, encode)
import Data.ByteString qualified as BS
import Data.ByteString.Internal qualified as BSI
import Data.ByteString.Lazy qualified as BL
import Data.ByteString.Lazy.Char8 qualified as BL8
import Data.IORef (atomicModifyIORef', newIORef)
import Foreign.ForeignPtr (withForeignPtr)
import Foreign.Marshal.Utils (copyBytes)
import Foreign.Ptr (castPtr, plusPtr)
import Network.HTTP.Client
  ( BodyReader
  , HttpException (..)
  , HttpExceptionContent (..)
  , Manager
  , ManagerSettings (managerIdleConnectionCount, managerModifyRequest)
  , Request
  , RequestBody (..)
  , Response
  , brRead
  , earlyHintHeadersReceived
  , httpLbs
  , managerRetryableException
  , managerSetMaxHeaderLength
  , managerSetMaxNumberHeaders
  , managerTlsConnection
  , method
  , newManager
  , parseRequest
  , redirectCount
  , requestBody
  , requestHeaders
  , responseBody
  , responseHeaders
  , responseStatus
  , responseTimeout
  , responseTimeoutMicro
  , secure
  , withResponse
  )
import Network.HTTP.Client.Internal (Connection, managerTlsProxyConnection)
import Network.HTTP.Client.TLS (tlsManagerSettings)
import Network.HTTP.Types.Header (Header)
import Network.HTTP.Types.Method (Method)
import Network.HTTP.Types.Status (statusCode)
import Network.Socket (HostAddress)
import Numeric.Natural (Natural)
import Prodbox.Http.BodyBufferBudget
import System.Directory (removeFile)
import System.IO (Handle, IOMode (WriteMode), withFile)
import System.IO.Unsafe (unsafePerformIO)

-- | Errors that surface from an HTTP request through this module.
data HttpError
  = HttpConnectionFailure String
  | HttpTimeout String
  | HttpStatus Int String
  | HttpDecode String
  deriving (Eq, Show)

instance Exception HttpError

-- | Error from a response whose body is consumed under an allocation bound.
-- Transport failures retain the shared 'HttpError' taxonomy; crossing the
-- bound is distinct and reports the first observed size beyond the ceiling.
data HttpBoundedError
  = HttpBoundedTransport !HttpError
  | HttpBoundedResponseTooLarge !Natural !Int
  | HttpBoundedResponseHeadersTooLarge !HttpResponseHeaderLimit !Int !Int
  deriving (Eq, Show)

data HttpResponseHeaderLimit
  = HttpResponseEarlyHintBlocks
  | HttpResponseRetainedHeaderFields
  deriving (Eq, Show)

-- Keep the pinned parser's complete final-header domain. Aggregate retained
-- fields and recursive informational blocks have independent per-call limits.
-- These protocol limits are not a decoded-heap or complete HTTP memory proof.
httpBoundedResponseMaximumEarlyHintBlocks
  , httpBoundedResponseMaximumHeaderFields
  , httpBoundedResponseMaximumHeaderLineBytes
    :: Int
httpBoundedResponseMaximumEarlyHintBlocks = 100
httpBoundedResponseMaximumHeaderFields = 100
httpBoundedResponseMaximumHeaderLineBytes = 4096

data HeaderBudgetUsage = HeaderBudgetUsage !Int !Int

data HeaderBlockKind = EarlyHintHeaderBlock | FinalHeaderBlock

data HeaderBudgetException = HeaderBudgetException !HttpResponseHeaderLimit !Int !Int
  deriving (Show)

instance Exception HeaderBudgetException

consumeHeaderBlock
  :: HeaderBlockKind
  -> [Header]
  -> HeaderBudgetUsage
  -> (HeaderBudgetUsage, Either HeaderBudgetException ())
consumeHeaderBlock kind fields previous@(HeaderBudgetUsage blocks count)
  | nextBlocks > httpBoundedResponseMaximumEarlyHintBlocks =
      ( previous
      , Left
          ( HeaderBudgetException
              HttpResponseEarlyHintBlocks
              nextBlocks
              httpBoundedResponseMaximumEarlyHintBlocks
          )
      )
  | nextCount > httpBoundedResponseMaximumHeaderFields =
      ( previous
      , Left
          ( HeaderBudgetException
              HttpResponseRetainedHeaderFields
              nextCount
              httpBoundedResponseMaximumHeaderFields
          )
      )
  | otherwise = (HeaderBudgetUsage nextBlocks nextCount, Right ())
 where
  nextBlocks = case kind of
    EarlyHintHeaderBlock -> blocks + 1
    FinalHeaderBlock -> blocks
  nextCount = count + length fields

-- | Per-call configuration. 'httpRequestTimeoutMicros' is enforced via
-- 'responseTimeout' on the 'Request' before sending.
data HttpConfig = HttpConfig
  { httpRequestTimeoutMicros :: Int
  }
  deriving (Eq, Show)

-- | Default: 10 second timeout, mirroring the legacy @curl --max-time 10@
-- pattern used by the pre-Sprint-2.17 fetch-public-ip call sites.
defaultHttpConfig :: HttpConfig
defaultHttpConfig =
  HttpConfig {httpRequestTimeoutMicros = 10 * 1000 * 1000}

-- | Render an 'HttpError' as the single-line operator-facing string used by
-- the legacy curl call sites.
renderHttpError :: HttpError -> String
renderHttpError httpErr = case httpErr of
  HttpConnectionFailure msg -> "HTTP connection failure: " ++ msg
  HttpTimeout msg -> "HTTP timeout: " ++ msg
  HttpStatus code body ->
    "HTTP " ++ show code ++ " response: " ++ truncateBody body
  HttpDecode msg -> "HTTP response decode error: " ++ msg
 where
  truncateBody body
    | length body > 200 = take 200 body ++ "…"
    | otherwise = body

-- | The shared TLS 'Manager' for standing clients, constructed once (Sprint
-- 1.64). @http-client@ 'Manager's are designed for concurrent reuse and pool
-- connections per host, so a single shared manager is both correct and the
-- point of this singleton: counterexample @LCPC-2026-07-11@ traced a gateway
-- hot-path CPU driver to the per-call @newManager@ construction (a fresh TLS
-- context and connection pool on every request). The @unsafePerformIO@ +
-- @NOINLINE@ idiom is the standard way to create such a value once; it lives
-- only here, outside every daemon-runtime module, and the shared @Manager@ is
-- immutable after construction.
{-# NOINLINE sharedTlsManager #-}
sharedTlsManager :: Manager
sharedTlsManager = unsafePerformIO (newManager boundedTlsManagerSettings)

boundedTlsManagerSettings :: ManagerSettings
boundedTlsManagerSettings =
  -- The caller owns observation and any retry after an uncertain send.
  managerSetMaxHeaderLength httpBoundedResponseMaximumHeaderLineBytes $
    managerSetMaxNumberHeaders httpBoundedResponseMaximumHeaderFields $
      tlsManagerSettings {managerRetryableException = const False}

-- One process-wide manager, not one manager/reaper per request. Its pool
-- destroys released connections without inserting a key or idle socket. Active
-- requests and the manager/reaper itself retain their separate funding terms.
{-# NOINLINE noIdleTlsManager #-}
noIdleTlsManager :: Manager
noIdleTlsManager =
  unsafePerformIO
    ( newManager
        boundedTlsManagerSettings
          { managerIdleConnectionCount = 0
          , managerTlsConnection = pure noIdleTlsConnection
          , managerTlsProxyConnection = pure noIdleTlsProxyConnection
          }
    )

-- The SDK eagerly asks for both factories while creating a manager. The
-- handlers below defer that setup until a TLS connection is requested. A data
-- CAF retains both original SDK factories once; plain HTTP never forces it.
data NoIdleTlsFactories
  = NoIdleTlsFactories
      !(Maybe HostAddress -> String -> Int -> IO Connection)
      !( BS.ByteString
         -> (Connection -> IO ())
         -> String
         -> Maybe HostAddress
         -> String
         -> Int
         -> IO Connection
       )

{-# NOINLINE noIdleTlsFactories #-}
noIdleTlsFactories :: NoIdleTlsFactories
noIdleTlsFactories =
  unsafePerformIO
    ( NoIdleTlsFactories
        <$> managerTlsConnection tlsManagerSettings
        <*> managerTlsProxyConnection tlsManagerSettings
    )

noIdleTlsConnection :: Maybe HostAddress -> String -> Int -> IO Connection
noIdleTlsConnection address host port = case noIdleTlsFactories of
  NoIdleTlsFactories connect _ -> connect address host port

noIdleTlsProxyConnection
  :: BS.ByteString
  -> (Connection -> IO ())
  -> String
  -> Maybe HostAddress
  -> String
  -> Int
  -> IO Connection
noIdleTlsProxyConnection headers prepare server address host port = case noIdleTlsFactories of
  NoIdleTlsFactories _ connect -> connect headers prepare server address host port

-- | Run an action against the shared TLS 'Manager'. The TLS manager handles
-- both @http://@ and @https://@ URLs and reuses connections per host.
withManager :: (Manager -> IO a) -> IO a
withManager action = action sharedTlsManager

-- | Execute an HTTP request and return the parsed 'Response', translating
-- exceptions into 'HttpError'.
runRequest :: HttpConfig -> Request -> IO (Either HttpError (Response BL.ByteString))
runRequest config requestWithoutTimeout = do
  let request =
        requestWithoutTimeout
          { responseTimeout = responseTimeoutMicro (httpRequestTimeoutMicros config)
          }
  result <- try (withManager (\mgr -> httpLbs request mgr))
  pure $ case result of
    Right response -> Right response
    Left (HttpExceptionRequest _ content) -> Left (translateExceptionContent content)
    Left (InvalidUrlException url reason) ->
      Left (HttpConnectionFailure ("invalid URL " ++ url ++ ": " ++ reason))

-- | Translate an 'HttpExceptionContent' into an 'HttpError'. The
-- 'ConnectionTimeout' / 'ResponseTimeout' arms map to 'HttpTimeout'; all
-- other failure modes map to 'HttpConnectionFailure'.
translateExceptionContent :: HttpExceptionContent -> HttpError
translateExceptionContent content = case content of
  ConnectionTimeout -> HttpTimeout "connection timeout"
  ResponseTimeout -> HttpTimeout "response timeout"
  StatusCodeException response body ->
    HttpStatus
      (statusCode (responseStatus response))
      (BL8.unpack (BL.fromStrict body))
  _ -> HttpConnectionFailure (renderExceptionContent content)

renderExceptionContent :: HttpExceptionContent -> String
renderExceptionContent = show

-- | GET the URL and return the response body as text. Non-2xx status is
-- reported through 'HttpError'.
httpGetText :: HttpConfig -> String -> IO (Either HttpError String)
httpGetText config url = do
  requestResult <- try (parseRequest url) :: IO (Either SomeException Request)
  case requestResult of
    Left ex -> pure (Left (HttpConnectionFailure (show ex)))
    Right request -> do
      result <- runRequest config request
      pure $ case result of
        Left err -> Left err
        Right response ->
          let status = statusCode (responseStatus response)
              body = BL8.unpack (responseBody response)
           in if status >= 200 && status < 300
                then Right body
                else Left (HttpStatus status body)

-- | GET the URL, decode the JSON response body into the requested type.
httpGetJson :: (FromJSON a) => HttpConfig -> String -> IO (Either HttpError a)
httpGetJson config url = do
  textResult <- httpGetText config url
  pure $ case textResult of
    Left err -> Left err
    Right body -> case eitherDecode (BL8.pack body) of
      Left err -> Left (HttpDecode err)
      Right value -> Right value

-- | POST a JSON payload and decode the JSON response body.
httpPostJsonResponseJson
  :: (ToJSON a, FromJSON b)
  => HttpConfig
  -> String
  -> a
  -> IO (Either HttpError b)
httpPostJsonResponseJson config url payload = do
  requestResult <- try (parseRequest url) :: IO (Either SomeException Request)
  case requestResult of
    Left ex -> pure (Left (HttpConnectionFailure (show ex)))
    Right baseRequest -> do
      let request =
            baseRequest
              { method = "POST"
              , requestBody = RequestBodyLBS (encode payload)
              , requestHeaders =
                  [ ("Content-Type", "application/json")
                  , ("Accept", "application/json")
                  ]
              }
      result <- runRequest config request
      pure $ case result of
        Left err -> Left err
        Right response ->
          let status = statusCode (responseStatus response)
              body = BL8.unpack (responseBody response)
           in if status >= 200 && status < 300
                then case eitherDecode (BL8.pack body) of
                  Left err -> Left (HttpDecode err)
                  Right value -> Right value
                else Left (HttpStatus status body)

-- | Send a request with an explicit method, extra request headers, and an
-- optional JSON-encoded body, returning the raw @(status, body)@ pair. The
-- shared engine the header-bearing helpers below build on — used by the
-- authenticated Vault surface (@X-Vault-Token@ + KV / Transit / @sys\/seal@).
sendRequestRaw
  :: HttpConfig
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpError (Int, BL.ByteString))
sendRequestRaw config httpMethod extraHeaders url maybeBody = do
  requestResult <- try (parseRequest url) :: IO (Either SomeException Request)
  case requestResult of
    Left ex -> pure (Left (HttpConnectionFailure (show ex)))
    Right baseRequest -> do
      let request =
            baseRequest
              { method = httpMethod
              , requestHeaders =
                  ("Accept", "application/json")
                    : maybe [] (const [("Content-Type", "application/json")]) maybeBody
                    ++ extraHeaders
              , requestBody = maybe (requestBody baseRequest) RequestBodyLBS maybeBody
              }
      result <- runRequest config request
      pure $ case result of
        Left err -> Left err
        Right response ->
          Right (statusCode (responseStatus response), responseBody response)

-- | Send one request through the shared manager and retain the exact status and
-- response bytes.  This is the bounded-protocol substrate used by services
-- whose wire format is not JSON (for example the canonical-CBOR lifecycle
-- control-plane endpoints).  Status interpretation and response-size bounds
-- remain with the typed service client; transport errors stay normalized here.
httpRequestRaw
  :: HttpConfig
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpError (Int, BL.ByteString))
httpRequestRaw = sendRequestRaw

-- | Send one request and stream its response body into memory only while the
-- caller-supplied bound holds.  Unlike checking the size after 'httpLbs', this
-- stops consuming as soon as a chunk crosses the ceiling, so an untrusted peer
-- cannot force an unbounded lazy response allocation before the typed protocol
-- client gets to validate it. The first response is returned without redirects.
httpRequestRawBounded
  :: HttpConfig
  -> Int
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpBoundedError (Int, BS.ByteString))
httpRequestRawBounded config maximumBytes httpMethod headers url body =
  fmap (fmap statusAndBody) $
    httpRequestRawBoundedWithHeaders config maximumBytes httpMethod headers url body

-- | Read the first bounded response, including its final validated headers.
httpRequestRawBoundedWithHeaders
  :: HttpConfig
  -> Int
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpBoundedError (Int, [Header], BS.ByteString))
httpRequestRawBoundedWithHeaders = httpRequestRawBoundedWithManager sharedTlsManager

statusAndBody :: (Int, [Header], BS.ByteString) -> (Int, BS.ByteString)
statusAndBody (status, _, body) = (status, body)

-- | Same wire, header, body, redirect, retry and timeout policy as the shared
-- client. Released connections are closed rather than retained for reuse. The
-- original owner must separately bound active requests and process lifetime.
httpRequestRawBoundedNoIdle
  :: HttpConfig
  -> Int
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpBoundedError (Int, BS.ByteString))
httpRequestRawBoundedNoIdle config maximumBytes httpMethod headers url body =
  fmap (fmap statusAndBody) $
    httpRequestRawBoundedWithManager noIdleTlsManager config maximumBytes httpMethod headers url body

-- | Use a caller-owned trust store and connection policy while applying the
-- standard bounded response reader, deadline and redirect behavior.
httpRequestRawBoundedWithManager
  :: Manager
  -> HttpConfig
  -> Int
  -> Method
  -> [Header]
  -> String
  -> Maybe BL.ByteString
  -> IO (Either HttpBoundedError (Int, [Header], BS.ByteString))
httpRequestRawBoundedWithManager manager config maximumBytes httpMethod extraHeaders url maybeBody
  | maximumBytes < 0 = pure (Left (HttpBoundedResponseTooLarge 0 maximumBytes))
  | otherwise = do
      requestResult <- try (parseRequest url) :: IO (Either HttpException Request)
      case requestResult of
        Left ex ->
          pure
            (Left (HttpBoundedTransport (HttpConnectionFailure (show ex))))
        Right baseRequest -> do
          headerUsage <- newIORef (HeaderBudgetUsage 0 0)
          let consume kind fields = do
                checked <- atomicModifyIORef' headerUsage (consumeHeaderBlock kind fields)
                either throwIO pure checked
          let requestWithoutTimeout =
                baseRequest
                  { method = httpMethod
                  , requestHeaders = extraHeaders
                  , requestBody = maybe (requestBody baseRequest) RequestBodyLBS maybeBody
                  , redirectCount = 0
                  , earlyHintHeadersReceived = consume EarlyHintHeaderBlock
                  }
              request =
                requestWithoutTimeout
                  { responseTimeout = responseTimeoutMicro (httpRequestTimeoutMicros config)
                  }
          result <-
            try
              ( try
                  ( withResponse request manager $ \response -> do
                      let headers = responseHeaders response
                      consume FinalHeaderBlock headers
                      boundedBody <- readBoundedBody maximumBytes (responseBody response)
                      pure (statusCode (responseStatus response), headers, boundedBody)
                  )
              )
          pure $ case result of
            Left (HeaderBudgetException limit observed maximumAllowed) ->
              Left (HttpBoundedResponseHeadersTooLarge limit observed maximumAllowed)
            Right (Left (HttpExceptionRequest _ content)) ->
              Left (HttpBoundedTransport (translateExceptionContent content))
            Right (Left (InvalidUrlException invalidUrl reason)) ->
              Left
                ( HttpBoundedTransport
                    (HttpConnectionFailure ("invalid URL " ++ invalidUrl ++ ": " ++ reason))
                )
            Right (Right (_, _, Left observedBytes)) ->
              Left (HttpBoundedResponseTooLarge observedBytes maximumBytes)
            Right (Right (status, headers, Right body)) -> Right (status, headers, body)

readBoundedBody
  :: Int
  -> BodyReader
  -> IO (Either Natural BS.ByteString)
readBoundedBody maximumBytes reader = case bodyBufferPlan maximumBytes of
  Nothing -> pure (Left 0)
  Just initial -> BSI.mallocByteString 0 >>= go initial
 where
  go plan buffer = do
    chunk <- brRead reader
    if BS.null chunk
      then
        pure $
          Right $
            if bodyBufferUsedBytes plan == 0
              then BS.empty
              else BSI.fromForeignPtr buffer 0 (bodyBufferUsedBytes plan)
      else case appendBodyBufferChunk plan (fromIntegral (BS.length chunk)) of
        BodyBufferExceeded observed -> pure (Left observed)
        BodyBufferReuse next -> do
          copyChunk buffer (bodyBufferUsedBytes plan) chunk
          go next buffer
        BodyBufferAllocate next -> do
          replacement <- BSI.mallocByteString (bodyBufferCapacityBytes next)
          when (bodyBufferUsedBytes plan > 0) $
            withForeignPtr buffer $ \source ->
              withForeignPtr replacement $ \destination ->
                copyBytes destination source (bodyBufferUsedBytes plan)
          copyChunk replacement (bodyBufferUsedBytes plan) chunk
          go next replacement
  copyChunk buffer offset chunk =
    withForeignPtr buffer $ \destination ->
      BS.useAsCStringLen chunk $ \(source, count) ->
        copyBytes (destination `plusPtr` offset) (castPtr source) count

-- | Why a streaming download did not produce a complete, bounded body.
--
-- The size bound is separate from the transport taxonomy because crossing it
-- is a fact about the response rather than a failure to obtain one, and the
-- caller reports the two differently.
data HttpDownloadError
  = HttpDownloadTransport !HttpError
  | HttpDownloadTooLarge !Int !Int
  | HttpDownloadStatus !Int
  | HttpDownloadWriteFailed !String
  deriving (Eq, Show)

-- | What a completed download delivered.  The digest is computed over the
-- bytes as they are written, so it describes the file on disk rather than a
-- separate later read of it.
data HttpDownload = HttpDownload
  { httpDownloadBytes :: !Int
  , httpDownloadSha256 :: !String
  -- ^ Lowercase hex, without an algorithm prefix.
  }
  deriving (Eq, Show)

renderHttpDownloadError :: HttpDownloadError -> String
renderHttpDownloadError downloadErr = case downloadErr of
  HttpDownloadTransport httpErr -> renderHttpError httpErr
  HttpDownloadTooLarge observed maximumBytes ->
    "HTTP response exceeded the "
      ++ show maximumBytes
      ++ " byte ceiling at "
      ++ show observed
      ++ " bytes"
  HttpDownloadStatus status -> "HTTP " ++ show status ++ " response"
  HttpDownloadWriteFailed detail -> "download write failed: " ++ detail

-- | Stream a @GET@ body to a file under a byte ceiling, hashing it as it is
-- written.
--
-- Unlike 'httpRequestRawBounded' the body is never accumulated in memory: the
-- artifacts this exists for are hundreds of megabytes, and a retained-artifact
-- acquisition that had to hold its payload in the heap would be a resource
-- envelope rather than a transfer.  A response that crosses the ceiling, fails
-- mid-stream, or reports a non-2xx status leaves no completed file, so a
-- partial transfer cannot be mistaken for a delivered artifact.
httpDownloadToFile
  :: HttpConfig
  -> Int
  -> String
  -> FilePath
  -> IO (Either HttpDownloadError HttpDownload)
httpDownloadToFile = downloadToFile sharedTlsManager

-- | As 'httpDownloadToFile', requiring TLS on the initial request and every
-- redirect before a connection is opened.
httpDownloadHttpsToFile
  :: HttpConfig
  -> Int
  -> String
  -> FilePath
  -> IO (Either HttpDownloadError HttpDownload)
httpDownloadHttpsToFile = downloadToFile httpsDownloadManager

{-# NOINLINE httpsDownloadManager #-}
httpsDownloadManager :: Manager
httpsDownloadManager =
  unsafePerformIO $
    newManager
      boundedTlsManagerSettings
        { managerModifyRequest = \request ->
            if secure request
              then managerModifyRequest boundedTlsManagerSettings request
              else throwIO (InvalidUrlException "" "artifact download requires HTTPS")
        }

downloadToFile
  :: Manager
  -> HttpConfig
  -> Int
  -> String
  -> FilePath
  -> IO (Either HttpDownloadError HttpDownload)
downloadToFile manager config maximumBytes url destination
  | maximumBytes < 0 = pure (Left (HttpDownloadTooLarge 0 maximumBytes))
  | otherwise = do
      requestResult <- try (parseRequest url) :: IO (Either HttpException Request)
      case requestResult of
        Left ex ->
          pure (Left (HttpDownloadTransport (HttpConnectionFailure (show ex))))
        Right baseRequest -> do
          let request =
                baseRequest
                  { method = "GET"
                  , responseTimeout = responseTimeoutMicro (httpRequestTimeoutMicros config)
                  }
          streamed <-
            try
              ( withResponse request manager $ \response ->
                  let status = statusCode (responseStatus response)
                   in if status < 200 || status >= 300
                        then pure (Left (HttpDownloadStatus status))
                        else withFile destination WriteMode $ \handle ->
                          streamBoundedBody maximumBytes (responseBody response) handle
              )
          completed <- case streamed of
            Left (HttpExceptionRequest _ content) ->
              pure (Left (HttpDownloadTransport (translateExceptionContent content)))
            Left (InvalidUrlException invalidUrl reason) ->
              pure
                ( Left
                    ( HttpDownloadTransport
                        (HttpConnectionFailure ("invalid URL " ++ invalidUrl ++ ": " ++ reason))
                    )
                )
            Right outcome -> pure outcome
          case completed of
            Left err -> do
              _ <- try (removeFile destination) :: IO (Either IOException ())
              pure (Left err)
            Right download -> pure (Right download)

streamBoundedBody
  :: Int
  -> BodyReader
  -> Handle
  -> IO (Either HttpDownloadError HttpDownload)
streamBoundedBody maximumBytes reader handle = go 0 SHA256.init
 where
  go observed context = do
    chunk <- brRead reader
    if BS.null chunk
      then
        pure
          ( Right
              HttpDownload
                { httpDownloadBytes = observed
                , httpDownloadSha256 = lowerHex (SHA256.finalize context)
                }
          )
      else do
        let nextObserved = observed + BS.length chunk
        if nextObserved > maximumBytes
          then pure (Left (HttpDownloadTooLarge nextObserved maximumBytes))
          else do
            written <- try (BS.hPut handle chunk) :: IO (Either IOException ())
            case written of
              Left ex -> pure (Left (HttpDownloadWriteFailed (show ex)))
              Right () -> go nextObserved (SHA256.update context chunk)

lowerHex :: BS.ByteString -> String
lowerHex = concatMap renderByte . BS.unpack
 where
  renderByte byte =
    [hexDigit (byte `div` 16), hexDigit (byte `mod` 16)]
  hexDigit value
    | value < 10 = toEnum (fromEnum '0' + fromIntegral value)
    | otherwise = toEnum (fromEnum 'a' + fromIntegral value - 10)

-- | Decode a @(status, body)@ pair: any 2xx decodes the JSON body, anything
-- else becomes an 'HttpStatus'.
decodeJsonResponse :: (FromJSON a) => (Int, BL.ByteString) -> Either HttpError a
decodeJsonResponse (status, body)
  | status >= 200 && status < 300 =
      case eitherDecode body of
        Left err -> Left (HttpDecode err)
        Right value -> Right value
  | otherwise = Left (HttpStatus status (BL8.unpack body))

-- | GET with extra request headers (e.g. @X-Vault-Token@), decode JSON.
httpGetJsonWithHeaders
  :: (FromJSON a) => HttpConfig -> [Header] -> String -> IO (Either HttpError a)
httpGetJsonWithHeaders config extraHeaders url = do
  result <- sendRequestRaw config "GET" extraHeaders url Nothing
  pure (result >>= decodeJsonResponse)

-- | POST a JSON payload with extra request headers, decode the JSON response.
httpPostJsonWithHeaders
  :: (ToJSON a, FromJSON b)
  => HttpConfig
  -> [Header]
  -> String
  -> a
  -> IO (Either HttpError b)
httpPostJsonWithHeaders config extraHeaders url payload = do
  result <- sendRequestRaw config "POST" extraHeaders url (Just (encode payload))
  pure (result >>= decodeJsonResponse)

-- | POST a JSON payload with extra request headers and ignore the response
-- body. Any 2xx (including Vault's common 204 No Content) is success.
httpPostJsonNoResponse
  :: (ToJSON a)
  => HttpConfig
  -> [Header]
  -> String
  -> a
  -> IO (Either HttpError ())
httpPostJsonNoResponse config extraHeaders url payload = do
  result <- sendRequestRaw config "POST" extraHeaders url (Just (encode payload))
  pure $ case result of
    Left err -> Left err
    Right (status, body)
      | status >= 200 && status < 300 -> Right ()
      | otherwise -> Left (HttpStatus status (BL8.unpack body))

-- | Send a bodyless request (e.g. @PUT \/v1\/sys\/seal@) with extra headers;
-- any 2xx (including 204 No Content) is success and the response body is
-- ignored.
httpRequestNoBody
  :: HttpConfig -> Method -> [Header] -> String -> IO (Either HttpError ())
httpRequestNoBody config httpMethod extraHeaders url = do
  result <- sendRequestRaw config httpMethod extraHeaders url Nothing
  pure $ case result of
    Left err -> Left err
    Right (status, body)
      | status >= 200 && status < 300 -> Right ()
      | otherwise -> Left (HttpStatus status (BL8.unpack body))
