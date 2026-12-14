# Testing and Evidence

**Status**: Authoritative source
**Supersedes**: Pre-refactor unit, integration-fixture and test-topology doctrine
**Generated sections**: none
**Applicability**: Adopted testing contract and implemented public evidence tooling

> **Purpose**: Define one isolated test runner, real acceptance evidence and bounded source-mutation gates.

## One runner and claim boundary

`test run NAME` selects a typed scenario from one registry; unit, CLI, integration, mutation, fault and aggregate scenarios share context/evidence/cleanup ownership. The harness drives the actual public production implementation. No second install/provision/cleanup implementation can pass while the operator command remains broken.

The named `unit`, `env`, `cli`, and `evidence` routes select existing local
test suites. The `phase-01` route prepares a fresh test identity and pinned
inputs before it runs the local kind scenario.
The CLI suite contains legacy lifecycle fixtures and refuses to start
when an RKE2 installation marker exists or cannot be observed. The local routes
refuse unsupported coverage and AWS-substrate options and use a limited child
environment; that environment is not an operating-system sandbox. `test list`
reports these built-in local routes and identifies topology-defined suites as a
separate legacy source; it does not yet list the complete target scenario catalog.
The `aws-iam` suite uses the same Phase 4 credential scenario as
`phase-04`. Select a fresh test identity with
`prodbox --config PATH test run aws-iam`. The scenario drives the public
Provisioner and ordinary delete on the selected local control plane with
real AWS IAM and STS.
[Phase 4 validation status](../../DEVELOPMENT_PLAN/phase_04_ephemeral_credentials.md)

Use `prodbox --config PATH test run phase-04-reply-loss` on a fresh test
identity for the Provider install restart case. The runner withholds the
validated reply from the real Job, reads the recorded Authority operation
and Vault Target, and retries the original operation through the public
reconcile.

Use `prodbox --config PATH test run phase-04-recovery` on a fresh test
identity to exercise both interruption points. The real Provisioner
first stops after committing the IAM key and before Vault delivery.
The runner reads the original operation, the scoped IAM inventory and
the empty Vault Target. After the test permit expires, the normal
recovery path resumes the original operation. The runner then
withholds the validated Job reply and verifies the recovered Target
generation, Vault version and ordinary deletion.

Use `prodbox --config PATH test run aws-lifecycle-canary` or
`test run phase-05` against a fresh test identity. These names select the
same S3 scenario. It drives scoped policy and quota commands, interrupts
creation before dispatch and after the AWS effect, exercises digest-bound
recovery and reads exact version, marker, credential and cleanup
postconditions. The read-only `test run create-interrupted` command replays
the frozen registered-stack counterexample.
[Phase 5 validation status](../../DEVELOPMENT_PLAN/phase_05_first_complete_aws_lifecycle.md).

`test status RUN_ID` currently reads retained local mutation-campaign records
for that exact run. It reports incomplete because Docker state, worker
settlement and workspace cleanup are not yet observed by that path; it does
not remove resources or establish a successful test result. A self-consistent
retained launch may differ from the current command; status reports that
difference without claiming to authenticate the historical source.
New mutation campaigns also retain a source-bound creation record before any
snapshot or container request. Status identifies a missing, unsafe or mismatched
record as incomplete; the record does not establish worker or resource absence.

Every acceptance case declares input/context, scope, real prerequisites, allowed resources, commands, expected observations, adverse cases, cleanup, numerical owner and artifact identity. Tests may use completed earlier phases and external prerequisites, never an unimplemented later feature hidden behind a fake. Planned/skipped later cases do not count as passed. [Cases](../../DEVELOPMENT_PLAN/acceptance_cases.md)

Pure unit/property/protocol tests remain useful. Mock at interpreter/subprocess boundaries rather than inside the decision being tested. They do not close a real-provider, physical-worker, public TLS or persistence claim. The final campaign repeats already proven public slices; it is not their first real composition test.

## Fixture and environment isolation

