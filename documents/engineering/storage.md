# Storage and State Ownership

**Status**: Authoritative source
**Supersedes**: Pre-refactor storage lifecycle doctrine
**Generated sections**: none
**Applicability**: Adopted target contract; existing roots are not moved by this documentation change, and the host disk budget is target behavior until its owning phases implement it

> **Purpose**: Define production/test isolation, persistent mounts, resource state, retention, host disk budgets, and destruction.

## Roots and identity

Production state lives at `.data/<installation-id>/`; each test deployment lives at `.test-data/<run-id>/`. Resolve both from the explicit context/project anchor rather than process working directory. Every root binds environment, deployment/run ID, schema and storage generation before consumers mount it.

| Logical subdirectory | Owner/content |
|---|---|
| `identity/` | Non-secret bootstrap identity and mount generation |
| `control/` | Authority journal, management volumes and local backups |
| `vault/` | Vault secret/KMS/PKI storage |
| `minio/` | MinIO retained objects, checkpoints and scoped test unlock object |
| `applications/` | Local application persistent volumes |
| `artifacts/` | Pinned recovery images/manifests imported for this root |
| `reports/` | Secret-free operation/evidence working copies; the phase summary is the durable record |
| Test `config/` | Run-generated config; never the operator's production sibling |

This is a target logical layout. Importing old roots requires a recorded migration; decoding configuration never moves/deletes data. Reject root overlap, symlink escapes, foreign ownership and mismatched mount generations before effects. A lost existing identity is not a new empty deployment.

## kind persistence

Mount exact absolute host roots into disposable kind nodes. Static PV coordinates bind environment, namespace/service, volume identity and generation; PVC reattachment preserves those coordinates. Retain data outside node container writable layers. Validate host path plus Pod-observed content after actual node destruction/recreation, not only a Pod restart.

MinIO, Vault and Authority backup locations cannot alias an unrelated environment. Test retirement and reclamation act only on exact `.test-data/run-<id>` roots they can identify and settle, including nested production-policy fixtures owned by that run. They never touch the operator's `.data`.

## Application volumes and AWS

Use static `Retain` PVs for persistent services: host-backed volumes locally and pre-created, AZ-pinned EBS on EKS. Volume capacity, replicas, scheduling constraints, PVC binding and namespace quota derive from one typed resource plan. Data policy is declared before provider observation.

`Retain` is Kubernetes behavior, not an exemption from an explicit deployment delete. Ordinary AWS delete includes production-owned EBS, snapshots/buckets declared in its scope, and all test-owned storage. Its plan clearly states this data loss and requires the normal destructive confirmation. Parent resources owned outside the deployment are preserved; deployment-owned object versions inside them are not silently retained.

## Journal, checkpoints and backups

Keep non-secret admission/operation metadata usable while Vault is sealed. Protect sensitive checkpoint payloads and operational secrets with Vault. A checkpoint is resume material, not proof that its provider resources exist or are absent.

Local backups and restart recovery work before AWS exists. Name each supported failure model; a copy on the same disk does not prove disk-loss recovery. Optional remote backups have exact resource/credential ownership and complete delete/read-back behavior when introduced. Commit final/recovery information locally before removing the remote store.

Never hash plaintext secrets into public evidence. Record source/config projections without secret bytes and use opaque generation identifiers for secret-dependent observations. Test artifacts are transient once their run is summarized; deleting a scratch directory is still not lifecycle completion evidence.

## Retention and destruction

