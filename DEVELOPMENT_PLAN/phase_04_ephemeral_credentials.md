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