Keep authored `prodbox.test.dhall`, owner-safe `test-secrets.dhall`, and per-run generated `prodbox.dhall` distinct. The harness uses the production builder and explicit run file without rewriting the production sibling. Test elevated input simulates the real prompt→Provisioner path and is not pre-provisioned operational auth.

Each run owns `.test-data/<run-id>`, kind/context/ports, Vault/MinIO namespaces, cloud names/tags and exact cleanup. Production `.data`, credentials, SES/DNS/email capture and existing deployments are outside its authority. Detect overlap/collision before effects; failed cleanup leaves a resumable owned run.

Production-policy cases use an isolated project anchor owned beneath the test run and its own `.data/<id>`, normal production-policy CLI and a driven real protected prompt. They never point at the operator's root or set a production-bypass flag. Test MinIO self-unseal is separately tested and rejected by production policy.

## Registration, cleanup and results

Register every resource, generated config/artifact and credential obligation before creation. Use the same Authority operation and exact desired-absence adapters as production. Cleanup runs on success/failure/cancellation and preserves the primary failure plus each independent cleanup result. Scheduling a cleanup callback is not resource absence.

A run reserves its disk demand before it creates anything. At the end of `test run` a passing run registers and retires its roots, second scopes included, after control removal is read back; an ownership record alone never authorizes cleanup. A failed run's settled root stays within a bounded failed-root window and its outcome is summarized in the owning phase file; a root with unsettled or unknown obligations is held until prodbox settles it. Reclamation frees space automatically and never asks the operator. [Storage](storage.md#host-disk-budget-and-retention)

A real run passes only after all required resource/state/credential read-backs. No manual/ad-hoc resource mutation or cleanup counts toward qualification. An authorized hand action is recorded in one line; it never becomes a product success receipt.

Independent observers verify actual consequences, not the executor's success string. They carry exact context/field/query results and fail when a required query or positive control is unavailable. Include deliberate wrong-account/region/identity/host, missing observation, denied action and retained-resource controls. A service Ready flag or copied receipt cannot replace observation.

## Evidence

Bind scenario/case, source-manifest policy and digest, binary/image identity, non-secret config projection, environment/deployment/operation, selected commands, timestamps/durations, primary and cleanup outcomes and independent observations. Do not hash or log plaintext secrets, environment credentials, fixture contents or private keys. Secret-dependent facts use opaque generation/receipt references.

The durable record of a result is the owning phase file's high-level validation summary; local artifacts are transient and may be deleted once summarized, pass or fail ([Storage](storage.md#host-disk-budget-and-retention)). State a result's actual source/topology/load/fault scope and practical limits. Old source/test receipts remain historical, not current closure. Tests that no longer exist cannot support an active claim. Repeat the required complete clean cycles before soak; two cycles are an entry criterion rather than a guarantee of reliability.

## Targeted mutation testing

Source mutation means deliberately changing the implementation while leaving its selected tests unchanged. It differs from bad inputs, injected outages and AWS/Kubernetes mutations. Use the [critical catalog](../../DEVELOPMENT_PLAN/mutation_cases.md), a small reviewed semantic set plus bounded selection around changed critical code; no repository-wide percentage target.

1. Pass the unmodified baseline under the same tests/toolchain/dependencies.
2. Apply one exact named patch in an isolated non-secret snapshot with separate build output. Refuse stale/missing patch sites. Never overwrite the operator binary, working source, production data or test assertions.
3. Execute the actual mutated implementation and require the named invariant's unchanged assertion to fail. For observer/runner mutants, keep the independent meta-test unchanged.
4. Record `Killed`, `Survived`, `Invalid`, `Inconclusive` or `Equivalent`. Only the intended behavioral assertion failure is a kill. Compile/typecheck errors are Invalid; unrelated failures/outages/timeouts are Inconclusive. Silence or process exit alone is not a kill.
5. A surviving non-equivalent critical fault blocks closure. An equivalence exclusion needs source/contract-bound reviewed reasoning; invalid/inconclusive/skipped runs cannot satisfy a required case. Re-run affected cases when implementation, tests, observer or patch changes.

