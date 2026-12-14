# Repository Guidelines for Agents

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Current agent rules for implementing the adopted refactor and operating the existing binary safely.

> **Purpose**: Give agents one execution entrypoint, operating boundary and evidence standard.

## Start here

Read [DEVELOPMENT_PLAN/README.md → Resume Here](DEVELOPMENT_PLAN/README.md#resume-here). Implement the first incomplete phase in numerical order, following its tasks, acceptance cases, critical mutations and owned legacy removals. The [plan standards](DEVELOPMENT_PLAN/development_plan_standards.md) govern completion; [engineering/README.md](documents/engineering/README.md) indexes accepted contracts.

Do not resume the superseded fractional-sprint queue or import historical Done labels into the new phases. Reuse correct existing code and tests after validating their new owned scope. A future-phase dependency means the phase boundary needs correction, not a fake implementation or hidden alternate queue.

A request restricted to Markdown authorizes Markdown edits only. It does not authorize changing Haskell, schemas, generated non-Markdown artifacts, runtime configuration or infrastructure. The documentation adoption leaves Phase 0 open for code-side checker/generated-artifact migration and its actual negative/mutation proof. A subsequent request to implement open phases includes that code work in order.

## Blockers: resolve from the documents before stopping

Ambiguity is not a blocker until the documents have been searched. Before stopping or asking the user anything:

1. Search `documents/engineering/`, the active phase file, [acceptance_cases.md](DEVELOPMENT_PLAN/acceptance_cases.md), [mutation_cases.md](DEVELOPMENT_PLAN/mutation_cases.md) and [legacy_tracking_for_deletion.md](DEVELOPMENT_PLAN/legacy_tracking_for_deletion.md) for the concept's exact terms, and use the question index in [CLAUDE.md](CLAUDE.md). Then look for a precedent in existing code.
2. If they answer it, proceed, and record the decision with its citation (file and line) as a dated note in the phase file. Stopping to ask a question the documents answer is a defect.
3. If they are silent, choose the option nearest the stated doctrine (fail closed; never infer absence; one writer; the same Authority; a cached projection is never authority; the smaller reversible change), record it as a decision note, and continue.
4. If two passages contradict, quote both, take the stricter, record it, and continue unless the stricter reading makes the task impossible.

Only these are the user's to decide: the operator decisions named in the plan (D1–D7 and any added later); credentials, accounts, domains or other external inputs that are not in the repository; outward-facing or irreversible actions not already authorized in this file; changes to the user's own files (for example `test-secrets.dhall` permissions); and a conflict the documents cannot resolve. A question must name the passage that leaves it open. Host disk capacity is not among them: [When host resources run out](#when-host-resources-run-out) settles storage without the user (operator decision 2026-12-14).

Scale and storage are not blockers. A large remaining scope means taking the next smallest slice and reporting at slice boundaries, not stopping. A storage shortfall means reclaiming and, if still short, continuing the current phase's work that needs no live run. An unfinished goal or a stop-hook reminder is not a reason to ask a question; it is a reason to continue. While a recorded storage shortfall holds live work back, answer a stop-hook reminder with one line naming it and the work in progress.

## Target versus current behavior

The accepted target retains local kind for Lifecycle Authority, Vault, MinIO and management roles. The canonical application service set remains available locally and on optional EKS. Target ordinary `prodbox delete --yes` removes all deployment-owned AWS resources, including SES/EBS/backing stores/generated IAM, and records absence on the retained control plane. Local control removal and local data purge are separate operations.

These are adopted contracts, not a claim that the current executable has changed. The source/current binary still contains RKE2-era commands and legacy cleanup paths. Before a live operation, inspect the installed binary's actual help and supported handler. Do not run proposed target commands as if they were implemented, rewrite current help by hand, or delete an original-install recovery path before its owning migration/removal condition passes.

If the unchanged checker rejects the new documentation grammar or paths, that is explicit Phase 0 work. Do not restore contradictory old doctrine, invent old phase status, disable checks, or make forbidden code edits merely to get green output.

## Current worktree structure

```text
app/prodbox/Main.hs      Haskell executable entrypoint
src/Prodbox/             Haskell CLI, runtime, lifecycle and interpreters
test/                    Haskell tests and acceptance support
prodbox.cabal            Cabal package
cabal.project            Cabal project configuration
docker/                  Canonical container builds
documents/               Accepted architecture and operator documentation
DEVELOPMENT_PLAN/        One numerical queue, contracts, evidence and removal ownership
```

The supported implementation is Haskell-only. Do not describe removed Python runtime directories as current or target architecture.

## Current worktree commands

Build the existing operator binary through the current toolchain:

```bash
cabal build --builddir=.build exe:prodbox
mkdir -p .build
cp "$(cabal list-bin --builddir=.build exe:prodbox)" .build/prodbox
chmod +x .build/prodbox
```

The canonical quality entrypoint remains `./.build/prodbox dev check`. Until command migration lands, the existing binary exposes `test unit`, `test integration cli`, `test integration env`, and `test all`; the target single `test run NAME` path is delivered by the owning phases. Inspect actual help before invoking other live commands.

Run checks appropriate to the authorized change. Do not claim the full gate passed when only document structure was checked. A phase cannot close while its required real evidence, mutation cases, cleanup or removal obligations remain open.

## Live Infrastructure Deployment Is Authorized

When the user's implementation or validation request requires a real local cluster, Vault, AWS target or public TLS proof, establishing it through the documented **implemented prodbox entrypoint** is authorized. Expected AWS spend, EKS/EBS/NAT/load-balancer lifetime and DNS/SES provisioning do not require an extra permission request beyond the task. Drive an in-hand lifecycle operation through completion or an honestly observed recovery disposition.

Authorization is not an instruction to rerun until green. Follow the live-campaign limits in the [plan standards](DEVELOPMENT_PLAN/development_plan_standards.md#evidence-and-live-campaigns): batch fixes, bank reproducible failures, and at the stated attempt/boundary limits pause AWS spending and review the failure class yourself, recording the review in the phase file; it is not a question for the user.

Normal AWS mutation remains prodbox-surface-owned. Do not use ad-hoc `aws`, `pulumi up/destroy`, `eksctl`, Terraform or other provider mutations to work around a missing/failed implementation. Add the required resource adapter and recovery behavior in its owning phase. Read-only provider diagnostics are permitted and must report their actual scope.

### Autonomous test cleanup

An implementation or validation request for any phase authorizes agents to finish cleanup of disposable test resources and fixture inputs of every phase, including leftovers of earlier failed runs. Use the implemented prodbox cleanup and recovery path first. When that path is unavailable or refuses an old operation, agents have standing authorization to retire exact local test leftovers without a separate confirmation if they can establish ownership and settlement from retained records and current observations.

Operator decision 2026-12-14: test results are transient. The owning phase file's high-level validation summary is the durable record; roots, reports, receipts, logs, manifests, payloads and campaign directories under `.test-data` and `.build` need not be kept. Before reclaiming a run's artifacts, make sure the phase file summarizes its outcome in one or two sentences. A citation in Markdown, an expired retention record or the former 2026-12-08 protected list protects nothing. Free space whenever work needs it, without asking. This decision overrides any rule that keeps data only as evidence; it never overrides the holds and the never-reclaim list below, and it is not resolved toward keeping bytes by taking a stricter reading.

A test root is held, with its credentials, journal, custody, kind network and node volume, while any of these is true. Never reclaim a held root:
- its Authority admission mirror (`authority-journal/admission.json`) reads admitted-settled, admitted-pending or recovery-required. Clean means only that AWS retirement is confirmed (`authority-aws-retirement` settled); never-admitted requires `authority-journal/genesis.json`, no operation and no `credentials/` entry;
- it has a pending kind or restore operation (`operations list`), a `management-restore-intent.json` or a `restore-staged-*` entry;
- it is live: a prodbox, cabal or ghc process names it, a container (running or stopped) mounts it, a mount lies at or below it, a lease or reservation is held, or anything in it changed in the last 30 minutes;
- an input its settlement needs exists only once outside it, such as `.build/phase4-live-tooling-20261202/`.

Settle a held root only through prodbox (`control delete --yes`, `admin aws credentials reconcile` or `delete --yes`, after `control reconcile`, `control services`, `control broker-unseal` and `control authority-deploy` revive its scope) and within the [live-campaign limits](DEVELOPMENT_PLAN/development_plan_standards.md#evidence-and-live-campaigns). A root that cannot be settled keeps one recorded disposition (run, operation, resource families, last read-back) under its removal-ledger row.

Never reclaim:
- the operator's `<project>/.data/` and the operator's own files and backups (`test-secrets.dhall`, `~/prodbox-test-data-v3-skew-*`, `~/storage-cleanup-*`);
- `.build/build`, `.build/prodbox`, any Dhall file beside it, `.build/prodbox.cabal.format`, `.build/cache`, `.build/packagedb`, `.build/tmp`, `.build/support`, `.build/prodbox-style-tools`, `.build/mutation-workspaces`, or the image and chart stores outside their implemented eviction;
- `.test-data/legacy-aggregate`, any entry not named `run-<32 hex>`, `.cleanup-*` receipts and quarantined roots (resume them with `test cleanup RUN_ID`), and `.test-data/.disk-reservations`;
- other projects' Docker objects, toolchains, system directories and other tools' caches.

Operator decision 2026-12-07, as amended on 2026-12-14: agents may clean Docker at any time without asking, limited to prodbox's own objects on the selected development daemon. Before removing runtime builds or pruning, give each digest-only image a run needs a local `prodbox-keep/` tag and read it back; if that fails, remove nothing. Prune dangling images only when every dangling image is prodbox's; otherwise remove prodbox's by exact ID. Keep the current binary's runtime build, the newest other build and builds younger than 6 hours. Remove a container only through `control delete` or by a settled root's recorded ID, and a volume or network only by the recorded ID or exact per-run name of a settled or retired root. Never run `docker builder prune`, `docker system prune`, `docker network prune`, `docker volume prune` or an unscoped `docker container prune`. Never keep-tag, untag or prune the pinned kind node image (`sha256:152b34af…`): Phase 1's clean-image case requires its absence, so remove it only by exact ID as that case's setup; mutation campaigns load it through the node-archive path. Record each command, its scope and available bytes before and after as one line in the owning phase.

Operator decision 2026-12-08, as amended on 2026-12-14: entries owned by another UID can block retirement of an exact settled test root. An agent may unlink them through one disposable container under these conditions:
1. Run every prodbox command for the root first. Then, within one script invocation, hold an exclusive non-blocking `flock` on the root directory and on `.test-data` for the rest of the action; if either is busy, skip that root and continue with the next.
2. Every path component from the project anchor is a real directory, not a symlink. `.test-data` is operator-owned with no group or other write bits. The root is named `run-<32 hex>`.
3. The root's `scope-generation.json` names this run, and its recorded device, inode and generation equal a fresh `stat`. A husk that lost that file to an earlier partial removal qualifies instead when a recorded hand action names its full run ID, every top-level entry is on the allow-list (`registry-data`, `pulsar`, `postgres`, `service-images`, `kind-worker-*`, `platform-load.tar`, and operator-owned `kind-*.json`, `kind-*.json.interrupted` or `node-image-*.json` files), no Docker object carries its ID and no mount lies at or below it.
4. Use the selected daemon explicitly: `docker run --rm --pull never --network none --user 0 --entrypoint /bin/sh` with the keep-tagged digest image and exactly one `--mount type=bind,source=<root>,target=/r,bind-recursive=disabled`, and no other option (never `-v`, `--privileged`, `--cap-add`, `--device`, `--volumes-from`, or a host `--pid`, `--ipc` or `--userns` namespace). In that same container, first compare `stat -c %d:%i /r` with the identity taken under the lock and exit on a mismatch, then unlink only entries not owned by the operator UID. Never chown, chmod, move or rewrite anything.
5. Remove the remaining operator-owned tree, read back the root's absence, and record the run ID, image digest, command and available bytes before and after as one hand-action line.

Never use `sudo`. The decision never covers the operator's `<project>/.data/`, `.test-data` itself, an entry not named `run-<32 hex>` or a held root.

Before a fallback action, bind each resource or file to the test deployment, run or fixture and the original runtime or filesystem identity. Verify that its owners or consumers are settled and that the action cannot affect a sibling, retained data or recovery custody. For a direct local runtime action, target the exact recorded resource ID. An expected name, a broad label search or a failed lookup alone cannot authorize a removal.

Record exceptional cleanup as a one-line hand action. Acceptance and mutation evidence must come from the supported path, and a hand action may settle the residue of a failed run without changing that run's verdict. AWS mutations stay on the prodbox surface. Production, user-owned files, shared resources without proved exclusive test ownership and operator data purge require their own authorization and proofs. Retiring settled disposable test roots is not operator data purge.

Never automate the legacy operator-only/TTY-only `nuke` ceremony. New target delete, control removal and data purge do not become available by documentation alone. Ordinary deletion must not delete its own credentials before their dependants finish.

### When host resources run out

[Storage → Host disk budget and retention](documents/engineering/storage.md#host-disk-budget-and-retention) owns the policy. This section applies when a run refuses admission for storage, an operation fails with ENOSPC, a component reports a storage threshold (for example BookKeeper read-only or node disk pressure), or free space on a filesystem holding `.test-data`, `.build` or the Docker data root falls below the next run's demand plus 10 GB. It applies under any implementation or validation request, whichever phase created the data.

1. Let running operations reach a recoverable boundary; never kill one mid-effect.
2. Measure read-only: `df -B1` per filesystem, `docker system df`, and `prodbox test storage`.
3. Run `prodbox test reclaim --needed BYTES` once the installed binary offers it. Until then, reclaim by hand in this order, recording each step as one line with available bytes before and after:
   1. prodbox's own Docker objects, within the scope above;
   2. `.build` result artifacts and scratch: every top-level `.build` entry not on the never-reclaim list, and the `dependencies/` and leftover case workspaces of mutation campaigns that have no running container, whatever their verdict;
   3. settled test roots, oldest first: passing registered runs with `prodbox test cleanup RUN_ID`, then roots that never admitted cloud work or whose AWS retirement is confirmed, through the fallback above and the 2026-12-08 container step;
   4. store entries, only through their implemented eviction.
4. Never lower a reservation or a component write threshold by hand, and never delete a held root.
5. If space is still short, record the shortfall and the remaining inventory once in the owning phase, start no live run, and continue the current phase's code, documentation, unit, offline and bounded mutation work. Storage never stops a session and is never a question for the user; adding capacity is optional operator work, not a precondition.

## Environment and credential isolation

Production uses `.data/`; testing uses `.test-data/` under distinct deployment/run identities. Bind roots, mounts, kubeconfigs, endpoints, cloud names/tags and credentials to that scope. Never rewrite the production sibling config for tests, infer the target from ambient kubeconfig, or reuse a production SES identity/bucket as an unnamed test dependency.

The elevated AWS credential enters through the real operator prompt. Automation simulates that input only from the authorized `aws_admin_for_test_simulation` fixture in `test-secrets.dhall`, through the same bounded credential implementation. Keep the runtime elevated value ephemeral; never write it to configuration, Vault, MinIO, Kubernetes objects, argv, environment, logs or evidence. Generated least-privilege operational credentials live in scoped Vault state.

`test-secrets.dhall` must be a regular, non-symlink file owned by the effective user with no group/other mode bits. Check and read the same descriptor; the product code refuses unsafe files without changing their permissions. Agents are authorized (operator decision 2026-11-28) to run `chmod 600` on the operator's `test-secrets.dhall` as required to make it safe, and nothing broader: no other file, no ownership change, no content change. Never print its values or include it in source/evidence hashes. Ambient AWS environment/profile/host CLI credentials are not substitutes for either supported ingress.

Test-only MinIO self-unseal is permitted only in an explicitly bound test policy. Production uses protected configured unlock custody or requests input within the operation. Do not initialize Vault over missing/replaced retained storage or infer absence of AWS resources from an uninitialized Vault. Local non-secret lifecycle metadata may be readable to the authenticated operator; secrets remain protected.

Validate external input, especially FQDNs, IPs, roots and account/region identities. Daemon configuration comes from an explicit mounted Dhall file, not ambient secret environment fallbacks.

## Coding style and implementation ownership

Use explicit ADTs, exhaustive matches, structured ordinary errors and small pure helpers. Keep side effects in command/interpreter boundaries. Decode and validate configuration separately from execution. Prefer one catalog/model with generated projections over duplicated renderer and test setup paths.

One retained Authority owns mutation admission for a deployment. Preserve write-before-effect, bounded execution, independent resource read-back, cancellation settlement and recoverable operation identity. Checkpoint readability, resource presence, credentials and audit scope are separate observations. A missing file, successful provider exit or global tag sweep cannot silently become exact resource absence.

Keep all canonical application/platform services in the supported projection. Fix image distribution, service installation and networking at their owning substrate adapter; do not make tests pass through different images or omitted services on EKS. Bootstrap/recovery images must be available independently of the registry they recover.

## Testing and mutation discipline

Run real owned composition through the public binary and independent observers. Fakes support pure/protocol tests and controlled fault cases; they cannot substitute for the real provider/Kubernetes behavior a phase claims. Every introduced resource family must have cleanup and postcondition evidence in the same phase.

Critical source mutations must trigger the expected unchanged assertion. Compilation errors, unrelated failures and timeouts do not count as kills. Mutants execute in isolated non-secret workspaces without production roots, current kubeconfig, unrestricted container sockets, elevated/AWS credentials, publication authority or provider egress. Actual cloud acceptance uses the separately identified unmodified build.

Do not perform hand setup/cleanup to manufacture a passing run. Preserve primary and cleanup failures, incomplete observations and stable recovery IDs. Historic reports remain tied to the revisions they exercised.

## Development tooling policy

Do not add `.github/` workflows, repository CI automation or Git hooks during active development. Run the CLI checks directly. Do not add an alternate quality command that bypasses `prodbox dev check`.

## Commit Guidelines

**Agents never commit or push.** Leave changes uncommitted. Do not run `git add`, `git commit`, `git push`, or other Git commands that modify repository state. Read-only status, diff and history inspection are permitted.

## Documentation handoff

Follow [Documentation Standards](documents/documentation_standards.md). Keep the queue in one place, use the canonical Markdown objective/command/acceptance/mutation manifests, and assign every obsolete path to a numerical remover in [legacy_tracking_for_deletion.md](DEVELOPMENT_PLAN/legacy_tracking_for_deletion.md). Do not close a phase with pending owned rows or a private replacement that the public command cannot use.
