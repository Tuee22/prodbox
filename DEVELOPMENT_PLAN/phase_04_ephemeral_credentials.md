# Phase 04: Real Ephemeral Admin and Operational Credentials

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Accepted target implementation contract; documentation adoption does not certify runtime behavior.

> **Purpose**: The operator prompt and test simulator use the same real Provisioner workflow to create, use and retire least-privilege prodbox credentials without persisting elevated input.

**Phase**: 4
**State**: Active
**Prerequisites**: Phase 3 complete; declared real test AWS account, allowed region, explicit spend/time budgets and owner-safe test-secrets.dhall fixture. These are external inputs, not later product deliverables.
**Acceptance**: A04-01, A04-02, A04-03, A04-04, A04-05 in [acceptance_cases.md](acceptance_cases.md).
**Critical mutations**: M06 in [mutation_cases.md](mutation_cases.md).
**Owned removals**: L10 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Inherited removals**: B016, B023, B028, B037, B078 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Evidence**: No current implementation/completion evidence recorded. Historical results are regression inputs only.

[Resume from the numerical queue](README.md#resume-here). Follow [development_plan_standards.md](development_plan_standards.md); this file owns its tasks and closure, not another queue.

## Public outcome and scope

The operator prompt and test simulator use the same real Provisioner workflow to create, use and retire least-privilege prodbox credentials without persisting elevated input.

Only capabilities delivered through this phase may be active in its public commands. Later capabilities stay explicitly unavailable; do not add successful stubs or private-only replacements and postpone public use to Phase 10.

## Implementation tasks

- [ ] **P04-T01** — Implement one ephemeral elevated ingress for the real protected operator prompt and the test fixture’s simulation. Validate the owned no-follow regular file descriptor and 0600 mode without exposing its bytes.
- [ ] **P04-T02** — Commit exact IAM-family intent before the first possible elevated AWS mutation. Implement the bounded Provisioner and scoped role/session policy; reject ambient AWS profiles/environment credentials and fixture-to-production config copying.
- [ ] **P04-T03** — Deliver generated operational material to real Vault under exact deployment/generation identity. Keep elevated bytes out of Vault/MinIO/config/Kubernetes objects/argv/environment/logs/evidence.
- [ ] **P04-T04** — Extend ordinary delete to this first AWS resource family: settle dependants, remove generated IAM keys/principals/policies, independently verify final absence using the still-available ephemeral verifier, then retire Vault generations.
- [ ] **P04-T05** — Implement restart and applied-but-response-lost recovery with re-prompt/fixture reacquisition for the same journaled operation. Preserve needed credential capability until all dependants are terminal.
- [ ] **P04-T06** — Run real IAM/STS/Vault allow/deny/use/retirement, interruption, malformed fixture, redaction and actual supported token lifecycle checks under real management-plus-worker load. Kill M06 only offline.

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

## Real acceptance and independent observation

After implementing the active slice, run the built operator against explicit owned configs through `prodbox test run phase-04`. This target scenario includes prior accepted cases and the new cases listed below; the runner is delivered in Phase 1. Invoke actual public handlers rather than a second harness-only bring-up/cleanup implementation.

The linked catalog defines the exact real workflow and observer for each case:

- [ ] **A04-01** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A04-02** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A04-03** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A04-04** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A04-05** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.

A result is incomplete if its independent read-back, scope/source binding, worker settlement, or required cleanup is unavailable. Fixture-only provider behavior, source scans, manifest rendering, process exit and old receipts cannot close a real-system claim. Actual input prerequisites are declared above; no acceptance result depends on an unimplemented larger phase.

## Critical source mutations

Run M06 for this phase’s implemented source and applicable delivered adapters, plus affected earlier critical cases. A passing unmodified baseline is required. The actual mutated implementation must compile and trigger its designated unchanged assertion; compilation errors are Invalid, unrelated failures/timeouts are Inconclusive, and a surviving non-equivalent critical fault blocks closure. Record reviewed equivalence exclusions rather than silent skips.

Dangerous mutants execute offline in an isolated non-secret snapshot. They receive no production roots, real AWS credentials, elevated fixture input, current kubeconfig, unrestricted runtime socket or publication capability. Unmodified outer isolation/cleanup verifies any reviewed disposable local fixture. Real AWS/public-edge evidence uses separately identified unmodified code.

## Resource scope and cleanup

Real generated IAM identities/keys/roles/policies, short operation sessions, Vault generations and worker workloads. Record and observe resource-before-IAM-before-Vault retirement. Preserve the operator-owned bootstrap principal/credential and external account; incomplete cleanup remains resumable.

Keep a bounded primary result and cleanup result separately. Preserve the run/operation ID and necessary credentials/custody on incomplete cleanup. Do not delete the test root to hide residue and do not repair resources by hand to qualify a run.

## Documentation and removal obligations

- [documents/engineering/security_and_credentials.md](../documents/engineering/security_and_credentials.md)
- [documents/engineering/lifecycle.md](../documents/engineering/lifecycle.md)
- [documents/engineering/aws_resources.md](../documents/engineering/aws_resources.md)
- [documents/engineering/resource_governance.md](../documents/engineering/resource_governance.md)
- [documents/engineering/testing.md](../documents/engineering/testing.md)

Update implemented correspondence and generated references as the active slice changes, while preserving accepted target semantics. Close every owned ledger row only after replacement acceptance and absence of its old active route. Original-install-only residue with a different remover remains explicitly scoped; it cannot serve new ordinary work.

## Completion record

- [ ] All implementation tasks and owned acceptance cases passed.
- [ ] Source/binary/image/config identity, independent observations, budgets and evidence availability are recorded without secret values.
- [ ] Required source mutations are killed by intended assertions or carry reviewed equivalence evidence; no invalid/inconclusive substitute is counted.
- [ ] Exact resource/credential/worker cleanup and retained-state obligations are terminal for the declared scope.
- [ ] Owned legacy removals and documentation/generated-reference updates are complete.
- [ ] Canonical gate and cumulative relevant regressions pass; no hand action is used as qualifying evidence.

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
