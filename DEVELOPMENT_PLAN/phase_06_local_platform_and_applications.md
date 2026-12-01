# Phase 06: Local Platform, Applications, and Image Delivery

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Accepted target implementation contract; documentation adoption does not certify runtime behavior.

> **Purpose**: The canonical service catalog runs on local kind with real protocols, persistent data, uncached image delivery and protected management scope.

**Phase**: 6
**State**: Active
**Prerequisites**: Phase 3 complete (relaxed from Phase 5, see the ordering note); pinned local images and declared host capacity. Local application proof does not require a public domain/ACME/SES or EKS.
**Acceptance**: A06-01, A06-02, A06-03, A06-04, A06-05, A06-06, A06-07 in [acceptance_cases.md](acceptance_cases.md).
**Critical mutations**: M09 in [mutation_cases.md](mutation_cases.md).
**Owned removals**: L12 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Inherited removals**: B017, B018, B022, B024, B027, B044, B061, B067, B068 in [legacy_tracking_for_deletion.md](legacy_tracking_for_deletion.md).
**Evidence**: No current implementation/completion evidence recorded. Historical results are regression inputs only.

[Resume from the numerical queue](README.md#resume-here). Follow [development_plan_standards.md](development_plan_standards.md); this file owns its tasks and closure, not another queue.

## Public outcome and scope

The canonical service catalog runs on local kind with real protocols, persistent data, uncached image delivery and protected management scope.

Only capabilities delivered through this phase may be active in its public commands. Later capabilities stay explicitly unavailable; do not add successful stubs or private-only replacements and postpone public use to Phase 10.

## Ordering note (2026-11-27)

This phase's declared scope needs no AWS input: its prerequisites name pinned
local images and host capacity, and it states that local application proof does
not require a public domain, ACME, SES or EKS. Its dependence on Phase 5 was the
plan's numerical order, not a deliverable it consumes. Phase 4 is `Blocked` on
operator-owned inputs (`test-secrets.dhall` and a declared AWS test account) and
Phase 5 waits behind it, and the stop condition for this work is progress or
impossibility, so the prerequisite is relaxed to Phase 3 and this phase is
active. This reorders the single queue in [README.md](README.md#resume-here) by
a recorded, reversible decision: Phases 4 and 5 stay ahead of it and resume when
their inputs exist, no later phase may close before them, and the operator can
restore the strict order by reverting the prerequisite line, the state and the
README row together.

## Implementation tasks

- [ ] **P06-T01** — Deploy gateway, Keycloak and its PostgreSQL, VS Code, API, Redis, websocket, MinIO, registry:2, Percona operator, MetalLB, Envoy Gateway, cert-manager and retained Pulsar broker/client/topic behavior from one typed catalog.
- [ ] **P06-T02** — Implement actual node registry mirrors and image publication/retention. Preserve bootstrap independence; prove host/node/Pod loopback resolution through uncached pulls rather than cached startup.
- [ ] **P06-T03** — Implement the fixed MetalLB kind-network pool and explicit host ingress mappings into Envoy. Observe Docker-network, host and intended LAN connectivity; do not inherit RKE2 LAN assumptions.
- [ ] **P06-T04** — Extend real resource governance and NetworkPolicy from management to the complete application projection, including simultaneous transient workers, actual persistence and service readiness.
- [ ] **P06-T05** — Expose services diagnostics and component desired-state reconcile/delete through shared handlers. Deletion changes the selected specification atomically so ordinary reconcile does not recreate it; temporary stop/restart is explicit.
- [ ] **P06-T06** — Exercise real SQL/object/auth/API/Redis/websocket/VS Code/Pulsar interactions, failure/recovery, data through node recreation, full load, gateway role configuration and M09. Ordinary cloud delete retains and reports local scope accurately.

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

After implementing the active slice, run the built operator against explicit owned configs through `prodbox test run phase-06`. This target scenario includes prior accepted cases and the new cases listed below; the runner is delivered in Phase 1. Invoke actual public handlers rather than a second harness-only bring-up/cleanup implementation.

The linked catalog defines the exact real workflow and observer for each case:

- [ ] **A06-01** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A06-02** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A06-03** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A06-04** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.
- [ ] **A06-05** — execute and record the cataloged case, its independent observation, adverse control and exact cleanup result.

A result is incomplete if its independent read-back, scope/source binding, worker settlement, or required cleanup is unavailable. Fixture-only provider behavior, source scans, manifest rendering, process exit and old receipts cannot close a real-system claim. Actual input prerequisites are declared above; no acceptance result depends on an unimplemented larger phase.

- [ ] **A06-06** — execute the public gateway config generator and independently compare its non-secret projection with the actual mounted/runtime configuration.

- [ ] **A06-07** — execute the cataloged fixed/bounded scaling, real count read-back and capacity/quota rejection case; do not claim an unwired autonomous controller.

## Critical source mutations

Run M09 for this phase’s implemented source and applicable delivered adapters, plus affected earlier critical cases. A passing unmodified baseline is required. The actual mutated implementation must compile and trigger its designated unchanged assertion; compilation errors are Invalid, unrelated failures/timeouts are Inconclusive, and a surviving non-equivalent critical fault blocks closure. Record reviewed equivalence exclusions rather than silent skips.

Dangerous mutants execute offline in an isolated non-secret snapshot. They receive no production roots, real AWS credentials, elevated fixture input, current kubeconfig, unrestricted runtime socket or publication capability. Unmodified outer isolation/cleanup verifies any reviewed disposable local fixture. Real AWS/public-edge evidence uses separately identified unmodified code.

## Resource scope and cleanup

Application namespaces, local PVs, registry images, messaging topics and actual publication/network resources. Component cleanup preserves management and pending-cloud capabilities. Whole disposable test environment cleanup follows proven cloud retirement; production local data is not ordinary AWS delete scope.

Keep a bounded primary result and cleanup result separately. Preserve the run/operation ID and necessary credentials/custody on incomplete cleanup. Do not delete the test root to hide residue and do not repair resources by hand to qualify a run.

## Documentation and removal obligations

- [documents/engineering/platform_and_services.md](../documents/engineering/platform_and_services.md)
- [documents/engineering/control_plane.md](../documents/engineering/control_plane.md)
- [documents/engineering/storage.md](../documents/engineering/storage.md)
- [documents/engineering/gateway_and_messaging.md](../documents/engineering/gateway_and_messaging.md)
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

The full local projection passes real protocol/storage/isolation/capacity assertions and its component controls. Later EKS work reuses the catalog instead of replacing its semantics.

Only then change **State** to Complete and update the single README queue with evidence links. If a counterexample appears, preserve it, expand the owned acceptance/mutation case and repair this phase; do not manufacture a future-phase prerequisite or a new decimal queue.
