{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE RankNTypes #-}

-- | Seed and observe the phase's durable application stores and the VS Code
-- workspace across one
-- supported kind recreation. Cleanup uses the exact fixture identities.
module Prodbox.Test.Phase06Persistence
  ( ApplicationKubernetes
  , observeApplicationPersistence
  ) where

import Control.Monad (unless)
import Control.Monad.Trans.Except (ExceptT (..), runExceptT, throwE)
import Data.ByteString (ByteString)
import Prodbox.Test.Phase06MinioEndpoint (withApplicationMinio)
import Prodbox.Test.Phase06ObjectStore
  ( minioFixture
  , readMinioFixture
  , retireMinioFixture
  , writeMinioFixture
  )
import Prodbox.Test.Phase06Postgres
  ( databaseFixture
  , retireDatabaseFixture
  , seedDatabaseFixture
  , verifyDatabaseFixture
  )
import Prodbox.Test.Phase06Pulsar
  ( pulsarFixture
  , readPulsarFixture
  , retirePulsarFixture
  , writePulsarFixture
  )
import Prodbox.Test.Phase06Volumes (observeRetainedDirectories)
import Prodbox.Test.Phase06Workspace
  ( retireWorkspaceMarker
  , seedWorkspaceMarker
  , verifyWorkspaceMarker
  )
import System.FilePath ((</>))

type ApplicationKubernetes =
  forall result
   . ( FilePath
       -> ([String] -> ByteString -> IO (Either String (Int, String, String)))
       -> IO (Either String result)
     )
  -> IO (Either String result)

-- Return the primary observation and exact cleanup independently. A failed
-- node recreation can make the fixtures unobservable; the caller then keeps
-- the test scope and recovers its original control operation.
observeApplicationPersistence
  :: ApplicationKubernetes
  -> FilePath
  -> String
  -> IO (Either String ())
  -> IO (Either String (), Either String ())
observeApplicationPersistence withKubernetes scope nonce recreate = do
  before <- withKubernetes (\_ kubectl -> observeRetainedDirectories kubectl scope)
  case (databaseFixture nonce, pulsarFixture nonce, before) of
    (Right database, Right topic, Right directories) -> do
      let object = minioFixture nonce
      committedDatabase <- withKubernetes (\_ kubectl -> seedDatabaseFixture kubectl database)
      case committedDatabase of
        Left failure -> do
          databaseCleanup <- withKubernetes (\_ kubectl -> retireDatabaseFixture kubectl database)
          pure (Left failure, databaseCleanup)
        Right databaseBinding -> do
          committedObject <-
            withKubernetes (\kubeconfig _ -> withApplicationMinio kubeconfig cache (`writeMinioFixture` object))
          case committedObject of
            Left failure -> do
              databaseCleanup <- withKubernetes (\_ kubectl -> retireDatabaseFixture kubectl database)
              pure (Left failure, databaseCleanup >> Left "the MinIO object write has no exact receipt")
            Right version -> do
              committedMessage <- withKubernetes (\kubeconfig _ -> writePulsarFixture kubeconfig cache topic)
              committedWorkspace <- withKubernetes (\_ kubectl -> seedWorkspaceMarker kubectl nonce)
              primary <- case (,) <$> committedMessage <*> committedWorkspace of
                Left failure -> pure (Left failure)
                Right (message, ()) -> runExceptT $ do
                  ExceptT recreate
                  ExceptT $ withKubernetes $ \kubeconfig kubectl -> runExceptT $ do
                    after <- ExceptT (observeRetainedDirectories kubectl scope)
                    unless (directories == after) (throwE "a retained application directory changed identity")
                    ExceptT (verifyDatabaseFixture kubectl database databaseBinding)
                    ExceptT (withApplicationMinio kubeconfig cache (\config -> readMinioFixture config object version))
                    ExceptT (readPulsarFixture kubeconfig cache topic message)
                    ExceptT (verifyWorkspaceMarker kubectl nonce)
              databaseCleanup <- withKubernetes (\_ kubectl -> retireDatabaseFixture kubectl database)
              objectCleanup <- withKubernetes $ \kubeconfig _ ->
                withApplicationMinio kubeconfig cache (\config -> retireMinioFixture config object version)
              topicCleanup <- case committedMessage of
                Left _ -> pure (Left "the Pulsar fixture write has no exact receipt")
                Right _ -> withKubernetes (\kubeconfig _ -> retirePulsarFixture kubeconfig cache topic)
              workspaceCleanup <- withKubernetes (\_ kubectl -> retireWorkspaceMarker kubectl)
              pure (primary, databaseCleanup >> objectCleanup >> topicCleanup >> workspaceCleanup)
    (Left failure, _, _) -> noEffect failure
    (_, Left failure, _) -> noEffect failure
    (_, _, Left failure) -> noEffect failure
 where
  cache = scope </> "platform-kube-cache"
  noEffect failure = pure (Left failure, Right ())
