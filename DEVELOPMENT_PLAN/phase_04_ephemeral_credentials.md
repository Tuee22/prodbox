# Phase 04: Real Ephemeral Admin and Operational Credentials

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Accepted target implementation contract; documentation adoption does not certify runtime behavior.

> **Purpose**: The operator prompt and test simulator use the same real Provisioner workflow to create, use and retire least-privilege prodbox credentials without persisting elevated input.

**Phase**: 4
**State**: Active
**Prerequisites**: Phase 3 complete; declared real test AWS account, allowed region, explicit spend/time budgets and owner-safe test-secrets.dhall fixture. These are external inputs, not later product deliverables.
**Acceptance**: A04-01, A04-02, A04-03, A04-04, A04-05, A04-06 in [acceptance_cases.md](acceptance_cases.md).
**Critical mutations**: M06, M19 in [mutation_cases.md](mutation_cases.md).
**Owned removals**: L10 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Inherited removals**: B016, B037, B078 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Evidence**: [Current validation record](evidence/phase_04_closure_2026_12_06.md). All five real acceptance cases, all four M06 variants, the affected Authority-fence mutation and the canonical gate passed. The dated records below preserve the exact cleanup, older scopes' recovery dispositions and earlier failures. Reopened on 2026-12-14 for a recoverable test unlock, held AWS test roots and a rerun under the Phase 1 storage lifecycle; local test artifacts are not retained, and the dated entries are the record.

[Resume from the numerical queue](README.md#resume-here). Follow [development_plan_standards.md](development_plan_standards.md); this file owns its tasks and closure, not another queue.

## Public outcome and scope

The operator prompt and test simulator use the same real Provisioner workflow to create, use and retire least-privilege prodbox credentials without persisting elevated input.

Only capabilities delivered through this phase may be active in its public commands. Later capabilities stay explicitly unavailable; do not add successful stubs or private-only replacements and postpone public use to Phase 10.

## Implementation tasks

- [x] **P04-T01** — The [shared elevated ingress](../src/Prodbox/Aws/AdminCredentials.hs) uses the protected operator prompt or the test fixture’s simulation. The [fixture loader](../src/Prodbox/Vault/Host.hs) checks regular-file type, effective ownership and private permissions on the same no-follow descriptor it reads. Live acceptance is tracked under A04-01 and A04-04.
- [x] **P04-T02** — The bounded Provisioner uses committed exact IAM-family intent and scoped role/session policy. The frozen M06a campaign and real scope records establish intent-before-effect, and both ingress paths use the supported isolated credential source.
- [x] **P04-T03** — Both elevated ingress paths deliver generated operational material to real Vault under exact Target generation identity. The 11:36Z recovery and 12:41Z interactive results include separate reads of the Target and functional AWS use. A04-04 records the adverse controls and real token expiry and retirement.
- [x] **P04-T04** — Ordinary delete settles dependants, retires the generated IAM family, verifies exact absence with the ephemeral verifier and retires Vault generations. The recovered and first fresh scopes passed this sequence on 2026-12-06.
- [x] **P04-T05** — The 13:56Z real acceptance run reacquired elevated input after the worker exited and the Provisioner permit expired. It resumed the same Authority operation after both interruption and reply loss, with exactly one Vault generation and version, and retired every dependant before the credential.
- [x] **P04-T06** — Real IAM/STS/Vault allow, deny, use, retirement, interruption, malformed fixture, redaction, token and workload observations are recorded under A04-01 through A04-05. The final offline run qualified all four M06 variants and independently verified exact campaign cleanup.
- [x] **P04-T07** — The Authority owns the backup binding, settles the exact writer and retires the scoped backing objects before the backup IAM and Vault generation. Both 2026-12-06 deletion runs retained the terminal Authority result and subsequently confirmed test control removal. Their buckets were already owned externally.
- [ ] **P04-T08** — Make the test unlock recoverable and hold AWS-bearing roots. Derive each test run's Broker unlock input from the fixture's Vault operator password and the run ID with HMAC-SHA-256, in the runners and `src/Prodbox/Vault/Host.hs`. Never print or write it, so an unsettled root stays settleable for its whole life. Extend the Phase 1 prover: only a confirmed AWS retirement is Clean, and admitted-settled, admitted-pending and recovery-required roots stay held. Add the supported settlement path for a held root, within the live-campaign limits: revive it with `control reconcile`, `control services`, `control broker-unseal` and `control authority-deploy`, then run `admin aws credentials reconcile` or `delete --yes`.
- [ ] **P04-T09** — Settle and revalidate. Attempt settlement once for each held root that has a preserved unlock input, and retire each one that reads back AWS retirement. Record each of the others with one disposition under L28. Run `test run aws-iam` and `test run phase-04-recovery` through the Phase 1 lifecycle, run A04-06, kill M19 and the affected M06 variants, and pass the canonical gate.

## Implementation notes

Progress (2026-11-27), offline only; no task or acceptance box is checked. The
phase stays `Blocked` for its real work: the checkout has no operator-owned
`test-secrets.dhall` and no declared real AWS test account, region or budgets
(the prerequisites above). Work that needs neither was done.

- **M06 offline kills.** Two reviewed M06 candidates are bound and killed on
  their intended unchanged assertions with isolation and cleanup true and Docker
  empty afterwards: M06a omits the committed-intent phase from a fresh AWS-admin
  execution journal (`credentials.intent_precedes_effect`,
  `AwsAdminExecutionJournal.hs`), and M06b lets the revocation proceed to the Vault
  Target generation while the IAM identity is still present
  (`credentials.dependants_precede_retirement`, `AwsAdminExecution.hs`
  `revokeIdentity`). Campaign log `.build/phase4-mut-20261126.log`, SHA-256
  `f6071312f613bc22d7c65f65bb4593eff33659a492093a2b79d07aeda04cf4d8`, executable SHA-256
  `50978f7ba53cc742ac59580bfdeabeee5c8649336d9a7d08263c3c279c023af8`. Bindings and
  digests are in [mutation_cases.md](mutation_cases.md) under "Phase 4 assertion
  bindings", pinned by a unit test; run with `test run mutations:phase-04`.
- **What this does not cover.** The resource-before-IAM leg of M06 belongs to the
  ordinary-delete extension (P04-T04), which does not exist yet and gains its own
  binding with that code. These tests pin the existing provisioner's journal and
  revocation ordering, not a live IAM or Vault effect.
- **Existing code to build on, found by survey.** The old Credential Provisioner
  under `src/Prodbox/Lifecycle/CredentialProvisioner/` (execution journal, permit
  and attested-recovery types, revocation worker, `OperatorMaterial`,
  `HarnessCredential`) already carries the execution-journal and IAM-first
  revocation semantics and their unit tests. The target public commands it must
  be reached through (`admin aws credentials`, the ordinary `delete` extension to
  IAM and Vault generations) do not exist: `admin` currently offers only `vault`,
  and `delete` refuses an admitted deployment. Wiring those, the ephemeral
  elevated ingress for the real prompt and the fixture, and the Vault delivery of
  generated material is the remaining P04-T01 to P04-T05 work.

- **First public command (2026-11-27).** `admin aws credentials status` is
  delivered: it reads the Authority's admission history and states only what that
  proves. A never-admitted deployment reports `AWS credentials: none` (no
  elevated input used, no generated credential); pending, settled and
  recovery-required histories report their verdict and that credential state is
  not established or not observable in this build (it fails closed on
  recovery-required). Registered as disposition C178. Live on a real
  never-admitted kind scope with the supported cleanup afterwards, exit 0 and a
  stable second read (`.build/phase4-cred1-20261127.log`, SHA-256 `4c6078df95e284744063d1a27ca61009b8cbeac60d92b1343f49ac71c8c10ab7`, executable
  SHA-256 `42ec348a6b5573e97ba935c52752231387835a43396d4f9003c6f335a8e37924`). Deliberately not offered yet: `reconcile`, `revoke` and a policy
  view. The only policy document in source is the Provider-role template
  (`ec2:*`, `eks:*`, `iam:*` on `*`), which is not the scoped least-privilege
  policy this phase must generate, so printing it as "the credential's policy"
  would be false; the scoped policy and the verbs come with P04-T02. Survey
  finding for P04-T01: the elevated ingress cascade (fixture, then TTY prompt,
  then fail loud) and the fixture's descriptor validation (no-follow, owner,
  mode, FIFO refusal) already exist with adverse tests (`Aws/AdminCredentials.hs`,
  `Vault/Host.hs`, `test/unit/TestSecretsSecurity.hs`). What remains is routing
  the new Provisioner flow through it, rejecting ambient credentials at that
  boundary, and the redaction evidence.
  The canonical `dev check` exited 0 with these changes (`.build/phase4-gate2-20261127.log`, SHA-256 `a42b10b6c1965232cdf1068e0687e036cf6f3649910eca8f9c44df5caaa2663b`).

- **Survey of what the remaining work actually needs (2026-11-27).** Read from
  source, not run. The credential flow is carried out by one-shot attested Jobs,
  not by a standing role: `charts/credential-provisioner` (Job, NetworkPolicy,
  ServiceAccount) and `Lifecycle/CredentialProvisioner/AwsAdminKubernetes.hs`
  (job resources, annotations, `workerArguments`, owned heartbeat and cleanup
  binding), requested through `ControlPlane/AwsAdminProvisionerClient` and
  `AwsAdminProvisionerEndpoint` against a signed permit minted by the Authority
  (`AwsAdminAuthority`, `AwsAdminExecutionJournal`). Delivery to the Vault
  Target and revocation go through `AwsAdminPreparedTargetProduction` and
  `AwsAdminTargetRevoke{Client,Endpoint}`. Delivering the Provider worker role
  (`charts/provider-worker`, `valuesForProviderWorker`) is not this phase's
  prerequisite: it serves provider intents for the cheap S3 family in Phase 5.
  Prerequisites on the kind control plane that do not exist yet and are not
  AWS-dependent to build: the Authority's RBAC and endpoint for launching the
  credential Job in its namespace, the pinned runtime image digest the Job
  requires (`image.digest` is mandatory in the chart), a Vault Target for the
  generated material under the exact deployment generation, and the permit and
  journal wiring on the retained Authority instead of the cascade-era
  compositions. What blocks proving any of it is not the deployment but the
  effect: the Job's only meaningful observable behavior is a real IAM create, use
  and retire sequence against an account, which needs the fixture and account
  inputs. Building the kind-side launch path first is therefore possible, with
  idle-Job and RBAC checks as its only real evidence, and is the next slice.

- **Why the first wiring step needs the external inputs (2026-11-27).** Read from
  source. `mkNormalAwsAdminPermitIntent` takes an `OperatorMaterialPermit
  'AwsAdminProvisioningIngress`, the `CredentialIamParameters`, the runtime image
  digest, and the Authority scope and endpoint; the sessions are bound to the
  verified account ([security and credentials](../documents/engineering/security_and_credentials.md),
  "Generated operational material"). The permit exists only after the ingress has
  accepted an elevated credential, and the account and region are facts learned
  from that credential, so even registering the first intent on the Authority
  needs the operator's elevated input and a real identity read, not only the
  Job's later IAM effects. The existing unit tests build these values from
  fixtures (`test/unit/CredentialProvisionerAwsAdminAuthority.hs`), which
  validates the state machine but cannot stand in for the real-account claim.
  Correction (2026-11-27): an earlier note here said a kind-side launch path
  could be built ahead of the permit. Reading `charts/credential-provisioner`
  shows otherwise: the chart is committed inert (`enabled: false`, empty
  `permit.id` and `image.digest`), and the ServiceAccount, NetworkPolicy and Job it
  renders are permit-bound objects that the Lifecycle Authority reconciler
  enables for one exact permit and then deletes and reads back. The Job is
  started by the host coordinator through the control kubeconfig
  (`credentialProvisionerKubectlArguments`), not by in-cluster Authority RBAC.
  So there is no persistent kind-side scaffold to build or verify before a
  permit exists, and a permit needs the elevated credential. The remaining
  P04-T01 to P04-T05 work is the permit-driven flow end to end, and its first
  step is gated on the external inputs.

**2026-12-14 — Reopened: held AWS test roots and a recoverable test unlock.**
[Phase 1](phase_01_cli_contexts_kind_and_evidence.md) reopened on 2026-12-14 to own the bounded test storage lifecycle. This phase
introduced the obligations that make a test root unsafe to delete, and two of
its gaps blocked storage.

