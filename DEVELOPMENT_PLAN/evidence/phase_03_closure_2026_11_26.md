# Phase 3 Validation Evidence, 2026-11-26

**Status**: Reference only
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Phase 3 evidence for the retained Authority, sealed-Vault reads, operation recovery, registered cleanup, advanced Vault operations and critical mutations.
**Phase**: 3

> **Purpose**: Identify the real runs, their independent observations, the hand actions and the retained records needed to verify Phase 3.

All logs are under `.build/` and are available in this checkout only; another checkout cannot assume they exist. Each result below names its log and SHA-256. The phase file holds the dated narrative and every failed attempt; none was overwritten by a later success.

## Source and build identities

The canonical gate on the final tree is `.build/phase3-gate11-20261126.log` (SHA-256 `9831b25e70bf49feef93d9fee3dbeb2dc6bfe741982b5da35f273358210ec6cd`, exit 0). The final operator executable SHA-256 is `7f1ec7343c9027e1bac0eb8c3968fb94fb9f505fbaa000e7bb3f19d8de067ea7`. Earlier results name the executable they ran: `178b03e580312e56616a034cffc914b958bf67ba9f1c2a2ba7ee660dd55e4ae7` (live scenario, registered cleanup), `9342202fdaa040d2eb284f18d555c4c2e4fa1fc3603358acffe7acfb4d23a549` (advanced Vault proofs) and `e73093df655b9c9e019b639ec8dc5c0f3fb35f21f24b66a4d98d30db86e94fd5` (live scenario after the object-store change). The scenario runner is `src/Prodbox/Test/Phase03Runner.hs`.

## Real public-binary runs

| Case | Result | Log (SHA-256) |
|---|---|---|
| A03-01, A03-02 | Never-admitted no-op twice, sealed-Vault read, adverse identities, restart, exact cleanup. Four cases, every claimed and independent observation satisfied, `CleanupConfirmed`, exit 0 on the final executables. | `.build/phase3-live10-20261126.log` (`f410f9696e752c4439805bb18b9e8d0711193f7f761c89318df0532cf04eca1e`) |
| A03-03, A03-04, A03-05 | Native journal initialization interrupted by a host watcher at the arm-to-publish window: armed ID read as `admitted-pending`, delete and control delete refused, foreign ID refused, concurrent duplicate resume completed under the original ID. Corrupt live mirror and replaced journal directory required recovery and restored exactly. Case 3 has 16 claimed and 16 independent observations. | `.build/phase3-live9-20261126.log` (`7d951658e237e0cb539b8b0b89af13d17e9669b985a7591ad5fe176abec2950e`); earlier clean cycle `.build/phase3-live8-20261126.log` (`c51171c76379959533c5040287d1046e1cebf15e9c4981abc6a1eb5e13d2f537`) |
| A03-05 registered cleanup | `test cleanup RUN_ID` with a foreign-ID refusal and an unchanged sibling snapshot; first attempt killed with SIGKILL after the root moved to quarantine; default-form retry and a replay completed; receipts retained. | `.build/phase3-a0305-cleanup4-20261126.log` (`384c9329b78a5d716aa0f79e26f4a59dbd34a1e33ee7d798543f02a71438d790`); earlier run `.build/phase3-a0305-cleanup3-20261126.log` (`171028a3f299f86fe4d2b76fd472e262c983226f7793f458f1e56a5170204c0d`) |
| A03-06 ambiguous-init reset | Genuine ambiguity recorded by the Broker's own call path, unseal refused, foreign and unconfirmed resets refused with storage unchanged, reset after the independent Broker worker lease expired, fresh init, unseal and baseline on the new generation, stale confirmation refused, PKI ready. Two clean cycles. | `.build/phase3-amb12-20261126.log` (`facf6f819706243c8951f4986ac3026f4f40ee3bd8717d1260dd9346eeda90f3`), `.build/phase3-amb13-20261126.log` (`f5dee3c3299d356bdc27e5169eb59bedcf951c7900c9be2ace5dfd8516e6fb34`) |
| A03-06 PKI | Status `ready`; two real test certificates read back from Vault and verified against its CA; tampered digest and foreign serial controls failed as required. | `.build/phase3-pki2-20261126.log` (`19f8e025c854da68e46a3620e16197f1a1dec096f483ccd5ad87975b2d7acafa`) |
| A03-06 rotation | Transit rotation with an independent version read, unlock-bundle rotation with replay, obsolete password refused, replacement unsealing the original generation, healthy reset refused. | `.build/phase3-rot2-20261126.log` (`e0c2b6eb531cecdd04b5c873580b105a03a98ded118036036d978fbd4ae9284f`) |

Independent observers: Docker daemon reads (no containers, networks or volumes after each run), `kubectl` and the API server pod proxy against Vault, direct host reads of the journal and custody files, and a Vault read forwarded to the Pod for the PKI proof. The ambiguity runs inject the lost initialization out of band while the public `broker-init` is between `prepared-written` and `init-call-pending`; that is a recorded fault injection, and the recovery under test is entirely the public command.

## Critical mutations

The phase's critical mutations are M04 (four reviewed variants, M04a to M04d) and M05. All outcomes are `MutationKilled` on the single intended unchanged assertion, with isolation and cleanup true and independent Docker reads showing no leftover resources.

| Mutation | Assertion | Log (SHA-256) |
|---|---|---|
| M04a, M04b, M05 | `lifecycle.unknown_requires_recovery`, `lifecycle.missing_history_is_not_fresh`, `lifecycle.pending_intent_blocks_noop`, on the final source | `.build/phase3-mutfinal-20261126.log` (`741fb1b0449ff2da774709ce04d2590a3125dba6574724deca74dcc2966a71de`) |
| M04c, M04d | `lifecycle.uninitialized_mirror_is_not_fresh`, `lifecycle.modified_mirror_requires_recovery`, on the mounted-journal source | `.build/phase3-mut-20261126.log` (`5ade2b17304b18f51469cb632f9b5c824cc41584ef7884a5012593db22b41e5c`) |

The reviewed-mutation binding alignment test passes in the gate, so the earlier-phase bindings still name unchanged sources.

## Hand actions (not qualifying evidence)

Disk exhaustion by the live runs killed one proof mid-`control services`; its leftover node, network and volume were removed by exact recorded ID after binding them to the scope generation and operation, and the scope root and logs were kept. Sixty imported `artifacts/node.tar` copies of the pinned size were removed from scopes with no runtime resources. A `test cleanup` call that I aimed at the selected scope's own ID retired that disposable, already-settled run through the supported path. Details and verification are in the phase file.

## Owned removals

L08, L09, B029, B042, B051, B066 and B074 are `Removed` in `DEVELOPMENT_PLAN/legacy_tracking_for_deletion.md`. Nine inherited rows (B018, B022, B049, B050, B057, B058, B059, B060, B077) moved to the phases that deliver their replacements under the boundary-correction note in the phase file; each remains owned and pending there.
