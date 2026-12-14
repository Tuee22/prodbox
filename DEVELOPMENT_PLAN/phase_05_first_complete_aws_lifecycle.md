# Phase 05: First Complete AWS Resource Lifecycle

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Accepted target implementation contract; documentation adoption does not certify runtime behavior.

> **Purpose**: A cheap real owned cloud family can be created, used, interrupted, recovered and deleted through the same public engine, with observer sensitivity proven independently.

**Phase**: 5
**State**: Active
**Prerequisites**: Phase 4 complete; same real account/region and fixed small resource/spend budget. No EKS, SES or public DNS is required.
**Acceptance**: A05-01, A05-02, A05-03, A05-04, A05-05 in [acceptance_cases.md](acceptance_cases.md).
**Critical mutations**: M07, M08 in [mutation_cases.md](mutation_cases.md).
**Owned removals**: L11 and L22 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Inherited removals**: B081 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Evidence**: Two consecutive real AWS cycles passed with exact cleanup. The required isolated mutations, affected earlier cases, canonical gate and owned removals are complete. [Phase 5 validation record](evidence/phase_05_validation_2026_12_07.md). Reopened on 2026-12-14 for a rerun under the Phase 1 storage lifecycle; local test artifacts are not retained, and the dated entries are the record.

[Resume from the numerical queue](README.md#resume-here). Follow [development_plan_standards.md](development_plan_standards.md); this file owns its tasks and closure, not another queue.

## Public outcome and scope

A cheap real owned cloud family can be created, used, interrupted, recovered and deleted through the same public engine, with observer sensitivity proven independently.

Only capabilities delivered through this phase may be active in its public commands. Later capabilities stay explicitly unavailable; do not add successful stubs or private-only replacements and postpone public use to Phase 10.

## Implementation tasks

- [x] **P05-T01** — Implement the explicit storage-canary adapter: one exact owned S3 bucket with versioned test objects and delete markers, separate from the legacy three-EC2 aws-test stack. Register its names/tags/ownership and recovery obligations before effects; expose the scoped `admin aws stack storage-canary reconcile/delete` handlers as peer clients of the common engine.
- [x] **P05-T02** — Implement service-specific resource inventory with declared scope and positive control, checkpoint-independent recovery, partial create, lost reply and independent post-delete read-back.
- [x] **P05-T03** — Extend ordinary delete and the credential tail to the introduced family; commit the local terminal/recovery record before deleting remote stores and their write authority.
- [x] **P05-T04** — Implement scoped admin AWS policy/quota inspection, configured quota request/status and digest-bound recovery plan/apply for the delivered family. Use the closed native interpreter for C005/C006 and retire the legacy quota prompt and elevated subprocess execution under L22.
- [x] **P05-T05** — Run actual create/use/delete/repeat and interrupted/corrupt-checkpoint/denied-inventory/residue cases. Complete two consecutive audit-clean cycles under one declared build within the campaign protocol.
- [x] **P05-T06** — Kill M07/M08 using recorded provider-boundary fixtures and unchanged assertions, then separately run real unmodified provider scenarios. Retire this family’s old provider and harness cleanup dispatch.
- [ ] **P05-T07** — Revalidate under the lifecycle. Run `test run phase-05` and `test run aws-lifecycle-canary` through admission before creation, with automatic retirement once AWS retirement reads back. Confirm that a failed AWS-reaching root stays held under Phase 4's classification. Rerun the M07 and M08 variants whose bound files changed, and pass the canonical gate.

## Implementation notes

**2026-12-06 — P05-T01 bucket ownership.** Derive the account-regional
bucket name from the selected Authority, account and region so the scoped
provider policy can name it. Bind the root generation in the ownership
tags. Attach those exact tags in `CreateBucket` so the same
signed operation can independently identify a successful create after a
lost reply. Keep absent, mismatched and unobservable provider results
distinct. The Authority must commit the coordinates and cleanup obligation
before dispatch. The canary has no dependency on the shared Authority
backup bucket. [Provider ownership and completion](../documents/engineering/aws_resources.md#provider-effects-and-completion).
[AWS account-regional bucket namespaces](https://docs.aws.amazon.com/AmazonS3/latest/userguide/gpbucketnamespaces.html).
[AWS create-time bucket tagging](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-create-tag.html).

**2026-12-06 16:44Z — Initial native S3 protocol regression.** The
warning-clean executable build passed for the first ownership adapter.
All 13 focused native S3 cases passed in `prodbox-unit`, covering
the canary's signed create request, loss classification, exact ownership
and whole-bucket version inventory, alongside the existing shared-prefix
and long-lived-bucket tests. These fixtures establish the request and
observation contract. Provider Worker admission, durable recovery and
real AWS acceptance remain open.

**2026-12-06 — Public canary and ordinary deletion wiring.** The Provider
Worker now has a closed S3 canary action and a role policy limited to the
one account-regional bucket and its objects. Its retained Authority
reserves the exact create or delete intent in the Provider admission CAS,
returns the original pending submission key during recovery, and records
the verified terminal result. Ordinary delete retires the bucket before
the Authority backup and Provider credential. The credential and backup
admission gates require canary retirement first. The first `test run
phase-05` scenario drives the owned public path and independently reads
the S3, IAM, Vault and local postconditions. The live result is pending.

**2026-12-06 17:13Z — First live A05-01 cycle started.** All 45 focused
S3 and Provider tests passed. The subsequent build and generated CLI
documentation check passed with required deletion confirmation in both
the parser and registry. The immutable operator SHA-256 is
`1d261928bd4046b2a670ecf1cb0c80e180bfca223c1c908fe8142914446b23ba`.
The build transcript SHA-256 is
`4cfee7585040f94d89a433439c9614c698bba0d950fad3072699a5315f2971f2`.
The first selected scope is `run-826cde1db18ab1a21a9bc2a3aa78536b`.
The launcher and initial observations are retained under
`.build/phase5-storage-canary-live-20261206.7xcLPw/cycle-1/` and its parent.
The cycle allows one canary bucket, two sample versions and one delete
marker, with primary and cleanup budgets of 50 and 65 minutes. The
public scenario captures the source manifest before it invokes the
setup and provider handlers.

**2026-12-06 17:25Z — First live A05-01 attempt failed at admission.**
The selected Authority refused `StorageCanaryForeignAuthority` before any
canary effect. The legacy authenticated runtime has a validated deployment
scope in its mounted role configuration and can have an admission aggregate
without the newer RPC key registry. The canary incorrectly required the
registry for the scope check. The dispatch boundary now passes its configured
Authority scope to admission and checks a retained registry against it when
present. The regression drives the actual dispatch handler with the legacy
aggregate and exercises both matching and foreign canary intents before any
Worker call. [The running Authority resolves the mounted scope](../src/Prodbox/ControlPlane/Runtime.hs#L2432).

The public credential reconcile and real readiness probes passed. Independent
S3 inventory twice confirmed exact absence. Ordinary delete, its replay and
control delete returned zero. Independent IAM read-back confirmed retirement,
and a subsequent independent Docker query listed no exact test container or
volumes. The failed run is excluded from qualification. The scenario reported
an observation comparison failure because its claimed canary deletion required
a created resource while its independent assertion allowed never-created
absence. The assertions now keep lifecycle proof distinct from cleanup. Raw
transcript SHA-256 `7622998976591796343858232bf04bdf9e0964676e4cadcce5c869596f09635e`.

**2026-12-06 17:37Z — Scope regression passed and second live attempt started.**
The warning-as-error build, generated CLI documentation check and all 15
focused tests passed. These include the matching and foreign Authority
scope cases, independent native S3 observe and delete controls, native
quota read-back and the recovery command confirmation flags. The focused
transcript SHA-256 is
`dd2b81a796dc8ffd4c6d441ce377a80caf4997f6bb6180a606b2f798928a9469`.
The fresh scope is `run-8f16e7cf2efacd82a61a920b30ef275d`, with immutable
operator SHA-256
`b9964711a3e5e9bee7e4cc035841cd5387c6841219f904ddbf8e55fcd7220f38`.
The run and build are under `.build/phase5-storage-canary-scope-20261206.bN1SdU/`.
The first launcher invocation had no execute bit on its copied script and
stopped before creating a deployment. The retry invoked the same launcher
through Bash, then reached the public test command and captured its source.

**2026-12-06 18:03Z — Second live A05-01 attempt failed at first deletion.**
Credential reconcile and its Provider exercise passed. The real canary
create began at 17:47:48Z and passed after S3 versioning propagation.
The independent observer read both expected object versions, their
contents and one delete marker in the selected `us-west-2` deployment.
The first ordinary delete entered the Provider capability at 18:02:58Z,
and the Worker refused it at 18:02:59Z. The scenario preserved the
nonzero result but did not identify the provider cause. Independent
inventory still showed the versions, marker and credentials. Ordinary
replay and control deletion then refused while the operation was pending.
The scenario exited 1. Transcript SHA-256
`fa0b212fa3b9dc2b765555a2059a829c60983a60c5482e4b682b041a88b41dd6`.

**2026-12-06 18:07Z — Original deletion and failed-run cleanup settled.**
On the same immutable build and scope, the supported canary status
reported Authority epoch 1, client `registered-slot/100/generation/1`,
sequence `3`, operation digest
`65f45aa1d947c01bd2741e4937862c0e5add5cbb5a9530a024655e32c7fe85d7`.
The scoped canary delete resumed that submission at 18:03:32Z, obtained
independent S3 read-back and returned zero at 18:03:35Z. Its transcript
SHA-256 is `c0791826ac1bb66649f09ccfd9c6f7db403e4d966d1531f0fa4f88575eb37977`.
The recorded Worker timeline SHA-256 is
`a2badd2fe1b216efaf7de1d8f6b1bed1a707f449375b6564a0dc03b7e1e046cc`.
The public ordinary delete then retired the remaining AWS resources.
Its replay reported the Authority's recorded retirement, and status
reported exact canary absence and no material at the registered Vault
target. The independent kind node query showed Ready before separate
control deletion. Docker subsequently showed exact container and
volume absence and the local test root remained. Cleanup is retained
under the second pilot's `cycle-1/`, with ordinary transcript SHA-256
`5eb2bb868b00fe0cbb384995058633e1059fa12c6c6070c89433e31fa8d8b689`
and independent local transcript SHA-256
`e399d24af8380f5964bfff722fe2a48539a7fc97e43c9673b7d596054010b56c`.
This cleanup leaves the pilot's failure verdict unchanged.

The public ordinary retry now checks the authenticated retained canary
journal along with the projected pending history. It may resume the
existing delete only if it is the sole pending operation and its
deployment and bootstrap root generation match. Unavailable history,
an unfinished create and unrelated mutations still require their
recovery paths. The Provider fixture drives a successful delete
response followed by a failed independent observation. The scenario
diagnostics now retain the bounded failure category for that observer.
[Ordinary retry](../src/Prodbox/App.hs#L771).
[Retained operation check](../src/Prodbox/Control/AwsCredentialFlow.hs#L722).

**2026-12-06 — Declared quota scope.** The delivered S3 family uses the
commercial account-wide general-purpose bucket quota `L-DC2B2D3D`, managed
from `us-east-1`. The operator request takes a bounded desired number of
buckets, with one bucket as the storage-canary footprint. Read the actual
value inside the attested Admin Action before deciding whether an increase
is needed. The acceptance request uses the one-bucket footprint and
observes provider request history before and after. [Quota scope and management region](https://docs.aws.amazon.com/AmazonS3/latest/userguide/BucketRestrictions.html).
[AWS quota code](https://d1.awsstatic.com/onedam/marketing-channels/website/aws/en_US/events/approved/reinvent-2025/reinvent/2024/slides/stg/STG212_Whats-new-with-Amazon-S3.pdf#page=38).

**2026-12-06 — Validation disk maintenance.** The two completed Phase 4
campaigns `422103071123783` and `422936217660381` had no Docker containers
or scratch volumes. Consolidated 53 identical read-only build-dependency
files under their exact `dependencies` directories, preserving file bytes,
names, ownership and modes. Available bytes changed from `3925708800` to
`5306310656`. The additional consolidation used exact settled Phase 4
campaigns `354405651773912`, `389700025809647` and `422103071123783`.
Available bytes changed from `1860231168` to `4598775808`.
The dependency fingerprints bind names and bytes. The original reports,
case receipts and launch records stayed in their recorded paths. Local
hand-action logs are `.build/phase5-settled-dependency-dedup-20261206.log`
and `.build/phase5-settled-dependency-dedup-extra-20261206.log`.

**2026-12-06 — Inherited removal boundary.** B015, B047 and B049 belong to
Phase 8. Their remaining consumers are the registered-stack checkpoint
node, the old stack creation and ownership-manifest identities, and the
effect-bearing AWS registry. The canary uses its own version-aware S3
adapter and the existing Authority admission gate. The EKS/subzone
replacement owns the consumers and their validation. [Checkpoint decision](../src/Prodbox/Lifecycle/Teardown/Decision.hs#L67).
[Checkpoint retirement](../src/Prodbox/Lifecycle/Teardown/AwsCheckpointInterpreter.hs#L356).
[Retained ownership identity](../src/Prodbox/ControlPlane/OwnershipManifestRepository.hs#L143).
[Phase 8 tasks](phase_08_eks_and_substrate_parity.md#implementation-tasks).

B062–B064 concern literal raw backend state, names and writer access from
original installations. The retained reader exports those legacy bytes
during first touch. Removing it before verified migration would discard
the supported recovery path. Phase 10 owns first-touch cleanup and the
terminal raw-backend removals after the ordinary SES/EKS replacements.
The canary has no Pulumi backend dependency. [Legacy export boundary](../src/Prodbox/Pulumi/EncryptedBackend.hs#L1273).
[Phase 10 tasks](phase_10_migration_and_final_regression.md#implementation-tasks).

**2026-12-06 — Test command ownership.** C108 now names the S3 acceptance
workflow through `test run aws-lifecycle-canary`. The old VPC canary
integration route, live plant dispatch and its harness-only cleanup
selection have been removed. The older stack receipt C106 counts
EKS create and destroy drills on its scoped source and belongs with
the Phase 8 EKS lifecycle. The S3 workflow has an independent Phase 5
report and does not populate the older receipt ledger.
[Registered suite](../src/Prodbox/TestRunner.hs#L413).
[EKS lifecycle receipt](../src/Prodbox/Test/AwsLifecycleReceipt.hs#L35).

C101 retains its credential-free frozen counterexample as
`test run create-interrupted`. The Phase 5 live runner separately
interrupts the actual canary before dispatch and after a confirmed
real create effect.
[Frozen regression](../src/Prodbox/Test/CounterexampleValidation.hs#L169).

**2026-12-06 18:16Z — Qualification preflight.** The warning-as-error
build and 33 targeted tests passed after registering the test-only
canary coordinate in the Provider Worker fixture. The tests include the
independent read-back refusal, the retained recovery-store gate and
the previous registered-stack harness controls. The build and test
transcript SHA-256 values are
`df35dfd78768ef9f85ca1288869ec82147acceb0e89db7057cf489ee8406f53a`
and `9b23f71693614c9d4b470b299adacc815506983371c811366a2abc8d1a69f739`.
The subsequent qualification candidate distinguishes a truncated S3
version page from a complete inventory. Bounded cleanup can remove
exact version IDs from either page. Positive sample and residue
observations require completeness.
[Version inventory and retirement](../src/Prodbox/Aws/Native/S3Versions.hs#L98).

For the isolated campaign, consolidated 202 identical read-only
dependency files across settled Phase 4 campaigns
`422103071123783`, `384355438234147`, `391593394880518`,
`397781821075553` and `407499468513216`. The same Docker daemon
reported no campaign holders. The before and after checks matched
dependency paths, bytes, owners and modes. Available bytes changed
from `7647932416` to `13141196800`. Scratch workspaces, case
receipts and failure records kept their original paths. The hand
action is recorded in
`.build/phase5-settled-dependency-dedup-final-20261206.log`.

**2026-12-06 18:21Z — Isolated mutation campaign started.** The public
`test run mutations:phase-05` captured source manifest
`fd8a4422cb195005ddd263eb9bc07794436bb27200d5b1ff6dd1bfaa8e4a0076`
under campaign `435600501164759`. It selects M07a–M07c and M08a–M08b,
then the affected prior overlapping-root and Authority-fence cases.
The launch transcript is
`.build/phase5-qualification-20261206.MtX2Lt/mutations.log`.
Baseline and mutant execution and independent settlement are pending.

**2026-12-06 18:26Z — Command and evidence preflight.** The preceding
candidate passed 443 focused tests. The public frozen counterexample
returned zero and refused the mutated fixture. The canary alias refused
execution without an explicit config. The documentation generator then
refused because the manifest still carried the old policy, quota and
integration leaf names. The manifest now matches the current leaves
and retains migration notes for the named suites that use C087.
The generator failure is preserved in
`.build/phase5-qualification-20261206.MtX2Lt/docs-generate.log`.

The earlier option rule said to “Preserve read-only policy
description/selection.” P05-T04 requires scoped inspection and a
closed quota action. The recorded Provider installation supplies the
actual policy and the closed S3 request supplies the quota target. The
new commands reject the old unscoped `--tier` argument.
[Scoped policy and quotas](../documents/engineering/aws_resources.md#quotas-spend-and-operational-evidence).

The full report now compares the actual quota command JSON with
separate native observations, records the original canary operation,
and independently checks S3, IAM and Vault after ordinary replay.
The acceptance run declares a USD 1 allowance with one temporary
bucket as its resource footprint. The report carries the declared
allowance and does not derive a billed amount.

**2026-12-06 18:33Z — Retired the legacy creation interpreter.** After
removing its public suite, the old signed VPC canary intent could still
reach the production Provider's AWS CLI plant effect. The Provider now
refuses that intent before credential acquisition and its capability
has no effect implementation. The retained old wire shape and
exact network cleanup remain available for original resources. The
legacy create coverage table no longer claims an active plant route.
The preceding candidate passed 446 focused tests and generated
documentation. Its queued launch was withdrawn before setup so the
live qualification will use the revised Provider build.
[Provider session guard](../src/Prodbox/ControlPlane/ProviderProduction.hs#L460).
[Retained network cleanup coverage](../src/Prodbox/Lifecycle/Teardown/CreateRecordCoverage.hs#L294).

**2026-12-06 18:37Z — Full live acceptance build.** The warning-as-error
build and generated documentation check passed for immutable operator
SHA-256 `eb04875d178d8d2755fdc68fcfe38bc77ad08f412b116d031a911e45e94a69db`.
The build transcript SHA-256 is
`d03cf03cdd8085f611b45aca42eda75d754849af2a2eb98ec1b33014f12068f2`.
The public test and canonical check use
`.build/phase5-live-qualification-20261206.gPFF6i/`. A second fresh
cycle may follow a qualifying first cycle under the same operator
and source. Formatting changed the pinned M07a provider source
without changing its mutation site or assertion. Rerun M07a on the
refreshed binding in addition to the frozen campaign.

**2026-12-06 18:40Z — Canonical gate rejected compiled region literals.**
The first scenario had already captured its source and started
control reconciliation for `run-33c60d82a9d1f94c120db06bc0e8ef30`.
The canonical gate refused a literal region in the S3 quota client
and two fixture coordinates. The commercial S3 quota management
coordinate now uses a named protocol role, and the fixtures use
the existing synthetic region constructor. The pinned scenario
continues through cleanup. Its queued second cycle was withheld
before any setup. The gate failure is retained in
`.build/phase5-live-qualification-20261206.gPFF6i/dev-check.log`.

**2026-12-06 18:50Z — Third live attempt failed at two boundaries.**
The selected IAM policy and native S3 quota account reads passed.
The permit-bound quota request returned 1 without a retained cause
in the scenario transcript. Before dispatch, the canary retained
Authority epoch 1, client `registered-slot/100/generation/1`,
sequence `2` and operation digest
`66c4a3ca65b7bf1c952e199e2ce5a65f459293dbd2fb5bebba0a5ff18f6daaf3`.
The wrong digest refused. The Worker confirmed the real AWS create
effect and reported the deliberate lost reply. The first replay of
the retained operation then refused an unanswered provider read.
Independent inventory still showed the owned bucket without the
expected sample set. Ordinary delete, replay and control removal
each refused while the create was pending. The run and cleanup
remain failed and unsettled, with full transcript SHA-256
`7e3bb713f03a489e945d4828d3e8e64a2eb2b1e96e0aa76f3f650de2f048366c`.
Recovery now uses the exact pending digest via the public command on
the same selected scope. No new AWS test scope may start before
settlement and the failure-class review.

**2026-12-06 18:50Z — Mutation reporter failure.** In campaign
`435600501164759`, M07a compiled and its selected test alone failed
under the mutant. The test used a plain failure message, so the
runner emitted an unrecognized assertion and classified the case as
Inconclusive. Its containers and disk retired, and the workspace
and failure record remain. The log SHA-256 is
`d8fa02408a5955206583937001f2b2e6e191e41758c4c67fb7b3affaf06c312a`.
All five unchanged conditions now use the supported exact assertion
marker. The campaign must run again on the reviewed source. The
first campaign stopped before launching any other case.

**2026-12-06 19:00Z — Failure-class review and offline regressions.**
The selected cluster had no Admin Action runner namespace after
the quota refusal. The new scoped request observed the exact
operation before preparation, and the Authority mapped its
positively observed idle state to a conflict. The read endpoint now
returns idle from the resolved operation repository. A foreign
retained operation or an unavailable repository still refuses.
The regression exercises all three through the Authority's actual
observer. [Exact repository observation](../src/Prodbox/Lifecycle/AdminAction/Authority.hs#L384).

The second and third pilots both showed a refused Worker capability
followed by advancement of the same retained operation when
resumed. The third pilot identified an unanswered provider read.
The first transport attempt's dispatch class was not retained.
The reviewed Provider change retries a read once only when the
sender reports it definitively unsent. It preserves denial and
uncertain observations and records which read failed. The native
regression withholds the first connection and independently
requires the exact owned-bucket evidence on the next read.
[Scoped Provider observation](../src/Prodbox/ControlPlane/StorageCanaryProvider.hs#L148).

On the retained third scope, the original operation reached Worker
execution at `18:51:02.704097484Z`. The read-only timeline through
that point is
`.build/phase5-live-qualification-20261206.gPFF6i/cycle-1/provider-worker-recovery-timeline.log`,
SHA-256 `0f785c211e673885bc03b3ad7a962992b955436fbf72e5d3e3f3fb3b8305f7a6`.
The operation is still running and its primary scenario result
remains failed.

**2026-12-06 19:06Z — Original create recovered and failures reproduced.**
The pinned public recovery returned zero for the original create
and independently confirmed both object versions and the delete
marker. Its transcript SHA-256 is
`271810bc661665895289569d9ac263a7663f4fbdc61f6cd231fc6da4e3945746`.
The same one-bucket quota request on the retained scope returned
`AdminActionClientRefused` with `state-conflict`, confirming the
diagnosed idle-state refusal. The filtered transcript SHA-256 is
`afadf17a2959f9b83ec948ecef78de401858da8b154978f11645cc1c1266b87b`.
The first ordinary delete after recovery stopped on another
unanswered Provider read. The retained deletion was epoch 1,
client `registered-slot/100/generation/1`, sequence `3`, digest
`a55967f661303f4ec93ae05fac7fd56cc1f594704350c1e6e134dd2379720b89`.
The public ordinary retry settled that operation and retired the
remaining AWS resources at 19:09Z. Independent read-back confirmed
the bucket absent, the Provider user and role absent, no generated
IAM keys or inline policies, and the backup prefix and Target
absent. Ordinary replay reported the Authority's recorded
retirement. The independent node query showed Ready before
separate control deletion. Exact Docker container and volume
absence was then observed and the test root remained.
The ordinary retry and independent local transcript SHA-256
values are
`34b0d2eb18377f93e9ac9ff34b3bf8b1ceac6bddff0926d64262b6b45dbadfe6`
and `e399d24af8380f5964bfff722fe2a48539a7fc97e43c9673b7d596054010b56c`.
The pilot's primary result remains failed.

**2026-12-06 19:10Z — Offline class regressions and current source.**
The corrected warning-as-error build and targeted suite passed
all 448 tests, including the exact idle quota state and the
bounded unsent-read case. Refreshed M07a, M07b, M07c and the
cumulative overlapping-root binding after applying the pinned
formatter. Their intended assertion names and sites remain in
the mutation catalog. The full canonical gate is running.
[Phase 5 assertion bindings](mutation_cases.md#phase-5-assertion-bindings).

**2026-12-06 19:12Z — Isolated replay on the corrected source.**
Campaign `438631799181934` captured source manifest
`baf3937130b5067a981eac90388ced72a74f72742d857752927143b8798ff36b`
after the new focused baseline passed. It reruns the five Phase 5
cases and two affected earlier cases through the public isolated
executor, with the exact assertion markers. The launch log is
`.build/phase5-corrected-gate-20261206.3DT9OX/mutations.log`.

The corrected live operator SHA-256 is
`0d2a9e8429af50dcec5744b654fa9620d44d657939bab7839096903beb971e47`.
Its build and focused test transcript SHA-256 values are
`b89b98f1620fa2bfb15fc41192ba709b2d348f379e65016e8901e8afd7b2e7c5`
and `5dd47bdc725d9f86ebfea559dd0fc5f88ae3f8519d3c5b486c4f1e7a30aa100d`.
The new live campaign is queued behind the canonical gate and the
available space observed against the prior kind run.

**2026-12-06 19:20Z — Package formatting.** The canonical gate
passed its source policy, Haskell formatting and HLint checks.
Cabal's formatter then identified the indentation of the new
`Prodbox.Control.ScopeStorageQuota` module entry. Corrected that
one line. The same Haskell source remains in the active isolated
campaign. The gate transcript is retained in
`.build/phase5-corrected-gate-20261206.3DT9OX/dev-check.log`.

**2026-12-06 19:03Z — Retired two settled pilot runtime tags.**
The two earlier pilot scopes had no remaining runtime consumers.
Their retained Docker archives independently matched image IDs
`82ff062120d14769c09b688c651536282372971e895edb522e111836febd65fe`
and `cf65aa091c6d18deb6061f41cfb803f38be489048ed5d24d4c0fd3213552b3df`.
Removed the exact common and scoped registry tags for those images
and confirmed the images were absent from Docker. The original
archives, receipts and test roots remain. Available bytes changed
from `4800778240` to `5373456384` when the last scoped aliases
were removed. The hand action is recorded in
`.build/phase5-settled-pilot-runtime-tags-20261206.log`.

The third pilot's exact image
`29e82dfc42f9affbab078c1e58084332cdfb4c23f8006e7609e8767e52ccdc36`
and both recorded local tags were also retired after its settlement.
No Docker container referenced the image and its checked archive
remains in the third test root. Available bytes changed from
`7653380096` to `7932796928`. The same hand-action log records
the exact tags and independent absence check.

**2026-12-06 19:31Z — Reclaimed space from two settled Phase 4 runs.**
The Phase 4 reply-loss scope `run-6f9c6ac083952cbbb5890c0fa3965243`
and second IAM scope `run-6df25abeef15bab61341698913e848a9` had no
remaining consumers of their local runtime tags. Retained Docker
archives matched image IDs
`18db2b34ef6b1cdb17844113e70da7d3e66d5fb83a4be52ade1ed0adc5c03780`
and `732f090fba7ecdc5c3e7010cd2154cc91502a521f1a2d0f21af6e6974dff4175`.
The hand action retired the exact runtime tags and observed both images
absent in Docker. The archives and roots remain. Available disk bytes
changed from `1362739200` to `1935065088`. The audit log is
`.build/phase5-settled-phase4-runtime-tags-20261206.log`, SHA-256
`74c6964426de5c1e8d43e090c6c29e8e97a464b3b579f8e2f2b698c6ce830ee7`.
[Prior scope settlement](evidence/phase_04_closure_2026_12_06.md).

**2026-12-06 19:36Z — Fourth live run failed and retained its operation.**
The pinned operator `0d2a9e8429af50dcec5744b654fa9620d44d657939bab7839096903beb971e47`
ran `test run phase-05` from 19:22Z in
`run-d3bd14bfb465321aceee5e0c2dcf602f`, root generation
`0b23afcab9c6a9f676a253ae4efa40c9`, in `us-west-2`. The independent
policy, quota check and quota status passed. The one-bucket quota
request exited 1. The canary rejected a wrong digest, the registered
reply-loss injection confirmed the real create effect, and an
independent read found the exact owned bucket. Immediate recovery
stopped on an unanswered Provider observation. No sample was observed.
Both ordinary and control deletion refused the pending create. The
original operation remains epoch `1`, client
`registered-slot/100/generation/1`, sequence `2`, digest
`769ba977fe62437731487deee7e8a1ee84a03c94fdc6a45276398901263c8761`.
The original verdict is failed. No second cycle launched. The
transcript is `.build/phase5-formatted-qualification-20261206.utGq5y/cycle-1/scenario.log`,
SHA-256 `3409db37c064a42126a92cabd5f1bdad80cfcaded787dc9b25cedd13f0e81790`.
The same binary began exact digest recovery at 19:37Z.

**2026-12-06 19:46Z — Admin Action Job and Provider observation regressions.**
The fourth scope retained the prepared quota permit. Its Job never
appeared. A server-side Kubernetes dry run reproduced rejection of the
numeric deadline annotation. Quoting that annotation exposed a second
rejection of the numeric container argument. Quoting both accepted the
dry run. No Job ran. The transcript SHA-256 is
`34fe15c7cfe5d23b0e33a65b3639aad6b38702987d58f6ee68b4d085228ef5f7`.
The renderer now quotes the operation identifier and time strings. The
observer reads the operation identifier from the emitted Pod label and
waits for readiness within the existing bounded observation. Attestation
measures current time and continues to require the exact image, Service
Account, operation, heartbeat and Pod identity. The retained runtime
archive has no image user. The Job sets the same explicit non-root UID,
GID and filesystem group as the established credential provisioner so
the runner can start and use its protected projected token.
[Quota execution contract](../documents/engineering/aws_resources.md#quotas-spend-and-operational-evidence).

The fourth Worker timeline shows a capability refusal 66 ms into the
recovery observation, before the prior 250 ms unsent-read retry could
have completed. The precise transport exception was unobserved.
The native sender preserves async cancellation and redacts HTTP
exception details. The canary permits two bounded retries for its
explicit read operations after an unanswered exchange. Reads that still
fail remain unobservable, and effect requests do not use this retry path.
The plan's snapshot-bound M07a source pin is refreshed. The prior
campaign remains tied to its original bytes. The reviewed assertion
still requires the exact resource's absence.
[Cloud observation doctrine](../documents/engineering/resource_governance.md).

**2026-12-06 19:51Z — Retained stack creator inventory.** The canonical
unit gate identified one stale expectation for the removed VPC canary
creator in the registered-stack manifest inventory. Its IAM creator
and the regression that rejects an undeclared VPC canary creator
remain covered. The current S3 canary has its own retained Authority
admission, exact retirement and independent observation cases in this
phase. The full gate also caught a generic fake success for the S3
delete intent. Its fixture now returns the exact closed absence
evidence required by the production Worker. The separate mutation
assertion still rejects a skipped independent read-back.
[Registered stack creator tests](../test/unit/CreateRecordCoverage.hs).

**2026-12-06 19:55Z — Fourth run settled through the public binary.**
The original exact canary recovery finished at 19:52:56Z and reported
two verified object versions and one delete marker. The first ordinary
delete refused an unanswered bucket-ownership read. The retained
Authority reported a delete at sequence `3`, digest
`cd4a0cbc6bdc7a96d9cb0bb1ba9b43413900a499e8a37bef8589d2fb81901224`.
The ordinary retry resumed that delete. Independent read-back confirmed
bucket, Provider IAM user and role, generated keys and policies, backup
prefix, and Vault Target absence. Ordinary replay confirmed retirement,
and the scoped Kubernetes API showed its node Ready before separate
control deletion. At 19:55:39Z, Docker independently reported the exact
container, volume and network absent. The host root remains. The
original scenario verdict remains failed. Retry and local absence
transcript SHA-256 values are
`03fa8d5b6da66c84ec54eea6ca346b1a6c14eac01813940ea07963a13c0e1276`
and `77377562b419e96901dc1d20cebc54be0e70acf90cd7e419b4b907e80ad1da63`.

The retained cluster accepted the complete new Job manifest from the
production renderer in a server-side dry run before control deletion.
Its transcript SHA-256 is
`9a91c62c07a83497fbd4e4ba8000f6c4aafb215f6740d8697f288c0d2e4bc766`.

The previous canonical gate passed source checks and the warning-as-error
build. Its unit suite reported seven failures among 10,371 tests. The
canary fixture fixes above address two failures. Three generated CLI
outputs were refreshed. The two remaining inventory fixtures now include
the new storage-canary credential consumer and authenticated read route.
All four CLI golden tests passed against freshly rendered output. The previous gate
transcript SHA-256 is
`06744ac77d36efd8c1a81d2eda6c67d68e92da56ff22d32b252b6d2890e5b8af`.
The current gate still needs to run on the corrected source.

After settlement, the exact archived runtime image
`a910af39c8b11237e4bce31b2dbaf7699fa31f863ec5f475d12e923e718e4294`
had no Docker consumers. The hand action removed its two exact tags
and verified the image absent while retaining the matching test archive.
Available bytes changed from `4900528128` to `5187903488`. The audit log
SHA-256 is `a45132fa83e08c8ccf5e91dc24f585dc9c99a4ae9f0bdb5c2b3c9cc9ff79415f`.

**2026-12-06 20:00Z — Prepared the next qualification build.** Two pairs
of identical retained operators now share disk storage at their original
paths. The superseded pre-registry test operator is retained as
`.build/phase5-storage-canary-live-20261206.7xcLPw/prodbox-pre-registry.gz`
with its original SHA-256 verified on decompression. The operations
are recorded in `.build/phase5-verified-binary-dedup-20261206.log`.
New live cycles require the focused suite and documentation checker to
pass on this build, adequate bootstrap disk space, and the recorded
settlement of the fourth scope. The paired cycles use two fresh scopes
and one immutable operator and source input.

**2026-12-06 20:32Z — Fifth live run isolated two remaining refusals.**
Operator `e0afab80eee99e86c4439eb93019e310c0f7b1938b1133825e0fcc69826f798d`
ran all 181 focused tests before `test run phase-05` started at 20:03:49Z.
The fresh scope was `run-5599869669b4b6503106c2b21dd555dc`, generation
`efb575b97b34552b3da8218fd69b33cb`. The quota Job reached Running and
Ready with zero restarts. Its request still returned
`AdminActionCoordinatorAttachFailed`. The exact result stayed failed.
The signed quota read observed an applied limit of 10,000 and no
registered requests. The kubelet's WebSocket EOFs also appeared around
other commands, so they do not identify the cause of the attach failure.

The real canary recovered the original lost-create reply, confirmed
both live sample versions and the delete marker independently, refused
stale confirmation and missing-projection controls, and detected the
extra retained version. Ordinary and control deletion then refused.
The retained Authority reported unresolved sequences `5` and `6`
while its storage-canary mutation journal had no pending operation.
The exact public storage-canary delete subsequently confirmed bucket
absence. IAM, backup and control settlement remains open. The primary
transcript SHA-256 is
`826df47f49128b1e3e23a1217f51903a609ec645e6fff039afec96a82cef82ba`.
The second cycle did not launch. The canonical gate's style objection
was corrected in the offline cancellation assertion after this run.

Two disk actions during qualification preserved the exact recovery
inputs. The settled combined Phase 4 runtime archive verified its
configuration and every layer by digest. Its exact Docker tags were
retired and its archive remains. Two identical read-only mutation
package indexes from settled campaigns were consolidated at their
original paths. The active campaign kept its independent index.
The audit log SHA-256 values are
`8122f6dfe43b098eb7cb5da5becb0c5844f8d3d0dda1314a1384ae6c1811527f`
and `cb624f0f20083173143fd91d521aa54dfe4e116858b2bb8b4f0fe717c955247b`.

**2026-12-06 20:41Z — Retained observation recovery.** The fifth scope's
exact family deletion confirmed the bucket absent. Its public transcript
SHA-256 is `c0791826ac1bb66649f09ccfd9c6f7db403e4d966d1531f0fa4f88575eb37977`.
The authenticated Authority projection still shows the two unresolved
status reads. Its independently captured labels have SHA-256
`c8617b60a4ed76f6b79059205e110b42065572eff9d211c0a7ea17e3b1f50e62`.
The refusal of a closed canary status read now records unavailable
evidence and returns an unavailable response. A same-key replay retains
that result. On startup the same Authority can finish its own exact
interrupted status operations under the current canary scope. The
transition leaves pending mutations and the resource journal intact.
[Admission settlement](../src/Prodbox/Lifecycle/Authority/Admission.hs).

The retained quota scope independently reported its applied quota of
10,000 and an empty request history. After the repaired build passes the
focused suite, a request for two buckets on this same test scope can
exercise the new bounded attach diagnostics within the current quota.
This diagnostic uses a new permit identity and leaves the original
failed result intact. The attach boundary retains only closed transport
categories and safe runner error codes. Kubernetes Pod output and the
credential frame stay out of the diagnostics.
[Attach boundary](../src/Prodbox/Lifecycle/AdminAction/KubernetesJob.hs).

**2026-12-06 20:53Z — Retained reads settled and quota startup reproduced.**
The warning-as-error build `7c3df3b9efd186f713bd931fa85446ccb7ead1bbe0cfe8f2892e1734ecc0f3ab`
passed 145 focused tests. Its Authority deployed in the retained fifth
scope and settled both exact old observation labels. The authenticated
journal returned `admitted-settled`. The quota diagnostic asked for
two buckets against the applied limit of 10,000, then failed at the
Kubernetes attach upgrade. It created no new canary scope.

An isolated local diagnostic reproduced the failure with the exact
runtime image and an inert stdin frame. Both WebSocket and SPDY attach
echoed the inert frame with the same image running `cat`. With the
Admin Action entrypoint, both returned `container worker not found`.
The retained Pod log confirmed that the runner exited on the repository
root prerequisite before reading stdin. The fixture namespaces were
deleted with their exact UID preconditions. Their probes used no AWS
credentials or Vault token. Transcript SHA-256 values are
`bd541b54645bef0a1c30b794138f541e99f9f52d3a9dd904e7d13158a9aebff1`
and `484c7b18bffdfb4ba04506e8904fa05648718d56b5103dd1a6b9ec409dc9a02f`.
The CLI now allows the closed quota runner to start from the packaged
runtime directory. The two original-install actions still require the
repository files they consume.
[Native entrypoint rule](../src/Prodbox/App.hs).

**2026-12-06 21:04Z — Packaged quota runner and retained scope settlement.**
The warning-as-error build `0baffc936967659d15d36c5dc89901e797f5cb3aba96cd14d442d2c09c531d64`
passed 149 focused tests and the separate closed-action parser test.
The public quota runner's dry run succeeded from outside the repository.
On the retained fifth scope the desired quota of three returned
`CURRENT_SATISFIED` after the actual attested Kubernetes Job ran and
the caller verified the receipt against AWS. Then ordinary deletion
succeeded and independently confirmed canary, Provider IAM, generated
keys and policies, backup prefix, and Vault Target absence. Ordinary
replay was a no-op and the independent node read still showed Ready.
Separate control deletion settled at 21:03:45Z. Docker independently
reported the exact container, volume and network absent. The retained
test root remained. The fifth scope's original verdict stays failed.
The quota outcome, ordinary deletion and local absence transcript
SHA-256 values are
`439ed2b10a7ac4055dc12fcfed144a8cae1bd6b9017e06e165f70b467097179a`,
`bd720ed61df708ee731163a10e871dfc4c166b3bec2dd6ada194d82de313d18b`
and `652c8a2d9ac64fbea352ec227dd82e487d6bd159618dd4127e8672dca1f3ff3e`.
The full canonical gate has started on this operator. A pair of fresh
scopes is still required for full qualification.

The settled scope's original and intermediate runtime image archives
were verified against their configuration and layer digests. Their exact
Docker tags were retired after all consumers had settled. The archives
remain in the retained test root. The audit log SHA-256 is
`04a4213a1c95df945796228c3cfcefd40944bfcaa5489a2dc423aee768e8d3ef`.
Earlier settled test operators were also archived with their original
SHA-256 verified on decompression. The current qualification operator
remains at its recorded executable path. The audit log SHA-256 is
`458e4d5feedeb521936e8b5326b2463eb7845f6ff51aa768200de5f60dc1d355`.

**2026-12-06 21:09Z — Qualification preflight.** The paired launch waits
for the canonical source and formatting checks. The scopes will use one
unmodified operator and source input. The old VPC canary execution has
no runtime caller. The current Provider refuses its historical intent
before acquiring a credential and retains the outcome codecs used for
old evidence and cleanup. The interactive `ensureServiceQuota` path is
absent. Scoped S3 quota inspection and the attested request own the
public quota routes. The AWS module's internal quota validation now
uses the native, read-only quota client for its remaining consumers.
[Provider intent fence](../src/Prodbox/ControlPlane/ProviderProduction.hs).

Retained diagnostic executables from settled earlier scopes were
compressed after checking their exact paths and consumers. Restored
bytes match the recorded SHA-256 values. The evidence transcripts,
runtime archives and selected bootstrap inputs remain available. The
audit log SHA-256 values are
`22b48fe66bb54fdca92c201d8305c9310c2bc830f93377b9021f4b1da3e37e54`
and `a0b0a3e022d175fd459f26bec455bc088e8a455fe3494065dcf2dab207bfeaac`.

**2026-12-06 21:38Z — Fresh run stopped during Provider IAM setup.**
The canonical `dev check` exited 0 on the `0baffc936967659d15d36c5dc89901e797f5cb3aba96cd14d442d2c09c531d64`
operator, including all four unit suites. Its log SHA-256 is
`b189c07053fbc2030b717a92514f66b4f162c512c43e7c2e157bd0e9c692b4c9`.
The fresh scope `run-5f943c65cc057fb35a01d3acee78f1e8`, root generation
`419418a6d5acabe39c0949e0c3ed1a8b`, ran from 21:16:57Z through
21:27:56Z. The primary failed and cleanup was unobservable. Source
manifest `c53a537753c8967fd805dbeb97c1bab1cc2408fd3a2bdd4dc894b7c897868dc5`.
The scenario transcript SHA-256 is
`ae446f3d6b7819729203e3dfabba423b4210877bbaa9eb03bb47214b87ac3898`,
under `.build/phase5-packaged-quota-runner-20261206.woiOTn/cycle-1/`.
The local plane, Broker and Authority came up. Provider reconciliation
and privilege exercise exited 1. The canary and quota commands never ran.
The bucket was independently absent. Ordinary deletion, its replay and
control deletion refused the unresolved credential operation.

The authenticated Authority read found install operation
`normal-626194940a92e70273a9682c58dc071c34da8a2ff86982db`, generation 1,
Authorized until 21:57:25.374150Z. A pre-expiry retry refused a new
attestation with `state-transition-rejected`. The Provider Target was
empty. Signed read-only IAM observations found the exact scoped user,
user policy and role, valid role trust and zero keys. The role policy
was absent. The backup writer and its prefix were present. The
read-only role and policy transcript SHA-256 is
`1c416288b1ce42928f12ae411d8710de45edf7db3e27a5573685f6351842b5a6`.
This locates the last independently visible effect before role policy
installation. The original worker's terminal cause was omitted by the
scenario logger. Post-expiry recovery is scheduled on the same Authority
and original binary with the supported revoke command. The retained
node, IAM family and backup writer stay in custody until that recovery.
[Retained credential recovery](../src/Prodbox/Lifecycle/CredentialProvisioner/HarnessCredential.hs#L212).

**2026-12-06 21:46Z — Role read-back boundary.** Signed CloudTrail
lookup in `us-east-1` found the scoped `CreateRole` accepted at
21:27:39Z, after two earlier refusals. A six-second lookup by event name
found the two accepted `GetRole` requests and the accepted `ListRoleTags`
request for the same role. It returned zero `PutRolePolicy` events with
no further page. The admitted API reads establish which calls reached
AWS. Their event history does not supply the values received by the
worker. The resource-filtered lookup SHA-256 is
`4fa6f77294421417a38702222c5835c172e507c491e0d0a8464fd159c408eea4`.
[CloudTrail management event lookup](https://docs.aws.amazon.com/awscloudtrail/latest/APIReference/API_LookupEvents.html).

The regression injects a missing role read immediately after acknowledged
scoped creation and a second missing read after positive ownership. The
prior implementation failed the unchanged assertion with
`ProductionIamScopeOwnershipUnproven ScopedIamRole`. The failing offline
transcript SHA-256 is
`6e851f9781affa164336426a1918043b047eee2500164b92e8df26604aadf62c`.
The repair allows three bounded retries of read-only absence or transport
refusal after acknowledged scoped role creation. Each retry rechecks
exact ownership and trust before the role policy can be installed. The
acceptance runner also retains the Provisioner's closed terminal
categories so a future refusal identifies its boundary without copying
arbitrary output.
[Role read-back](../src/Prodbox/Lifecycle/CredentialProvisioner/ProductionIam.hs#L1043),
[Offline regression](../test/unit/CredentialProvisioner.hs#L415),
[IAM propagation behavior](https://docs.aws.amazon.com/IAM/latest/UserGuide/troubleshoot.html#troubleshoot_general_eventual-consistency).

After the diagnostic read finished, its standalone executable was
compressed and verified by decompression. The executable source and
transcripts remain in the test record. Free space increased from
1,756,241,920 to 1,874,255,872 bytes. The action log SHA-256 is
`04e609a7ce0b6b80f404e2bcdb164597a903ab21ed6a314583d7b256cb53bc4f`.

**2026-12-06 21:54Z — Qualification gate restarted.** The intermediate
build passed 31 focused tests. Its canonical gate caught differences from
the host Fourmolu version and exited 100. The rejected log SHA-256 is
`03347e18c5d88389b2edcbd23c48b5844a8ef3e723af0bace5779e6ba3669fc0`.
The repo's pinned Fourmolu 0.19.0.1 formatted and checked the affected
files, and the canonical gate resumed on the refined ownership read-back
and regression. The fresh pair waits for an exact settlement of the
earlier scope and the new focused baseline.

**2026-12-06 22:02Z — Credential cleanup child settled and exposed the
backup continuation defect.** The original selected operator observed
the same Authorized install after its deadline and invoked `admin aws
credentials revoke` at 21:57:39Z. The Authority then read
`admitted-settled`, and independently signed observations confirmed the
Provider user, role, keys, inline user policies and Vault Target absent.
The revoke exited 1 during the follow-up prepare. Its transcript and the
independent AWS and Target read-back SHA-256 values are
`244bf8b2ac503f4088ad466d1bfa9368879cdf9874c2c782f2c66eeb3ea8bbc6`,
`cf4d60938a5b8dfc55edff4a09a67ad1bf28896f1eee06ffc97928e39fe833e6`
and `6c2c94064b1513599ebfb612fd88de1718e4bf44401a9ce6f8d60c8886ebc270`.

The next ordinary deletion reached the first-reconcile guard and stopped
at `prepared-target/first-reconcile-journal/member-mismatch`. Its log
SHA-256 is
`02d701e70112676c590bf1ee35a71505e1b7cee1b30b8d44e4854f65d043b06e`.
The original backup prefix and writer identity were still present. The
recorded retirement state authorizes an independent recheck of the exact
Provider IAM identity and Target before backup retirement. A second
Provider revoke would be a different operation while the retained
first-reconcile cursor still names its original install. The repaired
ordinary delete uses the retained install identity, verifies that the
Provider Worker has quiesced and checks AWS and the Target before
continuing the admitted backup retirement. This scope is still held for
that recovery. [Scoped credential verification](../src/Prodbox/Control/AwsCredentialFlow.hs#L776),
[First-reconcile and backup retirement fence](../src/Prodbox/ControlPlane/AwsAdminPreparedTargetProduction.hs#L543).

**2026-12-06 22:08Z — Recorded backup retirement replay.** The next authenticated
status read named one pending operation,
`backup-retire-genesis-0643f5938714a66b9c60e7f2faa90da8c801e0e2f77600ab`.
Its transcript SHA-256 is
`9534f3aed8590d67c3154d66ed21c0a961b6b0d9a3b85bc24b51583d8cc70e57`.
Rerunning the prior operator on the pending record produced the exact
same `member-mismatch` failure and transcript SHA-256 as the first
ordinary deletion. The existing public entry point already resumed the
backup retirement. The repair belongs in the Provider verification that
precedes backup cleanup. The retained-scope replay requires the focused
IAM absence and backup retirement assertions before it runs.
[Ordinary deletion assessment](../src/Prodbox/App.hs#L699),
[Retained Provider verification](../src/Prodbox/Control/AwsCredentialFlow.hs#L777).

**2026-12-06 22:12Z — Recovered validation space.** Eight standalone
Phase 4 diagnostic executables from settled runs were compressed after
checking their scope, ownership and consumers. Decompression reproduces
each original SHA-256. The source, transcript and runtime archive
records remain available. Free space increased from 1,651,068,928 to
2,244,022,272 bytes. The hand-action log SHA-256 is
`e9c42c5ce318d34771c4e81c1fae772d69599b69b2a255d45cf4ac1bf5734cb4`.

**2026-12-06 22:21Z — The sixth scope settled through the supported path.**
Operator SHA-256 `b2dc38c7e2b54658a9136b4389cfb0299072f385dc78f5873ef3a47d5d8dca55`
passed 31 focused tests and both IAM absence and backup retirement checks.
On the original scope, ordinary deletion verified the already-retired
Provider and completed the admitted backup retirement. Replay returned
the Authority's confirmed no-op. Independent signed reads found the
Provider user, role and keys absent, the backup IAM user absent, the
scoped version prefix empty and the shared bucket's hardening intact.
The Provider Target was empty and the original node was Ready after AWS
retirement. Separate `control delete --yes` exited 0. The exact original
Docker container, volume and network were then independently absent and
the original test root still existed. The local observer initially stopped
at Docker's lowercase volume absence response. The exact read-only check
was repeated for all three resources at 22:21:34Z.

Ordinary deletion, no-op replay, independent AWS absence, separate
control deletion and exact runtime verification have SHA-256 values
`3bc3eb4975d44641b45a15637686b8c8d0a61d6255615d05e507ae21858f7261`,
`25bdff7a82964e000433231d8e6e3a9e742c771ce207c8629beea0297843b497`,
`546df39f57e16a882565b217cbfa31312caca7e026b0dd0aab275676b092f66d`,
`6912dcf067786783790516eab11181a149f887470e397ec83dd937f552ec6d74`
and `8844f4773ef2cb88e810421aae5b9c757b5b06bab648dd1b516a5f13cc0d5db7`.
The sixth scope's original failed verdict remains in the scenario record.
The replay evidence is under
`.build/phase5-role-ownership-readback-20261206.HTQHc1/retained-scope/`.

Two earlier Phase 4 diagnostic operators were also compressed after
their consumers settled. Both originals can be recovered by exact byte
comparison. Free space increased from 1,003,225,088 to 1,312,776,192
bytes. The audit log SHA-256 is
`75d94b347f9557fc1d896a3aba230e9a7a4dd0c93d3248561216281f24b5a49b`.

**2026-12-06 22:25Z — Fresh pair released on the retained-scope repair.**
After recording the sixth scope's settlement, the obsolete Docker image
and its exact two loopback registry aliases were removed. The retained
runtime archive reproduces the image configuration and every layer.
The original operator and two diagnostic executables were compressed
with exact byte verification. Earlier settled Phase 1 operators and
the finished Phase 5 mutation staging operator were archived the same
way. The three hand-action logs have SHA-256 values
`f8e05b99bbcd672b6074585fe0317c9090f19a4f27f02ef79701c64429fcdcd2`,
`4047035c92eb98ab176bb61bb750feb5f1b6a7c023c51dc68e048507489da598`
and `01362cb3bfb889130adfc871dd75c16e6012a740fa2a4266106c75b9f608374f`.
The last action increased free space from 5,695,631,360 to
5,983,035,392 bytes. The paired launch uses the operator recorded at
22:21Z and will record two distinct fresh scopes against one source
manifest. The canonical gate has passed its source, formatting and lint
checks, and the gated unit suites are running.

**2026-12-06 22:55Z — Fresh scenario completed its real operations and
failed an independent assertion.** The `b2dc38c7e2b5` operator ran from
22:26:09Z through 22:54:54Z in `run-3ec9f7ef1e5becfeae1f8e378b73cf35`,
generation `1847a759eb59fc1d9f4a2cb9b9c98b69`, source manifest
`fefd686b9a248d5354dc281ec146e1629c281dcd83cc42a329341e94600df0d5`.
Credential reconciliation and exercise, policy and both quota routes,
lost-response recovery on operation sequence 2, sample verification and
deliberate residue detection all reached their expected command outcomes.
Ordinary delete, its no-op replay and separate control deletion exited
successfully. The independent read confirmed the bucket and Provider IAM
absent, and the scenario recorded `CleanupConfirmed`. The combined
independent interruption and retained-version assertion was violated.
The individual observations were not serialized in this run. Its primary
verdict stays failed and the pair stopped before the second scope. The
scenario transcript SHA-256 is
`d5187faffc4257d99d4d827e27fc9da1d08177b207ed82b190a20aefacf2b142`.
The scenario evidence SHA-256 is
`c65e5cad161c00656f122a4ddb9f61cae93f093ab0d02f3220572b8faa8fc472`.

The signed diagnostic inventory confirmed an owned bucket with no sample
versions during recovery. Scoped CloudTrail management history confirmed
`CreateBucket`, `PutBucketVersioning` and `DeleteBucket`, and its
tagging history included the pre-create `NoSuchBucket` responses. That
history did not return the version-list requests used by the harness.
The diagnostic inventory and final management history SHA-256 values
are `441ca89324fb5847775d83e0e51da403e057cc69ea022d453d0507afb35b5796`
and `7000642d362814c7df5bbde02d9f4dbdc2120e1b4906559b53f67af505a5e9ac`.

**2026-12-06 23:01Z — Independent observation boundaries and evidence.**
The runner now reports each of the five independent adverse checks.
The partial-create check reads the exact owned tags with the signed
account, region and root generation. The positive active and retirement
checks still require the complete version inventory. The foreign-owner
control checks the HTTP 403 from its actual mismatched version query
after the correctly signed owned inventory answered. The response body
can be empty under that HTTP status. Transport refusals on signed reads
receive a bounded retry and exhaustion remains unobservable. The new
offline cases exercise the empty-body denial, accepted and unanswered
negative controls, and successful full read-back after a lost response.
[Signed independent observations](../src/Prodbox/Test/Phase05Runner.hs#L556),
[S3 expected-owner response](https://docs.aws.amazon.com/AmazonS3/latest/API/API_ListObjectVersions.html#API_ListObjectVersions_RequestSyntax).

The canonical gate exited 0 on `b2dc38c7e2b5` before the observer
changes. All four unit suites passed. The gate transcript SHA-256 is
`6e039341eb3c313345c24bfac562d6214a6c74ce314773ee77c12cfc8879f203`.
Isolated campaign `438631799181934` exited 0 at 22:34Z. All seven
selected mutants were killed by their bound assertions, with confirmed
isolation and cleanup. The campaign transcript SHA-256 is
`b65b6ef8bb9d9abc382a2aa2eaba6440da2cc8e099e299ab1522af3f75a14561`.
An independent Docker read found all 56 recorded launch container IDs
absent. Its transcript SHA-256 is
`ed67a68c7270819f9bddf02a2848041ecd2375814d91939b77a359fd2796d8f5`.
Seven exact work volumes and all case workspaces were also absent. The
identical read-only historical package index was then consolidated after
settlement, preserving its bytes. The check and action transcript
SHA-256 is `6b35fae1ff5b19eb517149fb4eb1ea2335849ca896048afb09ef3dabe9c1973b`.
M07a has started its separate current-source rerun in campaign
`452130621572068`. M07c still requires its current-source run.

Two earlier Phase 4 images and their exact registry aliases were removed
after verifying their archives against every image layer and confirming
the original control resources absent. An intermediate operator and two
settled, reproducible runtime contexts were archived by exact byte
comparison. The action log SHA-256 values are
`91023e7e4436ec13343af94981205def8900217b45e7c83d6ae886f973d4d0af`
and `55ca5d4e557fc009f9b193b6249d7bf540c0e9414db111738fe0c5fa854384ff`.

**2026-12-06 23:06Z — Observer regression and settled image retirement.**
The warning-clean operator has SHA-256
`7c3a6bceae5f6aad81915ad7639967638c9b4604911aaa2e9f9e8b05dec83cdb`.
All 27 focused tests and `prodbox dev docs check` passed. The test
transcript SHA-256 is
`57d5250aec3e7fbbb5314a9a740781a5657795719eb503c79f2a9ebd6dcb42d5`.
The canonical gate started at 23:05Z. The new fixtures verified the
actual wrong-owner request and denied, accepted and unanswered responses,
plus full independent read-back after one unanswered request.

The seventh scope had already published confirmed cleanup. Docker had
no container consumer of image `sha256:c4890e81fab2e1f8b51e7e060ea8ecc15de30916b07fe6db3a69bf4ab0a92b05`.
After verifying the retained runtime archive's configuration and all
layers, the exact loopback aliases on ports `30080`, `47399` and `56929`
were removed and independently observed absent. The staged operator in
`run-3ec9f7ef1e5becfeae1f8e378b73cf35` was then compressed and its
decompressed SHA-256 matched the exact seventh-run binary. Free space
rose from 4,687,372,288 to 5,130,493,952 bytes. The hand-action
transcript SHA-256 is
`1c8225ba0c8ab2e8cbfe8dc7800cc1f1a1961bdec7da7aada65df6bddfab3ead`.

**2026-12-06 23:09Z — Paired qualification preflight.** The two
retained paths to the fourth-run operator shared one inode. Their
original live scope and isolated mutation consumers had settled. Both
paths now preserve the same archive, with decompressed SHA-256 verified
as `0d2a9e8429af50dcec5744b654fa9620d44d657939bab7839096903beb971e47`.
The hand-action transcript records free bytes of 4,912,615,424 and
5,068,259,328 before and after, with SHA-256
`1b8430f564920ca1a2a885eb3f2424278e4887da604031671e07551ce07d7a62`.
The two fresh scopes are gated on the canonical source, formatting and
lint checks, confirmed settlement of the seventh scope and 5.5 GB free
before each launch. The source manifest is held fixed across both cycles.

**2026-12-07 00:23Z — Both real cycles and the canonical gate passed.**
Both selected scopes exited 0, with successful primary work, all
independent observations satisfied and exact cleanup confirmed. The
pair has the same source manifest, operator and bootstrap inputs.
The original nodes, volumes and networks were independently observed
absent and both original test roots remain. The canonical gate passed
11,377 tests. M07a killed its designated assertion and settled its
isolated resources. M07c started on the live pair's manifest in
campaign `457298422793092`.
[Scope, raw evidence, gate and hand-action records](evidence/phase_05_validation_2026_12_07.md).

**2026-12-07 00:27Z — Owned removal checks.** The production Provider
refuses the historical VPC canary plant intent before credential lookup.
The S3 test and admin commands use the same admitted canary executor
as ordinary delete. The scoped quota check and status use the native
read interpreter and the request uses the attested action with
independent read-back. The retired interactive quota routine has no
source match. The bounded audit codec and the live cleanup records
retain exact non-secret identifiers under their authenticated scopes.
L11, L22 and B081 are recorded in the [removal ledger](legacy_tracking_for_deletion.md).
[Provider fence](../src/Prodbox/ControlPlane/ProviderProduction.hs#L409),
[quota routes](../src/Prodbox/App.hs#L859),
[metadata boundary](../documents/engineering/security_and_credentials.md#security-boundary).

**2026-12-07 00:52Z — Phase 5 closure.** M07c compiled and failed
`delete.preserves_recovery_custody` in campaign `457298422793092`.
The independently observed work volume, launch containers and case
workspaces were absent. The current M07a and M07c results, earlier
unchanged mutation results, two clean live cycles and all owned
removals satisfy the phase completion criteria.
[Validation evidence](evidence/phase_05_validation_2026_12_07.md).

**2026-12-14 — Reopened for a rerun under the storage lifecycle.**
[Phase 1](phase_01_cli_contexts_kind_and_evidence.md) reopened on 2026-12-14, and Phases 2 to 4 with it, so this phase's
completion claim now waits on them. Its own work is a rerun.

The 2026-12-07 hand actions had altered its qualifying roots `run-9bafd633…` and
`run-a032d3fc…`. The 2026-12-14 one-off cleanup retired both after their
mirrors confirmed AWS retirement. The summaries above are the record of those
cycles. P04-T08's recoverable unlock also changes
`src/Prodbox/Test/Phase05Runner.hs`.


## Real acceptance and independent observation

Run the built operator against a fresh, explicitly selected test config through `prodbox test run phase-05`. The runner drives the public lifecycle, quota and digest-bound recovery commands, invokes the accepted credential prerequisites, and checks the adverse controls and independent cleanup.

The linked catalog defines the exact real workflow and observer for each case:

- [x] **A05-01** — Both fresh scopes passed the created-and-used inventory, ordinary deletion and repeat no-op with retained control readiness.
- [x] **A05-02** — Both runs recovered the same admitted operation after the real create response was withheld and positively observed ownership.
- [x] **A05-03** — Both controls refused the missing admission projection and the wrong-owner inventory request. The independent reads established the expected real versions remained while the projection was missing.
- [x] **A05-04** — Both runs observed the intentional extra version independently, refused the mismatched inventory and verified its removal.
- [x] **A05-05** — Both runs verified the real scoped policy, quota action and status, and the wrong and stale recovery digest refusals.

[Paired acceptance and exact cleanup evidence](evidence/phase_05_validation_2026_12_07.md#real-acceptance-and-settlement).

A result is incomplete if its independent read-back, scope/source binding, worker settlement, or required cleanup is unavailable. Fixture-only provider behavior, source scans, manifest rendering, process exit and old receipts cannot close a real-system claim. Actual input prerequisites are declared above; no acceptance result depends on an unimplemented larger phase.

## Critical source mutations

Run M07, M08 for this phase’s implemented source and applicable delivered adapters, plus affected earlier critical cases. A passing unmodified baseline is required. The actual mutated implementation must compile and trigger its designated unchanged assertion; compilation errors are Invalid, unrelated failures/timeouts are Inconclusive, and a surviving non-equivalent critical fault blocks closure. Record reviewed equivalence exclusions rather than silent skips.

Dangerous mutants execute offline in an isolated non-secret snapshot. They receive no production roots, real AWS credentials, elevated fixture input, current kubeconfig, unrestricted runtime socket or publication capability. Unmodified outer isolation/cleanup verifies any reviewed disposable local fixture. Real AWS/public-edge evidence uses separately identified unmodified code.

## Resource scope and cleanup

The exact storage-canary S3 bucket, objects/versions/delete markers, scoped credential generations and quota/recovery requests. The legacy three-EC2 test stack is not created or required by this phase. Clean all introduced families and observe terminal absence; an approved quota request is recorded distinctly from deployed-resource absence.

Host storage: AWS-bearing test roots follow Phase 4's holds; a passing run's root retires once its AWS retirement reads back ([storage contract](../documents/engineering/storage.md#host-disk-budget-and-retention)).

Keep a bounded primary result and cleanup result separately. On incomplete cleanup the root stays held with its credentials and custody until prodbox settles it; summarize the failure here, and do not repair resources by hand to qualify a run.

## Documentation and removal obligations

- [documents/engineering/aws_resources.md](../documents/engineering/aws_resources.md)
- [documents/engineering/lifecycle.md](../documents/engineering/lifecycle.md)
- [documents/engineering/security_and_credentials.md](../documents/engineering/security_and_credentials.md)
- [documents/engineering/cli_command_surface.md](../documents/engineering/cli_command_surface.md)
- [documents/engineering/testing.md](../documents/engineering/testing.md)

Update implemented correspondence and generated references as the active slice changes, while preserving accepted target semantics. Close every owned ledger row only after replacement acceptance and absence of its old active route. Original-install-only residue with a different remover remains explicitly scoped; it cannot serve new ordinary work.

## Completion record

- [ ] All implementation tasks and owned acceptance cases passed, including the 2026-12-14 rerun under the Phase 1 lifecycle.
- [ ] Source/binary/image/config identity, independent observations, budgets and the high-level validation summary are recorded without secret values.
- [ ] Required source mutations are killed by intended assertions or carry reviewed equivalence evidence, including the variants whose bound files changed; no invalid/inconclusive substitute is counted.
- [ ] Exact resource/credential/worker cleanup and retained-state obligations are terminal for the declared live scopes.
- [x] Owned legacy removals and documentation/generated-reference updates are complete.
- [ ] Canonical gate and cumulative relevant regressions pass; no hand action is used as qualifying evidence.
- [ ] Host storage holds: both Phase 5 suites admit before creating anything, a passing run leaves no root, and a failed AWS-reaching root stays held until settled.

Real cloud creation/recovery/deletion and ordinary repeat no-op work with independent inventory and credentials retired. A later EKS adapter neither supplies nor blocks this proof.

Only then change **State** to Complete and update the single README queue with evidence links. If a counterexample appears, preserve it, expand the owned acceptance/mutation case and repair this phase; do not manufacture a future-phase prerequisite or a new decimal queue.
