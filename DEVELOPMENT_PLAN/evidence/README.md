# Phase Evidence Contract

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Required result schema and record rules; no result is minted by writing this document.

> **Purpose**: Bind phase closure to actual execution, independent observation, critical assertion failures and terminal cleanup.

## Record contents

Every result names phase/task/case/mutation IDs, baseline source-manifest policy and digest, built binary/component image digests, non-secret configuration projection, environment/deployment/operation/resource scope, command/arguments, bounded budgets, timestamps, real dependency endpoints, independent observations, primary outcome, cleanup outcome and retained-state disposition. Record unavailable observations explicitly.

An evidence Markdown record linked from a completed phase declares its owning
phase once as `**Phase**: N` and names the applicable case and mutation IDs.
These fields let the checker reject unavailable or foreign-phase records; they
are structural bindings and do not establish that the reported work occurred.

Mutation results also bind the exact source patch/preconditions, unchanged selected tests, intended and actual assertion, baseline result, outcome category, duration, scratch/fixture cleanup and reviewed equivalence rationale. Invalid builds, generic timeouts, missing reports and unrelated failing tests are not kills.

An inline current Haskell source or test path must resolve inside the
repository, outside private runtime roots. To name a historical Git object,
use one revision-qualified inline span such as
`583443f:src/Prodbox/CheckCode.hs`; the checker verifies that exact object.
Availability alone does not establish that a test ran or that its result
qualifies the current implementation.

Summarize failed results in the owning phase file. Do not overwrite a recorded failure with a later success, reuse a stale result for changed implementation/tests or treat a stored JSON claim as independent observation. The unmodified outer validator requires source/scope bindings and adversarial missing/fabricated/wrong-scope controls. Phase 1 implements the runner; Phase 0 uses existing real tooling without that later dependency.

## Secret handling and local results

Never ingest `test-secrets.dhall`, private generated configuration, `.data`/`.test-data` payloads, credentials or plaintext secret material into public manifests or raw hashes. Source allowlists include only non-secret implementation/schema inputs. Secret-dependent identity uses opaque generation/receipt IDs or an approved keyed commitment from the secret owner.

The durable record of a result is the owning phase file's high-level validation summary, together with the tracked closure records in this directory (operator decision 2026-12-14). A summary states what ran, against which source, binary and non-secret configuration identities, what the independent observers saw, and the primary and cleanup outcomes. Local results under `.test-data` and `.build` are transient working copies: they may be deleted once their run is summarized, pass or fail, and a citation in Markdown never retains them. Another checkout cannot assume they exist. Historical code in Git is retrievable by its recorded revision; untracked binaries and payloads are not, and the summary must not depend on them.

## Closure

The phase and README remain open until all owned acceptance, critical mutation, resource/credential retirement and removal obligations are terminal. Exact absence covers only its declared authority/field; it is not an empty-account claim. Two clean cycles support the declared entry criterion, not permanent reliability. Preserve the actual load/fault schedule and practical scope of any soak claim.

The existing [manual AWS cleanup](../../documents/history/aws_cleanup_2026_11.md) is a hand-action record. It neither qualifies the old lifecycle nor proves future absence. No phase has current completion evidence solely from this Markdown adoption.
