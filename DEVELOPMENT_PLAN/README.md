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
| 1 | [CLI contexts, kind and evidence](phase_01_cli_contexts_kind_and_evidence.md) | Complete | All eight acceptance cases, 27 targeted mutation kills, three calibrations and the current canonical gate passed. Earlier exact test leftovers were retired and independently verified. |
| 2 | [Vault, MinIO and bootstrap](phase_02_vault_minio_and_bootstrap.md) | Complete | Two clean local cycles, Broker and service interruption, M03, affected M01 cases, exact cleanup and the canonical gate passed. [Evidence](evidence/phase_02_closure_2026_11_25.md) |
| 3 | [Authority and local lifecycle](phase_03_authority_and_local_lifecycle.md) | Complete | All six acceptance cases, M04a to M04d and M05, exact cleanup and the canonical gate passed; L08, L09 and the five inherited removals this phase can close are removed, and nine inherited rows moved to the phases that deliver their replacements. [Evidence](evidence/phase_03_closure_2026_11_26.md) |
| 4 | [Ephemeral credentials](phase_04_ephemeral_credentials.md) | Complete | All five real acceptance cases, four M06 variants, the affected Authority-fence mutation, exact cleanup and the canonical gate passed. [Evidence](evidence/phase_04_closure_2026_12_06.md). |
| 5 | [First complete AWS lifecycle](phase_05_first_complete_aws_lifecycle.md) | Complete | Both fresh AWS cycles, exact cleanup, all required mutations, owned removals and the canonical gate passed. [Evidence](evidence/phase_05_validation_2026_12_07.md). |
| 6 | [Local platform and applications](phase_06_local_platform_and_applications.md) | Active — Next | Registry recreation, Gateway ownership, fixed replicas, and scoped websocket and Redis retirement verified. The cold replay hit BookKeeper's storage threshold. Its original operation later settled with the full catalog and authenticated API, websocket and VS Code journeys, followed by exact cleanup. A fresh retained-data replay needs additional disk headroom. Separate LAN-client, combined worker and pending-cloud protection evidence and the remaining removals are open. |
| 7 | [Public edge, email and users](phase_07_public_edge_email_and_users.md) | Planned | Phase 6 complete plus real domain/ACME/SES prerequisites. |
| 8 | [EKS and substrate parity](phase_08_eks_and_substrate_parity.md) | Planned | Phase 7 complete plus EKS budget/quotas; full AWS ownership and deletion. |
| 9 | [HA, federation and recovery](phase_09_ha_federation_and_recovery.md) | Planned | Phase 8 complete; real fault schedules and supported failure-domain evidence. |
| 10 | [Migration and final regression](phase_10_migration_and_final_regression.md) | Planned | Phase 9 complete; old-install migration, final removals and repeat already-proven journeys. |

## Adoption state

The accepted target uses retained local kind with Vault, MinIO, the existing management roles and application services. Ordinary target `delete` removes all deployment-owned AWS resources and updates retained local state; it does not remove its own management cluster. Production/test roots and credentials are isolated. [Product architecture](../documents/engineering/product_architecture.md) owns these decisions.

Phases 0 through 5 delivered their validated public slices. The current binary
exposes scoped credentials, quota inspection and the owned S3 lifecycle.
Use its own help for command availability and each phase's evidence for the
scope it has qualified.

Phase 0 closed only after the checker migration, adverse fixtures, isolated
mutation campaign, owned removals, and post-removal canonical gate. Phase 1
closed after clean kind runs, its mutation campaign and exact cleanup.
Phase 2 closed after two clean bootstrap and recovery cycles, its mutation
campaign and exact cleanup. Phase 3 closed after its six real acceptance cases,
its mutation campaign, exact cleanup and the canonical gate. Phase 4 closed
after the live AWS and Vault credential lifecycle, exact cleanup, isolated
mutations and the canonical gate. Phase 5 closed after the two independently
verified S3 recovery and deletion cycles, targeted mutations and the canonical
gate. Phase 6 is next.
Historical snapshot availability limits remain recorded in the Phase 0 evidence.

## Implementation inputs

- [Objective dispositions](objective_dispositions.md): each retained, replaced or retired product objective and its numerical owner.
- [Command dispositions](command_dispositions.md): every current command and meaningful option mapped to its replacement/internal/removal outcome.
- [Acceptance cases](acceptance_cases.md): real public-command scenarios, observers, negative controls and cleanup.
- [Mutation cases](mutation_cases.md): named critical source defects and expected unchanged assertion failures.
- [Legacy removal ledger](legacy_tracking_for_deletion.md): every obsolete route, helper, document or artifact with a remover and proof.
- [System components](system-components.md) and [substrates](substrates.md): target catalog and local/AWS projection.
- [Evidence rules](evidence/README.md): non-secret identities, availability and report binding.

These Markdown manifests are canonical. Do not create separately maintained YAML inventories or a second execution queue.

## Closing a phase

Follow the owning phase's acceptance and critical mutation set against real completed prerequisites. Independently verify introduced resources and their cleanup. Resolve every owned removal row, align documentation/generated references, and record the actual source/build/config/evidence identities before updating state here and in that phase.

If a required external prerequisite is unavailable, record it as such and preserve work. If validation needs later unfinished code, fix the phase boundary rather than substitute a fake or defer the proof. The final phase repeats earlier public journeys; it is not permission to leave them private or unproven until the end.

## Historical material

[History navigation](../documents/history/README.md) identifies the pre-refactor source identity and preserved inputs. Historical phases and completed claims retain their original scope. They are regression material, not the active queue or automatic closure evidence for the replacement.
