-- | Ledger row B029: the pre-Authority persistence helpers were deleted, and
-- this rule keeps them from coming back.
--
-- Each registered name is a whole-identifier token that may not appear in any
-- Haskell file under @src/@ or @test/@. The registry file itself is the only
-- place a retired name is spelled, so it is excluded from the scan by path.
module Prodbox.CheckRetiredSymbols
  ( retiredSymbolRegistry
  , retiredSymbolRegistryPath
  , retiredSymbolViolations
  ) where

import Data.Char (isAlphaNum)
import Data.List (isPrefixOf, isSuffixOf, sort)

-- | The file that spells the registered names.
retiredSymbolRegistryPath :: FilePath
retiredSymbolRegistryPath = "src/Prodbox/CheckRetiredSymbols.hs"

-- | @(token, why it was retired)@.
retiredSymbolRegistry :: [(String, String)]
retiredSymbolRegistry =
  [
    ( "withFencedDecryptedStackEnvironment"
    , "the adapter-driven fenced checkpoint transaction had no production caller; production uses the authenticated Authority variants"
    )
  ,
    ( "withDecryptedStackWith"
    , "the hook-driven checkpoint transaction had no production caller; production uses the authenticated Authority variants"
    )
  ,
    ( "observeStackCheckpointWith"
    , "the hook-driven observe path had no production caller; production uses observeStackCheckpointAuthenticated"
    )
  ,
    ( "EncryptedBackendHooks"
    , "the test hook seam for the deleted hook-driven transactions"
    )
  ,
    ( "LeaseRuntime"
    , "the host-driven lease runtime had no production caller"
    )
  ,
    ( "LeaseInterpreter"
    , "the host-driven lease interpreter had no production caller"
    )
  ]

-- | Violations over @(path, contents)@ for the Haskell files under @src/@ and
-- @test/@, against a registry. Pure so the adverse cases need no tree and no
-- real retired name.
retiredSymbolViolations :: [(String, String)] -> [(FilePath, String)] -> [String]
retiredSymbolViolations registry corpus =
  sort
    [ path
        ++ " mentions the retired name `"
        ++ token
        ++ "` ("
        ++ why
        ++ "). Do not reintroduce it; remove the reference."
    | (path, contents) <- corpus
    , ".hs" `isSuffixOf` path
    , "src/" `isPrefixOf` path || "test/" `isPrefixOf` path
    , path /= retiredSymbolRegistryPath
    , (token, why) <- registry
    , tokenOccursIn token contents
    ]

-- | Whether @token@ occurs in @contents@ as a whole identifier, so a longer name
-- that merely contains it does not count.
tokenOccursIn :: String -> String -> Bool
tokenOccursIn token = go ' '
 where
  go _ [] = False
  go previous remaining@(character : rest)
    | token `isPrefixOf` remaining
    , not (identifierCharacter previous)
    , not (identifierCharacter (nextAfter (length token) remaining)) =
        True
    | otherwise = go character rest
  nextAfter count remaining = case drop count remaining of
    (c : _) -> c
    [] -> ' '
  identifierCharacter c = isAlphaNum c || c == '_' || c == '\''
