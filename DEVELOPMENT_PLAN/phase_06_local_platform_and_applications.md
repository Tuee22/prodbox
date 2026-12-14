# Phase 06: Local Platform, Applications, and Image Delivery

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Accepted target implementation contract; documentation adoption does not certify runtime behavior.

> **Purpose**: The canonical service catalog runs on local kind with real protocols, persistent data, uncached image delivery and protected management scope.

**Phase**: 6
**State**: Active
**Prerequisites**: Phase 5 complete for numerical execution. The local composition consumes the Phase 3 control plane, pinned local images and declared host capacity, including free disk for the measured reservation ([storage](../documents/engineering/storage.md#host-disk-budget-and-retention)). Local application proof uses local identities and endpoints.
**Acceptance**: A06-01, A06-02, A06-03, A06-04, A06-05, A06-06, A06-07, A06-08, A06-09 in [acceptance_cases.md](acceptance_cases.md).
**Critical mutations**: M09, M14, M15 in [mutation_cases.md](mutation_cases.md).
**Owned removals**: L12, L25 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Inherited removals**: B017, B018, B022, B024, B027, B044, B061, B067, B068 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Evidence**: Phase 5 closed on 2026-12-07. The existing local catalog, image and platform adapters and diagnostic commands are implementation inputs. Current public application acceptance and isolated mutations remain open. [Phase 5 validation](evidence/phase_05_validation_2026_12_07.md).

[Resume from the numerical queue](README.md#resume-here). Follow [development_plan_standards.md](development_plan_standards.md); this file owns its tasks and closure, not another queue.

## Public outcome and scope

The canonical service catalog runs on local kind with real protocols, persistent data, uncached image delivery and protected management scope.

Only capabilities delivered through this phase may be active in its public commands. Later capabilities stay explicitly unavailable; do not add successful stubs or private-only replacements and postpone public use to Phase 10.

## Ordering note (2026-11-27)

This phase's declared scope needs no AWS input; the storage regression reruns
added on 2026-12-08 moved to their owning phases on 2026-12-14:
its prerequisites name pinned local images and host capacity, and it states that
local application proof does not require a public domain, ACME, SES or EKS.
Its dependence on Phase 5 was the plan's numerical
order, not a deliverable it consumes. Phase 4 is `Blocked` on
operator-owned inputs (`test-secrets.dhall` and a declared AWS test account) and
Phase 5 waits behind it, and the stop condition for this work is progress or
impossibility, so the prerequisite is relaxed to Phase 3 and this phase is
active. This reorders the single queue in [README.md](README.md#resume-here) by
a recorded, reversible decision: Phases 4 and 5 stay ahead of it and resume when
their inputs exist, no later phase may close before them, and the operator can
restore the strict order by reverting the prerequisite line, the state and the
README row together.

**2026-12-07 — Numerical execution resumed.** The current user instruction
requires validation in numerical order. Phase 5 has completed, so the
earlier scheduling exception has ended. The current operator exposes
`admin services list/status/logs`. The catalog and scope-bound reconcile
library cover the registry, Redis, cert-manager, MetalLB, Envoy Gateway,
the PostgreSQL operator, Keycloak and Pulsar. The public local reconcile,
component mutations and scoped gateway generator are open.
[Catalog](../src/Prodbox/Control/PlatformCatalog.hs#L67),
[diagnostic entrypoint](../src/Prodbox/App.hs#L949),
[selected-specification contract](../documents/engineering/configuration.md#sources).

**2026-12-07 01:07Z — Local executor and image-delivery checks.** The
shared executor now validates dependency closure before starting
effects. Image publication validates every declared mirror and source
pin before acquisition. The registry keeps its direct pinned bootstrap
path. The warning-clean first build `4e6497886556a458fbb51e3c1258095317378fb7464a8165313df0b0392da94f`
passed 40 focused tests, including the designated dependency assertion
and native Phase 5 canary regressions. The transcript SHA-256 is
`046e9b2dee2ceda568552efd07509d4863f7c5a183fe92dfa51adcf1f085dd27`.
[Shared executor](../src/Prodbox/Control/PlatformReconcile.hs#L287),
[image plan](../src/Prodbox/Control/PlatformReconcile.hs#L124).

The operator `services list/status/logs` paths share the existing
scoped diagnostic handlers. Image acquisition now supplies a verified
configuration ID for both retained archives and fresh pulls. Registry
bootstrap and workload publication use that ID, including when Docker
restores an archive without its repository digest. The consolidated
build and parser, archive and catalog regressions are running.
[Diagnostic registry](../src/Prodbox/CLI/Spec.hs),
[archive acquisition](../src/Prodbox/Control/PlatformImages.hs#L62).

**2026-12-07 — Application scope boundaries.** The selected file owns
the desired components. Carry its accepted generation through the
Authority's existing configuration CAS and bind the corresponding
local operation before running the shared executor. The existing
selected-file publisher provides an exclusive initial write. Component
deletion still needs a recoverable replacement against the exact
prior selected content. The current bootstrap uses its HTTP mapping for
the registry. The application topology requires an independent
loopback registry reservation and explicit HTTP/HTTPS ingress
observations. Preserve existing bootstrap records when adding that
projection.
[Configuration ownership](../documents/engineering/configuration.md#sources),
[Authority configuration CAS](../src/Prodbox/ControlPlane/ConfigEndpoint.hs#L346),
[control network boundary](../documents/engineering/control_plane.md#persistence-and-networking),
[existing mappings](../src/Prodbox/Config/KindPlan.hs#L480).

**2026-12-07 01:10Z — Local image input and validation capacity.**
The selected Docker daemon saved the pinned registry by image ID.
The saved archive's exact configuration SHA-256 matched the ID,
`sha256:26b2eb03618e749084668eaff68cff8f81dda12d06ac641be7a6398b82a6f25b`.
This checks the archive input for the delivery adapter. The probe
transcript `registry-image-id-save-probe.log` has SHA-256
`6027b9b8150c94384b925d16e27a4ea3aa4b41efa24af107a0c5bda6d1a3551c`.

After independently rechecking the settled Phase 5 campaigns
`452130621572068` and `457298422793092`, consolidated 100 identical
read-only package libraries at their recorded paths. Each replacement
matched the existing path, bytes, owner and mode. The launch and case
receipts remain available. Free space rose from 3,891,621,888 to
4,296,171,520 bytes. The hand-action transcript
`settled-phase5-mutation-dependencies.log` has SHA-256
`c3215c099b753ebe2ea6109335730ae3a768264ebd25f9fbe208ca0d80186978`.
Both transcripts are in `.build/phase6-platform-archive-20261207.aChdZx/`.

**2026-12-07 01:12Z — Operator diagnostics and archive recovery
regressions passed.** Build
`1410057109785fbbb9a3b2381f84c5d39b233354cb6ca153cd20c70c9f3f2a65`
passed all 457 focused tests. The operator and maintenance list
commands returned the same catalog bytes. On the retained Phase 5
test root, the stopped cluster's endpoint was reported as unobservable.
A log request for a component outside the catalog was refused.
The generated CLI reference and documentation check passed.
The transcript SHA-256 values for the focused suite, catalog,
unobservable status and refused request are
`1fa66bf7f2e19855f29be2690b0c304cd3aa56d4e5504990d18e746e18c1d125`,
`b72711ee3d973a09ccdab11bb21b173da76263eb4f656617cf2e41ffd7d8740e`,
`1882a180b0f48ff1b20b97e6e62ac165bb69c164081d0ba55edd34f119461f7c`
and `546a529f4b1258039986e9aadde215d3d5f6714f6d1bc442d191add8697f0515`.

The next publication check reads the manifest from the scope's registry,
verifies the header against the response bytes and requires the acquired
configuration ID. This supports local-platform image selection when the
upstream pin identifies a multi-platform index.
[Distribution manifest API](https://specs.opencontainers.org/distribution-spec/),
[image manifest configuration descriptor](https://specs.opencontainers.org/image-spec/manifest/),
[kind registry resolution](https://kind.sigs.k8s.io/docs/user/local-registry/).

**2026-12-07 01:20Z — Independent image manifest verification.** Build
`a4ddbb90fbd8b45c13f8985a95635c3bdc180dddf8298e868e92fbdba2dca3b5`
passed the 52 focused tests and the documentation check. The focused
transcript SHA-256 is
`dffe3c76c26c0dd0f1f4cccf5aea9c619f2e4c734a5296b2f06ea0047de94b06`.
The failing controls cover a foreign registry coordinate, a body digest
that disagrees with the response header, and a configuration ID that
disagrees with the acquired image. The observer used here is part of the
publication handler. The live uncached-pull acceptance remains open.
[Registry verification](../src/Prodbox/Control/PlatformRegistry.hs),
[focused assertions](../test/unit/Main.hs).

**2026-12-07 — Dedicated registry reservation.** Version 4 reserves the
registry on its own loopback host publication, with node port 30080.
The normal selected setup takes an explicit `--registry-host-port` and
keeps the existing prompted input sequence. The same coordinate is used
by the kind projection, native Docker request, host port admission and
Docker publication read-back. Earlier versioned records retain their
existing layout. This follows the control network contract's independent
HTTP/HTTPS ingress and local registry observations. Validation of the
versioned projection and an actual selected kind scope is in progress.
[Control networking contract](../documents/engineering/control_plane.md#persistence-and-networking),
[bootstrap projection](../src/Prodbox/Config/BootstrapProjection.hs),
[kind plan](../src/Prodbox/Config/KindPlan.hs),
[port observation](../src/Prodbox/Control/RuntimeImagePublication.hs).

**2026-12-07 01:33Z — Validation disk maintenance.** The two settled
focused-test operators `4e6497886556a458fbb51e3c1258095317378fb7464a8165313df0b0392da94f`
and `a4ddbb90fbd8b45c13f8985a95635c3bdc180dddf8298e868e92fbdba2dca3b5`
were compressed at their evidence locations. The decompressed bytes matched
both recorded hashes before the executable copies were removed. Available
disk rose from 3,851,616,256 to 4,162,129,920 bytes. The hand-action record
`.build/phase6-registry-mapping-20261207.czsK7I/retained-transcript-operators.log`
has SHA-256 `c77828bb61d744cfdc60b19c2e7d320f61c85d624ebfc1f7d47982ff56b6f314`.

**2026-12-07 01:34Z — Versioned port preflight.** Build
`50e55acc1d0f4bcb35fe75293688ada2f5858c83659e96f340a682bd8a8a93d0`
passed all 551 focused tests. The set covers legacy bootstrap projection,
version 4 round-trip, duplicate and foreign publication coordinates, and
operator argument parsing. Transcript SHA-256
`3f03c9e844bfbe1643c724b12b92d0a6ada6da268a6bd549eb5e4ceb3843487d`.
The public setup, validation, plan and artifact import succeeded for a fresh
version 4 test root. The selected kind reconcile and exact cleanup are in
progress under `.build/phase6-registry-mapping-20261207.czsK7I/selected-mapping/`.

**2026-12-07 — Node registry route.** The scope-bound registry adapter
uses the exact Docker node and network. Its CRI host configuration resolves
the node-local image namespace through the observed private node address,
with pull and resolve capabilities. The selected kubeconfig is sealed and
checked against the node's CA for this path. A different existing mirror
document is preserved and causes refusal. Host publication continues through
the separately reserved loopback port. The live path still needs the registry
restart and uncached Pod-pull observations.
[Containerd host configuration](https://github.com/containerd/containerd/blob/main/docs/hosts.md),
[mirror implementation](../src/Prodbox/Control/PlatformRegistryMirror.hs),
[kind context binding](../src/Prodbox/Control/PlatformReconcile.hs).

**2026-12-07 01:39Z — First real port check and observer counterexample.**
Selected test scope `run-e6965e40de1467dc6dad3eff2812d284` completed
`control reconcile` as operation `f00a0a394270a4bad62f4666c16662ee`.
Docker independently returned distinct bindings for Kubernetes API, registry,
HTTP and HTTPS. Kubernetes answered its readiness probe. The combined check
exited 4 because the `crictl info` response yielded no configured registry
path. The running-image probe cannot rely on that response for registry
configuration. The correction reads the pinned containerd configuration
directly and leaves live pull proof to the registry and Pod observers.

Supported `control delete --yes` exited 0. The first independent cleanup
script classified Docker's leading blank line as an unexpected response.
The exact re-observation confirmed exit 1 and the exact node, volume and
network absence responses after ignoring blank lines. The Docker daemon
and retained root matched their earlier identities. The original combined
check remains failed. Raw records are in
`.build/phase6-registry-mapping-20261207.czsK7I/selected-mapping/`. The Docker
port and verified absence transcripts have SHA-256
`dda4be6944150d7942466d39654c889c9c74522471c5e4779491f94259eda356`
and `f435c0cd2f72fd1d36e9769688fdc57fa314ce89b07373833c90dcfd186431fd`.

**2026-12-07 01:45Z — Pinned node configuration counterexample.** The
second fresh scope `run-54c022fae0a6d46247315652ba554c0b` completed
`control reconcile` as operation `b0b2014def51f2aea7d4b1d400d1c175`.
The independent Docker ports and API were observable. The containerd image
registry table declared the empty `config_path` value. The combined check
exited 1. The public cleanup and exact independent verification both passed.
The configured-path and absence transcript hashes are
`2f7cb02fe79b829147f0a349b541a8907b278a80615406cfee22d525ad9c91fb`
and `00ae82beb95e80521112bf246f7a32c7afba2da1a14eae6e7ddb8c732507f8aa`.
The records are under `.build/phase6-registry-mapping-20261207.czsK7I/selected-mapping-with-dump/`.

The exact observed scalar now reproduces in an offline test of the patch.
Only an empty path is replaced. A foreign path refuses and an already selected
path is retained on replay. Unrelated containerd fields survive the update.
Transcript SHA-256
`0a30d1241fb61eb54cbf6f4271db7b2457bc93343046e7189455123f129c17ba` under
`.build/phase6-registry-config-and-selection-20261207.fzWBA4/`.
The version 4 path belongs to the trusted kind bootstrap before kubeadm
starts. The original scopes keep their earlier bootstrap steps. Two existing
CLI integration tests also passed for selected authoring and artifact
ingress. Their harness rebuilt and refreshed the canonical workspace binary
during the run. The pinned binary identity applies to the separate focused
suite and public port checks. CLI integration transcript SHA-256
`7ba6b049ce42d260e4438184cbda1816ec126bf623ec9ea4bb98c39ac27fd839`.

**2026-12-07 01:52Z — Previous mirror build retained.** The superseded
mirror build `51b0e03db49966f7bfbfd4746aee4049c671d5141157105d2e5aab453f75a6b0`
passed its 552 focused tests before the real node exposed the observer
assumption. Its test transcript and exact binary bytes remain available.
With no active consumer, compressed the executable at its evidence location
and verified the decompressed hash before retiring the executable copy.
Free space observed during the overlapping compile was 3,150,000,128 bytes
before and 3,086,684,160 afterwards. Hand-action transcript SHA-256
`17d5a9c7ee094788fe0e9a613ecd86fad85954d7e471cbe58ddef7b4b695d855`
under `.build/phase6-kind-registry-bootstrap-20261207.MtqsNG/`.

**2026-12-07 01:56Z — Patched bootstrap preflight and selected platform
validation.** Build
`0b45b69e128729ec6c03ae148cc7258c760fbd2f944932f2c9064c9a41943662`
passed 554 focused tests and the generated documentation check. Its focused
transcript SHA-256 is
`ea154197c9379ef77e0d613c94b2b0240ca798f405cf9d485d0891e57e8b7483`.
The public `config validate` accepted registry and Redis in one selected
document and rejected Redis when its registry dependency was absent. Those
transcript hashes are
`34284cb72247dcc2a5354b6aff431e0fa5eb9509590d68ef0aed707bde72408a`
and `c01476b78f88251ef48a466312e9cdac1e0e5aef3f9ae692f7e7c962afed324e`.
The confirmed earlier test source remained unchanged. The real patched
bootstrap check is running through the public control path under
`.build/phase6-kind-registry-bootstrap-20261207.MtqsNG/selected-registry-bootstrap/`.

**2026-12-07 02:00Z — Dedicated registry bootstrap verified.** The same
build completed `control reconcile` on fresh scope
`run-6dfee9fc7d3d33e2c7cc75b74bb1b2e9`, operation
`c2ffb8e809588b1b354bc830c196448e`. The exact node reported an active
containerd service and `/etc/containerd/certs.d` in its image registry
settings. Docker returned the four declared bindings, Kubernetes answered
its readiness check, and the registry-configuration receipt matched the
recorded operation and node. The primary, supported cleanup and exact
independent absence checks each exited 0. The same retained root remained
available. Port, registry path, journal identity and exact absence transcript
hashes are
`4fda3e40b5c3e217acebf70d1889360ee8f05d0ff40b1056f8868a23be31f5e1`,
`cb00bea5c0aa140e7586b76f628c08ee69f5e4905bee0bde40c49ce6c65aa2f7`,
`d9a0f65a228f694097ea27b87ae84569460ed0e4c25f1b705d5d16d221c4b030`
and `a505e28a087c10ef604742d7c74c2a22998d9b6d6cfdd837ec27a5a94aba6216`.
The node bootstrap is ready for the application's cold-pull proof, which
also requires the registry and workload reconciliation entrypoint.
[Bootstrap operation](../src/Prodbox/Control/KindNodeBootstrap.hs),
[node record archival](../src/Prodbox/Control/Recreate.hs).

**2026-12-07 02:04Z — Selected configuration through Authority CAS.**
Build `bb4986c6a99214e6cbc0f2e503cdb19066325d62c65f83ad7108543530ac1511`
passed 548 focused tests and 16 selected Authority endpoint regressions.
Schema 2 compiles the selected bootstrap and dependency-closed platform
components through the existing encrypted configuration CAS. A proposal
for another Authority scope refuses. The existing schema 1 projection and
content-addressed promotion remain covered by their endpoint tests. The
focused and endpoint transcripts have SHA-256
`85a5595446723e6174ab5975547392ff3d8a692e7949866aa7599762ca58f6a7`
and `11bd3c46dd0b3b30e739ce95f1f1368be1aab9555804b9405a26c25ce95db773` under
`.build/phase6-authority-selected-platform-20261207.b9VqdJ/`.
The public local reconcile and its retained operation path are still open.
[Selected platform specification](../src/Prodbox/Config/LocalPlatformSpec.hs),
[Authority configuration compiler](../src/Prodbox/ControlPlane/ConfigPayload.hs).

**2026-12-07 02:14Z — Earlier operator artifacts retained.** After checking
the two exact files had no consumers, compressed the settled Phase 6 focused
build `1410057109785fbbb9a3b2381f84c5d39b233354cb6ca153cd20c70c9f3f2a65`
and the Phase 5 qualifying build
`7c3a6bceae5f6aad81915ad7639967638c9b4604911aaa2e9f9e8b05dec83cdb`.
The decompressed hashes matched both originals. Free space increased from
2,190,987,264 to 2,502,393,856 bytes. The exact artifact paths and observations
are in `.build/phase6-retained-local-operation-20261207.Jc9bY3/settled-operator-archives.log`,
SHA-256 `2c04b1e32014e984edf35de47634c643c29faa39dce5bffde58f07d5f48d6a12`.

**2026-12-07 02:22Z — Retained local reservation and settlement.** Build
`7b3ca44f3add11d96be3f435206947141eb86920ba1a0351bde25650f8b99d88`
passed 560 focused tests. The pending request binds the exact Authority,
kind root generation and node, authored source digest and approved config
generation. An exact retry resumes the original operation. A competing
request or mismatched observation refuses. The config generation stays fixed
until settlement. The focused transcript, in
`.build/phase6-retained-local-operation-20261207.Jc9bY3/`, has SHA-256
`53ce14d2e3ade177634f2093796ba1d68990c865eaf20d1ad30555f404369eb9`.
[Authority transitions](../src/Prodbox/Lifecycle/Authority/Admission.hs#L2192),
[configuration freeze](../src/Prodbox/ControlPlane/ConfigEndpoint.hs).

**2026-12-07 02:34Z — Local admission and custody boundary.** The adopted
dependency order makes optional AWS backup unnecessary for local applications.
The first authenticated wiring still used the cloud-gated configuration
replica and the provider submission ledger. The cloud retirement check
requires every entry in that ledger to identify an actual provider operation.
Schema 2 now uses Vault-encrypted MinIO content and exact ciphertext read-back
from the retained journal custody. Application admission keeps its operation
and monotone cursor in the same Authority aggregate and leaves provider
admission and retirement evidence on their existing path. The custody copy
covers loss of the MinIO object and node replacement on the surviving host.
The operator connection and Kubernetes application effects use the same
snapshot of the scope-bound kubeconfig.
[Control dependency order](../documents/engineering/control_plane.md#dependency-order),
[local storage contract](../documents/engineering/storage.md#journal-checkpoints-and-backups),
[provider retirement validation](../src/Prodbox/Lifecycle/Authority/Admission.hs#L1354),
[local replica](../src/Prodbox/ControlPlane/ConfigProductionStore.hs).

The first public CLI build failed on the handler's repository lookup type.
The error is retained in
`.build/phase6-public-scoped-reconcile-20261207.iCdX6j/build.log`,
SHA-256 `7356fa36437719ac9078eff9e99e2d8896b354b28ea4bdc28d7396cdbba97c15`.
The corrected handler and local admission/custody changes are building
together. This slice has yet to pass the public runtime check.

The same stage holds the verified archive record for the settled registry
mapping and Authority configuration builds. Each compressed executable
decompresses to its original SHA-256. Available bytes increased from
2,337,390,592 to 2,659,356,672. The hand-action transcript
`settled-operator-archives.log` has SHA-256
`c377e1ff43ac76c6fafdc2f30e636e15f8c447ae67b198a672897bf47ab90592`.

**2026-12-07 02:36Z — Settled test runtime storage reclaimed.** Rechecked
the original nodes, volumes and networks from the two qualified Phase 5
runs on their Docker daemon. Both raw runtime archives contain the
original image configuration and executable bytes. Retired the three
exact local Docker tags for
`sha256:d34d93f1b92692d9c5c7bd399c85f7cea59837b1e83f9ee21deeb2f54ff66168`
and independently confirmed the image was absent. The two duplicate build
context executables were compressed and their decompressed bytes matched
the qualifying build. The raw archives, receipts and test roots remain.
Available bytes changed from 2,655,297,536 to 3,264,471,040. The hand-action
record `.build/phase6-local-authority-custody-20261207.OITxQj/settled-phase5-runtime-storage.log`
has SHA-256 `cd67c03ec850cd89d3eacd5751c64feef576ea6253284d2d6ff420461105f1af`.
[Qualified identities and cleanup](evidence/phase_05_validation_2026_12_07.md).

**2026-12-07 02:39Z — Earlier Phase 6 executable copies archived.**
The settled bootstrap and local-reservation pins were compressed and
checked by their decompressed SHA-256. The canonical operator still held
the same bootstrap bytes when its duplicate pin was archived. Available
bytes changed from 3,262,685,184 to 3,584,753,664.
`.build/phase6-local-authority-custody-20261207.OITxQj/settled-phase6-pinned-operators.log`
has SHA-256 `3d58841a79bc899b1e5058f881764669473600230bf2dbcc1e058531fb67be9c`.

**2026-12-07 02:47Z — Public local reconcile build and focused checks.**
Build `e82d3b1625f880f2654b469141991585e843fb05aba338317b880d0229f67530`
passed 565 focused tests under `-Werror`. An exact retry recovered
the operation after a lost Authority CAS reply. The authenticated client
could settle it without opening provider admission, and the local
ciphertext observation refused changed bytes. The old operation-submit
envelope retained its wire tag. The public command refused a missing
selection and the unavailable AWS target. Generated help and manpages
passed the documentation drift check. The focused transcript
SHA-256 is `39e6c4c99fcd1374ab18fbac21e19d230bbe170742d9f4fd96cabdc56c42f7f0`.
The first unit build caught missing test assertions by rejecting their
unused imports. Its transcript remains in `first-build.log`,
SHA-256 `affd864949e00c889aa9915b9d4593302cef684b3cdc00ee5f2ba0bfeb01f339`.
The public live registry and Redis probe is running from this pin.
[Public reference](../documents/cli/commands.md),
[main application handler](../src/Prodbox/Control/ScopePlatformReconcile.hs),
[endpoint tests](../test/unit/ControlPlaneConfigEndpoint.hs).

The component-removal publication prototype passed a descriptor-relative
exchange probe. It refused changed predecessor and staged content, and
recovered on either side of the exchange. Its executable probe transcript
`selected-dhall-replacement-probe.log` in the same stage has SHA-256
`012cd6702bc7c7692cfcb4cb0afaed25c759bd7f58edf9a47eaae6d8505bd10b`.
Integration under an admitted component delete remains open.
[Publication and recovery contract](../documents/engineering/configuration.md#publication-and-component-changes).

The live registry and Redis run does not use the cached Percona
PostgreSQL image. To keep capacity for the management bootstrap, the
inactive cache entry is eligible for verified compression while retaining
the exact original bytes and image configuration ID.
[Docker image archive input](https://docs.docker.com/reference/cli/docker/image/load/).

**2026-12-07 02:55Z — First application probe interrupted by disk
exhaustion.** Scope `run-d490c5bb5124baef0cef11020266b529` reached the
independent API, exact port and containerd checks. The filesystem ran out
of space during management setup. The application command had not started.
The automatic close left an empty `kind-teardown-admission.json` and the
same recorded node, network and volume. After recovering space, the
supported deletion refused that unconfirmed record before removing any
resource. Its transcript SHA-256 is
`3ab339abaf5d8ba9d2657bf1f5ffdb7440ba1aff84ddf8bcc96fabe2592b3677`.
The incomplete logs and original scope are retained under
`.build/phase6-local-authority-custody-20261207.OITxQj/selected-local-registry/`.

The verified compressed Percona cache was published after the disk filled.
Its decompressed archive matched the original checksum and its recorded
image ID was unchanged. The recovery log records both checksums and the
recovered space. A draft source write interrupted at the same boundary
was restored from its retained copy and the restored bytes were checked.
`verified-percona-cache-compression-recovery.log` has SHA-256
`6b302aec7996291129bf8ffe577d3f3135e9ffb399ebe0ccc4cc2a50bd581c52`.
The mutation campaign `397781821075553` shares its disposable Hackage
index inode with eleven other settled Phase 4 and 5 campaigns. Archive
the shared bytes only after matching all twelve links to their creation,
launch and independent cleanup observations. Preserve each campaign's
ability to recover the exact index bytes.
[Phase 4 campaign observations](phase_04_ephemeral_credentials.md#real-acceptance-and-independent-observation),
[early teardown contract](../documents/engineering/control_plane.md#recovery-and-local-removal).

Four archived service-image copies in the two qualified Phase 5 scopes
were compressed after rechecking exact node, network and volume absence.
All four decompress to their original content. The transcript
`settled-qualified-phase5-image-archives.log` has SHA-256
`22fdc4d94c21c0e8b2148e43e06527480a8895ccd1cefead8e1f4cfd88fcc1fd`.
The twelve settled mutation campaigns' shared index was then archived
with its original SHA-256 `949b525eb691b8b31decb4f8eafdd26a284deb39874c666df124eda56abd640b`.
The index archive restored 851,206,144 bytes according to
`settled-shared-mutation-index.log`, SHA-256
`765fe5e434dc0646f56f58cec2802d3e1a2119b88ab45c8629cccfc420523460`.
The inactive Pulsar, Keycloak, pgBackRest, Envoy Gateway and Percona
operator cache entries were compressed after checking their existing
checksums, archived configuration IDs and current consumers. Independent
read-back matched their uncompressed contents. The hand-action logs
`compressed-inactive-platform-archives.log` and
`compressed-inactive-platform-archives-completion.log` have SHA-256
`69ef868f8c18066bae5a67e0030476fc47ae2c47ada0a2e20c3701bee3f2dc72`
and `8d7419cbb0003e6c9f853dd181e41cc0e6c366ed25288449d07c984a0dc7d95c`.

**2026-12-07 03:08Z — Original interrupted cleanup settled.** Build
`f8ae2f698064b3e5473348e28a13fa33cc5dd88587efa3cf0d7eb25b4e153455`
passed 567 focused tests. The early teardown regression refuses damaged
nonempty bytes and an unresolved local journal. For the original empty
publication, the public deletion reacquired fresh admission and published
the decision for the same kind operation. It returned zero. Independent
Docker reads confirmed absence of the exact node, volume and network.
The root remained bound and the empty original inode stayed at
`kind-teardown-admission.json.interrupted`. A new empty staging file
can be retried before publication. The focus, public cleanup and
independent transcripts have SHA-256
`515ed687e8f6314f885e155e2a1f5e4b371d6e2a6cae9cfbbbd05550c45019db`,
`6912dcf067786783790516eab11181a149f887470e397ec83dd937f552ec6d74`
and `5a5562a885a2eb5f948a6f0f04ad4b28bcd1eccfc3eb9344e4439d4ccaa7cfbc`
under `.build/phase6-interrupted-teardown-recovery-20261207.qJd0KZ/`.
The fresh application probe started after that settlement with 192 MiB
held for cleanup evidence and 4,235,780,096 bytes available before
management setup.
[Recoverable publication](../src/Prodbox/Control/KindIntent.hs),
[fresh admission check](../src/Prodbox/Control/AuthorityJournalClient.hs).

**2026-12-07 03:17Z — First uncached Redis pull through the selected registry.**
The same pinned build ran the public control bootstrap, management and Authority
setup, then `reconcile --target local` against the selected registry and Redis
on `run-a8bb928b00f1938e40d7fdddb319ca17`. Kind operation
`32c419806929f950ad4a2b7178dd755d` exposed the four reserved Docker
ports and a ready Kubernetes API. The Authority settled application operation
`local-platform:operator/cli:1`. The Redis mirror reference was absent from
the node's initial CRI inventory. The independent observer matched the node's
mirror to the exact Docker network address, checked the registry manifest
digest against the response bytes, matched its config digest to the pulled
CRI image ID, and obtained `PONG` from the ready Redis workload. The retained
local configuration ciphertext matched its content-addressed filename.
Ordinary `delete --yes` observed no admitted cloud capability and the same
Redis Pod UID remained ready. Supported `control delete --yes` then removed
node `aa984d7cce6621228fa9d3d01aedb86d023e72c0c2ada9d12694724737d961ad`,
network `26e65ab371721cff9316a740162b7f1e7d310a3d68c47f56dfe86fa497231736`,
and volume
`prodbox-t-run-a8bb928b00f1938e40d7fdddb319ca17-var-cd85b1b254e8fc9015b7430d01b5bb6c-32c419806929f950ad4a2b7178dd755d`.
The primary, cleanup and independent absence results were zero, and the
original root inode remained. The reconcile, image binding, custody reference,
ordinary delete and exact absence transcripts in
`.build/phase6-interrupted-teardown-recovery-20261207.qJd0KZ/selected-local-registry/`
have SHA-256
`094c713e4b83c6645e36239408ca0da7bbaa57ef10e99fdea38bc6ce2960eff0`,
`a17fcf0a2f50e2d495e4f90ce263410edc183add6c62699a2facbccf60410f74`,
`6efe59627b25cea2a82db0c7a1cbeba87342268c833b082615e8ce7f1039ffba`,
`b9d69531b7f392a4c0e00b61feb27772bf7e8b1ab3993242913794aaa902ab5f` and
`e108bbd014da04c4badb755c3ab427ae68e84cc4af566c205c70d13174c478b6`.
A06-02 still requires uncached pulls after registry restart and node
recreation.

**2026-12-07 03:21Z — Capacity for the next isolated probe.** Both old kind
scopes had settled through the supported deletion and the same Docker daemon
reported no remaining containers. The two bound Vault export files and the
successful scope's old runtime export were archived beside their original
paths. Each archived copy was independently decompressed and checked against
the original SHA-256 before and after retirement of its uncompressed copy.
The Vault bytes also matched the digest reported by the actual management
import. The retained runtime pin, control receipts and application stores
remain in their recorded scopes. The authorized hand action increased free
space from 4,268,847,104 to 5,130,756,096 bytes.
`.build/phase6-scoped-redis-removal-20261207.nmdENW/archive-settled-service-inputs.log`
has SHA-256
`b44abdfbe4eb9e8f03fd0e4018878b80e2120a6514e45bee66f798af00d847e7`.

**2026-12-07 03:25Z — Desired-state removal candidate.** Build
`8b57dd8a96f1534bca10c530d2789b7b183139a0a9852800891edb2a4c0b8c8c`
compiled the public Redis removal handler and passed 570 focused tests.
The first build failed at the polymorphic lease result because its diagnostic
needed a `Show` constraint. The corrected build retained that diagnostic and
the check includes the descriptor-bound publication, repeated desired read
and dependency-before-effect assertion. The build and test transcripts in
`.build/phase6-scoped-redis-removal-20261207.nmdENW/` have SHA-256
`0219b4f06bab5670fddbb78cbd4f6b5efebaf5f83fb358fccca76d516c2ea76a` and
`24aac9c3b58e904c29d981d9f828311d6411253c835b56fba9a7d6426f6f0c0d`.
Generated CLI documentation passed its artifact check. The fresh live
removal probe began on this pin.
[Selected source publication](../src/Prodbox/Config/SelectedDhall.hs),
[Authority-bound removal](../src/Prodbox/Control/ScopePlatformReconcile.hs).

**2026-12-07 — Local ingress and Gateway configuration decisions.**
The kind bootstrap owns the HTTP and HTTPS port reservations. The Envoy
controller should publish those same NodePorts on its MetalLB Service, so the
Docker-network address and selected host bindings reach the same Gateway.
The local public-edge listener gets its certificate from the selected cluster's
local issuer. The Gateway role configuration is a separate mounted Dhall file.
Its host generator should derive the exact retained Authority identity and
refuse an existing or unsafe output path. A one-node local topology can use
the registered `node-a` key with a Vault role that reads only local Gateway
material. The configured local endpoint needs no AWS credential or DNS write
gate. A06-06 still needs independent decode of the mounted configuration and
evidence that the live Gateway uses it.
[Local traffic](../documents/engineering/platform_and_services.md#local-traffic-and-storage),
[explicit output](command_dispositions.md#positional-operands-and-added-target-capabilities),
[Envoy v1.7 Service customization](https://gateway.envoyproxy.io/v1.7/tasks/operations/customize-envoyproxy/).

**2026-12-07 03:32Z — Disk recovery during the next management setup.**
The Redis-removal test scope reached zero free bytes during the management
image installation. An authorized hand action on the previously settled scope
removed Docker image
`sha256:b9320fe4b0ee55120439b3b53ed86f5f31002388d65190d2d4f7e88e16298698`
by exact ID. Its sole tag and OCI configuration matched the verified
compressed runtime archive. There were no container consumers. The first
absence check expected a single stderr line, while Docker added leading
whitespace. A second read against the same daemon independently confirmed
exact absence. Separately, the earlier scope's duplicate runtime build
context executable matched the immutable pinned executable byte for byte.
Retiring only that duplicate increased free space from zero to 193,155,072
bytes and left the earlier pin and archive readable. The current run then
advanced to Broker initialization. Hand-action transcripts in the same
Redis-removal record have SHA-256
`f9496ab6af6c0307a678665a34eeac15f3fdadc57300a774f2cfb8630b955297`,
`029c9c696e443ae944e5b5dc4e2a0d7a07d74e20084d0ad69803f98d7c3589e8`
and `4054a62e47104a16f3b0d76e5965e665b8d95fa9829a58a89d6ec624c33f1dcc`.

**2026-12-07 03:36Z — Scoped Redis removal and replay settled.** The first
public reconciliation on `run-d5d92fbdf33034901f5431cddbec5c00` exited 1
with an empty transcript. Kubernetes independently showed both workloads
ready, so cleanup preserved the runtime while the Authority outcome was
unconfirmed. On the same pin, source and exact node, a public retry confirmed
application operation `local-platform:operator/cli:1`. The original primary
and cleanup outcomes remain in the run record. The follow-on probe refused
both missing confirmation and registry removal and independently confirmed
the selected source digest was unchanged. Confirmed Redis removal and its
exact replay both reported `local-platform:operator/cli:2`. After normal
reconcile settled at `local-platform:operator/cli:3`, independent Kubernetes
reads confirmed no Redis Deployment, Service, ReplicaSet or Pod. The original
Redis namespace and ready Registry Pod retained their UIDs. Repeat reconcile
kept the replacement source SHA-256 unchanged. The supported control
deletion then returned zero and independent same-daemon reads confirmed
absence of node
`e5a78e56d0f2b7c0d1b5ec78f64d627469157bf14307523a32440b16d23bdfeb`,
network `8f54d2c5fb2399051d82fe22f17dcf08fa9b2b8581836646639959a61d953f0b`,
and volume
`prodbox-t-run-d5d92fbdf33034901f5431cddbec5c00-var-378cba3248779a93c8d4590995b39946-1a2d5e1d8b08530245e47349ce0f2ae9`.
The selected deployment root retained inode `2050:4219326`.
The exact removal, replacement-source replay and independent control
absence transcripts in
`.build/phase6-scoped-redis-removal-20261207.nmdENW/redis-removal/`
have SHA-256 `ef0a539d32f6c3b351d06dccf205ebd36ff17f056234fc6271b186a266dee06f`,
`518cee518a9f8249f03e4f676f484e4394ca0aecfd3ec1a95f13699c269c83b7` and
`77aed28afde94c6aca05e88d24a3c4bc29c41d0cb32eb0b6093f7467335ea306`.
A06-04 still needs dependency-loss traffic, independent policy enforcement
and the pending-cloud protection case.

**2026-12-07 — Local configuration after cloud retirement.** The terminal
cloud result already distinguishes retained kind and applications from AWS
absence. Local application admissions and schema 2 proposals now use the
retained epoch after the exact completed cloud retirement. In-progress
retirement still fences both routes. Earlier provider-facing submissions and
schema 1 proposals remain fenced after retirement. An unchanged Authority
test scenario now checks the distinction on both sides of the terminal
transition. A live post-retirement application reconciliation is still due.
[Ordinary deletion](../documents/engineering/storage.md#retention-and-destruction),
[Authority admission](../src/Prodbox/Lifecycle/Authority/Admission.hs#L1343).

**2026-12-07 03:41Z — Validation capacity after full settlement.** The exact
node, network and volume for four settled Phase 4 test scopes and the
Redis-removal scope were tied to their durable removal receipts and checked
absent on the same Docker daemon. Their selected roots matched the recorded
device and inode. The scope-local Vault exports, runtime image exports and
duplicate runtime context executables were archived alongside their original
paths. Decompression matched the original bytes before and after each raw
copy was retired. Independent reads again confirmed all fifteen Docker
resources absent and the five original roots unchanged. The hand action
left 6,899,732,480 free bytes, up from 3,509,657,600.
`.build/phase6-local-edge-role-20261207.GMknnX/archive-settled-scope-exports.log`
has SHA-256
`ff5106e88de562e766373d45317bc5103bb6f2dbcb8499364f3d3d8cb264c05f`.

**2026-12-07 03:45Z — Public Gateway role generation.** Operator
`c89315e2b3019ea1060c744926ecee8b35b17341a64c9d3d191b4f67646cce45`
compiled with warnings treated as errors, passed all 584 focused tests and
passed generated documentation validation. The first edge build left
the decoded Service ports' collection type ambiguous. The corrected build
requires an actual array of port records. Public `dev config gateway`
published the configuration from the exact retained test selection.
`dhall-to-json` independently decoded the selected Authority scope and
Service endpoint, the local Vault role, event-key reference and absent
cloud credential and DNS gates. A copied selection, a foreign node ID, a
group-writable output directory and an existing output all refused. The
existing output kept its original digest. The focused log, generated file
and independent JSON have SHA-256
`d62558e1a25f9ad96aebc8c661cbb052a849411e0e809eef1d1368e9023064d8`,
`e6fd905cd9f20c39e1d1e0842e3d0247d186c0016a2e706d1c1d58d055c2231f` and
`bdcd7957ba3494711e29eff3775cc6fa98cc95da8d7a007a834b90135fae8d49`.
The live Gateway mounted/runtime check is still open. The independent
Envoy and MetalLB probe is running on this pin with the scoped LAN binding.
`.build/phase6-local-edge-role-20261207.GMknnX/` retains the transcripts.

After the archive verification, the sole exact Redis test runtime tag
`sha256:630a5eb3bf9cdd8ba7d3221c0596c70d7e560ee0de662340aa3c387f0e1ecf7e`
was retired. No container used it and the archived configuration and runtime
binary still matched their committed identities. The same daemon confirmed
the Docker image absent and free space increased from 6,899,576,832 to
7,187,755,008 bytes. The hand action
`.build/phase6-local-edge-role-20261207.GMknnX/retire-settled-redis-runtime-tag.log`
has SHA-256
`d4124d997b131718c04cffe76a16c059709caa7113bb4dbd4732df7d39a095c8`.

**2026-12-07 03:56Z — First real Edge transport result and exact
settlement.** On the same pin, the public application reconcile settled
`local-platform:operator/cli:1` in `run-cac3f5c348937f9df3f539b426bb60b4`.
Independent reads observed the cert-manager, MetalLB and Envoy controllers,
the ready Envoy Proxy, Gateway condition `Programmed=True`, MetalLB address
`172.29.255.200` and exact Service mappings `80:30081` and `443:30443`.
An HTTP request to the selected host LAN address reached Envoy and returned
404 because the probe had no application route. The HTTPS observer exited
60 when the TLS stack rejected the certificate's empty issuer DN. The
later network observations did not run. Supported control deletion and
independent absence each returned zero for exact node
`304e4b6930379451a87b55056fe4c13bbbe8ce460b88dda0b07c515103a0fd3a`,
network `dd6e0a2d726954d84b7a7c1d4c8aba2b8089e04c219b24eba1e4a1c7f909a77c`
and volume
`prodbox-t-run-cac3f5c348937f9df3f539b426bb60b4-var-647473ed654c195d7531a256f3b4fffc-8fbc25a59f2805a10302a8e2d474c634`.
The live launcher, public certificate and exact absence transcripts in
`.build/phase6-local-edge-role-20261207.GMknnX/` have SHA-256
`bb1a1ebf71187ef01af67d3dadd26ce4ac9097abc00ad62cc935ddc94dbf1a3e`,
`77743d1c589fbda16749728c250863cf4158b2367608b123983e754fcf1c7fac`
and `976d6c829bb8aa0078fe44869977090c74a87f60075144038e5eee4e8e9b30ea`.
The primary acceptance remains incomplete.

**2026-12-07 03:58Z — Local TLS regression reproduced offline.** A temporary
loopback server with an empty self-signed issuer reproduced the exact
curl refusal. The same observer trusted a named local root and verified
the root-signed leaf to HTTP 204. The probe discarded its synthetic keys.
The new Edge rendering uses a namespaced self-signed root and a CA issuer
for the serving leaf. The transcript `local-edge-x509-regression.log`
has SHA-256
`962f9345857683396525b0406ff7d45992d636fdad393adf3cf105b284ac3cfa`.
The bundled live retry needs to confirm the issued chain and all three
traffic paths independently.
[cert-manager 1.7 certificate issuer behavior](https://cert-manager.io/v1.7-docs/configuration/selfsigned/).

**2026-12-07 — Gateway workload binding.** The selected Gateway mounts the
same Dhall produced by the public generator, a scoped Tier-0 document and
one configured mesh member. Its workload uses an immutable registry
reference checked against the compiled host runtime image. The local Service
avoids the Envoy NodePorts and the local workload's Vault policy and ingress
grant are bounded to the Gateway role. Helm initially rendered an existing
whitespace defect in the RBAC document separator when supplied with its
resource profile. After correction, the local chart rendered a single
StatefulSet and the exact generated Dhall bytes. The warning-clean build
`5b03ba048544462374851ec8da3aa2e7b4992f0cfa5673ca4047612a84c8db60`
passed 584 focused tests. The live workload and mounted/runtime agreement
remain due in the combined retry.
[Gateway role builder](../src/Prodbox/Gateway/RoleConfig.hs),
[local policy](../charts/gateway/templates/networkpolicy-local.yaml).

**2026-12-07 04:03Z — Combined retry capacity.** The settled Edge probe
and three earlier Phase 4 test scopes had their original roots and exact
Docker absence rechecked. The older scopes' cloud settlement was already
recorded and its retained inventory manifest verified. Their exported images
and the Edge probe's duplicate context executable were archived with
decompressed content verified. The Edge probe's sole local runtime image
tag was then removed by exact ID with the archived configuration still
readable. The superseded Gateway candidate executable is retained as
`prodbox.gz` in its build directory with the same decompressed hash. The
hand action increased available space from 4,559,568,896 to 7,364,640,768
bytes. The first archive preflight incorrectly resolved the older manifest
relative to the repository and stopped before changes. The rerun checked
all four manifest entries in their original directory before archiving.
`.build/phase6-edge-and-gateway-20261207.w8ZNrs/archive-edge-and-settled-legacy-exports.log`
has SHA-256 `38231452d2b1012d6bf542fd8a2670ac7e65c7bc06fa31fdcd446b2046ae65f8`.

**2026-12-07 04:20Z — Edge TLS confirmed and Gateway operation retained.**
Build `2bc655e44bdce98e584e6b25ebd04df8a888e704a006dbb8284b30ee06361f5e`
passed 584 focused tests and the generated-reference check. Its executable
source SHA-256 was `60dca7e458223c160820a6b4dcfb64b9614202962157463182e1f7465478c3cc`.
On `run-f14126347339673cb290fc4e930e11fb`, the independently observed
Envoy Service bound NodePorts `30081` and `30443` to MetalLB address
`172.29.255.200`. OpenSSL verified the serving certificate for `localhost`
and the bound LAN address `192.168.2.46` using the issued root. Four
independent probes returned HTTP `404` from the route-less Envoy listener
over host HTTP, host HTTPS, direct MetalLB HTTPS and a connection from the
selected kind node to the host's LAN address. The Docker-network probe
originated on this host. A separate physical LAN peer remains untested.
The TLS chain and Service observations have SHA-256
`b807a4568ffe1aa639a9729346a28b401f5e57aa8e4458fec90513eabe48f1a6`
and `a17fcf0a2f50e2d495e4f90ce263410edc183add6c62699a2facbccf60410f74`.

Gateway reached the actual daemon and rejected its mounted Tier-0
configuration because `cluster_topology.machine_id` was empty. The
public reconcile returned 1 and left `local-platform:operator/cli:1`
pending. Cleanup recorded 96 and retained the exact node, network and
volume for recovery. The failure and runtime identity reports have
SHA-256 `0e4a188926bc6ebbfcc683ceda1b0d283350107146de83429c530a44c81d6e7f`
and `1b64c946426d99e3d27b79f171ac092542ef29dd7f1263da9d3dc18980fc8dff`.
The records are in
`.build/phase6-edge-and-gateway-20261207.w8ZNrs/edge-and-gateway/`.
Project the selected kind identity into a validated single-node topology
for the mounted daemon context. The focused regression decodes that
rendered document through the same Tier-0 decoder as Gateway startup.
[Selected identity contract](../documents/engineering/configuration.md#sources),
[Gateway startup](../src/Prodbox/Gateway/Daemon.hs#L1095).

The settled Redis removal, earlier registry and first Edge campaign
executables were archived after their independent absence receipts and
recorded binary hashes matched. All three decompress to their original
content. Available space increased from 676,876,288 to 1,145,454,592 bytes.
`archive-exact-settled-executables.log` has SHA-256
`1dfb265ee91fcc54e3a4d73a59d6977688b63b2cd2e52df52408e23eb3c9a7ac`.

**2026-12-07 04:24Z — Keycloak and application object-store projections.**
The selected local Keycloak chart attaches `/auth` to the existing kind
Gateway and reads PostgreSQL coordinates and authentication from the
Percona-managed client Secret. A namespace-scoped rule allows its Vault
read. The application MinIO chart declares its own retained host-backed
claim and materializes its scoped application credentials in Pod memory.
Management Vault remains the issuer and management MinIO has its own
namespace, storage and credentials. The local Keycloak and MinIO chart
checks passed with SHA-256
`8f5027ba7a993dceff26b971996348a02e5b511ab244f62816d84cb52d0da777`
and `a27aa96ddf76b6e021163dfac93cd0c364600ded9efd3654307d21e33e1a49df`
in `.build/phase6-edge-and-gateway-20261207.w8ZNrs/`. Live workload,
protocol and retention observations remain open.
[Application isolation contract](../documents/engineering/product_architecture.md#application-and-platform-projection).

The original local Go compiler cache was archived under its existing
source-build lock. Before and after the hand action, the selected Docker
daemon had no cache mount consumer and both retained bootstrap image
archives matched their Docker configuration IDs. The initial preflight
expected an OCI config path and aborted before writing. The retry read
the archives' declared Docker-save manifest and verified the archived cache
against the original. Available space increased from 1,142,800,384 to
1,990,410,240 bytes. The hand-action log in
`.build/phase6-gateway-topology-20261207.XXRDfK/` has SHA-256
`33e68a3e820262b9add10cf61b2ac1a2cc3cd28d4407ef21cc11dd9a8962b2ac`.

**2026-12-07 04:33Z — Review of the Edge and Gateway live failures.**
The named-issuer fixture reproduced the original TLS defect offline and
the independent live TLS probes passed. The next failure came from the
Gateway's unauthored Tier-0 topology. Build
`2c0ccfab42c7e381a0dfaeb45e8ce400a55e5b7cdc81a595ddab316b31adf144`
passed all 584 focused tests, including the mounted document decode.
On the retained live operation, Helm applied the new Gateway template
and the controller observed generation 2. Helm returned 1 while
the original Pod was in `CrashLoopBackOff` under the prior revision.
The attempt kept operation `local-platform:operator/cli:1` pending.
An independent read after the kubelet backoff found the controller's new
Pod `b1c288df-2261-4f12-bd74-5c22e4445702` Ready. The three boundaries
were issuer validation, daemon configuration decoding and controller
readiness. The sibling Edge and Redis workload observations remain
readable and the selected Authority and kind runtime are still bound to
the original request. A further same-binary public retry will confirm
settlement and independently check the mounted configuration and daemon
state. Application MinIO and Gateway continuity remain open.
The original retry and the blocked controller observation have SHA-256
`951cb42dffd86aa2dbf422b2086b616f858721b5207ab999a20c0c3fdca62345`
and `b1e2be7b4d7c3173cb7f0bb0c548b39c209eeee7e1818273e3a7f977647f9de8`
under `.build/phase6-gateway-topology-20261207.XXRDfK/resume-gateway/`.
[StatefulSet rollout behavior](https://kubernetes.io/docs/concepts/workloads/controllers/statefulset/#forced-rollback).

Five byte-identical node input copies from previously settled local tests
were consolidated after acquiring each exact scope lease and checking its
original Docker node, volume and network absence. The retained input is
readable under SHA-256
`14bb2d45444f0ece9bb26daadc440f4ca59d51ef64b8782fd5c9c6839efc4a07`.
All five roots retain their original identity. The hand action records
the inode, original path, absence and available space per campaign in
`retire-settled-duplicate-node-inputs.log`, SHA-256
`079c7371d990c5077ff6cd986f63d7a3bee49f52cd7f3ee0efceeec73de9bbbe`.

**2026-12-07 04:35Z — Original Gateway reconcile settled.** The same
binary confirmed `local-platform:operator/cli:1` on the original node.
`dev config gateway` and the mounted runtime file matched byte for byte
with SHA-256 `9cf04fb4cec80d9817d27f963f3c255b12820f6a11baddb25a54ab900149df15`.
The independent decoded fields matched the selected Authority and local
Vault role. A loopback forward to the exact Pod returned `/v1/state`
with `node-a` and one semantic member. The state SHA-256 is
`bca72f0ac59f42009d8e0f890273dd94dc8ec99a997500e50569d4fa2c39ed81`.
The earlier independent startup read recorded that Pod loading its mounted
Tier-0 context with the selected cluster ID. Its SHA-256 is
`f681ef2f6e11275973d28a2958ddc5763bf5d0cfcdafed3804030a611f7eca64`.
The final scripted observer exited 1 because its last 120 log lines omitted
the startup entry, so its subsequent mounted Tier-0 byte capture did not run.
The supported control removal and exact Docker absence checks both returned
0 and preserved the root. Cleanup SHA-256 is
`c7f80068d84d95e67714a15448ece485a2a4bed9f80fbeb7d15c1d2141e60282`.
The results remain in `.build/phase6-gateway-topology-20261207.XXRDfK/`.

**2026-12-07 04:40Z — Application chart composition.** The selected catalog
now projects the existing API, websocket and VS Code charts onto the
selected kind edge. API and websocket reuse the scoped runtime image by
manifest digest and Envoy's issuer, audience and route-claim requirements.
Websocket uses the scoped Redis Service and a local Vault role bound to the
same client credential Keycloak imports. VS Code declares its own retained
workspace claim and uses the scoped Keycloak Service for its OIDC token
exchange. The chart lint and independent parsed-template observations passed
for all three with declared resource values. The first offline observer
matched a CIDR in a comment, so the rerun inspected actual egress rules.
`local-workload-template-check.log` has SHA-256
`180d1087a98de4440df7abc0f093867b316d8a0edab09c62cb3fbe44fe4cf5d9`.
The live application protocol and data-retention observations remain open.

**2026-12-07 04:44Z — Application MinIO prerequisite failed.** On
`run-ba1389c7014c7a8c79a741d7f1a215b7`, build
`2c0ccfab42c7e381a0dfaeb45e8ce400a55e5b7cdc81a595ddab316b31adf144`
reconciled the kind controller, proved management network enforcement and
reported Vault, MinIO and Broker ready. The first public Broker
initialization returned HTTP 409 `state-conflict` before the application
reconcile began. The response is shared by several engine refusals and
does not establish which one occurred. The root retains the original
bootstrap and secret-worker objects. Supported control removal returned
0 and independently confirmed exact node, volume and network absence.
The failure and cleanup records have SHA-256
`9b979a9d65f2723a4eb8b02de9c275642aa925e667c5d37beec8f4e7ca5c5aee`
and `38aff7142fcd5e9601ab2bf0be347c002a0b899822c55bcabae26975a62ebce9`
in `.build/phase6-gateway-topology-20261207.XXRDfK/application-minio/`.
Recreate the same settled test runtime and read the retained Broker state
before making another initialization request.
[Broker conflict handling](../src/Prodbox/Bootstrap/Broker/EngineAdapter.hs#L384).

The settled original Gateway executable and its duplicate context file
and exported service images were archived after checking the original
scope lease and exact Docker absence. Each archive decompresses to its
original SHA-256. `archive-settled-gateway-recovery-exports.log` in the
same build directory has SHA-256
`6bcd66f89c29b3914b37fcb0056011dbead2352ba0fb77f7f4bda15c32475780`.

**2026-12-07 04:56Z — Catalog build, retained-scope diagnostic and Gateway object access.**
The catalog build `4f3d49c9d9a17c760bac84031160e3b5b69210ce668197853686c72500fe6474`
passed 585 focused tests and regenerated and checked the references.
Its executable source manifest SHA-256 is
`176d7aad02dfeb4a56f46847b24c50758e5901477e6caf076472c308793dcdfd`.
The first retained MinIO-scope diagnostic created a new control runtime
under `bc2312fe30d989db9a9bdeaecdac5b07` and proved network enforcement.
Its evidence script exited before reading the Broker because it expected
a plan file it had omitted. The supported teardown reported each resource
removed and the independent raw Docker results recorded three exact
absences. The wrapper reported 2. The observations are preserved under
`.build/phase6-gateway-topology-20261207.XXRDfK/application-minio-recovery/`.
The independent absence log has SHA-256
`4325d7968e51acc18dcd5da866edb1512df663561eec144a3f82ff3806afb44c`.
The next attempt captures the plan before reconciliation and uses the
Broker's actual `initialization_ambiguous` response field.

Four identical kind node fixture copies from documented settled November
local tests were retired under their retained root leases. The original
typed removal receipts, exact current Docker absence, root identities
and shared recovery copy were checked in each case. The first preflight
refused the directory descriptor before an effect. The retry added
1,532,977,152 fixture bytes of validation headroom. The same build
directory's `retire-legacy-local-duplicate-fixtures.log` has SHA-256
`376c595ed0f6c571c61cda0818b5137624c616381ae39b434f163a5b63126b2d`.

When application MinIO is selected, the Gateway generator and chart now
project its local endpoint. The selected store provisions a scoped
Gateway user for `prodbox-state` and checks its observed policy after the
Job. That role reads the application credentials separately from
management storage. The rendered Job uses a Pod-memory volume and scoped
network paths. The independent chart observation has SHA-256
`9a549ec06d4cb25c21d7cfc26829fd2d7e20a3efa3fa6a6808458705c1730b30`.
Runtime object use and continuity remain to be observed.
[MinIO policy updates](https://docs.min.io/aistor/reference/cli/admin/mc-admin-policy/mc-admin-policy-create/).

**2026-12-07 05:03Z — Retained initialization refusal and stopped test runtime.**
The corrected diagnostic completed control operation
`e8119fbadccc48c2082f13de2df246f2` on
`run-ba1389c7014c7a8c79a741d7f1a215b7`. The authenticated Broker reported
the same pristine, sealed, uninitialized and unambiguous Vault generation
before and after the retry. The byte-identical status reports have SHA-256
`954eba6ae8d38bca2f15c47ea5ff54e5a76a8262ea1319491cd752fb4345ab81`.
The stopped Broker log gives the reason for the retry's 409. The stored
secret-worker request disagreed with the new fence generation, owner
nonce and operation deadline. The diagnostic SHA-256 is
`f8e191e7de82a479e46f6064f98963ae98ee8a2af943bf71dca03844d62b83e6`.
The first attempt's 409 remains unclassified. The application reconcile
did not start in either attempt.

The supported cleanup got a Docker 500 while removing the exact node.
The supported retry refused the retained node removal attempt. The
current node `268498a187ef5142ffdb0fdedcbdfb393e379890e9621fb5bf6a194e4f1dd6c3`
is stopped with exit 137 and its `/var/lib/prodbox` mount names the retained
test root. The exact network `fd527119069d0293f6abf7f2c9d3d53042bc5bba8d23d9ac6f20b450aff25416`
has no attached endpoint. The exact `/var` volume
`prodbox-t-run-ba1389c7014c7a8c79a741d7f1a215b7-var-e44b844a71dcb83eabcca453e9960b84-e8119fbadccc48c2082f13de2df246f2`
has only that stopped node as a consumer. The failed cleanup receipts and
the bootstrap worker records on the retained MinIO mount remain available.
The runtime evidence is under
`.build/phase6-gateway-topology-20261207.XXRDfK/application-minio-retained-observation/`.
[Retained bootstrap contract](../documents/engineering/control_plane.md#recovery-and-local-removal).

**2026-12-07 05:04Z — Stopped test runtime retired after supported cleanup refused.**
The authorized hand action matched the stopped node, its zero PID, the
unused network and the sole volume consumer to the retained operation
under the scope lease. Exact Docker absence was checked after each removal.
The retained root, Vault directory and MinIO directory kept their original
filesystem identities. Available space rose from 4,850,065,408 to
8,046,305,280 bytes. `hand-retire-stopped-kind-runtime.log` has SHA-256
`ea6f88859e6bc1ce8aaef8c4ccd2642131faa49ce9a7e904b42b65dee5cf9f41`.
The initialization refusal and the failed supported cleanup retain their
original verdicts. A fresh app attempt will capture the Broker's
secret-safe refusal diagnostic before teardown if initialization refuses
again. The secondary stale-worker binding observation does not establish
the first refusal's cause.

The earlier settled Gateway image was confirmed unused and its exact two
local tags were removed after verifying the archived image configuration
and executable content. `retire-settled-original-gateway-image.log` has
SHA-256 `c79d7ec5b4f2de0979c967fe6dec82322c2b02a275880d81cb5f9bd12d937c08`.

**2026-12-07 05:18Z — Fresh Gateway and application MinIO started.** The
warning-clean executable `003cc79dcb036471a9d3aaebf6bfe49e0e622ae1f6a496020b7e13f4c25d3d2f`
passed 585 focused tests. The focused transcript SHA-256 is
`87c8585675defd851106269be3e21b05c0298957d19b46de1aee10c2247c5e5e`.
The generated documentation check exited zero. Build and launch source
records matched with SHA-256 `e468ea269b4bd9a78a8c0c595551d561a8e8cf1b531915ce06125d44cae93bdc`.
The launched charts' manifest has SHA-256
`da4e2d1ca66562f8ef4067b20d3b77c1cd1ebf5542ef8df80e9fdff934407557`.
The fresh scope `run-b643457536cb119116d248bd49afaf11` proved NetworkPolicy
enforcement and the Broker observed pristine Vault storage. Broker init,
unseal and baseline reconciliation succeeded on this scope, and the
Authority reported Ready. The selected Registry, cert-manager, application
MinIO and Gateway reconcile is running. Evidence is under
`.build/phase6-application-object-access-20261207.klg1Mm/`.

After recording the earlier settled Keycloak recovery scope
`run-6d2ef583a99dfa2f2c9e252b45cac5fb`, rechecked exact node, network and
volume absence. Retired its exact duplicate node archive, inode
`2050:4339609`, whose `14bb2d45444f0ece9bb26daadc440f4ca59d51ef64b8782fd5c9c6839efc4a07`
bytes are still retained in the Gateway topology evidence directory. The
original scope root and data kept their filesystem identities. Available
space increased from 7,174,901,760 to 7,558,144,000 bytes. The hand action
`retire-second-settled-keycloak-fixture.log` has SHA-256
`9d6fb86de3498c2b5b2fb94f994e8a344b85a5639f3bc536c00dc632453f82e6`.

**2026-12-07 — Registry restart and control removal.** Registry restart
uses an explicit maintenance operation. It binds the original Pod UID,
namespaced Deployment and Service, expected NodePort, and retained data
path. It verifies a Ready replacement and the original Pod's absence
before settlement. The Authority's pre-Vault journal projects each
pending local operation under its own operation ID. Control removal
checks this projection under the custody lease that fences new admissions.
[Temporary restart contract](../documents/engineering/configuration.md#publication-and-component-changes),
[recovery and local removal](../documents/engineering/control_plane.md#recovery-and-local-removal),
[journal and custody lease](../src/Prodbox/ControlPlane/AdmissionJournalMirror.hs#L681).

**2026-12-07 05:20Z — Application MinIO passed protocol checks and Gateway
continuity remained unavailable.** The fresh pin above settled local operation
`local-platform:operator/cli:1`. Independent reads confirmed the selected
application MinIO address, separate management MinIO, bound retained volume,
and actual signed S3 bucket creation, byte write/read, invalid-signature
rejection, object removal and exact bucket absence. The protocol transcript
SHA-256 is `c9927df213eaf5b4d92cd43f3ab3508526904c1bf6d241ae037eb0bcee0b8b6a`.
The generated Gateway role and mounted role matched byte for byte
(`577f38cd98b1f2b13a61083c4ce966be082184c8cb6a7db0547862a7ff0a7d24`).
The mounted Tier-0 context matched the selected cluster and sole machine
(`6ed015586717ac275a79e2f9ce7f75cc799272debfb375554449737ef2e86aa2`).
The loopback-forwarded runtime endpoint reported `node-a` and one semantic
member, with continuity unavailable and no owner or active claim. The
response SHA-256 is `bca72f0ac59f42009d8e0f890273dd94dc8ec99a997500e50569d4fa2c39ed81`.
The case exited 1. The subsequent diagnostic found the exact node already
removed, so the startup refusal detail remains unobserved. Supported cleanup
and a separate read of the exact node, volume, and network both exited zero.
Their transcript hashes are `6912dcf067786783790516eab11181a149f887470e397ec83dd937f552ec6d74`
and `d6364ab32eb8e65bdadfd1f08d54f7cf896bb52bf7dd95580c5014515c94d4a1`.
The original root remains. This run establishes the application object-store
protocol and selected Gateway boot, with continuity and combined service
acceptance open.

**2026-12-07 05:26Z — Validation disk recovered from three settled fixtures.**
The exact duplicate node archives on `run-e6965e40de1467dc6dad3eff2812d284`,
`run-f14126347339673cb290fc4e930e11fb` and
`run-b643457536cb119116d248bd49afaf11` matched the preserved archive's
SHA-256. Under each original root lease the hand action checked the exact
204 node removal result, daemon and root identities, and independently
confirmed node, volume and network absence before and after retirement.
The retained root and service data are still present. The verified archive
copy remains available. Free space rose from 6,098,862,080 to 7,248,601,088
bytes. `.build/phase6-registry-restart-20261207.EW5Khg/retire-three-settled-node-inputs.log`
has SHA-256 `8bd475b8b6eb012a29492f019b624667983c5f88140ac5810ecdd7989b43dc5c`.

**2026-12-07 — Scaling source and admission.** The selected local API and
websocket counts use the existing `deployment.api_scaling` and
`deployment.websocket_scaling` policies. A selected bootstrap record without
`deployment` keeps the existing single-replica defaults. Validate explicit
policies and available allocation before publishing the selected Authority
generation or reconciling application resources.
[Fixed local scaling contract](../documents/engineering/resource_governance.md#existing-scaling-foundations-and-accepted-scope),
[existing settings fields](../src/Prodbox/Settings.hs#L381).

**2026-12-07 05:40Z — Exact Registry restart and first uncached pull.**
Warning-clean executable `0125a228ff2eb8fbfd5afe8c4c1aea7bb5e0f67a601c044f939326b7f2ec0d1a`
passed 642 focused tests, including the control-removal/Provider admission
fence and restart command parser. The test transcript SHA-256 is
`7fd950c8d6475e8f59b23c9e67ba1fccf1332d7ea5e01a918570a40c4e33a814`.
Generated documentation passed. Executable source at build and launch
was `5204d77247cbb2df483fd581b1de84042dc616d757e4aa7258bb9fcc6bd27e06`.
The selected scope `run-235e3474ac9f087cb36596f4431141b7`, kind operation
`406e1a97866b643b150aac6ab0a1d90b`, settled Registry restart
`local-platform:operator/cli:2`. The foreign operation ID was refused.
The original Pod `cd8a69e4-1649-4127-87a4-d4c65add6b64` became absent,
and Ready Pod `a4610537-a7f0-4bb0-a5b8-bd0c48b426d8` came up with the
same Deployment, Service, retained registry directory and selected
specification. Explicit replay returned the original operation and
preserved that replacement Pod.

Redis reconcile `local-platform:operator/cli:3` then pulled the manifest
SHA-256 `3ac2ffd4e717ba0aa8daca2ca0cf3091ce073be08245a2438916098174bea661`.
The independent CRI image inventory showed the exact image configuration
ID absent before reconcile and observed under the kind mirror afterward.
Redis answered `PONG`. Permanent Redis removal settled as
`local-platform:operator/cli:4`. The harness erroneously required Redis's
namespace to disappear, so it exited 1 before node recreation. The removal
contract preserves the namespace and observes exact workload, Service and
Pod absence. Supported cleanup and a separate absence observation exited
zero. The latter has SHA-256
`c94a009dfa7294c848ba1313a080f0b5a7ad74a317fb5dbd9eaf2d3a023cbc46`.
Records are under `.build/phase6-registry-restart-20261207.EW5Khg/registry-restart/`.
A06-02 remains open for the new-node pull and retained-manifest observation.
[Redis removal read-back](../src/Prodbox/Control/PlatformRemoval.hs#L109).

**2026-12-07 — A06-02 registry restart and node recreation verified.**
The follow-up run in `.build/phase6-local-capacity-20261207.QHnkYD/registry-recreation/`
used binary SHA-256 `58749a1e9eafdc222799cf63a5e88f58109b7baedc08615489af12a559e91ed5`
and executable source manifest `f6d75867c64f11c627e7e67e10ea07e00cdcb4b7cbb9240f759d07ffc4f01cfc`.
All 642 focused tests and the documentation check passed. The focused
transcript SHA-256 is `bdf490aaa389146f8aa0321140695d018fdcd6f21a719e3358b118c4b7224d0c`.
In scope `run-8eff600419422fc5e99043b908e0da32`, public control operations
`5b9f3b2120e56586e83de7a26d185346` and `0b56daf46ade8fa44475868fc345b223`
bound distinct kind nodes. The foreign restart operation refused, replay
preserved the successor Pod, and removal observed workload absence with its
namespace retained. After recreation, the registry served manifest SHA-256
`3ac2ffd4e717ba0aa8daca2ca0cf3091ce073be08245a2438916098174bea661`
before Redis republication. The CRI inventory showed the image absent before
the pull and present afterward on both nodes. Redis returned `PONG` after
both pulls. Primary, supported cleanup and independent absence all exited 0.
Both node, volume and network identities were observed absent, and the retained
root matched. The final absence transcript SHA-256 is
`0c1d54edeb7c05503738dd93c728ecac0a3f4dbbdc201005e17a6dbc8db16832`.
The input manifest SHA-256 is
`a4406cedda326163a24b584407e46ba14220fd931d9753f25a5024dbf378c3b3`.
This result uses the public handlers. The consolidated Phase 6 runner remains open.

**2026-12-07 — Fixed replica settlement.** The selected API and websocket
reconcile now requires the exact Deployment name and namespace, a live
resource identity, an observed current generation, and matching total,
updated, ready and available replica counts. A stale generation, old
replica or sibling Deployment cannot satisfy settlement. The existing
autoscaler check remains part of the same read-back. The build
`8a31de55d278bd00b13adb3ca976a296013469f95ff2b2a00c9d75dd64f8d5d2`
passed 89 focused tests and the documentation check. The transcript under
`.build/phase6-replica-readback-20261207.ChJzQ6/replica-readback-focused.log`
has SHA-256 `850285c2eaf7fd88dd36f52eded1bbcaba9800dabbb295b8befc16fd3756c783`.
[Scaling contract](../documents/engineering/resource_governance.md#existing-scaling-foundations-and-accepted-scope),
[controller read-back](../src/Prodbox/Control/PlatformReconcile.hs).

The public configuration preflight accepted fixed local counts of two
and rejected local Elastic and fixed zero counts. It used private copies
of the settled bootstrap specification. The first observer expected an
underscore in the zero-count diagnostic, while that diagnostic uses the
hyphenated substrate ID. The corrected invocation observed exits 0, 1
and 1 with the corresponding reason for each refusal. Its transcript
`.build/phase6-replica-readback-20261207.ChJzQ6/scale-preflight.ScuOcR/confirmed.log`
has SHA-256 `1913f745853c9340320c900886fbf4ba09a1f1757fa0349ba3a2020faa5a01a1`.
The actual controller count change and over-budget admission remain open.

**2026-12-07 — Native websocket OIDC exchange.** The public workload
callback exchanges the code through the shared native HTTP client with
form encoding, a deadline, and a 1 MiB response limit. The request
keeps Vault-resolved material in process and failure responses report
the HTTP status without copying the provider body. The loopback protocol
fixture exposed that incoming callback values were passed through before
URL decoding. The corrected build
`26bfd12dde466f65591e6caa2fd6f2762e2a358b221f7cf83915e0ec58c995f1`
passed the public callback check with encoded Unicode and separators,
wrong state, invalid UTF-8, redirect, oversized and invalid JSON responses.
The prior failure and corrected transcripts under
`.build/phase6-replica-readback-20261207.ChJzQ6/` have SHA-256
`81e70d2a510fe01080989a45c47292c51c2dbb6d8626031ac1e92b579ea869f4`
and `5f14510864a3b81fb5c47a629a875507d5e0b1bd94a07351b2500d322a5e5589`.
The fixture used loopback Vault and token endpoints with synthetic values.
Real Keycloak and Redis acceptance and the remaining B061 validation
clients still need proof.
[Original B061 inventory](../documents/history/legacy_pending_baseline.md#b061),
[workload callback](../src/Prodbox/Workload.hs).

The Broker route observer also uses a bounded native GET. It preserves
the five-second deadline and reports a received status separately from an
unanswered request. Build
`4aef719f02919a1739b6551b4d0fef448a7c5c865d5036d0e4464d48a15712a9`
compiled this change. The build transcript SHA-256 is
`569f7de237ee4256008c1b98c0a9c04e924b950aaa0b2dc05904308ba9312d09`.
Pinned Fourmolu and HLint checks passed on the changed Haskell files.
[Broker route observer](../src/Prodbox/TestValidation.hs).

The remaining host probes in `TestValidation` now use bounded native
status, JSON, TLS and redirect reads. Bearer tokens are request headers
in the process. Redirect validation reads a unique `Location` and verifies
the exact issuer and decoded callback. The loopback server observed that
both native callers returned the first redirect without following it.
The parser refused duplicate locations and callbacks, a foreign issuer,
an unrelated query parameter and a non-redirect status. Transcript
SHA-256 values in the same evidence directory are
`a4d15cf22f17d5836f210e342bb7abc363ccc3c4b4ebbc479a4aaed1fededdc4` and
`8a2b306f9fea4f5fb11ea34cb110bf6d3014eab0ac3430f8c3e041028a18d211`.
The native validations no longer request the host curl prerequisite.
B061 remains open for their local live replacements. The invitation
client belongs to L13 because its real replacement needs the invitation
and SES journey. The original-install RKE2 loopback probe and final tool
prerequisite belong to L18 because the old identity needs its recovery
reader until migration. This follows the rule to split families with
different removal conditions.
[Native response budget](../src/Prodbox/Http/Client.hs),
[invitation and SES contract](../documents/engineering/public_edge.md#ses-and-users),
[original-install probe](../src/Prodbox/Config/LocalRke2RecoveryState/Internal.hs#L537),
[removal ownership](development_plan_standards.md#legacy-removal-ownership).

**2026-12-07 — Gateway dependency and worker counterexamples.** The fresh
scope `run-a8fc09886e5dbd16fe6c6c70854abd28`, control operation
`1b72abb146877212f8176208f7cc0815`, reached the platform reconcile using
operator SHA-256 `58749a1e9eafdc222799cf63a5e88f58109b7baedc08615489af12a559e91ed5`.
From Gateway Pod `68685a68-7b37-4f1f-9531-2fde42e4803d`, the DNS-resolved
Vault health endpoint answered HTTP 200 in 0.037 seconds. The resolved
application MinIO connection timed out at three seconds. The admitted
Gateway logged a child process deadline. The live MinIO Pod carried
`app.kubernetes.io/name=prodbox-minio`; Gateway egress selected `minio`.
The selector now matches the installed workload, and the local policy digest
participates in the single-replica Gateway rollout. The offline Helm check
compares the actual MinIO selector and shows that the old policy both misses
MinIO and produces a different Gateway Pod template.

The first MinIO policy Job Pod had a completed Vault init container and its
client was OOM-killed at the 128 MiB limit. The Job's retry succeeded at the
same limit. The node reported neither memory nor disk pressure. The client
now starts with an 80 MiB Go runtime memory target and one Go scheduler
thread, reserving space for allocations outside Go's target within the
existing container limit. Same-budget live verification requires an
independent first-attempt status read.

Records under `.build/phase6-replica-readback-20261207.ChJzQ6/` include
`gateway-continuity/gateway-dependency-health.log`
(`0570903eaeefc2becf5837dbf5b55422b3cc8fe4598d06a10d86bbd287b9f6a8`),
`gateway-continuity/live-gateway-continuity-classification-v2.log`
(`9672a564610a41127cba171227e91ddf71686eccbb9db098f369eb9213e59ecf`),
`gateway-continuity/independent-platform-minio-current.json`
(`40a1c5819fb8cab8ec837b562035e9455467437cd3e6d3f3cd8259ca2ff25c26`), and
`gateway-minio-selector-regression.log`
(`bd58ce7c4e75ae3713afad32a9809b9f1fdfe20669a7c73a5149aafb99ceba4a`).
The original operation is retained for exact public replay after the original
client settles.
[Resource governance](../documents/engineering/resource_governance.md#evidence-and-failure),
[Gateway policy](../charts/gateway/templates/networkpolicy-local.yaml),
[MinIO worker](../charts/minio/templates/gateway-access.yaml).

**2026-12-07 — A06-06 Gateway configuration and exact replay verified.**
The original Gateway reconcile exited 1 at the StatefulSet readiness
deadline and preserved `local-platform:operator/cli:1`. Its primary and
cleanup transcript SHA-256 values are
`42c236a82790c0f2aa3fc4e9c2f7727516833e1be936e003d89f321b8c50c0ff` and
`a94d3bb8c80e24b6c434ba9d6b9c407939c02be27f2648f000a743d63afc8c3d`.
Public replay used the same operator and original scope with the corrected
charts, whose input manifest SHA-256 is
`0dba7082f391b4a7d9c5ff5492a33df54ef470255d3f1fa4cbc65bb30b90f493`.
It settled the same operation. Ready successor Pod
`05d119b2-255d-4c75-874d-20b4408cf78f` reported one semantic member,
owner `node-a` and an active claim. Independently decoded mounted Tier-0
and Gateway role files bound the selected cluster, Vault role and
application MinIO endpoint. The public generator's file and the mounted
role file were byte-identical with SHA-256
`ca033b7c6a49e5718dcd7f3e13698cd1f9b17c736ffdee9f69b0ce06ec1f7fac`.
The generator refused the foreign node and the existing output path,
preserving the sentinel bytes. The runtime state SHA-256 is
`4b44b8f82bbb21303bb62b83493d9bbc961b5c74b65a273a6dc21f03d59b3738`.

The replay also observed a completed current MinIO policy worker at
128 MiB with both Go settings, and signed object create/read/delete and
invalid-signature refusal. The worker assertion allows multiple Pods.
First-attempt and repeated-run reliability remain open. Primary, supported
control cleanup and independent exact absence all exited 0. The cleanup
transcript SHA-256 is
`21b6de4b7f8d3727e601bb39a8a6a5ccd88e29242568de1787440f79486a94d2`.
Records are under `.build/phase6-replica-readback-20261207.ChJzQ6/gateway-recovery/`.
The full application and load cases remain open.

**2026-12-07 — Settled Gateway fixture disk maintenance.** After recording
the real replay and cleanup, verified the root lease, exact removal receipts,
Docker daemon and archive digest. Retired the duplicate node archive
`2050:4337971`, retaining the checksum-matched copy. Free space moved from
4,986,748,928 to 5,369,995,264 bytes. Retired the two exact runtime tags
for image `sha256:6f87a601e8b3a6bd2cce9e0e67425e617cc63f8ec78bc99f58fecf56261463ef`
after verifying the preserved runtime archive and each layer and rereading
both tag absences. Free space moved from 5,369,860,096 to 5,658,595,328
bytes. Hand-action transcript SHA-256 values under the same evidence
directory are `2cfdfcb186a700ca1adab7f8d92fb3939c18b629982a632fe0438e146addb017`
and `157b1c3cd0d18dddba14ad8f21827ec63faae3bcfa935b177fa1fefb248f4a90`.

**2026-12-07 — Disk capacity for the combined catalog.** Archived the owned
bootstrap Go module cache under its source-build lock. The verified
`modules-retained-20261207.tar.gz` preserves the original tree. Both
independent bootstrap image archives matched their installed image IDs
before and after. Free bytes rose from 5,658,124,288 to 6,494,408,704.
Four settled Phase 6 scopes carried byte-identical Vault bootstrap image
archives. Verified the matching compressed copy outside the scope roots,
the original inode and removal receipts for each scope, and exact Docker
absence before and after retiring the copies. Free bytes in the retirement
step moved from 6,315,409,408 to 8,260,669,440. The scope roots, Vault
storage and operation records remain present. Hand-action logs under
`.build/phase6-replica-readback-20261207.ChJzQ6/` have SHA-256 values
`89cc38e08c7a5f005a7107efbce591029214d1239f4e96a03bcaf4a0d2511f3a`
and `4f31134f83fdbd822b37040c35b83532a75991effa0fff1fc9424d51f475f898`.

Archived the four settled scopes' runtime image inputs and verified the
decompressed digest for every archive before retiring the original files.
The original run, node, volume and network identities were checked under
their scope leases. Free bytes moved from 8,260,259,840 to 9,253,060,608.
Retired the older Gateway runtime's two exact tags after checking both
owners and the preserved image archive. Free bytes moved from
9,252,896,768 to 9,541,128,192. The corresponding logs are
`settled-scope-runtime-archives.log`
(`37b208fb66ae762023c965c0a45b06b91da64fd1d99864792c451fc2019e6a34`) and
`retire-older-gateway-tags.log`
(`9d4c32b6004ae7e5d0851071e26fcdd1cc5a79b286317836d6bcc5f0362c06e4`).

**2026-12-07 — Gate and mutation progress.** The first canonical gate
attempt refused the nested Redis removal case. Extracted the named child
operation while preserving its admitted UID checks and read-back. The
next gate reached Fourmolu, which required formatting in the capacity
admission function. The two original gate logs have SHA-256 values
`5be650857080b113e4eb43049699cdf583370652b06b0024510891c3cb890ac7`
and `f090ee24f18d59490f576aef929f80b568fa98d5d41e5cc11c88713cb55b7df1`.
The corrected gate is running.
The repository-wide HLint attempt subsequently flagged the Registry
volume parser. The named parser now matches the data volume and preserves
the exact path check. Targeted pinned HLint returned zero hints. The
repository-wide attempt is retained as `dev-check-third.log` with SHA-256
`65c66f5fd66de5048a23abbbaca5a4abff4df7d44fc890319d4ab4ef6e46e83d`.
The subsequent check was interrupted at HLint when the integrated native
host probes changed the source under test. Its retained exit 143 log
`dev-check-superseded.log` has SHA-256
`6e281bbdc1663af16f295913915b4ed86db9203e3ab4594890fe3fe43f71c016`.
The integrated build and a fresh gate qualify the updated revision.

**2026-12-07 17:29Z — Native probe regressions.** The rebuilt operator
`b678a6b8a1238d77f6ca6bdf24ed8304235df24feb9ec1abd276c9ef081e48c1`
and unit target passed all 168 focused tests covering HTTP request policy,
bounded responses, the platform catalog and prerequisite selection.
`native-probe-regressions.log` has SHA-256
`1572485b1dd85deb868c15d0ae5bbe9e10e0cf9d4598d9b3654919040b0bf060`.
The first gate invocation during the executable relink refused to spawn
the child. Its log is retained as `dev-check-launch-race.log` with SHA-256
`2987f5e2b3bf4a15d7bd3a70217e0abe71bcfcd9b902e5abc609e68a1d484750`.
The rerun started after the build and tests finished. Records are in
`.build/phase6-replica-readback-20261207.ChJzQ6/`.

The public `test run mutations:phase-06` started at 17:05:09Z with
operator `4aef719f02919a1739b6551b4d0fef448a7c5c865d5036d0e4464d48a15712a9`
and allocated isolated campaign `517416652773461` on source manifest
`7bc3b60d59b89eb5897e323c5df0b3325cc1b73cd515d711aee0375570cd7440`.
Independent inspection observed the active baseline and disk keeper running
unprivileged with networking disabled. Its SHA-256 is
`921e18659e7c4ea131674eddeb79758125d229641bc1aada9dba69b63aad4d7b`.
The campaign transcript is
`.build/phase6-m09-20261207.YmdA8h/mutations.log`. The catalog's
expected failures and exact cleanup remain pending.

**2026-12-07 17:35Z — Full local composition capacity.** Under exact
settled-scope root leases, six byte-identical node input copies from
Phase 4 and Phase 5 were retired. Each original test scope's typed receipts
and current Docker node, network and volume absence were verified before
and after the hand action. The source bytes and launch-ready bootstrap
input remain available. The hand action raised observed free space from
7,533,469,696 to 9,832,943,616 bytes. Its transcript
`retire-settled-phase4-and-5-node-copies.log` has SHA-256
`772029547248f1512c7a54dcbfd4ca82e4e1d3d2ae7624f7d37428a3a91ebb6c`.
The full catalog run can proceed alongside the already-allocated
mutation campaign above 9.4 GB free with a 256 MiB local cleanup
reservation and independent disk monitoring. The build and focused
suites are mandatory before launch. The full canonical gate has its own
result. This host's LAN-side address is available to bind and test
locally. A separate physical LAN peer is still unobserved.

The combined run started at 17:36:08Z with 9,544,429,568 bytes free.
It selected `run-c215b6f56c4b0103a15a35f17423041b` on the
`b678a6b8a1238d77f6ca6bdf24ed8304235df24feb9ec1abd276c9ef081e48c1`
operator and executable source manifest
`2bbf1953598f64a88a255c40af8ec475158f67ec891c77f2505fa7728ada55b6`.
The kind operation `f11c79c722367cd9c1a243f43cce3f3a` completed
with enforced management NetworkPolicy. The scenario and independent
observers are in `.build/phase6-full-catalog-capacity-20261207.gmwmQI/`.
At 17:38:02Z the public mutation status reported M09a killed by its
designated assertion and M09b baseline building. The full campaign
settlement will use the independent Docker and workspace observer.

**2026-12-07 17:41Z — Remaining local host transport.** The supported
`control services` and application MinIO adapters also share the
source-built bootstrap interpreter in `Infra/BootstrapImageSourceNative.hs`.
Its pinned source and SDK download still used a host subprocess.
The staged native replacement streamed both real archives within their
limits. Independent SHA-256 matched the existing source and SDK pins.
A local TLS observer verified the successful HTTPS redirect and refused
both plaintext and a TLS downgrade before any plaintext request.
It also verified the body ceiling, partial-file removal and HTTP
status failure. The transcripts `fixture.log`, `minio-official-download.log`
and `sdk-official-download.log` have SHA-256 values
`b1a2c9c1d61090e7882abdc93b02c377e1ab2175a49e6e617355f6ff7c177f23`,
`02231b3b23911d152605f518e00b34b838e731a89c8095a895bc6c6ceec4db26`
and `1d438d45ce97b96cab8ce38ba00b39a5ea1010f245dc1437ace0b31ea140cf04`
under `.build/phase6-replica-readback-20261207.ChJzQ6/staged-native-source-download/`.
The unchanged public catalog run is using its separately pinned binary
and chart inputs. Full native bootstrap publication remains to be
qualified through the integrated operator.

**2026-12-07 17:49Z — Live admission and capacity evidence.** The full
catalog run brought up scoped Vault and the retained Authority.
The Fixed 30 request was refused before changing the Kubernetes
namespace inventory or the Authority admission state. The Fixed 1
request proceeded to actual registry, Redis, cert-manager, MetalLB,
Envoy Gateway and PostgreSQL operator readiness. The integrated
application operation is still running.

The canonical gate passed the source linter and stopped at chart lint.
Three local MinIO credential and Gateway-access containers had inline
resource declarations. The staged chart uses values-backed declarations
with the same CPU and memory requests and limits. The retained gate log
has SHA-256 `fd3ef3f4b56425a5f95a62c756a73ce635c9128d94cb65bb9b946131aab27bec`.

The run's disk usage required another three explicit Phase 4 and Phase 5
node-input duplicates and eight original test archives with current
exact removal receipts. All selected roots, dockerd identities,
operation generations and node, network and volume absence were
verified at retirement. The eight originals recorded
`/run/docker.sock`; the first preflight checked `/var/run/docker.sock`
and stopped. The matched socket then confirmed the same daemon ID.
The logs `retire-settled-older-pilot-node-copies.log` and
`retire-receipt-bound-node-copies.log` have SHA-256 values
`ad647cf3424badae02c500b1190d8d9251477333bd63332d7d44256b1454410e`
and `c226f863abce7e067646ddd598060b86f42e55c24e68a2482f4bb1bd4809aa04`.
The remaining receipt-bound archive candidates are recorded in the
same evidence directory before evaluation. Retired artifacts are
duplicates of the preserved node archive and the selected launch input.

**2026-12-07 17:53Z — Live Keycloak and PostgreSQL read-back.** Keycloak
became Ready after the pre-listener startup retries. The scoped TLS
listener returned HTTP 200 for real OIDC discovery with the expected
issuer and token endpoint. An independent SQL connection to the exact
Percona primary read the `prodbox` realm in schema `kc`. Both static PVs
were Bound in `keycloak` with `Retain` policy, and the observer recorded
their UIDs, claims and host paths. The discovery, SQL and storage
transcript SHA-256 values are
`901d68edd789852c7b8a4c5909e0101242b339b9b8fa5a6ecedee2ff28513dc9`,
`fe8edeeb98cc6d3b93cf2d57000254b84bd9eba34b4df7ce4b87db8b937b7703`
and `23fed982e094d534b6c92061e11e662cd2f42d2b028ea783837a607e67350988`.
The first observer query targeted the public schema and is retained
separately. The persistence test still needs data read-back after
recreation.

The shared image cache now serializes archive lookup and publication by
digest across selected local deployments. It retains an archive even when
the image is already present in Docker by its verified digest. The
concurrent-writer fixture observed one publication, refused the other
writer during the lease and reused the exact bytes after release.
`image-cache-fixture.log` has SHA-256
`ecdea0d526e99fd2e9060e0e0ea2dc6af331f97c33d7bffb149cfa9540ba27f5`.
The source lint fixture independently refused new host executable
literals in an ordinary module and an existing compatibility module.
`lint-fixture.log` has SHA-256
`618ba776c2143f86c85143c0ba2a5ed5a79d4882e155665757d9ccb273c7788c`.
The native source acquisition, lint, image-cache lease and shared
`admin services reconcile` path are integrated. Its help fixtures are
generated from the command registry. The immutable ongoing application
run still uses the same earlier build and chart bytes.

Seven further verified node-input duplicates were retired to fund the
run's disk peak. Exact checks and the scope-by-scope artifact identities
are retained in `retire-additional-receipt-bound-node-copies.log` with
SHA-256 `9c3edfedab59c33952ba27f5876da49cfc1e0231e13b68b3bcdef443586d419a`.

**2026-12-07 18:00Z — Full catalog run stopped at writable Pulsar storage.**
The public application command returned 1 when the broker's actual health
endpoint stayed at HTTP 500. The broker could find no writable BookKeeper
server. The bookie observed 4,564,656,128 available bytes and 98.17% used,
crossed the pinned 95% threshold and entered read-only mode. The native
descriptor-based filesystem observer independently read the retained
ledger's 249,792,131,072-byte filesystem and found 4,577,300,480 bytes
available. It takes at least 12,489,606,554 available bytes on this
filesystem for the bookie threshold, plus headroom for the remaining
application and test operations. The shutdown guard retained the original
node, network, volume and `local-platform:operator/cli:1` with cleanup
exit 96. It made no cleanup claim or second attempt. The pending request
can be replayed through the selected local reconcile after the capacity
condition clears.

| Raw record | SHA-256 |
|---|---|
| Public application failure | `918a8cb0fd1d0e688a7733ee07dba8d12b228e9d05e3e9c171e700151262d094` |
| Bookie disk and read-only transitions | `03c1e7ce792dc5dd5d5bd4c02fa81904f569620a9c332ec03193c9887f82e533` |
| Broker ledger refusal | `0f5156b43926df7d2bb352c145963b60f791d41cc54740c8289d141eab570af8` |
| Exact retained-scope cleanup disposition | `a94d3bb8c80e24b6c434ba9d6b9c407939c02be27f2648f000a743d63afc8c3d` |

The [resource contract](../documents/engineering/resource_governance.md#typed-finite-plans)
requires rejecting impossible placement. Local reconcile now observes the
retained Pulsar ledger filesystem and tests the writable threshold before
proposing the selected configuration or admitting application effects.
The previous fixed-replica quota refusal retains the earlier check order.
The observer keeps the BookKeeper read-only protection in force. The
following work still needs real writable storage and the retained replay.

**2026-12-07 18:06Z — Writable storage recovered without changing the
bookie configuration.** Fifteen exact settled test runtime archives were
repacked with byte-for-byte decompression verification, and fifteen
duplicate Vault bootstrap image archives matched the preserved custody
copy before retirement. Each action used the original root lease,
retained removal receipts and independent Docker absence. The two
audit digests are
`eeda6fbc62e2fb0b3ba9ad2dcf2282c3c01d9e9bc4a5a2a2001c4dea47ed32ea`
and `3292669df3db9f9fc487d85278de1d7b69a01b7b67a321b45c799c77304ae85f`.
The final audit observed 15,904,309,248 bytes free. The same deployment's
original BookKeeper, broker and ZooKeeper Pods then reported Ready
without replacing the selected node or changing the pinned threshold.
The exact application operation still requires replay.

The frozen M09 campaign exited 1. M09a compiled and failed only
`services.preserves_data_binding`. M09b's unchanged baseline built
but exited 1 with `TestCrashed`; its mutant did not launch. M09c was
not reached. Mutant disk retirement was reported for M09a and M09b.
The failed baseline's workspace remains for diagnosis. Neither M09b
nor M09c qualifies.

**2026-12-07 18:11Z — M09b baseline failure reproduced.** The same
unmodified assertion passed on the host. An isolated read-only
container with the mutation worker's empty environment reproduced the
actual failure while writing `gateway-tier0.dhall`. The process's
default encoding could not represent the rendered em dash.
The fixture now writes explicit UTF-8, and the production Tier-0 reader
uses explicit UTF-8 for the same file format. The unchanged removal
assertion and mutation site are retained. The failing isolated
transcript has SHA-256
`2d9c959b6b965ba122e13225216333960a5953a1abba90dcf5149aec20f98507`.
The corrected baseline and isolated M09b/M09c campaigns are due.

**2026-12-07 18:12Z — Retained application replay.** The selected
operator passed 118 focused tests and the generated-reference check.
The executable and chart hashes are pinned in
`.build/phase6-full-catalog-replay-20261207.VvYkHa/`.
The replay independently observed over 15.2 GB available on the
original bookie filesystem before invoking the shared
`admin services reconcile` handler. The Pulsar protocol observer
wrote one unique message, read back the exact payload, verified the
same ledger and entry, acknowledged it and read back the exact topic
absent. The producer returned `7:0` and the consumer `7:0:-1` for the
same unpartitioned message. The first observer treated the absent
partition and the explicit unpartitioned marker as different, so it
exited 1 and independently cleaned up its topic. The replay's MinIO
access bootstrap Job subsequently recorded one success and zero
failures. Integrated service and fixed-replica checks remain in progress.

**2026-12-07 18:16Z — Replay exposed two independent boundaries.** The
public reconcile reached all chart effects, then retained
`local-platform:operator/cli:1` when the Pulsar readiness read-back
failed. Available disk fell from 15,230,631,936 to 11,778,842,624
bytes during application delivery and the overlapping local build.
The bookie crossed its threshold again at 18:13:12Z. An immediate
invocation of the guarded shared reconcile then refused the low
ledger headroom before effects, with the namespace inventory unchanged.
The MinIO application NetworkPolicy admitted the Gateway's health
request. The Percona operator could read Registry health but its
request to the same MinIO Service timed out under the deny policy.

The reachable Keycloak realm still had unusable application credentials.
The exact init container selected the consumer name `keycloak-runtime`
as its Vault role. Vault refused the login with HTTP 400 and each of
the five credential reads with HTTP 403. Shell assignment through
`export` and argument substitution allowed the startup to appear
successful with empty fields. The local chart now resolves the actual
role from the Vault consumer inventory and requires a successful,
nonempty login and all five required fields before startup. The
original test realm was imported using the earlier broken input, so
its readiness and TLS discovery do not qualify authenticated behavior.
The selected test's preserved application and cleanup results remain
separate from the correction.

**2026-12-07 18:24Z — Isolated baseline and fixture settlement.** The
unchanged M09b assertion passed under the original container restrictions
after explicit UTF-8 encoding was added. Independent inspection of the
original daemon found all 13 recorded campaign containers and both exact
scratch volumes absent. The M09a workspace and output were retired, and
M09b's diagnostic workspace and output remain. M09b and M09c still need
actual mutant execution and assertion evidence.

Fifteen completed test runtime-context binaries matched the binaries in
their retained image archives before their local staging copies were
archived. The audit records the exact file and operation identities and
14,429,646,848 available bytes after this work, up from 11,865,079,808.
The terminated mutation campaign's duplicate package index also matched
the retained compressed copy after decompression. The old uncompressed
copy was retired and the subsequent observation recorded 15,456,788,480
available bytes. The evidence is `archive-receipt-bound-runtime-contexts.log`
and `archive-settled-m09-index.log` under
`.build/phase6-replica-readback-20261207.ChJzQ6/`. These hand actions supply
validation headroom only.

**2026-12-07 18:31Z — Keycloak rollout and independent object read.** The
corrected Vault role passed 118 focused tests and the generated-reference
check. The retained replay began with 15,640,674,304 bytes available on
the exact bookie filesystem. The Keycloak Deployment observed generation
2 and projected role `keycloak`. Its replacement Pod remained
unschedulable on the single kind node. The scheduler named required Pod
anti-affinity, and the exact namespace quota had capacity for the Pod.
The local chart projection now disables required anti-affinity, following
the single-node API and VS Code projection in `Lib/ChartPlatform.hs`.
The same Helm chart rendered the expected required rule with its default
and no rule using the local projection. This failure is separate from
the earlier disk and Vault credential causes. The replay remains under
its original 420-second Helm deadline and retained Authority operation.

An independent application MinIO read matched the Gateway's actual
receipt ETag to the stored object, read back 501 bytes and received HTTP
403 for the same unsigned read. The MinIO Pod, bound PVC and static PV
were read independently under the original selected kubeconfig. The PV
read back `/var/lib/prodbox/application-minio` and the exact claim UID.
The first two observer attempts failed in the observer's credential
framing and HTTP helper call and were preserved separately. The successful
transcript has SHA-256
`3fcf7ca0ae769ce22cfc7c913c1df6d3df43efaf95d77811e2a38bab62d32da6`.
The observations are under
`.build/phase6-full-catalog-keycloak-replay-20261207.OxvBFH/`. Object
recreation and the integrated authenticated run remain open.

The selected PostgreSQL primary returned the exact Keycloak realm from
`kc.realm`. It wrote and independently read the exact temporary fixture
inside a transaction, then rolled back and verified its absence. The
same primary Pod UID was observed after the transaction. The initial
observer queried the default schema and exited before any fixture write.
`independent-sql-transaction.log` records the corrected transaction and
`independent-sql-claims.json` records the retained data and repository
claims. Node recreation still needs an independently observed committed
fixture and its scoped retirement.

**2026-12-07 18:34Z — Campaign review before retry.** The retained
Keycloak upgrade reached its Helm deadline and returned primary status 1.
Authority retained `local-platform:operator/cli:1` and the same node,
network, and retained data remain available for recovery. The script
recorded cleanup 96 while the operation is pending. The stored Helm
failure has SHA-256
`4101f10313f8e2d34c113edc61b513cdd21a2832643e2761a1d3238383b08c2f`.
Across the three attempts, observed failure classes were ledger storage
pressure, Vault materialization, and single-node replacement scheduling.
The bookie stayed Ready during the scheduling failure. Registry and
application MinIO were independently reachable, and the SQL and object
observations above used the same retained node. The next invocation
replays that exact operation after the local chart correction and renewed
disk observation. Authentication acceptance requires a fresh correctly
initialized realm if the retained realm cannot accept its scoped
credentials. These are local validation campaigns with zero AWS spend.

Six old test Vault image copies matched the retained custody archive
and prior recorded cleanup. The exact root leases and removal receipts
and independent daemon observations verified the owners and their absence
before and after the duplicate copies were retired. The action recorded
18,532,982,784 available bytes. With both Keycloak fixes applied, the new
operator passed 161 focused tests, pinned formatting and the generated
reference check. The pending operation replay started with 18,276,438,016
bytes available on the exact bookie filesystem. The hand action and
validation are recorded separately in
`.build/phase6-replica-readback-20261207.ChJzQ6/retire-additional-settled-vault-image-copies.log`
and `.build/phase6-full-catalog-rollout-replay-20261207.iTKeDZ/`.

**2026-12-07 18:38Z — Existing Pod affinity and edge observations.** The
new Keycloak Pod's affinity was absent. The scheduler still refused it
because the old Ready Pod's required rule matched the incoming Pod.
`keycloak-rollout-scheduler.log` identifies the exact replacement Pod and
the existing-Pod constraint. This refines the replacement scheduling
failure class. The local projection now uses zero surge and one allowed
unavailable replica to replace the singleton serially. The chart render
and Kubernetes server dry-run confirmed these exact values. The chart's
default rendering continues to use its existing strategy default.

Four bounded runs made 96 HTTPS requests at concurrency four through the
host's selected LAN address. Discovery, JWKS, unauthenticated refusals,
and the two scoped authorization redirects passed. The slowest sampled
request was 0.094 seconds. The selected Gateway container retained its
Pod UID and zero restarts across the window. Its observed cgroup limit
was 750 mCPU, with no additional CPU throttling or memory events during
these samples. This is a bounded host-side observation of that traffic.
Authenticated application load, a separate LAN peer, and the combined
worker load remain due.

**2026-12-07 18:46Z — Serialized replacement and Keycloak ownership.** The
retained replay observed Keycloak Deployment generation 4 with zero
surge and one unavailable replica allowed. Both predecessor Pods exited.
The only replacement Pod was scheduled on the selected node, completed
its Vault init with role `keycloak`, and reached Ready. The selected
bookie filesystem stayed writable. The public full-catalog operation
is still running. Evidence is under
`.build/phase6-full-catalog-serialized-replay-20261207.KUufrP/`.

The local reconciler now uses the scoped Helm Keycloak projection for
all admitted local Keycloak work. The old development Deployment,
private host password generator and unused parallel Keycloak policy
renderer were removed. The selected-spec decoder already requires the
registry reservation that binds the kind ingress plan
(`Config/LocalPlatformSpec.hs` and `Control/PlatformReconcile.hs`).
The catalog also requires Envoy Gateway and the PostgreSQL operator for
Keycloak. The replacement retains the same PostgreSQL volumes and
operator-generated database Secret. Existing fixture data and original
installation recovery paths stay under their original ownership.
Build and replacement validation are due before closing any part of L12.

**2026-12-07 18:49Z — Pod termination and retained realm.** The public
replay retained `local-platform:operator/cli:1` after the final websocket
Pod read-back observed a Running Pod without readiness. Kubernetes
recorded the previous Pod being stopped at 18:46:14Z. The Deployment and
its two ReplicaSets later showed one Ready replacement and zero remaining
replicas under the previous ReplicaSet. The new read-back polls a valid
transitional Pod list for up to 60 seconds. It checks the same selected
scope and namespace UID and requires all active Pods to be Ready and
non-terminating at settlement. Decode, transport, and identity failures
remain immediate refusals. The focused regression exercises the old and
replacement Pods in the same observation and checks missing and duplicate
identities.

The corrected Keycloak Pod exposed all scoped credential fields to the
observer and the retained realm returned HTTP 401 for the real API
password grant. The original import used empty values. A fresh test
deployment is needed to exercise the corrected realm import. The original
scope stays bound to its pending operation for replay and exact cleanup.
No database or realm values were rewritten by the observer.

The predecessor ReplicaSet subsequently reported zero desired and actual
replicas, and Kubernetes read back one Ready replacement. The original
operator binary and unchanged chart inputs are being replayed against the
same operation and workloads. Reusing that image digest avoids another
replacement rollout during recovery. The Pod-wait change will receive
separate validation on a build that includes it.

**2026-12-07 18:54Z — A06-07 fixed replicas and exact cleanup verified.**
The retained replay settled `local-platform:operator/cli:1`. All 13
selected components reported Ready. Kubernetes read back one requested,
current, updated, Ready and available replica for each of API and
websocket. Public `reconcile --target local` then settled
`local-platform:operator/cli:2`. Independent reads confirmed two of each
count at the controller's observed generation, with the original
Deployment UIDs. No HPA targeted either Deployment at either count.
The earlier live over-budget refusal and invalid local scale controls
cover pre-effect rejection. The host-side edge probe passed again.

The original realm still refused the password grant, which left the
overall application run at status 1. Supported `control delete --yes`
and independent cleanup both exited zero. The original daemon confirmed
absence of the exact original kind node, network, and `/var` volume.
The deployment root inode and prior failure records were retained.
Evidence is under
`.build/phase6-full-catalog-settled-pods-replay-20261207.vnDc1d/`.
This settles the fixed-replica acceptance scope. The authenticated
application acceptance remains open.

**2026-12-07 18:58Z — Fresh authenticated catalog and canonical gate.**
The follow-up binary SHA-256 is
`f09fa9c2a27def3218af224d1f13306d87f5527e50da196cd388ccb25f7a0620`.
It passed 160 focused tests, including termination read-back, pinned
formatting and HLint, and the generated-reference check. The previous
canonical gate reached its test build and failed after a source change
made the unit test newer than the already built library. The fresh
catalog and the replacement canonical gate started on the tested binary
and recorded source identities separately. The fresh setup started with
26,028,822,528 available bytes. It reserves cleanup headroom and uses a
new selected kind identity, new database import, and scoped Vault
credentials. The campaigns are under
`.build/phase6-fresh-authenticated-catalog-20261207.siUow6/` and
`.build/phase6-canonical-pod-settlement-20261207.6ALBvC/`.

**2026-12-07 19:04Z — Fresh setup refusal and corrected executable custody.**
The first fresh scope stopped before deploying management services. Its
kind operation `4335553f4e03d4f21570531ccc328e90` recorded
`FamilyParentKernelUnconfirmed` and `FamilyInputChanged`. During that
operation the mutation launcher added a hard link to the live executable.
The executable's link count changed to two and its change time advanced
at 19:00:42Z. Both values participate in the held executable identity in
`Subprocess/HostControllerInputs.hs`. The operator bytes matched the
pinned digest. The test harness changed the file identity and the
controller failed closed.

Public cleanup returned zero. Independent observation of the exact
recorded node, network and `/var` volume found them absent on the original
daemon and confirmed root inode `2050:4485900`. The failure, cleanup and
file metadata are preserved in the first fresh scope's `full-catalog`
evidence. A new fresh trial starts with a byte-identical executable on
its own one-link inode. The launcher checks that inode's metadata before
and after the run. The starting free space is 23,685,664,768 bytes and the
retry evidence is under
`.build/phase6-fresh-authenticated-catalog-retry-20261207.JYZMLz/`.
The isolated M09b campaign began after the first fresh runtime settled,
with campaign ID `524411674685007`.

**2026-12-07 19:12Z — Corrected kind setup and validation headroom.** The
retry settled kind operation `eec7b173e146dc1465947545e536a767`. Its
receipt recorded `FamilyWorkerConfirmed`, `FamilyParentComplete`,
`FamilyInputComplete` and `FamilyPostLeaseComplete`. The selected API
answered `ok` and the management, initial Broker and Authority steps
advanced on the new node. The executable metadata matched its starting
observation during setup.

Three settled test scopes supplied byte-identical duplicate Vault image
archives and two earlier catalog scopes supplied duplicates of the held
node archive. Under their original root leases, recorded 204 removals
and independent same-daemon absence bracketed each hand action. The
custody copies, data roots and original records remained available.
The Vault archive hand action recorded 18,386,518,016 before and
19,845,193,728 bytes after, and SHA-256
`32af3323a2597d55733e454eb934a7f2258c761a402d883a8cdbe10ca7090506`.
The node archive hand action recorded 19,845,750,784 before and
20,612,243,456 bytes after, and SHA-256
`e93a85e2a987075fc8b6709de041ac365ac37f5c5862ccae11f7a92e8295b324`.
Both logs are under `.build/phase6-replica-readback-20261207.ChJzQ6/`.

**2026-12-07 19:26Z — Fresh realm exposed unresolved credentials.** The
fresh catalog confirmed both fixed-replica operations and passed the
edge checks. The Vault init completed with role `keycloak`, and Keycloak
reported a successful first realm import. Live API and websocket token
grants both returned HTTP 401 `unauthorized_client`. The PostgreSQL
observer confirmed the expected enabled clients and grant flags. All
three client-secret fields contained unresolved placeholder markers.
Keycloak logged `invalid_client_credentials`. The observer recorded
only errors, marker presence and lengths.

The pinned 26.0.0 JSON parser uses `SystemEnvProperties`, which reads
environment variables for names prefixed with `env.`. The chart now
uses that prefix for the three clients, demo-user password and SMTP
fields. A network-isolated test ran the actual packaged Java resolver.
The bare marker stayed literal and the `env.` marker resolved to the
exact synthetic value. Helm independently rendered the expected four
markers with SMTP disabled and eleven with SMTP enabled. The source
and isolated proof are under the Keycloak placeholder regression
evidence directory. [Pinned parser](https://raw.githubusercontent.com/keycloak/keycloak/26.0.0/core/src/main/java/org/keycloak/util/SystemPropertiesJsonParserFactory.java)
[Pinned resolver](https://raw.githubusercontent.com/keycloak/keycloak/26.0.0/common/src/main/java/org/keycloak/common/util/SystemEnvProperties.java)

The fresh application's primary result remains 1. Public control cleanup
and independent exact absence both returned zero. The third fresh
trial first exercises token grants with Keycloak and its declared
dependencies, then expands the selected application catalog. All earlier
failures and exact retention evidence remain available.

**2026-12-07 19:27Z — Third fresh trial and exact fixture maintenance.**
The corrected chart passed the canonical chart lint and generated
reference check. The trial started with 23,811,641,344 free bytes and a
dedicated executable inode. Its source, template and observer digests
are under `.build/phase6-fresh-keycloak-environment-20261207.aqoR53/`.
Expansion to the full catalog is conditional on the actual grants and
the remaining writable-ledger budget.

The completed candidate binaries were archived and verified against
their exact SHA-256 values. Two older scoped Vault duplicates and the
settled fresh trial's duplicate node and Vault archives were retired
under their original root and daemon bindings. An exact stale Docker
runtime tag was retired after checking every layer of its retained
archive and confirming no consumer. The binary archive and tag records
have SHA-256
`cbfa9ed120be011b42b76ed8633784b77559d5f4ed7cb7d73cede34e67d6573f`
and `8f00f287006b056659c3879c557d260d87f83560decbf2c6dcf5b6397934ee5f`.
The fresh trial's two duplicate-archive actions recorded a change from
22,942,232,576 to 23,811,764,224 available bytes. The receipts are under
`.build/phase6-replica-readback-20261207.ChJzQ6/`.

**2026-12-07 19:29Z — Namespace governance ordering.** The shared local
component reconciler now applies the namespace, ResourceQuota and
LimitRange before workload effects. It waits for the selected quota to
report its Pod limit before starting the component. API and websocket
previously applied these resources early in their individual handlers.
The other handlers applied them after deployment. The common path now
uses the same catalog and quota model for every selected component.
Build and live pre-effect observations are due. The ongoing authentication
trial uses its earlier frozen executable and chart inputs.

**2026-12-07 19:32Z — M09b killed by the designated assertion.** The
isolated baseline passed. The compiled mutant failed only
`services.deleted_selection_stays_absent`. The public case returned zero
and the independent observer confirmed all eight exact worker containers
and its scratch volume absent. The successful workspace was retired.
Campaign `524411674685007` bound source manifest
`c118e754a1b986e79c3cf28b0c2a4bca8c20115045c392ad5cf18337e53b12c8`.
The case receipt SHA-256 is
`42005fb00a6da0efb5bb6dfbf36015c59aa84806117491022ed68016526df2c3`.
M09c then started as campaign `526199640853208` under
`.build/phase6-m09-retry-20261207.O7Gd50/`. The earlier M09b baseline
failure remains in its original campaign evidence.

**2026-12-07 19:39Z — Management probe and canonical regressions.** The
third fresh scope completed kind operation
`5c8d28c334df0852adf200b1577fb3cf`, then stopped before creating any
secret. The management check could not establish both baseline TCP
observations. The supported cleanup and exact independent absence also
passed. The executable inode and metadata matched their initial record.
The probe server now requires an actual TCP listener before its Pod
becomes Ready. Probe outcomes distinguish observed refusals from failed
client launch, completion or log observation. The client Pod deadline
allows startup separately from the original socket observation window.

The earlier canonical gate completed its warning-clean build and ran
10,413 unit tests. Its six failures covered the scoped containerd
restart exception, shared services reconcile alias, two stale mutation
binding tables, and old chart assumptions about Keycloak credentials
and management versus application MinIO. The corrected assertions
preserve their original checks at the current boundaries. Current
mutation tables and pins were recomputed from unique unchanged patch
sites. Rebindings still require the applicable isolated execution.
The full gate remains open.

**2026-12-07 19:45Z — Fresh-run failure class review.** The three
fresh scopes stopped at different boundaries. The first refused a
changed executable inode after a hardlink was added during the run.
The second installed all components and settled both replica
operations, then failed authentication because the Realm import
stored unresolved client-secret markers. The third completed kind
but could not establish the management TCP baseline. Supported cleanup
settled all three scopes. Nearby successful runs independently
observed both the management and full-catalog paths on this host.
The next scope holds the executable inode fixed, qualifies the real
Keycloak grants before installing the rest of the catalog, and gates
the network check on a listening server while preserving the socket
refusal control. No AWS resources were used in these runs.

The third scope's validation executable was an exact duplicate of a
settled, retained copy with SHA-256
`f09fa9c2a27def3218af224d1f13306d87f5527e50da196cd388ccb25f7a0620`.
The hand action retired only inode `2050:3416727` after confirming the
scope's terminal cleanup and verifying the retained copy at inode
`2050:3936201`. Free bytes rose from 23,551,807,488 to 23,772,319,744.
Both digests, paths, and the independent file postcondition are in
`.build/phase6-fresh-keycloak-environment-20261207.aqoR53/duplicate-validation-operator-retired.log`.

**2026-12-07 19:57Z — Focused checks and management gate.** The
warning-as-error executable and unit-suite build completed. All 475
focused checks passed, including the six previously failing gate
groups, and the public documentation and chart checks passed.
The frozen executable SHA-256 is
`b22841841242e2c0c5f3810b97e164bdb9184eb45771008d8c657d638cfd58f9`
from executable source manifest
`d4423f94a88bd2afa8b0b6cf4fb635e7f62a3b1309d936efb918e4f4a045b701`.
The fresh local scope completed kind operation
`4bccd24ef51e9fe663d381068dd16df4`. The management gate observed
both allowed and refused sockets before handling secrets, then
completed Vault, MinIO, Broker and Authority preparation. The
Keycloak dependency slice and the canonical gate are still running.
The dated evidence is under
`.build/phase6-canonical-regressions-20261207.5fikAV/`,
`.build/phase6-fresh-keycloak-final-20261207.t6jQeT/`, and
`.build/phase6-canonical-fresh-keycloak-20261207.T44of5/`.

**2026-12-07 20:07Z — Reproduced the actual Keycloak import failure.**
The fourth fresh scope passed management and settled the Keycloak
dependency slice as `local-platform:operator/cli:1`. Both the primary
and the live Keycloak grant observer returned 1. Supported control
cleanup and independent exact absence returned zero. The standalone
Java resolver used earlier did not exercise Keycloak's startup import
provider.

In the pinned Keycloak 26.0.0 image, the network-isolated fixture
reproduced the real HTTP 401 for `realm.json` with the same startup
command and sourced environment. Changing the file to
`prodbox-realm.json` selected the directory provider. Both API and
websocket grants returned HTTP 200 with tokens. A separate fixture
showed that the directory provider expands bare environment references
and that `env.` references still returned HTTP 401. Independent exact
container absence passed. The observations and cleanup are under
`.build/phase6-keycloak-realm-name-offline-20261207.gh9Fp7/` and the
preceding provider comparison is under the directory identified by
`.build/phase6-keycloak-real-import-offline-current.path`. The chart
now renders the realm-specific filename and rollout checksum. A live
fresh grant and retained-realm recovery remain to be qualified.
[Pinned directory importer](https://raw.githubusercontent.com/keycloak/keycloak/26.0.0/model/storage-services/src/main/java/org/keycloak/exportimport/dir/DirImportProvider.java)
[Pinned environment expansion](https://raw.githubusercontent.com/keycloak/keycloak/26.0.0/model/storage-services/src/main/java/org/keycloak/exportimport/AbstractFileBasedImportProvider.java)

The M09c replay with the older operator completed its unchanged
baseline, then refused the changed source preimage. It supplies no
mutation kill. The independent observer confirmed the five exact
workers and scratch volume absent and retained the failed workspace
and receipt. The duplicate dependency index was retired after its
retained compressed copy produced the same SHA-256. The replay with
the rebound operator is campaign `528179841891172`.

**2026-12-07 20:17Z — Scoped service diagnostics.** The status and logs
commands now share the selected local Kubernetes read path. On the
current platform projection, it holds the kind scope lease, verifies
the exact runtime node and Kubernetes CA through the same interpreter
as reconciliation, and gives the observer a sealed credential
snapshot. It discards partial observations if the lease cannot be
confirmed. The earlier projection uses the existing validated
credential snapshot. This addresses the diagnostic part of B022.
Wrong-scope and positive runtime checks remain open. [Service
handlers](../src/Prodbox/App.hs) [Local platform scope
binding](../src/Prodbox/Control/PlatformReconcile.hs)

**2026-12-07 20:24Z — Live Keycloak grants succeeded.** The original
public kind operation `e5686dfa7c9fe5cb7b2e4489657162fe` and local
application operation `local-platform:operator/cli:1` settled on
`run-9d282f2027224bb3e325d09733ff2fac`. The independent HTTPS observer
verified the selected CA, received both client tokens, and checked each
issuer, audience, expiry and demo-user claim. Its receipt SHA-256 is
`2592f488174deb91c8eb594e0773b65144a09c50682107fab2cb61c36029a1df`.
The executable metadata matched before and after the run.

Full-catalog expansion did not start. At its admission boundary this
filesystem had 13,131,636,736 available bytes, below the campaign's
16,200,000,000 byte floor. Primary was 1. Supported control removal and
independent absence were both 0 and the host root stayed bound.
The run's Broker passphrase was held only for the original test
process. The next composition needs its own supported test custody and
starts after the concurrent validation work releases its disk usage.
The run is in `.build/phase6-live-directory-import-20261207.rXu6kQ/`.

The canonical gate's unit suite passed all 10,413 tests in 812.27
seconds and the command exited zero. The executable source surface
changed between launch and the final record as the chart and diagnostic
fixes landed. The gate log SHA-256 is
`262c5f51d195576026bc6813e80314e7b1696879351ca3632e70c5f82e3b4441`.
A final canonical gate on one current source surface is still required.

**2026-12-07 20:33Z — Redis dependency retirement.** The authored
selection alone cannot establish that websocket consumers are gone.
Redis removal now observes the selected websocket controller and Pods
before admission and again before applying a retained removal request.
A running controller, residual Pods, or a changed or unavailable
namespace preserves Redis. The positive staged-removal and
stale-selection runtime checks remain open. [Dependency contract](../documents/engineering/platform_and_services.md#readiness-and-desired-state-mutation)

**2026-12-07 20:38Z — M09c killed and quiet catalog replay started.**
Campaign `528179841891172` compiled the rebound dependency mutant.
The unchanged selection failed only `services.requires_dependencies`.
The public exit was zero, eight exact worker identities and the
scratch volume were independently absent, and the workspace was
retired. The receipt SHA-256 is
`05e6919090515ddf067520e97745172560ed51b43afeeff5a64cba03ace930fc`.
The retained dependency archive matched the old input byte for byte.
Retiring its exact duplicate moved available space from 23,799,836,672
to 24,827,981,824 bytes. The mutation command, absence and hand-action
records are in the run identified by `.build/phase6-m09-current.path`.

The scoped diagnostic executable built with warnings treated as errors
and passed the documentation and chart checks. The next live catalog
scope started with 24,827,961,344 bytes free after both validation
campaigns settled. Its owned fixture now includes the three retained
stores and independent application and diagnostic observers. Record
actual outcomes under the run identified by
`.build/phase6-quiet-catalog-recreation-current.path`.

The websocket removal path uses the same desired-state publisher and
Authority journal as Redis. It admits the exact workload, ingress and
authorization resource identities, including the specific cross-namespace
grants, and uses UID preconditions for Kubernetes deletion. Runtime
qualification and the generated references for the wider command are
still open.

**2026-12-07 20:45Z — Verified archive maintenance.** Under the original
scope leases, compressed 11 exact settled runtime archives and verified
their reconstructed bytes before retiring the original copies. The recorded
node, network and volume observations still showed independent absence.
Available bytes rose from 20,246,573,056 to 22,471,643,136. On settled run
`run-9d282f2027224bb3e325d09733ff2fac`, retired the two byte-identical
node and Vault archive copies under operation
`e5686dfa7c9fe5cb7b2e4489657162fe`. Their retained inputs were verified
before retirement. The two actions moved available bytes from
22,579,613,696 to 22,902,992,896 and from 23,262,896,128 to 23,749,201,920.
These are hand actions after terminal observation. The logs under
`.build/phase6-replica-readback-20261207.ChJzQ6/` are
`archive-remaining-settled-runtime-var.log`
(`3e5e7f54f797e240c644d7cadee8ec26f939ade463c1b5160ea1b4ee16127d7e`),
`retire-directory-import-settled-node-copy.log`
(`e37f7db7039680a2241656689824501eb63307c4564db34eec906c2120164034`) and
`retire-directory-import-settled-vault-copy.log`
(`ae9c51685f5666c78aba21277b80105932498be401a6b87939d6b2b054708067`).

**2026-12-07 — Validation disk maintenance.** Retired the registry follow-up's
exact duplicate node archive under the original root lease after verifying
the archive digest, 204 removal receipts, root and daemon identities, and
independent absence. The preserved archive remains available. Free bytes
rose from 5,212,872,704 to 5,596,119,040. Four earlier operator binaries
were archived at their recorded locations and verified by decompressed
SHA-256. Free bytes moved from 5,595,774,976 to 6,475,378,688 during the
overlapping build. Retired the four exact stale runtime tags for
`0125a228ff2e`, `003cc79dcb03` and `58749a1e9eaf`. Each scope's
retained runtime archive matched the image identity and every listed layer
digest. The first absence check needed to ignore Docker's leading blank
line. The follow-up confirmed all four tag absences. Free bytes during
the tag work moved from 6,235,144,192 to 7,099,744,256.
The hand-action records are under `.build/phase6-replica-readback-20261207.ChJzQ6/`:
`retire-verified-node-copy.log` (`383b9dc83fb267346a2f8b0973a821adb6c09b13309d30585200412ee4eac7c9`),
`archived-settled-operators.log` (`c7ec9e7f6677700aae791a039c914303586f5870312666c373face9644ace478`),
`retired-runtime-tags.log` (`8eb7f3b3691e334125b8d1558546ca560cb8e8377536cd6d46f81f257bfd3195`)
and `retired-runtime-tags-followup.log` (`e69eb85b498756978e94d2e062143ad962886a26752d398cc7fdde765b55ef22`).

**2026-12-07 20:50Z — Keycloak token confirmation and catalog capacity.**
The fresh test deployment `run-f46e06694533b83563c863628be17a9f` on
operator `761301fbe7b03e331221ad5784168c638c318a6ff00ab869d4fc2a9d7ff2ba2b`
settled application operation `local-platform:operator/cli:1`. The
independent HTTPS observer again verified both application token grants.
The full expansion stopped with 14,700,310,528 bytes free against the
16,200,000,000-byte preflight. Primary exited 1. Supported cleanup and
independent exact runtime absence both exited 0. The grant and absence
transcript digests are
`2592f488174deb91c8eb594e0773b65144a09c50682107fab2cb61c36029a1df`
and `a06f9645146cdf1c033f93db507537ce3583edc5a6f15ea7df8ffd41c5e83ec8`
under `.build/phase6-quiet-catalog-recreation-20261207.91zO4v/full-catalog/`.
The combined protocol and recreation observations remain open.

During that replay, the exact stale runtime tags `phase2-f09fa9c2a27d`
at loopback port 57053 and `phase2-b22841841242` at loopback port 30080
were retired for the two prior test scopes after independent node,
network and volume absence and validation of every blob in their retained
runtime archives. Both image-reference absence checks passed. Available
space during the hand action moved from 14,392,414,208 to 15,257,456,640
bytes. The action transcript
`.build/phase6-replica-readback-20261207.ChJzQ6/retire-terminal-authenticated-tags.log`
has SHA-256 `9a8d4116fd527ccfdbb970ec2425c96036a490387497d3df3899116304a28a87`.

**2026-12-07 21:03Z — Native scenario and scoped test cleanup.** The
local scenario now binds each Kubernetes observation to the retained
kind lease, exact node and sealed kubeconfig. It probes the selected
cert-manager CA and IP SAN, verifies real token audience refusal and
reads the Redis-backed session under a four-client authenticated load.
The storage observers use native signed MinIO and Pulsar clients,
transactional SQL, exact topic/object cleanup, static volume/claim
read-back and physical directory identity across recreation. The
port-forward observers require kubectl's matching startup acknowledgement
before using the selected loopback endpoint. The compiled scenario
core passed the warning-as-error build. Public dispatch and live proof
of the whole workflow are still in progress. [Runner](../src/Prodbox/Test/Phase06Runner.hs),
[storage observations](../src/Prodbox/Test/Phase06Persistence.hs),
[storage bindings](../src/Prodbox/Test/Phase06Volumes.hs).

The public management image build now brackets its generated Docker
inputs under the selected root and retires those copies when Docker
settles. The retained recovery archive stays at its existing coordinate.
This reduces the temporary build footprint cost across fresh test
deployments. [Build ownership](../src/Prodbox/Control/BrokerDeploy.hs).

The successful cleanup of `run-f46e06694533b83563c863628be17a9f`
and the exact original root/daemon and 204 receipts allowed the following
hand actions under operation `09d5024e5b94eaf4db0717a132887d3d`.
The node and Vault archive duplicates were removed after byte-identical
retained copies were verified. The runtime archive was compressed and
its reconstructed bytes were verified before the original was removed.
The measured before/after available-byte pairs were 22,105,169,920 /
22,488,412,160, 22,267,760,640 / 22,754,045,952 and 22,754,041,856 /
23,002,267,648. The outputs under
`.build/phase6-replica-readback-20261207.ChJzQ6/` are
`quiet-settled-node-copy.log` (`0fd73730aa7b6fe006b1ae4537ad52b0de7a8d9eb9cdc123961f9f17f60c33f2`),
`quiet-settled-vault-copy.log` (`328086a0db5291044adbfedfd2af383d45bd1cf5a1cf2b0f10d6d43731ccb379`)
and `quiet-settled-runtime.log` (`65841e79a9b1b43b8efc0e2a30cc6cf89be3018d888da9cc07c32c99061e154e`).

**2026-12-07 21:07Z — Scoped dependency refusal and settled cleanup.**
Disposable scope `run-b5eabb1543a7a763e001b4863f8ff30e` on operator
`4bca2be58cfd16c505881e3ee064d37d6fadf7e13b208fa03fa474ee1f1051a8`
reconciled Redis and websocket. The observer recorded all ten resource
UIDs and both live Keycloak grants. The supported Redis removal rejected
the selected websocket dependency as
`SelectionMissingDependency PlatformWebsocket [PlatformRedis]`. The
validation script expected lowercase text and stopped before the stale
selection and staged deletion checks. Primary exited 1. Supported
cleanup and exact runtime absence both exited 0, including the original
root inode check. The independent absence, refusal and pre-effect
resource transcript digests are
`6ce49e89b7b8b35352d4ebf56e0e0fb77c6c05d8d4e92813ddeb98d9741a0d27`,
`bc8405d02aa114edcf12a5bbeb71b4d50fc1de155f82fc8022786c2de92527a9`
and `c20373b09b2b0c3f97b0b12b22f9cbf884bfc49bd560d5c0c96e6a552ff18173`
under `.build/phase6-live-websocket-dependency-20261207.xIxbpU/`.
The corrected assertion matches the typed error. A06-04 remains open.

For that settled scope, the exact duplicate node and Vault archives
were verified against retained copies. The generated runtime archive
was compressed and round-trip verified. Under the original root lease
and lifecycle operation `6fa526c3cfe69f85ef2fae853578fe26`, independent
checks still showed exact node, network and volume absence. The available
bytes moved from 19,524,411,392 to 19,907,657,728, from 19,907,620,864
to 20,393,926,656, and from 20,393,922,560 to 20,642,263,040. The hand
action logs under `.build/phase6-replica-readback-20261207.ChJzQ6` are
`websocket-settled-node-copy.log` (`b317a57c49d13113eb7d561487e6565ecf44bd13ec0edcb6f80691e898169de1`),
`websocket-settled-vault-copy.log` (`3302e5c073ec44624cba2af6e4b18a30063358f9387295b3ee3172452bf4fb55`),
and `websocket-settled-runtime.log` (`1a0bc68fdf03f3a6ccd39f9a93d984ce319733803c1782d4f24414ce45433ac1`).
The bounded retry started at 20,642,205,696 bytes. It uses the same
verified operator inode and chart bytes and a new owned scope.

**2026-12-07 21:13Z — Public Phase 6 scenario entrypoint.**
`prodbox --config <test-root>/config/prodbox.dhall test run phase-06`
now dispatches to the native catalog, authenticated load and retained
storage observers. It requests the test Vault operator password via
the existing input path before starting, so the operator can recover
an interrupted deployment. Existing or unobservable test deployments
are refused at scenario admission. Build
`7521fd327a3cb218f624c19bcfbeda9a066dc933aa9edbdbc92ae1546ea6951f`
passed the warning-as-error build, generated-reference and chart checks,
and both focused CLI cases for the registered inventory and configuration
isolation. The evidence is under
`.build/phase6-native-runner-build-20261207.pCFnP9/`. The installed
runner still needs real end-to-end validation. Browser OIDC, the full
combined worker envelope and separate LAN-peer acceptance remain open.

The no-password invocation used a fresh authored full-catalog specification
and exited 2. The root manifest of path identities, sizes and modes was
unchanged. The same Docker daemon independently reported the exact node
and network names absent. The command and runtime absence transcript
digests are `1f496f6f932af84b77ba00e860a19aaac0bcca12bdb3c736ed02257d8712d3a9`
and `cd7743e4132ebb37c766f638da7daec0408b90146db6f709076d9b06ef87fcf6`
under `.build/phase6-native-password-boundary-20261207.dO1mmO/full-catalog/`.
The first whole-repository gate for this candidate caught four nested-case
style violations. The extracted helpers passed the pinned formatter,
HLint and warning-as-error build, then the canonical gate was relaunched.

**2026-12-07 21:26Z — Live component retirement and repeat reconcile.**
The new scope `run-47525736b5c62b779ef9b915b60b4f53` tested both Redis
dependency guards. Authored dependency validation refused removal first.
With websocket temporarily absent from the owned selected file, the
live Deployment guard independently refused Redis removal. The read-back
confirmed all ten original websocket resource UIDs and the Redis Deployment
UID were still present. After restoring the original authored selection,
public websocket removal settled `local-platform:operator/cli:2` and
Redis removal settled `local-platform:operator/cli:3`. The independent
observer confirmed all ten released objects and websocket Pods absent
and checked that ordinary reconcile `local-platform:operator/cli:4`
left both components absent. The five namespace UIDs were unchanged.
Management services remained ready and the same Authority answered
before and after the removals. The scope had no admitted AWS operation,
so the pending-cloud adverse case remains open.

Primary, supported control cleanup and independent exact runtime absence
all exited 0 under kind operation `036901a7debc031aea7e79cf0c48d808`.
The absence transcript SHA-256 is
`6ab73ec88fb2569d3e1532623559265121655a84ab3f926b5278d3cbb5ce62a7`.
The repeat-reconcile websocket absence transcript SHA-256 is
`9b01eebfd09b15099d636579e9dea0bee27e70d50bc986101b4d535f8ad0c5b1`.
The command and observation evidence is under
`.build/phase6-live-websocket-dependency-retry-20261207.jbIqBT/full-catalog/`.

Separately, verified the generated `prodbox` and `kubectl` input copies
of eight prior settled disposable scopes against their exact retained
image layers. Retired only those temporary files under the existing
root leases after rechecking the exact node, network and volume absences.
The retained image archive identities were rechecked after the hand action.
Available space during the action rose from 10,129,784,832 to
12,307,374,080 bytes. The transcript
`.build/phase6-settled-build-contexts-20261207.mcYadf/retirement.log`
has SHA-256 `fa97aad54f0acf60a47f5983c402a5bc4efa93dbaa32c66fe59a6901202f5670`.

After the successful retry, verified and retired the duplicate node and
Vault tar copies and the original of its round-trip verified compressed
runtime image under operation `036901a7debc031aea7e79cf0c48d808`. Retained
archives and the original root remained available. The action recorded
available-byte pairs of 17,690,963,968 / 18,070,974,464,
18,062,008,320 / 18,548,228,096, and 18,548,224,000 / 18,917,416,960.
The exact observations are in
`websocket-retry-settled-node-copy.log` (`29f65080db5f910673379f62bac2222128b95b04cecda409805354c6637626a4`),
`websocket-retry-settled-vault-copy.log` (`c9a8ed1a3d18a722686554a80c3b5c37fa35c0caf5c28110fb10dc451322155c`)
and `websocket-retry-settled-runtime.log` (`3fe6025249c7fbfae25877edd91667ae08f5b1984f97e6265dd42f541b8ba892`)
under `.build/phase6-replica-readback-20261207.ChJzQ6/`.

**2026-12-07 21:36Z — Local validation capacity.** The repository and the
selected Docker engine share the same ext4 filesystem. A request from the
operator host to its own published LAN address routes through `lo`.
Independent LAN ingress therefore requires a client on a separate LAN
device. The prepared native full-catalog launcher requires 26,000,000,000
available bytes before starting, based on the recorded disk draw before
the application stage. The prior measured 16,200,000,000-byte stage fence
remains in its scoped replay. The hardware observation transcript under
`.build/phase6-native-catalog-scenario-20261207.2rl4fP/` has SHA-256
`78d0b7c9835b5e7e9bc35442bbeb1b9a405cd64ba39a272f08ffc87af4a29343`.

**2026-12-07 21:57Z — Rebound storage mutation and CLI snapshots.**
The unchanged M09a baseline passed. Campaign `533090617905609` compiled
the rebound mutant and failed only `services.preserves_data_binding`.
The command and independent settlement checks exited 0. The original
Docker daemon and bridge confirmed all eight exact worker identities
and the scratch volume absent. Source manifest
`c462b330bdb0e4d62c7d663413e2971317761d0460322f1c26c23caefed5e8dc`
and case receipt
`340d0a7115d4d7b37abbb22da170ce7144ec8d4da403512361ee039c1e300a27`
are bound in `.build/phase6-m09a-current-rebind-20261207.uT4y61/`.

The canonical run reached all 10,413 unit cases and found two stale CLI
snapshots for the documented scenario. The failing transcript SHA-256
is `d68a9d6a48db28c857912852bcff1d1b2de8c2decee2bcda6b5e03e3e7f43a64`.
Refreshed the registry JSON and leaf help through the existing golden
tests. All four CLI generated-output checks then passed. The repeated
canonical gate is in `.build/phase6-canonical-cli-goldens-20261207.yyKUIY/`.
The scenario now clears proxy variables in its own process before the
clients for the Kubernetes loopback forwards are initialized. The pinned
formatter and HLint passed on that observer change.

After independent settlement of campaign `533090617905609`, retired
its exact duplicate package index after verifying that the retained
compressed index reconstructs the same bytes. No process held the
uncompressed file. Available space moved from 18,964,086,784 to
19,992,264,704 bytes. The removal and retained-copy observations in
`.build/phase6-m09a-current-rebind-20261207.uT4y61/archive-exact-index.log`
have SHA-256 `b31c0739f49044e0526c521005e49e079c85a1e432fecf56e96de9efbc2299f9`.
The full-catalog launcher remains above available capacity.

**2026-12-07 22:22Z — Canonical gate and remaining live evidence.**
The canonical `./.build/prodbox dev check` exited 0. All 10,413 unit
cases passed, followed by 27 Authority admission, 35 control-plane
authentication and 935 authenticated transport cases. The command
started before the scoped proxy-isolation edit. Its warning-as-error
build recompiled that observer, and the executable source digest after
the edit and at gate completion was
`24dea8bf2569ae180e662734e305bab7e576fbc39730a53d1adfbece10f963bb`.
The resulting operator SHA-256 is
`1e1b48b041cb898bd66601cce18f5105c83953095597650d4076a6d512d14342`
and the gate transcript SHA-256 is
`d11f56f806ebf3296c9e92427e57f71c029f502e3bf4fcf756b0b5d6efa8031b`
under `.build/phase6-canonical-cli-goldens-20261207.yyKUIY/`.

After settlement of the live and isolated mutation campaigns, the
shared filesystem had 19,982,544,896 bytes available. The prepared
full-catalog launcher requires 26,000,000,000 bytes at entry. Qualify
the full authenticated catalog and retained-state recreation when that
headroom is available, and obtain an independent LAN-client observation
for the capacity case. The browser journeys, simultaneous worker
envelope, pending-cloud protection and remaining legacy removals still
need their assigned evidence. Phase 6 remains active and Phase 7 remains
behind it in the numerical queue.

**2026-12-08 02:26Z — Docker prune and native catalog replay.** The
operator authorized routine Docker prune at any time. On development
daemon `df8d83ff-cb47-473d-85fa-b235e61aa223`, observed zero containers
and zero volumes before pruning images. The pinned kind archive,
platform image archives and bootstrap inputs remain available. Saved
three historical runtime images that were missing from the retained
archive inventory and verified their exact image configuration digests.
`docker image prune -f` and `docker image prune -af` then raised available
disk from 19,981,590,528 to 28,389,228,544 bytes. The daemon reported zero
remaining images. The command, inventory, archive and filesystem
transcripts are in `.build/phase6-docker-prune.0LSq8x/`. The two prune
transcript digests are
`9939f1112a3c4146f71c89447738029df9c3426518fb36947067bff30f5b0718` and
`b485886ad7d69a8ab398f86443f5b45fe675ec50f7b3ccb32065ca1a0d972464`.

The registered `test run phase-06` launched with 28,388,716,544
available bytes against its 26,000,000,000-byte launch threshold.
The authored test config and pinned bootstrap inputs passed their
checks before the scenario started. The immutable operator is
`1e1b48b041cb898bd66601cce18f5105c83953095597650d4076a6d512d14342`.
The active evidence root is `.build/phase6-native-after-prune.OiOX6u/`.
Record the primary result and independent cleanup when the run settles.

**2026-12-08 02:28Z — Reconcile failure settlement.** The next scenario
build checks the bound Authority journal before cleanup after an uncertain
application reconcile. An independently observed empty or settled journal
permits ordinary cleanup when no durable fixture still needs recovery.
A confirmed pending operation is reported by ID. A pending or unavailable
journal keeps the scoped runtime available for recovery. The changed
module passed pinned formatting, HLint and warning-as-error type checking
under the record named by `.build/phase6-quiescence-check-current.path`.
The current live replay uses the unchanged operator recorded at launch.

**2026-12-08 02:33Z — Kind and management observed during replay.** The
scoped Kubernetes API answered and the three management pods were running
on the rebuilt node. An independent Docker observer matched the node and
bridge IDs and the attached `/var` volume to the selected root and
operation. It retains the positive observations under
`.build/phase6-native-after-prune.OiOX6u/independent-runtime/` for
comparison after removal. The next scenario build also flushes its
progress lines when output is redirected. The current replay is ongoing.

**2026-12-08 02:47Z — Cold image loading crossed the BookKeeper write
threshold.** The exact scoped run reached a Ready Keycloak and PostgreSQL.
BookKeeper recorded 11,423,096,832 bytes available on the 249,792,131,072-byte
ledger filesystem after the cold image loads. Its pinned 95% use threshold
requires 12,489,606,554 bytes available. The broker's real health endpoint
returned HTTP 500 because it could not find a writable bookie. The scoped
filesystem, BookKeeper and broker observations are in
`independent-runtime/pulsar-storage-refusal-confirmed.log` under the current
record. Its SHA-256 is
`15fe3a7bf515c4a1e412f02c9cc0d47c9b0633cbc95a0e0d5871dc5efa18e8b1`.

The next build keeps the pre-admission storage check and repeats it after
Pulsar image publication, before its workload effects, and before Authority
settlement. A late refusal retains the admitted operation for replay. The
same native filesystem observer and the pinned BookKeeper threshold own
all three checks. [Resource contract](../documents/engineering/resource_governance.md#evidence-and-failure),
[storage observer](../src/Prodbox/Control/PlatformRetainedStorage.hs).

**2026-12-08 02:50Z — Failed replay recorded and exact operation retained.**
The native scenario returned 1 with `PrimaryFailed` and
`CleanupUnobservable`. It had completed kind, management services, Vault
initialization and unseal, broker baseline, and Authority deployment.
It stopped during initial application reconciliation, before creating
persistence fixtures. The independently authenticated Authority observer
read back pending `local-platform:operator/cli:1` on the original node.
The browser observer recorded unobserved because its applications never
became ready. The native transcript SHA-256 is
`32a58acfa865bfc11b14b2b73a05a209542341f266f912be4d04c9a1ef73c794`.
The cold run consumed about 16.97 GB before BookKeeper started. On this
shared filesystem, the observed draw and writable threshold imply about
29.46 GB at launch just to reach that boundary. A fresh replay also needs
capacity for the remaining catalog, its application fixtures and teardown.

During replay, a checksummed retained image archive can establish the
expected image configuration without restoring a redundant copy into host
Docker. The reconciler reuses the existing mirror only after the selected
registry returns the content-addressed manifest and confirms the digest
and size of every referenced blob. A failed observation takes the ordinary
verified acquisition and publication path. This keeps image repair
available during replay and reduces cold host storage pressure across
an already published catalog. [Image delivery contract](../documents/engineering/platform_and_services.md#image-delivery-and-bootstrap),
[mirror and blob observer](../src/Prodbox/Control/PlatformRegistry.hs).

**2026-12-08 02:59Z — Writable storage restored for the retained operation.**
After the failed verdict, a scoped Docker image prune removed the unused
host copies. All candidate images had verified recovery archives before the
prune. The existing node image, running node, exact bridge, `/var` volume
and root identity were observed afterward. Free bytes rose from
11,217,125,376 to 16,033,472,512. The command and archive checks are under
`recovery-prune/` in the replay record. The prune transcript SHA-256 is
`06ecb0db85c20dbf49f15bbf4944dd8a91e657e85d761b9f394e500a2b1eb4fd`.
The existing bookie reported its ledger becoming writable and entered
read/write mode. The same Pulsar Pod identities were independently Ready.
This hand action enabled recovery of the retained operation. The original
scenario's failed verdict stands.

The warning-clean recovery build is
`c299d294dde663ccdd91ea494a1ed422be91c8457f29ede9c06ff183a101d2cf`.
A loopback protocol fixture accepted referenced blobs at the expected
size and refused missing or wrong-sized blobs. The same verifier accepted
the actual Pulsar manifest and all its blobs in the selected registry.
The public recovery invocation reuses the same scope and admitted
operation. Its record is under `recovery/` and remains in progress.

**2026-12-08 03:04Z — Retained application operation and exact cleanup
settled.** Public local reconcile returned 0 for the original
`local-platform:operator/cli:1`. The scoped Authority reader independently
confirmed its settled journal. Kubernetes read back the full catalog on
the original node. The independent TLS client accepted the API's Keycloak
audience and refused the websocket audience. It observed an actual
websocket upgrade and Redis-backed payload, completed the websocket
browser OAuth exchange, and reached the authenticated VS Code application.
The edge observer used the selected CA and the host address from the kind
plan. Its traffic followed the host's local route, so separate LAN-client
evidence remains open.

Public control removal and the independent observer both returned 0.
The Docker daemon answered exact absence for the original node, bridge
and node volume on kind operation `757c20ca2c2a78e0dcead9db82afd2a4`.
The same test root and its retained data remain. The browser, operation
and cleanup evidence is additive to the failed native replay. It did
not seed or verify retained application fixtures across recreation.

| Evidence in the replay record | SHA-256 |
|---|---|
| `recovery/reconcile.log` | `094c713e4b83c6645e36239408ca0da7bbaa57ef10e99fdea38bc6ce2960eff0` |
| `recovery/authority-settled.log` | `7e5f29e66b5bdb0965b518bf2d984c146cf3548f8a450177a157aa2194ad0bf7` |
| `recovery/catalog-readback.log` | `205871dd2a029373b4528bc143c79ce88b94312037dbfd49b28cebc6e5aea6ec` |
| `recovery-browser/observer.log` | `30e9310840255152419d7ab0231ac26009c57c4105fe85f5502694e79f1a18d5` |
| `recovery/control-delete.log` | `6912dcf067786783790516eab11181a149f887470e397ec83dd937f552ec6d74` |
| `recovery/exact-absence.log` | `8b65c83d61041e1f3120e2646a6b2088e2d25f20b25f073d6aa731e3dd837ebe` |

After cleanup this host had 21,507,813,376 bytes available. A new cold
replay on the same allocation needs more than the measured 29.46 GB
boundary plus the remaining application and fixture draw. Retained-data
recreation and the full capacity run remain open. The recovery build's
41 focused tests, mirror fixture and generated-docs check passed in
`.build/phase6-storage-recheck.QFFYbz/`.

**2026-12-08 03:33Z — Canonical check passed on the recovery build.**
`./.build/prodbox dev check` exited 0 after policy, formatting, lint and
the warning-clean build. It passed all 10,413 main unit tests, 27
Authority admission tests, 35 control-plane authentication tests and 935
authenticated-transport tests. The executable source manifest observed
after recovery is
`4cf74e7151326f350865f05eee3156742062089b656134c0ea7977d4255d0ee2`.
The gate transcript `.build/phase6-storage-recheck.QFFYbz/canonical.log`
has SHA-256
`51862a6aeb44afba27945cbc01f3b691a85dd00594430ece4bba93e991e97b51`.
The original failed-run binary remains in that run's evidence directory
as `original-operator`. The installed operator matches the recovery
build. The remaining real acceptance stays open pending the capacity
and independent LAN inputs above.

**2026-12-08 — Development host storage decision.** The 02:47Z cold
replay stopped at BookKeeper's write threshold after Docker prune had
raised free space to 28.4 GB. A read-only audit of the host then found
that prodbox's own retained data, not Docker, fills the shared
filesystem. `.test-data` held 95.18 GB in 135 run roots and `.build`
held 33.44 GB; Docker held 9.7 GB. About 72 percent of `.test-data` was
duplicate reproducible bytes: 3,450 registry blob files with 682
distinct digests, 27 copies of `artifacts/node.tar`, 94 of the kind
binary, 37 of the Vault archive and 38 of the runtime archive (14 and 16
of them gzip-compressed by earlier hand actions). Only five roots were
ever retired through `test cleanup RUN_ID`, on 2026-11-25 and 26, and
no current root holds a retirement record. In 117 roots, entries written
by workloads under other UIDs make the retirement tree check in
`src/Prodbox/Control/TreeInventory.hs` refuse. Retained growth was about
9 GB per day. The 26,000,000,000-byte launch minimum, the
16,200,000,000-byte stage fence and Phase 5's 5,500,000,000-byte gate
live only in hand-written `.build` launchers. The product admits free
space only through the BookKeeper floor in
`src/Prodbox/Control/PlatformRetainedStorage.hs`;
`src/Prodbox/Control/NodeArchiveStage.hs` only preallocates its own
staged node archive, and status samples headroom without admitting
against it. The Phase 1 envelope compares declared storage demand with
total filesystem size. Docker's 7.25 GB of layers outside every image chain belong to
the sibling `~/functional-infrastructure` project and stay outside
prodbox's authority.

The policy is adopted in
[storage](../documents/engineering/storage.md#host-disk-budget-and-retention)
and [AGENTS.md](../AGENTS.md#when-host-resources-run-out). This phase owns
its implementation through P06-T07 to P06-T10, A06-08, A06-09, M14, M15,
L23 to L27 and objective O46, by the operator's choice. No earlier phase
reopens. No Phase 0 to 5 claim has a reproducible regression: root
retention is asserted behavior (A01-02, A03-05, the runner observations
`host.data-retained` and `preparation.artifacts-retained`, and the
storage retention table). Retiring Phase 1 roots would need Phase 3's
retirement code, a forward dependency the
[standards](development_plan_standards.md#execution-order-and-authority)
forbid, and the policy itself is new scope. The 2026-12-07 hand actions
that altered the Phase 4 and Phase 5 qualifying roots are recorded here
as an evidence-integrity defect, not as precedent. The affected earlier
scenarios are rerun once under the completion record below; a rerun that
fails on unchanged code reopens its owning phase. The operator also
approved one-root container removal of workload-owned files under the
safeguards in AGENTS.md.

These roots stay protected until the condition named for each holds;
a root without a named condition stays protected until P06-T07 records
its disposition:
`run-10c129ebe5921922e56457c03f8adabf` and
`run-ff8b20a5d1662ee55e746c55a9703294` hold admitted-pending Authority
operations, and their leaked networks stay with them;
`run-ebb5d6bb08f4e50c4785e7c078a38572`,
`run-fa8a593adfe29d274c8361eef025474d` and
`run-7be77383cd79d6db4efe873aa59b716d` are refused scopes;
`run-7ae426bc5f920fb9fb91a516f104e4f7` and
`run-bb421a1b77e485ca7ff662d7118b8877` source artifacts for the hand
launchers until P06-T08 imports verified copies;
`run-de6831f70f1ce27b8267ba10e4f7f705` holds the `config/prodbox.dhall`
whose digest the Phase 4 closure cites, until that file is preserved
outside the root; `run-9bafd63392a5a50f38e7568d3c848451` and
`run-a032d3fce26e5720d644f78fb1dcf16d` are the Phase 5 qualifying roots;
and `.test-data/legacy-aggregate` is original-install scope. Those two
Phase 5 roots hold gzip bytes under `.tar` names after the 2026-12-07
hand action. Eleven `prodbox-t-run-*` networks created on 2026-12-02
were orphaned when the 2026-12-05 hand action removed only their
containers and volumes; nine belong to roots that may settle and two to
the pending-operation roots above. At adoption the 63 receipt-settled
roots held 44.0 GB, of which 31.7 GB is workload-owned; the other 72
roots held 51.2 GB and need per-root proof.

Cited evidence is no longer on this host. Phase 1's A01-07 campaigns
`1783840184764378` and `1827568496146719` and Phase 2's three cited
campaigns match the 2026-11-27 removal of all but the three newest
`.build/mutants` campaigns recorded in this phase. Phase 2's two
qualifying roots were removed by the action recorded in
`.build/handaction-testroots-20261202.txt`. Neither action checked
citations. No record names the remover of the 19 `.build` paths cited by
the Phase 0 validation or of the `.build/sprint-*` inputs cited by L20
and B001 to B012. P06-T10 records availability notes; prior results are
not rewritten.

The P06-T09 reservation supersedes the hand-written thresholds; the
scripts stay unchanged as evidence (L26). The 29.46 GB figure, 16.97 GB
drawn before BookKeeper started plus its 12,489,606,554-byte floor on
this filesystem, is a lower bound for a cold full-catalog launch, not a
budget. Until P06-T09 measures a complete cold replay, the exhaustion
runbook compares free space with that lower bound. At adoption the
filesystem had 21.3 GB available, 8.8 GB above the BookKeeper floor, so
the storage tasks precede the fresh retained-data replay.

**2026-12-08 — P06-T07 first slice: Phase 6 registers a passing root.**
`src/Prodbox/Test/Phase06Runner.hs` now reads the kind owner-family
intent before `control delete --yes`, and after publishing a passing,
cleanup-confirmed report it calls `registerSettledTestRun` with that
operation and the scenario run ID, as `src/Prodbox/Test/Phase03Runner.hs`
does. A passing run that cannot register exits 1. The change compiled
warning-clean (`cabal build --builddir=.build exe:prodbox
--ghc-options=-Werror`). No live run exercised it: the host has 21.3 GB
free against the 29.46 GB cold-launch lower bound, and Phase 6 roots
hold entries owned by other UIDs, so `test cleanup RUN_ID` still refuses
them until the exact-root removal path lands. P06-T07 stays open, and
the other Phase 4, 5, 1 and 2 runners do not register yet.

**2026-12-08 — P06-T09 first slice: pure reservation admission.**
`src/Prodbox/Control/PlatformRetainedStorage.hs` exports
`diskReservationAdmits`: a run's demand plus other admitted runs'
reservations must fit within free bytes and leave the filesystem above the
BookKeeper floor, with no arithmetic underflow. A unit test in
`test/unit/Main.hs` covers the boundary cases and the 2026-12-08 host
(21,290,516,480 free against a 29,460,000,000 demand is refused). It
compiled warning-clean with tests enabled and passes. It is not yet wired
into `test run`, the scenario budget has no disk field, and no reserve
file or measured peak exists, so P06-T09 and A06-08 stay open. A dangling
`docker image prune -f` reclaimed 939.9 MB (21,290,516,480 to
22,249,611,264 bytes available), keeping the pinned kind node image.

**2026-12-08 — P06-T08 first slice: pure shared-store eviction planner.**
`src/Prodbox/Control/SharedStoreEviction.hs` plans evictions for the
shared test store. Only entries observed as unreferenced are evicted,
oldest first. An entry with unreadable references, a referenced entry, and
an entry declared by configuration or cited by evidence are never chosen.
When every evictable entry still leaves the store over its cap, the plan
refuses new content and reports the shortfall in bytes. A unit test in
`test/unit/Main.hs` covers within-cap, oldest-first, multi-entry, refusal
and incoming-content cases; it compiled warning-clean and passes. The
planner is not yet wired to `.build/platform-images-v1` or
`.build/bootstrap-images-v1`, no reference records exist, and registry
content is still copied per run, so P06-T08, A06-09 and L24/L25 stay open.

**2026-12-08 — Runbook pass over the backlog: no root is eligible.**
A read-only pass applied the exhaustion runbook's step 3.2 conditions to
all 135 run roots: a recorded network removal result, a scope identity,
no pending journal state, no protected role, and no citation of the run
ID, its eight-character prefix or its generation in tracked Markdown or
`.build` records. 66 roots lack a network removal result and so have no
positive settlement proof, 59 are cited, and 10 are protected; none
qualifies. The earlier dangling image prune reclaimed 939.9 MB, Docker
holds no build cache, and the remaining images are the pinned
digest-only and mirror images the runbook keeps. Available space is
22,249,611,264 bytes against the 29,460,000,000-byte cold-launch lower
bound. Reclaiming more therefore needs one of: retiring cited roots after
P06-T07 preserves the cited facts outside them, per-root settlement
proof for the 66 unproven roots, the shared store (P06-T08), or added
capacity. No root, record or evidence was changed by this pass.

**2026-12-08 — Survey of P06-T03 and P06-T05 against current source and
records.** P06-T03: the MetalLB pool and host ingress mapping are
implemented (`src/Prodbox/Host.hs` selects the pool and ingress address),
and the earlier dated records probe Envoy through the Docker network, the
kind node and the host's LAN address. What remains is the observation by a
separate physical LAN peer, which this host cannot supply because a
request from the host to its own LAN address routes through `lo`.
P06-T05: the installed operator exposes `admin services
list|status|logs|reconcile|delete|restart` through shared handlers, and
M09b already binds the deleted-selection assertion. What remains is
A06-04's live dependency-loss, deletion and repeat-reconcile run, which
needs the full catalog and so the disk headroom recorded above. Neither
task changed code in this pass, and both stay open.

**2026-12-08 — P06-T09 second slice: registered preflight admission.**
`admitRunDiskReservation` in
`src/Prodbox/Control/PlatformRetainedStorage.hs` observes the filesystem
holding the run root and refuses, naming observed, required and reserved
bytes, when `diskReservationAdmits` fails. `runPhase06Scenario` in
`src/Prodbox/Test/Phase06Runner.hs` calls it before prompting for the
Vault password or starting any effect, with the 29,460,000,000-byte
cold-launch lower bound as the demand. This replaces the out-of-product
launchers' 26 GB check on the registered path only for Phase 6; their
scripts remain as evidence. It compiled warning-clean but no live
refusal was observed (it needs an enrolled test root and the Vault
password prompt), other admitted runs' reservations are not recorded
(zero is passed), and no reserve file or measured peak exists. P06-T09,
A06-08 and L26 stay open.

**2026-12-09 — Hand action: 27 settled roots retired under the narrowed
citation rule.** The operator decided on 2026-12-09 that appearing only
in `.build` logs or transcripts does not make a root cited; AGENTS.md now
says so. The 27 settled roots cited only in `.build` records (none
protected, none sourced by a pointer or launcher, none with non-terminal
journal state) were retired one at a time. Each retirement held an
exclusive non-blocking `flock` on `.test-data` and on the root, checked
that the root was a real `run-<32 hex>` directory whose
`scope-generation.json` named the run and matched its device and inode,
found no mount at or below it, no container mounting it and no leaked
network, and copied its non-secret regular-file records (kind,
node-image and Authority journal records, the scope identity and
`history/` JSON records) with a SHA-256 manifest into
`.build/phase6-storage-retirement-20261209/<run>/`. Foreign-UID entries
were then unlinked through one `docker run --rm --pull never --network
none` container on the existing digest-only image `2b147973fd86` with a
single non-recursive bind mount, and the operator-owned remainder was
removed with `rm -rf --one-file-system`. All 27 read back absent; the
per-root before-sizes and counts are in `hand-action.log` there. The 10
protected roots, `.test-data/legacy-aggregate` and the cleanup receipts
are untouched. Available space moved from 22,297,329,664 to
43,240,796,160 bytes, above the 29,460,000,000-byte cold-launch lower
bound. This is a hand action and does not qualify any acceptance case.

**2026-12-09 — Registered cold replay of `test run phase-06` passed.**
On a freshly enrolled test root
`run-35d2327e9aece110a9022d909807d62c` the scenario exited 0 with
`PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`.
All 13 catalog components were ready, authenticated API and websocket
session load ran (48 and 48 reads at concurrency 4, longest request
355 ms), PostgreSQL, MinIO and Pulsar data survived kind recreation,
and the scoped removal left no prodbox container or kind runtime behind.
The passing run registered its root (`test-run-retirement.json`), the
first live proof of the P06-T07 registration slice; the root is still on
disk because retirement of its foreign-UID entries is not supported yet.
The report is
`.build/scenario-evidence/9054a076930a906aaac1eeda015d0d6b/`, built from
a dirty worktree at `ef4d7d04`; the launcher record is
`.build/phase6-cold-replay-20261209b/`. The disk admission check admitted
the run with about 43 GB free, and 33.7 GB remained afterwards. This
closes no acceptance box: the scenario does not drive the VS Code journey
A06-01 requires, and A06-01 and A06-03 still need their adverse controls
recorded against this build (M09a for A06-03).

**2026-12-09 — M09 rerun on the current source: all three variants killed.**
Campaign `1687597769057` (`test run mutations:phase-06`) killed M09a
(`services.preserves_data_binding`) and M09b
(`services.deleted_selection_stays_absent`) with confirmed isolation and
cleanup. M09c was Invalid there because its reviewed source digest
predated the current `src/Prodbox/Control/PlatformReconcile.hs`; the
patch site was still unique. After rebinding that digest in
`src/Prodbox/Test/ReviewedMutation.hs` and
[mutation_cases.md](mutation_cases.md), the single-case rerun
`mutations:M09c` killed it (`services.requires_dependencies`, isolation
and cleanup confirmed). M14 and M15 are not implemented, so the phase's
mutation requirement stays open.

**2026-12-09 — P06-T09 third slice: concurrent reservations are counted.**
`src/Prodbox/Control/DiskReservationLedger.hs` gives each admitted run a
private file under `.test-data/.disk-reservations/` that it holds with an
exclusive `flock` for its lifetime. Admission takes the directory lock,
sums the other held reservations and publishes its own in one step; a
file whose lock can be taken belongs to an ended run and is removed, and a
held but unreadable one refuses admission.
`src/Prodbox/Test/Phase06Runner.hs` now admits through it, so
`test run phase-06` counts other admitted runs instead of passing zero. A
unit test with three nested reservations observed totals 0, 10 and 30 and
then 0 after release, and passes. No live concurrent runs were observed,
only Phase 6 uses the ledger, and no physical cleanup reserve or measured
peak exists, so P06-T09, A06-08 and M14 stay open.

**2026-12-09 — P06-T09 fourth slice: physical cleanup reserve.** The
reservation ledger now allocates a `<run>.reserve` file of 256 MiB with
`posix_fallocate` beside each admitted run's reservation, releases it only
after the run's action and cleanup return, refuses admission when it
cannot be allocated, and removes an ended run's reserve with its record.
The unit test observes the reserve present at full size during the action
and absent afterwards, and passes. No live run exercised it. A measured
peak and Phase 6-only use remain, so P06-T09 and A06-08 stay open.

**2026-12-09 — P06-T07 second slice: workload-owned entry removal, and a
replay limitation.** Retirement in `src/Prodbox/Control/TestRunCleanup.hs`
now runs one disposable `--network none --pull never` container, mounting
only the root, when the host inventory refuses the tree, and only after
supported deletion settles under the scope lease
(`src/Prodbox/Control/WorkloadRemoval.hs`). It prunes subtrees owned by
another UID or group- or other-writable. A unit test fixes the container
arguments and passes. It has no live proof: `test cleanup` on the passing
replay's root `run-35d2327e9aece110a9022d909807d62c` refused earlier, at
supported deletion. The replayed `control delete` reported
`KindFamilyRecoverySubmissionUnobservable (ControllerSubmission does not
exist)`. The host had restarted (`uptime -s` 2026-12-09 11:53) after the
replay ended, and `/run/user` is volatile, so the inference is that the
retained controller submission state was lost with it. A registered run
must be retirable after a reboot; that remains open in P06-T07. The root
is retained untouched as the reproducer. L23 and A06-09 stay open.

**2026-12-09 — M15a and M15b killed.** The shared-store eviction planner
has two reviewed mutations bound to unit assertions. Isolated single-case
campaigns `mutations:M15a` and `mutations:M15b` killed both with the
intended assertions (`storage.eviction_preserves_references` and
`storage.unknown_reference_blocks_eviction`) and confirmed isolation and
cleanup. The remaining M15 faults (identity check, shared writable state,
campaign dependency retirement, evidence without a manifest) and all of
M14 have no implementation or binding yet, so the mutation requirement
stays open.

**2026-12-09 — M14a, M14b and M14c killed.** Isolated single-case
campaigns killed admission past the write floor, admission ignoring other
runs' reservations and link-following workload removal with their intended
assertions, with confirmed isolation and cleanup. M14a and M14b first came
back Invalid because their patches left an unused binding that `-Werror`
rejects; the patches were corrected and rerun. M14's retirement-order,
settlement, retention-cap, stage-fence and identity faults have no
implementation or binding yet, so the mutation requirement stays open.

**2026-12-09 — P06-T10 first slice: settled campaigns retire their
dependency copy.** `src/Prodbox/Test/MutationDependencyRetirement.hs`
retires a campaign's `dependencies/` only when every case record is
qualified, no case workspace remains and no mutation container for it
exists; a qualified campaign does this itself, and `test cleanup
<campaign>` does it for retained ones. Receipts stay. Run through that
command, 18 of 26 retained campaigns retired their copies and the 8 with
unqualified cases kept them, moving available space from 19,014,979,584 to
33,901,223,936 bytes. M15c, which keeps a settled campaign's copy, was
killed (`storage.campaign_retires_dependencies`) after one Inconclusive run
caused by an apostrophe in the selected test name; that campaign then
retired its own copy, a live proof of the automatic path. Evidence
manifests and L27 remain open.

**2026-12-10 — Second registered cold replay: reservation, measured peak
and supported retirement proven live.** First, an admission defect was
fixed: the demand constant already included BookKeeper's floor, which
`diskReservationAdmits` adds again, so a 32 GB host would have been
refused. The demand is now the 16,970,000,000-byte draw. On a fresh root
`run-61de664eee4934d66e1a84a603cae894`, `test run phase-06` exited 0 with
`PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`. The
run held its 16,970,000,000-byte reservation and 256 MiB reserve file in
`.test-data/.disk-reservations/`, released both on exit, and available
space fell from 32,170,209,280 bytes to a minimum of 19,040,657,408 bytes
(15-second samples in
`.build/phase6-cold-replay-20261210/free.samples`), a measured peak draw
of 13,129,551,872 bytes on one run with a warm image cache. `test cleanup`
then exited 0 on the registered root: the one-root container removed its
workload-owned entries and the root read back absent, with its cleanup
receipts retained and the ten protected roots and the earlier reboot
reproducer unchanged. This is the first supported retirement of a Phase 6
root. A06-08 still needs its refusal, stage-fence and concurrent cases,
A06-09 its refusal matrix, and the demand is not yet derived from the
measured peak by the product.

**2026-12-10 — VS Code browser journey in `test run phase-06`.** The
edge observer in `src/Prodbox/Test/Phase06Edge.hs` now drives the browser
flow: an anonymous request to `/vscode/` must redirect to Keycloak's
authorization endpoint, and signing in through the returned form with the
test user must return the workbench page. A cold replay on
`run-d4c58bb1ac02d76606d82b2212066830` exited 0 with `PrimarySucceeded`,
`CleanupConfirmed` and `EvidenceChecksSatisfied`, drew at most
12,916 MB (minimum 18,960,072,704 bytes free), and its registered root was
then retired by `test cleanup` (the third supported retirement). A06-01
stays open because the run asserts no Gateway endpoint journey beyond
catalog readiness. A06-03 stays open because persistence is exercised
through PostgreSQL, MinIO and Pulsar data and directory identities, while
no VS Code application data is written and read across recreation; M09a
is its negative control.

**2026-12-10 — A06-03 qualified.** The persistence observer now also
writes a marker into the running VS Code pod's `/workspace`, only after
confirming the path is absent, and reads it back after node recreation
(`src/Prodbox/Test/Phase06Workspace.hs`). A cold replay on `run-cec1aaade627ab380766c14b1433b287` exited 0
with `PrimarySucceeded`, `CleanupConfirmed` and
`EvidenceChecksSatisfied`: the PostgreSQL row, MinIO object version,
Pulsar message and workspace marker were read back, the independent
storage observer found the same PV/PVC bindings and host directory
identities before and after, and every fixture, including the marker,
was retired. M09a (`services.preserves_data_binding`) is the negative
control and its patched source has not changed since its kill. The
registered root was then retired by `test cleanup` and read back absent.
Launcher record: `.build/phase6-cold-replay-20261210c/`.

**2026-12-10 — Gateway claim read, first attempt, and a failed-root hand
action.** A cold replay on `run-43e1ae7e72dca943a6ea152bbadfc31d` read the
Gateway state through the API server's pod proxy and exited 1:
`PrimaryFailed`, `CleanupConfirmed`, `EvidenceChecksUnmet`. Only that read
failed; the cause is not established, because the message dropped the
client's own diagnostic. The observer now uses the same loopback
port-forward as the MinIO observer, requires 200 with the claim from
`/v1/state` and 404 from an unregistered path, and reports both statuses.
Launcher record: `.build/phase6-cold-replay-20261210d/`.

Free space after that run was 27.26 GB, below the 29.46 GB launch trigger.
`test cleanup` refused the failed run, as designed. With no container,
mount, Docker network or tracked citation, and under the root and
`.test-data` locks, its non-secret records were copied to
`.build/phase6-cold-replay-20261210d/retired-root/`, entries owned by
other UIDs were unlinked through one `--network none` container, and the
rest was removed unprivileged. The root was read back absent and free
space rose from 27,259,797,504 to 30,987,399,168 bytes.

**2026-12-10 — A06-01 qualified.** A cold replay on `run-23ef45c7e8b7ba50005f628ad4eaa832` exited 0 with
`PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`, and
its registered root was retired by `test cleanup`. Endpoints exercised:

- Gateway: `/v1/state` over a loopback port-forward reports `node-a`
  holding the single active claim; an unregistered path answers 404.
- Keycloak and API: real password grants; anonymous and wrong-audience
  calls are refused.
- websocket and Redis: a published payload is read back; the wrong
  audience is refused.
- VS Code: an anonymous browser is redirected to Keycloak, and signing in
  returns the workbench.
- registry: its published port lists a populated catalog and answers 404
  for an absent manifest.
- MetalLB: the address assigned to the edge Service answers from the host.
- Envoy and cert-manager: the browser-facing journeys verify TLS against
  the cluster's own CA.
- PostgreSQL (operator-managed), MinIO and Pulsar: data written before
  recreation is read back afterwards.

New code is in `src/Prodbox/Test/Phase06Gateway.hs` and
`src/Prodbox/Test/Phase06Endpoints.hs`. The load-balancer check proves
reachability from the development host only; a separate LAN client
remains A06-05. Launcher record: `.build/phase6-cold-replay-20261210f/`.

**2026-12-10 — A06-04 deletion half observed live.** A cold replay on
`run-0e1aa48d274d60a27e5a0f82b7a0ea62` exited 0 with `PrimarySucceeded`, `CleanupConfirmed` and
`EvidenceChecksSatisfied`, and its root was retired by `test cleanup`.
Through the public surface, `admin services delete redis` was refused
while `websocket` was selected and left the selection unchanged;
`websocket` and then `redis` were removed; a repeat reconcile kept both
out of the selection with no Deployment or StatefulSet in either
namespace; and the API stayed ready
(`src/Prodbox/Test/Phase06ServiceDeletion.hs`). A06-04 stays open: the
run exercises no dependency-loss traffic and recovery, no application
policy allow and deny, and no protection of pending cloud work. Launcher
record: `.build/phase6-cold-replay-20261210g/`.

**2026-12-10 — Scoped Docker prune.** A launch at 29,458,464,768 bytes
free was refused before any effect (minimum 29,460,000,000). On the
selected `default` daemon, with no containers, 14 per-run
`prodbox-runtime:phase2-*` tags of earlier replays were removed by exact
tag (the two newest builds kept) and `docker image prune -f` was run. No
network was pruned. Free space moved from 29,458,198,528 to
32,414,679,040 bytes.

**2026-12-10 — A06-04 dependency loss and policy observed live.** A cold
replay on `run-d99ddfe7718d1ef7adcbc8ca2c5b088c` exited 0 with `PrimarySucceeded`, `CleanupConfirmed` and
`EvidenceChecksSatisfied`, and its root was retired by `test cleanup`.
With Redis scaled to zero the authenticated websocket read did not
succeed, and after it was restored a new connect, publish and read-back
worked. The `websocket` pod reached the Redis Service on port 6379; the
Keycloak pod, whose probe could report its own open port, could not
(`src/Prodbox/Test/Phase06Dependency.hs`). The deletion half above ran
in the same replay. A06-04 stays open on one clause only: that pending
cloud capabilities remain protected, which needs a live admitted cloud
operation. Launcher record: `.build/phase6-cold-replay-20261210i/`.

**2026-12-10 — P06-T05 verified.** A cold replay on `run-18bb7bea19fc4c36e012bfb59c529778` exited 0 with
`PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`, and
its root was retired by `test cleanup`. `admin services list`, `status`
and `logs redis` answered for the selected deployment, `restart registry`
succeeded as its own explicit verb, and the dependency refusal, both
removals and the repeat reconcile held as recorded above. The
specification is replaced atomically against its source digest
(`src/Prodbox/Control/ScopePlatformReconcile.hs`). Launcher record:
`.build/phase6-cold-replay-20261210j/`.

**2026-12-10 — P06-T06 verified.** A cold replay on `run-ad881f22b5159e51c21e7bf28bf5b871` exited 0 with
`PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`, and
its root was retired by `test cleanup`. It exercised the SQL, object,
authentication, API, Redis, websocket, VS Code and Pulsar interactions,
the Redis outage and recovery, data through node recreation, the bounded
authenticated load, and `delete --yes` on a deployment with no admitted
cloud capability, which reported that nothing cloud-owned existed and
that the local environment is retained, with the node still ready. That
delete case covers the no-cloud arm only; retention after a real cloud
delete belongs to the Phase 4 and Phase 5 live evidence. Launcher record:
`.build/phase6-cold-replay-20261210k/`.

**2026-12-10 — P06-T07 slice: read-only test storage inventory.**
`prodbox test storage`
(`src/Prodbox/Control/TestStorageInventory.hs`, row C202) lists every
`run-<32 hex>` root under `.test-data` with its apparent size and whether
it holds a retirement record. It follows no link, changes nothing and
marks a size `at-least` where a directory cannot be listed. On this host
it reported 109 roots, at least 76,494,241,950 bytes, one registered.
Not in this slice: retention records, shared-store use, reservations and
filesystem headroom.

**2026-12-10 — P06-T07 slice: retention records and headroom.** A failed
`test run phase-06` now writes `test-run-retention.json` in its root with
the owner, the primary and cleanup results and a review date 14 days out,
and never replaces an existing record. `prodbox test storage` shows that
date per root and the filesystem's available and total bytes. Unit-tested
only: no failing live run has produced a record. Roots retained before
this slice have none, and no cap or per-scenario bound applies yet.

**2026-12-10 — A06-08 refusals observed live.** Two real
`test run phase-06` launches ran against a second reservation held under
`flock` by another process. With that holder claiming 999,999,999,999
bytes the run exited 2 before any effect, naming 29,930,901,504 bytes
available of 249,792,131,072, 16,970,000,000 required above the
BookKeeper floor and the other runs' reservation. With the holder's file
unreadable as a number it exited 2 naming that file. No container or
Docker network was created, and no reservation was left behind. Both
never-started roots (`run-022e036a01810f5af8afb8b695575579`,
`run-31271e82aa43ecf68832d50feb7471e4`), holding only imported artifacts
and configuration with no foreign owner or mount, were retired
unprivileged after their records were copied. Records are under
`.build/phase6-a06-08-20261210-oversized/` and `-unreadable/`. A06-08
stays open: no live stage-fence replay, unobservable filesystem,
retained-bytes cap or interrupted admission, and no independent
before, peak and after readings per filesystem.

**2026-12-10 — P06-T04: registry policy wired and application isolation
observed.** `reconcileComponentEffects` now applies
`registryNetworkPolicyManifest` after the registry rollout; it had been
proved by a script on 2026-11-27 but never applied by the reconcile. A
cold replay on `run-027480864dd43e70ee74fbf4c7d89b07` exited 0 with `PrimarySucceeded`,
`CleanupConfirmed` and `EvidenceChecksSatisfied`, including node pulls
after recreation, and its root was retired by `test cleanup`. The
scenario required at least one NetworkPolicy in each of the nine
application namespaces and showed that the registry Pod, able to reach
its own port 5000, cannot open a connection to Redis. P06-T04 stays open:
quotas and limits under simultaneous transient workers are not observed,
and cert-manager, Envoy Gateway and MetalLB carry no policy. The edit to
`src/Prodbox/Control/PlatformReconcile.hs` rebinds M09c's reviewed source
digest, so M09c must be killed again. Launcher record:
`.build/phase6-cold-replay-20261210l/`.

**2026-12-10 — M09c killed again on the new source.** Campaign
`83775219482175` (`test run mutations:M09c`) killed it by
`services.requires_dependencies` with confirmed isolation and cleanup,
bound to the `PlatformReconcile.hs` that applies the registry policy, and
retired its own dependency copy.

**2026-12-10 — P06-T09 slice: reservations reported.**
`prodbox test storage` now lists each disk reservation with its run,
whether the run still holds it and its size, without creating or removing
any ledger file (`observeDiskReservations` in
`src/Prodbox/Control/DiskReservationLedger.hs`; unit-tested, and run on
this host with an empty ledger). P06-T09 stays open: one reservation
across every written filesystem, the scenario budget's disk field and a
demand derived from a measured peak are not done.

**2026-12-10 — A06-09 slice: a retention record blocks retirement.**
Retirement had ignored retention records. `retireSettledTestRun` now
refuses a root that holds any entry named `test-run-retention.json`,
after recovery of an already admitted retirement and before any other
step. As a hand action, records with review date 2027-01-10 were created
exclusively in the eleven kept roots listed above
(`10c129eb`, `ff8b20a5`, `ebb5d6bb`, `fa8a593a`, `7be77383`, `7ae426bc`,
`bb421a1b`, `de6831f7`, `9bafd633`, `a032d3fc`, `35d2327e`); no existing
file was changed. Live, `test cleanup` on the registered reproducer root
`run-35d2327e9aece110a9022d909807d62c` refused as under a retention
record and the root's entries were unchanged, and a configuration naming
another run was refused. A06-09 stays open: the shared store,
interrupted writes, corruption, symlink and hard-link sentinels,
campaign and evidence manifests and the outer observer are not done.

**2026-12-10 — P06-T10 slice: availability manifests.** Each of the 71
`.build/phase*` directories cited by tracked Markdown and still present
now holds `availability-manifest.json`: owner, class, a cached list of
citing records, review date 2027-01-10 and each file's size and SHA-256.
Files whose names suggest a secret are listed without a digest. The
files were created exclusively and no existing file was changed; a second
pass re-read every recorded digest with no mismatch. The writer is
`.build/phase6-evidence-manifests-20261210/write.py`. Of 1,538 distinct
`.build` evidence names cited in tracked Markdown, 950 are no longer
present on this host. P06-T10 stays open: reproducers are recorded as
unknown, cited single files and `.build/sprint-*` names have no manifest,
the Phase 0 to 5 availability notes are only the earlier sentences, and
hand actions are not yet planted offline cases.

**2026-12-10 — A06-08 interrupted admission observed live.** A real
`test run phase-06` was held at its password prompt, where
`test storage` showed its 16,970,000,000-byte reservation `held`, and
was killed with SIGKILL. The reservation then showed `ended`. The next
launch, against another holder of 999,999,999,999 bytes, reported
exactly that figure as reserved by other runs, so the dead run's was not
counted, and removed its reservation and reserve files. No container was
created, and both never-started roots were retired unprivileged. Records
are under `.build/phase6-a06-08-20261210-interrupted/` and
`.build/phase6-a06-08-20261210-after-interrupt/`.

**2026-12-10 — A06-08 per-filesystem readings.** `test run phase-06` now
samples available bytes every ten seconds and logs before, lowest and
after readings (`src/Prodbox/Test/Phase06DiskReadings.hs`); a unit test
shows an unobservable filesystem refusing admission. A cold replay on
`run-95902e6ffdc914e969d0a9a824ad49bc` passed with its root retired afterwards. Run root and evidence
location read 29,737,222,144 before, 17,824,886,784 lowest and
17,966,313,472 after, a peak draw of 11,912,335,360 bytes. The Docker data
root `/var/lib/docker` read as unobservable: this unprivileged user cannot
stat it, so the run neither measures nor admits against it. On this host
it is not a separate mount, so its use is inside the readings above;
that is not established in general. A06-08 stays open on that gap, a live
stage-fence refusal with replay, a live unobservable filesystem and the
retained-bytes cap. Launcher record:
`.build/phase6-cold-replay-20261210m/`.

**2026-12-10 — A06-08: the Docker filesystem is admitted and measured.**
The run now finds the mount point holding `/var/lib/docker` from
`mountinfo`, requires the disk admission on it as well as on the run
root, and samples it; a unit test covers the mount choice. A cold replay
on `run-67e02ca1037739e0d1fb3744b8232815` passed and its root was retired. On this host that filesystem is
`/`, read at 29,708,304,384 before, 17,524,490,240 lowest and
17,664,294,912 after (peak draw 12,183,814,144 bytes). This closes the
gap in the entry below for admission and readings; a separate Docker
filesystem has not been exercised live. Launcher record:
`.build/phase6-cold-replay-20261210n/`.

**2026-12-10 — P06-T10: cited single files.** The 517 cited top-level
`.build` files still present are recorded with size, SHA-256, citing
records and review date 2027-01-10 in
`.build/phase6-evidence-manifests-20261210/cited-files.json`, re-verified
with no mismatch. The same record lists 993 cited `.build` names,
nested paths included, that are absent from this host, and no cited
`.build/sprint-*` directory is present. P06-T10 stays open on
reproducers, the Phase 0 to 5 availability notes and planted offline
cases for hand actions.

**2026-12-10 — P06-T07: retirement works after a restart.** Replaying
deletion after a reboot cannot work: the family's published inputs lived
in `/run/user`, and the recreated Docker socket no longer matches the
identity recorded for the node. `test cleanup` now detects, from the
retained launch request's boot ID, that a registered run belongs to an
earlier boot of the same user. It then skips the replay and confirms
read-only that the daemon ID is the recorded one and holds no node
container, node name or cluster network, using the bridge network as
positive control. Registration already records that removal was read back.
Same-boot retirement is unchanged. A unit test fixes the boot rule. Live:
`test cleanup` retired the reboot reproducer
`run-35d2327e9aece110a9022d909807d62c` (exit 0, receipts retained, about
3.5 GB freed). Its retention record, kept only for this defect, was moved
to `.build/phase6-reboot-retirement-20261210/` with the cleanup log. A
changed daemon or a surviving cluster object after a restart has no live
case yet. P06-T07 stays open on the backlog.

**2026-12-10 — Phase 1 mutation bindings rebound.** The restart check added
functions to `KindNodeRemovalReadback.hs` and `KindControllerReceipt.hs`
without changing existing ones. The source digests of
`M01-failed-removal`, `M01-receipt-only-removal` and
`M01-foreign-controller-receipt` were rebound, and isolated campaigns
`112851867948279`, `115896255274034` and `114388663504902` killed them with
their intended assertions, isolation and cleanup confirmed.

**2026-12-10 — P06-T08 slice: the node-load staging archive is removed.**
`loadImageIntoNode` in `src/Prodbox/Control/PlatformRegistry.hs` now deletes
the host `platform-load.tar` after every load, successful or not; a unit
test with a fake Docker covers both outcomes. Roots written before this
keep their copy. This is one part of L25; the shared store, caps and
eviction are not implemented, so P06-T08, L24 and L25 stay open. A cold
replay on `run-bd9a12e49833264976e8cda9fc577bb5` passed with no `platform-load.tar` left in
its root, which was then retired. Launcher record:
`.build/phase6-cold-replay-20261210p/`.

**2026-12-10 — A06-09: planted links and interrupted retirement observed
live.** A cold replay passed on
`run-e72915308818040ce34585b8edfe22b3`. A symlink and a hard link planted
in the root, both to a sentinel outside it, made `test cleanup` refuse to
quarantine the root; the root stayed and the sentinel kept its content,
owner and mode. With the links removed, retirement was killed with SIGKILL
after quarantine. Repeating it with `--config` failed, because that form
read the config the retirement had already moved; without `--config` it
resumed to exact absence with both receipts retained.
`src/Prodbox/App.hs` now resumes a quarantined run before reading the
selected config, and the `--config` form was observed to succeed on the
retired run. The interrupted case was not repeated live with the corrected
`--config` form. A06-09 stays open on the replaced-root, mounted and cited
refusals, unknown-run retention and the store and evidence clauses. Records
are under `.build/phase6-a06-09-20261210/`.

**2026-12-11 — A06-09 store clauses in the platform image store.** A killed
write left its staging directory in `.build/platform-images-v1` for good.
Stages are now named for their image digest and removed by the next holder
of that image's lease; another image's stage is left alone. A unit test
with a fake Docker also shows a corrupted archive refused and re-acquired.
The bootstrap source store now does the same under its store lock, for
partial files and job directories, with a unit test. No live killed write
was observed in either store. A06-09 and P06-T08 stay open.

**2026-12-11 — P06-T10: planted hand-action case and newer manifests.** A
unit test runs the product's removal predicates with the real `find` over a
planted tree: shared-writable entries and, for a different operator UID,
all foreign entries are removed, while private entries and a file outside
the root, reached through a link, are untouched. A foreign UID cannot be
planted unprivileged, so that branch is exercised by changing the operator
UID. The cited evidence directories created since 2026-12-10 now have
availability manifests, and all manifests re-verify with no mismatch.
P06-T10 stays open on unrecorded reproducers.

**2026-12-11 — A06-08: retained-bytes cap enforced and observed.**
Admission reads an optional operator-authored byte count in
`.test-data/retained-bytes-cap`. Over it, or with an unmeasurable retained
root or an unusable file, the run refuses before effects and lists the
retained inventory; nothing is deleted. A unit test covers the cases. A
live `test run phase-06` with a 1,000-byte cap refused with the inventory,
created no container and left no reservation; the cap file was removed and
the never-started root retired unprivileged. No cap value is set: that is
the operator's choice, and authoring it in the test plan rather than this
file is still open, as is the M14 retention-cap fault. Records are under
`.build/phase6-a06-08-20261211-cap/`.

**2026-12-11 — M14d killed.** Isolated campaign `138923480172450`
(`mutations:M14d`) patched admission to ignore the retained-bytes cap and
was killed by `storage.retained_cap_blocks_admission`, with isolation and
cleanup confirmed. M14's retirement-order, settlement, stage-fence and
identity faults still have no binding.

**2026-12-11 — M14e killed.** Isolated campaign `mutations:M14e` made a
retention record stop blocking retirement and was killed by
`storage.retention_record_blocks_retirement`, with isolation and cleanup
confirmed.

**2026-12-11 — M15d killed.** Isolated campaign `mutations:M15d` let the
platform image store reuse content that fails its checksum and was killed by
`storage.shared_content_requires_identity`, with isolation and cleanup
confirmed. M15's shared-writable-state and evidence-manifest faults have no
binding.

**2026-12-11 — M14f killed.** Isolated campaign `mutations:M14f` let a
quarantined test root be purged although its inode differed from the registered
one, and was killed by `storage.retirement_binds_root_identity`, with isolation
and cleanup confirmed. `M14`'s publication-order, unsettled-result and
ownership-record-alone faults have no binding.

**2026-12-11 — P06-T09: the scenario budget declares disk demand.**
`ScenarioBudget` in `src/Prodbox/Test/ScenarioEvidence.hs` now carries a disk
byte count. The Phase 6 runner declares the 16,970,000,000-byte draw it
reserves; earlier phases declare none, and a zero value is left out of the
encoding. A unit test refuses a stored report whose disk demand differs. The
change rebinds the four M02 variants, and campaigns `mutations:M02`,
`M02-stale-source`, `M02-wrong-scope` and `M02-fabricated-success` were each
killed again with isolation and cleanup confirmed. P06-T09 stays open: one
reservation across every written filesystem and a demand derived from a
qualifying measured peak are not done.

**2026-12-11 — P06-T09: every written filesystem is admitted; cold replay
passes.** Phase 6 admission now checks the filesystem holding `.build` (the
shared store and evidence) as well as the run root and the Docker data root,
and a refusal names the path (`admitEveryFilesystem`, unit-tested). A
registered cold replay on `run-868aedabc87b151910290813e76ae1ce` exited 0
with `PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`; its
stored report declares the 16,970,000,000-byte disk demand, available space
went 32,570,048,512 before, 20,531,011,584 lowest and 20,533,137,408 after
(a 12,039,036,928-byte draw), and `test cleanup` retired the root. On this
host the three paths are one filesystem, so a separate-filesystem refusal is
unit coverage only. Launcher record: `.build/phase6-cold-replay-20261211a/`.

**2026-12-11 — A06-09: a symlinked quarantine is refused.** A unit test
admits a retirement whose quarantine name is a link to a directory with the
registered inode; resuming it is refused and the target's content is kept.
This is offline coverage of the symlinked-root refusal, not a live attempt.
The product has no citation check: a cited root is protected from retirement
only by its retention record.

**2026-12-11 — M15e killed.** Isolated campaign `mutations:M15e` made the node
create request bind a directory shared between test runs as its data mount, and
was killed by `storage.writable_state_is_per_run`, with isolation and cleanup
confirmed. `M15`'s evidence-manifest fault has no binding because the product
has no evidence-expiry path to mutate.

**2026-12-11 — M14g killed.** The rule for which operation a Phase 6 run may
register is now `settledRunOperation` in `src/Prodbox/Test/RunRegistration.hs`:
only a published run whose primary and cleanup passed, with a positively
observed owner operation. Isolated campaign `mutations:M14g` registered an
unpublished or failed run and was killed by
`storage.retirement_requires_settlement`, with isolation and cleanup
confirmed. The change to the runner is unit and mutation covered; no cold
replay has run on it.


**2026-12-11 — P06-T04: operator-component policies observed.** The reconcile now applies ingress-only policies (`controlPlaneIngressPolicyManifest`) to cert-manager (all Pods, ports 9402 and 10250), the Envoy Gateway control plane (selected by `control-plane: envoy-gateway`, so run-time data-plane listeners stay open) and the MetalLB controller. Egress stays open because these Pods reach the API server and issuers. The scenario now requires a policy in those three namespaces too. A cold replay on `run-953e9fe963fa20f50a1a38a615125df5` exited 0 and the root was retired by `test cleanup`; record `.build/phase6-cold-replay-20261211b/`. The edit rebinds M09c's source digest and campaign `mutations:M09c` killed it again by `services.requires_dependencies`. P06-T04 stays open only for quotas under simultaneous transient workers.


**2026-12-11 — P06-T04: simultaneous transient workers observed.** The scenario now creates the namespace quota plus four labelled worker Pods at once in the Redis namespace, requires at least one refusal with `exceeded quota`, no more admissions than the quota, every request accounted for, and removal of the workers (`observeQuotaBurst`, `quotaBurstVerdict`). A cold replay on `run-7f33c32a4efe6cf7bf631ac30625ecd1` exited 0 with "simultaneous transient workers were refused at the namespace quota" and the root was retired by `test cleanup`; record `.build/phase6-cold-replay-20261211c/`. Quotas sized from a host-fitted capacity plan and a load test are not done, so P06-T04 stays open.


**2026-12-11 — P06-T04: namespace quota fitted to node allocatable.** `fitNamespaceQuota` clamps each namespace's CPU request, memory request and memory limit to the sum of the nodes' allocatable CPU and memory (`parseAllocatable`, unit-tested), read by `kubectl` before the governance manifest is applied; an unreadable value keeps the fixed quota. Two further cold replays passed; the last (`run-43d2af47a93dbc62842c628b94866486`, record `.build/phase6-cold-replay-20261211e/`, root retired by `test cleanup`) read the applied quota back as pods 12, requests.cpu 4, requests.memory 4Gi, limits.memory 8Gi against nodes allocating 8 CPU and 16,312,636 KiB. On this host the clamp does not bind, so only the read path is observed live; the clamping is unit coverage. The edit rebinds M09c's source digest and campaign `mutations:M09c` killed it again by `services.requires_dependencies`. A load test is not done, so P06-T04 stays open.


**2026-12-11 — P06-T04: registry load observed.** After the endpoint checks the scenario sends 64 simultaneous catalog reads to the published registry port and requires every one to answer 200 and the catalog to hold afterwards (`observeRegistryLoad` over `mapConcurrently`, `loadVerdict`, unit-tested; a first replay on a forked-thread version passed but the style lint refused unlinked threads, so this replay is on the linked version). A cold replay on `run-a48b79bb645f6febfd16bd43be64cd80` exited 0 with the endpoints line unchanged ("registry and load-balancer endpoints answered"); its root was retired by `test cleanup`. Record `.build/phase6-cold-replay-20261211g/`. This is a bounded burst against one component, not a sustained or whole-platform load, and the sizing is the fixed quota clamped to node allocatable. P06-T04 is checked off below on that basis: policies on every component namespace, quota refusal under a simultaneous worker burst, a fitted quota and a registry load burst are each observed live.


**2026-12-11 — A06-09: a cited run is refused retirement.** `test cleanup` now refuses a run whose full identifier, or its `run-` plus first eight hex digits, appears in any Markdown file under `DEVELOPMENT_PLAN/` or `documents/`; an unreadable directory or file also refuses (`runIsCited`, `citesRun` in `src/Prodbox/Control/TestStorageInventory.hs`, called from `retireSettledTestRun`). A unit test plants a full-ID citation, a prefix citation and an uncited run. This is offline coverage, not a live attempt, and the check is limited to those two trees: citations in `.build` pointers, launchers and cleanup receipts are not searched, so the runbook's wider citation search still applies. The edits rebound the M14d, M14e and M14f source digests, and isolated campaigns killed all three again, by `storage.retained_cap_blocks_admission`, `storage.retention_record_blocks_retirement` and `storage.retirement_binds_root_identity`, with isolation confirmed. A06-09 stays open on the replaced-root and mounted-root live attempts, unknown-run retention and the store and evidence clauses.


**2026-12-11 — A06-09: a replaced root is refused live.** A cold replay on `run-ff4dcbe9c498e3c43e9365bee16d4276` passed (record `.build/phase6-cold-replay-20261211h/`). The root was then renamed aside and an empty operator-owned directory of the same name created in its place (identities `2050:3164896` and a different one, in `.build/phase6-a06-09-20261211-replaced/`). `test cleanup` with the original config exited 1 with "the selected test run has no successful registered cleanup evidence"; the replacement stayed empty and nothing was quarantined or removed. The refusal came from the missing registration in the replacement, before the root-identity comparison, so this shows the replaced root is refused, not that the identity check itself fired; the identity check is covered by M14f. The original was restored with the same identity and retired by `test cleanup`. A06-09 stays open on the mounted-root live attempt, unknown-run retention and the store and evidence clauses.


**2026-12-11 — A06-09: a failed run keeps its root under a retention record, live.** A variant of the cold-replay launcher held the run's registry host port with a listener, so kind node creation failed ("phase-06 stopped at kind reconcile", exit 1, every observation violated). The scenario wrote `test-run-retention.json` in `run-b3fc908edd41847e3bc01882fedacd37` (owner `phase-06`, reason `PrimaryFailed CleanupFailed`, review by 2026-12-26) and kept the 393,785,343-byte root; no container or network named for it remained. `test cleanup` on it exited 1 with "the test root is under a retention record", and `test storage` lists it as unregistered and retained until 2026-12-26. The root is kept as this case's evidence until that review date and is not to be removed before then. The launcher variant is a scratch script that is not kept in the repository; the record is `.build/phase6-a06-09-20261211-failed/`. A06-09 stays open on the mounted-root live attempt and the store and evidence clauses.


**2026-12-11 — A06-09: the mounted-root live attempt is not possible unprivileged.** Planting a mount under a test root needs `mount`, and this unprivileged user cannot create a user namespace to do it (`unshare -rm` fails writing `/proc/self/uid_map`); `sudo` is not used. The product's mount check (`sameTreeMount`, comparing `mnt_id` from descriptor information, applied to the root and to every entry the inventory opens) now has a unit test that tells `/dev` from the `/dev/shm` tmpfs mounted on it and the same directory from itself. That is coverage of the detection primitive, not a live refusal of a retirement over a mount, so the mounted-root clause of A06-09 stays open until a privileged operator runs it. A06-09 also stays open on the store and evidence clauses.


**2026-12-12 — A06-09 outer observer: per-run Docker tags left behind, then fixed.** A metadata-only snapshot (test-root entries, the operator's `.data`, Docker containers, networks, volumes and images; script kept with the record) was taken before and after a cold replay on `run-15a195901d7a744c2fdb98cdfc20fca3` and its retirement (`.build/phase6-cold-replay-20261212a/`). Everything unrelated was unchanged and the only test-root additions were that run's two cleanup receipts, but the host Docker store gained 20 tags `127.0.0.1:<the run's registry port>/prodbox/...` that outlived the run, and a count of the store shows 20 for each of at least a dozen earlier ports. `publishImage` in `src/Prodbox/Control/PlatformRegistry.hs` now removes the tag after the push settles, success or failure (an untag only; the source reference stays), with a unit test of the command order. A second replay on `run-669a84653727cd6e73606b0b8d5b6048` (`.build/phase6-cold-replay-20261212b/`) added none of those tags; its only new tag is the runtime image's fixed-port `127.0.0.1:30080/prodbox/prodbox-runtime:phase2-...`, a per-build tag published by `RuntimeImagePublication`, which is unchanged. The 498 stale per-run tags from earlier runs are left in place: 17 of their images carry no other tag, so untagging them would delete those images, and the remaining ones free no space. Retiring them needs a per-image decision and is not done. This closes the outer-observer part of A06-09 for the Docker and test-root surfaces; the shared store and evidence clauses and the mounted-root live attempt remain.


**2026-12-12 — P06-T09 and A06-08: a stage fence before every component.** `reconcileComponent` now calls `admitStageHeadroom` (`src/Prodbox/Control/PlatformRetainedStorage.hs`) before a component's first effect. It re-reads the run root's filesystem and requires 1 GiB (`stageHeadroomBytes`) above the BookKeeper write floor, whatever other writers have taken since admission; a refusal names the stage, the available and total bytes and the remedy, performs no effect, and leaves the stage to be replayed by repeating the same operation, which the reconcile already resumes. A unit test checks the unobservable-filesystem message, the named stage on refusal and the constant. A cold replay on `run-f9a74f4eac61ca1d9a3219797b1b2823` passed with the fence in place (`.build/phase6-cold-replay-20261212c/`) and its root was retired, so the fence does not refuse a healthy run on this host (available bytes read 29,300,310,016 before and 17,318,617,088 lowest, against a fence of roughly 13.5 GB). The edit rebinds M09c, which a campaign killed again by `services.requires_dependencies`. A live refusal at a fence followed by a replay was not exercised: it needs headroom consumed mid-run, and the M14 stage-fence fault has no binding. A06-08 and P06-T09 stay open.


**2026-12-12 — A06-08: a stage fence refused live and the same operation replayed.** A watcher script (`fence_watch.sh`, copied into the record directory) waited for the scenario to log "Authority deploy completed", then allocated a ballast file leaving 12,999,888,896 bytes available (24,940,941,312 before), above the 12.49 GB BookKeeper floor but below the fence's roughly 13.5 GB, and released it five seconds later. On `run-f237099ff68139724b6ce03769691ef1` (`.build/phase6-a06-08-20261212-fence3/`) the first component's `admitStageHeadroom` refused: the scenario logged "local platform reconcile failed" and "retained application operation local-platform:operator/cli:1", `operations list` showed that operation as admitted-pending, and the kind cluster stayed up. After the space was back, `prodbox reconcile --target local` run against the retained root reported "Local application operation recorded local-platform:operator/cli:1", and afterwards `operations list` read never-admitted with nothing pending, so the same operation ID was replayed to completion. The scenario's own verdict was `PrimaryFailed CleanupUnobservable` and it wrote a retention record (review by 2026-12-26). `control delete --yes` then removed the node, volume and network with independent observations, leaving no container or network for the run. Two earlier attempts in `.build/phase6-a06-08-20261212-fence/` and `-fence2/` were refused at admission (29,269,962,752 available against about 29.9 GB needed once artifacts are copied); their never-started roots were removed as exact settled leftovers (hand-action records in each directory) and 914.4 MB of dangling Docker images were pruned. The replayed root now holds about 3.4 GB including workload-owned data and, under its retention record, is kept until the review date. A06-08 stays open on the retained-bytes cap value and an independent per-filesystem read-back of the fence itself; P06-T09 on one reservation across filesystems.


**2026-12-12 — M14h killed.** The stage-fence decision is now the pure `stageFenceAdmits` in `src/Prodbox/Control/PlatformRetainedStorage.hs`, and mutation M14h (`M14SkipStageFence`) replaces the required headroom with zero. Isolated campaign `mutations:M14h` was killed by `storage.stage_fence_rechecks_headroom` in the test "refuses a stage whose headroom no longer fits above the write floor". Because the source file changed, M14a and M14b were rebound and rerun; both were killed again by `storage.admission_requires_headroom` and `storage.reservation_counts_concurrent_runs`. The M14h row in [mutation_cases.md](mutation_cases.md) carries the patch and candidate digests. The full `prodbox dev check` then exited 0 with the added unit test.


**2026-12-12 — P06-T07 (L23): the Phase 4 runner registers its settled root.** `src/Prodbox/Test/Phase04Runner.hs` now observes the kind owner operation before `control delete` and, only when every published report passed, calls `registerSettledTestRun` with that operation (through `settledRunOperation`, as the Phase 3 and Phase 6 runners do). A passing run that cannot register its root now exits non-zero and says so. This is a source change only: no Phase 4 scenario was run, because it needs live AWS and a replay's worth of free disk, so the registration is not yet observed live. The Phase 1, 2, 2-broker and 5 runners were given the same registration in the same slice (`src/Prodbox/Test/Phase01Runner.hs`, `Phase02Runner.hs`, `Phase02BrokerRunner.hs`, `Phase05Runner.hs`): each observes the kind owner operation before its last `control delete` of the run root and registers it only when every published report passed. None was run live, so no scenario's registration is observed yet. Every scenario route now ends in a registration attempt, but L23 and P06-T07 stay open: the registration is unobserved live, the registered-UID retirement of workload-owned data and the backlog remain. The rerun of the Phase 4 scenarios is already a Phase 6 completion item.


**2026-12-12 — P06-T07 (L23) and A06-09: Phase 1 observed registering and retiring live; two defects found and fixed.** After a scoped Docker action (20 stale `prodbox/prodbox-runtime` builds removed by ID, keeping the two newest, and a dangling-image prune; available bytes 27.19 GB to 32.40 GB, then 26.26 GB to 27.19 GB for the prune), `prodbox test run phase-01` was run live. Its first attempt (`run-e47eb17293749f0bb1e6b7180cee0121`, log kept in the session scratch only) failed A01-03: both sibling cases were refused with "Settle the retained management restore before reconciling control" instead of the expected port and name refusals, because `managementRestoreIdle` treated a scope whose root does not exist as unobservable, not idle. `src/Prodbox/Control/ManagementRestore.hs` now reports idle when the root is absent (any other unobservable state still is not), with a unit test in `test/unit/DeploymentScopeTests.hs`. Two further attempts failed only A01-08's `preparation.image-absent`, because the previous run had left the pinned node image loaded; after the dangling image was pruned the next attempt passed all seven cases with exit 0, which also means the Phase 1 runner registered its root (`test storage` showed `run-8c1193d0f96a742e6c376e86f15c1ed0` as registered). `test cleanup` then refused ("could not prepare or retire the runtime build context in the selected root") because a Phase 1 root has no `service-images` directory for the cleanup's runtime-image build; `buildRuntimeImageInScratch` in `src/Prodbox/Control/BrokerDeploy.hs` now creates that directory first. The retry retired the root, including its root-owned `a01-02-marker`, through the supported container path ("The test root is absent and its cleanup receipts are retained"). The three failed attempts' roots (`run-e47eb172…`, `run-5d383a98…`, `run-fc90770a…`) and their second scopes remain unretired and unregistered; they are my own uncited leftovers awaiting per-root proof. Phases 2, 2-broker, 4 and 5 registration is still unobserved live, so L23 and P06-T07 stay open.


**2026-12-12 — L23/L26: Phase 4 and Phase 5 cannot be launched through `test run`.** `prodbox test run phase-04` exits 1 with "The Phase 4 scenario requires --config for a fresh test identity": a fresh root, its imported node archive and kind tool, and the test Vault password are prepared today only by the hand-written launchers that L26 removes. The registration added to `Phase04Runner.hs`, `Phase05Runner.hs`, `Phase02Runner.hs` and `Phase02BrokerRunner.hs` is therefore unobserved live, and observing it needs either a product launcher (P06-T09, L26) or a hand-launched run that cannot count as qualifying evidence. Phase 2 and Phase 2-broker have no `test run` suite at all.


**2026-12-12 — P06-T09 (L26) first slice: `test run phase-06` prepares its own fresh root; the cold replay passed through it and its root retired by the supported path.** `src/Prodbox/Test/FreshTestRoot.hs` (first written as `Phase06Fresh.hs`, since renamed) replaces the hand-written Phase 6 launcher for the default workflow. Without `--config`, `prodbox test run phase-06` allocates a fresh identity and ports on the loopback address, enrolls it through the public `config setup --fresh-test --registry-host-port`, acquires and imports the pinned node archive and kind tool through the reviewed preparation paths (`prepareFreshNodeArchive`, `prepareKind`), declares the full platform catalog in the retained config (atomic replace, mode 0600), validates it publicly and runs the existing scenario; the test Vault password is still read from standard input. A physical LAN address is not part of this workflow, so P06-T03 and A06-05 are unchanged. `step` now also prints a bounded one-line exit code and diagnostic start for a failed public command.

Records are in `.build/phase6-fresh-20261212c/`. The first launch (`run-2f2f81d17e15ed8cb9e574db97407806`) stopped at "kind reconcile failed" with the node bootstrapped and then torn down; the cause was not captured (the detail line did not exist yet) and a replayed `control reconcile` on that root only reported the teardown records, so the cause is **undiagnosed**; an identical retry passed. Two later launches were refused at admission before any effect (28,591,742,976 and 29,379,219,456 bytes available against the roughly 29.46 GB admission), because the preparation itself draws about 0.4 GB first. Space was recovered by Docker image removal by ID (two stale runtime builds, then the last one) and by removing five never-registered leftover roots of this session as exact settled leftovers: no container or network, no mount, no foreign-owned entry, not cited; their non-secret records are copied to `.build/phase6-fresh-20261212a/` and `.build/phase6-fresh-20261212b/` with hand-action records (the Phase 1 failed roots `run-e47eb172…`, `run-5d383a98…` and `run-fc90770a…` hold root-owned entries and remain). The passing launch, `run-ec97892b2f25d4e71ad4403ec6d6ae6f`, ran the whole catalog (`phase-06.log`, `scenario.rc` 0; available bytes 29,400,088,576 before, 17,241,661,440 lowest, 17,419,743,232 after), registered its root, and `test cleanup` retired it ("The test root is absent and its cleanup receipts are retained") with about 3.5 GB including workload-owned data and no container left. Phase 4 and Phase 5 still have no such launcher, so their registration remains unobserved and L26 and P06-T09 stay open.


**2026-12-12 — P06-T09 (L26) second slice and P06-T07 (L23): `test run phase-04` and `phase-05` prepare their own fresh roots; both registered and retired live.** The fresh-root preparation became `src/Prodbox/Test/FreshTestRoot.hs`, parameterized by whether a registry port and the platform catalog are declared, and `phase-04`, `phase-04-reply-loss`, `phase-04-recovery`, `aws-iam`, `phase-05` and `aws-lifecycle-canary` now use it when no `--config` is given (the hand launchers' systemd memory scope is not reproduced). The launcher sets `XDG_RUNTIME_DIR` when unset, because the scoped Provider and Authority workers start through the user service manager.

Records are in `.build/phase6-fresh-20261212d/`. The first `phase-05` launch (`run-0f7463f57eec757cbc87d38c38810b08`, `phase-05-attempt1-no-runtime-dir.log`) ran without that variable and failed at the Provider credential exercise ("Provider Worker refused"; the replayed command printed "Failed to connect to bus: No medium found"), leaving a real admitted-pending Authority operation (`registered-slot/100/generation/1:1`) and a live Provider IAM principal. The public `status` reported admitted-pending, and `delete --yes` refused with "deletion needs a settled, known operation history ... Nothing was changed". With the runtime directory set, replaying `admin aws credentials reconcile` and then `admin aws credentials privileges --exercise` settled the operation (`admitted-settled`), `delete --yes` retired the AWS resources with "AWS reports user absent, access keys 0, inline policies [], role absent" and "aws-retirement-confirmed", and `control delete --yes` removed the node, volume and network with no container or network left. Only prodbox commands were used for the AWS mutation; no hand cleanup. This observes that a pending cloud operation blocks deletion and keeps the management plane for recovery, but it is not the component-delete case A06-04 names, so A06-04 stays open.

After the fix, `phase-05` (`run-df72e9df273e0de81720313da6be7fff`, `phase-05.log`, exit 0) and `phase-04` (`run-2d7b3fb7e0cb1c16511b3113c55f75b9`, `phase-04.log`, exit 0, cases 1 and 2 satisfied) each ran live against the real test AWS account, ended with their exact cleanup confirmed, and registered their roots (`test storage` listed both as registered). `test cleanup` retired each ("The test root is absent and its cleanup receipts are retained"), 1.37 GB each. The Phase 1, Phase 4, Phase 5 and Phase 6 runners now all show a live registration; Phase 2 and Phase 2-broker have no `test run` suite, so their registration stays unobserved, and L23, L26, P06-T07 and P06-T09 stay open.


**2026-12-12 — P06-T07 (L23): `phase-02` and `phase-02-broker` became named suites; the broker scenario registered and retired live, the Phase 2 scenario failed twice on a Docker kill timeout.** `src/Prodbox/TestRunner.hs` now lists `phase-02` and `phase-02-broker` and prepares their fresh roots through `FreshTestRoot` when no `--config` is given. `phase-02-broker` passed all five cases with exit 0 (`.build/phase6-fresh-20261212e/phase-02-broker.log`), registered its root, and `test cleanup` retired it (1.25 GB). `phase-02` passed cases 1 to 4 and 6 to 8 twice but case 5's cleanup failed both times (`phase-02-attempt1.log`, `phase-02-attempt2.log`): the last `control delete --yes` left the node container exited with a recorded removal result, and later `control delete --yes` refused with `NodeRemoveAttemptRefused`. The Docker daemon journal (`dockerd-journal-excerpt.txt`) shows the cause: "Container failed to exit within 10s of kill - trying direct SIGKILL", then the `DELETE /containers` handler returned "could not kill container ... did not receive an exit event" and the container exited one second later; the node does not die within Docker's 10 second kill window after the Vault and MinIO restarts of case 5 (daemon 29.10.1). Prodbox recorded that non-204 reply as the removal result, and the retry predecessor (`observeKindNodeRemoveRecoveryPredecessor` in `src/Prodbox/Control/KindNodeCreateIntent.hs`) requires the result to be missing, so a recorded error reply cannot be retried through the product. The two exact containers and their networks were removed by id as hand actions (`hand-action.txt`; the roots `run-801be190b8e863519e4c550370c0a984` and `run-38c289579285a9a0ca6ebd6e805988b1` stay as failed evidence, unregistered). This is an unresolved Phase 2 live regression (retry of a recorded non-204 node removal), not yet fixed or mutation-covered, and Phase 2's registration is therefore unobserved. L23, P06-T07 and A01/A02 reruns stay open.


**2026-12-12 — P06-T07 (L23): a node removal that the daemon answered with an error is now retried, and `phase-02` passed live and retired.** `nodeRemovalMayRetry` (`src/Prodbox/Control/KindNodeCreateIntent.hs`) names the recorded initial results that leave the removal to the distinct retry record: no result, an unconfirmed outcome, or a 5xx daemon reply (a 2xx or 4xx reply, a conflicting, invalid or unobservable record never retries). The retry predecessor in `observeKindNodeRemoveRecoveryPredecessor` and the absence read-back in `observeRecordedNodeAbsent` (`src/Prodbox/Control/KindNodeRemovalReadback.hs`) use it, and `control delete` (`src/Prodbox/Control/Delete.hs`) runs the retry pass in the same invocation when the first removal returns such a reply, after which absence is still read back independently. A unit test covers the predicate. Editing the two bound files rebound four reviewed mutations; all four campaigns were rerun in isolation and killed: `M01-failed-removal` by `delete.rejects_failed_removal`, `M01-receipt-only-removal` by `delete.requires_independent_removal`, `M01-unconfirmed-node` by `delete.rejects_unconfirmed_node` and `M01-foreign-control` by `delete.rejects_foreign_control`. The new retry rules have no mutation of their own yet.

The same `phase-02` scenario that failed twice at case 5 then passed all eight cases with exit 0 (`.build/phase6-fresh-20261212e/phase-02-after-retry-fix.log`), registered its root, and `test cleanup` retired it (1.25 GB); the daemon's slow kill (its own 10 second window) is environmental, and the product now recovers from it. Phases 1, 2, 2-broker, 4, 5 and 6 have each been observed registering and retiring a root live. Two process notes: the campaigns require the pinned node image in the Docker daemon, which a scenario run leaves behind and which my earlier dangling-image prune removed (it was reloaded by running `phase-02-broker`), so that prune should not be repeated; and the node image archive cannot be loaded with `docker load`. L23 and P06-T07 stay open for the retention-record step and the old-root backlog.


**2026-12-12 — P06-T10 (L27) observation: settled campaigns retire their dependency copies.** The five campaigns run this session (`M01-failed-removal`, `M01-receipt-only-removal`, `M01-unconfirmed-node`, `M01-foreign-control`, `M09a`) each printed "Retired the settled campaign's dependency copy." and left about 132 KB under `.build/mutants/<id>`, against about 1.7 GB for each of the 56 older campaigns, which predate the retirement and remain. Retiring those older roots needs a citation search per campaign first, so it stays open; the manifest fields and the Phase 0 to 5 availability notes of P06-T10 also remain. M09a was rebound after `src/Prodbox/Control/PlatformCatalog.hs` changed (new source, patch and candidate digests in `DEVELOPMENT_PLAN/mutation_cases.md`) and killed again by `services.preserves_data_binding`.

**2026-12-14 — Storage refactor: each phase owns its resources' storage
lifecycle.** The 2026-12-08 policy placed admission, retirement, reclamation and
evidence retention for every phase here, together with reruns of the Phase 1 to
5 scenarios. A later phase therefore owned the cleanup of resources that earlier
phases create, and earlier phases could not be revalidated without this one. Its
one-way rules also left the host at 23.6 GB free, with an agent stopped for
about 1,900 turns.

On 2026-12-14 the operator decided that test results are transient and that the
phase files' summaries are the record. The plan was then reordered under the
[standards](development_plan_standards.md#execution-order-and-authority):
- [Phase 1](phase_01_cli_contexts_kind_and_evidence.md) owns the generic
  lifecycle: P01-T09 to P01-T12, A01-09, A01-10, M16, L23, L26 and L27.
- Phases 2 to 5 own their extensions and reruns.
- This phase keeps only platform storage: P06-T07 to P06-T09, A06-08, A06-09,
  M14, M15 and L25.
The dated storage entries above remain as the history of what was built and
observed; their code is reused by those owners.

Three scope decisions are recorded:
- The shared test store (the former P06-T08 and L24) is withdrawn. Automatic
  retirement makes per-run copies transient, the budget holds without it, and a
  store kept across runs would contradict A01-08's clean start.
- The failed-root window and caps are agent-chosen defaults in the storage
  contract, not operator inputs.
- The operator re-scoped P06-T03 and A06-05. Intended LAN reachability is shown
  by a read-back of the listener bound to the host's LAN address, plus real
  requests from a container on a separate Docker bridge. A physical LAN peer is
  a recorded practical limit of this Wi-Fi-only single-machine host.

Two corrections:
- The 2026-12-12 note that 56 older campaigns held about 1.7 GB each was wrong:
  9 campaigns held 9.41 GB, and the rest held only records.
- On 2026-12-13 a dangling-image prune raised available space from 17.0 GB to
  17.9 GB, and removing per-run mirror tags raised it to about 22.5 GB. Neither
  action was recorded at the time.

The 2026-12-14 one-off host cleanup is recorded in Phase 1.

## Implementation tasks

- [x] **P06-T01** — Deploy gateway, Keycloak and its PostgreSQL, VS Code, API, Redis, websocket, MinIO, registry:2, Percona operator, MetalLB, Envoy Gateway, cert-manager and retained Pulsar broker/client/topic behavior from one typed catalog. All 13 component controllers and workloads converged in the fixed-replica replay. The matching Keycloak import and live token results are recorded separately above.
- [x] **P06-T02** — Node registry mirrors, independent bootstrap, and image publication and retention delivered through scoped reconciliation. The A06-02 follow-up verifies the retained manifest and uncached pulls before and after node recreation.
- [ ] **P06-T03** — Implement the fixed MetalLB kind-network pool and explicit host ingress mappings into Envoy. Observe Docker-network and host connectivity, and intended LAN connectivity as the operator re-scoped it on 2026-12-14: a read-back of the listener bound to the host's LAN address and real requests from a container on a separate Docker bridge. A physical LAN peer is a recorded practical limit of this single-machine host. Do not inherit RKE2 LAN assumptions.
- [x] **P06-T04** — Extend real resource governance and NetworkPolicy from management to the complete application projection, including simultaneous transient workers, actual persistence and service readiness.
- [x] **P06-T05** — Expose services diagnostics and component desired-state reconcile/delete through shared handlers. Deletion changes the selected specification atomically so ordinary reconcile does not recreate it; temporary stop/restart is explicit. Observed live in the 2026-12-10 diagnostics replay above; M09b is the negative control for deletion.
- [x] **P06-T06** — Exercise real SQL/object/auth/API/Redis/websocket/VS Code/Pulsar interactions, failure/recovery, data through node recreation, full load, gateway role configuration and M09. Ordinary cloud delete retains and reports local scope accurately. Verified in the 2026-12-10 ordinary-delete replay above, with A06-06 for the Gateway role configuration and the 2026-12-09 M09 kills.
- [ ] **P06-T07** — Register the platform's storage in the Phase 1 lifecycle. Charge each component's write threshold, such as BookKeeper's 5 percent floor, only to the filesystem that holds its data, through the Phase 1 reservation. Keep stage fences before components with write thresholds, and replay a fenced operation under its original ID (`src/Prodbox/Control/PlatformRetainedStorage.hs`, `src/Prodbox/Test/Phase06Runner.hs`). Replace the `coldLaunchDrawBytes` placeholder with the measured per-filesystem full-catalog demand. `test run phase-06` uses the Phase 1 admission and automatic retirement.
- [ ] **P06-T08** — Bound the platform image store. Evict `.build/platform-images-v1` entries that no current catalog or pin names, through the existing eviction planner (`src/Prodbox/Control/SharedStoreEviction.hs`), and remove the `platform-load.tar` staging file after publication. Removes L25.
- [ ] **P06-T09** — Measure the full-catalog budget. Run a cold replay of `test run phase-06` through the lifecycle and record before, peak and after bytes per filesystem. Record the host budget as a dated summary: the caps, held roots, one admitted run and every write threshold must fit within the filesystem with margin.

Gateway config generation is delivered through `dev config gateway OUTPUT_PATH` in this phase, using the same validated context and role-config builder; Phase 9 only extends fault/reload scope.

## Implementation notes

Survey (2026-11-27), read from source and by running help, no code changed.

- The existing component path is the RKE2-era `charts` command group
  (`charts list/status/reconcile/delete`). It requires the production repository
  config and a repository `prodbox.dhall` (it refuses without one), and renders
  Helm values through `Lib/ChartPlatform.hs`, so it cannot target a selected kind
  scope. Helm 4.3.0 and kind are installed on this host.
- The kind-scoped precedent is `Control/Services.hs` (MinIO, Vault, the `mc`
  client): hand-written manifests applied under the scope's kind lease, a
  per-attempt journal (`ServiceAttempt` records), pinned image digests loaded
  from the local Docker store, and read-back before reporting success.
  `Control/AuthorityDeploy.hs` repeats that shape for the Authority. P06-T01 needs
  the same shape generalized to one typed catalog of the thirteen components,
  rather than a hand-written module per component.
- The target commands do not exist: `admin services reconcile/delete` (P06-T05)
  is absent from `admin`, and the desired-state record that makes a deletion
  stick across an ordinary reconcile has no store yet.
- Image delivery is the gate for every component. Only the MinIO, `mc`, Vault
  and runtime images have pinned digests and a local-store source today; none of
  the application images (Redis, Pulsar, Keycloak, PostgreSQL, registry:2, the
  Percona operator, MetalLB, Envoy Gateway, cert-manager) are in the local Docker
  store, and public registries have withdrawn images before (MinIO), so P06-T02
  (digest pinning, a local source, node registry mirrors, uncached-pull proof)
  precedes P06-T01 in practice.
- **First slice delivered (2026-11-27): the pinned-image table.** An availability
  and digest audit of every public image source named in
  `ContainerImage.requiredPublicImageMirrors`, plus `registry:2` and the two Envoy
  images, resolved all 21 sources with manifest-list digests from this host today
  (`docker buildx imagetools inspect`; log `.build/phase6-image-audit-20261127.log`,
  SHA-256 `1d610612c44d0ecdf7894f8b56f7202a16216c6ce8c3f09934e90bc43d890ac1`). `Prodbox.PublicImagePins` records those digests, and unit tests
  (`P06-T02 public image pins`) require a well-formed digest for every mirror
  source and for the node registry image (the bootstrap-managed MinIO and `mc`
  images are exempt because their own store pins them), reject duplicates and
  unreferenced pins, and refuse malformed digests. A pin is a claim about that
  source at that time. Not done: the local source and node registry mirrors
  (images are not yet in the local Docker store), the uncached-pull proof, and any
  component deployment; the pins are not consumed by a deploy path yet.
  The canonical `dev check` exited 0 with the table and tests (`.build/phase6-gate1-20261127.log`, SHA-256 `96e9fa8db36cd5d21f5b85af284630fcb2cdd5b5839d568732f1645c9416fb3d`).
- **Second slice delivered (2026-11-27): local-store acquisition.**
  `Prodbox.Control.PlatformImages.ensurePinnedImage` acquires one pinned image:
  already present, else load a retained archive after re-checking its checksum,
  else pull by digest and retain a checksummed archive, with an image-ID sidecar.
  Exercised live against the local Docker daemon with the curl pin, through a
  scratch program calling the library: (1) pull from the registry and archive,
  (2) already present, (3) delete and load from the archive, (4) a wrong digest is
  refused by the registry, (5) a tampered archive is rejected and the image is
  re-pulled and the archive repaired rather than loaded, (6) present afterwards
  (`.build/phase6-imagestore-proof-20261127.log`, SHA-256 `249f71cd333c8e636f84d6e6797cd840861e5be7c5abbfbb173eae8592b12a04`). Two defects
  were found and fixed by that run: a loaded archive loses its repo digest, so
  a digest read-back cannot verify it and the recorded image ID (a hash of the
  image configuration, stable across save and load) is what is verified; and a
  lazy `readFile` of the checksum sidecar left the file locked against its own
  rewrite. Pure parts are unit-tested (5 tests in the `P06-T02` groups). Not
  done: this is a library with no public command (image delivery is part of
  `reconcile --target local`), it covers one image so far in the live proof, and
  loading onto the kind node, the registry:2 deployment and the node mirrors with
  an uncached-pull proof remain.
  The canonical `dev check` exited 0 with this module and its tests (`.build/phase6-gate2-20261127.log`, SHA-256 `de1c5e11e10bd1340efce762952b1763e3e8394fda19bc09d1d9e8eff84ef6ad`). `ServiceSupport.importImageStep` already loads an image onto the node and is the next piece to reuse.
- Next: a local-store loader for the pinned images (pull by digest, retain, tag,
  load onto the kind node) with a read-back, then `registry:2` and the node
  mirrors.

- **Third slice delivered (2026-11-27): `registry:2` on kind with uncached node
  pulls.** `Prodbox.Control.PlatformRegistry` renders the registry (namespace
  `platform-registry`, one Deployment that never pulls, blobs on the retained
  scope-root directory `/var/lib/prodbox/registry-data`, `redirect.disable` set,
  NodePort 30080) and loads a pinned image into the node's containerd from the
  retained archive under a stable name `prodbox.local/platform/NAME:DIGEST12`.
  Live on a fresh kind scope, driven by a scratch harness that calls the library
  and kubectl/docker (`.build/phase6-registry5-20261127.log`, SHA-256 `7a91bc901c9a042415c9c150fa563c648c1c45df61386ae3dce48492ae2b1de2`,
  operator SHA-256 `72bf77409cf805ec7fc6ffc3e4e1fce14b2fb65ee8f9f2a84dfdc78a21fd5a3c`; the harness is not a public command): the registry
  image was loaded into the node from its pinned archive, applied and rolled out;
  the host port answered `{}` on `/v2/`; the curl pin was pushed through the
  host port and listed in the catalog; the node's containerd copies were removed
  with `--sync` and `crictl pull 127.0.0.1:30080/prodbox/curl:8.11.0` then
  succeeded, with the registry's own access log showing the new manifest and
  blob requests; after deleting the registry Pod, the replacement still listed
  `prodbox/curl` (retained storage) and a second uncached node pull succeeded
  through it; supported `control delete` afterwards. Earlier runs of this
  harness found and fixed three defects: `docker cp` into the node's `/tmp`
  (tmpfs) silently does not land, so the archive is staged under `/root`; a node
  that already holds an image is not an uncached test, so the proof removes every
  containerd name and the content first; and a counter that ignored `HEAD`
  requests made a valid second pull look like it bypassed the registry.
  Decision: blobs use the retained filesystem directory, not a MinIO S3 backend.
  The documents say the registry and MinIO backend exist on both targets without
  fixing the registry's storage class, the directory is retained across node
  recreation by the same mount that holds Vault and MinIO data, and it avoids
  minting a MinIO user and Vault credential path for this slice; revisit if the
  EKS parity work needs S3 semantics. Not done: no public command wires this yet
  (it belongs to `reconcile --target local`), no node-recreation retention proof,
  no image publication of the other pins, no containerd registry mirror
  configuration (loopback needed none for plain HTTP on this node), and no
  NetworkPolicy or resource governance on the registry (P06-T04).
  The canonical `dev check` exited 0 with the module and its tests (`.build/phase6-gate3-20261127.log`, SHA-256 `67baa69e819501967d48b731a2818402a7d67dbb31a84f48fa8b858983d2fea5`).

- **Fourth slice delivered (2026-11-27): the typed catalog and Redis through the
  registry.** `Prodbox.Control.PlatformCatalog` is the typed component list (the
  registry and Redis so far), giving each component a name, a namespace, its
  pinned image sources and a pure manifest; unit tests require every component
  image to be pinned and names and namespaces to be distinct. Redis is rendered as
  the cache the replaced chart was (one replica, no persistence, TCP probes,
  limits) in namespace `platform-redis`, pulling the published reference
  `127.0.0.1:30080/prodbox/redis-mirror:7.4.2`. `publishImage` tags and pushes a
  pinned local image to the registry. Live on a fresh kind scope, in the same
  harness run as the registry proof above (`.build/phase6-redis1-20261127.log`,
  SHA-256 `b49205bd96f0453723cd0d198363e3ae82d5119dd43aec905f40204bf34e4191`): the pinned Redis image was acquired and pushed through the host
  port and listed in the catalog; the node held no Redis image; the Deployment
  rolled out and the registry's access log shows 22 new manifest and blob
  requests for it, with the Pod's image field equal to the registry reference;
  `PING` answered `PONG` and `SET`/`GET` round-tripped; after deleting the Pod the
  replacement answered `PING` and, as configured, held no data. Not done: this
  has no public command, Redis has no NetworkPolicy or capacity-plan resources
  (P06-T04), the websocket client interaction that uses Redis is not exercised,
  and the other eleven components are not in the catalog.
  The canonical `dev check` exited 0 (`.build/phase6-gate4-20261127.log`, SHA-256 `9b5f53f3b4867d6bc0a8b4a6c79e01bb3fe7492e3bdb9831da95ad7781fb5a00`).

- **Fifth slice delivered (2026-11-27): Helm delivery and cert-manager.**
  `Prodbox.PublicChartPins` pins the cert-manager chart archive by SHA-256
  (measured with `helm pull`, Helm 4.3.0; the OCI manifest digest was
  `sha256:be0fbcfc39960d0393d6cad446fce654f3e6a8ee5a44bc7d601dda6813f230e0`),
  and `Prodbox.Control.PlatformHelm` retains the archive only after its checksum
  matches, then runs `helm upgrade --install --wait` with values on standard input
  and Helm's cache, config and data directories private to the scope root, so no
  operator Helm state or kubeconfig is read. The catalog gained `PlatformCertManager`
  (namespace `cert-manager`, the five pinned images, values taking every image from
  the platform registry with CRDs installed by the chart). Live on a fresh kind
  scope after the registry bring-up (`.build/phase6-certmanager1-20261127.log`,
  SHA-256 `a1a9c6a3cb262b2a1a554c7e7fbe2a10989ff8fe201a163c1933fac29f483028`): the five pinned images were published and the registry catalog
  listed all five; Helm installed the retained, verified chart; the Pods ran only
  `127.0.0.1:30080/prodbox/cert-manager-*-mirror` images; the CRDs existed; a
  `ClusterIssuer` of type selfSigned and a `Certificate` became Ready and the
  issued secret decoded (with `openssl`) to a certificate whose subject equals its
  issuer with the requested DNS name; the negative control, a `Certificate` naming
  a missing issuer, stayed not Ready. Not done: this is a scratch harness over the
  library (no public command), ACME and DNS-01 are not exercised (they need a
  domain and AWS, Phase 7), and the other nine components are not yet in the
  catalog. The canonical `dev check` exited 0 (`.build/phase6-gate5-20261127.log`, SHA-256 `41ebbea30cc799f2ab90d5920e1bb221bed9e2b8cf969b08589285b62b84966a`).

- **Sixth slice delivered (2026-11-27): MetalLB.** The chart pins now cover
  classic repository charts (`chartPinRepository`) and include MetalLB 0.14.9 and
  the Envoy Gateway chart v1.7.2 (archives measured with private Helm directories).
  The catalog gained `PlatformMetalLb` (namespace `metallb-system`, controller and
  speaker from the platform registry, FRR/BGP off) and `kindMetalLbPool`, which
  derives an address range from the kind Docker network's IPv4 subnet (`/16` and
  `/24` only, anything else refused; the first run failed because the network lists
  an IPv6 subnet first, and the proof now selects the IPv4 one). Live on a fresh
  kind scope (`.build/phase6-metallb2-20261127.log`, SHA-256 `2ac05a7287d5a86f0205c98c82212dabf00cfda88226c5d8dc8bd925dbef22d1`): the Pods ran
  only registry images; a `LoadBalancer` Service received `172.18.255.200` from
  the pool `172.18.255.200-210`; the host fetched the registry's `/v2/` through
  that address on port 5000; a Service requesting `203.0.113.77`, outside the pool,
  received none. Not done: only the layer-2 path on the Docker network is proven
  (not the production 443/HTTPS publication), there is no public command, and
  Envoy Gateway, the gateway workload and the other components remain.
  The canonical `dev check` exited 0 (`.build/phase6-gate6-20261127.log`, SHA-256 `5031b1f1aae9ba11842921b7b25779458310d9873ce5c8207108123a024c78bd`).

- **Seventh slice delivered (2026-11-27): Envoy Gateway on MetalLB.** The catalog
  gained `PlatformEnvoyGateway` (namespace `envoy-gateway-system`; control-plane
  `v1.7.2` and data-plane `distroless-v1.37.0` images from the registry) and
  `envoyEdgeManifest` (an `EnvoyProxy` naming the registry data-plane image, a
  `GatewayClass`, an HTTP `Gateway` and an `HTTPRoute`). Live on a fresh kind scope
  with the registry and MetalLB (`.build/phase6-envoy2-20261127.log`, SHA-256
  `a29c77ee3f06063cee0a52b416303a033a3be8a9f995471caeec0601926604e5`): the controller Pod ran the registry image; the Gateway became Programmed
  with MetalLB address `172.18.255.200`; the proxy Pod ran the registry
  `envoy-proxy-mirror` image (plus the registry gateway image as its shutdown
  manager); the host fetched the registry's `/v2/` through `172.18.255.200:80` via
  the HTTPRoute; after the HTTPRoute was deleted the edge answered 404. The first
  run failed only on an over-strict assertion of mine (the proxy Pod also runs the
  gateway image). Not done: HTTPS/TLS listeners, SecurityPolicy JWT, the public
  hostname and certificate wiring (these need cert-manager issuers and DNS), and
  the remaining components.
  The canonical `dev check` exited 0 (`.build/phase6-gate7-20261127.log`, SHA-256 `14f66b2f8a5e5269e5234d5de7a6274bee39fd3a0519e31dff60a249725dea2c`).

- **Eighth slice delivered (2026-11-27): the Percona PostgreSQL operator and a
  cluster.** Chart pins gained `pg-operator` 2.9.0 (SHA-256 measured with
  `helm pull`). The catalog gained `PlatformPostgresOperator` (operator,
  distribution and pgBackRest images from the registry) and
  `postgresClusterManifest`, a single-instance `PerconaPGCluster` with a pgBackRest
  repository volume. Live on a fresh kind scope (`.build/phase6-pg2-20261127.log`,
  SHA-256 `a45142ce361e77dfde9073c49320334b8e0854237a13a77df13a6e76f43b70a2`): the operator and every cluster Pod ran registry images; the
  cluster reached `ready`; as the operator-created user a row was written and read
  back through `psql`; a wrong password was refused; the row survived deleting the
  primary Pod. The first run failed only on my guess at the primary Pod's label
  (`role=master`; the operator uses `role=primary`). Not done: the three-replica
  synchronous topology and PgBouncer of `charts/keycloak-postgres`, Vault-owned
  passwords, backups to MinIO, and Keycloak itself. MinIO is not in the catalog
  because its public images are withdrawn (see the MinIO memory note); that source
  decision is the operator's.
  The canonical `dev check` exited 0 (`.build/phase6-gate8-20261127.log`, SHA-256 `c174b9abf8341db156b2078c4ba3426b567babfd3e97c00cd0d65b6cf288062e`).

- **Ninth slice delivered (2026-11-27): Keycloak on the PostgreSQL cluster.** The
  catalog gained `PlatformKeycloak` and `keycloakManifest`: Keycloak 26.0.0 from the
  registry image, database coordinates taken from the operator's user Secret and the
  bootstrap administrator from a caller-supplied Secret (no literal credentials in
  the manifest; a unit test holds that). Live on a fresh kind scope
  (`.build/phase6-kc1-20261127.log`, SHA-256 `231243424898f5692992b6d6a84d2fb4ffffa68df8b2f049ff2ccecdf1ec0f34`), in the same run as the
  PostgreSQL proof: Keycloak became ready on the registry image; the master realm
  issued an admin token; a wrong password was refused with 401; a realm created
  through the admin API was found by an independent `psql` read in the PostgreSQL
  database; after replacing the Keycloak Pod the administrator and realm persisted.
  Not done: this is not `charts/keycloak` (no Vault-read secrets, the prodbox realm,
  OIDC clients, SMTP, `--hostname=https://<host>/auth`, NetworkPolicy), and it ran
  in development-grade HTTP behind no edge. The Vault-dependent parts wait for the
  Vault component.
  The canonical `dev check` exited 0 (`.build/phase6-gate9-20261127.log`, SHA-256 `9cfa87318b6a7761ee06abb16a75dd2a0259f1a76621e34bf7d3355dfeb1f12c`).

- **Tenth slice delivered (2026-11-27): Pulsar, with a measured open defect.**
  The catalog gained `PlatformPulsar` and `pulsarManifest` (the standalone broker
  of `charts/pulsar` as one StatefulSet on the registry image, with a data volume).
  Live on a fresh kind scope (`.build/phase6-pulsar6-20261127.log`, SHA-256 `855816c27ff12d73bfd8c246b342b408132aa152f160e74dcf73fa33d158e62b`):
  Pulsar became ready on the registry image; a message produced to a topic with a
  durable subscription was consumed through that subscription; a subscription
  created afterwards did not receive it. **Restart durability is NOT proven and
  was observed failing:** after deleting the Pod the broker did not become ready
  within 240 s. Four earlier runs measured why: each start logs
  `Starting new bookie on port: <random>` (35263, 41439, 43333) and the restarted
  broker answers health checks with `Bookie handle is not available - ledger=2`,
  so the persisted ledgers belong to a bookie that no longer exists. Adding
  `--bookkeeper-port 3181` to the command did not change the port, so that flag is
  not the fix; `charts/pulsar` has the same shape and the same defect. An earlier
  pair of runs also failed for an unrelated reason, host disk at 99% causing
  kubelet trouble; I removed all but the three newest `.build/mutants` run
  directories (gitignored campaign leftovers, no process using them), freeing
  54 GB. Owned by this phase and open: find the setting that fixes the bookie
  identity across restarts (candidate: bookie id by host name, or running
  bookkeeper and the broker as separate workloads), then prove a message survives
  a Pod restart.
  Reproduced and narrowed locally in Docker the same day (`docker.io/apachepulsar/pulsar:4.0.2`,
  named volume, 512 MB heap): a restart on the same container address recovers,
  but a restart after the container's address changed (a second container took the
  old address in between) leaves the broker not ready, matching a Pod being
  rescheduled with a new IP. The bookie registers as `<pod IP>:<random port>` in
  the log (`RegisterBookie 172.17.0.2:43455`). None of these changed that, each
  tested with the address change: `--bookkeeper-port 3181`;
  `PULSAR_PREFIX_useHostNameAsBookieID=true` with and without a fixed container
  host name; `PULSAR_PREFIX_bookkeeperUseHostNameAsBookieID`; `--advertised-address`;
  all combinations of the above. So the standalone launcher does not take the bookie
  identity from these settings; the next candidates are a mounted configuration
  file read by the embedded bookie, or splitting metadata, bookkeeper and broker
  into separate workloads. Same day, also measured: a mounted `bookkeeper.conf`
  with `useHostNameAsBookieID=true` and `bookiePort=3181` (the file already says
  3181) changes nothing for the embedded bookie, so that candidate is closed. The
  split (`bin/pulsar zookeeper`, `bin/pulsar bookie` with a host-name bookie id,
  `bin/pulsar broker`) is the remaining candidate; a first local attempt failed
  before reaching the question, at `initialize-cluster-metadata` with
  `ConnectionLoss` to the ZooKeeper container, which was itself healthy in
  isolation, so the harness (start order or the single-node ZooKeeper
  configuration) is unfinished and nothing is proven about the split.
  The canonical `dev check` exited 0 (`.build/phase6-gate10-20261127.log`, SHA-256 `1457f1bc2c595ce20821631d4d5e1f6969523fa25146064e5b83a09253d76b08`).

- **Pulsar restart defect closed (2026-11-27).** `pulsarManifest` now renders three
  StatefulSets on the registry image instead of the standalone launcher:
  ZooKeeper, one bookie with `useHostNameAsBookieID=true` (the bookie id is its
  stable Pod DNS name, not its IP), and the broker, which initialises the cluster
  metadata once. It was first measured locally in Docker: with the bookie's address
  changed between starts, the host-name bookie recovered and the message was read
  back, which the standalone launcher never did. Live on a fresh kind scope
  (`.build/phase6-pulsar7-20261127.log`, SHA-256 `7bdeb6d79b51f907d3b835beb787c7a2f7a6c3e0fda9de140bad5befa14ce94e`): all three Pods ran the
  registry image; a message produced to a topic with a durable subscription
  survived deleting every Pod at once, with every Pod getting a new address
  (`10.244.0.16-18` to `10.244.0.19-21`), and was consumed through the
  subscription; a subscription created afterwards did not receive it. Fixes found
  on the way: a metadata store URL `zk:zk:2181` is mis-parsed when the host is
  itself named `zk` (the client connected to `2181` as an address), and the broker
  needs `apply-config-from-env.py` to honour `PULSAR_PREFIX_` variables. The
  earlier standalone shape (and `charts/pulsar`, which has it) is not restart-safe;
  replacing the chart is part of the cutover. Not done: replicas above one, TLS or
  authentication, the broker and bookie resource plan (P06-T04), and the
  application's use of Pulsar.
  The canonical `dev check` exited 0 (`.build/phase6-gate11-20261127.log`, SHA-256 `f7aaa2c227ea2736a74e1ed5c691ff599784be38585daac997155c4aaac67c03`).

- **First P06-T04 slice (2026-11-27): NetworkPolicy and quota proven on Redis.**
  `redisNetworkPolicyManifest` admits Redis's port only from namespaces labelled
  `prodbox.io/redis-access=true` and opens no egress; `governanceManifest` gives a
  namespace a `ResourceQuota` and a `LimitRange` with default requests and limits.
  Live on a fresh kind scope (`.build/phase6-np1-20261127.log`, SHA-256 `e3b9f4ccbd30ef05a6d165181b08b05b39febb7f2aedf339955abf5e162aa301`):
  before the policy, clients in two namespaces both got `PONG` (so a later denial
  is the policy, not the network); with it, the labelled namespace still got
  `PONG`, a client in another namespace timed out (`rc=124`), and a Pod in Redis's
  own namespace was denied too; with the governance applied, a Pod requesting 6Gi
  was rejected with `exceeded quota` and a Pod with no resources was admitted with
  the defaults `64Mi/512Mi`. Not done: the same policies for the other components
  and the transient workers, DNS and egress allowances where a component needs
  them, and the complete-projection resource plan against a host-fitted capacity.
  The canonical `dev check` exited 0 (`.build/phase6-gate12-20261127.log`, SHA-256 `9b9f12bdb5206058330ce7360d42a949621744ced3cf3c6a9deba951730abeb7`).

- **Node-recreation retention proven for the registry (2026-11-27).** No code
  changed; the proof is a scripted run over the existing library
  (`.build/phase6-recreate1-20261127.log`, SHA-256 `24857614925b4dcc0841c18a12a836431fce65e01b2c31dc8f72bb729f021aa2`). On a fresh scope the
  registry catalog was empty (the negative control: retention cannot come from
  elsewhere); after publishing an image the host directory
  `<scope>/registry-data` held 11,524 KiB. `control delete --yes` removed the kind
  node (no container with the cluster label remained) and left that directory
  byte-count unchanged; `control reconcile` created a new node (same cluster name,
  so the name does not distinguish them; the check is that the old container was
  proven absent in between), the registry manifests were re-applied, the catalog
  still listed `prodbox/curl`, and an uncached node pull through the registry
  succeeded with 12 registry requests. The run then repeated the earlier registry
  and Redis checks and ended with a clean `control delete`. Not done: node
  recreation for PostgreSQL, Pulsar and Keycloak data, which use the
  provisioner's volumes and need the retained-volume mapping to the scope root
  proven separately (the kind `standard` class used in the earlier proofs is a
  node-local provisioner and is not assumed retained).

- **Pulsar data through node recreation (2026-11-27).** The catalog gained
  `retainedStorageClass` and `pulsarRetainedVolumes`: a no-provisioner StorageClass
  and one `Retain` hostPath volume per claim (`data-zookeeper-0`, `data-bookie-0`,
  `data-pulsar-broker-0`) rooted at `/var/lib/prodbox/pulsar/<name>`, the node's
  mount of the scope root; the Pulsar StatefulSets also gained a root init
  container that `chown`s the data to uid 10000 (a hostPath ignores `fsGroup`).
  Live (`.build/phase6-pulsarrc2-20261127.log`, SHA-256 `bbea145a7347fa3608d6798d2bd234c05ef85e323c69ab6e69ccfb472b72949d`): three retained
  volumes bound; a message produced to a durable subscription; 8,408 KiB of
  Pulsar data on the host; `control delete --yes` removed the node (no labelled
  container remained) and the data stayed on the host (8,412 KiB: the brokers
  flush on shutdown); `control reconcile` made a new node; the registry came back
  with its retained blobs (nothing republished) and Pulsar redeployed on the same
  directories; subscription `s1` received the message produced before the node
  existed; a subscription created afterwards did not. The first run failed on my own
  assertion that the byte count would be unchanged. Not done: PostgreSQL and
  Keycloak data through node recreation (the same volume mapping, not yet applied
  to the operator-managed claims), and ownership of the data directories for
  components whose containers cannot run an init step as root.
  The canonical `dev check` exited 0 after one HLint fix (`.build/phase6-gate13-20261127.log`, SHA-256 `f022369aa21159835fb0787496fbcc1490d23b2a3ef6f4fe0fd175a7ae0226e1`).

- **PostgreSQL data through node recreation (2026-11-27).** The catalog gained
  `postgresRetainedVolumes` (two `Retain` hostPath volumes under the scope-root
  mount, 1Gi for data and 2Gi for the pgBackRest repository),
  `postgresRetainedClusterManifest` (claims bound to them by `volumeName`, so
  nothing depends on which claim a volume would match) and
  `ownDirectoriesPodManifest` (a one-shot root Pod that makes a host directory owned
  by a uid, needed because hostPath ignores `fsGroup`; here uid 26, PostgreSQL's).
  Live (`.build/phase6-pgrc2-20261127.log`, SHA-256 `ac46e1a5b0e834c8ca7fb55f395c0fc11cebbeb5b58f448920c25534e7fe1b59`): the cluster reached
  `ready` on the two bound volumes; a row was written and read back; 66,336 KiB of
  data sat under the node's mount; `control delete --yes` removed the node and the
  host directory remained; `control reconcile` made a new node; the registry came
  back with its retained blobs; the operator, volumes and cluster were re-applied;
  the cluster became ready again on the same directories and the row written
  before the node existed read back as 42; a wrong password was still refused. The
  first run failed on my measurement, not the platform: the PostgreSQL files belong
  to uid 26, so the host user's `du` saw 56 KiB; the size is now read inside the
  node. Residue: those uid 26 files cannot be removed by the host user, so the
  scope directory under `.test-data` (run `run-e07689577e6b8f6472a7d2fe9bbf139b`
  and `run-b31d9dd0b7ece8ba076b61cafdf3e7d1`) is left until an operator with the
  rights removes it; scope cleanup of retained-by-another-uid data needs a
  supported path (an in-node removal Pod) before a public delete can claim to clear
  it. Not done: Keycloak (its state is the PostgreSQL data, so the same proof
  applies once Keycloak runs against the retained cluster), a restore from
  pgBackRest, and the directory preparation being owned by a controller instead of
  a scripted Pod.
  Cleanup status (2026-11-27): the 27 scope directories created by this phase's
  live runs (each logged its path; none had a live container) were removed as far as
  the host user can. What remains is root-owned or uid 26 data (registry blobs,
  PostgreSQL files) that only a root removal can delete; an in-container removal
  was refused by the environment's safety check and was not worked around, so
  those directories are left for an operator or a supported in-node removal path.
  The canonical `dev check` exited 0 (`.build/phase6-gate14-20261127.log`, SHA-256 `e2f677bdca408df5029e69ed4ec38a6264bfb519096a5fdddadd6f2f3f6d4872`).

- **Pulsar NetworkPolicy proven (2026-11-27).** `pulsarNetworkPolicyManifest`
  denies all ingress and egress in the Pulsar namespace, then opens only: ZooKeeper
  from the broker and the bookie on 2181; the bookie from the broker on 3181; the
  broker from namespaces labelled `prodbox.io/pulsar-access=true` on 6650 and 8080;
  the broker to ZooKeeper and the bookie; DNS (port 53) for all three. Live
  (`.build/phase6-pnp6-20261127.log`, SHA-256 `1c9f2fe2b19ccc9bb968ad30cb3bb127a345d63e8199fe4d614c91eed86ba205`): before the policy clients in a
  labelled and an unlabelled namespace both produced a message; with it the
  labelled namespace still produced (so the broker, bookie and ZooKeeper still
  reach each other) while the unlabelled namespace and a Pod in the Pulsar namespace
  itself could not; the broker still reached ZooKeeper and could not open a
  connection to `1.1.1.1:443`. Measurement errors of mine on the way, which made
  earlier runs meaningless and are why the final run is the only one cited: the
  client prints its success inside an INFO log line and also prints
  `0 messages successfully produced` on failure, so a bare `grep -c` counted
  failures as successes (a five-minute run "proved" the policy did not work), then
  an anchored pattern missed the real line; the proof now matches a non-zero count
  after a log prefix, and its baseline step (both namespaces succeed before the
  policy) is what makes the later denial attributable. Not done: policies for
  PostgreSQL, Keycloak, cert-manager, Envoy Gateway and the registry, and the
  host-to-broker path that the public edge will need.
  The canonical `dev check` exited 0 (`.build/phase6-gate15-20261127.log`, SHA-256 `561284767383802a16c807ca7a46aaa3dae64a31e1e8485814fd0bfe1f1d3584`).

- **Keycloak through node recreation (2026-11-27).** No code changed; the proof is a
  scripted run over the existing library on the retained PostgreSQL volumes
  (`.build/phase6-kcrc1-20261127.log`, SHA-256 `4ad16b9b5cf911ebebe34a910711ec4413304b84a5d3b0cb4b712f7b95fe5519`). With the cluster ready and a
  row written, Keycloak was deployed against it and the realm `survivor` was
  created through the admin API; 71,956 KiB of data sat under the node's mount;
  `control delete --yes` removed the node and the host directory remained;
  `control reconcile` made a new node; the registry, operator, volumes, cluster and
  Keycloak were re-applied from scratch (a new admin Secret, no Keycloak state kept
  outside PostgreSQL); the row read back as 42, a wrong password was refused, a new
  Keycloak Pod served realm `survivor`, and a realm that was never created was 404.
  That closes the Keycloak retention item, for the development-grade Keycloak
  manifest only, not `charts/keycloak`. The run left a new scope directory
  (`run-7e8e553ef7ca4ce9f079eedcef6645de`) holding uid 26 data that the host user
  cannot remove.

- **First public command (2026-11-27): `admin services list`.** The command tree
  gained `admin services` with one leaf, `list`, which prints the catalog of this
  build: each component, its namespace and every pinned public image as
  `source@digest`, with an unpinned image shown rather than omitted. It consults no
  deployment, cluster or credential, so it needs no selected configuration; it is
  Preserved-disposition row C179 and the parser, help, manual page, completions,
  `documents/cli/commands.md` and the three CLI goldens are regenerated. A unit
  test requires every component and a digest for every image. Not done: the rest of
  P06-T05 (`status` and `logs` against a selected target, and desired-state
  `reconcile` and `delete` through the specification and Authority request), which
  need the component effects wired into `reconcile --target local` first.
  The canonical `dev check` exited 0 (`.build/phase6-gate16-20261127.log`, SHA-256 `fc1a418c67b74b0abf18ab06bdc7d68e00be504cd5e154f4ec198a62bb85cd59`).

- **`admin services status` (2026-11-27).** The second public verb reads each
  catalog component's namespace and Pods from the selected deployment's own
  kubeconfig (`<scope>/control/kubeconfig`, never an ambient one) and reports one of
  four states that are never conflated: not deployed (namespace `NotFound`), `N/N
  Pods ready` or `K/N ... not ready: <names>`, namespace present with no running
  Pods, or unobservable with the reason. Completed Pods are not counted. The command
  exits 1 if any component is unobservable. Disposition row C180. Live
  (`.build/phase6-status1-20261127.log`, SHA-256 `f61d72be61f99a30d1c37cf83b7daaaeb6a6b2485b10e0ca4bb413a3ac83c64c`): on a fresh cluster every
  component reported not deployed; after deploying the registry and Redis those two
  reported `1/1 Pods ready` and the rest stayed not deployed; with Redis scaled to
  zero it reported `namespace present, no running Pods`; after `control delete` the
  command exited 1 with every component unobservable and none claimed as not
  deployed (a dead cluster is not an empty one). Unit tests cover the pod-list
  reader (including malformed input) and require the five rendered states to be
  distinct. Not done: `logs`, and desired-state `reconcile` and `delete`.
  The canonical `dev check` exited 0 (`.build/phase6-gate17-20261127.log`, SHA-256 `8ddf5146cfdec838d49ef64da95f50a70384d604cb81e4590e8877a809fadf98`).

- **`admin services logs COMPONENT [--tail N]` (2026-11-27).** The third public
  verb prints the last N lines (default 50, 1 to 1000) of every container of every
  Pod of one catalog component, prefixed `[pod/<name>/<container>]`, read from the
  selected deployment's own kubeconfig. An unknown name is refused with the
  catalog's names (lookup is by exact name only), an absent namespace is an error
  that says the component is not deployed rather than empty output, and a
  `--tail` outside 1 to 1000 is refused. Disposition row C181. Live
  (`.build/phase6-status2-20261127.log`, SHA-256 `413c049f3acb4af9aaa93a1f94a57dc41e268e15e66d4b7a2946fbd55dc33554`, the same run as the status
  proof): `logs redis --tail 5` exited 0 with prefixed lines including Redis's ready
  message; `logs nosuch` and `logs pulsar` (not deployed) and `logs redis --tail 0`
  each exited nonzero with the specific reason. A registry-lint failure along the
  way (the disposition row listed `--tail` as required; it is optional) is fixed.
  Not done: desired-state `reconcile` and `delete`, which need the component effects
  wired into `reconcile --target local` and the specification and Authority request
  path.
  The canonical `dev check` exited 0 after extracting a helper for a nested-case style rule (`.build/phase6-gate18-20261127.log`, SHA-256 `bdf25cced171f80344612006b096f57b94945845d916297d14093ca7727e41df`).

- **Boundary survey for desired-state `reconcile` and `delete` (2026-11-27, no
  code changed).** Read from source before attempting them. (1) The selected
  `prodbox.dhall` of a test scope carries no component selection: a search for
  `components` in a generated selected file finds nothing. (2) The only component
  graph in the code is the RKE2-era `Prodbox.Config.ComponentGraph` (`ComponentId`,
  dependency edges with readiness probes, `componentReconcileOrder`), hosted by the
  old Tier-0 `parameters`; it names MinIO, Harbor-era registry and the old chart
  set, not this phase's catalog, and it is not part of the new selected
  specification. (3) Contract text says deletion "updates the selected
  specification and Authority request durably before effects" and an ordinary
  reconcile must not recreate a deleted component. Consequence: `admin services
  reconcile/delete` cannot be built honestly by applying manifests, because there is
  nowhere durable to record the selection. It needs, in order: a selection field in
  the generated specification schema (with the `config generate` host fit and the
  Dhall type regeneration), a catalog-to-graph mapping that gives
  `PlatformComponent` its dependency order (registry before every consumer of
  images; operator before cluster; MetalLB before Envoy) in place of the legacy
  graph, an Authority request that records the selection digest before effects, and
  only then the verbs. Those are a design decision, not an implementation detail:
  where the selection lives (the authored Dhall, or an Authority-owned overlay), and
  whether the legacy graph is retired or reused, change the schema and the legacy
  ledger. They are recorded here as the next Phase 6 boundary; nothing in this
  paragraph is closed.

- **Component selection in the specification, read side (2026-11-27).** Following
  the recommendation above (the authored Dhall holds the selection, matching
  `configuration.md`), `Prodbox.Control.PlatformSelection` reads the optional
  top-level `platform` field of the selected Dhall, `platform = { components = [
  "registry", "redis" ] }`, through the same safe selected-source read as the
  bootstrap field. An absent field means the whole catalog; a present field is
  validated for known names, no duplicates, and dependency closure
  (`componentDependencies`: every workload needs the registry, Envoy Gateway also
  MetalLB, Keycloak also the PostgreSQL operator); a malformed field is an error,
  never the default. `dependencyOrder` gives a reconcile order. `admin services
  status` now reads each component against the selection, so a deployed component
  the specification does not want reads `NOT SELECTED but deployed`, an unwanted
  absent one reads `not selected; not deployed`, and a wanted absent one still reads
  `not deployed`. Live (`.build/phase6-select1-20261127.log`, SHA-256 `27eb59119925473e570b6f5d3f723acc57a70d9fc2d742efbda661a2e3361872`, the same
  run as the status and logs proof, editing the scope's selected file and restoring
  it): selection `[registry]` flagged the deployed Redis; `[registry, redis,
  pulsar]` read Redis ready and Pulsar not deployed; a missing dependency, an
  unknown name and a duplicate were each refused with their reason; a malformed
  field (`platform = 7`) was refused instead of defaulting. Unit tests cover
  closure, the absent default, the dependency order over every catalog component
  and the four selection renderings. Not done: nothing yet writes the selection
  (`admin services delete`, `reconcile`), the Authority does not record its digest,
  and no effect consults it, so a selection that removes a component does not remove
  it.
  The canonical `dev check` exited 0 (`.build/phase6-gate19-20261127.log`, SHA-256 `541a91556db7b14ee77f8e0c4bcc20642608da2f72ee92e6efb412501ded811e`).

- **Reconcile effects as a library, run over a selection (2026-11-27).**
  `Prodbox.Control.PlatformReconcile` turns the earlier scratch-harness steps into
  library effects for a selected kind control plane: a `ReconcileContext` holds that
  deployment's own Docker socket, kubeconfig, node, Docker network and registry host
  port plus a private Helm home and the retained image and chart archives, and
  `reconcileComponent` brings one component up (registry image straight into the
  node; images published to the registry with a retry while its host port lags;
  Helm for cert-manager, MetalLB, Envoy Gateway and the PostgreSQL operator, with the
  MetalLB pool derived from the kind network; manifests for Redis; retained volumes
  and three StatefulSets for Pulsar). `reconcileSelection` runs a selection in
  `dependencyOrder` and stops at the first failure, naming the component. Keycloak
  is refused with a reason, because the catalog defines no database cluster or
  administrator Secret for it. Live on a fresh scope (`.build/phase6-recon2-20261127.log`,
  SHA-256 `809c9872270d0218c17ee65a359672fcfdab6b321c223955318ea89984e5503f`), driven by the selected file's `platform` field: selection `[registry,
  redis]` reconciled and `admin services status` showed those two ready and every other
  component `not selected; not deployed` (nothing outside the selection was created);
  the same selection reconciled again without error; widening to seven components
  reconciled in dependency order and status read registry 1/1, redis 1/1,
  cert-manager 3/3, metallb 2/2, envoy-gateway 1/1, postgres-operator 1/1 and
  pulsar 3/3 ready with keycloak unselected; a selection containing Keycloak failed
  at Keycloak with its reason after its dependencies; a selection missing the
  registry was refused before any effect. The first attempt failed because the
  registry's host port was not yet answering when Redis was pushed; the retry in
  publishing fixes it. Unit tests cover the Keycloak refusal and the stop-at-first-
  failure naming without any process. Not done: nothing exposes this publicly (a
  public `reconcile` owes the Authority request that records the selection digest
  first, which is not built), nothing removes a deselected component, and the
  proof still stands up the cluster and the registry host port through the scripted
  harness.
  The canonical `dev check` exited 0 after two HLint rewrites (`.build/phase6-gate20-20261127.log`, SHA-256 `36bfa2725d7d8e7c5cd51c4f94ae226ab140369710a864f6ccdd43cfc7085ace`).

- **Keycloak reconcilable, with its database, through node recreation (2026-11-27).**
  `reconcileComponent` now brings Keycloak up instead of refusing it: its namespace,
  the PostgreSQL cluster on the retained volumes (data and repository directories
  first made uid 26 by one-shot root Pods), an administrator Secret, then Keycloak
  reading the operator's user Secret for its database. The administrator password
  is the part that needed a design correction found by reasoning before running: a
  password generated into a cluster Secret would differ after a node recreation
  while the retained database still held the old one. It is therefore stored in a
  private file of the retained scope root (`<scope>/keycloak-admin-password`, mode
  0600, 48 hex digits, created once; an unreadable or malformed file is an error,
  never a reason to generate another) and the Secret is applied from standard
  input, never argv. Live (`.build/phase6-kcrec1-20261127.log`, SHA-256 `0e07d1e9404e636d88a9c9e957c6e6a460cd8b2b39c674828d8572a7bf038b76`),
  selection `[registry, postgres-operator, keycloak]` through the selected file:
  Keycloak's namespace read `4/4 Pods ready` (Keycloak, the PostgreSQL instance, the
  pgBackRest repository host and PgBouncer-free cluster Pods) with unselected
  components untouched; the file existed with mode 0600; an admin token issued and
  realm `survivor` was created; a second reconcile kept password and realm;
  `control delete --yes` removed the node, `control reconcile` made a new one and
  the selection was reconciled again: the same password still worked, realm
  `survivor` existed, a never-created realm was 404 and a wrong password 401. The
  earlier Keycloak refusal and its unit test are gone; a unit test still requires a
  selection to stop at its first failing component and name it. Not done: this is the
  development-grade manifest, not `charts/keycloak` (no prodbox realm or OIDC
  clients, no SMTP, no `--hostname`, no NetworkPolicy), and the password file is a
  stop-gap for the Vault custody the later phases own.
  A unit test over an unreachable context also exposed that `ensurePinnedImage` threw
  on an unwritable archive directory instead of returning an error; it now returns one.
  The canonical `dev check` exited 0 (`.build/phase6-gate21-20261127.log`, SHA-256 `b96a4e615811e769980698ee41c7f8d42a6859fcd0f07d113ff1c4b37d1bb08c`).

- **pgBackRest backup and restore proven (2026-11-27).** The catalog gained
  `postgresBackupManifest` (a full backup of a named cluster to `repo1`) and
  `postgresRestoreManifest` (an in-place restore from `repo1` to the end of the backup,
  `--type=immediate`). Live (`.build/phase6-pgrest2-20261127.log`, SHA-256 `e9b2346f44479dd4f60f4feb40a0f4ed6f3374efb06fca860958eb58a488a004`) on
  the cluster the reconcile library creates for Keycloak: a row `before-backup` was
  written; backup `backup1` reached `Succeeded`; a row `after-backup` was written
  (the table held two rows) and the WAL segment switched as the database superuser;
  restore `restore1` reached `Succeeded`; once the cluster was `ready` again the
  table held only `before-backup`. So the restore did something observable (it removed
  the later row) and retained the earlier one. A first attempt failed because the
  application role may not call `pg_switch_wal`, which is the superuser's; the proof
  now does that as `postgres`. Limits stated plainly: the backup repository is
  another retained volume of the same node, so this proves the mechanism, not
  protection against losing that disk; restores to an arbitrary time and to a new
  cluster, and scheduled backups, are not exercised; Keycloak was running during
  the restore and its behaviour through it was not examined.
  The canonical `dev check` exited 0 (`.build/phase6-gate22-20261127.log`, SHA-256 `34fa24beca893a80ec2815ad088dbd045cb42072452607b0a6c466cd0cf3f0e1`).

- **Keycloak namespace NetworkPolicy proven, including failover (2026-11-27).**
  `keycloakNetworkPolicyManifest` denies everything in the Keycloak namespace (which
  also holds its PostgreSQL cluster), then: Keycloak accepts namespaces labelled
  `prodbox.io/keycloak-access=true` on 8080 and may reach only its own namespace and
  DNS; the cluster's Pods talk to each other and to the PostgreSQL operator's
  namespace and may reach DNS and the Kubernetes API on 443 and 6443 (the API
  server's address is node-specific, so this is a port allowance, not an address
  one). Live on the library-reconciled stack (`.build/phase6-kcnp1-20261127.log`,
  SHA-256 `72ee93fa4043e23b97f98a6024d5b659d8c92a6440982e73d8db260d8d3c2e8e`): before the policy both a labelled and an unlabelled namespace
  reached Keycloak's port; with it the labelled one still did, the unlabelled one and
  an unlabelled Pod in the Keycloak namespace did not; under the policy the
  PostgreSQL cluster was still `ready` and accepted a write, a deleted Keycloak Pod
  came back ready (so it still reaches its database), and deleting the PostgreSQL
  primary was followed by recovery with the written row intact (the failover path,
  which uses the Kubernetes API, works under the policy). The first draft needed no
  correction. Honest limits: the policy was written from what the stack needed and
  observed working, not derived from a spec of every operator-to-Pod path, so
  rarely used paths (a restore, a backup job from another namespace, the operator's
  own certificate rotation) are not exercised under it; the API-server port
  allowance is broader than the target of a deployment-specific address.
  The canonical `dev check` exited 0 (`.build/phase6-gate23-20261127.log`, SHA-256 `e7b4d59b90d44522e2bc95f15f3db6c7c1f558247cb920aa8eb1b1d9acee7a67`).

- **Registry NetworkPolicy proven (2026-11-27).** `registryNetworkPolicyManifest`
  admits only TCP 5000 into the registry Pod and opens no egress. The host
  (through the node port) and the kubelet (host network) are not subject to a Pod
  policy, so the policy constrains Pod-to-Pod reach and the registry's own outbound
  connections. Live (`.build/phase6-rnp2-20261127.log`, SHA-256 `9849e1b6a3caa991e6cb189eaa6841f7f7ba2586131adde0e09b463c28df4a5d`): before the
  policy the registry Pod could open an outbound connection; with it, it could not;
  the host still read the catalog through the node port; a deleted Redis Pod came
  back ready (the node still pulls); reconciling again republished through the host
  port; a Pod in another namespace reached port 5000 and not an unlisted port. The
  first run's client probe failed because the Redis image's `sh` has no `/dev/tcp`
  (the probe now uses `bash`). Not done: cert-manager, Envoy Gateway and MetalLB
  policies (MetalLB's speaker is host-network, so a Pod policy would not constrain
  it and needs another mechanism), and nothing yet states which allowances the
  public edge will need.
  The canonical `dev check` exited 0 (`.build/phase6-gate24-20261127.log`, SHA-256 `d169cbe25ab46f1873a0725bca5ec69e2f1ec94436854e53d59316eca96b741d`).

- **Resource governance applied to every component (2026-11-28).** `reconcileComponent`
  now also applies `governanceManifest` (quota and default limits) to each
  component's namespace. Live (`.build/phase6-gov4-20261128.log`, SHA-256 `41cde7bd5d6df48836f7c19b1fcf430c644319a2faf6fd1762bf00f15d2fa5a4`): all
  eight components (registry, redis, cert-manager, metallb, envoy-gateway,
  postgres-operator, pulsar, keycloak) reconciled and were ready under their
  quotas; a `platform-quota` existed in each of the eight namespaces, with use well
  inside the limits (for example Pulsar 3 pods, 1664Mi of 4Gi requested memory, 2816Mi
  of 8Gi limit); no container was OOM-killed (the only restart was a MetalLB
  controller that exited `Completed`); a second reconcile of all eight succeeded.
  Two defects found by the proof and fixed: an earlier run used a stale helper binary
  that lacked governance (the proof harness, not the library); and the second
  reconcile failed at MetalLB because Helm 4's server-side apply conflicted with
  MetalLB's own update of its CRD `caBundle`, so the upgrade now passes
  `--force-conflicts` (this makes Helm win field conflicts on every chart, which is
  intended for charts this platform owns). An environment failure on the way (host port
  already bound at node creation) was cleared by removing that run's leftover
  container and network. Not done: quotas sized from a host-fitted capacity plan,
  simultaneous transient workers, and a load test.
  The canonical `dev check` exited 0 (`.build/phase6-gate25-20261128.log`, SHA-256 `8ceeced17bb8502cc679782098819451d0caaf46fc2263ccaabf4608c7ab63ce`).

## Real acceptance and independent observation

Run the built operator against explicit owned configs through `prodbox test run phase-06`. Phase 6 owns this scenario and uses the scoped execution and evidence infrastructure delivered in Phase 1. It exercises its accepted prerequisites and the new cases listed below through the actual public handlers.

The linked catalog defines the exact real workflow and observer for each case:

- [x] **A06-01** — every cataloged service answered on an actual endpoint with its adverse controls in the 2026-12-10 endpoint replay above, with exact fixture and run cleanup.
- [x] **A06-02** — registry restart, retained manifest, uncached pulls on both nodes, wrong-operation refusal and exact cleanup verified in the December 7 follow-up above.
- [x] **A06-03** — PostgreSQL, MinIO, Pulsar and VS Code workspace data survived kind recreation with unchanged PV/PVC bindings and directory identities; M09a is the negative control; exact fixture and run cleanup are recorded in the 2026-12-10 workspace entry above.
- [ ] **A06-04** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A06-05** — full application and management capacity, published ports, and the re-scoped LAN check: a listener read-back on the LAN address and real requests from a separate Docker bridge.

A result is incomplete if its independent read-back, scope/source binding, worker settlement, or required cleanup is unavailable. Fixture-only provider behavior, source scans, manifest rendering, process exit and old receipts cannot close a real-system claim. Actual input prerequisites are declared above; no acceptance result depends on an unimplemented larger phase.

- [x] **A06-06** — public generation, mounted projection, live single-node Gateway claim, wrong-node and existing-output refusals, and exact cleanup verified in the December 7 replay above.

- [x] **A06-07** — public Fixed 1 → Fixed 2 reconciliation, independent exact controller counts and no HPA, adverse specification and capacity controls, and exact cleanup verified in the December 7 record.

- [ ] **A06-08** — platform admission: component write thresholds charged to their own filesystem, a stage-fence refusal replayed under the same operation, interrupted admission and the measured full-catalog demand, with independent per-filesystem read-back.
- [ ] **A06-09** — the bounded platform image store: uncataloged entries evicted, a corrupted entry refused and re-acquired from its pin, staging archives removed, and uncached pulls unchanged.

## Critical source mutations

Run M09, M14 and M15 for this phase’s implemented source and applicable delivered adapters, plus affected earlier critical cases. A passing unmodified baseline is required. The actual mutated implementation must compile and trigger its designated unchanged assertion; compilation errors are Invalid, unrelated failures/timeouts are Inconclusive, and a surviving non-equivalent critical fault blocks closure. Record reviewed equivalence exclusions rather than silent skips.

Dangerous mutants execute offline in an isolated non-secret snapshot. They receive no production roots, real AWS credentials, elevated fixture input, current kubeconfig, unrestricted runtime socket or publication capability. Unmodified outer isolation/cleanup verifies any reviewed disposable local fixture. Real AWS/public-edge evidence uses separately identified unmodified code.

## Resource scope and cleanup

Application namespaces, local PVs, registry images, messaging topics and actual publication/network resources. Component cleanup preserves management and pending-cloud capabilities. Whole disposable test environment cleanup follows proven cloud retirement; production local data is not ordinary AWS delete scope.

Host storage families introduced here: the platform image and chart stores under `.build`, per-run registry content and staging archives inside test roots, and the write thresholds of platform components such as BookKeeper. Components register their thresholds in the Phase 1 reservation, and the platform image store holds only cataloged entries ([storage contract](../documents/engineering/storage.md#host-disk-budget-and-retention)).

Keep a bounded primary result and cleanup result separately. On incomplete cleanup the root stays held with its credentials and custody until prodbox settles it; summarize the failure here, and do not repair resources by hand to qualify a run.

## Documentation and removal obligations

- [documents/engineering/platform_and_services.md](../documents/engineering/platform_and_services.md)
- [documents/engineering/control_plane.md](../documents/engineering/control_plane.md)
- [documents/engineering/storage.md](../documents/engineering/storage.md)
- [documents/engineering/gateway_and_messaging.md](../documents/engineering/gateway_and_messaging.md)
- [documents/engineering/resource_governance.md](../documents/engineering/resource_governance.md)
- [documents/engineering/testing.md](../documents/engineering/testing.md)
- [documents/engineering/cli_command_surface.md](../documents/engineering/cli_command_surface.md)
- [documents/engineering/configuration.md](../documents/engineering/configuration.md)
- [documents/operator/testing.md](../documents/operator/testing.md)
- [documents/operator/recovery.md](../documents/operator/recovery.md)

Update implemented correspondence and generated references as the active slice changes, while preserving accepted target semantics. Close every owned ledger row only after replacement acceptance and absence of its old active route. Original-install-only residue with a different remover remains explicitly scoped; it cannot serve new ordinary work.

## Completion record

- [ ] All implementation tasks and owned acceptance cases passed.
- [ ] Source/binary/image/config identity, independent observations, budgets and the high-level validation summary are recorded without secret values.
- [ ] Required source mutations are killed by intended assertions or carry reviewed equivalence evidence; no invalid/inconclusive substitute is counted.
- [ ] Exact resource/credential/worker cleanup and retained-state obligations are terminal for the declared scope.
- [ ] Owned legacy removals and documentation/generated-reference updates are complete.
- [ ] Canonical gate and cumulative relevant regressions pass; no hand action is used as qualifying evidence.
- [ ] Platform storage holds: component thresholds are charged to their own filesystems, the platform image store holds only cataloged entries, and the measured full-catalog budget fits the filesystem with margin.

The full local projection passes real protocol/storage/isolation/capacity assertions and its component controls. Later EKS work reuses the catalog instead of replacing its semantics.

Only then change **State** to Complete and update the single README queue with evidence links. If a counterexample appears, preserve it, expand the owned acceptance/mutation case and repair this phase; do not manufacture a future-phase prerequisite or a new decimal queue.