| Operation | State consequence |
|---|---|
| Ordinary cloud `delete` | Remove owned AWS, retire obsolete cloud checkpoints/credentials, record target absent; retain kind, local applications/data, trust and bounded reports |
| Component desired-state delete | Change the selected specification, reconcile exact component absence; apply its explicit local-data policy |
| `control delete` | Require clean/NeverAdmitted cloud obligations, remove kind, retain host roots and completion identity; test roots then retire under [Host disk budget and retention](#host-disk-budget-and-retention) |
| Test cleanup | Complete exact cloud deletion, retire test control resources and scoped unlock material, then remove the run's root, including data its workloads wrote: automatically after a passing run, after its bounded window for a settled failed run, and only after prodbox settles a held root |
| `admin control purge-data` | Operator-only exact-root destruction after cloud retirement, no mounted consumers and typed confirmation |

A failed or unobservable cleanup preserves its journal and required credentials. Only exact read-back can retire the corresponding obligation. [Lifecycle](lifecycle.md#deletion-order-and-completion)

## Host disk budget and retention

This section bounds prodbox's own use of the development host's disk: test roots, build
output and result artifacts under `.build`, prodbox's container images, and admission of
live runs. It is target behavior until the owning phases implement it. The operator's
`<project>/.data/` is outside it.

Test results are transient. The owning phase file's high-level validation summary is the
durable record of what was validated; local roots, reports, receipts, logs, payloads and
campaign directories may be deleted once their run is summarized, pass or fail. A citation
in Markdown never retains bytes. What the host must keep is decided only by safety: live
work, unsettled obligations, the operator's data and inputs the product reads.

| Class | Location | Reclaimed by | Bound |
|---|---|---|---|
| Operator production data | `<project>/.data/<installation-id>/` | `admin control purge-data` only | — |
| Live test root | `.test-data/run-<id>/` of an admitted, running or recovering run | Never while live | Its admitted reservation |
| Passing test root | `.test-data/run-<id>/` | Retirement at the end of its own `test run` | Nothing at rest |
| Failed test root | `.test-data/run-<id>/`, settled | Reclaimer, oldest first | Newest root per suite and failure class, 3 days, 10 GB over these roots |
| Held test root | `.test-data/run-<id>/` with unsettled or unknown obligations | Only after prodbox settles it | Counted in the budget, never reclaimed |
| Build output and pinned stores | `.build/build`, `.build/prodbox`, binary-sibling Dhall files, style tools, `.build/platform-images-v1`, `.build/bootstrap-images-v1`, `.build/platform-charts-v1` | Never; a store evicts only entries no current pin or catalog names | The pinned set |
| Result artifacts and scratch | `.build/scratch/`, mutation campaign directories, `.build/scenario-evidence/` | Reclaimer by age and cap | 7 days and 5 GB; campaign dependency caches retire when the campaign is quiescent; scenario evidence 30 days |
| Container images | Docker data root | Reclaimer, prodbox objects only | Current and newest runtime build, plus builds under 6 hours old |

A test root is held, with its credentials, journal, custody, kind network and node volume,
while any of these is true:
- its Authority admission mirror reads admitted-settled, admitted-pending or
  recovery-required; only a confirmed AWS retirement is Clean, and never-admitted requires
  the journal genesis, no operation and no `credentials/` entry;
- it has a pending kind or restore operation, a restore intent or a staged restore;
- it is live: a process names it, a container mounts it, a mount lies at or below it, a
  lease or reservation is held, or anything in it changed in the last 30 minutes;
- an input its settlement needs exists only once outside it.
A root that carries records the reclaimer cannot classify is held. Held roots are settled
only through prodbox and its supported recovery; a root that cannot be settled keeps one
recorded disposition until its recorded remover settles it.

A live run reserves its demand before it creates anything, on every filesystem it writes:
run root, container data root (resolved from the daemon), `.build`, and staging space. The
demand is the latest qualifying measured peak on that filesystem plus a physical cleanup
reserve plus the write thresholds of components on that filesystem; a percentage threshold
applies to the whole filesystem. Reservations of other admitted runs count. A shortfall
first runs reclamation and re-admits; only then does admission refuse, before any effect,
naming observed, required and reserved bytes and the remedy. Stage fences repeat the check
before components with write thresholds, and a late refusal keeps the admitted operation
for replay. Demands change only from recorded measurements, and reservations and component
thresholds are never lowered by hand.

At the end of `test run` a passing run registers and retires its roots, second scopes
included: control removal is read back, then the tree is removed. Entries written by
workloads under other UIDs are removed through one disposable container that runs a
digest-pinned local image with a single bind mount of the exact root and rechecks the
root's identity before acting. Retirement binds run ID, generation, root device and inode;
it refuses a replaced, symlinked, mounted or foreign root and resumes an interrupted
removal from its receipts. A never-started or preparation-failed root retires itself. A
failed run's settled root enters the failed-root window and its outcome is summarized in
the phase file.

Reclamation runs in one order, through `test reclaim` (target) and automatically before an
admission refuses, after every run and campaign, and when free space falls below the
largest suite's demand plus 10 GB:
1. prodbox's own container objects: dangling images, runtime builds beyond the bound, and
   the kind node volumes and networks of settled or retired roots;
2. result artifacts and scratch past their age or cap, and dependency caches of quiescent
   campaigns whatever their verdict;
3. settled roots, oldest first: never-started, failed roots past their window or over the
   cap, then the newest failed root;
4. store entries that no current pin or catalog names.
Reclamation never touches a held or live root, the operator's data, another project's
container objects, build output, pinned stores outside their eviction rule, toolchains or
other tools' files. It removes container objects only by exact ID or name: never a
builder, system, network or volume prune and never an unscoped container prune.
Digest-only images that a run needs keep a local keep-tag so that a dangling-image prune
cannot remove them; the pinned kind node image is never kept by tag, because a clean-start
case requires its absence. If reclamation cannot reach the demand, admission refuses and
work that needs no live run continues; storage never stops a session.

The caps, held roots, build output, one admitted run and every write threshold must fit
the filesystem with margin. The owning phase records the measured budget; a new resource
family declares its class, bound and reclaimer before its first live run.

When admission or a component reports a storage shortfall, follow
[AGENTS.md → When host resources run out](../../AGENTS.md#when-host-resources-run-out).

## Implemented through Phase 1

A new test identity's retained root holds the generation record, imported artifacts, one operation's write-ahead records and a `history/` directory; a completed operation's records are moved (never deleted) into `history/<operation>/` before the next reconcile. Host-backed data (a marker written by a real Pod directly on the host root, and through a static PersistentVolume bound by name to a claim) survives node removal and recreation on the same root and generation, observed by direct reads. A root nested inside another scope's retained root, a symlinked or foreign root and a different generation are refused before any write. Evidence: [Phase 1 validation](../../DEVELOPMENT_PLAN/evidence/phase_01_validation.md).

## Implemented through Phase 2

Vault and MinIO data live in `vault-data` and `minio-data` under the retained root and survive kind recreation unchanged. `control backup` binds copies of both trees to the selected root generation, directory entries, and file contents with a private keyed commitment. `control restore BACKUP --yes` verifies that commitment and retains the previous directories at `replaced-<name>-*`. The test unlock object is the only unlock material in MinIO and holds the unseal key and a limited client token. The initial root token is never stored there.

## Authority-bound storage maintenance

Once the Authority journal is bound, a backup includes its journal and independent custody directories under the same journal lease. Management storage restore requires the current Authority journal, Vault data, durable MinIO buckets for the Broker and Authority, and MinIO configuration to match that copy. The verification keeps a historical backup from rewinding newer operation or credential state. The copied management directories are verified and synchronized before a durable restore intent binds them to the original root, backup commitment, and directory identities. If a process stops during the swap, repeat `control restore BACKUP --yes` in the original scope. Each move resumes from observed directory identities. Service reconciliation and control removal require settlement of the active restore before proceeding.

The Phase 3 scenario registers its disposable root after publishing successful reports and confirming exact control removal. `test cleanup RUN_ID` repeats the supported control read-back before retiring that registered root. The command records the run, root generation, kind operation and evidence location outside the root. If interrupted after quarantining the root, repeat `test cleanup RUN_ID` from the original repository. The custody records identify the original root after its configuration and disposable data have been retired. [Host disk budget and retention](#host-disk-budget-and-retention) makes registration and retirement automatic for every scenario once implemented.

`operations list` reports the active restore ID. `operations resume ID` continues that restore with its original verified backup. After settlement, `operations show ID` and `operations resume ID` report the retained result for the same operation.
