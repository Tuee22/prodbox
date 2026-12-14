# Prodbox Development Plan

**Status**: Authoritative source
**Supersedes**: The pre-refactor fractional-sprint execution queue
**Generated sections**: none
**Applicability**: Current implementation queue for the adopted kind/CLI refactor; runtime implementation remains open.

> **Purpose**: Give a fresh agent one numerical route from the current Haskell implementation to the accepted product.

## Resume Here

Read [AGENTS.md](../AGENTS.md), the [Development Plan Standards](development_plan_standards.md), and the first incomplete phase below. Implement open phases in numerical order. Every phase validates its real predecessors and owns its public activation, cleanup and legacy removals. Do not resume the superseded fractional-sprint queue.

| Phase | Contract | State | Next work / entry condition |
|---:|---|---|---|
| 0 | [Contracts and documentation](phase_00_contracts_and_documentation.md) | Complete | Checker, negative fixtures, M00 and owned removals validated; see [evidence](evidence/phase_00_validation.md). |
| 1 | [CLI contexts, kind and evidence](phase_01_cli_contexts_kind_and_evidence.md) | Active — Next | Reopened 2026-12-14: this phase owns the bounded test storage lifecycle of the resources it introduces (P01-T09 to P01-T12: disk admission before effects, automatic retirement, autonomous reclamation and transient artifacts; A01-09, A01-10, M16, L23, L26, L27), then reruns its cases under it. The 2026-11-25 closure stands for its original scope. |
| 2 | [Vault, MinIO and bootstrap](phase_02_vault_minio_and_bootstrap.md) | Active | Reopened 2026-12-14: bounded runtime builds (P02-T07, A02-07, M17) and a rerun of both Phase 2 suites under the Phase 1 lifecycle (P02-T08). The 2026-11-25 closure stands for its original scope. |
| 3 | [Authority and local lifecycle](phase_03_authority_and_local_lifecycle.md) | Active | Reopened 2026-12-14: Authority-aware retirement and a fresh-root `phase-03` suite (P03-T07, P03-T08; A03-05 extended; M18), then a rerun under the Phase 1 lifecycle. The 2026-11-26 closure stands for its original scope. |
| 4 | [Ephemeral credentials](phase_04_ephemeral_credentials.md) | Active | Reopened 2026-12-14: a recoverable test unlock and held AWS test roots (P04-T08, P04-T09, A04-06, M19); pre-fix held roots that cannot be settled move to L28 for Phase 8. The 2026-12-06 closure stands for its original scope. |
| 5 | [First complete AWS lifecycle](phase_05_first_complete_aws_lifecycle.md) | Active | Reopened 2026-12-14: a rerun of both Phase 5 suites under the Phase 1 lifecycle (P05-T07). The 2026-12-07 closure stands for its original scope. |
| 6 | [Local platform and applications](phase_06_local_platform_and_applications.md) | Active | Registry recreation, Gateway ownership, fixed replicas, and scoped websocket and Redis retirement verified. Open: platform storage in the Phase 1 lifecycle (P06-T07 to P06-T09, A06-08, A06-09, L25), the re-scoped LAN check (P06-T03, A06-05), A06-04's component-delete and pending-cloud protection evidence, and the remaining removals. |
| 7 | [Public edge, email and users](phase_07_public_edge_email_and_users.md) | Planned | Phase 6 complete plus real domain/ACME/SES prerequisites. |
| 8 | [EKS and substrate parity](phase_08_eks_and_substrate_parity.md) | Planned | Phase 7 complete plus EKS budget/quotas; full AWS ownership and deletion. |
| 9 | [HA, federation and recovery](phase_09_ha_federation_and_recovery.md) | Planned | Phase 8 complete; real fault schedules and supported failure-domain evidence. |
| 10 | [Migration and final regression](phase_10_migration_and_final_regression.md) | Planned | Phase 9 complete; old-install migration, final removals and repeat already-proven journeys. |

## Adoption state

The accepted target uses retained local kind with Vault, MinIO, the existing management roles and application services. Ordinary target `delete` removes all deployment-owned AWS resources and updates retained local state; it does not remove its own management cluster. Production/test roots and credentials are isolated. [Product architecture](../documents/engineering/product_architecture.md) owns these decisions.

Phases 0 through 5 delivered their validated public slices. The current binary
exposes scoped credentials, quota inspection and the owned S3 lifecycle. Use its
own help for command availability and each phase's evidence for the scope it has
qualified.

On 2026-12-14 the host storage work was reordered so that each phase owns the
storage lifecycle of the resources it introduces. Phase 1 owns the test-root
lifecycle: admission before effects, automatic retirement, a bounded window for
failed roots, holds for unsettled obligations, and autonomous reclamation.
Phases 2 to 5 reopened for their own extensions and reruns, and Phase 6 keeps
platform storage. Earlier closures stand for their original scope, and each
reopened phase closes again after its rerun. Test results are transient: the
phase files' high-level validation summaries are the record, and storage never
stops an agent.
[Host disk budget](../documents/engineering/storage.md#host-disk-budget-and-retention).

## Implementation inputs

- [Objective dispositions](objective_dispositions.md): each retained, replaced or retired product objective and its numerical owner.
- [Command dispositions](command_dispositions.md): every current command and meaningful option mapped to its replacement/internal/removal outcome.
- [Acceptance cases](acceptance_cases.md): real public-command scenarios, observers, negative controls and cleanup.
- [Mutation cases](mutation_cases.md): named critical source defects and expected unchanged assertion failures.
- [Legacy removal ledger](legacy_tracking_for_deletion.md): every obsolete route, helper, document or artifact with a remover and proof.
- [System components](system-components.md) and [substrates](substrates.md): target catalog and local/AWS projection.
- [Evidence rules](evidence/README.md): non-secret identities, validation summaries and report binding.

These Markdown manifests are canonical. Do not create separately maintained YAML inventories or a second execution queue.

## Closing a phase

Follow the owning phase's acceptance and critical mutation set against real completed prerequisites. Independently verify introduced resources and their cleanup. Resolve every owned removal row, align documentation/generated references, and record the actual source/build/config/evidence identities before updating state here and in that phase.

If a required external prerequisite is unavailable, record it as such and preserve work. If validation needs later unfinished code, fix the phase boundary rather than substitute a fake or defer the proof. The final phase repeats earlier public journeys; it is not permission to leave them private or unproven until the end.

## Historical material

[History navigation](../documents/history/README.md) identifies the pre-refactor source identity and preserved inputs. Historical phases and completed claims retain their original scope. They are regression material, not the active queue or automatic closure evidence for the replacement.
