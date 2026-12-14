-- | Remove entries that workloads wrote into a settled test root under other
-- identities, or left group- or other-writable, which the host operator cannot
-- retire (P06-T07). One disposable container mounts only that root, without
-- network or image pull, and matched subtrees are removed without following
-- links.
module Prodbox.Control.WorkloadRemoval
  ( workloadRemovalArguments
  , removeWorkloadEntries
  ) where

import Data.ByteString qualified as ByteString
import Prodbox.Control.ServiceSupport (runWithEnvironment)

-- | The exact Docker arguments. A matched directory is pruned and removed
-- whole; symbolic links are judged only by their owner.
workloadRemovalArguments :: FilePath -> String -> FilePath -> Integer -> [String]
workloadRemovalArguments socket image root operator =
  [ "--host"
  , "unix://" ++ socket
  , "run"
  , "--rm"
  , "--pull"
  , "never"
  , "--network"
  , "none"
  , "--user"
  , "0"
  , "--entrypoint"
  , "/usr/bin/find"
  , "--mount"
  , "type=bind,source=" ++ root ++ ",target=/r,bind-recursive=disabled"
  , image
  , "/r"
  , "-xdev"
  , "-mindepth"
  , "1"
  , "("
  , "!"
  , "-uid"
  , show operator
  , "-o"
  , "("
  , "!"
  , "-type"
  , "l"
  , "-perm"
  , "/022"
  , ")"
  , ")"
  , "-prune"
  , "-exec"
  , "/usr/bin/rm"
  , "-rf"
  , "--"
  , "{}"
  , "+"
  ]

removeWorkloadEntries :: FilePath -> String -> FilePath -> Integer -> IO (Either String ())
removeWorkloadEntries socket image root operator
  | ',' `elem` root = pure (Left "the test root path cannot be named in a container mount")
  | otherwise = do
      outcome <-
        runWithEnvironment
          [("PATH", "/usr/bin:/bin"), ("HOME", "/nonexistent")]
          600
          "/usr/bin/docker"
          (workloadRemovalArguments socket image root operator)
          ByteString.empty
      pure $ case outcome of
        Right (0, _, _) -> Right ()
        Right (code, _, errors) ->
          Left ("workload entry removal exited " ++ show code ++ ": " ++ take 200 errors)
        Left failure -> Left failure
