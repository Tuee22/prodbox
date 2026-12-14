# Historical Documentation and Evidence

**Status**: Reference only
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Historical navigation; never authoritative runtime instructions or current phase closure.

> **Purpose**: Preserve traceability without carrying old implementation diaries into active architecture and execution documents.

## Source baseline

Before adoption, the tracked documentation and source baseline was Git revision
`583443fbe233df3327b5be12a236b001622a1e66` (short form `583443f`). Inspect
original text with `git show 583443f:PATH`. This is a read-only history lookup,
not an instruction to restore old code or execute its commands. Original phase
filenames, decimal statuses, closed claims and completed-removal history remain
attributable to that revision.

References to a section from that baseline identify the document, revision and
section explicitly, for example `config_doctrine.md at 583443f, section 6`.
The checker resolves the preserved document and section at that revision;
missing Git history is an unavailable reference, not a successful check.

- [Original refactor proposal](refactor_proposal_2026_11.md): the reviewed design before Markdown adoption. Its old queue, proposed YAML filenames and migration wording are historical, not the active plan.
- [Every pending legacy obligation](legacy_pending_baseline.md): preserves all 81 original pending item/owner/note cells, mapped to B001–B081 in the [active ledger](../../DEVELOPMENT_PLAN/legacy_tracking_for_deletion.md). Quoted historical links/locations are source evidence, not current navigation.
- [Manual AWS cleanup](aws_cleanup_2026_11.md): explicitly authorized hand actions and their scope, not lifecycle qualification or a permanent assertion that AWS remains clean.

The current queue is [Resume Here](../../DEVELOPMENT_PLAN/README.md#resume-here). No old Done or live-proof record automatically closes a new phase. Current engineering docs own the accepted target. Deprecated old-path files are short forwarding material for unmigrated code references; they must not reintroduce old doctrine.

## Non-versioned evidence

Local operational artifacts under `.build` and `.test-data` are transient (operator decision 2026-12-14): the phase files' high-level validation summaries and this history are the record, and no reproduction input is retained. Never ingest or hash plaintext secret fixture/data roots. A missing local artifact is neither proof of cleanup nor proof of migration. Current evidence follows [Storage → Host disk budget and retention](../engineering/storage.md#host-disk-budget-and-retention). The `.build/sprint-*` inputs cited by L20 and B001–B012 are absent from the development checkout.

Historical snapshots may quote links, source paths and executable examples that were valid only at their original revision. Keep such quotations separate from active link/command validation; all active documents still require resolving links and honest current/target applicability.