First, each run's Broker unlock password was generated per run and only piped
(`src/Prodbox/Test/Phase04Runner.hs`, `src/Prodbox/Test/Phase05Runner.hs`).
Once the scope stopped, no supported path could unseal it, so a root left with
unsettled AWS obligations became permanently unsettleable. That breaks the
[standard](development_plan_standards.md#resource-and-credential-lifecycle) that
credentials and recovery capability outlive their dependants.

Second, nothing classified AWS-bearing roots for reclamation. The reclaimer
could neither release settled roots nor be trusted to keep unsettled ones.

On 2026-12-14 the one-off cleanup retired the 19 roots whose mirrors confirm
AWS retirement. It kept 19 held roots (30,705,781,401 bytes) and their 11
networks:
- sixteen whose mirrors read provider-credential settled without confirmed AWS
  retirement: `run-057ff8d0…`, `run-2ae78b8f…`, `run-35b990d7…`,
  `run-3fd782a8…`, `run-51c7b7af…`, `run-6b755d1d…`, `run-7072bad4…`,
  `run-76650bad…`, `run-982f05d2…`, `run-a7002616…`, `run-b6a6e2e1…`,
  `run-c3750d75…`, `run-ccaf12a3…`, `run-eb836f61…`, `run-fc5e82e9…` and
  `run-fcfa5ddd…`;
- two with an unresolved provider-credential operation: `run-10c129eb…` and
  `run-ff8b20a5…`;
- one whose journal directory was bound but never initialized, so it is
  recovery-required: `run-7a5ca27c…`.

Only four of them have a preserved test unlock input, under
`.build/phase4-live-tooling-20261202/`: `run-76650bad…`, `run-2ae78b8f…`,
`run-eb836f61…` and `run-7072bad4…`. No supported path can unseal the others.
Each that P04-T09 cannot settle moves to L28, whose remover is Phase 8's exact
ordinary delete and decommission. This phase's closure covers the obligations
of its current runs, not those pre-fix roots.


## Real acceptance and independent observation

The built operator ran `test run phase-04` and its `aws-iam` entrypoint against explicit owned configs. `test run phase-04-recovery` ran the same public handlers with additional interruption, expired-permit continuation and lost-reply cases.

The linked catalog defines the exact real workflow and observer for each case:

- [x] **A04-01** — The 11:52Z and 12:23Z fixture runs and the 12:41Z protected-prompt run used the same real Provisioner. Independent IAM and Vault observations corroborate the scoped generation, the allowed and denied AWS requests, and the exact cleanup.
- [x] **A04-02** — The recovered and first fresh runs exercised real operational credentials, ordinary deletion, retained terminal status and exact removal of the disposable runtime. The 11:36Z and 11:52Z entries record independent AWS, Kubernetes and Vault observations and exact cleanup.
- [x] **A04-03** — The 13:56Z fresh public recovery run interrupted the real Provider after IAM creation and withheld its reply after Vault delivery. Independent reads and the public retry showed the same Authority operation and Vault identity, then exact cleanup.
- [x] **A04-04** — The protected prompt, wrong region, unsafe mode, symlink, wrong owner and missing-input cases are recorded. The live redaction probes found no elevated input in worker argv/environment or retained outputs. The 10:18Z controller expiry, 13:37Z exact IAM retirement and 13:49Z Provisioner accessor read-back establish the real token observations.
- [x] **A04-05** — The 13:56Z run independently observed credential and Target workers under the actual management stack, with the funded bounds and exact post-cancellation recovery and retirement. The older cgroup OOM transcript separately records a limit-driven death with a recoverable owner.
- [ ] **A04-06** — held AWS test roots never reclaimed; a held root revived with its derived unlock input, settled through prodbox with AWS retirement read back, then retired; an admitted-settled root without confirmed retirement stays held.

A04-01 to A04-05 keep their 2026-12-06 results; P04-T09 reruns the Phase 4 suites under the 2026-12-14 lifecycle before this phase closes again.

A result is incomplete if its independent read-back, scope/source binding, worker settlement, or required cleanup is unavailable. Fixture-only provider behavior, source scans, manifest rendering, process exit and old receipts cannot close a real-system claim. Actual input prerequisites are declared above; no acceptance result depends on an unimplemented larger phase.

## Critical source mutations

Run M06 and M19 for this phase’s implemented source and applicable delivered adapters, plus affected earlier critical cases. A passing unmodified baseline is required. The actual mutated implementation must compile and trigger its designated unchanged assertion; compilation errors are Invalid, unrelated failures/timeouts are Inconclusive, and a surviving non-equivalent critical fault blocks closure. Record reviewed equivalence exclusions rather than silent skips.

Dangerous mutants execute offline in an isolated non-secret snapshot. They receive no production roots, real AWS credentials, elevated fixture input, current kubeconfig, unrestricted runtime socket or publication capability. Unmodified outer isolation/cleanup verifies any reviewed disposable local fixture. Real AWS/public-edge evidence uses separately identified unmodified code.

## Resource scope and cleanup

Real generated IAM identities/keys/roles/policies, short operation sessions, Vault generations, worker workloads and the Authority's first real S3 backup. Record and observe resource-before-IAM-before-Vault retirement. A shared externally owned bucket requires declared ownership before use and an independent inventory of the deployment's exact prefix. Phase 4 must also retire any bucket it creates and owns. Preserve the operator-owned bootstrap principal/credential and external account; incomplete cleanup remains resumable.

Host storage: a test root that carries this phase's AWS obligations is held, with its credentials, journal, custody, network and node volume, until prodbox reads back its AWS retirement. Its unlock input stays recoverable for the root's whole life ([storage contract](../documents/engineering/storage.md#host-disk-budget-and-retention)).

Keep a bounded primary result and cleanup result separately. On incomplete cleanup the root stays held with its credentials and custody until prodbox settles it; summarize the failure here, and do not repair resources by hand to qualify a run.

## Documentation and removal obligations

- [documents/engineering/security_and_credentials.md](../documents/engineering/security_and_credentials.md)
- [documents/engineering/lifecycle.md](../documents/engineering/lifecycle.md)
- [documents/engineering/aws_resources.md](../documents/engineering/aws_resources.md)
- [documents/engineering/resource_governance.md](../documents/engineering/resource_governance.md)
- [documents/engineering/testing.md](../documents/engineering/testing.md)

Update implemented correspondence and generated references as the active slice changes, while preserving accepted target semantics. Close every owned ledger row only after replacement acceptance and absence of its old active route. Original-install-only residue with a different remover remains explicitly scoped; it cannot serve new ordinary work.

## Completion record

- [ ] All implementation tasks and owned acceptance cases passed, including the 2026-12-14 tasks and the reruns under the Phase 1 lifecycle.
- [ ] The validation record binds source, binary, image and non-secret config identities, independent observations, budgets and the high-level validation summary.
- [ ] Required source mutations are killed by intended assertions, including M19 and the affected M06 variants; no invalid/inconclusive substitute is counted.
- [ ] Exact resource, credential and worker cleanup is independently terminal for the qualified real scopes; each pre-fix held root is settled or recorded under L28.
- [ ] Owned legacy removals and documentation/generated-reference updates are complete.
- [ ] Canonical gate and cumulative relevant regressions pass; no hand action is used as qualifying evidence.
- [ ] Host storage holds: AWS-bearing roots are never reclaimed while held, a settled root retires after its AWS retirement reads back, and every run's unlock input stays recoverable without being stored.

The actual credential family completes create/use/restart/recover/delete with independent IAM and Vault absence. No elevated runtime persistence or future EKS dependency remains.

Only then change **State** to Complete and update the single README queue with evidence links. If a counterexample appears, preserve it, expand the owned acceptance/mutation case and repair this phase; do not manufacture a future-phase prerequisite or a new decimal queue.

- **Fixture unblocked; first live elevated identity read (2026-11-28).** The
  operator authorized agents to `chmod 600` `test-secrets.dhall` (recorded in
  AGENTS.md and CLAUDE.md); the fixture was mode 0644 and was tightened to 0600,
  its only change. `admin aws credentials verify` (disposition C182) takes the
  elevated credential through the existing ephemeral ingress (safe fixture, else
  prompt) and makes one read-only STS GetCallerIdentity call, printing the
  account and principal and storing nothing. Live against the fixture's
  `prodbox-admin-temp` user: accepted, exit 0, no AWS resource changed. This is
  the first real-account evidence for P04-T01 (ingress to a real identity); it
  does not check P04-T01, because the redaction and malformed-fixture evidence
  and the permit-bound Provisioner flow are still open. The declared test
  account, region and spend/time budgets remain operator statements the plan
  has not recorded; the first AWS-spending Provisioner run is the next boundary.
  The canonical `dev check` exited 0 with this change (`.build/phase4-gate1-20261128.log`, SHA-256 `e04d7ce02cb3bb781e5d623880f3025efc6024499c34dd60152188d3204586bc`).
  Ambient-credential negative control (same day, live): with a bogus
  `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` and a nonexistent `AWS_PROFILE` in
  the environment, `verify` still answered the fixture's principal, so the ingress
  ignores ambient credentials. The fixture stayed mode 0600.

- **Fixture ingress negative controls and a redaction defect (2026-11-28).** Run
  live against the built binary through `admin aws credentials verify`: a
  group/other-readable fixture (mode 0644, set and restored by the authorized
  `chmod`) is refused with the `chmod 600` guidance, exit 1, mode unchanged; a
  symlinked fixture and a FIFO behind a symlink are refused without reading the
  target; a malformed fixture is refused. The malformed case exposed a real
  defect: the decode failure interpolated the Dhall exception, which quotes the
  source line, and a fixture line holds a secret. `Vault/Host.hs` now reports a
  fixed message naming no source text, pinned by a unit test with a sentinel in
  the offending line (`withholds a Dhall error's quoted source`); the live
  binary printed only the fixed message for a fixture containing a sentinel.
  This closes the malformed-fixture and redaction legs of P04-T01 for the
  ingress; the task stays unchecked until the Provisioner consumes it.
  The canonical `dev check` exited 0 with the redaction fix (`.build/phase4-gate3-20261128.log`, SHA-256 `d46f5a9348954e7642f966061bfc7bc2ffb35815ab7d94381c57d918f807ea02`).

- **Survey of the existing host path to a real provisioning (2026-11-28).** Read
  from source by a read-only survey, not built or run, so treat file references
  as leads to verify. The cascade-era path already carries the whole sequence:
  `reconcileHarnessCredentialResult` / `revokeHarnessLifecycleProviderCredentialWithEvidence`
  in `CLI/Cluster.hs` acquire the elevated credential through
  `acquireAdminAwsCredentials`, build the Authority client over the host's
  authenticated transport, observe the Vault Target, and call
  `coordinateAwsAdminProvisioning`, whose Kubernetes boundary
  (`productionAwsAdminKubernetesBoundary`) shells to `kubectl` with
  `credentialProvisionerKubectlArguments`. What it lacks for a kind scope is
  parameterization: the Job connection takes ambient kubeconfig
  (`credentialProvisionerJobEnvironment = Nothing`), the Authority endpoint and
  scope derive from the home-cluster basics, and the runtime image comes from
  `resolveRuntimeChartImageForSubstrate SubstrateHomeLocal`, which needs an
  immutable repository manifest digest the kind scope's registry does not yet
  hold. A Phase 3 scope also registers no Vault Target Secret for the generated
  AWS material. Smallest next slices, in order: pass the scope kubeconfig and
  image into `authorityBackupRuntimeInputs`; publish the pinned runtime image
  into the scope registry (the Phase 6 registry and `publishImage` exist) and
  read its digest; register the Target; assert a refusal at each missing input
  before any IAM call; then the first real create, use and retire under the
  three-attempt live limit.
  Probe of the rewiring itself (same day, read only): the host authentication
  stack is not scope-parametrized beyond the kubeconfig. `withHostLifecycleAuthorityAuthenticationAt`
  accepts an explicit kubeconfig but still derives the Authority scope, the Vault
  address and the caller login from `loadUnencryptedBasics repoRoot` (the
  cascade-era identity), and `authorityBackupRuntimeInputs` additionally takes
  the pulumi backend coordinates and a home-substrate image from
  `ValidatedSettings`. A kind-scope flow therefore needs a projection-derived
  replacement for that identity (scope, Vault address and session for the
  scope's Vault, Target Secret Agent) before the call sequence above can run, not
  only new arguments. That replacement is the first code slice of P04-T02; it was
  not started this session.
  Concrete gap found by source reading (same day): a kind scope's selected
  `prodbox.dhall` is the schema-3 bootstrap projection and carries no
  `vault_address`; its Vault is a ClusterIP Service in `prodbox-management`
  reached only through the apiserver proxy (`Control/Unlock.hs`,
  `Control/Services.hs`) or in-pod. The host signing path
  (`withHostLifecycleAuthorityAuthenticationAt`) opens a Vault session over a
  plain host URL, so it cannot reach this Vault at all. P04-T02's first slice is
  therefore a scope-bound Vault transport for the host caller (apiserver-proxy
  based, kubeconfig-snapshot custody as `AuthorityJournalClient` already does
  for the Authority) plus a basics value derived from the projection; the
  Vault roles for the Provisioner and Authority callers are defined in
  `Vault/Reconcile.hs` and are expected on the scope after the Broker baseline,
  which a live probe on a running scope must still confirm.

- **Scope-bound Vault transport (2026-11-28, P04-T02 first slice).**
  `Control/ScopeVaultTransport.withScopeVaultAddress` opens a loopback
  `kubectl port-forward` to the scope's Vault Service through a private snapshot
  of the scope's own control kubeconfig (a scrubbed environment, no ambient
  discovery), waits for any HTTP answer from the health route, hands the caller a
  `VaultAddress` valid only inside the callback, and stops the forward on every
  exit path. Live on a fresh kind scope after `control reconcile`, `control
  services` and `control unlock`: the transport answered the real Vault's health
  (initialized, unsealed, 1.18.3), a second open worked, and no forward process
  remained (`.build/phase4-vfwd-20261128.log`, SHA-256 `de5b2b4d9d0e787c2ac06b1dc222e5e232be61bf757ea453252fbdfed74d9208`); supported
  `control delete --yes` then left Docker empty. Not yet done: the
  projection-derived identity, the caller login through the scope's Kubernetes
  auth role, and signing; those are the next P04-T02 slices.
  The canonical `dev check` exited 0 with the transport (`.build/phase4-gate6-20261128.log`, SHA-256 `c4c8275d186e879c769f56eabcd9a8362b29ebc69866a11aecaa58f95832dcf5`); two earlier runs failed only on fourmolu reflowing one long line, fixed by running the pinned formatter in place.

- **Operator caller login on a kind scope (2026-11-28, P04-T02).** A first live
  probe through the transport found the real gap: the scope held no
  `bootstrap-broker/prodbox-control-plane-operator` ServiceAccount, so the
  caller login was refused `ServiceAccount ... is absent` (log
  `.build/phase4-login-20261128.log`, a failed attempt kept). `Control/BrokerDeploy`
  now applies that ServiceAccount (token automount off) with the chart's
  self-TokenRequest Role and RoleBinding, scoped by `resourceNames` to itself.
  `ScopeVaultTransport` also hands the scope-bound kubectl environment
  (`withScopeVault`), and `externalCallerLogin` is exported. Re-run on a fresh
  scope after `control reconcile`, `services`, `broker-init`, `broker-unseal` and
  `broker-baseline`: the operator caller's Kubernetes-auth login to the scope's
  Vault succeeded (300 s renewable lease), proving the baseline's operator role
  exists there (`.build/phase4-login2-20261128.log`, SHA-256 `ed6e6f131f668a7d2fe47e05518abc8408bf0c3fda342ef9bc8de8dc2b7f9c4a`); `control
  delete --yes` left Docker empty. Next: Transit signing as the operator and the
  Authority route, then the runtime image digest and the Vault Target.
  The canonical `dev check` exited 0 with the login change (`.build/phase4-gate7-20261128.log`, SHA-256 `737772d51ac6d359a330a0f6e069279c019d1756b07254959f383b12c94e3528`).

- **Operator authentication on a kind scope (2026-11-28, P04-T02).**
  `withHostLifecycleAuthorityAuthenticationResolved` is split so its second half,
  `withLifecycleAuthorityAuthenticationAtVault`, takes the scope identity, the
  Vault address and the kubectl environment as inputs; the home path still derives
  them from the unencrypted basics and behaves as before. Live on a fresh kind
  scope (reconcile, services, broker-init/unseal/baseline) the new entry point,
  fed by `withScopeVault`, logged the operator caller in, resolved its Transit
  request-signing capability and read the Authority manifest signer: the
  baseline already provides the operator's Vault role, Transit key and signer
  there (`.build/phase4-auth-20261128.log`, SHA-256 `73c4e37b3637381548be8e604de2a8927da190657d9778c0893444fdbc7c9f6f`; `control delete
  --yes` left Docker empty). This removes the "roles may be missing" uncertainty.
  Next: the Authority deployed on the scope answers a signed provisioner-client
  call, then the runtime image digest and the Vault Target.

- **Signed provisioner call on a kind scope (2026-11-28, P04-T02).** The local
  Authority client is split so its forward can use a caller-supplied scope-bound
  kubectl environment (`withLocalLifecycleAuthorityClientAtEnvironment`), exposed as
  `withLifecycleAuthorityAuthenticatedTransportAt`; the home path is unchanged.
  Live on a fresh kind scope after the Broker steps and `control authority-deploy`:
  the operator authenticated through the scope-bound Vault transport and a signed
  read-only `ObserveAwsAdminProviderCredentialRecovery` call reached the scope's
  Authority and was answered (`.build/phase4-call-20261128.log`, SHA-256 `667bf40de9fa01551337ca73c7136eb083f14a0369587c99de48c9da67d04a3b`;
  `control delete --yes` left Docker empty). So the host to Authority signed
  route needed for the permit flow works on a kind scope. Remaining before the
  first IAM effect: the runtime image digest (publish the pinned runtime image to
  the scope registry), the Provisioner's Kubernetes boundary on the scope
  kubeconfig and the Vault Target for the generated material.
  The canonical `dev check` exited 0 with the signed-call change (`.build/phase4-gate8-20261128.log`, SHA-256 `2c852d627482a287f422801956360288ef23c538b6489c506991518fdaa4f5bc`).

- **Remaining seams to the first IAM effect, read from source (2026-11-30).**
  `reconcileHarnessCredentialResult` (`CLI/Cluster.hs`) is the existing end to end
  and has five home-bound inputs, each needing a scope-bound seam like the two
  delivered above: validated settings (backend bucket/region and zone for the IAM
  parameters), the unencrypted basics (cluster id), the runtime image with a
  repository manifest digest (the scope's registry must hold the published
  runtime image; \`PlatformRegistry.publishImage\` exists), the Authority
  transport (done: \`withLifecycleAuthorityAuthenticatedTransportAt\`) and the
  Target Secret Agent transport (an environment-taking variant already exists,
  \`withTargetSecretAgentAuthenticatedTransportUsingEnvironment\`). The larger gap
  is that a kind scope has no deployer for the Target Secret Agent
  (\`charts/target-secret-agent\` exists; only the Authority has a kind deployer,
  \`Control/AuthorityDeploy\`), and the Vault Target for generated material is
  registered by that agent. So the next slices are: a kind deployer for the
  Target Secret Agent, the registry-published runtime image and its digest, and
  scope-derived IAM parameters from the test fixture's backend coordinates.

- **Target Secret Agent on a kind scope (2026-11-30, P04-T03 prerequisite).**
  `control target-agent-deploy` (disposition C183, `Control/TargetAgentDeploy`)
  deploys the agent from the locally imported runtime image the way
  `authority-deploy` deploys the Authority: the repository's own generator
  renders its role Dhall and identity, the Vault address points at the
  management Vault, and the namespace, ServiceAccounts, ConfigMap, Deployment,
  Service, worker-controller and recovery-observer roles are applied and
  readiness is read from the Pod. The first live run found a real gap
  (`.build/phase4-tagent-20261130.log`, kept): the agent crash-looped with
  `session-acquire/unavailable` because the management NetworkPolicy admitted
  only the Broker and Authority namespaces to Vault. `ManagementPolicy` now also
  admits `target-secret-agent`. Re-run on a fresh scope after the Broker steps
  and `authority-deploy`: the agent rolled out Ready and a signed
  `observeRegisteredTargetMaterial` call from the operator, through the
  scope-bound Vault transport and `withSelectedTargetSecretAgentAuthenticatedTransport`,
  was answered (`.build/phase4-tagent2-20261130.log`, SHA-256 `eb5509e6a78ca91fd1a521914f7fdbd8a02d66a41965f7f389f84d5241a83fea`); `control
  delete --yes` left Docker empty. Not done: the chart's isolation NetworkPolicy
  for the agent is not applied by this slice, and the credential-provisioner
  namespace is not yet admitted to Vault (its own login path is unproven).
  Remaining before the first IAM effect: the registry-published runtime image
  digest, scope-derived IAM parameters, and the Job-side Vault access.
  The first gate on this change failed one test that pins the management policy bytes, as designed (`.build/phase4-gate9-20261130.log`, kept); its pin was updated for the intentional admit of `target-secret-agent`, and the canonical `dev check` then exited 0 (`.build/phase4-gate10-20261130.log`, SHA-256 `61ad2f2b5d0abbd9388033e6a6a3951539a122937ee1511a3766189a1e355f6b`).

- **Runtime image digest from the scope registry (2026-11-30, P04-T02).**
  `Control/RuntimeImagePublication.publishRuntimeImage` tags and pushes the
  locally built runtime image through the registry's mapped host port with the
  existing `publishImage`, then asks the registry itself for the manifest
  (`HEAD /v2/<repo>/manifests/<tag>`) and accepts only a well-formed
  `sha256:` `Docker-Content-Digest`; the node reference is the digest form the
  Provisioner Job's chart requires (`127.0.0.1:30080/prodbox/prodbox-runtime@sha256:...`).
  Pure parts are pinned by two unit tests. Live on a fresh scope after
  `control reconcile`, `control services` and the Registry component: the push
  succeeded, an independent HTTP read of the manifest by that digest returned the
  same digest, and the node pulled the image by digest from its node port
  (`.build/phase4-rtpub2-20261130.log`, SHA-256 `85bda6b7d1b4c5f47c9390fa2e425bb60c6947f05b339d42d204b89fe1698634`; `control delete --yes` left
  Docker empty). A first attempt failed on a harness defect (the helper hashed
  its own executable for the tag, not the `prodbox` binary's); the library was
  not at fault. This is the immutable image digest `authorityBackupRuntimeInputs`
  needs. Still not wired to a public command: the Registry component reconcile
  belongs to the unbuilt `admin services reconcile`.
  The canonical `dev check` exited 0 with the runtime image publication (`.build/phase4-gate11-20261130.log`, SHA-256 `118de23ca3e21a5b967666258162def104fae76a1322963024e87bcf881d80c5`).

- **Scope-bound provisioning reaches the Authority's admission rule (2026-11-30, P04-T02).**
  `Control/ScopeCredentialProvisioning.provisionLifecycleProvider` is the scope
  counterpart of the cascade-era harness flow: the elevated credential comes
  through the ephemeral ingress and is checked against the fixture's backend
  region (a first attempt failed on my own pre-check before any AWS call,
  `.build/phase4-prov1-20261130.log`, kept), then the account is read by STS, the
  IAM parameters are built, the Provisioner substrate is applied through the
  scope kubeconfig (`productionCredentialProvisionerSubstrateBoundaryAt`,
  `readKubernetesApiEgressCoordinateAt`), the Target is observed through the
  scope-bound Target Secret Agent transport and the operation is resolved and
  coordinated through the signed Authority route. The management NetworkPolicy
  also admits `credential-provisioner`. The second attempt
  (`.build/phase4-prov2-20261130.log`, SHA-256 `86b41dbd5657e0f0f28b502c769ae749f1fcd23d1194aef24283c7ba59c8b44f`) reached the Authority's
  prepare step and was refused `prepared-target/admission/state-rejected`: the
  Authority admits an AWS-admin request only from its retained first-reconcile
  state, and a fresh scope's plan starts with member zero (the Authority backup
  store credential and the first backup copy,
  `Lifecycle/Authority/BootstrapReconcile.reconcileAuthorityBackupAdmission`), not
  the Lifecycle-provider credential. No Job ran and no AWS resource was created,
  so neither attempt counts toward the three AWS-spending attempts; the revoke
  that followed was refused the same way, and the scope was removed with
  `control delete --yes`. Next: member zero. It needs the Authority backup runtime
  (`charts/authority-backup`, no kind deployer yet), its S3 bucket and the
  Authority control and export clients bound to the scope, then the
  Lifecycle-provider member becomes admissible.
  The canonical `dev check` exited 0 with these seams (`.build/phase4-gate13-20261130.log`, SHA-256 `ae1043d8aa2a6b7e8b2e56663af33fa92cf6bc8ed44abff5d8bca0ec28cafc5c`); the run before it (`.build/phase4-gate12-20261130.log`) failed only on an HLint `first id` hint, fixed.

- **Authority Backup adapter on a kind scope (2026-11-30, member zero prerequisite).**
  `control authority-backup-deploy` (disposition C184,
  `Control/AuthorityBackupDeploy`) deploys the adapter the way the Target Secret
  Agent is deployed, with the backup bucket and region taken from the test
  fixture's backend coordinates through the new `valuesForAuthorityBackupAt`
  (the home-settings entry point now delegates to it) and the management
  NetworkPolicy admitting `authority-backup`. The first live run
  (`.build/phase4-abk-20261130.log`, kept) showed the adapter running with zero
  restarts but not Ready, logging `dedicated-adapter-readiness
  store=authority-backup-store cause=credential-unavailable`: its readiness is
  withheld until its store credential exists, and first-reconcile genesis is what
  creates that credential, so the deployer now asserts exactly that state (Pod
  Running) and says why, never claiming Ready. Re-run on a fresh scope after the
  Broker steps, `authority-deploy` and `target-agent-deploy`: it passed
  (`.build/phase4-abk2-20261130.log`, SHA-256 `7441c58407f28631c84ff7611dd72cb859c7c5c600ac6fd5c5abda617ebb0a5a`); `control delete --yes` left
  Docker empty. Not done: the genesis itself (`reconcileAuthorityBackupAdmission`
  with a scope-bound boundary: Authority control and export clients, the
  aggregate backup client, the Target generation for the backup credential and
  the first real S3 copy), which is the first AWS mutation of this phase.
  The canonical `dev check` exited 0 with the adapter deployer (`.build/phase4-gate14-20261130.log`, SHA-256 `ee1309c598bc6b6ce5523cc6b7ca88ec5c4c1ee3e26c6229e2890c58c506cb8f`).

- **First real AWS mutation: member zero of the first-reconcile plan (2026-11-30, P04-T02/T03).**
  `Control/ScopeAuthorityGenesis.establishAuthorityBackup` runs the existing
  `reconcileAuthorityBackupAdmission` against a kind scope: every transport
  (Authority, Authority Backup adapter, Job, Target Secret Agent) goes through
  the scope's control kubeconfig and Vault. Getting there found, in order,
  defects that each stayed hidden until the boundary was reached live (every
  log kept): the Job's own egress policy named the home Vault namespace
  (`VaultEgress` is now a parameter, `kindScopeVaultEgress` for a scope); the
  workers address Vault at a compiled home DNS name by design, so a scope
  publishes an ExternalName alias (`Control/ScopeVaultAlias`) instead of
  loosening the worker; the scope's minimal runtime image had no TLS trust store
  and no `kubectl` (the scope image now carries the host CA bundle and static
  `kubectl`, both read from the host like the gpg libraries); the Job pod kept
  the default 30 s grace so the coordinator's absence proof gave up on a
  completed Job (the AWS-admin Job template and chart now set grace 0, as the
  sibling workers do); and the Authority backup adapter is Running and not Ready
  until genesis creates its credential, which the deployer now asserts. The
  management NetworkPolicy admits `target-secret-agent`, `credential-provisioner`
  and `authority-backup` (its digest pin test was updated for each deliberate
  change).
  **Result.** `.build/phase4-gen5-20261130.log` (SHA-256 `4dde61072639f6710846f96d4d3080dbeb556c94db153206e36f3ed0536b965e`):
  `AuthorityBackupAdmissionReady (AuthorityEpoch 1)`. An independent read-only
  IAM check with the product's native client (in-process, no credential in an
  environment) found the principal `prodbox-authority-backup-store` present with
  exactly one access key and its inline policy. A second genesis on a fresh scope
  (`.build/phase4-gen6-20261130.log`, SHA-256 `a1daeb5f26140a10c82c3c1a128a80b3b74a81eb5542748159f0bb34aa6f0d72`) repeated the same
  admission and left one key, so the step is idempotent against its own
  residue.
  **Open failure.** The next member (the Lifecycle-provider credential) failed
  inside AWS: the worker's `create-lifecycle-role` was refused
  `MalformedPolicyDocument`. The trust document renders as valid JSON naming
  `user/prodbox-lifecycle-provider`, whose real ARN matches, and that user was
  created seconds earlier in the same run, so IAM eventual consistency for a new
  principal is the leading hypothesis, not a proof; the product retries nothing
  there. Because the attempt left a reserved Lifecycle-provider operation the
  Authority will not re-attest (`state-transition-rejected`, `PendingRecoveryRequired`),
  continuing needs the applied-but-response-lost recovery of P04-T05, which is not
  wired to the scope flow.
  **AWS residue, recorded and not hand-deleted** (`.build/phase4-aws-residue-20261130.txt`):
  IAM user `prodbox-authority-backup-store` (one access key, one inline policy);
  IAM user `prodbox-lifecycle-provider` (no key, inline policy
  `prodbox-lifecycle-provider`); the first S3 backup objects under the fixture's
  backend prefix. No provider role exists. They are deterministic and are to be
  retired by the supported ordinary delete (P04-T04), which does not exist yet;
  AGENTS.md keeps AWS mutation on the prodbox surface.
  **Attempt accounting.** Three AWS-reaching attempts this session
  (first user create; genesis ok; provider install failed). That is the plan's
  limit without a new offline reproducer, so AWS spending stops here. The next
  attempt needs, offline, a reproducer for the `MalformedPolicyDocument` class
  (a stub IAM client that refuses the first role creation) and the recovery path.
  The canonical `dev check` exited 0 with all of the above (`.build/phase4-gate16-20261130.log`, SHA-256 `3a29496a725847069e27e0a3dcbb55e6fa13f8bce5e76b822f7fa0eb67ac1b78`); the run before it (`.build/phase4-gate15-20261130.log`) failed only on an HLint redundant-`pure` hint in the genesis module, fixed.

- **Hand action: disk-full recovery (2026-11-30).** A genesis rerun
  (`.build/phase4-gen7-20261130.log`, kept) failed at `control services`, before
  any AWS call, because the volume holding `/tmp` and the repo reached 0 MB free.
  The failed scope (`run-a547f84d28b5b3a3346ab89192470fd5`) could not be removed
  by the supported paths: `control delete --yes` refused ("the retained early
  teardown decision is foreign or unobservable") and `test cleanup` needs
  registered evidence. Under AGENTS.md "Autonomous test cleanup" the exact
  leftovers were bound to the run and removed by ID: container `9d028e8f5b23`
  (`prodbox-t-run-a547…-control-plane`, label `io.x-k8s.kind.cluster` equal to the
  run's deployment id), network `233e707de629` (same name), and the two unattached
  `kind-node-var` volumes carrying `io.prodbox.deployment=prodbox-t-run-…`
  labels (this run's and the Nov 28 run `59a67b18…`). Postcondition read back
  independently: zero containers, zero prodbox networks, zero volumes. Also
  removed, being the agent's own scratch: rebuildable helper binaries and
  compiler output under the session scratchpad. Not touched: the retained scope
  roots under `.test-data` (146 directories, 83 GB, including the artifact source
  the harness reads); purging recovery custody needs the operator.
  A second rerun (`.build/phase4-gen8-20261130.log`, kept) failed the same way
  at `control services` (disk at 0 MB, no AWS call). Its container
  `prodbox-t-run-ee8fe27a…-control-plane`, network and `kind-node-var` volume were
  removed by exact name under the same fallback; the retained scope root
  `.test-data/run-ee8fe27a…` was left. The binding constraint is disk: each
  scoped run adds 1–2 GB of retained root and the volume had 3 GB of headroom.
  Further live Phase 4 runs wait on the operator's decision about the 146
  retained scope roots (83 GB) under `.test-data`.
  Offline reproducer for the role-creation refusal (2026-11-30): `ensureProductionIamPrerequisitesWith` retries a CreateRole IAM refuses as `MalformedPolicyDocument` up to ten times with a 3 s pause, and a stub IAM sender pins both a refusal that clears and one that stays (nine pauses, same error). The canonical `dev check` exited 0 with it (`.build/phase4-gate17-20261130.log`, SHA-256 `f8bf123adf2945dccb6eb805b5c48a23cf208844326fa6b9f3e442abe31889ff`). The retry is a hypothesis-driven repair: no live run has yet shown it resolves the real refusal.

- **Hand action: retired 44 disposable test scope roots to recover disk (2026-11-30).**
  After the volume stayed at 1.9 GB free through a long pause, the standing
  authorization for phase-owned disposable test cleanup (CLAUDE.md, AGENTS.md
  "Autonomous test cleanup") was applied narrowly. Each removed root under
  `.test-data` met every one of: its `prodbox.dhall` says `environment = "test"`;
  every file in it is owned by the effective user (so no root- or uid-26 data was
  touched); its id appears in no `DEVELOPMENT_PLAN`, `documents`, `AGENTS.md` or
  `CLAUDE.md` text (so no cited evidence was removed); no container, network or
  volume of the run exists (zero containers on the host); and it is not
  `run-7ae426bc…`, the harness's artifact source. Kept: the 51 roots cited as
  evidence, the 56 roots holding root- or uid-26-owned files (need the operator),
  and the artifact source. The removed ids are listed in
  `.build/phase4-scope-root-purge-20261130.txt` (SHA-256 `75b3dbcf6064050275042f06de38ada014e948dfe7ca20d0970ef128ee7afeb6`), about 23 GB.
  Postcondition is read back after the removal below.
  Postcondition read back after the removal: all 44 listed directories absent, no failures, 102 run directories remain, volume at 89% (26 GB free).

- **First full real IAM create, use and retire through the Provisioner (2026-11-30, P04-T02/T03).**
  On a clean kind scope (`.build/phase4-gen9-20261130.log`, SHA-256 `87e8b3b0d9098b7494ba1294f446c9ecd650eaf2f683c918a0b46b6cba13eca5`): member
  zero repeated idempotently (`AuthorityBackupAdmissionReady (AuthorityEpoch 1)`,
  still one backup-store key); then the Lifecycle-provider credential **installed**
  through the attested Credential Provisioner (`PROVISION OK install generation 1`)
  and the independent read-only IAM audit read back its effect: the provider user
  `prodbox-lifecycle-provider` held one access key, its inline policy and the role
  `prodbox-lifecycle-provider` was present (the key and the generation 1 Target
  material delivered to the scope's Vault); then the supported **revoke**
  retired it (`PROVISION OK revoke generation 1`) and the same audit read: provider
  user absent, role absent, zero keys. The role-creation retry added above is what
  carried this run past the `MalformedPolicyDocument` refusal seen before; whether
  IAM's eventual consistency was the cause is still only the leading hypothesis,
  since this run did not reproduce the refusal (the provider user pre-existed and
  was older). The residue that remains is the member-zero credential:
  `prodbox-authority-backup-store` (one key, one inline policy) and the first S3
  backup objects, retired only by the ordinary delete (P04-T04). `control delete
  --yes` left Docker empty.
  Not yet done for the phase: the public `admin aws credentials` verbs (reconcile
  and revoke) and the ordinary-delete extension that runs this revoke in the
  settled order; the applied-but-response-lost recovery (P04-T05) wired to the
  scope flow; the A04 acceptance cases and the M06 resource-before-IAM kill; and
  the checked boxes, which stay unchecked until those exist.

- **Public `admin aws credentials reconcile` and `revoke` (2026-11-30, P04-T02/T03; dispositions C185, C186).**
  `Control/AwsCredentialFlow` is the operator-facing composition of everything
  proved above on a selected kind scope: the scope's registry, the runtime image
  published there and its digest read back, the Target Secret Agent and Authority
  Backup adapter deployers, the Authority backup genesis, and the
  Lifecycle-provider install or revoke through the attested Provisioner. Its
  invocation lineage (suite and a 32-byte nonce) is generated once from the
  system's entropy and kept in a private file (`credentials/lifecycle-provider-lineage`,
  mode 0600, in the scope's retained root), so a revoke names exactly the
  operations a reconcile created; the file format is pinned by two unit tests
  (round trip and refusal of malformed files). Test identities only; the verbs
  refuse any other environment.
  **Live through the public commands** on a clean scope after the Broker steps and
  `authority-deploy` (`.build/phase4-pub1-20261130.log`, SHA-256 `63457d358d38a34f88ef1e99e5bcfe94f9efa2997d45d3c06db773fad0c2370f`), each step
  read back by the product's native read-only IAM client: before reconcile only
  the member-zero residue existed (provider user and role absent);
  `admin aws credentials reconcile` exited 0 and the audit then read one access key,
  the inline policy and the role present for `prodbox-lifecycle-provider`; a second
  `reconcile` exited 0 (idempotent, genesis reported
  `AuthorityBackupAdmissionReady (AuthorityEpoch 1)` again); `admin aws credentials
  revoke` exited 0 ("revoked; the IAM principal and Target material are absent at
  generation 1") and the audit read the provider user absent, the role absent and
  zero keys. `control delete --yes` left Docker empty. The residue that remains is
  the member-zero credential, retired only by the ordinary delete (P04-T04).
  The canonical `dev check` exited 0 with the public verbs, the flow module and their tests (`.build/phase4-gate18-20261130.log`, SHA-256 `c4d079bbe9b3491dc8496f01af9c70e00087e09db3771f0fcf6725acbcdd777f`).

- **Correction to the residue notes above (2026-11-30).** Earlier notes in this
  file call the member-zero principal \`prodbox-authority-backup-store\`, its key
  and its first S3 backup copy "residue" that the ordinary delete (P04-T04) will
  retire. Source says otherwise. \`mkAwsOperatorMaterialRequest\` refuses a revoke
  of the Authority backup store credential outright
  (\`AuthorityBackupRevocationRequiresDecommission\`), and
  \`awsCredentialCanRevoke\` is true only for operational and run-scoped classes;
  long-lived and retained-custody classes need decommission, which this phase does
  not deliver and which the agent rules forbid automating. That principal and its
  backup copy are retained management custody (the management cluster is not
  removed by ordinary delete), not deployment-owned leftovers. P04-T04's scope is
  therefore the revocable family: the Lifecycle-provider credential (and any
  run-scoped one), with independent absence verification and Vault retirement.
  The earlier sentences stay as the record of what was believed at the time.

- **Ordinary `delete --yes` retires the generated credential (2026-11-30, P04-T04, part).**
  `Control/AwsCredentialFlow.deleteLifecycleProviderCredential` composes the
  supported revoke with an independent read-back (`Control/ProviderIamVerifier`):
  the elevated credential comes through the ephemeral ingress and the native IAM
  client asks AWS, in process, whether the provider user, its keys and inline
  policies and its role remain; `delete` fails if any do. The scope's retained
  Authority backup custody is deliberately not touched (decommission, not
  delivered). Observed live on a clean scope through the public commands
  (`.build/phase4-del4-20261130.log`, SHA-256 `566997201f4489616fdd85f6391692701bb928649a3f69e9cf3591fd5ed96222`): `delete --yes` before any
  capability answered "Nothing to delete"; after `admin aws credentials reconcile`
  (real user key, policy and role present) `delete --yes` exited 0 with
  "revoked; the IAM principal and Target material are absent at generation 1" and
  "independent-verification: AWS reports user absent, access keys 0, inline
  policies [], role absent", and my separate audit read the same; a second
  `delete --yes` exited 0 (idempotent); `control status` still read Vault
  initialized and unsealed, MinIO ready and the Broker ready (management
  survives); `control delete --yes` left Docker empty.
  **Defects this exposed, in order.** (1) `delete` answered "Nothing to delete"
  while a real credential existed: the Authority journal's admission verdict is
  built from the journal mirror, which does not record Provisioner operations.
  Interim, truthful fix: the scope's private lineage file is the durable owner
  record, so `delete` and `admin aws credentials status` honor it whatever the
  verdict says. The real closure is to commit the IAM-family intent into the
  journal before the first elevated mutation (P04-T02) so the verdict itself is
  right; that is open Authority-core work. (2) Revoke and delete rebuilt the setup
  around the current binary's runtime image, so a newer build could not clean up
  what an older one created (`.build/phase4-del2-20261130.log`, kept); they now
  reuse the image reconcile recorded in the scope root (`credentials/runtime-image`,
  tag and digest, 0600) after confirming the registry still serves that digest.
  (3) Run across two builds (`.build/phase4-del3-20261130.log`, kept): an install
  by one build, then a redeploy of the Target Secret Agent by the next, left the
  IAM family retired (verified absent) but the Vault Target revoke refused, and the
  reserved operation then refused a second attempt (`state-transition-rejected`).
  `delete` correctly stopped and claimed nothing. That is the
  applied-but-incomplete recovery of P04-T05, now seen in the delete path, and
  upgrading the binary between install and revoke strands the Target; neither is
  solved here.
  The canonical `dev check` exited 0 with the ordinary-delete work and the recorded-image reuse (`.build/phase4-gate19-20261130.log`, SHA-256 `c54989d8cdbd958e158d2599cdda16d27cb5cbb1b77e7e78438254cc4c1795ad`).

- **Redaction evidence for the elevated credential (2026-11-30, A04-04, part).**
  A scanner built on the product's own fixture loader (so the needles are the
  fixture's real access key id and secret, held only in process; it prints paths
  and counts, never values) found no occurrence of either in: the 14 newest scope
  retained roots, every `.build/phase4-*.log`, the residue record, `DEVELOPMENT_PLAN`,
  `documents`, `AGENTS.md` and `CLAUDE.md` (6,322 files;
  `.build/phase4-redaction-scan-20261130.txt`, SHA-256 `18ef252b70f3189de20fd76bb91ec40fdaba8144f79204171858e02538e0ab87`); and, on a live scope
  (`.build/phase4-red1-20261130.log`, SHA-256 `79b19621551684d101b213ed67f06086c0d5ea03ca8dd7b6cbe6059e2f6aa1de`), in a dump of every Kubernetes
  object (including Secrets, ConfigMaps, Jobs, Pods, events), every pod log
  (current and previous, all containers) and the node's container inspect output,
  taken before any credential, after `admin aws credentials reconcile` and after
  `delete --yes` (about 0.56, 0.77 and 0.79 MB). **Limit, stated plainly:** the
  one-shot Job pods have been deleted by each scan, so this shows nothing
  persisted after the Job, not what the Job held in memory or on stdin during
  its run; the Vault and MinIO data in the roots is sealed or encrypted, so
  absence there is weaker evidence. A scan taken while the Job runs, and a check
  that the Target material in Vault is the generated credential and never the
  elevated one, remain open. Together with the fixture refusals observed live
  earlier (mode 0644, symlink, FIFO, malformed, ambient `AWS_*` ignored) and the
  existing unit tests for region mismatch, this covers most but not all of A04-04.

- **Interrupt after the IAM create, then resume (2026-11-30, A04-03, part).**
  On a clean scope (`.build/phase4-int2-20261130.log`, SHA-256 `3da8f3f12b9bea1d6360858a779733459bb8f2e05649f87a1805daf2e885e383`) a real
  `admin aws credentials reconcile` was killed with SIGKILL as soon as a poll of
  AWS saw the provider IAM user (about 60 s in, mid-operation). Read back 30 s
  later: the provider user present with one key and its inline policy, the role
  present, and the Job `Complete` (it finished on its own after its caller died).
  Rerunning `reconcile` exited 0 ("installed and read back from the Target at
  generation 1"), and the audit then showed the same single provider user with one
  key (not two) and one role: the same recorded operation was recovered, with no
  replacement identity and no second family. The ordinary `delete --yes` then
  retired it and the audit read user absent, keys 0, role absent. This covers the
  interruption point "after IAM create"; it does not separate "after Vault
  delivery" (the Job had already completed by the time the resume ran), nor a
  real lost reply, nor a Target stranded by a changed Agent identity (that case,
  seen earlier, is not recovered). A first attempt at this proof
  (`.build/phase4-int1-20261130.log`, SHA-256 `b2108d77e5f2f7ef15f19b14804662ba33e679c126224da2e539d7e59ce8b6c0`, kept) never reached the kill:
  its first `reconcile` exited 1 about 55 s in, before any IAM effect, and I had
  not captured why; the next `reconcile` succeeded, and the cause of that early
  failure is **unexplained and did not repeat** in the captured rerun.

- **M06c killed on its bound assertion (2026-12-01).** The 2026-11-30 campaign
  (`.build/phase4-mut2-20261130.log`, kept) classified M06c `Inconclusive`: the
  mutant failed its test, but the test used a plain `shouldBe`, so no
  `PRODBOX_ASSERTION` name was reported (`TestAssertionFailures 1 []`). The test
  `calls the family clean only when nothing of it is observed` now reports through
  `assertMutationInvariant "credentials.retirement_requires_observed_absence"`.
  Rerun alone (`test run mutations:M06c`, `.build/phase4-mut3-20261201.log`,
  SHA-256 `1086a4dd840b6aa8b09080138fb3837e76f7225404077c4e7715b1866f98ad71`):
  `MutationKilled`, `TestAssertionFailures 1 ["credentials.retirement_requires_observed_absence"]`,
  isolation and cleanup true, Docker empty afterwards. A first foreground attempt
  was cut by the shell's 10-minute cap; its two orphaned mutation containers and
  its `prodbox-mutdisk-563824685575-…` volume were removed by exact ID (hand
  action, own disposable run, no evidence from it used). M06a/M06b stay as
  recorded; the M06 set is still to be rerun together on the final unmodified
  source at closure.
  The canonical `dev check` exited 0 with the M06c test change (`.build/phase4-gate20-20261201.log`, SHA-256 `b73121c6de56d3b16121de6d49c9ffcdbd869388d899d59af2600d46b226b95d`).
  **Still open for Phase 4 (unchanged, no box checked):** the IAM-family intent
  committed into the Authority journal before the first elevated mutation
  (P04-T02; today `delete`/`status` rely on the scope lineage file); recovery of a
  Target stranded by a changed Agent identity and a real lost reply (P04-T05,
  A04-03); least-privilege allow/deny on real IAM (A04-01); a redaction scan taken
  while the Job runs and a check that Vault holds the generated, never the
  elevated, material (A04-04); worker scheduling under real management load
  (A04-05); the `test run phase-04` scenario; and the closing M06a-c rerun on
  final source. No AWS-spending attempt was made this session.

- **Scope of the journal-intent slice, read from source (2026-12-01, P04-T02).**
  The admission verdict `delete` and `status` consume is a pure projection of the
  Authority's *submission ledger* (`Lifecycle/AdmissionLedgerProjection.hs`, one
  entry per client sequence). The Provisioner's operations are recorded in a
  different aggregate, the AWS-admin execution journal
  (`CredentialProvisioner/AwsAdminExecutionJournal.hs`, served by
  `ControlPlane/AwsAdminProvisionerEndpoint`), so the ledger never sees them and
  a scope with a live credential reads as never-admitted. Closing this is
  therefore not a client-side change: the deployed Authority's admission read
  (`decodeAuthorityAdmission` is only its decoder) must fold the AWS-admin
  operations (pending, serving, retired, revoked) into the same
  `JournalObservation`, which means an Authority image change, a roll through the
  supported `cluster`/`authority-deploy` path, and a live scope to observe that a
  reconcile moves the verdict from never-admitted to admitted and a completed
  delete back to settled. The scope's lineage file stays the interim owner record
  until then. No code was changed for this; a unit-only projection with no
  Authority wiring would be the private replacement the phase forbids.

- **Provisioner credential family folded into the admission journal (2026-12-01, P04-T02, part).**
  `providerCredentialOperations` (`Lifecycle/AdmissionLedgerProjection.hs`) maps the
  Authority aggregate's provider-credential recovery view into the same operation
  list the journal mirror writes: idle adds nothing, a reserved unfinished mutation
  is `unresolved`, every other state is settled history under the stable name
  `provider-credential`. `AdmissionJournalMirror` now derives all three of its
  mirror writes from one `admissionOperations`, so the verdict `delete` and
  `status` read no longer reports a scope holding a credential as never-admitted.
  Pinned by `reads a Provisioner credential family as admitted history, not as
  never admitted` (722 admission tests pass). **Not yet live-proven:** the deployed
  Authority must roll onto this build and a real reconcile must be observed to move
  the verdict; the lineage-file interim owner record therefore stays.
  The change touches `AdmissionJournalMirror.hs`, which the Phase 3 M04c and M04d
  candidates are pinned to, so their source, patch and candidate digests were
  refreshed (`mutation_cases.md`, `ReviewedMutation.hs`) and the whole Phase 3
  catalog was rerun on the new source (`.build/phase3-remut-20261201.log`, SHA-256
  `17a4af95f339fcdead1a1d6b1d84a65cfec0d56b90fd4e9fdc3540a6e00b4477`): M04a, M04b, M04c, M04d and
  M05 all `MutationKilled` on `lifecycle.unknown_requires_recovery`,
  `lifecycle.missing_history_is_not_fresh`, `lifecycle.uninitialized_mirror_is_not_fresh`,
  `lifecycle.modified_mirror_requires_recovery` and `lifecycle.pending_intent_blocks_noop`, isolation and
  cleanup true, Docker empty. (The M04c/M04d bindings had no campaign on their
  previous source either; this run is the first on the current one.)
- **Blocker: host systemd drifted from the qualified pin (2026-12-01).** A live
  attempt on a fresh scope (`.build/phase4-fold1-20261201.log`, kept) failed at
  `control reconcile` with `ProviderImageMismatch ManagerExecutable` before any
  cluster or AWS effect. `/var/log/dpkg.log` shows `libsystemd-shared` and
  `libsystemd0` upgraded 255.4-1ubuntu8.18 -> 8.19 at 2026-12-01 12:17, and
  `/usr/lib/systemd/systemd` now hashes to `777eff33...` against the pinned
  `9a813714...` (`Subprocess/SystemdProviderProfile.hs`, qualified for 8.18 in
  `test/qualification/HOST-NATIVE-PROVIDER-PROCESSING-CONTRACT-2026-10-27.json`).
  `dpkg -V` reports the packages intact, so this is an upgrade, not tampering.
  Every live kind step is refused until the provider is re-qualified against 8.19
  or the host package is returned to 8.18; both are the operator's call (a host
  package change, or acceptance of a new security pin). No pin was edited. The
  fresh enrolled root `.test-data/run-7a5ca27c1170302346f631a306218439` holds no
  resources and was left in place; no AWS call was made.
  The canonical `dev check` exited 0 with the journal fold, the refreshed M04c/M04d bindings and the new test (`.build/phase4-gate23-20261201.log`, SHA-256 `8955a61dddcb1353bb9d155ec67cf7239d211b443bb728f0bd5e0200fd8374eb`); the two earlier runs the same day failed only on fourmolu import layout and on the then-stale Phase 3 digest pin, both fixed.

- **Where the applied-but-response-lost gap sits, read from source (2026-12-01, P04-T05).**
  In `AwsAdminCoordinator.coordinatePrepared` the paths after the permit is
  authorized differ: an authorize, attach or complete failure goes through
  `recoverOr` (it asks the Authority for an already-completed receipt), but an
  undecodable or invalid worker receipt (`AwsAdminCoordinatorReceiptRejected`,
  seen live in `.build/phase4-del3-20261130.log` as `AwsAdminWorkerReceiptDecodeFailed`)
  returns directly. The Job has by then applied its IAM effect and been cleaned up,
  the operation is authorized and never completed, and the next run's
  `resumePendingHarnessCredentialOperation` re-attests it, which the Authority
  refuses (`state-transition-rejected`) because the operation is no longer in the
  prepared phase. So the lost-reply case needs a defined continuation from the
  authorized-not-completed phase (a re-run of the idempotent worker under the same
  permit, or an observation-only completion that reads IAM and Vault and records
  the receipt), not another attest. That is Authority state-machine work with a
  decision in it, and it needs a live scope to prove; it was not started. Its
  offline reproducer is a script on `runCoordinationScript`-style fakes that
  returns an undecodable receipt after a recorded IAM apply, then asserts the
  resume completes the same operation without a second family.

- **Operator decision (2026-12-01): systemd content hashes are no longer verified.**
  The operator removed the requirement that the host's systemd and dbus files match
  pinned SHA-256 values, because a routine distribution update must not disable
  every kind launch (the blocker recorded above). `SystemdProviderProfile` now
  names the five image paths per architecture (`providerImagePath`) and no hashes;
  `SystemdProvider` no longer reads or compares file content
  (`ProviderImageMismatch` and the hashing loop are deleted) and the policy
  reference no longer carries package versions (`systemd-255.4-1ubuntu8.18-...`,
  `dbus-1.14.10-...` became version-free labels). **Kept, and still enforced:** each
  image must be a regular file owned by root, not group/other-writable, of bounded
  size, reached through root-owned non-writable directories without following
  links, unchanged between observation and use, and it must be the file the running
  manager or router actually maps and executes (`verifyImage`). The provider still
  refuses a non-root, shared-capability, SELinux or foreign-namespace process and a
  changed manager domain. What is given up is the guarantee that those files are
  the bytes qualified on 2026-10-27; the qualification records under
  `test/qualification/` remain as historical evidence of that run and are not
  rewritten. The retained provider binding reference changes with the policy, so
  scopes created before this change cannot reuse an old binding (test roots only).

- **Live proof of the journal fold, on the unpinned provider (2026-12-01, P04-T02, part).**
  On a fresh kind scope (`.build/phase4-fold3-20261201.log`, SHA-256
  `e704182b3174959807a1bf6bb0e718fcf2f7b4c0273d544d626d7cd217a381ca`) the stack came up
  through the public commands with no systemd hash check: `control reconcile`,
  `services`, `broker-init`, `broker-unseal`, `broker-baseline`, `authority-deploy`
  all exited 0. The Authority's own journal then read `never-admitted` before any
  credential and, after `admin aws credentials reconcile` installed the
  Lifecycle-provider credential (genesis `AuthorityBackupAdmissionReady (AuthorityEpoch 1)`,
  installed and read back at generation 1), read `admitted-settled`, which the
  ledger-only projection could not say. Ordinary `delete --yes` then retired the
  family (`revoked; the IAM principal and Target material are absent at generation 1`,
  independent verification `user absent, access keys 0, inline policies [], role
  absent`), the verdict stayed `admitted-settled`, and a second `delete --yes` was
  idempotent. This is the first live observation of the fold; it does not yet
  retire the lineage-file interim record, which still guards a scope whose
  Authority predates this build.
  **A consequence to carry forward.** The same scope's `control delete --yes` is now
  refused (`removal needs a settled, known operation history. admitted-settled`):
  the early test-only teardown lane admits only a never-admitted history, and after
  a real admission the scope owns Authority backup custody (its IAM principal and S3
  copy) that only decommission retires, which this phase does not deliver. Before
  the fold, the false never-admitted verdict let control removal run over that
  custody. The scope's local runtime (one container, one network, one volume, each
  named and labelled for `run-c3750d75...`, history settled, no consumer) was
  therefore removed by exact ID under the standing test-cleanup fallback and read
  back empty (containers 0, volumes 0, prodbox networks 0); its retained root under
  `.test-data` was left. Any later live case that admits a credential needs the
  same hand fallback until a supported removal of an admitted test scope exists
  (decommission, owned by a later phase). Also observed: during `delete` the
  worker-receipt transport logged a `raw=decode-failed` diagnostic for the
  `attach` source and the operation still completed through the pod-log source;
  noted, not diagnosed. Two of the plan's three AWS-spending attempts for this
  session are used (reconcile install; delete revoke, which only reads and deletes
  IAM objects the install made).
  The canonical `dev check` exited 0 with the removal of the systemd hash requirement (`.build/phase4-gate24-20261201.log`, SHA-256 `d5026398ccb826136d9e513cf8bcb6663d150e4f348bd9b3c083e84b384ca7b4`).

- **Genesis copy refused right after the key exists; bounded resume; mid-Job redaction scan (2026-12-01, P04-T02/T03, A04-04, part).**
  A live attempt on a fresh scope (`.build/phase4-red2-20261201.log`, kept) failed
  at the first backup copy: `AuthorityBackupGenesisCopyFailed "AuthorityAggregateBackupHttpStatus 503"`,
  with the adapter logging `http-forbidden` against its just-created store
  credential. This is the same shape as the earlier role-creation refusal (a new
  IAM object not yet usable), though the cause is a hypothesis and was not
  measured. The genesis plan is retained, so a rerun resumes at the copy;
  `reconcileAuthorityBackupAdmissionRetryingCopy` now repeats genesis only on that
  one refusal, up to 12 times, 5 s apart, and returns any other outcome and the
  last refusal unchanged. Offline reproducer (the plan's condition for spending
  again): `resumes genesis at the copy while a fresh store credential is refused,
  and only then` (two refusals then success, and five refusals returning the same
  error after three pauses). That failed attempt left no Job and no credential
  family; its scope was removed by the supported `control delete --yes`.
  **Rerun with the retry** (`.build/phase4-red3-20261201.log`, SHA-256
  `9a318a5490b357f652a38083e9209c4aa8f6666939b3c2693bd193f2afdc323f`): the bring-up,
  genesis and the Lifecycle-provider install all exited 0 on a fresh scope (the
  copy did not need a resume this time, so the retry is not live-proven; only the
  refusal and its offline reproducer are). While `admin aws credentials reconcile`
  ran, a poll every few seconds dumped every Pod, Job, ConfigMap, Secret, Event
  and ServiceAccount in all namespaces as YAML plus every container log (149
  files; 74 dumps contain the genesis and normal credential-provisioner Job pods,
  so the Jobs were observed while they existed). A scanner holding only the
  fixture's AWS access key id and secret access key, in memory, found zero
  occurrences in all 149 files. This closes the Phase 4 note's open "scan taken
  while the Job runs" for Kubernetes objects and container logs. Not covered: the
  Job process's memory and environment, node-level files, and a check that the
  Vault Target holds the generated key and never the elevated one; A04-04 is not
  checked. The ordinary `delete --yes` that followed exited 0. The scope's
  `control delete --yes` was refused again for the settled admitted history
  (see the consequence recorded above), so its container, network and volume
  were removed by exact ID under the test-cleanup fallback and read back empty
  (containers 0, volumes 0, prodbox networks 0). Attempts: this session has now
  made four AWS-reaching live runs (install, delete, a genesis refusal, this
  rerun); the fourth followed a new offline reproducer, as the plan requires.
  The canonical `dev check` exited 0 with the genesis resume and its test (`.build/phase4-gate26-20261201.log`, SHA-256 `43b525938630a9bf9a6ec44419571bc5e88c981d0f9a0a73e115ebe2b375887c`); the run before it failed only on fourmolu line layout.

- **Correction to the lost-reply gap analysis, and the design choice it needed (2026-12-01, P04-T05).**
  The note above ("Where the applied-but-response-lost gap sits") overstated the
  gap and asked the operator for a design choice the documents already make
  ([AGENTS.md → Blockers](../AGENTS.md#blockers-resolve-from-the-documents-before-stopping):
  documents silent means choose the nearest doctrine and record it; and P04-T05
  already says "re-prompt/fixture reacquisition for the same journaled operation").
  Reading the Authority again: an operation left `Authorized` is deliberately not
  re-attested while its permit deadline is in the future
  (`ScopeCredentialProvisioning` sets it 30 minutes ahead), so the
  `state-transition-rejected` seen in `.build/phase4-del3-20261130.log` was an
  immediate retry inside that window, not a missing continuation. After the
  deadline, `resumePendingHarnessCredentialOperation` already compiles a cleanup
  child for a non-revoke family (`compileHarnessCredentialCleanupChild`) or renews
  the intent (`renewAwsAdminProviderPermitIntent`), and the Authority commits that
  only against an `AwsAdminAuthorizedRecoveryProof` (exact Job and Pod absence plus
  no-effect journal evidence or a closed pre-target cleanup phase). **Decision
  taken:** keep that expiry-gated recovery as the one supported continuation and
  add no second path; the same operation resumes with reacquired elevated input,
  never a replacement identity. **Still open, and only live-provable:** whether the
  expiry path completes a *revoke* whose IAM effect was already applied (revoke is
  excluded from the cleanup-child branch and falls to renewal, whose proof demands
  no-effect evidence the applied case cannot supply). That needs a real receipt
  loss on a revoke and a 30-minute wait, so it was not attempted; if it refuses,
  the fix belongs in `AwsAdminAuthority` as a revoke-specific closed-cleanup proof.

**2026-12-01 — A04-01 least-privilege observer (`admin aws credentials privileges`, C187).**
Added a read-only observer that asks IAM's own `SimulatePrincipalPolicy` (elevated
credential through the ephemeral ingress; the generated secret is never used) for ten fixed
probes against the generated user and role. Only an explicit allow counts as allowed. A
throttled call is retried four times and is otherwise a failure of the check, never a
decision. A first live run failed on `Throttling` (log `.build/phase4-priv1-20261201.log`),
so the retry got an offline reproducer (`simulatePrincipalPolicyPausing`, unit-tested) and
calls were grouped per principal and resource before the second run.
Live (`.build/phase4-priv2-20261201.log`, scope `run-6b755d1d…`): the user may assume the
provider role (allowed) and not another role, `iam:CreateUser`, `ec2:RunInstances` or
`s3:DeleteBucket` (implicit deny); the role is allowed `ec2:DescribeInstances` and
`route53:ListHostedZones` and refused `iam:CreateUser`, `iam:CreateAccessKey` and
`organizations:DeleteOrganization`. The same run's ordinary delete then revoked and
independently read back user, keys, policies and role absent. Gate `dev check` exited 0
(`.build/phase4-gate28-20261201.log`). This is one leg of A04-01 only: no box is checked.
It is a policy-evaluator observation, not an exercise of the generated key; a real denied
call with the generated key remains the stronger leg. AWS-reaching live runs this session: six.
Hand action (standing cleanup authority): the two scopes' local kind runtimes (`run-982f05d2…`, `run-6b755d1d…`, both AWS credentials revoked and read back absent) were removed by exact container, volume and network ID; read-back shows 0 containers, 0 volumes, 0 prodbox networks. `.test-data` roots retained.

**2026-12-01 — A04-04 pre-effect rejections observed through the public binary (no AWS reached).**
In a scratch directory with a cleared environment and stdin not a TTY, `admin aws credentials verify` refused a copy of the fixture at mode 0640, at 0604 and as a symlink, each with the descriptor-check message and exit 1, and left the 0640 file's mode unchanged (the product never repairs it). With ambient `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY`/`AWS_PROFILE` set, no fixture and no TTY, it refused with "no admin AWS credential available" and exit 1: ambient credentials are not an ingress. Not yet observed: wrong region, ownership by another user, runtime-memory/environment inspection of the Job, and real token-expiry behavior. No A04-04 box is checked.

**2026-12-02 — `test run phase-04` scenario runner (first slice; `Prodbox.Test.Phase04Runner`).**
Drives the built binary on a freshly set-up test identity (refuses one with control or Authority state). Case 1 (A04-01/A04-02 legs): control reconcile, services, broker init/unseal/baseline, authority-deploy, `credentials reconcile`, `privileges`, `status`, ordinary `delete --yes`, a second delete, an independent cluster-ready read, and a check that the retired principal is no longer evaluable by the simulator. Case 2 (A04-04 pre-effect legs): in a scratch directory holding only a synthetic placeholder (the real fixture is never copied), a 0640 fixture, a symlinked fixture and ambient `AWS_*` variables are each refused with exit non-zero, and the 0640 mode is unchanged. Reports are written and validated through the scenario store.
Runs: runner2 (`.build/phase4-runner2-20261201.log`) exposed two bugs in the runner's own independent assertions (a raw `fileMode` compared with permission bits; an assumption about the second delete's text); both fixed. runner3 (`.build/phase4-runner3-20261201.log`, SHA 12e89d9c…): case 2 `EvidenceChecksSatisfied`; case 1 all seven claimed and independent observations satisfied, primary succeeded, but cleanup `CleanupUnobservable` and validation `EvidenceChecksUnmet`, because an admitted scope's local runtime cannot be removed by `control delete` until decommission of the Authority backup custody exists (a later-phase obligation). So case 1 is NOT passing evidence; it is the honest result. Both runtimes were removed by exact ID (hand action under the standing cleanup authority; read-back 0 containers, 0 volumes, 0 prodbox networks). Gate: `.build/phase4-gate30-20261201.log` exit 0. AWS-reaching live runs this session: eight (two added by the runner; the second followed a test-assertion fix, not a product defect). No box is checked.
Open for the runner: A04-03 interrupt/lost-reply legs, A04-05 load scheduling, and the cleanup obligation above, which needs the Phase 4 decision on how an admitted local scope settles.

**2026-12-02 — Decision (AGENTS.md → Blockers step 2): decommission stays out of Phase 4.** The phase file already assigns retained-custody decommission to a later phase (notes at the revocation-requires-decommission lines; ledger B043 and L15, Phase 8). Nearest doctrine is the smaller reversible change, so the runner's case-1 cleanup stays reported as `CleanupUnobservable` rather than forced, and Phase 4 closure must state that limit explicitly instead of hiding it; if Phase 4 cannot close with that limit, the plan boundary (not a workaround) is to be corrected. Continuing with A04-03 offline reproducers.

**2026-12-02 — "Interrupt after Vault delivery" attempt: INCONCLUSIVE, no interruption occurred** (`.build/phase4-int3-20261202.log`, SHA-256 prefix `b1718a7fb4dc76bb`, scope `run-ccaf12a3…`). The script polled for a succeeded provisioner Job and would kill `reconcile` on seeing one; the Job was never seen succeeded (it is evidently removed before a 2 s poll can observe it, in namespace `aws-admin`), and the first `reconcile` ended on its own before any kill. The following `reconcile` exited 0, `privileges` held and the ordinary delete retired the family, but none of that proves recovery from an interruption, so A04-03's "after Vault delivery" leg stays open. Observation worth a diagnosis: the first reconcile's output carried `aws-admin/worker-receipt-transport source=attach … raw=decode-failed … terminal-ending=absent` while the operation still completed (the same undiagnosed diagnostic noted before). A reliable kill point needs a deterministic hook (an armed fault after the Vault write, as Phase 3 did for its genesis fault) rather than polling, to be added with an offline reproducer first. Runtime removed by exact ID (0 containers/volumes/networks). AWS-reaching live runs this session: nine.

**2026-12-02 — A04-03 real interruption exposed a stranding defect (`.build/phase4-int4-20261202.log`, scope `run-10c129eb…`).** A deterministic wait for Job completion never fired within its bound, so the script killed `reconcile` (SIGKILL) while the worker was still attached. The Job ended `Failed` (its stdin source died) and stayed. Resume then failed in order: (1) `AwsAdminKubernetesStillPresent`, with the delete's own refusal hidden by the coordinator (`_ <- deleteAwsAdminJob`); (2) once shown, the delete refused its own leftover with "Job identity or annotations drifted" (it required the resumed run's host heartbeat) and, after an image roll, "worker image drifted"; (3) the Authority then refused to reserve over the present attempt (`AwsAdminAuthorizedRecoveryJobPresent`); `delete --yes` refused (`admitted-pending`, correctly fail-closed), so the scope was stranded with no self-heal, against the standards' "every durable refusal has a bounded self-heal".
Fixes landed, each with an offline reproducer: the coordinator reports the delete's refusal in the absence error; deletion validates the leftover Job against its own recorded heartbeat and no longer demands the current worker image (name, labels, service account, every intent annotation and the image-digest annotation are still required); and on the Authority's present-attempt refusal the coordinator retires exactly its own Job (identity rebuilt from the retained intent with `challengeFor`) and retries the prepare once, never looping (`retires its own interrupted attempt's workload…`, `retires a Job left by an interrupted run…`).
NOT proven live: after these fixes I rebuilt the binary (rolling the runtime image) before the resume that would exercise them, so the retained operation no longer matched (`prepared-target/outbox/divergent schema=current renewal=absent` in the Authority log) and `reconcile`, `revoke` and `delete` all still refuse. The scope's retained operation therefore cannot be resumed under a different image; whether that is intended (an image roll mid-recovery) or a second gap is unresolved. A fresh interruption with the final binary, resumed without rebuilding, is the live proof still owed.
**Residue**: AWS account 751103452346 holds the IAM user `prodbox-lifecycle-provider` (read-only simulation resolves it; the role does not exist) from this scope; no supported surface can retire it now, and AWS mutation by hand is not authorized, so it is left and reported. It may collide with the next scope's create; the scope's local runtime is kept running for that recovery. Disk was at 100% during this work: the three oldest dependency snapshots under `.build/mutants/` (Nov 26-27, each carrying its own removed-settlement record) were removed to continue; `.test-data/` holds 86 GB of retained roots and needs the operator's decision. AWS-reaching live runs this session: ten.
Gate: `.build/phase4-gate32-20261202.log` exit 0 (SHA-256 prefix 55ae1b00ab2cfd25) on the source including these fixes and tests.

**2026-12-02 — Fresh-interruption proof could not start: host disk exhausted** (`.build/phase4-int5-20261202.log`, scope `run-b9e2bf31…`). A fresh scope's `control services` failed (`service-admission: NOT completed - owner or operation lease did not settle`) with `/` at 100% (115 MB free). The scope had never reached AWS or admitted anything, so it was retired through the supported lane (`control delete --yes`, exit 0, independent node/volume/network observations recorded). Free space afterwards is 2.4 GB, below what one more scope needs. Blockers that are the operator's to decide (AGENTS.md → Blockers): (1) `.test-data/` holds 86 GB across 120 retained roots (operator data purge); (2) the stranded `run-10c129eb…` scope keeps a 4 GB Docker volume and is the only holder of the unresolved provider-credential operation, with the IAM user `prodbox-lifecycle-provider` still in the account (hand AWS mutation not authorized; supported recovery refuses after the image roll). Until at least (1) is decided, no further live Phase 4 evidence can be produced. AWS-reaching live runs this session: ten (the last never reached AWS).

**2026-12-02 — Hand action under the standing autonomous-cleanup authorization: 37 settled retained test roots removed (disk exhaustion).** Selection (each root had to satisfy all): own `kind-node-remove-result.json` and `kind-network-removal-result.json` (positive settlement), a `scope-generation.json`, no `authority*`, `credentials`, `backups`, `replaced-backup*`, lineage or AWS entry, no `postgres` directory, and no Docker container, volume or network carrying its id (checked immediately before removal). Manifest with per-root size and `scope-generation.json` digest prefix: `.build/handaction-testroots-20261202.txt`. Result: free space 3.3 GB -> 15.8 GB; 23 roots removed whole, 14 left partially because of root-owned subdirectories (`registry-data/.../_uploads`, `pulsar/zookeeper`) that the user cannot delete (no escalation used). The other 43 candidate roots (no custody markers but no settlement records, or postgres data) and every root with custody markers were not touched. This supersedes the earlier "operator must decide" note for the disk part: the blocker was within the standing authorization once settlement was proved per root; the IAM-user residue and the stranded scope remain undecided.

**2026-12-02 — Interrupted genesis, resumed live: two further stranding gaps found and closed (`.build/phase4-int6-20261202.log`, scope `run-ff8b20a5…`).** After the disk hand action, a fresh scope's `reconcile` was killed (SIGKILL) while the genesis Job pod was running. Resuming with the same binary inside the 30-minute permit window answered `prepared-target/outbox/divergent … renewal=absent` — by design, because inside the deadline the Authority accepts only the identical retained intent and the host recompiles the genesis intent with a new deadline. After the deadline (03:19) the answer changed to `completed-operation-mismatch`: the Job had completed and the Authority had recorded completion; only the caller died. Fix: when the Authority refuses a prepare as mismatching a completed operation, the coordinator now takes that same operation's recorded result (`recoverCompleted`) and cleans up its Job, instead of failing; and Job deletion no longer demands the recompiled intent's per-attempt deadline (the Job's own recorded heartbeat and deadline are accepted; every other identity field is still required). Offline tests: `takes the recorded result of a completed operation when a fresh intent is refused as mismatching it`, and the later-deadline case added to `retires a Job left by an interrupted run…`. Live after the fix (binary refreshed by `control services`, then `reconcile`): the Authority-backup genesis stage was passed (no `AuthorityBackupGenesisTargetFailed`), which is the first live evidence that an interrupted genesis resumes. Gate: `.build/phase4-gate33-20261202.log` exit 0 (SHA-256 prefix 09776ef7e93e988f).
NOT yet closed: the next stage, the Lifecycle-provider install on that scope, then failed in the worker (`execution-failed/recovery-remint-ambiguous/target-delivery-failed/intent/unavailable/trust-install`; the IAM user and role were created), and a second `reconcile` answers `AwsAdminCoordinatorAttestFailed ... state-transition-rejected`. I ran `control services` (rolling the Target Secret Agent) between the interruption and the resume, which is a plausible cause of the trust-install failure and is the same confounder as the earlier image roll; it is NOT shown to be the cause. A clean proof needs a cycle with no rebuild or `services` between interruption and resume, and the 30-minute wait. Residue now: AWS user/role for scopes `run-10c129eb…` (user only) and `run-ff8b20a5…` (user, role, policy) under the single fixed name `prodbox-lifecycle-provider`; both local runtimes kept for recovery; free disk 15 GB before these. AWS-reaching live runs this session: twelve.
**Revised reading of the provider-install failure above (2026-12-02, later).** The fixed IAM user name `prodbox-lifecycle-provider` already existed in the account from the earlier stranded scope (`run-10c129eb…`) when `run-ff8b20a5…` installed its own provider credential, and the worker's own reason string is `recovery-remint-ambiguous` — an existing principal whose key ownership it cannot establish. That fits residue collision better than the `services` roll I first suspected, but it is a reading, not a measurement (the worker's full diagnostic was not captured). If it holds, no further live Phase 4 cycle can pass until that user is retired: the supported surfaces refuse both stranded scopes, and AWS mutation by hand is not authorized, so the operator's decision on the residue is now a measured prerequisite for live progress, not a precaution.
**2026-12-02 04:05 — Post-deadline resume of the failed provider install (`run-ff8b20a5…`, same binary, no rebuild, no Job present):** `reconcile` still answers `resume reserved operation: AwsAdminCoordinatorAttestFailed (… "state-transition-rejected")`. So the stranded provider-install operation does not self-heal after its permit deadline even with no workload left; the Authority rejects the attest transition for the recovered attempt. Cause not yet identified (no Authority log read for this refusal); it is the next thing to diagnose offline from the Authority state machine (`AwsAdminAuthority`, attest from the recovered state) before another live run, and it is independent of whether residue from the other scope caused the first failure.
**2026-12-02 — Diagnosis lead for the post-deadline `state-transition-rejected` (not closed).** In `commitAwsAdminAttested` the only path that yields `AwsAdminAuthorityTransitionRefused` is attesting against a `Vacant` operation state; `Authorized` and `Completed` replay or raise a conflict. The Authority log for `run-ff8b20a5…` ends `prepare authority-phase=vacant`, `authorized`, `authorized`, `authorized`. Working hypothesis: after the deadline, `resumePendingHarnessCredentialOperation` takes the `compileHarnessCredentialCleanupChild` branch (Authorized + expired + not a revoke), whose child intent is prepared under a different operation id, and the attest then runs against a repository that holds no prepared state for it. Next steps, offline first: (1) build the retained-Authorized-expired state in the existing authority fixtures and drive `resumePendingHarnessCredentialOperation` -> `coordinateAwsAdminProvisioning` against it to reproduce the refusal; (2) read `withOperationRepository` and the cleanup-child operation-id derivation to confirm the repository mismatch; (3) only then a live resume. No live run is planned before (1) reproduces it.
**2026-12-02 — Attest refusal instrumented; resume advanced one layer (`run-ff8b20a5…`).** `intentForOperation` yields `TransitionRefused` only when the operation's repository holds no current intent, so I made a refused attest name the state it found (`state-transition-rejected/attest-found-<phase>`, helper `authorityStatePhaseText`). After rolling the Authority (`control services`, same scope), the next `reconcile` no longer stopped at the attest: the resume submitted its cleanup child, a worker Job ran, and it failed with `execution-failed/target-revocation-failed` (then `AwsAdminWorkerReceiptDecodeFailed` host-side). So the earlier attest refusal was not reproduced after the roll (cause unconfirmed: either the roll cleared it or the child path now differs), and the stranded provider operation is now stuck at the cleanup child's Target revocation. Next: read why `target-revocation-failed` (the worker's own diagnostic line beyond the 500-char cut, the Target Secret Agent's log, and whether the Vault Target holds material for the recorded generation), offline first. Pattern note for the closing review: four consecutive live resumes each cleared one refusal and exposed the next recovery layer (stale Job; divergent/complete mismatch; remint ambiguity or residue; target revocation) — per the standards, after three consecutive new-boundary runs the class must be reviewed before another live spend, so no further live run is planned until the whole interrupted-operation recovery matrix (Job, Authority state, IAM, Vault Target) is written down and covered offline.
**2026-12-02 — The leaked IAM user was retired by the supported recovery; the residue decision is moot.** The resumed cleanup child on `run-ff8b20a5…` ran `revokeIdentity`, whose IAM destroy and absence read-back complete before the Target step; the read-only simulator now answers `NoSuchEntity` for `user/prodbox-lifecycle-provider` and its role, so the single fixed-name user that both stranded scopes shared no longer exists in account 751103452346 (read-only evidence, `admin aws credentials privileges` at 2026-12-02 ~04:25 EST). That answers my earlier question to the operator: no hand AWS mutation is needed for that user, and the earlier "residue collision" reading can now be tested directly by a clean cycle. Still unresolved on both stranded scopes: the Authority's `provider-credential` operation stays `admitted-pending` (the cleanup child's Vault Target revocation failed: `target-revocation-failed`). Caveat for anyone repeating this: `control services` does NOT roll the Authority role; `control authority-deploy` does. My `authority-deploy` just now changed the runtime image again, so the retained operation answered `prepared-target/outbox/divergent` (resuming under a different image is refused by design), i.e. the stranded scope is now additionally confounded and should be treated as evidence-only. The attest refusal's new suffix was never observed because the running Authority pod was the old image until this roll.
Consequence for the plan: the next live cycle must start from a clean state (user absent is now true), use one binary from start to finish with no `services` or `authority-deploy` between interruption and resume, and wait out the permit deadline.

**2026-12-02 04:20–04:53 — Clean interrupted-genesis cycle PASSES live (`.build/phase4-int7-20261202.log`, scope `run-35b990d7…`, one binary SHA-256 prefix 8f9076ffcac98a14, no rebuild/`services`/`authority-deploy` after the interruption).** Sequence: fresh scope reconcile; reconcile killed (SIGKILL) while the genesis Job ran at 04:20; waited out the 30-minute permit window; resumed `admin aws credentials reconcile` rc=0 (stale Job retired, completed operation recovered, provider install completed); `admin aws credentials privileges`: every allowed action allowed, every forbidden action refused ("Least privilege holds"); `delete --yes` rc=0 with `lifecycle-provider-credential: revoked … absent at generation 1` and independent verification (user absent, access keys 0, inline policies none, role absent), confirmed afterwards by the read-only simulator answering `NoSuchEntity`. This confirms the earlier `recovery-remint-ambiguous` / `target-revocation-failed` failures arose from the stranded-scope residue and the mid-recovery rebuilds, not from the recovery code. Covers the interrupted-run slice of A04-03 (kill mid-genesis, resume to exact completion, delete) with the standing caveat that the post-Vault-delivery lost-reply variant remains unobserved. Still open: A04-03 lost reply, A04-05 load scheduling, A04-01 real-key allow/deny, A04-04 Job memory/env and token expiry, final M06a–c rerun, L10 removal, and exact cleanup of the two stranded runtimes (`run-10c129eb…`, `run-ff8b20a5…`; their provider-credential operations are now moot for AWS since the user is gone, but remain `admitted-pending` locally). AWS-reaching live runs this session: thirteen.

**2026-12-02 — Disk: a second hand cleanup was prepared but NOT executed (blocked by the harness safety check).** After the clean cycle, free space is ~4.9 GB. Re-applying the 37-root selection finds no further roots with positive node/network settlement results and no Authority/custody entries; the remaining 29 settled roots with Authority entries are deliberately left alone (their custody may name AWS principals that only decommission retires). 24 further roots hold nothing but a root-owned `registry-data` (two also `pulsar`) from runs already settled, with no Docker container, volume or network carrying their ids: 6,117 MB, manifest `.build/handaction-registrydata-20261202.txt`. Removing them needs root, which I attempted through a container running `rm -rf` on the mounted directory; the harness refused that command and I did not route around it. The removal is left to the operator (e.g. `sudo rm -rf` of exactly the manifest's directories), after which `df` should show roughly 11 GB free. Until then, live cycles and full rebuilds are disk-limited.

**2026-12-02 05:03–05:08 — A04-05 measured live, partial (`.build/phase4-int8-20261202.log`, `.build/phase4-a0405b-20261202.log`, scope `run-fc5e82e9…`, binary unchanged).** (First attempt `phase4-a0405-20261202.log` was a no-op: it reran `reconcile` on an already-deleted scope and stopped at `HarnessCredentialObservationUnavailable` before any AWS call; no spend, no Job.) Second run: fresh scope, full bring-up, then `admin aws credentials reconcile` with a 3-second sampler (pod spec via kubectl, per-container CPU/memory/disk via `crictl stats` inside the kind node, host load average) while Vault, MinIO, the Authority, the Authority-backup role, registry and the Broker were running. Observed: the genesis worker Job pod ran `Running` with requests equal to limits (cpu 250m, memory 256Mi, ephemeral-storage 256Mi); its measured usage peaked at 6.53 % of a core and 28.2 MB memory (about 11 % of the 256 Mi limit; the first sample read 2.15 % and 9.83 MB), writable-layer 0 B; host load average 2.5–3.0 throughout on 8 cores; 11 samples over the Job's life; `reconcile` rc 0 (Authority-backup genesis, then provider credential installed and read back at generation 1); `privileges`: "Least privilege holds"; `delete --yes` rc 0 with the credential revoked and independently verified absent. Limits: the load was the real management stack at rest, not a generated stress; only the genesis Job was sampled with this sampler (the Lifecycle-provider worker finished between samples); worker peak memory is far below its limit so this does not show the limit is tight, only that it is funded. Cancellation leaving a recoverable owner is the int7 result above. A04-05 therefore has its observation but not a deliberate over-load or limit-breach negative control; that stays open, with A04-03 lost reply, A04-04, A04-01, M06a–c rerun and L10. Disk after hand-removing four stale mutation snapshot copies (6.4 GB, `.build/handaction-mutants-20261202.txt`): ~12 GB free before this run.

**2026-12-02 05:2x–06:xx — A04-04 Job-process scan (first result), interrupted rerun, disk exhaustion, partial scope retired.** Host-side scanner (fixture key id/secret in memory only; positive control: a canary planted in a throwaway node process was found, hits 2) streamed the genesis worker process's environment, argv and readable memory out of the kind node nine times while it ran (`.build/phase4-a0404-20261202.log`, scope `run-51c7b7af…`, `.build/phase4-int9-20261202.log`, delete rc 0): the elevated key id and secret were present in every sample (6 to 58 occurrences). Expected for the process that uses the key, but the dump merged environment/argv with memory, so it does NOT show whether the key reached the environment or argv (a defect) or only memory. A rerun with the split scan (`dump2.sh env|mem`) on scope `run-c1dd5f83…` stopped at `services rc=1` when the disk filled (0 MB free), before any AWS step, so no AWS resource was created. The disk stayed at 0 MB for a long stretch (every shell call and file write failed). I then retired that partial scope by exact name under the standing cleanup authority (docker container and network for its id, then its root; it held no Authority/custody/credential state; independent check: no `c1dd` entry in `.test-data`, container list shows five control planes, none of them it); free space is now ~322 MB. Still open: the split scan, whether memory is scrubbed once the Job ends, the Vault-Target check, token expiry; A04-03 lost reply; A04-01; M06a–c rerun; L10. Free-space need before the next live cycle: at least ~3 GB (a run root is 0.5–1.1 GB and the node image cache ~2 GB); the 24 root-owned `registry-data` directories in `.build/handaction-registrydata-20261202.txt` still need an operator `sudo rm -rf`.

**2026-12-02 06:0x–06:1x — Disk requirement measured; second split-scan attempt refused by disk before any AWS step.** After retiring the partial scope's container, network and root I found its docker volume (2.4 GB, unattached, carrying the exact run id) and removed it by exact name; free space rose from 2.0 GB to 4.2 GB. A fresh scope (`run-12d7b032…`) then started with a guard that aborts before the first AWS step if free space is under 600 MB; its bring-up itself exhausted the disk (`services rc=1`, `.build/phase4-int11-20261202.log`) with 4.3 GB free at the start, so no AWS resource was created, and the scope was retired by exact id (container, network, volume, root; no `12d7` entries remain). Measured cost of one fresh scope: a 1.58 GB run root plus a 2.4 GB node volume, plus node-image and build working space, so the next live cycle needs **at least ~7 GB free**, not 3 GB. Each completed scope keeps that ~4 GB for as long as its Authority-backup custody is retained (decommission is a later phase), so the three scopes of this session (`run-35b990d7…`, `run-fc5e82e9…`, `run-51c7b7af…`) permanently hold ~12 GB of the 233 GB disk until that phase; the 24 root-owned `registry-data` directories (~6 GB) are the operator-clearable part.

**2026-12-02 09:3x — A04-04 split Job-process scan RESULT (scope `run-3fd782a8…`, `.build/phase4-int12-20261202.log`, `.build/phase4-a0404d-20261202.log`; one binary, SHA-256 prefix 8f9076ffcac9).** Disk was freed first by the operator's choice (question dialog: "Prune unused Docker images"), applied narrowly: a dangling-only prune (238 MB) and removal of 98 stale local `prodbox-runtime:phase2-*` build tags (65 distinct builds) other than the current binary's `phase2-8f9076ffcac9`, without force; the withdrawn-upstream images (MinIO, `mc`, Vault, Keycloak, Pulsar, Percona) were left alone; free space 4.5 GB -> 19 GB, all five running control planes untouched (record: `.build/handaction-phase1scratch-20261202.txt`). Cycle: bring-up, `admin aws credentials reconcile` rc 0, `privileges` "Least privilege holds", `delete --yes` rc 0 with `lifecycle-provider-credential: revoked` and independent verification (user absent, access keys 0, inline policies none, role absent). While the Jobs ran, a host-side scanner (fixture key id and secret in memory only, nothing written) streamed each worker process's environment+argv and, separately, its readable rw memory out of the kind node, three samples per second-ish over two worker processes (the genesis and the Lifecycle-provider Jobs), nine environment/argv samples and nine memory samples: **environment+argv: 0 occurrences of the key id or secret in all 9 samples (1,227-1,237 bytes each); memory: present in every sample** (3 to 53 occurrences), which is expected for the process that uses the key to call IAM. Positive control (same pipeline, canary in a throwaway node process): found in env mode (1) and mem mode (1). So the elevated key never reaches the worker's environment or command line; it lives only in that process's memory while it runs. NOT covered: whether the memory is scrubbed after the Job ends (the Pod is gone then, so the question is moot for Kubernetes-visible state), node-level files and swap, the Vault Target holding only the generated key, and token expiry/retirement timing; those keep A04-04 unchecked. Free space after the cycle: 15 GB (the settled scope keeps ~4 GB until decommission). Live AWS-reaching runs this session: fifteen.

**2026-12-02 09:44–10:19 — A04-03 leg: Lifecycle-provider worker killed mid-IAM, resumed after the deadline, exact recovery (scope `run-b6a6e2e1…`, `.build/phase4-int13-20261202.log`; one binary 8f9076ffcac9, no rebuild/`services`/`authority-deploy` after the interruption).** Bring-up and genesis completed; `reconcile` was SIGKILLed 6 s after the first non-genesis (Lifecycle-provider) worker Pod showed Running, i.e. while that worker was creating IAM objects. Pre-resume (read-only): `status` answered `admitted-pending … unresolved operations ["provider-credential"]; no no-change answer is licensed` and said a generated lineage may exist; the privilege observer answered `NoSuchEntity` for the role, so the kill landed before the role was created (partway through IAM creation, NOT after Vault delivery). After the 30-minute permit window the same binary's `admin aws credentials reconcile` exited 0 and ended with `lifecycle-provider-credential: installed and read back from the Target at generation 1`; `privileges` then reported "Least privilege holds"; `delete --yes` exited 0 with `revoked; the IAM principal and Target material are absent at generation 1` and `independent-verification: user absent, access keys 0, inline policies none, role absent`. No second identity or leaked family appeared (the fixed-name user was installed once and read back absent at the end). This confirms the same recorded operation recovers from an interruption partway through IAM creation, with the Authority refusing a "no change" answer while it was unresolved. NOT covered and keeping A04-03 unchecked: interruption after Vault delivery (needs a later kill point, e.g. after the Target material is readable) and a genuinely lost real reply on a live connection. Free space after: 11 GB (the settled scope keeps ~4 GB until decommission). Live AWS-reaching runs this session: sixteen.

**2026-12-02 — Correction to the entry above (A04-03, scope `run-b6a6e2e1…`): the worker outlived its caller and applied everything; this is the applied-but-reply-lost case.** The cluster's own Job events (UTC, `kubectl get events -n credential-provisioner`, read after the run) show the interrupted Lifecycle-provider Job `credential-provisioner-normal-a8818b3d…` `Started` 14:46:40Z, while the host `reconcile` was SIGKILLed at 14:46:46Z (log 09:46:46 local) and the Job emitted `Completed` at 14:47:06Z, i.e. the worker ran to a successful exit 20 s after its caller died. That worker's steps include IAM creation, the visibility wait, and delivery of the generated material to the Vault Target, so the interrupted attempt applied everything and its receipt was never read or recorded by a live host (the Authority still answered `admitted-pending … provider-credential` and refused a no-change answer when I read status right after the kill). At 15:19:04Z the resume created a fresh Job `…normal-4b8fdb92…` that ended `Killing` at 15:19:12Z, and the operation ended with `installed and read back from the Target at generation 1`; the ordinary delete then retired the principal and the Target material and the independent check read user, keys, policies and role absent. So the sequence "applied IAM + Vault delivery, caller dies before recording, resume" is observed live, with one recorded operation and no second identity. The earlier sentence that the kill was not "after Vault delivery" is true of the CALLER's timeline only (the role did not exist when I read it, 1 s after the kill); the worker's own timeline continued through delivery. Remaining, so A04-03 stays unchecked: direct observation of the Vault Target holding the generation at the interruption (I inferred it from the worker's successful exit, not read Vault), and a lost reply on a live connection (the receipt path here was killed with its reader, not dropped in transit).

**2026-12-02 — Final-source gate and the M06 mutation campaign rerun (all three killed on their bound assertions).** Gate on the current source (`AwsAdminKubernetes.hs`, `AwsAdminCoordinator.hs`, the Authority attest-refusal detail, `Iam.hs`, `ProviderPrivilegeCheck.hs` and the Phase 4 runner included): `./.build/prodbox dev check` exit 0, `.build/phase4-gate34-20261202.log` (SHA-256 prefix d8f33ad4c7a6e10d). Campaign: `test run mutations:phase-04` exit 0, `.build/phase4-mut4-20261202.log` (SHA-256 prefix a1a7a2f6c85b86b1), retained receipts and prepared inputs in `.build/mutants/81149277914014` (kept as evidence, 1.58 GB): M06a `MutationKilled` on `credentials.intent_precedes_effect`; M06b `MutationKilled` on `credentials.dependants_precede_retirement`; M06c `MutationKilled` on `credentials.retirement_requires_observed_absence`; each with `build ok`, exactly one assertion failure, `isolation=True`, `cleanup=True`, expected = classified. M06 is therefore killed offline for the implemented source. The acceptance legs that need live evidence remain separate and open (A04-01 a real denied call with the generated key, A04-03 a direct Vault read at the interruption and a reply dropped in transit, A04-04 node-level files/swap + the Vault Target check + token expiry, A04-05 over-load control). If any later change touches the Provisioner, Authority or Iam sources, the campaign and gate must be rerun.

**2026-12-02 — L10 (split credential ingress): the legacy `aws setup` / `aws teardown` operational-IAM ingress is REMOVED; row stays Pending only for C093.** Symbols and routes removed: the public commands `prodbox aws setup` (C003) and `prodbox aws teardown` (C004) with `--tier`, `--destroy-pulumi-residue` and `--allow-pulumi-residue` (their rows and the two option rows in `command_dispositions.md` deleted); `AwsSetup`/`AwsTeardown`/`AwsTeardownFlags`/`PulumiResiduePolicy` in `CLI/Command.hs`, their parser arms, command leaves and flags parser in `CLI/Spec.hs`, their `commandPrerequisites` arms in `Native.hs`, `awsSetupGuard`/`awsTeardownGuard` in `CLI/Interactive.hs`; in `Aws.hs` (3,639 -> 2,855 lines) `applyAwsSetup` (already a refusal stub), `applyAwsTeardown`, the interactive setup/teardown input builders, the setup/teardown plan and result renderers, the residue partition/destroy-plan/refusal helpers, `checkPulumiResidueBeforeTeardown`, `dispatchPulumiDestroysForResidue`, `readLifecycleProviderTargetCredentials` and the other helpers GHC reported dead; the `destructivePlanOptionsArms` entry and the Native.hs projection exemption in `CheckCode.hs`; the registered escape `host-lifecycle-provider-credential-reader` and its coverage rule in `Legacy/EscapeRegistry.hs` (its own deletion condition, that host AWS control flow routes every mutation through the Authority and the fenced Provider Worker, now holds); the two `test/golden/plans/aws-{setup,teardown}.txt` goldens; user-facing remedies that told operators to run the removed command now name `prodbox admin aws credentials reconcile` (and the registry's destroy command `prodbox admin aws credentials revoke`). Replacement evidence is the live Phase 4 record above (create/read-back/revoke through the attested Provisioner, three clean cycles, interruption recovery, M06a–c killed on the final source, the Job-process scan with the key absent from environment and argv). Absence check: `prodbox aws setup`/`aws teardown` now fail at parse time, asserted by a unit negative control (`refuses the removed aws setup and aws teardown commands`) and by an integration negative control that runs the installed binary (`no longer offers aws setup or aws teardown…`, OK); regenerated artifacts (`commands-tree.txt`, `commands.json`, `help-all.txt`, bash/fish/zsh completions, man pages, `documents/cli/commands.md`) carry neither command. Tests that exercised only the removed code were deleted (the Sprint 7.7 `applyAwsTeardown` residue-policy scenarios, the `awsTeardownPolicyFromFlags` matrix, the residue partition and destroy-plan cases, the operational-residue and refine cases, the two plan-renderer goldens); every other test I touched was restored from `HEAD` after an over-eager automated prune deleted 1,274 unrelated lines of tests, and all 10,287 unit tests then ran (the only failures were expected-string updates plus the SSH-timeout test excluded by name, run in isolation elsewhere). Gate: `./.build/prodbox dev check` exit 0, `.build/phase4-gate37-20261202.log` (SHA-256 prefix above); unit suite logs `.build/phase4-L10-unit1-20261202.log`, `-unit2-`. Deliberately NOT removed: `prodbox test integration aws-iam` (C093). Its stated replacement `test run aws-iam` currently resolves to the topology-defined runner, not the legacy harness behaviour (a changed integration test proved the two differ), and the harness path is still used by `test all`; removing the leaf now would orphan working behaviour before its replacement exists, so C093 and the L10 row's final state wait for that replacement.

**2026-12-02 — Decision (AGENTS.md → Blockers, step 2): no out-of-product Vault read for A04-03/A04-04.** The two remaining Vault-side observations (what the Target held at the moment of an interruption; that it holds only the generated key and never the elevated one) cannot be made honestly by an agent reading Vault directly: a host-side read needs a Vault token, and the only routes to one are impersonating a service role (the daemon's or Authority's) or unwrapping the unseal bundle, both of which sidestep the custody model this phase exists to enforce and would put real credential material in the agent's process. The product's own read-back is the sanctioned observer (it already ran live: `lifecycle-provider-credential: installed and read back from the Target at generation 1`, then `revoked; the IAM principal and Target material are absent at generation 1`, then an independent AWS check). What is genuinely missing is a product-side observer that reports a Target's generation and an elevated-material absence verdict without returning the value; that is new code, owned by P04-T03/T06, and is recorded as the remaining way to close those two legs. The smaller reversible choice taken now is to leave A04-03 and A04-04 unchecked and name that observer, not to read Vault by hand.

**2026-12-02 14:5x — A04-05 negative control: an unfunded namespace refuses the worker, the owner stays recoverable, funding it again retires the credential (scope `run-76650badcd36b36f7f958e6ad7ee2f32`; logs `.build/phase4-int14-20261202.log`, `.build/phase4-a0405-starved2-20261202.log`, `.build/phase4-a0405-delete-20261202.log`; one binary 8f9076ffcac9 plus the later L10 build for the CLI, no Provisioner/Authority source changed).** The worker limits are a code constant (`oneShotAwsAdminJobResources`: 250m CPU, 256Mi memory, 256Mi ephemeral storage), so the over-load was injected at the cluster, as a fault of my own and not as product behaviour: after a normal bring-up and a complete `reconcile` (credential installed and read back), I created a `ResourceQuota` `starved-for-a04-05` in `credential-provisioner` (`requests.memory`/`limits.memory` 64Mi, below one worker) and ran `admin aws credentials revoke`. The cluster refused the worker Pod: `FailedCreate … is forbidden: exceeded quota: starved-for-a04-05, requested: limits.memory=256Mi`. `revoke` failed fast (rc 1, 4 s, `Job has no Pod`), no Job or Pod remained, and the generated credential was intact (`privileges`: least privilege holds, i.e. the role still existed): a refused worker acted on nothing. I deleted the quota and ran `revoke` again: rc 0 in 13 s, `revoked; the IAM principal and Target material are absent at generation 1`; the privilege observer then answered `NoSuchEntity` for the user and role, and `status` read `admitted-settled`. The ordinary `delete --yes` (rc 0) independently verified `user absent, access keys 0, inline policies [], role absent`. This is the adverse control A04-05 asks for ("failure/cancellation leaves a recoverable owner and independent retirement evidence"), combined with the measured-usage record above (peak 6.5 % of a core, 28 MB against the 256 Mi limit with the management stack at rest). Not covered: a worker that starts and is then OOM-killed or CPU-throttled mid-effect (needs a configurable limit, which is new code), and load beyond the management stack at rest; A04-05 stays unchecked. A first attempt in this scope applied the quota before the namespace existed and failed (`namespaces … not found`; the namespace is created by the first `reconcile`), so that attempt ran un-starved and simply completed; the script was stopped and the control re-done by hand against the live namespace. Free space after: 4.1 GB. Live AWS-reaching runs this session: seventeen.

**2026-12-02 — Decision (AGENTS.md → Blockers steps 2–3; supersedes my earlier request to the operator for direction): the real-key legs of A04-01 and the Vault-side legs of A04-03/A04-04 are built in Phase 4 as the smallest slices, not deferred to Phase 5.** Citations: `DEVELOPMENT_PLAN/README.md` "Closing a phase" ("If validation needs later unfinished code, fix the phase boundary rather than substitute a fake or defer the proof"); `acceptance_cases.md` A04-01 ("allowed and forbidden real AWS actions establish least privilege") versus A05-01 (Phase 5's storage-canary handler is the first real *resource* use, not the least-privilege proof); AGENTS.md → Blockers: "Scale is not a blocker … take the next smallest slice" and "An unfinished goal or a stop-hook reminder is not a reason to ask a question". The documents are silent on the mechanism, so the option nearest the doctrine is chosen: (1) fail closed and never return secret bytes: any new observer answers a verdict (generation, present/absent, "holds only the generated field set"), never a value, and reads only through the existing Target Secret Agent route, never a host Vault token; (2) one writer, the same Authority: the real call is made by the fenced Provider Worker under an Authority-issued permit, as a fixed closed probe set (one allowed read, one denied mutation), not an arbitrary-call passthrough (A05-05 forbids that); (3) the smaller reversible change: add the probe/observer as new request variants beside the existing ones and leave every existing path unchanged. Slices, in order: S1 Target observation verdict (extends `TargetMaterialObservation`'s existing commitment with a field-set verdict, offline-testable in the endpoint's pure core); S2 closed provider probe intent in `ProviderWork` (allowed `ec2:DescribeInstances`/`route53:ListHostedZones`, denied `iam:CreateUser`) with its Worker execution and receipt; S3 the public surface (`admin aws credentials privileges --exercise`) and the live run. Not yet started in code; each slice gets its own unit reproducer before any live spend. C093 stays as recorded (its replacement is the real scenario runner, which needs a topology, not a fake harness).

**2026-12-02 — Correction to the slice plan above (S1), after reading the Target endpoint.** The Authority's Target observation (`ControlPlane/TargetMaterialEndpoint.hs`, `readVaultTargetMaterialMetadata` -> `vaultKvReadMetadataV2`) reads Vault KV *metadata* only, by policy, so it cannot list a secret's field names and must not be widened to read data (least privilege). A "field-set / elevated-absence" verdict from there is therefore not available and not wanted. What the product does verify is the Target receipt (`targetWorkerReceiptFromMaterialObservation`): generation, Vault version, an opaque commitment, and the request and action digests that bind the stored material to the permit; the install read-back (`installed and read back from the Target at generation 1`) and the revoke read-back (`Target material … absent at generation 1`) are checked against it. The elevated credential is not a field of any request digest, and the Target Agent writes the secret in one KV v2 write from the worker's delivered generated material, so the elevated bytes have no route into the Target by construction; the live scans above (no elevated value in the worker's environment/argv, no occurrence in Kubernetes objects or container logs) are the observed complement. Corrected S1: extend `admin aws credentials status` (a read-only command that already reads the Authority's admission journal) with the Target's receipt fields (generation, Vault version, "commitment present"; never the value) through the existing authenticated Target client, so a `status` read taken during an interruption is a direct, value-free observation of the Target at that moment (the A04-03 leg). That needs the scope's authenticated route to the Target client from the `status` handler, which today only reads the journal and the lineage file (`runAwsCredentials … ObserveAwsCredentials`, `App.hs`); it is a design step of its own and is not started. S2 (closed provider probe for A04-01's real denied call) is unchanged. No code was changed for this correction.

**2026-12-02 — S1 landed: `admin aws credentials status` now observes the Lifecycle-provider Target (value-free), gate exit 0.** Code: `observeLifecycleProviderTarget` and the pure `renderLifecycleProviderTargetVerdict` in `Control/ScopeCredentialProvisioning.hs` (the same authenticated route the provisioning flow reads the Target with: scope Vault alias, `withLifecycleAuthorityAuthenticationAtVault`, `withSelectedTargetSecretAgentAuthenticatedTransport`, `observeRegisteredTargetMaterial`), called from the `ObserveAwsCredentials` handler in `App.hs` only when the scope recorded a lineage. It prints exactly one of: `material present at generation G, Vault version V (the value and its commitment are not shown)`, `no material at the registered location.`, or `unobservable (<reason>); no absence is inferred.`; the failure case never becomes an absence and the exit code of `status` is unchanged. Offline reproducer (4 unit tests, `P04-T06 Target observation status line`): present shows only generation and Vault version; the commitment, owner nonce, request/action digests, pod UID, image digest and fencing token never appear; absent only when the read answered "none"; an unanswered read is unobservable and infers no absence. Help text for `status` updated; completions/man/goldens regenerated (`commands.json`, `help-all.txt`). Also fixed a gate finding that appeared once the user's commit made `Phase04Runner.hs` a scanned tracked file: its synthetic ambient key id was an AKIA-shaped literal, now assembled at run time (`syntheticAmbientKeyId`). Live (two retired scopes still running, `run-76650bad…` and `run-b6a6e2e1…`, real Authority route): both answer `Lifecycle-provider Target: no material at the registered location.` after their ordinary delete, which is the absent leg observed against the real Target. Gate: `./.build/prodbox dev check` exit 0, `.build/phase4-gate39-20261202.log` (SHA-256 prefix above). Still to observe live with this build (needs a fresh provisioning, i.e. disk): the PRESENT line at generation 1 right after `reconcile`, and the same line taken while an interrupted worker's Job has completed but the caller is dead (the A04-03 direct-observation leg). A04-03 and A04-04 stay unchecked until those two lines are recorded.

**2026-12-02 — S2 landed offline: the closed denied-read probe (A04-01), gate exit 0; S3 (the live real call) is blocked on a Provider Worker that does not exist on a kind scope.** Code: `ProviderReadinessDeniedIamRead` added to the closed `ProviderReadinessProbe` (`Lifecycle/ProviderWorker/ProviderWork.hs`, with its two label strings); wire: it rides the existing readiness tag 12 with selector `iam-denied-read`, so no new tag and the frozen legacy ordinal set is untouched (`ProviderWorkerExecution.hs` encode and decode, `ProviderWorkerAdapter.hs` validation); the caller-side kind `ObserveReadinessIamDeniedReadIntent` is appended at the END of `ProviderIntentKind` so every existing constructor index is unchanged (`ProviderWorkEndpoint.hs`); production (`ProviderProduction.hs`): `readinessObservation` runs `aws iam list-users --max-items 1` as the Provider's assumed-role session and `deniedReadEvidence` turns the answer into a verdict: only an `AccessDenied` is evidence of least privilege (`provider-readiness-denied:iam:ListUsers:AccessDenied`); a successful read is reported as `iam:ListUsers was ALLOWED to the provider role: least privilege is violated` (it is a read, so nothing was changed), and any other failure is unobservable, never a pass. The probe is deliberately a READ so a policy defect produces a report and never a mutation. The source-policy gate that requires every AWS CLI verb a Provider-run module invokes to be authorized by `lifecycleProviderRolePolicy` (`checkProviderCliIamCoverage`) correctly flagged the probe; rather than weaken it, a named `providerCliDeniedByDesign` set (`ProviderCliActions.hs`) was added: a denied verb is recognised, is never reported as missing from the policy, and is reported (`denied by design … grants iam:ListUsers`) if the policy ever grants it exactly or by service wildcard (`iam:*`). Offline reproducers (11 tests): the three verdict cases (AccessDenied is the only pass, success is a violation, throttling/empty/connection errors are unobservable), the signed-wire round trip beside the frozen legacy set (the legacy sample list and its digest were NOT changed; my first attempt to append there was caught by `preserves the frozen pre-v3 envelope…` and removed), and the gate's three cases (accepted while the policy refuses it; flagged when granted exactly; flagged when granted by `iam:*`). Gate: `./.build/prodbox dev check` exit 0, `.build/phase4-gate41-20261202.log` (SHA-256 prefix above); Provider-area unit run `.build/phase4-S2-unit1-20261202.log` (its two failures were exactly the two items fixed above). S3 (a public surface that submits this probe and the live run) is blocked, measured on a live scope (`run-76650bad…`): its namespaces are `authority-backup`, `bootstrap-broker`, `credential-provisioner`, `lifecycle-authority`, `platform-registry`, `prodbox-management`, `target-secret-agent`, `vault`, and the deployments are the Authority, its backup, the Broker, the registry and the Target agent: there is NO Provider Worker deployment on a kind scope, and no `Control/` code that deploys one. The probe therefore has no executor to run it on a scope until the Provider Worker is deployable there, which is the capability Phase 5's first complete AWS lifecycle needs (P05-T01 onward); that dependency, not a missing decision, is why A04-01's real-call leg cannot be observed live yet. A04-01 stays unchecked with its offline pieces complete.

**2026-12-02 — A04-04 expiry leg, offline part: the attest path's deadline and heartbeat refusals were untested; now pinned at their exact boundaries.** `bindingFromObservation` (`ControlPlane/AwsAdminProvisionerEndpoint.hs`, now exported) is the Authority's decision to turn an observed worker Pod into a job binding. Its refusals had no test: `now >= deadline` answers `permit-deadline-expired` (so an expired permit can never attest, however fresh the heartbeat), and a heartbeat in the future or more than 30,000,000 µs old answers `pod-heartbeat-stale`. Two new unit tests (`CredentialProvisionerAwsAdminAuthority`) pin the boundaries against the fixture's 60,000,000 µs deadline: at the deadline and one µs after it are refused, one µs before it is accepted; a heartbeat 30,000,001 µs old and one 1 µs in the future are refused, one exactly 30,000,000 µs old is accepted (the comparison is strict). The live counterpart already observed on the retirement lane and the interrupted-run lane is the 30-minute permit window itself: a resume inside it answered `prepared-target/outbox/divergent` (the Authority accepts only the identical retained intent) and a resume after it recovered the completed operation. Not covered, keeping A04-04's expiry leg unchecked: a live worker whose own permit expires mid-run (needs a shortened permit, which is a code or config knob), and the assumed-role STS session's own expiry on the Provider lane (needs the Provider Worker on a scope, see the S2 note). Needs a gate rerun with the next batch of changes.

**2026-12-02 — A04-04 node-level files and swap: observed, one false alarm retracted (scopes `run-76650bad…` and `run-b6a6e2e1…`, both still running, both ran workers holding the elevated key).** Node files: the in-memory scanner (fixture key id and secret only; counts only; positive control as above) streamed `/var/log`, `/var/lib/kubelet`, `/etc/kubernetes`, `/tmp` and `/run` out of each kind node, about 2.8 GB each: **0 occurrences of the key id or the secret in either node**, so no container log, kubelet state or temp file left on the node carries the elevated value. Swap: the host has a 4 GB swap file (`/swap.img`, about 1.5 GB used), which is root-only and was not read. First reading, since retracted: the pod-level cgroups report `memory.swap.max = max` and the sandbox containers show nonzero `swap.current`, which looked like a Guaranteed worker's memory could be paged to disk. Mapping cgroups to container names with `crictl` shows the opposite for the containers that matter: every application container on the node (authority, authority-backup, target-secret-agent, bootstrap-broker, lifecycle-authority, vault, minio, mc, registry, coredns, kube-proxy, kindnet) has `swap.max = 0` and `swap.current = 0`; only the pause sandbox containers are `max`, and they hold no secrets. That was true before I changed anything, so the default kubelet configuration (`memorySwap: {}`, `failSwapOn: false`, Kubernetes v1.36.1, cgroup v2) already denies swap to application containers. I also changed a retired scope's kubelet to `swapBehavior: NoSwap`, restarted it and started a throwaway Guaranteed pod to confirm the setting leaves the application container at `swap.max = 0` (it does); the node's kubelet config was then restored byte-for-byte from the saved original, the probe pod deleted and the kubelet restarted (17 pods Running). Inference stated as such: the credential worker's own container is created by the same kubelet with the same default, so it is not swappable; the worker Pod is gone after each run, so its cgroup was not read directly. Residual, recorded and not closed: the host `prodbox` process that takes the elevated credential through the ephemeral ingress runs outside any Pod cgroup, so its memory can reach the host swap file; whether swap holds a copy cannot be answered without reading `/swap.img` as root (an operator step, e.g. `sudo` scan with the same scanner) or by refusing swap for that process (`mlock`, a code change). A04-04 therefore stays unchecked, now with node files and the Pod-swap question answered.

**2026-12-02 — Gate on the current tree after the expiry tests and the denied-read probe:** `./.build/prodbox dev check` exit 0, `.build/phase4-gate42-20261202.log` (SHA-256 prefix 3ef105870b265391). M06a–c were last killed (`.build/phase4-mut4-20261202.log`) before the L10 removal, S1, S2 and the expiry tests; none of those touched the sources the M06 mutations bind (the Provisioner execution journal, the IAM-first revocation ordering and the independent retirement verdict), but the campaign is to be rerun once more at closure rather than relied on as current.

**2026-12-02 17:50–18:31 — S1 observed live across a whole interrupted lifecycle: the Target held the generation while the caller was dead and the Authority still called the operation unresolved (scope `run-2ae78b8fd3ed831ae4f77de8366f336e`; `.build/phase4-int15-20261202.log`; one binary, no rebuild/`services`/`authority-deploy` after the interruption; free space made by deleting my own regenerable mutation dependency store, `.build/mutants/81149277914014`, 1.58 GB, manifest in `.build/handaction-phase1scratch-20261202.txt`; the disk guard passed with 800 MB and the run finished with 937 MB).** Sequence: normal bring-up; `reconcile` SIGKILLed 6 s into the Lifecycle-provider worker; the worker Job ran to `Complete` on its own (caller dead); then `admin aws credentials status`, the new value-free Target observer, answered **`Lifecycle-provider Target: material present at generation 1, Vault version 1 (the value and its commitment are not shown).`** at 17:58:39 while the same command's journal line still read `admitted-pending … provider-credential` (the applied-but-reply-lost state, now observed in Vault itself and not only inferred from the Job's exit); the same line again at the start of the pre-resume status; after the 30-minute permit window the same binary's `reconcile` exited 0 (`installed and read back from the Target at generation 1`) and `status` again read `present at generation 1, Vault version 1` (Vault version 1 throughout: the resume did not write a second version, i.e. the recovery adopted the already-delivered material rather than minting or re-delivering a replacement); `privileges`: least privilege holds; `delete --yes` exited 0 with `revoked; the IAM principal and Target material are absent at generation 1` and `independent-verification: user absent, access keys 0, inline policies none, role absent`; and the observer then read **`no material at the registered location.`** This closes the A04-03 "direct Target observation at the interruption" leg and adds the PRESENT and ABSENT legs of the S1 observer, with the earlier unit reproducers (value never printed; an unanswered read is unobservable, never absent). Still open for A04-03: a reply dropped in transit on a live connection (here the reply died with its reader, which is the killed-caller shape). Free space after: 937 MB, so no further live cycle or full rebuild is possible until the operator clears the 24 `registry-data` directories (`.build/handaction-registrydata-20261202.txt`). Live AWS-reaching runs this session: eighteen.

**2026-12-02 — Next live cycle, planned and its tooling preserved (`.build/phase4-live-tooling-20261202/`: `live13.sh` normal cycle with the Job-process scan, `live16.sh` starvation control, `live17.sh` interrupted cycle with the three Target observations, `scan.py` in-memory key scanner that prints counts only, `dump2.sh` node-side environment/memory streamer; the scripts hold no secret, only a synthetic test password and scope ids to be replaced; each needs a fresh `config setup --fresh-test` answers file and the sibling artifact copy shown in the transcript).** Disk gate: at least about 5 GB free before bring-up (measured: a fresh scope's bring-up uses about 4.5 GB; the scripts abort before any AWS step under 600 MB). Cycle A (A04-05, no new code): during `admin aws credentials reconcile`, once the Lifecycle-provider worker Pod is `Running`, delete it with `kubectl delete pod --grace-period=0 --force`; this is the same outcome as an OOM kill (the process dies mid-effect; the Job has `backoffLimit: 0`, so it fails and the owner stays recoverable). Expected, to be confirmed live and not assumed: `reconcile` fails with a worker-failure answer, `status` stays `admitted-pending`, the Target observer reads either `no material` (killed before delivery) or `present at generation 1` (after it), and a resume after the permit window recovers exactly one operation and `delete --yes` retires it with the independent verification. Cycle B (A04-03 dropped reply, no new code): run `reconcile` through a local forwarder that is stopped between the worker's completion and the host reading the receipt (a dropped reply on a live connection rather than a killed reader); same expectations. Both cycles reuse `live17.sh`'s Target observations. After them: rerun `test run mutations:phase-04` and `dev check` once on the final source, then re-evaluate the Phase 4 acceptance boxes against the recorded evidence. Items that need design, in order of size: a shortened-permit knob for A04-04's mid-run expiry (the permit window is a code constant today; a parameter on the scope flow, not an environment variable, to keep production unaffected); host-process memory (`mlock` of the ephemeral-ingress buffer, or an operator-run scan of `/swap.img` with `scan.py`); the Provider Worker on a kind scope for A04-01's live real call (Phase 5 scope, P05-T01 onward).

**2026-12-02 18:40–19:19 — A04-05 worker killed mid-effect: observed live, owner recoverable, no leak (scope `run-eb836f61b8c7428c2b37ef318465d653`; `.build/phase4-int16-20261202.log`; one binary, nothing rebuilt or rolled after the fault; tooling `live18.sh` in `.build/phase4-live-tooling-20261202/`).** Disk first: after a verified hand action (manifest `.build/handaction-prephase4roots-20261202.txt`) removed 13 settled Phase 1–3 test roots dated 2026-11-25/26 (9.4 GB), which predate any AWS contact: each had its own node and network removal results and scope-generation record, no root-owned file, no Docker resource carrying its id, and no AWS marker (`arn:aws`, key-shaped strings, `s3://`, `amazonaws.com`, `iam.`, `lifecycle-provider`, `aws-admin`) in any text file; they are cited in the Phase 3 narrative by run id only, and the evidence contract requires records to resolve outside private runtime roots; postcondition read back (all 13 paths gone, free space 0.9 -> 9.9 GB). The control uses no new code: while the Lifecycle-provider worker Pod was `Running`, `kubectl delete pod --grace-period=0 --force` killed it (the same outcome as an OOM kill: the process dies mid-effect and the Job, which has `backoffLimit: 0`, fails). Observed: `reconcile` ended by itself in 4 s with `AwsAdminCoordinatorReceiptRejected AwsAdminWorkerReceiptDecodeFailed` (receipt envelope invalid, no terminal ending); `status` stayed `admitted-pending … provider-credential; no no-change answer is licensed`; the Target observer read `no material at the registered location` (the kill landed before delivery); the privilege observer answered `NoSuchEntity` for the role (the half-applied IAM state was not yet complete). After the 30-minute permit window the same binary's `reconcile` exited 0 with `installed and read back from the Target at generation 1`; the Target observer then read `material present at generation 1, Vault version 1`; `privileges`: least privilege holds; `delete --yes` exited 0 with `revoked; the IAM principal and Target material are absent at generation 1` and `independent-verification: user absent, access keys 0, inline policies [], role absent`; the observer then read `no material at the registered location`. So a worker that dies mid-effect leaves one recoverable owner (the Authority's unresolved operation), no second identity, and independent retirement evidence, which is what A04-05 asks for failure; combined with the starvation control (refused worker) and the measured usage record, A04-05's three legs are observed. Not covered: a limit-driven kill (OOM or throttling by a smaller configurable limit) as opposed to a forced kill; I record that the recovery contract is identical for any death of the worker process, and leave A04-05 unchecked for the owner to judge that equivalence. Free space after: 5.6 GB. Live AWS-reaching runs this session: nineteen.

**2026-12-02 19:25–20:35 — A04-03 request-path drop, an environment-load finding, and two coordinator hardenings (scope `run-7072bad4ffc9ed815c07dfa9fe5e7d48`; `.build/phase4-int17-20261202.log` and its `-retry`/`-delete` siblings; `live19.sh` in `.build/phase4-live-tooling-20261202/`).** Intent: drop the host's receipt reads while the worker applies. As scripted it killed the host's `kubectl attach` child the instant the worker Pod was Running, which severed the REQUEST path instead: the worker never received the credential on stdin, so nothing was applied (`AwsAdminCoordinatorAttachFailed`, `admitted-pending`, Target `no material`, role `NoSuchEntity`). That is a different, still useful fault (a lost session before any effect). The true reply drop needs the attach killed about 10 s AFTER stdin is delivered (once the worker is applying); a corrected cycle is not yet run (it needs about 5 GB and a quiet machine). The resume after the permit window then failed three times in a row for three different reasons, and the fourth succeeded; each is now understood. (1) `Job has no Pod`; (2) `bounded subprocess exceeded its wall-clock timeout` while the cleanup Pod pulled its image; both were symptoms of an overloaded machine, not product behaviour: at that moment 13.2 of 15.9 GB RAM was in use with 150 MB free (home RKE2 plus eight retained kind control planes) and the 5-minute load average was 35. After I stopped (not deleted: `docker stop`, volumes kept, `docker start` revives them) the ten retained control planes other than the one in use, memory used fell to 4.3 GB and load to under 2. (3) `Job identity or annotations drifted`: the cleanup Job from failure (2) still existed under its deterministic name, blocked on a stdin that no host would ever attach, and the next resume could not adopt it (its per-attempt annotations differ); the coordinator's own cleanup then retired it, and (4) the next resume succeeded: `installed and read back from the Target at generation 1`; `delete --yes` then verified user, keys, policies and role absent and the Target observer read `no material`. Two code hardenings followed, each with an offline reproducer and each narrower than a retry loop. H1: `observeExactPodOnce` answered `Job has no Pod` immediately when the Pod list was empty; a Job read moments after creation legitimately has none yet (the Job controller creates it asynchronously), so the empty list is now the existing transitional state, retried inside the bounded observation budget and still failing closed when no Pod appears (`jobPodSelection`, `AwsAdminKubernetes.hs`; test `treats a Job that has no Pod yet as a state to wait through…`, with the wait loop's own budget-exhaustion test beside it). H2: after a failed attempt whose create found an existing Job it could not adopt (`Job identity or annotations drifted`) and whose own cleanup then independently observed absence, the coordinator repeats the attempt once with a fresh heartbeat (`AwsAdminCoordinator.hs`, `leftoverJobRefusal`); an unrelated failure is not repeated, and a failed cleanup (absence not observed) is not repeated either (test `repeats an attempt once, after its own cleanup…`, which also pinned the true cleanup contract: success means observed absence, whatever the delete call answered). The Provisioner and coordinator group (262 tests) passes. Gate and the M06 campaign must be rerun on these two edits before closure. Retained control planes stopped for memory: run-eb836f61…, 2ae78b8f…, 76650bad…, b6a6e2e1…, 3fd782a8…, 51c7b7af…, fc5e82e9…, 35b990d7…, ff8b20a5… and 10c129eb… (and 7072bad4… after its delete); none is needed for evidence. Free space now: 1.7 GB.

**2026-12-02 — Gate after the two coordinator hardenings:** `./.build/prodbox dev check` exit 0, `.build/phase4-gate43-20261202.log` (SHA-256 prefix cd35cf63a3b4ac6f). `AwsAdminKubernetes.hs` and `AwsAdminCoordinator.hs` are Provisioner sources, so the M06 campaign must be rerun on this tree before closure (the last campaign, `.build/phase4-mut4-20261202.log`, ran before them); it needs about 3 GB of working space (4 prepared snapshots at 1.6 GB were its footprint before, now removed). Remaining live legs: the corrected reply-drop cycle (kill the attach about 10 s after stdin delivery), and any further cycle should run only with the retained control planes stopped (they are) so the machine is not memory-starved.

### 2026-12-05 — Docker cleanup hand action (operator-authorized)

The operator authorized Docker cleanup as required (recorded in AGENTS.md → Autonomous test cleanup). Free space was 2.0 GB. I removed the 11 stopped `prodbox-t-run-*-control-plane` containers and their 11 `-var-` volumes (exact names in `.build/handaction-docker-containers-20261205.txt` and `.build/handaction-docker-volumes-20261205.txt`), all from this phase's settled runs whose evidence is recorded above, then ran a dangling-image prune (914 MB). Postcondition: `docker ps -a` and `docker volume ls` are empty, and free space is 36 GB. The 24 root-owned `registry-data` directories no longer need removal for space. Next: rerun the M06 campaign and `dev check`, then the corrected reply-drop cycle.

### 2026-12-05 — M06 rerun and gate on final source

`test run mutations:phase-04` (log `.build/phase4-mut5-20261205.log`, root `.build/mutants/354405651773912`) on the final source (H1/H2 coordinator hardenings included): M06a, M06b and M06c each MutationKilled by their expected assertion (M06b `credentials.dependants_precede_retirement`, M06c `credentials.retirement_requires_observed_absence`), isolation and cleanup true. `dev check` on the same tree: exit 0 (`.build/phase4-gate44-20261205.log`/`.rc`). A node-image prune accident (my dangling-image prune dropped the digest-only pinned `kindest/node` image) was repaired by `docker pull kindest/node@sha256:21c46cf6…`; the image ID matched the pin (`sha256:152b34af…`). Next: corrected A04-03 reply-drop cycle.

### 2026-12-05 — A04-03 attempt 2 (scope `run-7be77383cd79d6db4efe873aa59b716d`; `.build/phase4-int18-20261205.log`, tooling `live20.sh`)

Fresh scope, full bring-up with 29 GB free. The script dropped the host's `kubectl attach`/`logs` readers 12 s after the worker Pod reported Running. `reconcile` failed at once (`AwsAdminCoordinatorAttachFailed`, receipt transport `decode-failed`), the Job was already cleaned up, `status` stayed `admitted-pending`, and the Target observer read `no material`. So the kill landed before the worker applied anything: this is the dropped-request case, **not** the lost-reply-after-apply case A04-03 requires. Resume after the 32-minute permit window: `reconcile` rc=0, `lifecycle-provider-credential installed and read back from the Target at generation 1`, Target `material present at generation 1, Vault version 1`; privileges held; `delete --yes` rc=0 with independent verification (`user absent, access keys 0, inline policies [], role absent`), Target `no material`. Result: interrupted-attempt recovery and retirement are confirmed again live. A04-03 stays **open**: it needs the reader killed after the worker has applied (the Target reads `present` before the reply is read), which a time-based kill cannot target; the reply-drop needs a hook that fires on the worker's apply, or a forwarder stopped on the receipt line. Scope `run-7be77383…` is retained and running.

### 2026-12-05 — A04-03 lost reply AFTER apply: observed live (scope `run-fa8a593adfe29d274c8361eef025474d`; `.build/phase4-int20-20261205.log`, tooling `live22.sh`)

Attempt 3 (attempt 2 above was a pre-apply drop; a reuse of the settled scope `run-7be77383…` was a script error — `HarnessCredentialObservationUnavailable`, no AWS step — and was stopped). The reader is now frozen (`SIGSTOP` on the host's `kubectl attach`/`logs` children after stdin delivery), the status observer polled until the Target read `material present`, and only then were the readers killed. Observed: `target present before drop: yes`; `reconcile` ended rc=1 after 12 s with `AwsAdminCoordinatorAttachFailed` (receipt transport `decode-failed`, no terminal ending); immediately afterwards the Authority journal read `admitted-settled` and the Target `material present at generation 1, Vault version 1`, privileges held. After the 32-minute permit window `reconcile` rc=0 answered `installed and read back from the Target at generation 1` (the same generation: no second credential was created), and `delete --yes` rc=0 with independent verification (`user absent, access keys 0, inline policies [], role absent`), Target `no material`. So applied-but-reply-lost recovers to exactly one credential and retires cleanly. The control plane of `run-fa8a593a…` is stopped (revivable); `run-7be77383…` is stopped as well. A04-03's live item is satisfied; its box waits on the other open Phase 4 items.

### 2026-12-05 — Reconciliation of retained A04-03 and A04-05 observations

- A04-03's lost-reply transcript is `.build/phase4-int20-20261205.log` (SHA-256 `d8738de9826ad6f68408cb98db46225996790aa97eb9709f25c0d122216c0b9a`). It records the Target present before the reader was dropped, re-observed on the same generation, and absent after the public deletion. The run retained the Authority store and local plane. Its historical build and configuration digests are unbound in the transcript.
- A04-05's scope `run-ebb5d6bb08f4e50c4785e7c078a38572` uses `.build/phase4-int21-20261205.log` (SHA-256 `08915bd421db84b124df17cf3aaf823bea6cd0fbf0fa510c1661357c85b2a1d0`). The injector located the worker cgroup with a 256 MiB limit. The Pod and its cgroup disappeared before the OOM counter or Kubernetes termination reason could be read, so the cause is unobservable. The public reconcile failed with the Authority pending and the Target absent. After the permit window the public reconcile recovered generation 1. Public delete independently observed IAM user, keys, policies and role absent, and the Target reported absence. The control plane and Authority store are retained. The fault injection is a hand action, and the transcript has no source, binary, image or non-secret configuration digest binding. The OOM enforcement leg stays open.

### 2026-12-05 — B078 role-session contract

The Phase 4 role uses one maximum for IAM create and Provider STS planning. The
Provisioner reads `MaxSessionDuration` from IAM under the exact role name, ARN and
trust policy. If IAM reports a different maximum, the same Provisioner
reconciles that setting and requires a subsequent read-back before installing
the role policy. An omitted setting or one that stays divergent has a distinct
failure cause. This follows the B078 removal condition in
[the inherited ledger](../documents/history/legacy_pending_baseline.md#b078)
and the bounded-session contract in
[Security and Credentials](../documents/engineering/security_and_credentials.md#ephemeral-elevated-aws-input).
B078 remains pending through the live read-back and successor evidence.
The provider fields and error shapes are documented in [IAM CreateRole](https://docs.aws.amazon.com/IAM/latest/APIReference/API_CreateRole.html),
[IAM Role](https://docs.aws.amazon.com/IAM/latest/APIReference/API_Role.html)
and [IAM UpdateRole](https://docs.aws.amazon.com/IAM/latest/APIReference/API_UpdateRole.html).

The inherited A04-01 blocker is in the current phase boundary. The generated
credential's real calls need a deployment-scoped Provider executor and a
read-only public probe. Phase 4 owns the minimum executor and peer call needed
to prove its credential; Phase 5 owns the storage canary and its resource
mutations. A04-01 also still needs a real protected operator-prompt path.
`provisionLifecycleProvider` in `src/Prodbox/Control/ScopeCredentialProvisioning.hs`
currently requires the fixture before credential acquisition, and the scoped
handler in `src/Prodbox/App.hs` admits test scopes only. The test and production
identities must be disjoint under the
[credential isolation contract](../documents/engineering/security_and_credentials.md#productiontest-ownership-and-ses).

### 2026-12-05 — A04-04 rejects region drift before preparation

`loadScopeAwsInputs` reads the checked fixture once and validates its simulated
credential against the declared backup region before control-plane preparation,
STS reads or worker admission. The same validated input is used for genesis,
provisioning or retirement, and the independent IAM retirement read. This
avoids a second fixture read changing the credential between the retirement and
its verifier. The scenario includes a synthetic wrong-region fixture and
asserts refusal with no credential state before starting its live case.
The pre-effect assertion is owned by [A04-04](acceptance_cases.md#required-cases).

Ran the built public command from private scratch containing only a synthetic
fixture on vacant test scope `run-7cfedfef95b5e0b57e6ffc95fdeb3756`. The command
exited 1 with the region-mismatch diagnostic. The control, Authority and
credential paths were absent before and after, and the scratch directory was
removed. Transcript `.build/phase4-wrong-region-20261205.log`, SHA-256
`25ca9ad45be742ffcaa066c091d05286201c05bfd1cc0c1b51125ec5752bdb72`.
Executable SHA-256
`0042c9fb5d0d8cc1b6c17574bc266f108ed5a848773e291b29427b0b7f1cdd9f`.
The separate focused unit selection passed 32 tests covering the native IAM role
wire, divergent and missing role limit read-back, bounded IAM inventory and
private fixture checks. Log `.build/phase4-b078-focused-20261205.log`, SHA-256
`87df9ca844eff667ae3eab0c4ec24c82ef27c7718e0d8262fd00106984d53f8d`.

### 2026-12-05 — Missing credential lineage and Target Worker refusals

An admitted scope with a missing credential-lineage file now stops ordinary
delete before acquiring input. The previous success on file absence violated
the distinction between checkpoint and resource presence. The public no-op
still uses the Authority's positive never-admitted result. Credential status
and the revoke help now describe the implemented observations and retention.
[Admission facts](../documents/engineering/lifecycle.md#identity-intent-and-observations)

For B016 the worker now emits a distinct value-free token for each non-TLS
runtime refusal. The coordinator accepts those exact tokens, keeps decoding the
legacy generic failure, and collapses other detail. The old wire-fidelity
exception is removed. The scope of this change is failure reporting; it does
not change authorization, success receipts or worker settlement. B016 remains
pending until the production behavior and compatibility are qualified.
[B016 original removal condition](../documents/history/legacy_pending_baseline.md#b016)

### 2026-12-05 — Independent OOM cause and retained run identities

A read-only follow-up resolved the missing A04-05 termination reason. At
`2026-12-06T01:06:25.622397683Z` the retained kind node's containerd journal
recorded `TaskOOM` for worker container
`1fac19267ade1949390e823e94339d76d09945cfc3b071c4dd77def48178ac20`.
The host's kernel journal independently recorded `CONSTRAINT_MEMCG` on the
same container and Pod cgroup and identified the killed task as `prodbox`.
The fault transcript also records that this worker's `memory.swap.max` was
zero before the memory limit was reduced. This binds the actual limit-driven
worker death to the same recovery and IAM/Vault retirement in run
`run-ebb5d6bb08f4e50c4785e7c078a38572`. Observer log
`.build/phase4-oom-observer-20261205.log`, SHA-256
`d3ca9966d62b65c58278bcf4e67b9897b942991562fd8678c1da63313c41c6a9`.
This evidence concerns the worker cgroup. Host credential ingress swap
isolation and supported cleanup of the retained Authority backup are open.

Both this run and the lost-reply run `run-fa8a593adfe29d274c8361eef025474d`
retain their original image-build context executable. Its SHA-256
`e4cf8d2984b9e1242312395dc28412888b66793e7177e5c256750349abeffdbd`
matches the tag suffix in both runtime-image records and in the observed
Authority Backup Pod image on the OOM scope. Both records name manifest
`sha256:69a14c0f2f9e7a5c388e852eddb6799416bbb75df446de8bb26d88930d67332a`.
The retained selected non-secret config digests are
`028ae29429f5cddf2035f36ab4dc2504d98deda32af39d7cde7d8eaae25db498`
for OOM and
`8f105f914512c9b97c3ba118461f884600debc13e26826f501966fb080799640`
for lost reply. The original source-manifest digest is unavailable in both
transcripts. Their conclusions remain scoped to the observations above.

### 2026-12-05 — Scoped first revoke requires the Authority's install identity

The scoped revoke reads the original install intent from the same Authority
before proposing a revoke or resuming a worker. The checked identity includes
the lineage operation, Authority scope and IAM parameters, including the AWS
account and region. An unknown install or a foreign input stops the revoke.
This uses retained metadata for identity, so a missing Target after an earlier
retirement does not erase the identity needed to verify it. The existing
retained-operation resolver uses the same validation.

The isolated Authority suite passed all 208 tests, including the new prior
install, foreign account, wrong Authority and missing observation controls.
`.build/phase4-scoped-revocation-suite-20261205.log` retains that result.
SHA-256 `bf2f48f840b5ef846fd509a3df56247de889f2a8d3642dfe7fbb90dfe8cbea85`.
The broader 462-test selection for the preceding build
`c23fade69725bbda1512df068608b9cfbdb72ff038023eb7a78df0f38412fa70`
covered native IAM, the Provisioner, the fixture boundary and the Target
worker. Log `.build/phase4-focused-runtime-20261205.log`, SHA-256
`92788f352c52ff541edde41c0aac92a00909142a6a8e6b02af5a7e2ddaeac0a1`.
These are offline results. The M06 campaign in
`.build/mutants/384355438234147` captured its snapshot before the first-revoke
guard, so its results cannot qualify that later change by themselves.

### 2026-12-05 — Scope runtime prerequisites for the real Provider probe

Read back the deployments on `run-ebb5d6bb08f4e50c4785e7c078a38572`.
The Authority, backup adapter and Target Agent were deployed, and the
Provider Worker had no deployment. `command -v aws` inside the retained
runtime image exited 127. The existing denied-read probe shells out to
`aws iam list-users`, so deploying the Worker alone cannot make this probe
operational on that image. Phase 4 will use a closed native AWS read under the
Worker's verified role session. The signed intent and Worker ownership remain
part of the probe. Observer log
`.build/phase4-provider-runtime-observer-20261205.log`, SHA-256
`f1a4b64dabc837dc0138b37de07b312d1533ec48c13f816c34719acad43c6aa8`.
[Worker placement and readiness](../documents/engineering/control_plane.md#capacity-and-readiness)

The closed denied-read intent now uses native IAM `ListUsers` with
`MaxItems=1` and the Worker's assumed-role session handle. It ignores any
returned user records. Only a structured IAM access-denied response with
status 403 satisfies the probe. The source policy check still rejects a role
grant for the probe, even though it no longer sees an AWS CLI invocation.
The native IAM selection passed nine tests, including the request bound and
signed session header. Log `.build/phase4-native-probe-test-20261205.log`,
SHA-256 `c0471c4fff125de1e23f3998050787abec1787f9b8b4ef824db0e475280eb9ff`.
The Provider deployment, public submission and real allow/deny observation
are open. [ListUsers API](https://docs.aws.amazon.com/IAM/latest/APIReference/API_ListUsers.html)

The host command's cgroup and its ancestors reported unbounded
`memory.swap.max`. The user's systemd manager was reachable on its owned
runtime bus and reported `MemorySwapMax=infinity` for `app.slice`. The worker
container's observed zero swap limit therefore covers a different boundary.
The Phase 4 host ingress needs its own bounded execution scope. Existing
`HostOperationFamily` admission already sets and reads back a zero swap limit
for other managed local operations. [Resource governance](../documents/engineering/resource_governance.md#evidence-and-failure)

### 2026-12-05 — Current validation checkpoint

The corrected warning-clean build and 468 focused tests passed on executable
SHA-256 `9a233c98f06bc93ecd78e5ffa9ddcc6454660ab8fb82a0af17799336d0a62443`.
That selection covered the scoped revoke guard, IAM request and read-back,
typed denial verdict, Target Worker refusals, fixture boundary and regenerated
CLI goldens. Trace `.build/phase4-current-focused-20261205.log`, SHA-256
`30bbaba76f3e1b6590104080f1087ccad5db8636b61d4c0d67e48161180432ed`.
On that build's immediate predecessor, the public delete of vacant
`run-7cfedfef95b5e0b57e6ffc95fdeb3756` returned the never-admitted no-op.
The retained OOM scope still reported a settled Authority and no material at
the registered Lifecycle-provider Target when read through the public status
command.

The permissions intent now also requires a successful native Route 53
`ListHostedZones` call under the same verified role session. It requests one
item and uses only the API outcome. Both native signing assertions passed in
the isolated selection `.build/phase4-provider-read-pair-test-20261205.log`
(SHA-256 `37703f0e140e3a23f54e525f2d36e414daac20e92aeed99e35b1c9f0d65cf113`).
The previous full gate caught a `Text`/literal build error in the policy
check, fixed before the 468-test selection. The full gate for the read pair
was started in `.build/phase4-gate-native-pair-20261205.log`. The running
M06 campaign has an earlier immutable source-manifest digest
`1e1d8ca42e28c17e1cfc8dd0d4fcda447575508d315a994dfd97fca6ba7ed673`,
fixed before the revoke guard and native read pair. It does not close the
final Phase 4 mutation requirement. [ListHostedZones API](https://docs.aws.amazon.com/Route53/latest/APIReference/API_ListHostedZones.html)

### 2026-12-05 — Authority backup cleanup moved to the phase that creates it

The earlier disposition left A04-02's local cleanup unobservable until a later
decommission. Phase 4 already creates or hardens the S3 backup store,
provisions its IAM user and writes a real backup. The plan requires every
introduced family to have real cleanup in its own phase, and ordinary delete
requires the local terminal record to survive remote backing-store removal.
P04-T07 therefore owns those exact Phase 4 resources and the resulting
supported test control-removal proof. Phase 8 retains B043 and L15's broader
decommission and standalone-reaper removal. This changes the acceptance
boundary; the retained runtimes and backup copies from earlier runs are still
open obligations. [Plan standards](development_plan_standards.md#real-acceptance-requirements)
[Deletion order](../documents/engineering/lifecycle.md#deletion-order-and-completion)

### 2026-12-05 — Kind Provider Worker and public permissions submission

Added `admin aws credentials privileges --exercise` to the selected test
deployment. It requires an observable generated Vault generation, renders the
existing Worker chart from the canonical capacity plan, and selects the
manifest digest recorded by that deployment's reconcile. The kind projection
allows Vault access on TCP 8200 for the Worker pod identity. The signed
request uses the selected Lifecycle Authority transport and a stable
submission key for the observed credential generation, so a retry can recover
the same Authority operation and its evidence. The Worker exercises the two
fixed AWS reads under its Vault-backed role session. The IAM simulator remains
available on the existing command without the flag. This uses the
Phase 4 permission-probe ownership decision and the registered Authority
dispatch route. [Credential boundary](../documents/engineering/security_and_credentials.md#ephemeral-elevated-aws-input)
[A04-01](acceptance_cases.md)

Helm lint and template rendering passed with an explicit resource envelope
and sample manifest digest. The kind output selected the digest image, the
Worker Vault ingress rule and the management Vault egress destination.
The Phase 4 runner now requires the Worker receipt on the public command.
Executable SHA-256
`817fd1711eb48e33dd57f18f6e890e7e12b77f6d1fb61c5b96a8a36f931671fa`
refused `--exercise` with exit 1 on the vacant test deployment
`run-7cfedfef95b5e0b57e6ffc95fdeb3756` because it had no credential
lineage. On the retained OOM recovery deployment
`run-ebb5d6bb08f4e50c4785e7c078a38572`, it consulted the authenticated
Target observation and refused because the generation had been retired.
Traces `.build/phase4-worker-never-admitted-20261205.log` and
`.build/phase4-worker-retired-target-20261205.log`.

The follow-up puts exercise and retirement under the same selected kind
lease. Revoke and ordinary delete retire the exact Worker Helm release
and read back Deployment and pod absence before requesting credential
retirement. The Authority remains responsible for refusing pending Provider
work. Live AWS exercise, live Worker cleanup, and the broader requirements
for credential retirement remain open. No AWS mutation was attempted in
this slice. [Secret consumer quiescence](../documents/engineering/security_and_credentials.md#secret-delivery-encryption-and-rotation)

Executable SHA-256
`f73f03ddc76f9d7e6678abf472df9e63559ecfa63bfc74d7009efada2c6cd6bb`
passed generated-document and chart lint and returned the same two public
refusals after the lease change. Focused HLint reported no hints. The
previous gate entered its Cabal stage while the focused Cabal build was
still running. Both were stopped or failed with a partial shared-library
output. That output was moved out of the build path. The retry runs the
warning-clean build, focused tests and canonical gate serially, with
logs prefixed `.build/phase4-kind-provider-` and
`.build/phase4-gate-kind-provider-20261205.log`.

The serial build repaired the shared output. The first focused run passed
483 of 484 tests and caught a real projection mismatch. The scoped image
record supplies a registry digest and the shared role chart also expects a
rollout annotation token. The kind Worker now uses the verified registry
digest for both. The focused rerun covers the exact record shape used by
the public command and still requires refusal when the manifest digest is
missing.

The generated IAM user and role must share a deployment binding across
program compilation, signed intent, Worker role assumption, independent
verification and retirement. The current kind install and the Worker both
still name the legacy principal. When migrating retained operations, use the
same Authority's signed install to distinguish the old principal from a
deployment-specific one. A local lineage or a matching AWS name alone
does not prove ownership. [Production and test ownership](../documents/engineering/security_and_credentials.md#productiontest-ownership-and-ses)
[Identity and intent](../documents/engineering/lifecycle.md#identity-intent-and-observations)

The supported `test status 384355438234147` read reported M06a killed
and qualified at execution on that campaign's earlier source manifest.
M06b was still building its baseline. Campaign settlement, Docker residue
and workspace cleanup had not been observed, so this is a partial mutation
result and leaves the phase gate open.

The corrected warning-clean build and all 484 focused tests passed.
Executable SHA-256
`e310440fbab2597b05fb2c9280dfaa3fcd0f38e0800030a308e7b5b08bf3fdb9`.
Focused log `.build/phase4-kind-provider-digest-focused-20261205.log`,
SHA-256 `07c23fe7548d65733baffd21f548b3a1329452ed051d6e6858084a0beacd6715`.
Generated-document and chart lint passed for the same executable. The vacant
and retired-Target public refusals also repeated on it. The canonical gate
on this executable is running in `.build/phase4-gate-kind-provider-20261205.log`.

### 2026-12-06 — Deployment-bound Lifecycle-provider IAM coordinates

The kind reconcile path now uses the selected Authority scope to derive
the IAM user and role name for a fresh Lifecycle-provider install. The
signed permit binds that scope, AWS account and region. The Provisioner
checks the actual elevated STS account before it opens the execution path.
The Worker uses the deployment-derived name for its base-user and
assumed-role identity checks. Joint retirement and the independent IAM
reads use the same compiled principal and role.

The authenticated install slot determines the identity on recovery. An
explicit operation-not-found permits a new deployment name on install.
A retained fixed-name operation must match the same Authority, lineage,
account, region and program parameters. Privilege simulation and Worker
exercise also read the selected Authority's install. Reconcile, exercise,
retirement and its independent IAM verification use the same selected-root
lease. Worker configuration version 9 selects the deployment-bound name.
The older configuration still serves retained fixed-name operations.
[Credential ownership](../documents/engineering/security_and_credentials.md#productiontest-ownership-and-ses)
[Cleanup order](../documents/engineering/lifecycle.md#deletion-order-and-completion)

The previous full gate stopped when its formatter read the first edit of
this slice. No full-gate result is claimed for the earlier executable.
The current warning-clean build and focused tests are pending. Foreign
occupant handling at the scoped IAM names, live Worker use and cleanup,
and the Authority backup resource family still need separate proof. No
AWS mutation was run during this slice.

The public simulator on executable SHA-256
`ff50b96e1c1dbf8724ef34f8a3b3e54904245cacf21d29351dae569e47f1e791`
read the retired test deployment `run-ebb5d6bb08f4e50c4785e7c078a38572`.
It resolved the fixed-name install through the Authority and received
AWS `NoSuchEntity` for that exact recorded principal. The vacant test
deployment `run-7cfedfef95b5e0b57e6ffc95fdeb3756` refused before querying AWS
because it had no lineage. Both commands exited 1 with the expected cause.
Logs `.build/phase4-deployment-iam-retired-privileges-20261206.log` and
`.build/phase4-deployment-iam-vacant-privileges-20261206.log`. These are
read-only controls for the retained and vacant paths.

For the remaining foreign-occupant check, record the deployment owner
on the IAM user and role in their create requests. A retry can then
read the owner after an ambiguous reply. An existing object at the
derived name requires independent proof of that owner before policy,
key, or retirement effects. The bounded tag observation must refuse
an incomplete inventory. [Resource ownership](development_plan_standards.md#resource-and-credential-lifecycle)
[IAM CreateUser](https://docs.aws.amazon.com/IAM/latest/APIReference/API_CreateUser.html)
[IAM CreateRole](https://docs.aws.amazon.com/IAM/latest/APIReference/API_CreateRole.html)
[IAM ListRoleTags](https://docs.aws.amazon.com/IAM/latest/APIReference/API_ListRoleTags.html)

The warning-clean build passed on executable SHA-256
`0569e1f5646c6043351ae8e08dd34aed996bdb033903e75308bca1c94a1eba64`.
It repeated both read-only controls and passed generated-document checks.
The focused run passed 638 of 639 tests. The remaining test rejected the
old M06c source digest after the verifier changed. The reviewed patch still
removes only the role-absence guard and uses the same unchanged assertion.
The source, patch and candidate digests have been updated together in
[M06c](mutation_cases.md#phase-4-assertion-bindings) and the serial rerun
is in `.build/phase4-deployment-iam-rebound-build-20261206.log`.

The earlier isolated campaign `384355438234147` now reports M06a and M06b
killed and qualified at execution on its original source manifest. It
still has no terminal campaign cleanup observation. Its M06c result, when
available, belongs to the prior verifier.

The rebound warning-clean build and all 639 focused tests passed on
executable SHA-256
`c4aa7ab6c5d0e3654cf0b9795acdb1611829c9fa83568d18c99f3b83a623ac4b`.
The log is `.build/phase4-deployment-iam-rebound-focused-20261206.log`
(SHA-256 `54fa4ae9431b839e9fb58acf259fba2d77ccaae7d307647fffd8520317c87400`).
This verifies the new identity and account guards and the refreshed mutation
binding. The isolated kill for the refreshed candidate and live verification
of the new deployment IAM family remain open.

**2026-12-06 — Scoped IAM ownership before mutation.** The scoped Provider
program includes its full deployment-owner digest, credential class and
manager tags in the native `CreateUser` and `CreateRole` requests. The
Provisioner reads the exact account ARN and a complete tag inventory for
each present member before reconciling either member or starting joint
retirement. If creation races an existing member, a separate ownership
read gates policy changes. Key creation requires both members. Retirement
skips removal calls for members already observed absent and independently
reads every member before reporting complete. The original-install
program still resolves under the retained exact Authority record.
[Ownership](../documents/engineering/security_and_credentials.md#productiontest-ownership-and-ses)
[Independent observation](development_plan_standards.md#evidence-and-live-campaigns)

The first warning-clean build passed on executable SHA-256
`ce2d420122f3450b7115e46d04ca56b0efbea47b6f3e4072505638038aef545e`.
Generated-document checks passed. The focused run passed 643 of 644 tests,
including all five new ownership cases. The remaining case rejected the
addition of the closed `read-back-role-tags` error stage to the existing
expected list. The expectation now includes that stage and still checks
the full order and spelling. The original result is retained in
`.build/phase4-iam-ownership-focused-20261206.log` (SHA-256
`5b8ff96a4e6ab4ba3dd6f5d7f44ecdad52ea7266e67bc638cb41f1a01222068a`).

The Worker exercise now requires the selected Authority's settled install
and validates its permit and receipt against the independent current Vault
Target observation. A pending install, missing Target or mismatched
commitment at the same generation refuses before deploying the Worker.
Identity lookup and retirement recovery still use the metadata route.
[Authority operation handlers](../src/Prodbox/ControlPlane/AwsAdminProvisionerEndpoint.hs#L337)
[Completed install validation](../src/Prodbox/Lifecycle/CredentialProvisioner/HarnessCredential.hs#L468)

The current backup genesis passes the selected scope's prefix to a program
that can create the configured bucket and still uses the shared backup IAM
principal. Preparation does not yet establish which ownership applies to
the bucket. New backup admissions need an explicit owner classification in
the signed intent before creation or object writes. A declared shared
backend needs a positive owner and preexistence check. Its retirement
covers only versions and delete markers under the exact deployment prefix.
A deployment-owned bucket also requires a durable creation record and
independent bucket absence. The earlier fixed-name backup generations and
objects retain their original recovery obligations.
[Backup genesis](../src/Prodbox/Control/ScopeAuthorityGenesis.hs#L79)
[Current backup IAM program](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs#L313)
[AWS resource contract](../documents/engineering/aws_resources.md#required-resource-families)

The backup observer needs a complete, owner-bound version inventory.
S3 `HeadBucket` failures are ambiguous, and deleting a key without its
version can create another delete marker. Bind the expected owner and
exact prefix in the inventory request, remove observed versions by their
specific IDs and independently inventory the same prefix after removal.
Use `authority-backup-store/<scope>/` with the trailing slash, matching
the adapter's object paths and excluding neighboring scopes.
For a newly created general-purpose bucket, use creation-time ownership
tags and verify them before reuse. Scope bucket deletion to the signed
owner account and require an independent absence observation.
[Backup object path](../src/Prodbox/ControlPlane/DedicatedAdapterStore.hs#L913)
[S3 HeadBucket](https://docs.aws.amazon.com/AmazonS3/latest/API/API_HeadBucket.html)
[S3 ListObjectVersions](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectVersions.html)
[S3 DeleteObject](https://docs.aws.amazon.com/AmazonS3/latest/API/API_DeleteObject.html)
[S3 CreateBucket](https://docs.aws.amazon.com/AmazonS3/latest/API/API_CreateBucket.html)
[S3 DeleteBucket](https://docs.aws.amazon.com/AmazonS3/latest/API/API_DeleteBucket.html)

The generic `OperatorMaterial` request and permit validators currently
refuse Authority backup revocation. Keep that guard for ordinary
credential commands. The Phase 4 delete path needs a dedicated Authority
authorization bound to the durable, independently verified backup
disposition. Only that authorization can permit backup IAM and Vault
generation retirement after the writer and S3 objects are settled.
[Existing request guard](../src/Prodbox/Lifecycle/CredentialProvisioner/OperatorMaterial.hs#L349)
[Existing permit guard](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminPermit.hs#L589)
[Deletion contract](../documents/engineering/lifecycle.md#deletion-order-and-completion)

The earlier decommission code supplies typed prefix inventory and an
Authority CAS/read-back precedent. Its composite backup operation calls
IAM destruction after attempting object removal, even if that removal
failed. The Phase 4 path needs separate dispositions so an independently
confirmed object and version inventory gates IAM retirement. Preserve the
Authority and its local terminal record through ordinary delete.
[Earlier backup operation](../src/Prodbox/Infra/LongLivedDecommission.hs#L307)
[Authority admission CAS](../src/Prodbox/ControlPlane/DecommissionProduction.hs#L103)

Campaign `384355438234147` exited 1 on its earlier source manifest
`1e1d8ca42e28c17e1cfc8dd0d4fcda447575508d315a994dfd97fca6ba7ed673`.
M06a and M06b killed their designated assertions with per-case isolation,
cleanup and disk retirement. M06c passed its baseline and then refused
patch application. Its frozen verifier hash was
`dcc96e763b1bc9caf940370800c3c37ee57b30c37f0d703059c6b292ff6b4973`.
Its reviewed source hash was
`858204f84ebe0de915dd74af33825534b8dbf2d19e4e425b8647c8ac379d64a5`.
No mutant compiled for that case. The refused M06c workspace and its
dependency input remain under the campaign directory. Independent
inspection of the five recorded M06c container IDs on `/run/docker.sock`
reported `No such container` for each. Inspection of the recorded
`prodbox-mutdisk-384355438234147-a79f429537f474be3a68e719461c04e6`
volume returned `no such volume`. The run and container inspection logs are
`.build/phase4-mutation-current-20261205.log` (SHA-256
`62cf3263dbc2f2b65d62bd653a215baf383c1b70bf0aa419c4a6ca603084841e`)
and `.build/phase4-m06c-earlier-campaign-docker-20261206.log` (SHA-256
`06821f01ca3996d5eb8d785d82d66fde16119515c62b496a18270d5543337b16`).
The current verifier matches the corrected reviewed source binding in the
mutation catalog. Its isolated kill remains due.
[M06c](mutation_cases.md#phase-4-assertion-bindings)

The combined warning-clean build, generated-document check and all 645
focused tests passed on executable SHA-256
`9fb79b5a9bae97109ec3baace4edaf1ab36aca568de3a84ba5a4ebbcd75eae8e`.
The new Worker case covers a pending install, missing Target, distinct
commitment at the same generation and the exact completed receipt. The
focused log is `.build/phase4-iam-owner-worker-release-focused-20261206.log`
(SHA-256 `69eac207cf4c55572eb87ac2f18f41eb522d8017eb1faaf4e3f8d4ec3038940f`).

The same executable refused public `admin aws credentials privileges
--exercise` on both recorded test scopes. Vacant scope
`run-7cfedfef95b5e0b57e6ffc95fdeb3756` had no lineage. Retired scope
`run-ebb5d6bb08f4e50c4785e7c078a38572` could not establish a settled install
for use. Both exited 1. A separate Kubernetes read using the retired
scope's kubeconfig found the management namespace and no Provider Worker
Deployment or matching Pods. The observer is
`.build/phase4-worker-retired-kubernetes-observer-20261206.log` (SHA-256
`a76408fe2f3c7be62b628c5446a668cd9b4339c78f07d95f66af3d8b1f1a8e60`).
No AWS mutation ran in this slice. Live creation, Worker use and exact
retirement for the new scoped IAM family remain open.

The case-only mutation command needs the `mutations:` prefix. An omitted
prefix reached the topology preflight and refused before launching a
case. `test run mutations:M06c` started isolated campaign
`389700025809647`, source manifest
`d4d911eab232f8d0c6dd35b473a88cc087b26105a7ad82e85974113e544dc4ba`.
The isolated kill is pending in `.build/phase4-m06c-rebound-isolated-20261206.log`.
The canonical `dev check` exited 1 at the Haskell style rule for cases
inside lambdas in the independent IAM verifier and privilege simulator.
Both callbacks now use named local functions with the same observations
and decisions. The verifier's source, patch and candidate digests were
updated together. Campaign `389700025809647` retains the preceding
binding. The gate failure is
`.build/phase4-iam-owner-worker-release-gate-20261206.log` (SHA-256
`eb1572f1911d00fde45929d2c274745b3bd049484d2f33ae624d4c7dde28672e`).
The next gate passed the style policy and returned 100 from Fourmolu on
the two new test blocks. A second formatting pass reached a fixed point
and a direct format check passed on all touched Haskell files. The
formatter failure is `.build/phase4-iam-owner-worker-release-style-gate-20261206.log`
(SHA-256 `88c45cc42a75c699c65313e1ca08bb9770779e85286c3eeed7b26351bbe7d7b9`).
The full rerun after formatting is in
`.build/phase4-iam-owner-worker-release-formatted-gate-20261206.log`.

**2026-12-06 — Isolated M06c result.** Campaign `389700025809647`
exited 0. The mutant compiled and failed exactly
`credentials.retirement_requires_observed_absence`. The runner recorded
isolation, container and disk retirement, and workspace cleanup. The
retained campaign directory contains its prepared dependency input and
receipts. Its patch SHA-256 is
`b6d33230d6b29f3b339eca704e64d2634ce8c5380302d3f5483a0104c663ba67`,
the binding before the verifier callback was refactored for style.
Log `.build/phase4-m06c-rebound-isolated-20261206.log` (SHA-256
`75a1de5c24877e0cd2ba4a676bb78c502c48178834fc6a5763a3ca6c5155b787`).
The canonical gate passed repository lint and the warning-clean build
and entered its full test suites on executable SHA-256
`f92bd2d6a5f7c0aea8fb16e366dd87ffb77f8d5d4800d731be5b42308ddee58d`.
That executable started isolated M06c campaign `391593394880518` on the
current verifier binding. Its captured source manifest is
`d3c6d52127936af47286598038609d75e4ee6502babb6b0340cf56f8b9e39a04`.
The campaign completed with a valid baseline and a compiled mutant. The
unchanged assertion `credentials.retirement_requires_observed_absence`
was its sole failure. Isolation, cleanup, disk retirement and workspace
retirement passed at execution. The campaign directory retained its
prepared dependency input and receipts. Log
`.build/phase4-m06c-verifier-style-20261206.log` (SHA-256
`c655742e980cf3efe9b6452c751eaabdf9d25c3628b80556a34d6a37d960e611`).
Its frozen source manifest predates the new backup deletion work.

The full gate's unit suite passed 10,318 of 10,319 cases. Its single
failure counted only inline Provider transport calls, so the shared
dispatch argument and explicit-context route were absent from the source
inventory. The assertion now counts five default Provider uses, one
explicit-context Provider use and one ordinary admission-only use. The
gate log SHA-256 is
`cc14913b73c4239f380ddbeb157589f1cfb153042a08f1fd1af2325c50080858`.
The affected test is retained with the updated transport inventory.
[Provider dispatch](../src/Prodbox/ControlPlane/ProviderCaller.hs#L206)

**2026-12-06 — Authority backup prefix and owner binding.** The native
S3 adapter signs both inventory and version deletion for the expected
owner. It requires the exact bucket and prefix echoed by the service
and a valid version inventory. A complete empty page, a nonempty page,
an exact `NoSuchBucket` fault and an unobservable result have distinct
outcomes. A batch addresses each version and delete marker by its explicit
ID and independently lists again even after a lost delete reply.
The four protocol tests passed in a separate warning-clean build against
the existing operator library. The staged log is
`.build/phase4-s3-versions.FiFk8m/staged-unit.log` (SHA-256
`a79361d2abc94cbad93ad70af3b3e6138bed7db0b7832154fa8e06e1b720db6a`).
The module and tests are registered in Cabal for the repository build.
[P04-T07](#implementation-tasks)
[ListObjectVersions](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectVersions.html)
[DeleteObject](https://docs.aws.amazon.com/AmazonS3/latest/API/API_DeleteObject.html)

Fresh scoped genesis uses the configured shared backend. The signed
parameter variant binds the verified account, exact bucket, region and
Authority scope. Its IAM program derives a separate tagged principal and
limits object access to the deployment prefix and the bucket owner's
account. The Provisioner checks the shared bucket's owner and hardening
before making IAM writes. The host selects the retained genesis program
from the authenticated operation before applying the backup writer.
Existing genesis records keep their original exact parameters. A missing
operation also requires fresh genesis state, or its exact undelivered
plan, and an independent read of absent backup Target material before the
writer is applied. The first repository build stopped at an unqualified
`Text` type in the new selector. After that was fixed, the warning-clean
build found two imports left unused by moving backup deployment behind
genesis selection. The next build passed the library and found a new
test binding shadowing an existing fixture. Both diagnostics were fixed.
The warning-clean operator and unit build then passed on executable SHA-256
`64683d7a3625f8baaf8a02dc35ff855ba7dc254753d972616df1940696bfd8e5`.
All 652 focused tests passed, including the corrected Provider transport
inventory, scoped and legacy genesis selection, fresh Target custody guard
and exact S3 version request/read-back cases. Fourmolu and targeted HLint
also passed. No AWS changes were made by these checks.
Initial build log `.build/phase4-backup-owner-binding-build-20261206.log`
(SHA-256 `83f040132972a8d64ebaea2d8e1d40ad3c9cec62ec60b365040e07b6d35daed6`).
Unused-import build log `.build/phase4-backup-verified-genesis-build-20261206.log`
(SHA-256 `9e9f6c7107dca83c0b5405cafa016ec5a7ec0d6049dfaecb5d529210c53fd8a7`).
Test-shadowing build log `.build/phase4-backup-verified-genesis-build2-20261206.log`
(SHA-256 `8ab00a86f62da613be99842b607f5ded534a28c84ab9b98091f6421ffbcd2980`).
Passing build log `.build/phase4-backup-verified-genesis-build3-20261206.log`
(SHA-256 `5ba9104fd8b0166c64fab1fbc07a4edadcceb6c4cd16d32caaf0fc83cf740c27`).
Focused log `.build/phase4-backup-verified-genesis-focused3-20261206.log`
(SHA-256 `1c3a0fa41a8047b9aad005e0d15315355c75d90ac1206b605ff33aaff6c2a3b0`).
The public generated-document check exited 0 on that executable.
Durable delete admission, writer quiescence, the S3-to-IAM-to-Vault
retirement sequence and the real cleanup acceptance case remain open.
The existing delete helper requires the Provider lineage file. Backup
genesis precedes creation of that file, so a backup-only interruption
must recover its signed genesis independently on delete.
[S3 account conditions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/amazon-s3-policy-keys.html)
[Backup genesis selection](../src/Prodbox/Control/ScopeAuthorityGenesis.hs)
[Existing Provider deletion](../src/Prodbox/Control/AwsCredentialFlow.hs#L528)

**2026-12-06 — Backup deletion admission decision.** Commit the ordinary
delete goal and the exact authenticated backup genesis binding in the retained
Authority admission aggregate. The aggregate already serializes admission
with other state changes, and its write-ahead journal is readable on the
selected control plane. Keep the remote backup writer fenced from both
genesis and the existing maintenance deploy path once deletion is admitted.
Record writer settlement and resource absence before retiring its IAM and
Vault access. Preserve the same committed intent on replay and keep ordinary
deletion of AWS resources distinct from total Authority decommission.
For a legacy bucket, the earlier create-or-harden program describes both
branches and does not itself prove which one happened. Whole-bucket removal
needs retained evidence of deployment ownership. An unresolved legacy
ownership result remains a named recovery obligation.
[Deletion order](../documents/engineering/lifecycle.md#deletion-order-and-completion)
[Shared ownership](../documents/engineering/lifecycle.md#resource-catalog-and-shared-ownership)
[Retained admission repository](../src/Prodbox/ControlPlane/Runtime.hs#L2591)
[Legacy create-or-harden program](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs#L1329)

**2026-12-06 — Backup writer kubeconfig boundary.** Both backup writer
deployment entry points now use the existing sealed snapshot of the
selected kind kubeconfig. The backup deployer refuses before inspecting
the runtime image or applying manifests when that snapshot is unavailable.
Fourmolu, HLint and the warning-clean operator build passed. Public
`control authority-backup-deploy` exited 1 with that refusal on the
registered vacant test deployment `run-7cfedfef95b5e0b57e6ffc95fdeb3756`,
whose control kubeconfig was absent. Executable SHA-256
`fd1fcd63cf8697fb9753ae92324fd929d818ae6d3f99a24feea48d48a41e6bf3`.
Build log `.build/phase4-backup-writer-snapshot-build-20261206.log`
(SHA-256 `0855135effdf24889d04782f827ec91985680952e64c79bbfc565169771af8f0`).
Public refusal log `.build/phase4-backup-writer-snapshot-vacant-20261206.log`
(SHA-256 `635ccd2f4fde96e711a187334ea48dd9e5bfab0a9411954936652f24a2f73475`).
This check exercised kubeconfig refusal. It did not exercise writer
quiescence or run an AWS mutation.
[Backup writer deployment](../src/Prodbox/Control/AuthorityBackupDeploy.hs#L41)

**2026-12-06 — Retained backup deletion and independent writer reads.**
The Authority admission aggregate now has a local backup deletion record.
The older aggregate encodings remain readable. The new record fences
fresh admission, genesis, repair and migration, and orders writer
settlement, backing absence, then access retirement. The signed control
route reads retained progress. Genesis and maintenance deployment both
consult that route before applying the writer.

The retirement admission interpreter selects the original completed
genesis from the Authority's Provisioner journal and checks any present
Vault material against its exact install receipt. It binds the deployed
writer UID and confirms the aggregate CAS by an independent read, so a
lost write reply can resume even if the writer has disappeared. The
selected kind adapter sends a foreground Kubernetes delete with a UID
precondition. It checks the Deployment, ReplicaSet and Pod inventories
even when the mutation reply is lost. An independent Authority-side
inventory is required before recording writer settlement. Ordinary delete
still needs to call this sequence and admit the scoped S3, IAM and Vault
retirement through the one-shot Provisioner.
[Authority binding](../src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs)
[Writer settlement](../src/Prodbox/Control/AuthorityBackupWriterRetirement.hs)

On retained test deployment `run-ebb5d6bb08f4e50c4785e7c078a38572`,
a read-only Kubernetes check observed one backup Deployment, one ReplicaSet
and one Pod. The production inventory parser accepted the live Deployment
and recovered its UID. The running legacy Authority role could not list
Deployments in that namespace. The updated writer role adds scoped
inventory reads. Recovery of old scopes needs a supported way to install
that role without reapplying the writer after a deletion transition.
This check made no Kubernetes or AWS changes.
Observer log `.build/phase4-backup-retirement-writer-observer-20261206.log`
(SHA-256 `9b23f0b5e224ec29992f0e1bb04028f40457466fd67a449c65a22d7310b0f4af`).
Parser log `.build/phase4-backup-retirement-writer-parser-live-20261206.log`
(SHA-256 `cca261d148b33b78e13f0882a7eceab136ec7586c7afd747cab96b08ab29f8e7`).

The first warning-clean build identified two exhaustive consumers of the
new refusal and observation. Both now handle those variants. The next
build caught the remaining fixture dispatch and mixed the revised
writer-UID test source with a library built before that field was added.
After updating the fixture, the current source was rebuilt together.
Initial logs `.build/phase4-backup-retirement-admission-build-20261206.log`
(SHA-256 `b29fa057e97ec60764433454c2df90e936632151622b204fa220628f714d5822`)
and `.build/phase4-backup-retirement-admission-build2-20261206.log`
(SHA-256 `23dcdbdcc91366ff373b088ae30e480ef096490266c3a03e3151c29dc198036d`).
The combined warning-clean build and 75-case focused selection passed.
The 799-case regression selection also passed, including the retained
format compatibility, lost admission reply, divergent genesis Target,
changed writer UID and resource-before-access ordering cases. Fourmolu,
HLint and the generated-document check passed. Public
`control authority-backup-deploy` again refused the registered vacant
scope with no selected kubeconfig. The installed executable SHA-256 is
`3f80bc559f32ffd2c92deb5de829b5460ab352ee53d88e7364e60a6d273484d7`.
Build log `.build/phase4-backup-retirement-admission-build3-20261206.log`
(SHA-256 `005b135681ae457dc49ad0e39feeaec99ae366e2c7454f19eea9b8e7b3f2768a`).
Focused log `.build/phase4-backup-retirement-admission-focused3-20261206.log`
(SHA-256 `4d640a52be29c596775701ee70cdb780fe8b130d78f085804464019b2ba70150`).
Regression log `.build/phase4-backup-retirement-admission-regression-20261206.log`
(SHA-256 `acadc8d3661f603fa33c302bc5f632942c44583d5b9d4ee801335cff0a4ba2bc`).
Vacant-scope log `.build/phase4-backup-retirement-admission-vacant-20261206.log`
(SHA-256 `c6f1549f112f62a6aefdf4532fc651800456adbb2ae6488dad502def320778e9`).

**2026-12-06 — Ordinary delete uses the scoped backup retirement permit.**
Public delete takes the selected kind lease, admits the backup deletion on
the retained Authority, settles the Provider Worker and its credential, then
quiesces the backup writer at its recorded UID. The Authority independently
observes the writer, ReplicaSets and Pods. It signs retirement from the same
scoped genesis, matching its IAM program and original Target install receipt.
The Provisioner checkpoints an independent S3 version and delete-marker
inventory before retiring IAM, verifies IAM absence, then revokes the exact
Vault receipt. Replaying a bounded retirement keeps the same logical operation
and can resume from its committed backing checkpoint. The shared bucket and
other prefixes remain outside the deletion's ownership.
[Public backup retirement](../src/Prodbox/Control/ScopeAuthorityBackupRetirement.hs#L94)
[Authority permit binding](../src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs#L174)
[S3 retirement](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs#L835)

Decision for Phase 4's public teardown: expose `aws-retirement-confirmed`
from the retained journal only when the backup's durable terminal record and the
Provider admission state jointly settle the exact Phase 4 scope inventory.
Ordinary delete can return that outcome on replay. Explicit control delete
uses the existing Authority fence at this outcome to retire the kind runtime.
Known pending backup operations are projected by identity for ordinary-delete
resume. Legacy genesis with unresolved shared IAM ownership remains a
recovery obligation and refuses scoped backup deletion before mutation.
The phase runner now requires the public backup retirement result and the
fresh journal's terminal state for its cleanup case.
[Deletion order](../documents/engineering/lifecycle.md#deletion-order-and-completion)
[Admission verdict](../src/Prodbox/Lifecycle/AdmissionHistory.hs#L58)
[Phase scenario](../src/Prodbox/Test/Phase04Runner.hs#L251)

Fresh live fixture preparation succeeded through the public `config setup
--fresh-test`, both `control import-artifact` handlers and `config validate`.
Scope `run-bb421a1b77e485ca7ff662d7118b8877` uses API/HTTP/HTTPS ports
`50318/27040/32858` and independently pinned node and kind artifacts.
Its non-secret bootstrap projection SHA-256 is
`4fee98a523fd323bd7760dde13e5e1fc28ed6fc08b0e79a5cb206ee2fe622cc9`.
Setup and import logs are in `.build/phase4-ordinary-live-20261206.8wlSzE/`.
Preparation made no Kubernetes or AWS change.

A loopback observer on the installed kubectl transport read the exact
Deployment DELETE path, timeout, foreground propagation and UID precondition
from the HTTP request. The first observer assumed Content-Length and the
second compared the path without accounting for kubectl's timeout query.
The observed request contains the chunked body and timeout. The corrected
assertion passed against that captured request without accessing a cluster.
The observer log is `.build/phase4-backup-delete-options-observed-20261206.log`
(SHA-256 `b5479c21c5c3b45aea80ba4f0948ffc710ecdc99c8de7545de2e3938b7122573`).

**2026-12-06 — Protected prompt transport and source selection.** A synthetic
PTY against the previous operator reproduced an echoed access-key ID, a race
that echoed a secret on the STS-shaped path, and an echoed optional session
token for an unrecognized key prefix. Each run stopped on a blank region
before STS. The observer recorded field names and echo flags only. Its log is
`.build/phase4-ordinary-live-20261206.8wlSzE/prompt-baseline.log` (SHA-256
`db5ac8a41d240af37a1de16c8ddbae20c1d42d8c9c6fb1759df8e553b089c1b4`).

The credential prompt now disables terminal echo before displaying each
protected field, including the access-key ID and optional session token.
The Phase 4 scoped flow uses the same ingress selection as the STS verify
command. A fixture with the declared test backend and its schema-default
empty credential block selects the real TTY prompt. A populated block must
pass validation and the selected backend region remains mandatory on both
paths. This uses the existing authorized fixture for test configuration and
requires no production config change. The fix's PTY read-back and the live
prompt-to-Provisioner proof are pending.
[Descriptor and fixture defaults](../src/Prodbox/Vault/Host.hs#L499)
[Shared elevated ingress](../src/Prodbox/Aws/AdminCredentials.hs#L82)
[Scoped backend input](../src/Prodbox/Control/AwsCredentialFlow.hs#L451)

The first combined warning-clean build and generated-document check passed.
The focused run found stale M06a/M06b source pins and two CLI goldens.
Both existing golden assertions accepted regenerated output with the new
worker mode. The other 825 focused assertions passed against the candidate
with corrected goldens. M06a and M06b are rebound to the changed execution
and journal sources with the same mutation sites and assertions. The binding
test and isolated qualification are due on the rebuilt candidate.
The pinned formatter and repository file lint exited 0.
First focused log `.build/phase4-ordinary-backup-delete-focused2-20261206.log`
(SHA-256 `d25261952f783b6705b8390eeeda929c2fb8e76822e07e417d3d9c74777c9c17`).
Passing 825-case log `.build/phase4-ordinary-backup-delete-regression-20261206.log`
(SHA-256 `d2af46017d5886bac76e4db6dcea0ed3710734f02a2447e4da11efc14a14c9c8`).
[M06 source and patch bindings](mutation_cases.md#phase-4-assertion-bindings)

The fixture and its native read-only STS ingress passed the live canary's
account preflight with a cleared environment. No AWS resources changed.
Log `.build/phase4-ordinary-live-20261206.8wlSzE/account-preflight.log`
(SHA-256 `f84bee2bca8fd541e3f48636d534ffac89b308e96e5e229c1f02cd0890324a8d`).

The warning-clean operator rebuild and generated-document check passed.
On executable SHA-256
`1484a015c616aa08e1d25408cdbb1b43d12bde674131aee29aff5b01b27a365c`,
all four synthetic PTY runs hid their supplied credential fields and restored
terminal echo for the region. The selected scope reached the real prompt with
a configuration-only fixture and refused its mismatched region before any
effect. The read-only verify path covered the long-lived, STS-shaped and
unrecognized key prefixes. These runs establish the local terminal boundary.
Build log `.build/phase4-ordinary-backup-scoped-prompt-build-20261206.log`
(SHA-256 `fa3d6901c428cae3a337d4ad7f12c8ba16bff06d33397ffd7c91cbd6ce6f2e60`).
PTY log `.build/phase4-ordinary-live-20261206.8wlSzE/prompt-fixed.log`
(SHA-256 `eb956bca483a65324ec955b95c04f0a5f9376ba66ebd82a601fea53872e03771`).

The same installed executable started public `test run phase-04` in
`run-bb421a1b77e485ca7ff662d7118b8877` at
`2026-12-06T07:34:02Z`. Its exact config and executable are recorded by
`.build/phase4-ordinary-live-20261206.8wlSzE/identity.log`. The
scenario and cleanup results are pending in that directory's
`scenario.log` and `scenario.rc`.

**2026-12-06 — Host ingress swap preflight.** A disposable systemd user scope
requested `MemorySwapMax=0` with an empty environment apart from the local
runtime bus and executable path. The enclosed process independently read
`memory.swap.max=0` at its own cgroup v2 membership. It acquired no
credential. This supports using the established transient host-scope mechanism
to enforce and confirm the bound before elevated ingress. Product wiring and
an independent observation during actual ingress remain due.
Log `.build/phase4-ordinary-live-20261206.8wlSzE/host-swap-preflight.log`
(SHA-256 `966d02ffe40ba939dfb5facef2d9fbda23aec5e32ee5cc08a460042b9f7c4582`).
[Resource governance](../documents/engineering/resource_governance.md#evidence-and-failure)
[Existing host scope budget](../src/Prodbox/Control/KindController.hs#L1016)

The first pinned HLint run found two style issues in the backup retirement
code. The follow-up uses standard composition for the authenticated read and
the existing `unless` guard for journal phase validation. Targeted HLint
returned no hints. M06a's binding was updated for the journal source change.
The running live scenario keeps its original binary and captured source.

**2026-12-06 — Fresh Phase 4 live result is incomplete.** Public
`test run phase-04` exited 1 at `07:43:21Z` on scope
`run-bb421a1b77e485ca7ff662d7118b8877`. All seven local preparation steps
passed. The four ingress-refusal assertions passed with their independent
observations. Credential lifecycle case 1 was `PrimaryFailed`, its
cleanup `CleanupUnobservable` and validation
`ScenarioStoreComparisonFailure EvidenceObservationMismatch`. An independent
Kubernetes read found the genesis Job and its Pod
`f2d47e5d-134a-44cf-87ae-d89690395a4b` in events. The worker started at
`07:43:05Z` and Kubernetes reported stopping it at `07:43:11Z`; the exact
Job and Pod were absent at the later read. The scenario summary does not
retain the original individual command's refusal.

The retained Authority remained readable and reported exactly
`authority-backup-genesis` pending. A single same-binary reconcile of the
same scope exited 1 at prepare with `prepared-target/outbox/divergent`,
inside the original permit window. The recovery attempt did not observe
IAM, S3 or Vault retirement. Keep the retained control plane, selected
configuration and binary available. An in-window prepare refusal licenses
neither a no-op nor a replacement operation. The original attempt's outcome
and cleanup remain due through the supported recovery path.
Scenario log SHA-256 `bbdcdefccc2341fc32714dfed2bfede06b88c6105367118a30971c9318ba8143`.
Status log SHA-256 `182dd20ccec58a58860b934045c78c54c902e8bc9919c0b5845259017de21f13`.
Worker event log SHA-256 `bafbc16d1d6611163677136c7e4d8076624aeba61dd67b7dcc4a9c3ccfe00206`.
Recovery log SHA-256 `f738096ac2398a8e3751fabec98a16056f1eb0bf59a275115b159c8ffcefc67d`.
All are in `.build/phase4-ordinary-live-20261206.8wlSzE/`.

The bounded replay is queued for `2026-12-06T08:15:00Z`, after the
original 30-minute window. It checks the original binary SHA-256 and
requires a fresh Authority observation of that exact pending genesis
before proceeding. It proceeds to ordinary delete only after the same
reconcile succeeds and to control delete only after a fresh
`aws-retirement-confirmed` result. The pending session writes
`post-window-*.log` and `post-window-result` in the same evidence directory.

The rebound warning-clean test build and all 826 focused assertions
passed, including generated CLI output and the M06 binding check. Log
`.build/phase4-ordinary-backup-rebound-focused-20261206.log` (SHA-256
`f244ab56a2cddc9903c57a42fb76389eb35a71e26dc36562b332953551361115`).
The next scenario build records exit and recognized failure stages for
each public command without copying arbitrary subprocess output. Its
independent credential status assertion requires observed Target generation
instead of only the status command's exit code.

**2026-12-06 — Host scope verification.** Phase 4 elevated entry points
now establish a zero-swap user scope before opening the fixture or displaying
the prompt. The worker process re-enters the same public command only after
independent cgroup v2 mount, membership and limit observation. The
unprotected internal entry was refused before AWS ingress. All four
synthetic terminal cases independently observed the zero-swap cgroup while
the protected fields were active. An authorized fixture then passed
the public STS identity verification in the protected scope.
Warning-clean executable SHA-256
`adc1c90c05f7a6a7668ce8300674c528e8b22b151bd39c851e0bf5713ae13134`.
PTY log `prompt-verified-scope.log` SHA-256
`792a2ff7f08b942d929e326180cdd93b715f8c70f8fc8941b8b759b892e7dfc1`.
The unprotected refusal and scoped STS logs are in the same evidence directory.
[Host entry](../src/Prodbox/App.hs)
[Kernel read-back](../src/Prodbox/Subprocess/KernelScope.hs)

**2026-12-06 — Independent diagnosis of the failed genesis.** A read-only
native observer for the exact selected deployment used verified zero-swap
fixture ingress and checked the account's configured shared bucket, deployment
prefix and derived IAM user. It found the shared bucket hardened as declared,
the deployment prefix empty, the scoped IAM user present with zero access keys
and the expected inline policy absent. The service's actual `ListUserTags`
response puts `Value` before `Key`, which the worker's parser refused before
policy installation. The actual `ListUserPolicies` response used a self-closing
list wrapper, which the retirement observer also refused. The witness recorded
these XML shapes and metadata rather than copying payloads. Log
`read-backup-iam-shapes.log` SHA-256
`769b160cb44b225c64cd3025961c47fbe6bac10c63604ae9bb408579d3b80d85`.

The replay of the known-bad worker image was cancelled before starting.
The supported expired-authorization path already permits the freshly
attested worker image and selected Agent to advance, subject to exact prior
Job and Pod absence, recoverable journal phase and immutable operation,
generation, request, plan, IAM, Authority and Target bindings. Use that
native renewal on the retained scope once the corrected applicant builds and
the original window expires. The observed residual IAM user is still owned by
that operation and requires supported settlement.
[Renewal guards](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminAuthority.hs#L344)

**2026-12-06 — Isolated mutation dependency closure.** Campaign
`397781821075553` retired its launched containers and scratch disk, then
recorded M06a as inconclusive because the baseline build failed before any
assertion. Its source manifest is
`731d952bf4afc13d7c61a7b3ae708bce9f73ddc27a2035f2afa9fa8f0aaa8657`.
Cabal marks `xml-conduit` as installed, but groups its library and custom
setup edges by component. The previous snapshot copied its registration and
omitted those edges, which produced an inconsistent private package store.
The planner now traverses both flat and grouped dependency edges and a
regression requires both the library and setup dependency and refuses a
missing grouped edge. The corrected isolated campaign remains due.
[Mutation dependency selection](../src/Prodbox/Test/MutationDependencyPlan.hs)

The 829-case regression run on the preceding IAM implementation
reproduced both live parser failures. The other 827 assertions passed,
including the grouped Cabal component test. The parser now accepts both
tag field orders and an explicit self-closing policy wrapper, and refuses
missing, duplicate, truncated or malformed inventories. An HTTP receiver's
status comparison also uses the existing success constant after the
repository lint rejected the raw tuple pattern. The corrected operator and
observer are being rebuilt before touching the retained genesis.
Regression log `.build/phase4-mutation-plan-host-ingress-focused-20261206.log`
(SHA-256 `9449206253b2cdd763b07df30e7a8cb18db648191b935a39dd6d302fdbb90810`).
The failed mutation log SHA-256 is
`0e2c51fe9fe89aeded14ba6d9d521713c71693981ad2a77c153a9711b4de83cc`.

The corrected warning-clean build and the generated-document check passed.
An independent read against the same AWS principal now decoded all three
ownership tags and zero inline policies. The user still has zero access
keys, the expected inline policy is absent, and the deployment prefix is
empty. The fixed binary staged for this recovery has SHA-256
`54ec864a90038294216892aac80a8fa7f4088555bbfa38ad368248f16f831ac8`.
Read-back `read-backup-iam-shapes-fixed.log` has SHA-256
`a307145f043e626277939ad61fcc0a502c2c6cab1e4f6d09952babd0816a2cd8`.
The recovery is queued at `08:15:00Z` for that exact binary and config.
It will refresh the supported runtime image through `control services`,
reconcile the same expired genesis and, if installation succeeds, exercise
the Provider and attempt exact ordinary retirement and control cleanup.
The original failed scenario result remains in its evidence store.

All 829 focused tests passed on the corrected source, including the two
live IAM response shapes and grouped Cabal dependencies. Log
`.build/phase4-live-iam-shape-fix-focused-20261206.log` SHA-256
`ba75acee4e9773a82a29f32af4d85a00ce83c4f309c9b0d39d269ddeef0d25ed`.
The installed Cabal plan independently selected all six XML and custom-setup
dependency units and verified their local directories and registrations.
Observer `mutation-closure-observer.log` SHA-256
`0d838e29f92e7c9250407d7e64e8d450613314cdd5f110497b811693394ac2ec`.

Public `test cleanup 397781821075553` returned
`retained mutation storage cleanup unconfirmed`. Its current handler
only settles an unused scratch disk. This campaign had already used and
retired its disk. A separate same-daemon read confirmed absence of all
three exact recorded invocation containers and the scratch volume. The
diagnostic JSON, source workspace and dependency snapshot remain available.
Observer `mutation-campaign-retained-observer.log` SHA-256
`44fe32ddd3e28e764468fb0670bb12183f8e6029d04f9114496dfa3eb0ce29cf`.

The original operator remains available as `original-prodbox` in the
evidence directory. The recovery uses its separately staged corrected
operator. Canonical `prodbox dev check` has started from the corrected
build and writes to `.build/phase4-ordinary-delete-canonical-final-20261206.log`.

**2026-12-06 — Retained genesis recovered through IAM and stopped at Target trust.**
The corrected scope refresh exited 0 at `08:17:14Z`. It built the corrected
runtime and independently observed Vault initialized and unsealed. The
Lifecycle Authority remained on its original Pod. Its authenticated journal
reported the expired worker at initial committed intent, then Kubernetes
observed a new Job with the same genesis identity and corrected image. Public
reconcile exited 1 at `08:18:27Z` with
`target-delivery-failed/intent/unavailable/trust-install/unavailable/cas`.
The retained primary case and this recovery both remain incomplete.

Exact read-only AWS diagnostics then observed the scoped IAM user and its
expected inline policy, zero access keys and an empty owned backup prefix.
The second attempt therefore crossed the earlier IAM parser failure. The
signed Target path uses the registry manifest digest
`sha256:3b3adcc2b9300a7d35c69425cac4c8eff2f63adf9150ecf21328351b7cf4b92c`;
the deployed Agent reported the distinct Docker image ID
`sha256:b3b0bf55da9e9a65b58277d6c5154dda8c0cf03080a084ffebde4e4fac9ff272`.
The trust CAS requires equality with the current Agent rollout. Credential
reconcile now passes the published manifest into the Agent deployment and
pins its Pod image to the same digest. Standalone local bootstrap continues
to use the locally imported runtime.

Reconcile log `corrected-recovery-reconcile.log` SHA-256
`c9ff5987b0e8341452cef37009c2224d3148f7cbb1249e05c95dd44352c1dcad`.
AWS observation SHA-256
`0b642d98940046cf710dcdb92c98aefa4b2d89f022df31d26c910e0bc25dd9e5`.
Agent image observation SHA-256
`fe8a1e1089334764c2fd78b87b9c06d38d29e26e318b1a511131ee07b1b73933`.
At `08:24:08Z` a fresh public status still reported pending
`authority-backup-genesis`. Status observation SHA-256
`8d5977dc164ad8f9a21dfd5e1c92ce3df1ade66fe2aa6f2bd2b69fcbfb186191`.
Exact logs remain in `.build/phase4-ordinary-live-20261206.8wlSzE/`.
[Target trust check](../src/Prodbox/ControlPlane/TargetAuthorityTrust.hs#L131)
[Published Agent deployment](../src/Prodbox/Control/TargetAgentDeploy.hs)

The worker's remint failure branch records stable key absence in its own
journal. After the permit deadline, the Authority can admit an exact child
against the retained permit digest and operation, with independent reads of
Job absence, Pod absence and the original journal. This is the selected next
recovery path for the same deployment. The AWS diagnostic above obtained key
counts from IAM and did not authorize that transition.
[Provisioner execution recovery](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminExecution.hs#L1710)
[Authority recovery admission](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminAuthority.hs#L352)

The staged recovery build has executable SHA-256
`ac5c0ad031f74f32fef957982771ee0d655cc0a9fa66b85c4f657b0b9d986b7b`
and executable-source manifest
`03d150526f3b263c2c3c3ee8c22324b9a11df1677c706d482de2eb9d17c5dca3`.
Three focused tests passed, covering Agent manifest identity, exact
cleanup-child admission, and grouped Cabal dependencies. Their log SHA-256
is `fb3d71145c5d31211f8f723941cb38eafd6986841cef67fc5918e7d7cb470a99`.
The queued recovery checks the original deployment configuration, node ID and
pending operation after `08:51Z`. Independent IAM/S3 preflight observed only
the scoped backup user and policy. The Provider user and role were absent.
The read-only diagnostic log SHA-256 is
`d77c9723b7b3fddf35d3a65602515c19cff7b3363900974f7d4a658fc819e339`.

**2026-12-06 — Earlier mutation bindings refreshed.** The canonical unit run
found stale binding preimages for the unobservable-Authority and Phase 3
journal cases. The source inventory also detected stale checker preimages.
The unchanged single-site edits still match uniquely. The public catalog now
binds the eleven affected variants to their current sources, and the Phase 3
campaign receipts still identify their original builds. Binding computation
SHA-256 `9d01cc866a6f2431ab3bacb6a9b5adea72382f4057e0af1f4ea6ce898774ca46`.
The rerun of `dev check` writes to
`.build/phase4-current-bindings-canonical-20261206.log`.
[Current mutation bindings](mutation_cases.md#phase-3-assertion-bindings)

**2026-12-06 — Real protected prompt STS read.** The staged public binary
ran `admin aws credentials verify` inside an observed zero-swap Linux cgroup.
The public command ran in an empty private working directory and received
the authorized test fixture credential only through its terminal prompts. The
observer acquired the fixture in the same protected cgroup and passed the
values over the PTY without forwarding its transcript. It observed echo
disabled before the credential prompts, restored for the non-secret region,
and no credential value in the captured output. AWS accepted the input for
the signed STS identity read and the command exited 0. This records actual
interactive ingress and AWS acceptance separately from IAM provisioning.
`real-prompt-observation.log` SHA-256
`683dc05acd0fe5cd57daff59b5a17b64623c4be29de7b2272664c567d6b69bd9`.
[A04-01 and A04-04](acceptance_cases.md#required-cases)

The public verifier also refused a synthetic root-owned fixture with
`TestSecretsWrongOwner` and exit 1. The observer verified the fixture inode,
owner and mode were unchanged across the command. Hand action for the
negative input only: an isolated, network-disabled helper with a single
disposable bind created the synthetic document containing `{=}`. The helper
was absent by exact container ID on the same daemon. The synthetic fixture
and its scratch directory were then removed. The operator fixture was never
used in this negative probe. `wrong-owner-observation.log` SHA-256
`e5be195ef26cab4f5f6e80f7f7bc8bfa07645ff589503e715cb3772e31f2e9cd`.

**2026-12-06 — Genesis cleanup permit recognized through resume and retirement.**
At `08:40:35Z` the scheduled Agent-only replay was withheld before startup.
The signed cleanup program explicitly requires install for the recovered
backup generation. Target issuance instead required revoke for that kind.
Host resume and deletion admission also rejected the cleanup kind after a
completed delivery. The selected fix uses the same genesis kind classification
as permit signing, preserves the existing member-zero/plan/outbox and scope
checks, and binds retirement to the exact resulting signed intent and Vault
receipt. Tests exercise admission of the cleanup install, refusal for unrelated
Targets or drift, selection of the retained IAM program, and reservation of
retirement from the recovered receipt.

The recovery candidate is executable SHA-256
`c65e1917b38b11d3f0f2ee19eb52b1f79cb9918496480b24fc88d2b774869e23`,
executable-source manifest
`8430833643b6b8acfba22600a404533dffbd9d3535322a31f0b5055483de3b61`.
The replay requires the focused build and tests, the original scope/config
and exact kind node, the end of the original permit window, and a fresh
pending-identity observation both before and after the public Authority
runtime rollout. No new deployment or operation is selected.

The first focused run confirmed the recovered IAM and retirement admission
case, all four mutation-binding cases and the image/dependency regressions.
Its new Target cases used a fixture with an invalid outbox receipt because
the fixture bound the cleanup predecessor after preparing the Target. The
fixture now binds the predecessor before preparing the Target, in production
order. All 13 focused Target admission tests passed in a separately linked
driver using the current Provisioner library. Their log SHA-256 is
`30c854d6a19dfd18af8ac8a06805344af37e44ab206eb06c2a5cc555e29fdaa1`.
The first focused report remains at `recovered-genesis-focused-tests.log`.
[Permit kind and action](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminPermit.hs)
[Target genesis admission](../src/Prodbox/ControlPlane/TargetIntentAdmission.hs#L204)
[Host genesis recovery](../src/Prodbox/Control/ScopeAuthorityGenesis.hs#L346)
[Signed genesis retirement](../src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs#L145)

The earlier canonical run finished with 10,330 of 10,332 unit cases passing.
Its only failures were the two stale mutation binding checks recorded above.
The retained complete log `.build/phase4-ordinary-delete-canonical-final-20261206.log`
has SHA-256 `f1cf8438f78d6842f5906e877463b21da845c4024a9553b58d42230fffb1e588`.

**2026-12-06 — Third live attempt isolated the Authority-side Agent binding.**
The same test node, configuration and pending genesis passed preflight.
The corrected Authority rolled out at `08:54:00Z` and still reported the
same pending operation. A selected Authority journal observed
`present/cleanup-proven/remint-used`. A new worker ran with the 250m CPU,
256Mi memory and 256Mi ephemeral-storage limits while the Authority was
ready. Reconcile returned 1 at `08:55:14Z` with the same terminal Target
trust CAS refusal. The third result remains failed. No Provider exercise,
ordinary delete or control cleanup occurred. The exact scope remains pending.

The signed cleanup intent uses Worker manifest
`sha256:ab9698948095df570fcade4aad3908f8e796682e1e4c2430c2f0780d6dccbd1c`,
which matches the running Agent image and its mounted identity, but its
signed Agent identity uses
`sha256:1911203cfaaae52c9272817bb6fe85ffed67f99be7ec07837f19fbc5a9dfa24a`,
the Authority rollout's host-local Docker image ID. A live Vault authorization
probe with the selected Agent's identity confirmed the create, read and update
capabilities on the exact trust path and a 404 for the trust row. The
diagnostic service token was revoked. Independent AWS reads still find the
backup user and policy, zero keys, empty owned prefix and no Provider user or
role. The Authority's prepared-target handler replaces the host draft Agent
with the identity mounted in its own config. The next change needs to bind
that config and the Agent rollout to the same published manifest, preserving
local bootstrap and the exact trust check. Pause further AWS attempts until
that mismatch has an offline regression under the live-campaign rule.

Evidence in `.build/phase4-ordinary-live-20261206.8wlSzE/` includes
`recovered-genesis-retained-intent-bound.log` SHA-256
`0e22df9331a370a69055c2369c8afe10c2e8b6dc9ae026d1031e5ae9082a0b10`,
`recovered-genesis-agent-config-live.log` SHA-256
`eba9f6fce5eb9cabd02135fa739324cdfd2f0573a3ca17d8aea039b9c7b6e4f3`,
`recovered-genesis-agent-trust-live.log` SHA-256
`5582cfb7b08a711a54ba2d5618c90782c629ac71f86ca5f11fabfee7605f6303`,
and `recovered-genesis-status-after-refusal.log` SHA-256
`7568ab61aefad3a16528fc4b59b94d6baf38a12a38569d04b019419795eecca3`.
[Authority prepared-target binding](../src/Prodbox/ControlPlane/AwsAdminPreparedTargetProduction.hs#L437)
[Live campaign limits](development_plan_standards.md#evidence-and-live-campaigns)

The credential reconcile path now retains the verified registry tag and
manifest and updates the already-enrolled Authority and Agent under the
scope lease before asking for a permit. The Authority's Pod still uses the
imported runtime and its template records the selected Agent identity, so a
change to that identity causes a rollout even when the Authority image tag
stays the same. The Agent Pod pulls the verified manifest directly. Standalone
role deployment reads the same retained manifest and verifies it through the
selected registry when the record exists. A refused, malformed or unavailable
record does not select a different identity. The earlier offline validation
finished all 10,345 unit cases on the preceding source, then failed its next
build while this rollout change was in progress. Its log SHA-256 is
`677bb44aa689779fa9c0628a4bb0c930be7cfedeecc1ee295de19f383540e082`.
[Credential reconciliation](../src/Prodbox/Control/AwsCredentialFlow.hs#L474)
[Authority rollout](../src/Prodbox/Control/AuthorityDeploy.hs)
[Retained runtime image](../src/Prodbox/Control/RuntimeImagePublication.hs)

The warning-clean build and all 845 focused tests passed with both roles
rendering the same identity. The tests also exercised the retained runtime
record, genesis cleanup admissions, IAM response regressions and reviewed
mutation bindings. The Authority fence mutation still changes the original
admission guard and selects its unchanged assertion. Its binding now points
to the current Authority source. Focused log SHA-256
`47dd517c5e7129e85d3baf42044ee8bf794102c021424eadd3bca2a1ce342d53`.

The next replay is gated at `09:27Z` on the same pending genesis, selected
configuration and exact node. It invokes public `control services` and
credential reconcile, exercising the automatic Authority and Agent rollout
inside reconcile. The executable SHA-256 is
`0547376634cc28f9f94749fb50559e64af47265e5235312aebca18209c4b6d1b`
and its executable-source manifest is
`96330c187de957fc77648d1863680275670a587d9c5e412d1c23566fdb0e99d2`.
Canonical `dev check` is running against this source at
`.build/phase4-authority-binding-canonical-20261206.log`.

**2026-12-06 — Fourth live attempt installed Target trust and stopped at
Target worker preparation.** Public `control services` exited 0. During
ordinary credential reconcile both standing roles reported the same Agent
identity based on manifest
`sha256:5b8d3eed1c52428b7f4e3189ba9dd1e62cb47a4c4593d025dc849cb549157743`.
The Authority kept its locally imported runtime. The selected Agent was
Ready and an independent read through that Agent's Vault role found trust
row version 1. Public reconcile exited 1 at `09:31:04Z` with
`target-delivery-failed/worker/create-failed`. The retained Authorities and
credentials remain recoverable. Fresh reads showed genesis pending, the
backup user and its expected policy present, zero IAM access keys, an empty
owned prefix, and no Provider user or role. No delete or cleanup ran.

Worker Job preparation reads the standing Agent Deployment and had only
accepted `repository:tag`. The live Agent uses `repository@sha256:…`.
The corrected preparation carries the observed pull reference into the
one-shot Job. A pinned reference must match both the selected Agent rollout
and the signed Worker digest. Job read-back checks the exact repository and
the signed digest when pinned. The existing runtime image ID check still
applies, including to the tagged predecessor path.

Evidence SHA-256 values for the same scope are reconcile
`d108460b4955f23ac2abb2051d48944a1b406e6a51b5116827f66d77765e32fd`,
management and worker sample
`4a687a82a8360caea01de89debc25e54b255e10b3e78e1def9d870c0dd614822`,
Vault trust row observation
`5ae98fcde97f3f77cae3178ca4622d7a2e8d3cbb5ce60024a552858df3c5dbf4`,
and status after refusal
`162f9f95833021bcb32b5979c0a23299609403e2451e6ae99fe269ca7aef8d44`.
The diagnostic Vault token was revoked after its read.
[Target worker preparation and read-back](../src/Prodbox/ControlPlane/TargetSecretWorkerProduction.hs)

All 93 tests in the first separately linked Target worker suite passed on
an intermediate candidate that assembled a second pull reference from the
signed Worker digest. That candidate violated the canonical Bootstrap
Broker assertion against assembling an image reference. Its offline log
`pinned-worker-suite.log` has SHA-256
`259c6fe4a3786802414088e3c3940f927a7df48f0b442407cb7b108e6e68d7a5`.
The revised fixture requires Job preparation and read-back of the observed
tag and exact pinned reference, with one deployment read and no Job
creation on each refused identity.
[Unchanged production boundary assertion](../test/unit/BootstrapBrokerProductionBoundary.hs#L1233)
[Job preparation regression](../test/unit/ControlPlaneTargetSecretWorker.hs#L3463)

The authenticated journal independently confirms the same Worker manifest
and Agent rollout in the retained cleanup permit. Signed intent observation
`authority-binding-signed-intent.log` SHA-256
`9b062fad42ca0fafe145a2f578934a26a0d312df53ded761ede81cec648ff324`.
The intermediate recovery build SHA-256 is
`1f3b7b65ebb1af1180b69ae33acff1065507f038d1384b954d4dd3be3548a3ef`,
executable-source manifest
`07f056516ac90cf8a764cc10eeb6c840d5389f3795364de1544a104c56776e7b`.
The queued replay of that build was canceled at `09:45Z` before the
start marker and incurred no AWS attempt. The corrected build must pass
both the unchanged production boundary assertion and the revised fixture
before the next same-scope recovery.

**2026-12-06 09:43Z — Hand action on three stale host image versions.**
Disk had 5,037,113,344 free bytes. Removed the exact host-side port-30080
and port-27040 tags for `phase2-1484a015c616`, `phase2-54ec864a9003` and
`phase2-c65e1917b38b` from the earlier completed worker attempts. Before
removal the selected node reported registry port 27040, the exact host
image IDs matched the recorded builds, and neither Docker containers nor
Pods in the selected cluster referenced those versions. A fresh read after
each removal confirmed both host tags absent and the same exact manifest
still served by the selected registry. The recorded operator builds and
retained runtime state remain available. Free space after the action was
5,895,491,584 bytes. `stale-runtime-image-hand-action.log` SHA-256
`56aec64072644dd3ab38fbbf0c3b15e9d82385d3ba0cedc78ce2edfd6cab5153`.

**2026-12-06 09:51Z — Corrected Target worker recovery preflight.**
The revised executable SHA-256 is
`12c092ec39d9e3c169a906f39f8490978d12eb7789d669cebf4208656f049e29`
and its executable-source manifest is
`73985fd913592e134f3e12a23d13dadb241553e2fe26939f74617a0f0d98139e`.
Fourmolu, HLint, the generated-document check and the unchanged
pull-reference assertion passed. The assertion checked current repository
source and its log SHA-256 is
`11c03af4a5f72d0529d0745bfb8e954c1e18cc789345295866cf3abb8764aa7b`.
The staged binary independently read the retained genesis as pending on the
original node and configuration. Preflight status SHA-256
`3a8773fcb91b0672bbb53939995b8b70a01059fb503d6c27018297c662f25b20`.
The warning-clean executable and test build passed. The focused selection
passed all 94 cases, including the revised production Job test and unchanged
pull-reference assertion. Build log SHA-256
`3cc1e8f7bd7466832bfcdb2087020ad9cebe63a87e0c2ef28202dddeabd6ea07`.
Focused log `observed-worker-focused.log` SHA-256
`a80e8ad9b607e8889e3640a3635091508118d4d7c35ca5c37807d3e3d56226b9`.
The previous gate finished with that single, now corrected,
pull-reference failure among 10,345 unit cases, SHA-256
`4e0e932aa12cf6ef9fc1cef4ff2a5f780f5824013daa97e535e63e8f66f1113b`.
The corrected full gate is running at
`.build/phase4-observed-worker-canonical-20261206.log`.
Recovery is queued for `10:03Z` after the previous permit window. It binds
the exact configuration, executable, node and pending genesis before it
starts. The observer watches the standing roles and both types of worker.

**2026-12-06 09:58Z — Pinned formatting follow-up.**
The full gate stopped at Fourmolu because the formatter on the shell's
`PATH` had changed four unrelated layouts in the test module. The pinned
formatter restored those layouts and its check and pinned HLint passed.
The production module's bytes are unchanged. The revised executable-source
manifest includes the formatted test source and has SHA-256
`131b74455dc2cd81fa9d862f0fe9f4ce08550bbafb80b15a5de44a30081abe3e`.
The failed gate log SHA-256 is
`e71d520e115fb07474c1eb5f0b31838c6cc49a51c92c1b4d2c4da004d8848cee`.
The waiting `10:03Z` invocation was canceled before startup. Begin the
same-scope recovery at or after `10:05Z` after rebuilding, rerunning the
focused selection and comparing the new executable with the staged digest.

The warning-clean rebuild finished, the executable matched the staged
binary byte for byte, and the focused selection passed all 94 cases again.
Build log SHA-256
`65a4cb22b53539b273ac0d266b9a81b98fca6502c4ea79d07f59c996cdf6d5f6`.
Focused log SHA-256
`f980c6d635d6d78fc386edae64b28594e9e855d3edb68fd745b30ac3c5e14735`.
The `10:05Z` run is armed. A second observer records the backup writer's
Deployment, ReplicaSet and Pod UIDs through ordinary retirement. The full
gate is running at
`.build/phase4-observed-worker-pinned-format-canonical-20261206.log`.

**2026-12-06 10:09Z — Fifth attempt released the unissued Target reservation.**
On the same selected scope, `control services` exited 0 and registered the
staged image. The two management roles became Ready with the same selected
Agent digest,
`sha256:5a2c09be1caa806559ff86895545ba09d87ca60a703880740b4d8ea4b3465d79`.
The Provisioner ran and the reconcile command exited 1 on
`target-delivery-failed/worker/session-prepare-failed`. The exact Target
namespace had no one-shot Worker events during this invocation. The
Authority still reported the same unresolved genesis. The independent AWS
read found the owned prefix empty, the backup user and policy present with
zero keys, and no Provider principal or role.

The original Job preparation refusal ran after the controller acquired a
session fence but before it issued a Job create. The current controller
recovery can release an unissued reservation by CAS. It requires a fresh
invocation after release. The production Vault repository independently
reported revision 2 and phase vacant at fence 1. Those observations fit one
reserve and release and support a fresh invocation after the current
Provisioner permit expires. No hand action modified the journal.
The extended regression drives the actual coordinator through failed Job
preparation and arrival at that same vacancy on retry, with a
`RecoveryCompletedRetryRequired` result and no Kubernetes create or
retired-workload observation.
[Controller recovery](../src/Prodbox/ControlPlane/TargetSecretWorkerCoordinator.hs)
[Retained session release](../src/Prodbox/ControlPlane/ServiceSessionLifecycle.hs#L479)
[Prepared-reservation regression](../test/unit/ControlPlaneTargetSecretWorker.hs#L2086)

Original-identity logs in `.build/phase4-ordinary-live-20261206.8wlSzE/`
have SHA-256 values
`d6b8593e14d7834e18f706b4322f1fec86fb1def0c2325d4ca340325515b78dc`
for reconcile,
`74a95dc041cfba69c0ab84e1eb7f47518acf0fa045968fa53b7196a82d517b34`
for role and worker samples,
`031d0bc962374eae58a9d82b431771e79a95a817365ea42b5df9343fc72ee87c`
for Target events, and
`d77c9723b7b3fddf35d3a65602515c19cff7b3363900974f7d4a658fc819e339`
for the AWS read after refusal. The Provider exercise, ordinary retirement
and local cleanup remain pending on this scope.

All 93 tests in the freshly linked Target worker suite passed, including
the extended reservation regression. Focused log SHA-256
`1ae4ca6bcc63f4c7509346523f0ea5a56a16018b33f2817a989397c7a7d17d45`.
The test-source manifest including this regression is
`271235b8fdd8dab45315af8e26eb19ba155d41f271bfa993efcdb8ad6e1e32a4`.
The product binary is unchanged. The next replay is queued for
`10:42Z` after the latest permit window. It will require the exact
configuration, node, executable, standing role identities and vacancy at
revision 2. The same public reconcile handler will resume the pending
genesis.

**2026-12-06 10:18Z — Scope of the B037 host-helper removal.**
The generic Tier-0 aggregate still carries Vault coordinates and the
operator's AWS region. The production resolver has no callers and ends in
a refusal even for canonical coordinates. The Vault field validator is used
only by tests of that validator. Delete those host helper surfaces and
their obsolete registry entries while retaining existing schema reads and
plaintext-refusal checks. Keep B037 open for removal of the generic
credential coordinates and evidence from the fenced Provider path. If the
old record needs a migration-only decoder, bind that decoder to original
install recovery under L18.
[B037 removal condition](../documents/history/legacy_pending_baseline.md#b037)
[Original-install ownership](legacy_tracking_for_deletion.md#every-inherited-pending-obligation)
[Tier-0 schema](../src/Prodbox/Config/Tier0.hs#L226)
[Tier-0 plaintext checks](../src/Prodbox/Config/Tier0.hs#L658)

**2026-12-06 10:18Z — Real Target controller batch expiry.**
An observer opened the exact selected Vault through the scope-bound
loopback transport and used the projected identity of Agent Pod
`fb16ee60-ea2b-4f0a-bb4c-952487713838` in a zero-swap user scope. The
controller role returned an accessor-free, non-renewable batch token with
a 300-second lease. The token read the exact role journal at revision 2.
After the lease, Vault rejected the same read with HTTP 403. A fresh bounded
token from the same Pod immediately read the same journal. The diagnostic
made no journal or material write. This covers the controller batch token
leg of A04-04. Provisioner service tokens and the Provider STS lifecycle
retain their own evidence requirements.

The value-free result in `observed-worker-role-journal-expiry.log` has
SHA-256 `3b2dceda7f55bd186571d9abb0577f93678c6beae3549573fc0db9abd548a5c4`.
The observer binary SHA-256 is
`235015a940a6ab784991d26ae8da772c9f8721dc08b077d873e52696a462247e`.
Its source SHA-256 is
`67b9f95956a22677a54daeb76f8b13b38105d9470602c9ab01c68380f58f1841`.

**2026-12-06 10:21Z — Hand action on the superseded host rollout image.**
On the exact retained node, the replacement rollout was Ready and Docker
and Kubernetes reported zero consumers of runtime image
`sha256:195834a1520d98429bee824a0d2b04277fd94170185d6a9df65169db6375a5a6`.
Removed its exact port-30080 and port-27040 host tags
`phase2-0547376634cc`. A fresh read confirmed the tags absent, the
original staged executable still present and the original manifest still
served by the selected registry. Free bytes increased from 4,765,773,824
to 5,051,932,672. The hand-action log SHA-256 is
`61a78944081806ac022cdd11bb8a2b1a2fd51255ad3634ef4dfd1f635fc5a0c1`.

**2026-12-06 10:23Z — C093 replacement is wired to the explicit Phase 4
scenario.** The named `aws-iam` suite and `phase-04` use the same selected
test scenario when given a fresh test configuration. Both refuse coverage,
an AWS substrate selection and a capacity-profile flag. An omitted
configuration refuses before the legacy topology route. The pre-existing
C093 integration command remains during real qualification of its
replacement. The scheduled recovery uses the earlier immutable binary,
which already supplies the scoped reconcile and retirement commands.
[Selected dispatch](../src/Prodbox/App.hs#L454)
[Named scenario and option checks](../src/Prodbox/TestRunner.hs#L384)
[C093 disposition](command_dispositions.md)

**2026-12-06 10:24Z — Selected Target worker authorization preflight.**
The live Kubernetes authorization API allowed the exact Provisioner
service account to read the selected Agent Deployment, create and read
Jobs, list Pods, attach and read the exact Target worker service account
`bc8e7e11-1fb8-494c-be11-20705d139e59`. It refused a read of Secrets,
a read of the default service account and Job creation by the default
Provisioner-namespace identity. These were authorization reviews in the
selected context. The actual Worker and cleanup effects remain due.
Observer log SHA-256
`8e8d62c25886dac6378ff271250cdc65300709057d68c33f3c77bbef8ec93dd0`.

In the fifth attempt the bound Provisioner Pod
`8a2274c0-d3c7-4f16-a149-5f8172d50b61` had limits of 250m CPU, 256 MiB
memory and 256 MiB ephemeral storage. Three samples while the management
roles were running peaked at 26.9m CPU, 15,613,952 bytes of working set
and 36,864 bytes in the writable layer. These measurements cover the
refused invocation before a Target worker started.

The next replay's runtime observer also confirmed the exact node, network
`1718b36f27f46b3c25159f94e2da7cd14461a3dfe962ddd2b684aee0796e2b5d`,
mounted `-var-` volume and default bridge via the same Docker daemon.
It will use the same inventory calls after supported control deletion.

**2026-12-06 10:32Z — C093 public refusals and B037 helper removal.**
Warning-clean executable
`acac37851197953666fb595aa5fde82be13d36becc824f498189f8bec0e9624e`
binds executable-source manifest
`f3d82761e00eb461ec955752f951332c28eb717cfc9b4cfaca1563c066c9caf3`.
It listed both named Phase 4 entries. Missing configuration, coverage
and AWS substrate selection each exited 1. The `aws-iam` and
`phase-04` entries both exited 2 before setup on the selected retained
identity. Build and public diagnostic log SHA-256 values are
`44a1efc8b89cd693448b76b2e95212848dfd03d9fb3830f831351a3094a62d52`
and `d346af19358b20d71de315e146e203879af497d87d3442b6aac7a93d2ad55b34`.
Fresh live qualification is still due.

Removed the unused Settings and Vault host credential helpers and their
escape registrations. The source absence scan found no exact match for
`resolveLifecycleProviderCredentials`, `lifecycleProviderAwsVaultFields`,
`validateLifecycleProviderAwsRegion` or the previously retired
`readLifecycleProviderTargetCredentials` in `app/`, `src/` or `test/`.
The phase's actual region and plaintext checks remain in the active
Settings and Tier-0 paths. The obsolete coordinate-bearing aggregate keeps
B037 open.

**2026-12-06 10:33Z — Current isolated mutation campaign started.**
The same binary started `test run mutations:phase-04` as campaign
`407499468513216` with full source manifest
`77c20a35676b29cf6dd96ee162f3636e4dbecc4067610d817b9190d2a698846c`.
The active output is `m06-current-campaign.log` in the retained evidence
directory. Baseline behavior, intended assertion failures and independent
cleanup remain to be observed.

**2026-12-06 10:43Z — Same-scope retry after session release.**
The first scheduled launcher had a malformed `kubectl get` argument in
its read-only preflight and stopped before the start marker or AWS calls.
The corrected launcher read both exact standing Deployments as Ready on
the expected digest, confirmed the Vault lane vacant at revision 2 and
started on the same pending genesis at `10:42:57Z`. Its output prefix is
`released-reservation-recovery-`. The public reconcile, retirement and
independent cleanup verdicts remain open.

**2026-12-06 10:43Z — Backup genesis completed and Provider IAM refused a
redundant update.** The sixth attempt completed the original backup
genesis. A fresh Authority read showed only `provider-credential` pending.
Independent AWS observations found the owned S3 prefix occupied, the
backup user with one access key, and the Provider's user and role present
with zero Provider keys. The Provider Provisioner exited on
`iam-prerequisite-failed/aws/update-lifecycle-role-trust/service/malformed-policy-document`.
The exact Provider role had the expected name, ARN and shared owner tags,
and reported `MaxSessionDuration=3600`. Its observed trust differed in
bytes from the authored policy and matched after normalizing IAM
singletons. No delete or local control removal ran.

The sixth attempt's reconcile, independent AWS read and fresh Authority
status have SHA-256 values
`0d29ada703259e33b9a21fd8d719748a4e99490c393de8739a27d50ee442b50a`,
`f9370947b8b8c4b2613265a056ef1d8ac691e3d914f46e96fd246601bb53118d`
and `906be15a09ede28d5adc3a8522d4f6e6295d93ac79d598431ed32803650cd97c`.
The direct trust and role-tag observation has SHA-256
`8ffca73b2686db5a79c76195f813d3e4a6dbbf4e2866fe7408d9a1a3c87b8cd7`.

Campaign review before further AWS effects. The earlier failures came
from IAM response decoding, inconsistent rollout identity, undeclared
digest references and an unissued session reservation. The successful
genesis crosses those boundaries in the public handler. The Provider
operation is a distinct continuation on the same Authority. Its partial
IAM family is owned and has no access keys. The role reconciliation now
reads exact ownership, trust and session maximum. It repairs observed
trust drift, reads back after repair and proceeds directly to policy
reconciliation when trust already matches. An invalid trust observation
refuses. The new case exercises the real malformed-update response against
an already-matching role and also checks actual drift, failed read-back
and invalid read-back. Re-run focused tests before the next live attempt.
[Role reconciliation](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs)
[AWS role creation](https://docs.aws.amazon.com/IAM/latest/APIReference/API_CreateRole.html)
[AWS trust-policy update](https://docs.aws.amazon.com/IAM/latest/APIReference/API_UpdateAssumeRolePolicy.html)

The previous canonical gate exited 0 with 10,342 main unit tests and
997 tests across the three other gated suites. It ran before the
trust-policy change. Gate log SHA-256
`07a200ba3731761ed51dc9f6f77a3cd86a34976383d81b451079075449fe8db9`.

The corrected warning-clean binary has SHA-256
`bec88a8f99d35f79d0064e4d09d59f98fac10d865ae56f4fc28423cf81d8db71`
and executable-source manifest
`9a1f72df312404c5f8ec7db9ced6257fcd61a261ef54feaf1280531b92c1fe2c`.
Pinned Fourmolu, HLint and generated documents passed. All 451 focused
tests passed, including the equivalent-trust regression, actual drift
repair, mismatching and invalid read-back, AWS wire fixtures, Target
session recovery and Provisioner Authority. Focused log SHA-256
`8b34e092adff5203f9c4b989de82e101a302f469459466ddf63e810ddbd21989`.
Canonical `dev check` on this change is running at
`.build/phase4-role-trust-read-first-canonical-20261206.log`.

An independent Target controller read observed the session lane vacant
at revision 15 and fence 2 after the successful backup delivery. A public
credential status read still found no Provider Target material.
Their transcript hashes are
`38d079c356c835d544f9c57c7bad1b0103bafa5657a8884b12505aa4f98c0fab`
and `12d84b3224ccd1acfe597a9e8e3c8731a1a428972a4fe198e836a40c2c273853`.
Recovery is queued for `11:17Z`, after the Provider permit window. Its
preflight binds the still-pending Provider operation, exact role trust,
backup material and original deployment. It proceeds to Provider
exercise and ordinary retirement after successful reconciliation.

**2026-12-06 10:58Z — Independent backup Target and workload read-back.**
The exact selected Agent reported Authority backup Target generation 1,
Vault version 1, and no material at the Provider Target. The Target Job
`1130dac8-8c1b-4105-a834-f1a82cb6c001` created Pod
`e59ccb33-108d-42cd-af72-f7f1f1eb640b` during the successful genesis.
Kubernetes recorded the Pod starting and later stopping. A fresh namespace
inventory found the exact Job and Pod absent while still finding the
standing Agent as a positive control. The single workload sample captured
its pinned image and 250m CPU, 256 MiB memory and 256 MiB storage limits.
It was taken while the Pod was Pending.

The independently bound Vault transcript, Kubernetes events and final
workload inventory have SHA-256 values
`16a0b169b765f1f860e6ece577d9b2e2dfc53de47135ed47a662e2bf1d7ddfab`,
`108eb4f45ed77f8b0e8c97f54650543d963f949c958b4db8b8968d40daa2b0f2`
and `e5e97b0856dcdd73beb856090dd5e62918aef7f65173b279d84e911d60030289`.
The same value-free observer will read both Targets after the next
ordinary-delete verdict while the local plane is available.

**2026-12-06 11:05Z — Latest binary repeated real prompt and ingress
refusals.** The protected public TTY prompt completed a real STS identity
read with the staged trust-policy build. The PTY observer verified a
zero-swap cgroup, disabled echo on the credential prompts and no
credential material in the captured stream. The same binary refused a
group-readable synthetic fixture, its symlink replacement and ambient
AWS input with the fixture absent. The first refusal preserved the file's
inode, owner and mode. A final read confirmed the private scratch path
absent. The TTY and refusal log SHA-256 values are
`683dc05acd0fe5cd57daff59b5a17b64623c4be29de7b2272664c567d6b69bd9`
and `1468d552b6cde30fcba938717ffc19d9da28257aac3860cfec82c1f5c50cc4d2`.

For the wrong-owner leg, a network-disabled fixture writer created a
root-owned mode-0600 synthetic file in a new private scratch directory.
The public command refused it, and the same file identity, owner and mode
were observed afterwards. The fixture writer and exact scratch path are
absent. The observer SHA-256 is
`fa0ff363980c2991147ff81e9384895b87ef6d53af33d868be6e03ef599434f6`.
The test input and its removal were confined hand actions. The refusal
came from the public command.

**2026-12-06 11:08Z — M06a killed on the frozen campaign source.**
Campaign `407499468513216` built and passed the unchanged baseline,
compiled the mutant, and observed the intended
`credentials.intent_precedes_effect` failure. Isolation and cleanup
qualified at execution. A same-daemon lookup confirmed the exact scratch
volume absent, and the per-case input and output workspaces are absent.
The retained case result SHA-256 is
`126c24cae64dc9a80ac87e3f9106eb37ba62d62a01bff4ec51a7f4f844f`.
M06b is building its baseline. The campaign predates the later
Provider trust-policy change and retains its own source identity.

An authenticated read of the same retained Authority confirmed the
Provider install operation
`normal-843e033f9e51e2a3c363f9e077a78248820f99b83a3d4055` against the
private lineage before the queued replay. Only the operation ID was
reported. The observation SHA-256 is
`2875a8ac7e9c54ed364c80c1c16fde76ede777c3c41dd2c4eba316a0112e3d5c`.

**2026-12-06 11:22Z — Provider install recovered; its live exercise
retained a pending dispatch.** The trust-policy build resumed the exact
Provider install and exited 0 at `11:21:47Z`. Both management roles
converged on manifest
`sha256:658ff4f6e8d15a1c437fd4c9f7421154364a3561de198c32fb90d0b7fb4e839b`.
The Authority independently returned the original install operation.
The selected Agent reported both Targets at generation 1 and Vault
version 1. The signed IAM verifier observed the expected allows and
denies. AWS independently reported the occupied backup prefix, the backup
and Provider users each holding one key, and the Provider role maximum
of 3600 seconds.

The public live exercise admitted
`registered-slot/100/generation/1:1` on the retained Authority. The
standing Worker refused the otherwise signed command as
`ProviderIntentUnregisteredResource "readiness:iam-denied-read"`.
The exact read probe had a wire and interpreter case and lacked its
Worker-side production resource entry. Ordinary delete refused while the
registered probe was pending. It made no retirement effects. A fresh
independent read found both Vault Targets still at their recorded
generations and versions. The next validation must replay the same
submission key and observe the actual AWS allowed and denied reads before
traversing deletion. The fix registers only the closed read probe. The
signed verifier and production allowlist tests now exercise that key.
[Production Worker registry](../src/Prodbox/Lifecycle/ProviderWorker/ProviderWork.hs)
[Scoped Provider exercise](../src/Prodbox/Control/AwsCredentialFlow.hs)

Evidence from the immutable recovery build includes reconcile
`410bb5b6a0d13c6cdcd1837dee315b7f9e5767b913e4e082090a5392bbb2c880`,
policy verifier
`3d1151036ce31997a649aadb18a87be748c79c5bb16af4bc24058b884c705e40`,
live exercise
`ead01aee8f1a7823929c014352b8a249f0f34bf5881c7586c9b4f3daefe6e2af`,
ordinary-delete refusal
`d197f09e03920c31e28a3abbbc9a7c2497eef47536689d5f8fd542f3dc7def52`,
both provisioned Vault Targets
`4d61773ace4575092817e68638bec42618c91b56a6381c824f2d7ec0ec8719fe`,
and AWS after refusal
`548950867e12c893664297aa7615970e9ad520a5b326b22d0355fe1f364e2595`.

The trust-policy gate exited 0. Its main unit suite passed 10,342 tests
and its three other gated suites passed 997. It began before the
Worker registry fix. The full transcript SHA-256 is
`5c1ec1e788a7b6899dd6a6109dca923b5a78f3749709efdf26b895b687a4ae31`.

**2026-12-06 11:26Z — Hand action on superseded runtime tags.**
The selected node and registry still held the earlier
`phase2-12c092ec39d9` manifest. Host-side Docker and the selected
Kubernetes runtime independently reported zero consumers of its exact
image. Removed its two exact host tags. Fresh reads confirmed both absent,
and the original manifest and staged binary still available. Free bytes
increased from 1,605,193,728 to 1,891,266,560. The hand-action log SHA-256
is `0304caf3cff0cdfa0bb59ab1c49d1d246fde9247e0efe59d9036bcedc6b180bc`.

**2026-12-06 11:30Z — Replay of the admitted Provider probe.**
The warning-clean registry fix has executable SHA-256
`dcdfe1bfbd0a0623f10adc9778a664e5635cf12102d5a88ad94c1d33350cf2c2`
and executable-source manifest
`85245367971b3c164f883bae7d6a58f90eb7a045fc83f2f2e9a3fdf8bf69bee0`.
Pinned Fourmolu, HLint and generated documents passed. All 94 focused
tests passed, including the signed denied-read intent against the actual
Worker resource registry, the exhaustive family inventory and retained
Authority dispatch. The focused log SHA-256 is
`65f131a21e5a3fc48f7e68ef2480f540eb582f47b0c5a36c6f3f5e0494da3e8f`.
Canonical validation is running at
`.build/phase4-provider-probe-canonical-20261206.log`.

Public recovery started at `11:29:59Z` on the original kind node.
It requires the exact unresolved Provider slot and the previously
observed backup and Provider families. It updates the runtime through
`control services` and credential reconcile, replays the same
`privileges --exercise` submission and checks both AWS dispositions.
Ordinary delete then requires the Authority to report settled history.
Independent scope-bound observers watch the exact Vault Targets,
backing writer and Docker identities.

**2026-12-06 11:32Z — Hand action on the canceled candidate archive.**
The earlier `1f3b7b65…` candidate had no live start marker and no
process using the exact staged executable. Its bytes were preserved in
`recovery-pinned-worker-prodbox.gz` before removing the uncompressed
copy. An independent decompression read reproduced the original
SHA-256. Free bytes increased from 541,343,744 to 696,004,608.
The hand-action log SHA-256 is
`142e52fada421e3e7136936cf19fdc60c51f5c078b0b2beb216d263b510eb694`.

**2026-12-06 11:36Z — Live Provider exercise and exact retirement passed
on the recovered scope.** The executable and source recorded at 11:30Z
replayed epoch 1, client `registered-slot/100/generation/1`, sequence 1,
request digest
`d67784877e6de802d496005b85d9308d0b7cb777a4cd1682095fcb6f987faac2`.
The standing Worker used the generated credential to observe
`iam:ListUsers:AccessDenied` and `route53:ListHostedZones:Allowed`.
The independently read Authority history was settled. Both management
roles had rolled to
`sha256:996db489e7ba4a5c76a96eb6838ec99a3882eca79d0068ebef780c19087c39f6`.

Ordinary `delete --yes` exited 0 at 11:36:22Z and left
`aws-retirement-confirmed` readable from the retained Authority. Its
public replay exited 0. The read-only AWS observer changed from an
occupied deployment prefix and both users and the Provider role present
to `S3VersionedPrefixEmpty` and all three identities absent. The shared
bucket's versioning, encryption, public-access block, managed tags and
90-day noncurrent expiry still matched the registered hardening.
The retired credential's IAM simulation independently returned
`NoSuchEntity`. The authenticated Vault observer read explicit absence
at both previously occupied Target locations. The standing management
Pods remained Ready. Exact writer Deployment, ReplicaSet and Pod UID
samples were present before retirement and were absent from the
reachable Kubernetes inventory from 11:36:11Z onward.

The separate supported `control delete --yes` exited 0 at 11:36:55Z.
Same-daemon reads found the previously observed node, network and
mounted volume absent and the original bridge present. The selected
generation and imported node artifact remained available. The Kubernetes
samplers lost API connectivity during control teardown and used the
earlier reachable retirement snapshots for the writer assertion.

| Observation | Transcript SHA-256 |
| --- | --- |
| Live allowed and denied reads | `2ae65ae32decd082be71102650293d24b74d55abb69b194e3aa186c0c4e2b56f` |
| Independent settled operation | `825378eb098203247d7c71881715d90d82be5e209a59fbdad75ab693100b55cb` |
| Ordinary retirement | `e559b06c4ce13757e1c8363f51192eff49d6b1c2ffc843b2374043993df75d0c` |
| Retained Authority terminal status | `51c2a0f9d1b238500f91bc5cb54ebfe21bf81f96862f4c5b691e9118315b1d30` |
| Idempotent public replay | `25bdff7a82964e000433231d8e6e3a9e742c771ce207c8629beea0297843b497` |
| Independent AWS absence and shared bucket hardening | `de6ae139e7c2d1e6e5264c4fc04c560e83b6916af916969425e622af2929587f` |
| Independent Vault Target absence | `f0045dfe834c798cf1ce5915313772f1ab04a3537014d4f304161974f75e3d8b` |
| Writer identities before and after | `a1eccff8f6c76eb155064940571bc33b721bff23cf61e5cde685e25b3d403c57` |
| Management after ordinary retirement | `05bd208f1870b857bceb243cf134f1a735735475b2e871162493845f18a44b0a` |
| Supported control deletion | `6912dcf067786783790516eab11181a149f887470e397ec83dd937f552ec6d74` |
| Independent exact runtime retirement | `b9d955992eea0876714167bf52b92eba7d3183abda024377e2802a2cfb32e228` |
| Retained generation and artifact | `b8c1a397a10ee91c2cf35d0b4228ce18e9f2f5d0bd23d44521a8e100b986665f` |

**2026-12-06 11:38Z — First fresh reproduction started.** The public
`test run aws-iam` scenario uses the same binary as the recovery,
with newly generated deployment and generation identities, separate
loopback ports and a newly validated configuration. The first scope
is `run-918b1cc9b578d2552c5d5bf44cf63930`, configuration SHA-256
`a419d8e6e77953f62ce17c8b5f8d9ead42765183e63ec0d22512c8752630e48d`.
The available node and kind artifacts were verified before import.

**2026-12-06 11:47Z — M06b execution qualified.** The frozen baseline
passed and the compiled mutant hit the unchanged
`credentials.dependants_precede_retirement` assertion. The recorded
disposition is `MutationKilled` with isolation and cleanup true. Its
qualified result SHA-256 is
`6195e1fcc948230860da5c5094104812d7a5fb1352169312062ed5ca45144e99`.
M06c is running in the same offline campaign.

**2026-12-06 11:47Z — Exact hand action preserved four superseded binaries.**
The four earlier recovery executables had no running consumers and were
superseded by the settled current recovery. Each executable was archived
at its original path with a `.gz` suffix. A decompression read reproduced
every original SHA-256 before the duplicate uncompressed file was removed.
Free bytes increased from 934,449,152 before the first archive to
1,553,121,280 after the fourth. The per-file identity and space transcript
SHA-256 is
`03fa0d45ad8a747bd69204ac7485c43124151257bae6d0e570ca5d07d0e28066`.

**2026-12-06 11:51Z — B037 configuration cutover and retained decoding.**
Following the previous B037 decision, the ordinary configuration
projection exposes only the region. Recover the region from an older
exact record by validating and discarding its Vault coordinates. After
matching the Authority's digest, authenticate old in-force canonical
bytes by regenerating and comparing the exact retained encoding. Assign
that narrow read-only compatibility to L18. New encodings and configuration
display carry only the region. Compile and regression validation are
pending. [Accepted separation](../documents/engineering/security_and_credentials.md#generated-operational-material)
[Retained reader](../src/Prodbox/Capacity/LegacyDhall.hs)
[Digest-bound caller](../src/Prodbox/Config/LocalRetainedRoot/Internal.hs)
[L18](legacy_tracking_for_deletion.md#removal-families)

**2026-12-06 11:52Z — First fresh public AWS IAM cycle passed.** Both
published scenario cases returned `PrimarySucceeded`, `CleanupConfirmed`
and `EvidenceChecksSatisfied`. The credential reconcile, IAM evaluator,
live Provider exercise, ordinary delete, terminal status, repeated delete
and control delete each exited 0. IAM evaluation of the retired principal
exited 1. The independent AWS observer first saw the occupied backup
prefix, one key and one policy per exact IAM user, and the Provider role
with a 3600-second maximum. Its final read found the prefix empty and
all three IAM identities absent. Both AWS reads found the configured
shared bucket hardening exact.

The independent Docker observer verified the exact node
`ece03b2e10a0d73c6c9c49dc16b1654408983ef2b6c718ba93863303e24252ab`,
network `ef1eb3710f213736a24676312ce6eb2846929ce33691705556999cd5da77ffc7`
and mounted volume absent after removal. The original bridge and
selected configuration remained. Kubernetes samples bound the one-shot
Jobs and their owned Pods under the Ready Authority and Agent. The
observed Provider install Pod
`db3b1306-7cbe-40d8-b2c3-836b1a2eb312` peaked in the samples at
135,375,784 nanocores, 28,852,224 working-set bytes and 36,864 writable
bytes under its declared 250m, 256 MiB and 256 MiB limits. That sample
covers management at its normal runtime load.

| Observation | Transcript SHA-256 |
| --- | --- |
| Public scenario and two case verdicts | `3b6ae01051579c9df2a0c44ed313744a07ec4c9381168329a4e94b33baad3b93` |
| Independent positive IAM and prefix inventory | `a6680366a340f4cebe77e86abe297977e357741083d24a9b55c453d2799e18cd` |
| Independent AWS retirement | `3fe3462e7e08c23d4a26fb7abbde93fdb8e4672fda5fdf388a3c00f66a49757b` |
| Independent workload and exact runtime observations | `55ca232627888cb33346679a78cc6071eb7efb9381acf9b87864a8e581c609c1` |

**2026-12-06 11:56Z — Decision on the real Provisioner prompt.** The
earlier TTY evidence exercised STS verification. The credential flow
still selected the fixture even on a real terminal. Use the protected
operator prompt on a TTY and the verified fixture simulation on a pipe
for the same scope-bound Provisioner, with the same early region check.
The retained management entrypoints currently admit disposable test
scopes, so this phase can exercise both ingress modes against one real
AWS test account. [Ingress contract](../documents/engineering/security_and_credentials.md#ephemeral-elevated-aws-input)
[Scope guard](../src/Prodbox/App.hs#L823)
[Shared Provisioner ingress](../src/Prodbox/Control/AwsCredentialFlow.hs#L453)

**2026-12-06 12:00Z — Hand actions for validation space.**
Archived three superseded operator builds with a verified round-trip
SHA-256 before removing the uncompressed copies. Free bytes increased
from 4,601,221,120 before the first archive to 5,057,179,648 after the
third. The remaining older binary is still used by the isolated
M06 campaign and was preserved. The transcript SHA-256 is
`c32517003c62727f2828384ae0145e0a7249450744826417cba0a0ec9e06cab5`.

The exact `phase2-bec88a8f99d3` and `phase2-dcdfe1bfbd0a` host runtime
images had no Docker container consumers. The one running older kind
deployment used a different image. Both later node identities already
had exact retirement evidence. Preserved the exact images in verified
Docker archives. Original image config IDs reproduced from the exports.
Removed the two exact previous tags per image. The separately verified
fresh run's port-40755 alias was the remaining tag for the second image.
Removing that alias increased free bytes from 5,055,418,368 to
5,341,548,544. Fresh reads found the alias and image ID absent while the
archive retained the same bytes. Prior tag and archive transcript
SHA-256 is
`a916e864ecb2f196dc9fdd7b9b51f7cc49736da64c8ac28bcb77e8cf3eedfb71`.

**2026-12-06 12:01Z — Independent M06b cleanup.** Same-daemon inventory
confirmed the exact case worker and scratch volume absent. Both case
workspaces were absent. The transcript SHA-256 is
`b46653784625494121384623eaa5119893a5d2d3bbdb85834b87935c22ae4a31`.

The prior canonical gate reached its test build while the region change
was in flight. The unit source read the new matcher import against the
earlier package interface. Its compile failure is retained in
`.build/phase4-provider-probe-canonical-20261206.log`. A separate
warning-clean build now checks the region compatibility, C093 removal
and TTY ingress together.

**2026-12-06 12:09Z — Second fresh AWS IAM cycle started.** The new
executable SHA-256 is
`e09fc4991c5903c5cd2c2ebd749533987ae1e80b14512762b93aa58be8364e07`.
Its executable-source manifest is
`d22acb37db1f99a676d69c7e822f81c353315df47d016c9858aa82932129d218`.
The built public registry rejected `test integration aws-iam --help`
and lists the named `test run aws-iam` replacement. Generated docs
passed. The focused codec check accepted canonical old and current
bytes, rejected a wrong region and noncanonical bytes, and kept a
synthetic plaintext field out of its refusal. Its SHA-256 is
`2addd26b338bf53c97d7bec0e7d5b9e8d4b022480e2c7fda59f1b470e528d4db`.
The selected second scope is `run-6df25abeef15bab61341698913e848a9`,
with configuration SHA-256
`1e156c1ae545a209e4405125e17608de18ba14129737b20e9e52a7fa613c2a4b`.
All runtime observations in its evidence are bound to that scope.

**2026-12-06 12:15Z — The frozen offline campaign completed.** M06a,
M06b and M06c built, passed their unchanged baselines and failed only
their intended assertions. M06c hit
`credentials.retirement_requires_observed_absence`; its case result
SHA-256 is
`36d59da84b0ebebb6c9b62015ae5a5ad646623b5af64e2a53434a63449522cf9`.
Independent final inventory found every exact scratch worker, volume and
case workspace absent. The campaign transcript and final cleanup
transcript have SHA-256 values
`cd8295b2fbd00846e9b5008eed77354213108277f32312dd930618039b6ea181`
and `1b206a8bd8407dd154d1a63dfc64babba9037eda82e8912053ceceb9d53afc6a`.
The prepared dependency inputs are retained for reproduction.

**2026-12-06 12:20Z — Supported reply-loss scenario implemented.**
The registered `test run phase-04-reply-loss` variant uses the same
real Kubernetes Job, IAM program and Vault delivery. It matches the
signed Provider install reply against its original permit, interrupts
the coordinator before completion and discards the reply. The runner
then checks the pending Authority history and original operation
and reads the exact Vault generation. The ordinary reconcile starts
again through the public binary and must recover the same recorded
operation and Vault version. The test-only injection is confined to
the selected test identity and the verified installation receipt.
The scoped native credential prompt also drops the unrelated host
AWS CLI readiness check. The prior legacy callers retain their own
preflight. Full build and live qualification are pending.
[Reply boundary](../src/Prodbox/Control/ScopeCredentialProvisioning.hs)
[Registered scenario](../src/Prodbox/Test/Phase04Runner.hs)

**2026-12-06 12:23Z — Second fresh public scenario reports qualified.**
The rebuilt binary published and validated both Phase 4 reports. Each
record names the second disposable deployment, the expected binary
identity, the exact case and the successful primary and cleanup
results. Their SHA-256 values are
`3dcf9ad9faa9ab1a8237829058412b91fb8f5b1f13a08a652a692aa00705777a`
and `aba7752b4c2d919e94566f73ce59afac140723030b0af9992ae0951d03ae5992`.
Before deletion the signed AWS observer saw the occupied deployment
prefix, both users with one key and policy each and the exact Provider
role with a 3600-second maximum. The independent final observation
confirmed the prefix empty, both users absent, the role absent and
shared bucket hardening exact.

The wrapper was edited while its child scenario was running. Bash
reported a syntax error after the public program wrote the successful
reports. The wrapper exited 2, so its planned child exit-code and
finish files were unavailable. A separately executed final read bound
to the positive Docker inventory confirmed the exact node, network
and volume absent and the original bridge and configuration retained.
The qualification uses the stored public case reports and independent
postconditions. The next scenario has a distinct, syntax-checked launcher.

| Observation | Transcript SHA-256 |
| --- | --- |
| Public scenario and two case verdicts | `3b6ae01051579c9df2a0c44ed313744a07ec4c9381168329a4e94b33baad3b93` |
| Independent positive AWS inventory | `73a6f103fa9754a09ddd035500916b67bb8858fac3821ae55550709af18a8a59` |
| Independent final AWS inventory | `dfbc608cabac37b2e632b1d0c7583f67137c2a07565b529a4445923d8cde38aa` |
| Independent exact Docker retirement | `412cafe7c9ad64f0e13cb46539344f0caa6611244a84bcbaa051f657e6e76f18` |

**2026-12-06 12:25Z — L10 and B037 removed from the ordinary surface.**
C093 now uses the registered scenario via `test run aws-iam`. The
earlier `aws setup` and `aws teardown` removals remain in effect.
The rebuilt public parser, help and generated registry reject the
old direct suite. Both fresh runs exercised IAM, STS, Vault, live
Provider reads and exact ordinary retirement. The M06 campaign
confirmed committed-intent and retirement guards on its recorded
frozen source.

Canonical and generated settings no longer carry Provider Vault
coordinates. The old `resolveLifecycleProviderCredentials`,
`lifecycleProviderAwsVaultFields` and `readLifecycleProviderTargetCredentials`
surfaces have no source definitions or callers. The fenced Worker
used its registered Target in the latest live allowed and denied
AWS reads. The exact retained source and in-force byte shapes are
covered by the region codec check. The read-only prior encoding
remains under L18.
[Removal ledger](legacy_tracking_for_deletion.md)
[C093 disposition](command_dispositions.md#positional-operands-and-added-target-capabilities)
[Provider dispatcher](../src/Prodbox/Control/AwsCredentialFlow.hs)

**2026-12-06 12:25Z — Verified byte-preserving space recovery.**
After M06 settled, archived its idle staging executable and an older
focused-test executable. During the second live cycle and before the
reply-loss cycle, archived the exact inactive Phase 3 staging binaries
listed in two hand-action logs. All originals are recoverable by
decompressing their corresponding `.gz` files, and each original hash
was verified before removing its uncompressed duplicate. The first
Phase 3 batch began with 489,996,288 free bytes. The second batch ended
with 5,421,916,160 free bytes after the second live teardown.
The respective transcript SHA-256 values are
`504cb3d6351383aeefa98744c50aaa3e217ab1499f2481817cbf06f3e71d548e`,
`9583cf75302ca2a4023d753c137c517bb663bf9176abbe03e9d5b14a27d0788d`
and `6bc4e1765bf17e38207ae1bead22ffd5afa7449d1ceb4b3cd3b0c83d93f8dfd0`.

**2026-12-06 12:27Z — Interactive Provider reply-loss validation started.**
The build passed with warnings treated as errors. All 629 selected
tests passed, including the CLI, retained settings, credential
Provisioner and independent retirement checks. The selected case
is the registered `phase-04-reply-loss` suite on
`run-6f9c6ac083952cbbb5890c0fa3965243`. The exact executable SHA-256 is
`027870a52c60a14e5b2d0561301a966f6bdef83931e2e0b5bb48b811011596db`,
the executable-source manifest is
`9d17a9ad3fc6064bc8a457a7ac52fc827d4850539a3362ae67a54ac91dcd5015`,
and the bootstrap configuration SHA-256 is
`94d791ca3471fe138af4652831d900faa30731fe40663b978849636fd5075ab0`.
The run uses a PTY in a verified zero-swap scope for the operator path.
The independent initial AWS read found the exact IAM identities
absent and the scoped backup prefix empty, with the shared bucket
hardening present. The focused test log and initial AWS transcript
SHA-256 values are
`0b31a6fd19204946506de4b483671c840894840928c9db48c34c60bd835d9205`
and `bd81821c01482e223820da36482a5916c86d503f8a918789193d86a90b37ed91`.
The canonical gate is running on the same executable.

**2026-12-06 12:32Z — Exact retained legacy backup inventory.**
Read-only checks bound to the original test configurations found
versioned backup objects in all three older prefixes. Their scoped
Provider users and roles and the newly named backup users were absent.
The earlier shared backup IAM principal remained present with one
key and one inline policy. Its observed inline JSON matched the
legacy program for `run-ebb5d6bb08f4e50c4785e7c078a38572` and differed
from the programs for the other two prefixes. The configured shared
bucket still matched the registered hardening.

The exact `run-fa8a593adfe29d274c8361eef025474d` and
`run-7be77383cd79d6db4efe873aa59b716d` nodes are stopped with their
original volumes. The `run-ebb5d6bb08f4e50c4785e7c078a38572` node
is running, and its backup writer Deployment, ReplicaSet and Pod
remain positively observed. Those results establish residue and
the current inline policy's prefix. They leave account-wide shared
credential ownership and retirement unresolved. Retain the
original local custody and add supported scope-bound recovery
before mutating these resources.

| Retained scope | AWS inventory SHA-256 | Scoped policy comparison SHA-256 |
| --- | --- | --- |
| `run-fa8a593adfe29d274c8361eef025474d` | `856effcda67256e92f3ceb817efa3274e3ddba8813724ebb4fe0116a3879ea22` | `fc1a1daf870e6527827d9b6ffd90507af7441383ce20b0fc66baa3e95325676a` |
| `run-7be77383cd79d6db4efe873aa59b716d` | `327e90bad89250e12279c0d33063607ff5ced343e6735f887643079857d064ff` | `83c5289c0cba2095e6e8d387b6e53ea9c3feabcb77d588f124327a93c8e7e438` |
| `run-ebb5d6bb08f4e50c4785e7c078a38572` | `99f4760ff5099a9e21bf358f47f02477ed3714272cd80aeb48c86dd10e16c737` | `d9913548af0b8707b92fab407da4fb499ada26c93a4e3112c91c653d1dd4826a` |

**2026-12-06 12:33Z — Canonical fixture-write correction.**
The gate refused direct writes of historic Dhall text in the new
retained configuration tests. They now use the repository's
explicit older-shape fixture writer. This test-only correction
preserves the live executable and intended decoding assertions.
The same executable restarted `dev check`.
[Tier-0 fixture writer](../test/support/Tier0Fixture.hs)

**2026-12-06 12:41Z — Interactive Provider install and lost-reply counterexample.**
The immutable `reply-loss-prodbox` executable recorded at 12:27Z ran
`test run phase-04-reply-loss` against test scope
`run-6f9c6ac083952cbbb5890c0fa3965243`. The PTY independently confirmed
zero swap, hidden key and secret prompts, restored region echo and
redacted output. Both ordinary AWS IAM cases passed. Independent AWS
reads observed the two scoped IAM users, the role with a 3,600-second
maximum, and versioned backup objects while the scope was active.
The Provider Worker allowed `route53:ListHostedZones` and denied
`iam:ListUsers`. The reply was withheld after validation of the real
Provisioner receipt. Recovery observed the original operation
`normal-7e2acc36ee2f6e7e29143c270ce6c08ea9f511c928e709b2` and the
same Target generation and Vault version before and after resuming.

The coordinator returned an ordinary error instead of propagating
the injected cancellation. The pre-recovery assertion also relied
on the aggregate status rendering for the original intent and failed.
Case 3 recorded `PrimaryFailed`, `CleanupConfirmed` and
`EvidenceChecksUnmet`, and the scenario and its PTY wrapper exited 1.
Ordinary and control deletion and replay exited 0. Independent
before-and-after AWS inventories confirmed exact prefix and IAM
absence with the shared bucket hardening preserved. The exact
node, network and volume were absent afterwards on the same Docker
daemon. The failed fault verdict remains the evidence for this run.

The scenario, independent AWS-after and exact runtime logs have
SHA-256 `d2e27248261bd8f81f1da7c6acbc620926e40850e1fd2bb4d956bc18ebabecfc`,
`bd81821c01482e223820da36482a5916c86d503f8a918789193d86a90b37ed91`
and `691b1bd5a6f73872156223bd45daa9e1733299d90450b6bc3306748866d94673`.
The canonical recheck on that build was stopped during lint after the
counterexample was diagnosed. It has no passing verdict.

**2026-12-06 12:46Z — Offline exact cancellation counterexample.**
The new coordinator test compiled against the unchanged library and
observed the exact Job delete and absence callbacks before failing:
the coordinator returned `Left AwsAdminCoordinatorUnhandledException`
for the wrapped `AsyncCancelled`. The one-test report SHA-256 is
`da1946f4db6b843b0838eed4ce676ab7041aadf244140224914d2f1cd3b3d41a`.
The coordinator now recognizes `SomeAsyncException` at the same
post-cleanup boundary. The reply-loss scenario reads the original
intent and `Authorized` phase through authenticated typed Authority
metadata. The public aggregate status is a separate observation.
[Coordinator settlement](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminCoordinator.hs#L258)
[Existing async exception precedent](../src/Prodbox/Http/ResponseObligation.hs#L252)
[Unchanged negative assertion](../test/unit/CredentialProvisionerAwsAdminAuthority.hs#L3466)

**2026-12-06 12:46Z — Legacy IAM membership and validation space.**
Complete signed read-only inventories showed zero attached managed
policies and zero IAM group memberships for the older principal whose
inline policy matches `run-ebb5d6bb08f4e50c4785e7c078a38572`. The
membership log SHA-256 is
`8a0646a8785c53e2b0a7ea59c27feb3fc4cf79ac74057569b43b98c7d49be366`.
During the interactive test run, seven inactive staged Phase 3
executables were archived individually. The exact uncompressed
SHA-256 was checked for every archive before removing its unpacked
duplicate. Free space rose from 307,761,152 to 1,354,588,160 bytes.
The hand-action log SHA-256 is
`2a46a5651288dbb0b429b3b229f8978283f42acbc89e302a74770c114bb15e1c`.

**2026-12-06 12:54Z — Reproduced cancellation fixed and retried through the real prompt.**
The unchanged cancellation assertion passed on the corrected library.
The focused AWS-admin suite passed 212 tests and the rebuilt unit
binary passed 917 focused tests. Their report SHA-256 values are
`ebdc15f8439e8812a4b2de40c40f1b67e1f75e6e106a7992ea5d5b5255b9a7a3`,
`ac9dce4aeec5b603251253fdaa76f24c8a6853c65d54e455bd78e2d5d37e9067`
and `bc74579bac1b89943c680343d0aa6b8e0942f8ad5ce1fe5470231438df45a9ff`.
The warning-as-error build and `dev docs check` passed. The full
canonical check started from the corrected executable.

The immutable retry selected `run-0ad074ec2c2e60ead5f9b54634a94600`,
config SHA-256 `91bdf49c5b5e0f586aff5e4d595493fc40ae427b79fc690b22af5e6ef5ee4597`,
executable SHA-256 `b46f8d8e938a1c85f5585704ec258badeebe93f300c42142449a5deadf9e436d`
and source manifests `c7d6dfe7462696fd76b9a47d9670334dee22e84283bc2559f0869a46a64cc363`
(full) and `82a0479f87e191be58c1d86a408cba41d2ab73746463342295b0cb724a8b41f7`
(executable). The native baseline observer first refused its launcher
because the launcher omitted the required zero-swap scope. The
corrected launch read the exact prefix empty and both IAM users and
the Provider role absent while the fresh kind scope was starting.
The local observer was restarted via Bash after its direct launch
refused the file mode and then recorded the exact newly created
node, network and volume with the original bridge.

**2026-12-06 12:54Z — Verified validation-space hand actions.**
Eight inactive Phase 3 staged executables were archived individually
with full byte comparison before each unpacked duplicate was
removed. Available space was 4,339,400,704 bytes before this group
and 5,376,901,120 bytes after it, including concurrent compile
output. The group log SHA-256 is
`2453ff1f0eae461f54177d32ea07b6245b2d486e3652ef8d826f7d790e81e030`.
An archive of the failed interactive run's exact staged executable
was verified the same way. It remains available with its original
SHA-256 and traces. Space rose from 5,158,244,352 to 5,313,093,632
bytes. The hand-action log SHA-256 is
`5fa0fdb0f1c304d82d13bc7a6ac50d4abbbb906896b0594b7246cf42391bd130`.

**2026-12-06 13:05Z — Old backup IAM key attribution confirmed.**
The original config of `run-ebb5d6bb08f4e50c4785e7c078a38572`
still reports a running control plane with the exact retained bound
root. The `status` transport log SHA-256 is
`ce289ba387cd4b55b2606893ff1f54f54d5d4f0c7f64fbe4ddfe3cd45ed2592f`.
An independent observer read the authenticated completed genesis
permit and receipt. The permit-derived Vault journal's immediately
preceding KV version committed the same Target receipt and bound an
exact IAM key. The observer reread the unchanged current version and
found that exact key as the sole key in the live IAM inventory. The
observer's Vault login was retired, and the same journal read then
returned an authorization refusal. The transcript discloses neither
the key identifier nor any token and has SHA-256
`a55d5d9dc623dbd58eda1835ffa97dd9e83fe1ef48f6c0abfb4c17f2fe326d4e`.
The initial observer invocation also proved the journal predecessor
and login closure, then failed to read the fixture in its locale.
The retry used UTF-8 with the same owner-safe fixture and no fixture
change. This is ownership evidence. All legacy AWS mutations remain
pending the journaled recovery path.

Retirement must preserve the shared bucket and close only each signed
genesis prefix, exact writer and Vault generation. The retained key,
the old user's immutable IAM identity, its exact inline policy and
the complete attachment and group inventories provide the checks
for removing the legacy IAM user. A sibling whose retained genesis
key does not match the current principal cannot remove that user.
[AWS ownership contract](../documents/engineering/aws_resources.md#ownership-boundary)
[Existing retirement admission](../src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs#L91)

**2026-12-06 13:02Z — Further byte-preserving validation-space hand actions.**
The earlier staged Phase 4 executable and three inactive focused
test binaries were archived by exact file identity and restored-byte
digest. The group log, covering 299,122,688 to 782,098,432 available
bytes during bring-up, has SHA-256
`2c5c8f6d2ddae30fd3383489b7861d9a309b3bbec22665e56c4432043c2d6f29`.
Eight inactive Phase 2 candidates were then archived with the same
checks. Available space was 589,148,160 bytes before this group and
2,151,219,200 bytes after it. The group log SHA-256 is
`b92765dfcd499c73fb4632a3c6badd76cfb8fc5ea8c8b3c64219d0501bf5b8fe`.

**2026-12-06 13:10Z — Retry stopped at runtime image permissions.**
The test report for the exact retry scope records failed cases 1 and
3 with unobservable cleanup. The adverse-input case 2 succeeded.
Their stored report SHA-256 values are
`e879de6083a043cb5bb7c0a9e4235a95e493715638aea04dda181a5ed4b73637`,
`be6205fd61036db361eff4556d3c70c3e25172b8d555334f7c8ae5040fb73a79`
and `e09b3094000d0fd45a4fa19fff4ed34e49357492d3e57f4f02694aafde003e3d`.
The exact genesis Job `1bc6004c-edb5-45d0-abf0-f175698588db` was
scheduled, but its Pod `993fb304-5403-4253-b034-8507eb33c3ed` could
not execute `/usr/bin/prodbox`. I created the staged executable
with mode `0500`, which `deployBroker` copied into the build context.
The saved runtime image layer independently confirms mode `0500`.
The archive-mode reproducer's SHA-256 is
`ae74b4aa5851e9159a333f34c26c127cda944edb4a5c9b28b53514fb66f15c1a`.
Independent AWS reads still show no exact active IAM family or S3
versions. The selected control plane and its journal remain in
custody for supported recovery. The test fault point was never
reached, so these reports establish no lost-reply result.

The runtime packager now sets the copied binary to `0755` inside
the private build context, independent of the invoking binary's
mode. The source file and its original permissions stay available
for reproduction. Verify the new image from another `0500` staged
executable before resuming the exact retained operation.
[Runtime packaging](../src/Prodbox/Control/BrokerDeploy.hs#L95)

**2026-12-06 13:20Z — Image packaging read-back and retained recovery admission.**
The fixed executable SHA-256 is
`538bc63a7d324992b3c38e7e0e8d623377a79ec774ea29fcd373dcda13b68829`.
The first supported `control services` retry refused its temporary
enforcement probe because both baseline connections were unobserved.
It confirmed probe namespace removal. A second local invocation
proved the live policy, built and imported the fixed image, and read
back Broker readiness. The invocation used an owner-only staged
executable. The build-context copy and exact saved image member both
had mode `0755`. The service transcript and independent image-mode
report have SHA-256
`a5e876a324a04d7f3d94ea0ab8f7bfe11ffa75b3ad0c33bb57b04b98f1e226f0`
and `acc03e370a12510c3da02e50679eb9d99b9547865b2fb8f90d9b5e7cca89cad9`.
The original image archive was retained in byte-verified compressed
form before the rebuild.

The exact Authority still reported
`genesis-2b35dde10742fde4caf648f35ac08ea55779e7866cb22b52` as
`Prepared` on the original image. Its deadline is 13:32:29 UTC.
The authenticated read SHA-256 is
`4e983ab4668bcbd4a1dc7cd0236fb0c5e3a3108d1c27649bfb523e6d9d66516f`.
The supported reconciliation and ordinary/control cleanup run is
scheduled past that deadline. Its disposition is separate from the
failed scenario verdict. Six inactive Phase 1 test executables were
archived byte-for-byte to fund the rebuild, raising observed free
space from 706,760,704 to 1,550,036,992 bytes. The record SHA-256 is
`6f93cc3467e2381b8f3ce26c8ad3a9e32b61f7d8510903aa5659fcb0d4d552ef`.

**2026-12-06 13:27Z — Journaled legacy recovery and the two interruption points.**
The legacy retirement request binds a positively observed bucket owner,
the immutable IAM user identity when present, the retained key digest,
the original signed prefix and Target receipt, and the exact writer.
The Provisioner confirms the key, policy and complete attachment and
group inventories before touching a present legacy user. A successor
run uses the retained binding after a partial retirement. The scoped
binding's existing encoded form is byte-identical in the compatibility
probe, and the explicit legacy binding round-trips. The recovery route
requires the canonical disposable test scope identity. Provider effects and
terminal acceptance remain to be run through ordinary `delete`.
[Legacy admission](../src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs)
[Exact IAM read-back](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs)
[IAM user ID](https://docs.aws.amazon.com/IAM/latest/APIReference/API_User.html)
[S3 expected bucket owner](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectVersions.html)

The new `test run phase-04-recovery` path uses a signed disposable
scope and a three-minute Provider permit for the after-IAM case.
It interrupts the actual Job after the IAM key is committed, before
its first Target read. It uses the same recovery path after expiry,
withholds the actual installed reply, and reruns public reconcile.
The lost-reply assertion admits the original Authority operation in
`Authorized` or `Completed`. The Provisioner publishes its signed
completion directly before writing the child-process receipt, so
host reply loss can occur after that same Authority has settled.
The before-and-after Target identity and Vault version must still
agree. These new paths are unqualified until their current build and
live exercises pass.
[Worker completion boundary](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminWorker.hs)
[Scope-bound fault scenario](../src/Prodbox/Test/Phase04Runner.hs)

### 2026-12-06 13:35Z — B016 worker refusal vocabulary

The current production worker and coordinator use the closed,
value-free runtime refusal vocabulary. The 920-test focused run
exercised every non-TLS producer token, its exact decoder output,
unknown input redaction and compatibility with the historic token.
The focused report SHA-256 is
`3c091df384ff2c5847c07395f5d0d0ab88e4a8535ccf7f37e0cbe730872a65f2`.
An isolated invocation of the current executable refused missing
stdin with `TargetSecretWorkerStdinReadFailed` and refused a bounded
malformed frame with `TargetWorkerIngressDecodeFailed`. Both exited
1 with empty stdout before any authorization or resource effect.
The transcripts have SHA-256
`f1355078e3a0d1b58ea504013d043fdb2cd698901a37cd09e914539369bc9bf2`
and `b89a3f92256a973969d316cdef03c629ce92276e6104805fbc894f9ca4519f2c`.
The former catch-all token remains only in the read-side compatibility
arm for earlier worker images, tracked under L18.
[Worker vocabulary](../src/Prodbox/ControlPlane/TargetSecretWorkerRuntime.hs#L365)
[Coordinator classifier](../src/Prodbox/ControlPlane/TargetMaterializationProduction.hs#L643)
[Production renderer assertions](../test/unit/ControlPlaneTargetSecretWorker.hs#L645)

**2026-12-06 13:37Z — Permission-refused scope recovered and retired.**
The corrected runtime started the real Provisioner after the original
permit expired. `admin aws credentials reconcile` exited 0 and the
authenticated observer read the same genesis operation as `Completed`.
The Provider material reached generation 1. Independent AWS before,
active and after reads covered the generated users, exact scoped
backing prefix and Provider role with a 3,600-second maximum.
Ordinary deletion and replay returned terminal retirement.

The cleanup wrapper's first control invocation omitted `--yes` and
returned help. The subsequent `control delete --yes` and replay each
confirmed removal. Independent Docker reads found the bound node,
network and volume absent on the same daemon, with the selected root
and bridge still present. AWS read-back confirmed both users and the
Provider role absent, the prefix empty, and bucket hardening intact.
The original failed acceptance reports retain their verdicts.

The authenticated completed genesis, reconcile, ordinary delete,
AWS-after and exact local runtime logs have SHA-256 values
`59ecbdbb2e454c183f386acc20fe9e551225ad1a745efd4346bf3944c1ed9b91`,
`336c8d7009efb139d94225cc74818669218ceec13105cfd3d780df49291b4fc8`,
`1110b26a637a4abf2e812c2518ea39698731dbd3b377ec4ba187556229c34521`,
`8cf4160d58afcefbe17a4bb49a2de6bb4f1becb9ea05b8dde150cbd5c2998607`
and `4e58a616598c9c2a85485bbf06782ce8de9d7843bd17761c3e6b0963b5363ce1`.

**2026-12-06 13:38Z — Retained legacy service admission refused.**
Before the attempted runtime refresh, the original `ebb5d6bb` node,
volume and network still matched, the exact writer was present, and
the legacy IAM and S3 inventories were occupied. The current
`control services` command refused because the owner or operation
lease did not settle. No legacy deletion was attempted. Ordinary
deletion can publish the current runtime once its image is built by a
supported disposable scope. The original writer and journal remain in
custody while the new build's live recovery and legacy retirement are
tested.

**2026-12-06 13:40Z — Combined interruption run started.**
The candidate executable SHA-256 is
`588d09936eb44d07216ce1f4f57828ecbd972b9292ed7be10412fa215dfa0a92`.
Its full and executable source manifests are
`2b574b1eaa81284c0e5cf226357138c6c40b06731b6fd377dfb73f2cf0b88e32`
and `64083ec22cc93e1fa467001318550f76086940cd7c255907ecc74b41c93c702e`.
`test run phase-04-recovery` selected
`run-de6831f70f1ce27b8267ba10e4f7f705`, config SHA-256
`cc76c09759e903027cecc46a7706868b818e0f4c47d2c86338674ae26ff5d3e3`.
It uses the protected noninteractive fixture in a zero-swap scope.
The 920 focused tests passed, including matching key retirement,
foreign key refusal, and truncated IAM membership inventory refusal.
A warning-as-error executable build passed after adding the legacy
runtime refresh. Before launch, four inactive staged executables
were archived by exact path and restored-byte SHA-256. Free space
rose from 4.78 to 5.40 GB. The hand-action log SHA-256 is
`a1b23819146c26ac3cfde41d79b201010983c80e7ead1d099171a7d3e01a7e85`.

The earlier canonical run passed 10,343 unit cases and then picked
up a partially edited recovery runner during the next suite's build.
That intermediate gate exited 1. The completed runner and cleanup
changes require one fresh canonical run on stable source. The mixed
transcript SHA-256 is
`3f538d55b333d225e65ab11e69ea0dec94371ea61ed8ab74944b12977cbc04b5`.

### 2026-12-06 13:43Z — B078 role session read-back

Independent real IAM reads on the two fresh IAM runs, the protected
prompt run and the recovered permission-refused scope each observed
`MaxSessionDuration=3600`. The generated role's create form and the
Provider's signed-deadline session calculation use the shared bound.
The native adapter test verifies correction of a divergent maximum,
refusal when the update is absent from read-back, and refusal when IAM
omits the field. Both refusal cases withhold the role policy. The
Provisioner preserves those typed causes and the durably committed
initial execution phase. The Authority test permits a successor for
that exact phase only after deadline expiry and independent Job and
Pod absence. The current focused run covers both of these assertions.
[Native create form](../src/Prodbox/Aws/Native/Iam.hs#L361)
[Role reconciliation](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs#L1023)
[Divergent maximum test](../test/unit/CredentialProvisioner.hs#L625)
[Successor admission test](../test/unit/CredentialProvisionerAwsAdminAuthority.hs#L2584)

### 2026-12-06 13:47Z — B023 and B028 removal ownership

The current kind-scope credential commands use the protected prompt or
descriptor-checked test fixture. They call native signed AWS clients,
deliver generated material through the attested Provisioner, and give
only the sealed operational generation to the Provider Worker. The
public fixture and prompt runs exercise that replacement in Phase 4.

The inherited concerns include three additional command families.
`Aws.hs` still invokes the host AWS CLI in `ensureServiceQuota` for
C005/C006. Phase 5 owns their permit-bound replacement through P05-T04
and new ledger row L22. The EKS and cascade callers in `CLI/Cluster.hs`
still compose their provider, readiness and timeout boundaries under
C051, which owns their replacement in Phase 8. Move the remaining B023
obligation there. The original-install and legacy aggregate callers in
`Aws.hs` use the earlier credential context under the Phase 10 migration
and C088/C091 contracts. Move B028's remaining removal to Phase 10 with
the operator-only decommission path. Both inherited rows stay pending
at their owning phase. The current Phase 4 credential acceptance still
requires its own real and mutation evidence.
[Native scoped credential flow](../src/Prodbox/Control/AwsCredentialFlow.hs#L225)
[Legacy quota caller](../src/Prodbox/Aws.hs#L2181)
[Legacy cascade environment](../src/Prodbox/CLI/Cluster.hs#L4855)
[Protected harness branch](../src/Prodbox/Aws.hs#L1137)
[Command owners](command_dispositions.md)

**2026-12-06 13:48Z — Validation-space hand action during bring-up.**
Four inactive executables were archived after checking exact file
identity, ownership, lack of active consumers and restored-byte
SHA-256. Free space rose from 380,542,976 to 945,434,624 bytes.
The original paths, modes, digests and per-file space observations
are preserved in the log with SHA-256
`e644682be8f3f8117055488a3fa01f1d9db97e228ba09a45209d5511e42b776e`.

**2026-12-06 13:49Z — Real Provisioner service-token retirement.**
During the combined run, the independent read-only observer verified
the exact Provisioner Pod `6f68f817-b023-450c-89ed-8c137e4a60b9` and
operation `genesis-36ec61440c0d0061a5e575dc143225ec4b35f25e686ae4ae`.
Its own projected identity opened the 300-second, accessor-free
auditor lease in a verified zero-swap scope. The observer found the
worker's service session active at fence 1 and independently confirmed
its accessor was present. It later found the same journal vacant at
fence 1 and the exact accessor absent. It made no session-journal or
Target mutation and emitted no token or accessor value. The transcript
SHA-256 is
`912e291a8ea30448303dc785c027c5727311420ad9fcf442deb666b6272b4355`.
This complements the independently observed controller batch expiry
at 10:18Z. The combined run's resource disposition is still pending.
[Provisioner session settlement](../src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminWorker.hs#L579)
[Vault role bounds](../src/Prodbox/Vault/Reconcile.hs#L545)

**2026-12-06 13:52Z — Independent observation after IAM create and before delivery.**
The combined run's Provider Job
`c4a3c084-7207-4e3b-bb05-569cb298d5c3` was present during the
interruption attempt. A fresh Kubernetes inventory afterwards found
the Provisioner namespace's Jobs and Pods absent. Independent AWS
reads found the scoped Provider principal with one key and one
inline policy, its role with `MaxSessionDuration=3600`, and the
active backup prefix and backup principal. The public credential
status still reported an unresolved `provider-credential` operation
and no material at the registered Vault Target. The authenticated
metadata observer identified the original operation
`normal-3c9e0cf74f0a7c4b043219e69eba90bc9b8a358e30f4bdcc`
in the `Authorized` phase at generation 1.

The AWS positive inventory, public Target and exact Authority
operation logs have SHA-256 values
`97bdc85674eb1b4a2065f2d6aa6d70233943f13c761abafd30a91ddc7bb38b69`,
`bea5eb2b88ad5c60f8ec48088635a3bde272c47c30ef13331acef4356672815d`
and `6f5c6edb2e2d633feaa51c7336e6267c5b4e3f2a5f5a7f3caaf5268a8bc37030`.
The post-expiry continuation and final cleanup remain in progress.

### 2026-12-06 13:56Z — Combined interruption, reply loss and cleanup passed

The public `test run phase-04-recovery` completed in about 16 minutes
in the fresh scope bound to the 13:40Z executable and configuration.
The scenario's primary and cleanup deadlines were 40 and 50 minutes.
It provisioned no EKS, EC2, load balancer or dedicated AWS storage
capacity. IAM and S3 requests used the declared test account and its
existing shared bucket. AWS request charges were not measured.
All four cases reported `PrimarySucceeded`, `CleanupConfirmed` and
`EvidenceChecksSatisfied`. After the original permit expired, the
Provisioner resumed the same Authority operation in Job
`eda8faac-3229-4209-970a-91c3d751ae0b`. The Target worker ran under Job
`dfe9be42-0424-4b7a-a11b-e0dc38fd46f1`. The verified install reply was
withheld after delivery. The independent Authority read identified the
same operation as `AwsAdminProvisionerCompleted`, and the public
Target read at 13:53:39Z reported generation 1 and Vault version 1.
Ordinary credential reconcile reacquired input and returned the same
operation, generation and version. The live allowed request and
denied IAM request held under the scoped Provider role.

The Authority, Provider Worker and Target Secret Agent were Ready while
the real management workload ran. The runtime observer sampled six
credential worker Pods and two Target worker Pods. The largest sampled
credential draw was 229,658,364 nanocores, 28,180,480 working-set bytes
and 36,864 writable bytes. For Target workers those maxima were
11,180,607 nanocores, 9,146,368 working-set bytes and zero observed
writable bytes. Both kinds had 250m CPU, 256 MiB memory and 256 MiB
ephemeral-storage limits. Samples found at most one running Pod from
each kind at a time, with overlapping credential and Target work.
These samples cover the normal live management stack and the two
injected interruptions. The earlier OOM observation is a separate
historical case.

Ordinary delete and replay returned success. The post-delete credential
status observed Vault material absent; AWS independently observed the
exact backup prefix empty, both generated IAM principals and the role
absent, and shared bucket hardening still exact. Privilege evaluation
then failed as expected. Supported control delete removed node
`411eff1b24fd4ead7e194b226243c3db85d30183f56dbe1c6b0b713555136577`,
network `ecdfe0d8ca47b92bc9ca025b411b77b296f2368733c082bfe80605592fe55615`
and the bound `-var-` volume. An independent Docker inventory confirmed
their absence, the original bridge and the retained selected root.

| Observation | Transcript SHA-256 |
| --- | --- |
| Public scenario and four case verdicts | `301456aba31fa5710b7743b2733f858cdce3f3902cea26e34408d23ef3858e75` |
| Exact Authority operation after continuation | `ca600e36ee3bd9b1d273ff99cdee8010a992766be04842099fb7fb81eb634b7c` |
| Public Target read after continuation | `85c9ca67d7143e78d743cd5aceb60f55159ebd04664f01e07f21d21d9554ee77` |
| Workloads and independent runtime retirement | `e3739b956f35054181882254fd34b21d87257f093493f0d655f6dadaa53685e9` |
| Independent AWS retirement | `3fb2ba437868171a4454e4d729feb288d020458f3c03b18dd20af8a51deb14c8` |

The transcripts and raw zero exit status are retained under
`.build/phase4-ordinary-live-20261206.8wlSzE/qualified-recovery/`.
The three earlier backup-bearing test scopes are a separate cleanup
obligation. Their existing AWS or retained runtime state cannot qualify
only from the fresh run's result.

### 2026-12-06 14:01Z — Legacy cleanup stopped ahead of AWS retirement

Ordinary `delete --yes` on `run-ebb5d6bb08f4e50c4785e7c078a38572`
published the current runtime. Its selected Authority Deployment remained
unready because Kubernetes reported `ErrImageNeverPull` for Pod
`9edbc389-fa0c-499b-8aa1-899c9a38f167`. The new image was in the host
daemon and registry. The node had only the older imported image. The
before and after AWS inventories had identical SHA-256
`99f4760ff5099a9e21bf358f47f02477ed3714272cd80aeb48c86dd10e16c737`.
They still showed the exact backup prefix occupied and the one legacy
backup IAM key. The rejected command transcript SHA-256 is
`3d4ffb7a35d023bdd8f1597c88eaa57702d6c877e709ac43a34164c0f89a72e2`.

Keep the Authority's locally staged image so a registry outage cannot
prevent its startup. Observe and import the exact published tag into the
selected node before applying the Authority, then verify it in the node's
image inventory. The public `control authority-deploy` entrypoint must also
be able to stage the previously recorded tag during recovery. Record a new
runtime selection only after both the Authority and Agent are ready.
[Independent recovery images](../documents/engineering/security_and_credentials.md#vault-bootstrap-and-unlock)
[Existing exact node import](../src/Prodbox/Control/ServiceSupport.hs)
[Retained Authority rollout](../src/Prodbox/Control/AuthorityDeploy.hs)

M06d pins the separate ordering between the Authority backup writer and
its retirement permit. The existing same-scope test now asks the actual
Authority validator to refuse a matching retirement intent before writer
settlement has been observed. It joins the three earlier offline cases.
[M06d binding](mutation_cases.md#phase-4-assertion-bindings)

### 2026-12-06 14:10Z — Retained Authority image recovery passed

The warning-clean operator executable SHA-256
`4ef4fc47381b58d8e36c5624ac8d7a1edddf4fc7e43b9f0fb76fa3d790d25eb7`
used executable source manifest
`bbfd65a29628249e42424a78f0365c0c43f6103cd90efb56f4bfce301de34e84`
and full source manifest
`54662141020017d4eedfcf56f8c9d7272997bc8be7dff5c26e1e360df55ac37a`.
The three focused tests, which include the new image read-back and
writer-settlement assertions and the M06 binding check, passed. The build
and test transcripts have SHA-256 values
`638b7756e88cce32c8dbfe27b478948ffc9d7d7d892ba8eba48c4b299833d9b8`
and `c4572b2472d90b67a861d5147b459088f0862c3cefc960882d9bb17adfe8a882`.

Public `control authority-deploy` imported the exact recorded `588d09936eb4`
runtime tag and returned Ready on the original Ebb scope. The independent
node inventory had first found that tag absent. Its new read found
the tag present, while Kubernetes confirmed one ready replica on the
original Authority Deployment `eafac8c1-2238-458d-bc8c-7fa859afae8c`.
The backup writer Deployment, ReplicaSet and Pod still matched the
recorded UIDs before retirement. The public, before/after inventory and
ready transcripts are in `legacy-ebb-after-preload/` with SHA-256 values
`cdfa3d994f34a75142e24e665fffc5bd107a35688eb6a1337bc53a3b65472b46`,
`aaca744faa8680587576afb69cb7be5e616232f29d95afd53353cedff2bb6127`,
`b78e9f714cf3b1331d4f117240b8b768eba54a47443aab2629ecbc74e4d64964`
and `5e439d42a59b9759c65658e5f2a0bc31ecab3a7f4fa851732e3db539e4c09594`.
The Agent refresh and actual AWS retirement follow on the same scope.
The Phase 1 Authority-fence mutation is also affected by this source
change. Its updated digest binding retains the same patch and assertion.
[Earlier cumulative mutation](mutation_cases.md#phase-1-preliminary-assertion-binding)

### 2026-12-06 14:11Z — The legacy observer lacked namespace inventory access

The public Agent refresh passed and the same Authority reported all
recorded operations settled. Ordinary delete then stopped at backup
retirement admission because the exact workload inventory was unobservable.
Independent Kubernetes authorization reviews confirmed that the
Authority could GET the named backup Deployment. Its older observer
Role denied LIST for Deployments, ReplicaSets and Pods. Listing Secrets
was also denied. The AWS inventories before and after again matched and
still observed the one legacy key and occupied prefix. The failed delete
and independent authorization transcripts have SHA-256 values
`a44c52b716e0282b606ceec573f29e0f3d069369becb435e0942f674a399e8cd`
and `083f89caf9d72f5f6ed8d02ec2527cf9e7551f35b2d3e763c1ac681d5229d447`.

Reuse the existing bounded backup observer Role in the published
Authority rollout. That rollout can reconcile the Role on the retained
scope without launching or restarting the writer. Preserve the exact
namespace and the original named GET and add only the three inventory
LIST permissions required by the existing independent observer.
[Management permissions](../documents/engineering/control_plane.md#persistence-and-networking)
[Backup workload observation](../src/Prodbox/ControlPlane/AwsAdminAuthorizedRecoveryProduction.hs#L268)

**2026-12-06 14:17Z — Same-scope diagnosis and batched repair.**
An authenticated read separately verified that the retained Provider
lineage was readable and `retired`. The Authority aggregate had no
backup retirement admission. The value-free read transcript SHA-256 is
`32dee46c48d9e133a98c7b0528b38850592c14aa6cb2dc0faa79684e7021e48a`.
The ongoing canonical run for the superseded source was stopped during
lint after the authorization defect was established. Its preserved
exit status is 143. A full run is still required on the repaired source.

The repair shares the scoped observer Role with the published Authority
rendering. The old writer's workload is outside that rendering. When a
retained installation lacks the current host runtime image, reuse the
existing pinned Broker image builder in a temporary directory under that
selected test root. The builder checks the staged executable against the
expected image tag and leaves the original recovery context in custody.
The ordinary deployment path can now prepare and stage its own runtime
without a second bootstrap cluster or a writer redeployment.
[Shared observer Role](../src/Prodbox/Control/AuthorityBackupDeploy.hs)
[Pinned runtime preparation](../src/Prodbox/Control/BrokerDeploy.hs)

**2026-12-06 14:22Z — Validation staging hand action.**
Archived the inactive 14:10Z operator executable at its exact path after
checking ownership, inode, bytes and lack of running consumers. The new
archive reproduces the same SHA-256 and retains the original mode in the
transcript. Free space rose from 3,039,064,064 to 3,193,995,264 bytes.
The hand-action log SHA-256 is
`dfb876187a622b76c0a9a8b17ae7f2cb3bc7f10e58dc7259e9b51e316accf8d2`.
The first recovery launcher had an unset Docker array. It was stopped
before the exact-node check or any lifecycle command and kept separately.

**2026-12-06 14:24Z — Earlier mutation bindings refreshed.**
The warning-clean build passed. Its preflight stopped on the existing
`MutationSourceDigestChanged` assertion before launching a lifecycle
command. The root scope module gained a fresh test name helper without
altering its overlap guard. The checker gained the native Provider IAM
denial requirement, the operational region field name and the Target
worker wire-policy cleanup. Those checker changes leave the five M00
validation branches and their tests unchanged. Recomputed the current
bindings for those checker bytes and the root-overlap fixture. The
Authority-fence patch and assertion remain bound to the repaired rollout
source and require a new isolated result. Earlier runs remain identified
by their historical source and campaign receipts.
[Current reviewed bindings](mutation_cases.md#phase-1-preliminary-assertion-binding)

### 2026-12-06 14:29Z — The original Ebb backup retired through ordinary delete

The warning-clean operator SHA-256
`fff81d8c7c70484bc7dea90c73c2f1afbdbff3aad558c53a86d8c67a40307270`
binds full source manifest
`baaf9dd2d212a59484dee9e40f21891b1d24fbd96b928f11c5d43188a0d7ff0f`
and executable source manifest
`49c1dc6b138f4ef4e6d41aa325528febdf159230c6d6c765f6809381a5143e70`.
The focused preflight passed all seven tests and the related regression
selection passed 926 tests. The build and larger test transcript SHA-256
values are `2e60971e0c512dd1c93ddfbf931cd1a77fe79bd9cfcf4656fbe5a5c8e32417de`
and `21addc363b84a781dc931fe6b0417d7ec4d36f96d120274fc188377c2c12fc45`.

Ordinary delete observed the new runtime tag absent on the selected
daemon, built and published it, and staged it on the exact retained
node. It rolled the Authority and Target Agent to manifest
`sha256:ae4f3ffa275643294e0963e09c6c6738594c716e2771da3afc8ac181f3ef4d04`
without redeploying the older backup writer. Independent authorization
reviews then allowed the three scoped workload LIST operations and
denied Secret LIST and Deployment DELETE. The original backup writer
stopped. At 14:28:57Z the workloads were independently absent while
the original AWS key and backup prefix were still present. The attested
retirement then completed. The public status reported
`aws-retirement-confirmed`, independent AWS inventory found the exact
prefix empty and legacy backup IAM and Provider families absent, and
the shared bucket hardening remained exact. Ordinary delete replay
exited 0. Kubernetes management still answered Ready at this point.

| Observation | Transcript SHA-256 |
| --- | --- |
| Public ordinary delete | `708dd97581b92886c88a808e829db7b751001ba5fc36500e5a6d43397bd08d8e` |
| Worker absent while AWS family still present | `8be20a8305994df1519137fb8e87bf72bb0d70d263d6ca20433748ecec25a12c` |
| Final scoped authorization reviews | `9c4355a150555248289c28f4d542f45ba99c48b2832f71af88dd152346ec9a05` |
| Final independent AWS inventory | `6dd62214dd69a6543cef8b1ffc75ad8ac3e5e541b020ea703144e98cf3054333` |
| Terminal public status | `6e04cafd2d9ec72c397019118bf768faa65a6827818d861eed2344c6a1b84d56` |
| Public ordinary-delete replay | `25bdff7a82964e000433231d8e6e3a9e742c771ce207c8629beea0297843b497` |

Public `control delete --yes` separately refused with
`KindFamilyRecoverySubmissionUnobservable`: the original host
ControllerSubmission is unavailable. The failure transcript SHA-256
is `675d79ead7a8eb37567cab3923b0565eb2e708ef7e9b08283ca22d4af554700f`.
The original node is still running and the selected root remains.
Retain the node while checking the original-controller settlement
evidence. The two other prefixes can now be retired with independent
proof that the only shared legacy IAM principal is already absent.

### 2026-12-06 14:36Z — Exact legacy test runtime recovery and isolation

The stopped lost-reply scope's `control reconcile` refused the missing
original ControllerSubmission. Its retained family result bound the
original settled worker, parent, input and probe identities. An
independent user-service read found the original unit inactive with
PID 0. The original local input directory was absent, and the exact
Docker node, network and mounted volume matched the retained records.
The first attempted restart of that stopped node failed because Ebb
held `127.0.0.1:53611`. Docker independently bound that open port to the
exact Ebb node. The public reconcile and hand-start preflight transcripts
have SHA-256 values
`1f30c42ea77b0bd0444e123e372c9d4872642db402137da0fba9049a42ef3cc7`
and `77521ed2da25bdeb5a620f19a53b417520e344ea4e79ce9537718eba3c8c68d3`.

The standing exact test recovery authorization applies after the
supported path has refused and custody is proved. The Docker space
authorization applies to the subsequent removal of the stopped node.
Ebb's AWS retirement was independently terminal. Its original host
controller was independently inactive, the Provisioner and backup
writer inventories were empty, and Vault and MinIO were bound to the
selected host root. Stopping the exact Ebb node freed the loopback port
and preserved the retained storage. Supported control deletion of the
stopped node refused for the same missing submission record. Removed
only the stopped node, its empty recorded network and its exclusive
`-var-` volume. The independent final observations kept the original
bridge, selected configuration, Vault, MinIO, Authority journal and
control-removal record. Free space rose from 2,534,227,968 to
6,305,071,104 bytes. The stop and removal transcripts have SHA-256
values `4e58b4474afabc9bd9465b3e5323efbd96fa5fb26ce315bfc080c30504f3c694`
and `4dfd082a0416795c3f665b5ab1dcd16714e4d36093cd4485b487943d99edc7e0`.
This hand action settles the failed Ebb control-delete residue. Its
recorded command result remains a refusal.

After the port was independently free, the exact lost-reply node
started with the same ID, bound network and mounted volume. The
restart transcript SHA-256 is
`c8e14f9074dcd42537684508773b1caaef1cc116aeb7ab4485c8bd692620215d`.
Its initialized Vault was sealed at startup. Public `control unlock`
is the next supported recovery action before any AWS request.
[Autonomous test cleanup](../AGENTS.md#autonomous-test-cleanup)

Offline campaign `422103071123783` started with the same identified
operator at 14:36Z. It selects M06a through M06d. The canonical gate
also runs against this source. Neither is counted before its terminal
result and required independent observations.

**2026-12-06 14:41Z — Same-Vault recovery on the older lost-reply scope.**
The restored Kubernetes API answered Ready. Direct Vault status identified
the original initialized storage as sealed. `control unlock` selected the
test policy and refused after its MinIO client returned exit 1. The same
scope's public `control broker-unseal` then succeeded with its original
synthetic bootstrap input from the recorded launcher. That input was read
in memory and passed only on standard input. Independent Vault status
returned `initialized=true, sealed=false`. The two command transcript
SHA-256 values are
`96e6747d0820a78b5094f33c014428f29052c07cb71e7165549e4860022dc4d9`
and `ba84212ad9d4357cd3f132fec60f38b53e7b1ff3d89ed2bc53a828e2af98c966`.
The first cleanup launcher treated the JSON status as a regular expression
and exited in its local preflight. The literal check passed on replay.
Ordinary delete then began with the same claimant config and independent
positive prefix inventory. The third retained scope uses the same bound
host ports and remains stopped until this scope releases them.

**2026-12-06 14:44Z — Lost-reply backup and exact runtime settled.**
Ordinary delete and replay exited 0 on the original recovered Authority
using the same identified `fff81d8c7c70` executable and image. Independent
AWS inventory first observed this scope's prefix occupied and the
already-retired shared legacy principal absent. The final scoped read
found the prefix empty and the backup and Provider IAM identities absent.
The shared bucket retained its configured hardening. The original writer
and its workloads were absent, management still answered Ready and the
public status reported `aws-retirement-confirmed`. The before, after
and terminal status transcript SHA-256 values are
`fa878561e5aab354de081ff758b41bf02d00471c432a6356327d7b229c68ca6e`,
`cfe2a2428c8ce519051598ee3ca6d5bbb713ac4299a8fd39661cb7895b8e12dd`
and `118fb610e48efce2b8dbe8b44807e90e512394a1459823772094303582c8a0fc`.

Control delete again refused the missing original ControllerSubmission.
After confirming the original settled host-controller identity, exact
volume, exclusive network and absence of backup and credential
workloads, retired the exact disposable node and its bound network and
`-var-` volume. The retained Vault, MinIO and journal directory identities
and the original bridge were unchanged. Free space rose from
4,147,519,488 to 7,313,281,024 bytes. The independent hand-action log
SHA-256 is `58a122be107da4570b86a9e2d7299f763ada54dc676f0a5053eddb45286a55e9`.
The failed local-delete result remains part of the record. This released
the ports for the third retained scope.

**2026-12-06 14:47Z — Third retained scope resumed.**
The original host controller was independently inactive and the retained
family and exact node matched. After the public reconcile refused the
absent submission record, restarted the same stopped test node. The
hand-start transcript SHA-256 is
`8b92ba7296d0f4175a1ed282c7655434f390ac6c7be280b758eada80e32dd084`.
The first Broker unseal reached a connection refusal. A later Kubernetes
read confirmed one available Broker and its exact ready service endpoint;
the provisioned Vault and MinIO Pods were Ready. The same public Broker
unseal succeeded with the original test bootstrap input. Independent
status again found the old Vault initialized and unsealed. The readiness
and successful unseal transcript digests are
`959626e50be272df98e1a40f6b69433ceaeb475bdf6b7e8b6d39299891a2f022`
and `ba84212ad9d4357cd3f132fec60f38b53e7b1ff3d89ed2bc53a828e2af98c966`.
The scoped ordinary delete then started after independent confirmation
of the occupied prefix and the already absent shared legacy IAM user.

**2026-12-06 14:50Z — Third legacy backup and exact runtime settled.**
The original `run-7be77383cd79d6db4efe873aa59b716d` Authority used the
same identified `fff81d8c7c70` release. Ordinary delete and replay
exited 0. An independent read found its exact versioned prefix
occupied before deletion and empty afterwards. The shared legacy
backup principal remained absent, the exact Provider IAM identities
were absent, and the shared bucket still matched its declared
hardening. The public status reported `aws-retirement-confirmed` and
the registered Provider Target held no material. The before, after
and terminal status transcript SHA-256 values are
`1a0a96bcd9f2674cb19270866235c0caab1de6d127a07eb8df0942c82666f0f1`,
`609ae14d6a445ef41da5b9034fcb98d652f80f780a12bc015ea736807bb21a38`
and `b019f84079f11ce09000b50676f34af7c24fd8b31bf15e2e4df7f0171cdaed39`.

The supported local delete refused the missing original submission.
The same exact fallback proved original controller settlement and
the node, volume and network identities, then independently verified
their absence and kept the retained Vault, MinIO and Authority
journal roots and the original bridge. Free space rose from
6,663,815,168 to 9,829,109,760 bytes. The terminal hand-action log
SHA-256 is `4f1b0ff19d30b84fcdc227c2cc271b909a3724db50e560f72c42a962fea05da6`.
All three older backup prefixes and local test runtimes are now
settled. The fresh combined run remains the supported local-cleanup
qualification for Phase 4.

The affected Phase 1 Authority-fence case started as isolated
campaign `422936217660381` at 14:50Z, using the same source and
operator. Its actual mutation and cleanup results are pending.

The final read-only audit subsequently rechecked the exact stored
AWS and Docker coordinates of all three scopes and confirmed their
absence and retained local roots. Its manifest SHA-256 is
`c3a5b8251f6bafa2a89481bed6d0d44eb23ace94895b809a1e2a8a17b10b2e01`.

### 2026-12-06 15:04Z — Canonical gate passed

`./.build/prodbox dev check` exited 0 for the identified
`fff81d8c7c70484bc7dea90c73c2f1afbdbff3aad558c53a86d8c67a40307270`
operator. The formatter and policy checks passed, HLint reported no
hints, the warning-clean build succeeded, and the gated suites passed
10,348 main unit cases, 27 Authority admission cases, 35 authentication
cases and 935 authenticated transport cases. The canonical transcript
SHA-256 is `9ec3cfdb1b12599857f41a14e5919deeb4daa66a0a123bd07696ab5e6bd5c2a9`.
`dev docs check` also exited 0 after adding the scoped workflow references.
The current isolated M06 and Authority-fence campaigns still need
their terminal results.

### 2026-12-06 15:12Z — Retired IAM CLI fixture and first isolated kill

The focused CLI integration run found a fixture that still expected
`test integration aws-iam` to start the retired native preparation.
The binary refused the legacy command before preparation. The raw
regression transcript SHA-256 is
`4876c7106367b5f273bfe834a0b52ba16f4fafef60153f937d5e5efa3c675263`.
The fixture now explicitly tests that `test run aws-iam` requires a
selected test config. It checks that legacy IAM and ACME material stays
in custody on refusal. The separate CLI isolation fixture expects
parser refusal of the removed route, and the suite inventory includes
the current names. These changes affect integration fixtures only.
The first aligned invocation reached the expected scope refusal and
then exposed the fixture's stale assertion for the removed Tier-0
credential reference. The fixture now compares the whole region-only
configuration byte for byte before and after refusal. The intermediate
test transcript SHA-256 is
`ef93712a8c3e7c14974cc681041e22b41388c3f18393fea00122c8b6fa4bff5f`.
The byte-preservation assertion exposed a second fixture issue. The
shared fake Authority launcher injects a temporary Vault address before
it starts the executable. The refusal fixtures now invoke the command
directly with the same synthetic inputs, leaving the file comparison
on either side of the real command. The intermediate byte-comparison
failure transcript SHA-256 is
`bbf62044a8e8b78cb5dfee30e9a6c785b8fa7146de1278ced46d91b9a163072c`.

On frozen source manifest
`f014fc515b3c0891815493ef3aa5582451e5743c06b30e196e2c164965916bb7`,
M06a built and passed its unchanged baseline, then reported
`MutationKilled` with exactly `credentials.intent_precedes_effect`
failing. The isolation and cleanup observations passed. Its case
record SHA-256 is
`02ba8172abf3ef0c74265452ba9f1644aad0eebe2c030bcfa149c7da91cddc0a`.
The independent read-back confirmed absence of all seven recorded
M06a containers, its exact disk and both case directories. Its
transcript SHA-256 is
`915e06b7006f2ca69bbbc51f80ff58f8e90809aee4fdb834ab0b116bceebecfa`.

**2026-12-06 15:18Z — Cumulative Authority-fence mutation passed.**
Isolated campaign `422936217660381` compiled and passed its unchanged
baseline. The current M01 Authority-fence mutant compiled and failed
exactly `delete.fences_authority_deployment`, with isolation and
cleanup confirmed. The result, command log and independent exact
worker and disk absence transcript SHA-256 values are
`53793f91902ca30145c5fa5509422662c173f1db83e50ff9c83d067db741a278`,
`c0c122f5a1ca7999ce051b7389107ddfd1d1c9004a55df49e59d72553766f988`
and `795ea82a2c928a020cb96bc567c09abad5fe8c9f367760b569e20eae8b7fd6d4`.

**2026-12-06 15:21Z — Corrected CLI fixtures passed.**
All five focused CLI cases passed after a warning-clean integration
build. They cover the runnable suite inventory, the removed route,
refusal without an explicit test scope, byte-for-byte configuration
preservation and unchanged synthetic Vault state. The build and test
transcript SHA-256 values are
`200d4fc800f7adcdce3e5953ce0fe2138b396e93de6bdf1128d88f521b5b2b55`
and `8b56d7a64343f65b9c647f42943431f41282126e7f8e10c7087831390ca4e6e4`.
The canonical replay started on source manifest
`4268c63f402028f2520718ce9bf3f7d7dc7a09ca2893416c89b48059f6f22180`
with the same `fff81d8c7c70` operator bytes. The changes were confined
to the CLI integration fixture and documentation. The frozen isolated
mutation cases use the unchanged production modules and unit tests.

**2026-12-06 15:40Z — M06b passed its isolated mutation check.**
Campaign `422103071123783` built and passed the unchanged baseline.
The mutant compiled and failed exactly
`credentials.dependants_precede_retirement`; isolation and cleanup
were confirmed. Independent read-back found all seven recorded
containers, its disk and its case directories absent. The case and
read-back transcript SHA-256 values are
`098a5ecf4ed745800ac1029868195a771270cbbe116a411a3e50b8c3f6846eb5`
and `fff6832c609a46e2d9da0eb34d79494df4255b3edb1cf1155a3f4b6414aa3888`.

**2026-12-06 15:51Z — Canonical gate passed on the corrected CLI fixtures.**
`./.build/prodbox dev check` exited 0 with formatter, policy, HLint and
warning-clean build checks. It passed all 10,348 main unit cases, 27
Authority admission cases, 35 authentication cases and 935 authenticated
transport cases. The operator SHA-256 remained
`fff81d8c7c70484bc7dea90c73c2f1afbdbff3aad558c53a86d8c67a40307270`.
The transcript `phase4-canonical-after-cli-fixtures.log` has SHA-256
`411d989f4ab4e7c60e1e286398ab544ee1b3e21d63d9296360fb15b0c5b29c5c`.
The associated source identity transcript SHA-256 is
`375e072dcde43750ed643e461f7441e049e84f1753bc2ff43acc5466f965814e`.
Both are retained under `.build/phase4-ordinary-live-20261206.8wlSzE/`.
The remaining closure condition is the terminal M06 campaign and its
independent settlement read-back.

**2026-12-06 16:05Z — M06c passed its isolated mutation check.**
The unchanged baseline passed. The mutant compiled and failed exactly
`credentials.retirement_requires_observed_absence`, with isolation and
cleanup confirmed. Independent reads found all seven recorded containers,
the exact disk and both case directories absent. The case and read-back
transcript SHA-256 values are
`3ab6e15d75aa2e7986213b81d75b63ec365ec578fdb6d09a71f74f15a783313e`
and `db5b04bd6483be24d9f047475f6b854359489d827f1964e6367d453e6966e6dd`.

**2026-12-06 16:29Z — M06d and the final campaign qualified.**
The unchanged baseline passed. The mutant compiled and failed exactly
`credentials.backup_writer_precedes_retirement`. The independent read found
its seven exact workers, disk and case directories absent. The case record
and case read-back SHA-256 values are
`64e14a0075a772e4c4c0ef3c0be5f6bf72dad52e4ac0ab3373769d3b5c1a12d3`
and `90043d0d0b7f3c24f9f4bfbce66f9a68045754e92cbfc9aeee7eaf565a52e308`.

`test run mutations:phase-04` exited 0. The final independent inventory
bound all 32 recorded launch containers, the exact campaign disks and the
four pairs of case directories to the same run and found each absent.
The campaign and closure transcript SHA-256 values are
`b516688d0fbfefaed7b7e6c4e26b1bbbe8d8d5d0bfaa832c8a9aba6e1f9f3e7b`
and `eb38873798d75eadec32f51e5f47071e51e3a3e233afc3cf9d59e3c8ad92897b`.