Record baseline/patch/test/assertion identities, actual failure, budget/duration and cleanup. Critical faults include unknown→absent, missing environment checks, fabricated Clean, skipped deletion/read-back, early credential retirement, absent write-ahead intent and competing migration writers.

Dangerous cloud/ownership mutants run offline against recorded provider contracts and pure/interpreter-boundary tests. Enforce isolation with process/container boundaries: no AWS credentials/test-secrets, current kubeconfig, host roots, unrestricted container socket, publication credentials or route to real provider APIs. Unmodified outer ownership may lend an exact disposable local fixture interface; mutant code cannot certify its own safety or cleanup.

All real AWS/public-edge qualification uses a separately identified unmodified build. Mutation results prove detection of seeded faults, not provider behavior. Phase 0 exercises checker mutations with existing scratch/build tooling; Phase 1 automates the bounded runner and proves killed/surviving/invalid/inconclusive classification. Later phases add only current/prior capabilities. Do not create a second general testing framework.

## Phase closure

A phase closes only after its real public cases, expected mutation failures, cleanup, documentation and owned removals pass. Missing external credentials/provider readiness may block the phase that needs them; incomplete later implementation cannot. The [development standards](../../DEVELOPMENT_PLAN/development_plan_standards.md) own queue and closure mechanics.

## Implemented through Phase 1

`prodbox test run phase-01` drives simultaneous test scopes, interrupted teardown and two lifecycles on one retained root. It publishes independently validated scenario reports under `<project>/.build/scenario-evidence/<run>/` and requires a private `.build`. Public command results provide the claims. The observer reads the retained records, Docker and Kubernetes directly.

Use `prodbox test run phase-01 --runtime-socket PATH` to select a clean Docker runtime for fresh preparation. Supply an absolute Unix socket path. The scenario still allocates fresh test identities and prepares the pinned artifacts through the public workflow.

The bounded mutation workflow is `prodbox test run mutations`. Use `prodbox test run mutations:CASE` to rerun one registered case. The runner captures one source snapshot, prepares private read-only dependency copies, and runs each case with network access disabled and a private 3 GiB output filesystem. Its results are Killed, Survived, Invalid and Inconclusive, based on a baseline and one designated test per mutation. Stage advancement requires an exact container retirement observation. Case qualification requires exact keeper and volume absence, verified workspace retirement and a durable result. `prodbox test cleanup RUN_ID` recovers an unused volume when the terminal case and launch records establish that the keeper never started. [Phase 1 validation evidence](../../DEVELOPMENT_PLAN/phase_01_cli_contexts_kind_and_evidence.md).

Use `prodbox test run mutations:phase-02` to run the three reviewed bootstrap mutations through the same executor. Their retained campaign status and unused-storage recovery use the existing test commands.

Use `prodbox test run mutations:phase-03` to run the reviewed Authority admission and retained-journal variants, or `mutations:CASE` to select one. The same commands observe and recover their retained campaign storage.

Use `prodbox test run mutations:phase-05` for the storage-canary and affected
earlier cases. The isolated cases cover skipped bucket deletion, missing
independent read-back, early backup retirement, and missing or falsely
absent inventory. [Phase 5 assertion bindings](../../DEVELOPMENT_PLAN/mutation_cases.md#phase-5-assertion-bindings).

## Implemented through Phase 2

`prodbox test run phase-02` runs eight cases (initialize, self-unseal, protected unlock including a real pseudo-terminal prompt, concurrent workers with policy allow/deny traffic and the no-registry check, backup/restore, Broker outage, adverse controls, recreation) and `test run phase-02-broker` runs the Broker-mediated cases; each records independent observations without secret values. The mutation catalog covers M01, M02, M03a and M03b with calibration controls and is re-run whenever the pinned `Unlock.hs` changes. Observation lists must stay the same length as their claim lists because the comparison pairs them positionally.
