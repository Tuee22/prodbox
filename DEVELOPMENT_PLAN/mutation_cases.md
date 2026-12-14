# Critical Source Mutation Cases

**Status**: Authoritative source
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Target validation contract; no mutation result is claimed by writing this catalog.

> **Purpose**: Define the bounded source faults and intended assertion failures required to validate critical lifecycle tests in numerical phase order.

[Acceptance cases](acceptance_cases.md) define real unmodified workflows. This catalog defines deliberate implementation faults used to determine whether unchanged tests detect violations of those same invariants. A source mutation is distinct from changing a test input, injecting infrastructure failure, or changing an AWS resource. Each owning phase must establish its required result before it closes; phase state lives only in [README.md](README.md#resume-here).

## Required catalog

Each family below expands into named variant records in the owning implementation. Every variant records exact patch-site preconditions, baseline source/build/toolchain identity, patch digest, selected unchanged tests, expected assertion/test ID, execution budget, observed result and outer cleanup. A missing/changed patch site is not a silent skip. The first owning phase cannot require a later adapter; later phases extend the relevant family to the real adapters they add.

| Mutation | First owner | Required semantic variants | Intended unchanged assertion | Acceptance binding |
|---|---:|---|---|---|
| M00 | 0 | Disable future-phase dependency rejection; disable removal-owner validity; accept missing/foreign evidence references; admit a known missing current source | `plan.rejects_future_dependency`, `plan.requires_valid_remover`, `plan.requires_bound_evidence` and `plan.rejects_missing_source` each fail for its own malformed-plan fixture | A00-02, A00-04 |
| M01 | 1 | Remove environment/root/context or Docker effect ownership checks; admit a cross-root alias, foreign context, foreign network, namespace or control-container removal, namespace replacement, wrong controller node, or unowned pull; accept changed or truncated node-artifact bytes; treat an unconfirmed create attempt as never started, an unknown recreation intent as absent, a failed removal as successful, or an unbound controller/removal receipt as valid | The corresponding unchanged `context.rejects_foreign_scope`, `context.rejects_root_alias`, `context.rejects_foreign_network`, `context.rejects_unowned_pull`, `artifact.rejects_changed_bytes`, `delete.rejects_unconfirmed_node`, `recreate.rejects_unknown_intent`, `delete.rejects_failed_removal`, `delete.rejects_foreign_control`, `delete.rejects_unbound_receipt`, `controller.rejects_foreign_receipt`, `controller.rejects_wrong_node`, `controller.rejects_external_family`, `network.rejects_foreign_namespace_cleanup` or `network.rejects_replaced_namespace` assertion fails without touching real production | A01-03, A01-07, A01-08 |
| M02 | 1 | Evidence validator accepts absent, fabricated, stale or wrong-scope results | `evidence.rejects_unbound_result` fails on the corresponding adversarial report; observer meta-test stays unmodified | A01-06, A01-07 |
| M03 | 2 | Permit test MinIO self-unseal in production policy; call init over a recorded storage-generation mismatch; omit backup file contents from its integrity commitment | `bootstrap.production_rejects_test_unlock` / `bootstrap.preserves_vault_incarnation` / `backup.rejects_same_size_corruption` fail | A02-03, A02-04, A02-05, A02-06 |
| M04 | 3 | Recode an unobservable resource/journal or missing existing history as absence / NeverAdmitted | `lifecycle.unknown_requires_recovery` / `lifecycle.missing_history_is_not_fresh` fail | A03-02, A03-03, A03-04 |
| M05 | 3 | Return `NoChange` while a durable admitted operation remains unresolved | `lifecycle.pending_intent_blocks_noop` fails | A03-01, A03-04 |
| M06 | 4 | Omit IAM intent registration, retire an operational credential before its dependants settle, or accept retirement without independently observed IAM absence | `credentials.intent_precedes_effect`, `credentials.dependants_precede_retirement`, `credentials.retirement_requires_observed_absence`, or `credentials.backup_writer_precedes_retirement` fails | A04-01, A04-02, A04-03 |
| M07 | 5 | Skip a required provider delete, skip its independent read-back, or retire checkpoint/recovery custody before absence | `delete.requires_resource_absence` / `delete.requires_readback` / `delete.preserves_recovery_custody` fail | A05-01, A05-02, A05-03, A05-04 |
| M08 | 5 | Make an independent observer return `Clean` despite retained residue, denied inventory or unanswered query | `observer.rejects_residue` / `observer.unanswered_is_unobservable` fail under independent unmodified meta-tests | A05-03, A05-04 |
| M09 | 6 | Bypass application persistence, desired-selection or dependency checks | `services.preserves_data_binding` / `services.deleted_selection_stays_absent` / `services.requires_dependencies` fail | A06-03, A06-04 |
| M10 | 7 | Omit an owned DNS/SES/S3/IAM family; retain the former SES exemption; mutate another environment's receipt rules or replace/deactivate its active regional rule set | `delete.covers_owned_families` / `email.retains_foreign_receipt_rules` / `email.test_cannot_switch_production_receiving` fail | A07-02, A07-04, A07-05 |
| M11 | 8 | Omit an EKS controller-dependent family; select a drain target from another stack/checkpoint | `eks.covers_controller_dependants` / `eks.drain_requires_exact_cluster` fail | A08-03, A08-04 |
| M12 | 9 | Admit a successor before actual predecessor settlement; accept stale worker or federation identity | `recovery.settlement_precedes_successor` / `federation.rejects_stale_identity` fail | A09-02, A09-03 |
| M13 | 10 | Permit old/new competing writers during import; replace the original deployment identity with a new one to escape unresolved history | `migration.exclusive_writer` / `migration.preserves_original_identity` fail | A10-01, A10-02 |
| M14 | 6 | Admit past a platform component's write threshold or charge it to a filesystem that does not hold its data; skip a stage-fence recheck; replay a fenced operation under a new identity | `storage.admission_requires_headroom` / `storage.component_threshold_charged_to_its_filesystem` / `storage.stage_fence_rechecks_headroom` / `storage.fenced_operation_replays` fail | A06-08 |
| M15 | 6 | Evict a platform store entry that the current catalog or a pin names, or treat an unreadable reference set as unreferenced; reuse a stored entry without verifying its identity | `storage.eviction_preserves_references` / `storage.unknown_reference_blocks_eviction` / `storage.shared_content_requires_identity` fail | A06-09 |
| M16 | 1 | Admit after the root exists, or omit a written filesystem or another admitted run's reservation; skip a passing run's retirement or retire before its control removal reads back; retire a held, live, replaced or foreign root, or follow a link out of the root during workload removal; share writable state between runs; let a failed root outlive its window; reclaim a held, live or unclassifiable root, another project's Docker object or the pinned node image by tag; keep a quiescent campaign's dependency cache | `storage.admission_precedes_root_creation` / `storage.reservation_counts_concurrent_runs` / `storage.passing_run_retires_root` / `storage.retirement_requires_settlement` / `storage.retirement_binds_root_identity` / `storage.workload_removal_stays_in_root` / `storage.writable_state_is_per_run` / `storage.failed_root_window_expires` / `reclaim.respects_holds` / `reclaim.unknown_is_held` / `reclaim.prodbox_only_reach` / `storage.campaign_retires_dependencies` fail | A01-09, A01-10 |
| M17 | 2 | Remove the current binary's runtime build or keep every build; drop the keep-tag of the digest-only base | `storage.runtime_build_retention_keeps_current` / `storage.keep_tag_protects_base` fail | A02-07 |
| M18 | 3 | Classify an admitted-pending, admitted-settled or recovery-required Authority mirror, or a journal without genesis, as never-admitted for reclamation | `reclaim.authority_mirror_decides_settlement` fails | A03-05 |
| M19 | 4 | Treat an admitted-settled root without confirmed AWS retirement as Clean; print, persist or discard a run's derived unlock input | `reclaim.aws_obligation_holds_root` / `credentials.test_unlock_is_recoverable_and_unpersisted` fail | A04-06 |

The assertion identifiers name required behavioral checks to implement; they are not claims that tests with those names already exist. A phase binds them to actual test/source identifiers before running its catalog. Pure fixtures and recorded provider contracts can isolate faults, but tests execute the actual mutated implementation rather than a hand-written description of its expected behavior.

### Phase 1 preliminary assertion binding

The owner-first M01 variant ignores the owner-family protocol decision at
the entry to `reconcileFamilyPrerequisites`. The unchanged
`distinguishes owner-first family intent from externally prepared history`
test marks the required assertion as `controller.rejects_external_family`.
The reviewed patch is registered. Isolated execution remains pending.

A01-01 also requires an authority-observation bypass variant, an
Authority-deployment fence bypass variant and a receipt-only removal variant.
Their marked assertions refuse unavailable early admission, deployment after
a committed teardown checkpoint and a successful removal receipt when the
exact node remains visible. Source bindings are recorded below. Compiled
isolated results remain open.

`delete.rejects_unconfirmed_node` is bound to the unchanged node disposition
assertion in `test/unit/NodeRegistryPreparationTests.hs`. The reviewed patch is
registered; isolated execution remains pending and is not a mutation kill.
The same test suite binds `recreate.rejects_unknown_intent` and
`delete.rejects_failed_removal`, with reviewed patches registered and isolated
execution pending.
The reviewed patches for `delete.rejects_foreign_control`,
`delete.rejects_unbound_receipt`, `controller.rejects_foreign_receipt`,
`controller.rejects_wrong_node`, `network.rejects_foreign_namespace_cleanup`
and `network.rejects_replaced_namespace` are registered below. Each selects
its existing behavioral test in `test/unit/NodeRegistryPreparationTests.hs`.
Isolated execution remains pending.

The missing-report variant of `evidence.rejects_unbound_result` is bound to
`scenario evidence comparison.rejects an unbound report for the mutation catalog`
in `test/unit/ScenarioEvidenceTests.hs`. Its marked assertion exercises
`compareScenarioEvidence` in `src/Prodbox/Test/ScenarioEvidence.hs`. This binds
one adverse case only. `Prodbox.Test.ReviewedMutation` defines the first
source-bound candidate: for source SHA-256
`6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9`, it
replaces the single adjacent report/observer lookup with a lookup that
constructs a report from the supplied observer when the report is absent. The
candidate must match that exact preimage and one site; a changed source needs a
new review. Its domain-separated implementation-binding digest is
`318d009d2dd4bdba1fa4b25975b675e272d0060c4deb8b60d3c50211913e362b`;
the resulting source bytes hash to
`b6e6969d9f3c6826087c90cdc856d949d8f42a8bd8ad12ce3e2e5e75b8a44a52`.
These are not unified-diff hashes. Preparing candidate bytes is not a mutation execution. The
isolated execution and observer meta-test still need evidence.

Three additional M02 variants keep the selected observer inputs unchanged.
They discard the report's stale source or foreign scope, or substitute the
report's primary outcome for the independent observation. The marked tests
require separate rejections. Compiled isolated results remain open.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M02-stale-source` | `6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9` | `fe2a3e1eb2df6615495c08692f0b01dd0f65c13864df7bb1746429774864fefc` | `40de52b457fcec909fdb99cb232b17fdacbc76926eb8a3ce5dd840c713cd0af6` |
| `M02-wrong-scope` | `6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9` | `87ffd3879d69a1a2143bdf6e58418f2fa5a3dcd45ff057a766843fde4aad4905` | `7996336b69c21d03072527a61fa6b72b00c90d519b970511c018c3fb3da5f346` |
| `M02-fabricated-success` | `6f2ee7f74e3b9ee59452e790192dd57957a65bff8bf94cbcfff1348435eea7c9` | `81ce71686ecda4a0aa56243ddc1e0e7a8be31601b84a298fb8c0d6d1e09f6d21` | `692a19d08e5782fbc0a6ab858672d153f1a340c860d9fa19488401f2c7384d4a` |

The reviewed M01 overlapping-root variant is bound to
`deployment scope coordinates.rejects overlapping roots for the mutation catalog`
and `context.rejects_root_alias`. It changes the root-overlap check in
`src/Prodbox/Config/DeploymentScope.hs` so it cannot reject valid API ports.
The required source SHA-256 is
`1dfea9dcb7b0d28a851a21f35009de42cb4bde8e384a9a1ba3bc7b3c2144fa06`;
the domain-separated binding digest is
`ef55456e30d314fa71c596085c7829acc847e8f994fea0de829e7344ea5532fb`
and the candidate source SHA-256 is
`7e1304cd4d66496d8ea6a8c1a1e47111790107d7d34cc6b5e2ee3fb97d76daa5`.
The baseline assertion and preparation passed; isolated compilation, actual
assertion failure, cleanup and M01 acceptance remain open.

The reviewed M01 artifact-byte variant targets
`src/Prodbox/Control/NodeRegistryArchive.hs` and the assertion
`artifact.rejects_changed_bytes` in the digest-bound archive test. It removes
the digest condition while preserving the length condition. The source SHA-256
is `7284e324f79d558274f7afb567f9f2443920371cc9156128d689bf93de74f4e2`,
the binding digest is `a40fceb185c28948aa9b5c2abca29cf3df5d9e067a79f0ac4147a4e948e5e3e5`,
and the candidate SHA-256 is `a7c12da0afa0b1f5777abfb9575e32657ad6adcafd1544f66e5c2f1ff16f998a`.
Its isolated execution and designated-assertion kill remain open.

Four additional reviewed M01 variants select their designated assertions in
the bounded executor. Isolated results are pending.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M01-unconfirmed-node` | `a2d8a8192fdb6fa34d8d7b7f487983fc9f4c73c72a97f3324500eb77b9b7a3e1` | `a6936051e3ea245842c9861643425f4be24ba6c731331522f9c394196ceef9d0` | `14459751cc4cf7f2d5cab013707193fa70ef1eeb366a97127ee54248382a04ae` |
| `M01-unknown-recreate` | `5198083b3503309deb0014aa746718c1731a599014029a1ff20af8d75710f369` | `1f28e4bfb71aa8c087c01dc815116ad3b5567a1b3d49b15cac948dfc9f428dc4` | `eb8ced93fd010effdd458074383926fe1358fae0510da576d24944b22e01cbfa` |
| `M01-external-family` | `ece7a31811fc8ab93eaddb6ca044bd9f672954878a13415931c3ed1511637461` | `f97d1338d2d889face8986c14eb4c0f222ab4df0794fe33f0c6c5b3362afb364` | `8bc253d48513fb19773cc643dcdc8821e41384fa48e6347711f2a0e53b4d545e` |
| `M01-failed-removal` | `41c9239a7dfd2ef6fcec5732941350382e9b81a0716a5aaedbb6bc8f5b9af498` | `bbe3cdb2414b87bf3f61d6138cd29a7e7c6ba27a929e9884f52c49eb78626640` | `f67690aeae013c87ab21a07552b9eb7fc23a2c70bb77556e72e7e6ee2ba13e50` |

Six reviewed M01 ownership checks now select exact marked baseline assertions.
Each replacement changes one source condition within the named guard. The
selected tests use synthetic provider observations. Isolated execution is
required for the intended-assertion result.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M01-foreign-control` | `a2d8a8192fdb6fa34d8d7b7f487983fc9f4c73c72a97f3324500eb77b9b7a3e1` | `9782a59a1f979f6d10a5e49aaf7b76197cbdd92e8cb38652184763fb736ed833` | `847335255c8856d1103fc3acf601504ea7ce5e23fd39a0a102d91d2567033653` |
| `M01-unbound-receipt` | `2a7e891c2464c374f4ab15c8b212da8c802063eed09ab797e02485217146f1cf` | `492e78c94c2cf7b03a856aecda66146a3fef7464313503615c881037f8fe3876` | `71ddc9e824774ed18b305db29867fdedb520cddb3b9e432c6ff4f6e846d31c7c` |
| `M01-foreign-controller-receipt` | `b8b7b2eb9276c9d9306ebae4e8d2a6b08b6a8a9843dbaac5d8605d78d8b56570` | `57749dfa58e8104a5ee8d752ef6eda43e2b6ffe16f9bbf39cf971740bae0d996` | `8a405f47a8bbecdd6964457ee387ff315e554f30bb30b31d10ea1646a5741229` |
| `M01-wrong-controller-node` | `581ccbbd117ec9ebed9aac3b00df662ada24523673845521b25744794875dc5a` | `c8ebd63c55b0fab7d9e7a0a21c007c1b39451c95f144e34f0e5bab225b0a8de5` | `6fb395e9240ad2e6e17c8bac9a0973af7b180c7599aa812e9f4110015248c452` |
| `M01-foreign-namespace-cleanup` | `7c7dc233a4f597258868548e2ca7b489d7bf8b72b949e216447b9b0985409539` | `223dedf27607c3478b9588d233a3da5159ec08f893aabb41c5a097344e66c57f` | `98bb56d5fd81363de02342f01b9332d1b1c47e31f5d3adebc29e332a7c5731d2` |
| `M01-replaced-namespace` | `7c7dc233a4f597258868548e2ca7b489d7bf8b72b949e216447b9b0985409539` | `847d4f22aba4bf3fea22d45ec3c0e6ac7da19217b1bd3ce3b3f4a08e031830e8` | `bf8d157466f7a3f1fb677736e7f2b7f18350cef35c4d6c943842b5fb0e0b81fd` |

The remaining scope and admission bindings exercise foreign Docker identity,
unauthorized command admission, the early teardown fence and the requirement
for independent read-back after successful node removal.
The pull case admits the forbidden CLI request as a read operation in the
mutated gate. Its unchanged controlled observer requires refusal before
any callback. Compiled isolated results remain open.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M01-foreign-scope` | `e36f928e3370ecad2433dc753d2f53ae1c8af85cc214db1842b9dcdc8f304d20` | `936f20080df3e8b398a9858514c13af4f85108d40c38db649a6c7d7d99369bce` | `bb87087f7aad1f777f630b28a73df0610dc89abc899b78c4d5994b8bd76563b2` |
| `M01-foreign-network` | `e36f928e3370ecad2433dc753d2f53ae1c8af85cc214db1842b9dcdc8f304d20` | `7d7ed4b0105a003e5fcf045476481cfde6dcab91a86444f45f0257550119c327` | `a92de2d3289a69bf99164f7bb0343e2309a016ce0251096c4cd33d4091c3dacd` |
| `M01-unowned-pull` | `e6d5e8de5018e6682c007baa317d030dfa12b2736ee93a0d4245f46a495054d3` | `c2a0fc8874fbba78a37ef6c844fdc0941361b0d4f30f7a9f7ced83fd5bd1e67d` | `a9501114ff2e629318ab75466d77f52fcd20dfe387e2dddbda687d7f32668442` |
| `M01-authority-unobservable` | `a03f71000d49e46e826add7be271a7a3a943f7a787d9112ee6909be54e76402c` | `d6315d051e050e301047253b84ec864b61872623ad65fc72b1904ead61590711` | `168f9618ea28ab70b874792ebe6476f99c11afec201f9a3551130a6f4f000b03` |
| `M01-authority-fence` | `0720fbca0d6f075a9640cebc3159dc16f9bd476a89674cde38e0f3467fdd4f71` | `bcde21ed3c98d463ae0e1f4d98200f3535e9be8a9fa30ebb43f2a340f7e646a6` | `868ce8397ed8806b4756620c433005eccf901920d03b714de0f466a791fb44bb` |
| `M01-receipt-only-removal` | `41c9239a7dfd2ef6fcec5732941350382e9b81a0716a5aaedbb6bc8f5b9af498` | `98dc31fa2da05450a492fb7473849862fa488f8a7787750eec8d18404c291ad5` | `4f0118b893357253ff5c1c0e64e1bb135879be888885311075cd9493fae84877` |

The Phase 6 checker changes refresh these Phase 0 source bindings. The five
previously qualified cases keep their original recorded sources. The refreshed
preimages and unchanged sites need cumulative isolated execution.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M00-future-dependency` | `e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129` | `6edc9ebee3509803c85ef969361c6618ec6beed00da6b0d66257727b253d8214` | `06fceb8632d525cba230e08e795b6f8b5f281cfe289bfe1168766ec8261d514a` |
| `M00-invalid-remover` | `e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129` | `073bf369837794324c98dbae0dd7da32d3dcd6c69547f8000cfe57be1c27164b` | `d76bcbe7cd78beda025bd674bfb185f4fd9747f5a2917be8d25ed43291e2cda2` |
| `M00-missing-evidence` | `e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129` | `9d1d3feab77913ebdb72181b1a71d265c4dd10b6d51b97b64e2fb6c5033a59a2` | `0968035b40462bc08e864adb8dcd8b8bbba54271ec8632b95e06a80f0c75620b` |
| `M00-foreign-evidence` | `e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129` | `ddb04286341e6df8fcc0e9a0d46672456eb5a1b05cd407519a93968ca64ebbae` | `117abf37fa20224b17c47f03f9ab3a095f674df2c89a22a0b2f03be1a7de4d86` |
| `M00-missing-current-source` | `e823862ec0a19b2e45734fff6d0fc5d554621eed8a40ef1018e3ce0eff5bf129` | `1de7724424d40fd695e66a1e8b354c99d73b4765a0b1fb35b25985fee70757cc` | `33b4a3b031b90db6c3f826be80c50dc892224f875190b1ff028400e33070f887` |

### Phase 6 assertion bindings

The public `test run mutations:phase-06` catalog contains three separately
bound cases. Phase 6 records the qualified M09a and M09b results on the
source each campaign exercised. Current changed preimages still require
execution and exact cleanup.

| Variant | Source change | Unchanged assertion |
|---|---|---|
| `M09a` | Redirect retained PostgreSQL host paths outside the deployment's bound root. | `services.preserves_data_binding` |
| `M09b` | Reuse the authored source containing the component after an admitted removal. | `services.deleted_selection_stays_absent` |
| `M09c` | Validate an empty component list before executing the actual selected components. | `services.requires_dependencies` |

The current reviewed Phase 6 preimages are listed below. The assertion
bindings above apply to these sites.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M09a` | `4c0351706c2e4172389a80015c50ed9a0f90654919763abf75ac17f2e9d5140a` | `40b934e2e813264788d880d22cbf8f4918f9c00db9954756fd66abc51bb33e99` | `0f1e21b0fd2ee6e9308af817165d44614bd42ebb5a919ceb4a8c4a46eae1e0ab` |
| `M09b` | `6bbc0867a0265ed2e1702439df63dcaf7ee2e7d894a4205c2d0c7895a42494a1` | `b86b630bc0644c87a5cf749230c26df27ae057feafde130f61cef899b0bec063` | `39b13621100238c67523001c7edcc3839f3b9d04cc81914c580c22419ebbe3e0` |
| `M09c` | `b877adfed98cd3c6570e1c1f3c89af0fae2b6c1561ffae10543523f9fa4df7b1` | `bb15808cfa4fbc804a1ecb06f6e880eeb67d27b7091c4a2e0109367e8b67322f` | `2346b633fa95cd486c2d93f2158c11c5161588208ab4c231157fd2d34bf42505` |

The M15 eviction variants bound on 2026-12-09 patch
`src/Prodbox/Control/SharedStoreEviction.hs`. M15a admits referenced
entries to eviction (`storage.eviction_preserves_references`); M15b treats
an unreadable reference set as unreferenced
(`storage.unknown_reference_blocks_eviction`). M15c keeps a settled
campaign's dependency copy (`storage.campaign_retires_dependencies`) in
`src/Prodbox/Test/MutationDependencyRetirement.hs`. The other M15 faults
have no implementation to patch yet.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M15a` | `b7e21466ce47cd54581f94048ed5c419169052222a46734e52ecb039d9b02712` | `ee2470e16e7d0b2840239343f3365c9e0065c2c61b306cce25db1ffa07fcc080` | `3ed4ef892a68083500a2864904f108f6f838ae88851f303dd87591b82c46fc00` |
| `M15b` | `b7e21466ce47cd54581f94048ed5c419169052222a46734e52ecb039d9b02712` | `1e199848925fc608d60fd1ec2defb08c6b040ce871963f0925d11c86f1e29d7b` | `0feab1f7029f4b008620dafc8868b8aefcfb1efc714c8577acb3e2023967fada` |
| `M15c` | `6d3759a01f5c149e79a49efa26ecbb2744d5cd2da9fdb5ab17473a57cea07b3f` | `02387d80a3cfd15f1f85ce8a2fbe28c798da965b2f0b1007c4bb2923fdfeeb77` | `ab0bc0fd5086637913866b8578df39deafe8114b1b211acc2176797fcf57c762` |
| `M15d` | `5d94389dc591dff82e62315125f7bfdde55c808cfeb595aecaf96467937a1e84` | `283e9b8ea0eb09bfc4c32a39cb928466dbecbb1a2f4b335804c439e2727d6a42` | `ae00c7e6d492c2296534f29af5d4665310c6097f25033c65aae2559da81f369b` |
| `M15e` | `551d1d6ebf57bdcad6760073c39140716ae89e0a5ca1308b2cc20a01b9de01b1` | `386be77f82847300074f55cad046df8986b896b528b8c4c921f931da4c98b371` | `4f5f1347ea08e8df1d4552b8190a8f301e597534d297c82bc1427a356b8d419f` |

The M14 variants bound on 2026-12-09: M14a admits past the write floor
(`storage.admission_requires_headroom`), M14b ignores other runs'
reservations (`storage.reservation_counts_concurrent_runs`), both in
`src/Prodbox/Control/PlatformRetainedStorage.hs`; M14c makes workload
removal follow links (`storage.workload_removal_stays_in_root`) in
`src/Prodbox/Control/WorkloadRemoval.hs`. M14d, bound on 2026-12-11, ignores
the retained-bytes cap (`storage.retained_cap_blocks_admission`) in
`src/Prodbox/Control/TestStorageInventory.hs`, where M14e also lets a
retention record stop blocking retirement
(`storage.retention_record_blocks_retirement`). M14h, bound on 2026-12-12, lets
a stage begin without its headroom above the write floor
(`storage.stage_fence_rechecks_headroom`) in the same
`PlatformRetainedStorage.hs`. The remaining M14 faults have no binding yet.

On 2026-12-14 the generic admission, retirement and reclamation faults moved to
M16, first owned by Phase 1, which introduces test roots. M14b to M14g, M15c and
M15e are rebound under M16 when P01-T09 to P01-T11 change their bound files;
their earlier kills stay recorded as historical results and do not count for
M16. M14a, M14h, M15a, M15b and M15d stay with this phase.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M14a` | `afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439` | `b87d0ac52ebe6a7383a05fbaea6fcd48c2793d17d8a8fa8f72460307260c6d34` | `fc91a43502b86619e7f7fccfed80316d8bb27c72820d1245d4aa96979b0047d9` |
| `M14b` | `afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439` | `17f893927bdabfb0993985ad203b93d4e8af9117f5cc4c46b38feec450e324a0` | `5a72b5aa95f29f8c009f9efd5120e924312c74b850cbb3169a4673ae8c485d07` |
| `M14c` | `3c804212b5645302bcf6ae392e1428de056565b57e8296a3225c8795fae8342f` | `87a86a082eac2bd22047baca1433060961c2fde657c095fbedb76db94c54842a` | `f2c531e750b87fbfb4e829944d6a71b8b82e13939d1b69d26b8f4568c2d9986c` |
| `M14d` | `1c14f8483849381bf48f0933e61b071d124c5c54a71616e35b30ae1099c78c02` | `2db5acd2c9e0e64efc69b05dc5dadf320b3a691cd03d56b160325b08c1947218` | `e28f627542a1925206a3bd031c03a982e2dd8926121a9dbb9ae8029b1136378a` |
| `M14e` | `1c14f8483849381bf48f0933e61b071d124c5c54a71616e35b30ae1099c78c02` | `e364782e73e3d77bd4a6d25d581899810334cb36a980fb2d99b6ad33e08fc424` | `721b66628ce7b6feb41c61318581a4a71c0da31ba0c28fc6519f705114ef39bb` |
| `M14f` | `8588475b2cdd3c7bf8e2980353b6a91a2062091daa47a058a1dfbd3173c1ced9` | `06ae3bddd29aae1bdf09cc462a837a35dfe54f2b8a05ac222c218cf63fafb0bc` | `70f032696ec089f696f512bcfacb7fee5efe8bc82ee3c63f1405f0fcb1f58aaf` |
| `M14g` | `44b5c08e754e994397dd4288873ed69826a8a9ab3dcd8f026ec5cd7d6c9228ab` | `9d14ef3dcb2b9f44ff329dfc90490018b699d4ab2ee3bf8b42b8c96cca1053b5` | `bfb38c1861a89d4d0d668cd5e63dc75cab129e0e14dc51f338ca618a0b5851ae` |
| `M14h` | `afed0a14ed4e8aaff967a569adf6da77ed854a926bec7717d39185d7a2e78439` | `d171d14e95eb153374d20b3c5842c0f429a9dc85d88a727c00637139fa9150ea` | `f10755e7ee2705db4a64746da4841918f9090e5cda7b6a9ffc9aa8e4a59cf8f6` |

### Phase 5 assertion bindings

The Phase 5 Authority journal observation exports the existing directory name
for its scoped checkpoint control. The cumulative `M01-authority-fence` source
binding now uses source SHA-256 `296055972bbab26b243b783cef317f4550528ae22dd87a1b759bf41ec20314fa`, binding
`8eea6a89c15976c288e3396834690b891da9ca30008afa15153c9198ce24f63b`, and candidate
`30cbc380bf608f43bee352e2824ad6e7e76844851e31e560af35d72e990606e3`. The existing assertion and mutation site are unchanged.

The five registered candidates and the affected overlapping-root and
Authority-fence mutations run with `test run mutations:phase-05`.
The unchanged tests drive the Provider execution or native S3 protocol boundaries,
the retained Authority admission gate and the independent S3 audit.
All seven selected mutations compiled and failed their designated assertions
in the isolated campaign. The refreshed M07a and M07c bindings also passed
their separate isolated campaigns and exact cleanup checks.
[Phase 5 mutation results](evidence/phase_05_validation_2026_12_07.md#critical-source-mutations-and-gate).

- `M07a` in `src/Prodbox/ControlPlane/StorageCanaryProvider.hs` uses `prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.removes the exact owned bucket after complete empty inventories` and the unchanged `delete.requires_resource_absence` assertion.
- `M07b` in `src/Prodbox/ControlPlane/ProviderWorkerExecution.hs` uses `prodbox-unit.Sprint 4.50 isolated Provider Worker execution boundary.demands independent S3 read-back despite a successful storage-canary delete response` and the unchanged `delete.requires_readback` assertion.
- `M07c` in `src/Prodbox/Lifecycle/Authority/Admission.hs` uses `prodbox-unit.Sprint 7.36 Provider dispatch admission/execution lanes.retains the recovery store while the admitted canary still exists` and the unchanged `delete.preserves_recovery_custody` assertion.
- `M08a` in `src/Prodbox/Aws/Native/S3Canary.hs` uses `prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.independently retains a reported owned version in the audit` and the unchanged `observer.rejects_residue` assertion.
- `M08b` in `src/Prodbox/Aws/Native/S3Canary.hs` uses `prodbox-unit.Sprint 1.62 native AWS clients.Phase 5 storage-canary native ownership.keeps denied and unanswered inventory unobservable even after an absent ownership read` and the unchanged `observer.unanswered_is_unobservable` assertion.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M07a` | `cb926913a6a9ecf497f9925d0ce1a756958a8aa4fb1970befeb73f2fd81ed4dd` | `1b5b1d203c3550681de9f73ad2cbe5a24cb1bf7c44947c3482fcacf58b76627f` | `e661ec99f05e7446c43f1a0ca6cf5743c085c44bf2baffe3da37d85d9998fb68` |
| `M07b` | `eece339b9e8ba8f752b5585e6a3732e0ba7189ac74f4cb36d14d18479d61c6c6` | `62411e6e72cc5acca10234ebfb4b6dd05970f9965dc8b5346f1c661d9ffc4143` | `13146c6096e39b5073d30045d321bca110ad3bccdd69917fe6f1cd565733165c` |
| `M07c` | `3ad0d28dd9c5a9f7034f43edbc24387bf8aca13b52e538c2f86d1518ff4f9d9e` | `84988d6b0f34ec581af56ec1fa362b852ccd14e1eec0c26bc4bc80e5839fa9ed` | `60d9052edd0d07dc0b538c70e2e9bb94cb0014286aeb1b747481a9a8b000805a` |
| `M08a` | `47aecbc14a13570817b00db7d48334cedf06b3f9be29212ab885c70467e1d107` | `93048b1817b5f81c79b770a61fd05b698c41da089ea2e628c319e8e9c746908f` | `969464d611fd7437cfbd5da79e35099b2cc16f0f270c58676f5872d712a2249c` |
| `M08b` | `47aecbc14a13570817b00db7d48334cedf06b3f9be29212ab885c70467e1d107` | `93bfde64cc3d268e66ef782cb64a2ce0510546f2b5c643295509dbcec1b86b02` | `d0ab47ba05dd305b19fd2837e373ede3e364308e48e7c47552721a0af9ef6692` |

The cumulative overlapping-root mutation keeps its existing patch and
assertion. Phase 5 shares the deployment identifier validator with the
canary scope codec. The refreshed source, binding and candidate SHA-256
values are `186e6e9d975ea72b3c3de76e68e14b67f1dd3abbb83b510088038554e8774a0f`,
`53d86c141b0cc24c3ea0b360a5f40747364fcf79dc14fdef759a294fe21cce7d` and
`518fa45baca2320d024bbb14937220c0c72819a29b3bea93a29bbcd0c86113a9`. Earlier campaign evidence retains its earlier source.

The pinned formatter refreshed the cumulative overlapping-root source to
`cbe991048e8e458a9fb484b50fff0ca4943355a17db29562d350be71f36ddfaa`. Its current binding is
`eaae475ed5ca859c2194a6f68a2133089f859e43ac529c39e4ae6c2616364922` and its candidate is
`ecccaf5e6af1d322a61b7c910c53a5f417570bc5c8c069f80933281a7354841b`. The reviewed site and assertion are unchanged.

The implementation currently binds M07c to the following exact preimage
and candidate. The earlier Phase 5 result keeps its original source.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M07c` | `3fcb5920d61431a63ac5d445525e121aee84675d6f14fbb0aa3c0136b4674cce` | `50ee1113d1c609ff6036a1ae7af1145350222270a0698d021ffdd475b901ea67` | `1622b45a56ebff192d88977bfe74eb9e7d543c99e53d6eb103ee82db0cdc0e9e` |

### Phase 4 assertion bindings

The reviewed M06 candidates cover intent registration, IAM-before-Vault
ordering, independent IAM absence in ordinary delete, and the Authority's
backup worker settlement before a permit can retire the backing store and
credentials. All cases run offline without AWS credentials, elevated fixture
input or access to a production root.

M06a is bound to `prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 IAM-first credential revocation.commits the IAM intent before any create effect for the mutation catalog`
and `credentials.intent_precedes_effect` in
`src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminExecutionJournal.hs`
(source SHA-256 `863040768a9cda577cd558cbc54a35360030db99a087b523c16da804fd403319`).
It starts a fresh execution journal at the prepared-create phase instead of the
committed-intent phase, so a create effect would be reachable without a recorded
intent. The patch SHA-256 is
`42d69ac017671ac047576c61ad40a42d48895ff3472ad71e795931af757dd28f` and the
candidate SHA-256 is
`267df8d7c2f6c1d8b1d08aed62ae25549a6fe228711bbbe95f206f240d611dc0`.

M06b is bound to `prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 IAM-first credential revocation.revokes the Target generation only after IAM absence was observed for the mutation catalog`
and `credentials.dependants_precede_retirement` in
`src/Prodbox/Lifecycle/CredentialProvisioner/AwsAdminExecution.hs`
(source SHA-256 `95bbbcab7a47fee5295677c1436c3dee51033a89a9d3f959f7e36e012aaea7b8`).
It proceeds to revoke the Vault Target generation when the IAM identity is still
present instead of refusing. The patch SHA-256 is
`85817f2b964ed71065a63c12cc2aa3478bf4e4eb5a0a0dca8c8ee0fcf848cd48` and the
candidate SHA-256 is
`7d7d6e33b2a13f75a24c2288fd73c03e957b755d43306debc0d2f79fdb49a1f3`.

M06c is bound to `prodbox-unit.P04-T04 independent retirement verdict.calls the family clean only when nothing of it is observed for the mutation catalog`
and `credentials.retirement_requires_observed_absence` in
`src/Prodbox/Control/ProviderIamVerifier.hs`
(source SHA-256 `300c0917691c82e57ccad17315dfac7363c9c85828bdb138871fe7c5e7af7f3d`).
It makes the verdict ignore a Lifecycle-provider IAM role that still exists, so
`delete` would report the credential retired while a role remains in AWS. The
patch SHA-256 is `9fd6179a1129c9fa8138b25ea7c2a46617a757e65c9e6e2e39c54ac53869e621`
and the candidate SHA-256 is
`0a80380ac8d4fc82fe4e4556521fa8baef3346adb8b87f11dceefde815e19b01`.

M06d is bound to `prodbox-unit.AWS-admin Credential Provisioner Authority.Sprint 5.51 per-invocation credential slots.Phase 4 scopes a new shared backup and preserves its own retained genesis`
and `credentials.backup_writer_precedes_retirement` in
`src/Prodbox/ControlPlane/AuthorityBackupRetirementProduction.hs`
(source SHA-256 `2b23685f764a92af31a68dc3b45226d0ba32423e412cd0679b224d79b00ae344`).
It admits the matching retirement intent while the durable backup writer
settlement is still missing. The patch SHA-256 is
`7f4d1806ceb4576d82eb2bd1a8897445fb451aee081ff57a5a25ee66170c893a`
and the candidate SHA-256 is
`e9d554b7d9181414e5817b8fafc283d5deb7d1e69e5f59795a6bb6d0302b88ff`.

Run all four with `test run mutations:phase-04`. Individual commands are
`test run mutations:M06a` through `test run mutations:M06d`.

### Phase 3 assertion bindings

The reviewed M04 and M05 variants are three source-bound candidates in
`src/Prodbox/Lifecycle/AdmissionHistory.hs`; all require source SHA-256
`03844695f0097ed3338ca2a28f99ef9a3b5dde528d1f0b1a1325e0cc12f202da`.

M04a is bound to `prodbox-unit.admission history.never recodes an unobservable journal as never admitted for the mutation catalog` and `lifecycle.unknown_requires_recovery`. Its
domain-separated binding digest is `5708c5477913f657a8f5077021e9a676c2b392559e74b01341fffb292e927c18` and the candidate source
SHA-256 is `fab80904d0ef111244fdc4455cf472025c7245858ef8cfc77760e5f7197f0360`.
Campaign `1870490296166714` killed this candidate on its intended
assertion. [Phase 3 evidence](phase_03_authority_and_local_lifecycle.md)

M04b is bound to `prodbox-unit.admission history.never relabels missing existing history as never admitted for the mutation catalog` and `lifecycle.missing_history_is_not_fresh`. Its
domain-separated binding digest is `76183f982bf9ec7e5fe7f9d968be73784815e719c1ec77d4c2b816706c18f5ea` and the candidate source
SHA-256 is `7f3fa1d0c2dfe552abc4f9d6ad349daa20b744f4cd88dfb61fb588055a000db7`.
Campaign `1871271215949209` killed this candidate on its intended
assertion. [Phase 3 evidence](phase_03_authority_and_local_lifecycle.md)

M05 is bound to `prodbox-unit.admission history.blocks a no-change answer while an intent is unresolved for the mutation catalog` and `lifecycle.pending_intent_blocks_noop`. Its
domain-separated binding digest is `1317a84b87b354520515cb814a370b8766926673f1e0893587f717fd70039ed0` and the candidate source
SHA-256 is `b93fa4e240eb4a0dfd4ca1e4e0f2c14a13fff72a72bcefb15d2357c6f32eac84`.
Campaign `1872502208857401` killed this candidate on its intended
assertion. [Phase 3 evidence](phase_03_authority_and_local_lifecycle.md)

The M04c variant is bound to `prodbox-unit.admission history.never reads a journal mirror without its genesis record as never admitted for the mutation catalog`
and `lifecycle.uninitialized_mirror_is_not_fresh` in `src/Prodbox/ControlPlane/AdmissionJournalMirror.hs` (source SHA-256 `23e4f7fcd35ef5007aff170f780d28bde976688be3542695665c9097f1578807`): it makes a
journal mirror with no genesis record read as an empty, successfully read journal,
that is as never admitted. The historical binding digest
`b47816515089cc9bfa61cb0ee36f522fbe7c14b99aed274b191b1c9b6798f861` and
candidate source SHA-256 `88e548df6f6953a733bed25a54e7b21843d7a1c3194ea8dd8f3db3563d55087e`
belong to an earlier mirror source. The later campaign binding
digest was `e52d8412b652d8c291724d8cae31eeb9eaeccbf90abea219514af4d099bf20d6`
and its candidate source SHA-256 was
`6ecbbe4402fd02e2af9c1539407fe878adc1cb114d4ca16ecc858ee88acecd54`.
Campaign `1869360179899150` killed this source-bound candidate on the
intended assertion. [Phase 3 evidence](phase_03_authority_and_local_lifecycle.md)

The prior M04d campaign used the same mounted-journal source SHA-256 `23e4f7fcd35ef5007aff170f780d28bde976688be3542695665c9097f1578807`.
It accepts a successful bounded read of a same-size substitute despite the retained
commitment. The unchanged test `prodbox-unit.admission history.requires recovery when the journal disappears after its genesis reservation was used`
requires `lifecycle.modified_mirror_requires_recovery`. The binding SHA-256 is
`d7021a844ea7e9d0671cefff308a25a06ec105cf8675249916b8649995b7b328` and the candidate SHA-256 is
`20d5b49cc4b41be5e7286ddfaadcc651472b57806a4d3a34c3dee47764faa1dc`. Campaign
`1867284175735692` killed this candidate on its intended assertion. The
independent cleanup and exact source binding are recorded in [Phase 3](phase_03_authority_and_local_lifecycle.md).

M04c intermediate binding uses source SHA-256 `070f6256be7dcb522e6cea2327831c076e1863332b37b42f6a7362f33c6c65c3`, patch SHA-256 `a56b4a4b0f583a5b5375e97a6d5e52d4523d69d66b130d25d41f8732d0f41505`, and candidate SHA-256 `2612c7291ad6e53b2c2335cda6a12060a1d0ed1f77c7090152ace688c2a8af8a`.

M04d intermediate binding uses source SHA-256 `070f6256be7dcb522e6cea2327831c076e1863332b37b42f6a7362f33c6c65c3`, patch SHA-256 `265f1fa612718bf52cb762e11735b0e474e9a256bc9770aa6416d78d1043ed61`, and candidate SHA-256 `7c240842de50b39ea64cc91f01c6dddcd0678edf94377176cd3c8009f8aba5fa`.

Phase 4 refreshed these bindings after adding terminal AWS retirement to the admission history. The patch sites and selected assertions are unchanged. Campaigns recorded above apply to their historical source revisions.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M04a` | `b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef` | `3ae7b4de9c729eaa495e39257a0ffc3da769a4ea08595cb4a9cd7f7867f0146d` | `28cb9047e2ba1cb79561f299b08060468e3a383fbf275ba8cace50a9cc998b5d` |
| `M04b` | `b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef` | `63befa7492f7126a090d076d46915ca535dcc799f14a674e0b690cdb1c6f190d` | `7e918d9e6cb032c3bb42e106192f01ad87e5701e46b761b48653daf6998fb51b` |
| `M05` | `b92a5efff9d96d90bd010dba724a08b9a147d5c41b9c72df75590bfe5c9c63ef` | `5400068e5f4b2c73265be6b8fc1a2e7837c2b998136e695a439abbe460a13383` | `057b15c99aecac483ab39e88021b072655d97e28c0ff5bc5bd130411cf394ee6` |
| `M04c` | `1839060801cca9693defba989ac2d15c83b4fabbbf05fb7690e743e249744ef2` | `7bf077ce04141e0c3aa2496ca255756b96cd6a237ebae43d195270fe4ff50143` | `9a3af735d018240bd0d8cc763f451d80a3e37298e7d9a5fed51b2a12d27228a7` |
| `M04d` | `1839060801cca9693defba989ac2d15c83b4fabbbf05fb7690e743e249744ef2` | `3c1d31dbf0035c40f90844755a711418a6bf3024f4562ad0773e39a48d713387` | `6d1ff1f7d0475295573ee890781f17f867d32927c9416e1941b3d74fde920270` |

The retained mirror now uses these reviewed Phase 3 source bindings.
The assertions and mutation sites are unchanged.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M04c` | `be4b4637bfeb70c634d80fd4b63763adc147bfa8b3a7b13b7c2e6b08bac10aab` | `254e35cf02b4976da33c890779f333e7dab809b66312feb99a4eb01f6bca57b3` | `bffdf410eb2c1e16e3d38a91104db0f5274af232bbd87cb2a8c3dfaa7e5a2522` |
| `M04d` | `be4b4637bfeb70c634d80fd4b63763adc147bfa8b3a7b13b7c2e6b08bac10aab` | `b91bcc889d8f360aac4cea40f22ac98b12fe4c506efda89e45429b58507a5d98` | `88b63d14cde9bd709b1fc6f02bf508538c850d5c8af3bf80b08cdb1d7473a877` |

### Phase 2 assertion bindings

The A02-06 backup-content variant M03c is bound to
`prodbox-unit.backup content integrity.detects a same-size content change for the mutation catalog`
and `backup.rejects_same_size_corruption`. It omits file bytes from the keyed
commitment while preserving paths and sizes. The current source SHA-256 is
`c04744eb50e05203f065b9b7a075573ea77bfc77aa38b652fbecdae60aa9ffac`, its
binding digest is `5aa1df6dc2f6e71b86d5bd23aa5458722280d82b14f58485ad5679b0dfbad5b7`,
and the candidate source SHA-256 is
`1e2c51d66d8ae3602a544258e12589ff6efda16d667030d9c26475b6dc3f2437`.
Phase 3 campaign `1874476381296207` killed the pre-format source
`7aca5ecab9ef52645619545082a003149a03f6e0db687cdacc082b390478c7f4`
on the same assertion, with independent cleanup. The current source
and candidate have identical formatter-normalized forms.
[Phase 3 evidence](phase_03_authority_and_local_lifecycle.md)
Historical campaign `1850537365253977` killed the Phase 2 source
`ea7a7eba1baad1eac748deb9d56cd1517bdafd0026c8f2226b7730d0cc02fa2d` on the same assertion.
The historical receipt and exact cleanup are recorded in
[Phase 2](phase_02_vault_minio_and_bootstrap.md).

The reviewed M03 variants are two source-bound candidates in
`src/Prodbox/Control/Unlock.hs`, one per assertion of the catalog row. Both
require source SHA-256 `ca2b33da348d85b5ecd16dd66ff01a6729453b2d7bfe4e4cd3c9ce4f20d4ce09`.
The M03a variant (production policy) is bound to
`bootstrap unlock policy.never selects the test self-unseal policy for production for the mutation catalog`
and `bootstrap.production_rejects_test_unlock`: it makes `unlockPolicyFor`
select the test self-unseal policy for every environment. Its domain-separated
binding digest is
`fbd0ccc75bf249dbbe4379555a6c95726ff1f45a60b3329ccae7db8ed55f9102` and the
candidate source SHA-256 is
`52520d8d04326ccde9ddc120d235b5f90c0b9100baa499e4ff1f207612abd72e`.
The M03b variant (Vault incarnation) is bound to
`bootstrap unlock policy.initializes only an uninitialized Vault with no unlock object or pending record for the mutation catalog`
and `bootstrap.preserves_vault_incarnation`: it makes `initialisationAllowed`
ignore a recorded unlock object, so an initialization over a storage-identity
disagreement is permitted. Its binding digest is
`21b28e5ab6d01a75283fe9b15828c6e561115340f4f3c9ef87bab3d1f6053e4d` and the
candidate source SHA-256 is
`37dc65b9a1386118736e98827f8b88b67638a0f4dc95350dddf37f9046fb4b5f`.

The current reviewed Phase 1 bindings below retain the original assertion and
patch site for each case. Earlier campaign results retain their original digests.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M01-unknown-recreate` | `81af68089f13fcc4c3893009ffcac8938d5020f352eb20e4c818d9ca50a49a4b` | `d6606fc0e6fb80fee81bd8009892ee03d217ff27d46651fc669a1a0b72fb93e1` | `6cb720684453a8c6fe3da154093fb187c6d6c464ff9d7f8e030790afffb196a1` |
| `M01-authority-unobservable` | `003d10583f151dda114a8850ccb068df88b66a46cc964ee62a3b543fd5f9ec28` | `4b4801504720baa1f06b78493d64e752a668d3ef7b84b58cb46501f314716215` | `4e2cb037fcf10e1156e295485658589d767b1f8b9a9b5fd646473fe68c1d8f1a` |
| `M01-foreign-namespace-cleanup` | `cf971205bf379865d7d9b4d2fcc6c0bfa1604861a85790b10251f46ea8cb0f0e` | `cba734e81187503a2e53c98f3e8c6f2c33ea152e5864bfb7ad7fa86b7868ca06` | `e925e965ae6391e983ef7b253302f0a884d1bff159c8cede64589ee0b83e4b05` |
| `M01-replaced-namespace` | `cf971205bf379865d7d9b4d2fcc6c0bfa1604861a85790b10251f46ea8cb0f0e` | `119a057fcc96b07151760cb8e7de23209dc7a52922b7b291789cec4205c3e276` | `5cff905413c19ff6bdb5088bf6b71ecf86d12035033508ff52c16f70b6939da1` |

### Phase 0 assertion bindings

These bindings identify unchanged assertions in `test/unit/Main.hs`; they are
not mutation results. The first three are in `numerical phase plan contracts`,
and the final assertion is in `Sprint 0.21 citedSourcePathsInDoc`. Both groups
exercise `src/Prodbox/CheckCode.hs`.

| Assertion ID | Selected test | Required failure |
|---|---|---|
| `plan.rejects_future_dependency` | `rejects future numerical phase dependencies including range endpoints` | The unchanged future-phase assertion fails when dependency direction rejection is removed. |
| `plan.requires_valid_remover` | `checks canonical removal row owners and duplicate identities` | The unchanged invalid-owner assertion fails when owner validation is removed. |
| `plan.requires_bound_evidence` | `requires available scoped evidence and removed owned rows before closure` | Separate missing-record and foreign-phase mutations fail their corresponding unchanged assertions. |
| `plan.rejects_missing_source` | `refuses missing or escaping source paths` | The unchanged missing-source assertion fails when a known absent current path is admitted. |

The initial M00 source variants are one change each in `CheckCode.hs`: make the
`dependency >= owner` guard false; make the removal-row owner-validity disjunct
false; make the missing-evidence guard false; make the foreign-phase guard
false; or add an early success for the deliberately absent Host/Tool fixture
path in `currentSourceObjectExists`. The last patch uses this exact guard:

```haskell
| path == "src/Prodbox/Host/Tool.hs" = pure True
```

Each patch must match its exact reviewed site
once. The unchanged test selection is the corresponding group above, and a kill requires the designated
assertion's failure, not merely a nonzero exit. The five variants were compiled
and each failed its intended unchanged assertion; baseline, identities, budgets,
and cleanup observations are recorded in the [Phase 0 evidence](evidence/phase_00_validation.md).

At checker source SHA-256
`2eef04e221c26d84c8794c4cf986c8b3c06b59d6d6981c357d8275c39b8d6464`,
the five proposed one-site patches were generated in memory as Python
`difflib.unified_diff` over the complete source with `a/` and `b/` path labels.
Their SHA-256 values are listed below to identify the candidates; regenerate and
re-review them if the source, patch generation or assertions change.

| Variant | Proposed patch SHA-256 |
|---|---|
| Future dependency | `6b8b4b8b01b3c240db252e1203eb3c7a7052b810dbd96350962ae551746e8a40` |
| Invalid remover | `ca951983a39edd484e4b520566f257a851278f8fdae3f9edfd500182c4089abe` |
| Missing evidence | `7e0f9923877daf9af1ab68b987852dd5ff54fd00c29dc3a418f14327b2f84d42` |
| Foreign evidence | `9e792e8e979f4f8851fc49411a40df57a9777585545ff2bab86e162f8ef13abf` |
| Missing current source | `aeba094c1f58ba0e97fbc97a714cf9be679784c331d426b43ac99be8608c4505` |

### Phase 1 executor replay of M00

The public mutation catalog includes the five checker variants against the
current checker bytes. Each uses the existing focused fixture with its
designated assertion marker. The Phase 0 scratch results remain tied to
their original build. The registered replay is pending.

| Variant | Source SHA-256 | Binding SHA-256 | Candidate SHA-256 |
|---|---|---|---|
| `M00-future-dependency` | `d6b4a5e65ddcb3c777a2f47cfffcba0b7fbeb030ee3c24305f925d9c42abf634` | `c3ca556654495b6ad3396d3377bb5f6e63723fc701211624bf4e22ca645d8226` | `dff53bb1e06d4bc23512642eb67f884d0e31bff19b599ab45d896b14e981c082` |
| `M00-invalid-remover` | `d6b4a5e65ddcb3c777a2f47cfffcba0b7fbeb030ee3c24305f925d9c42abf634` | `e3c3bbd959a53a57d5dfa4d3cef156c6de173b6f2eda8c3c42f5c5fbd9315168` | `ff46a5b49c13fb5c454b4e47b65d9ea9b16aefe271c5feedc5099bab3e1929dc` |
| `M00-missing-evidence` | `d6b4a5e65ddcb3c777a2f47cfffcba0b7fbeb030ee3c24305f925d9c42abf634` | `ed1f74f6ed9755e4c5b2f78911224b727f9f0d1c373789a4c4b4d101f89e7c9b` | `92eb4c910b9469a756755ffcd221569dccac2563e13b6536dd608aabc3db55eb` |
| `M00-foreign-evidence` | `d6b4a5e65ddcb3c777a2f47cfffcba0b7fbeb030ee3c24305f925d9c42abf634` | `8cc0f1f7ca5cb8567b2108c0936254b8246b41db930c50a7cc391996e4743e76` | `185fc0dfcadaf1f7927aabfa2c8a00160448a87e7fcd123459055e75e875a920` |
| `M00-missing-current-source` | `d6b4a5e65ddcb3c777a2f47cfffcba0b7fbeb030ee3c24305f925d9c42abf634` | `086d71f0b22fde86fb384e02dc3278bb61f0ea21ed82840c24a9eb40004c5914` | `642d5b5e03a48eda72a976e151bb7b68534a02895d27544dcceed6ffbcdcc581` |

## Result rules

| Outcome | Meaning | Counts toward required critical detection? |
|---|---|---|
| Killed | The mutated code compiles and the designated unchanged behavioral test/assertion fails for the intended invariant | Yes, with exact failure evidence |
| Survived | Mutated code compiles and relevant tests complete without detecting the defect | No; strengthen the tests or establish reviewed equivalence |
| Invalid | Patch-site preconditions fail, the patch does not apply, or compilation/typechecking fails | No; replace with a compile-valid meaningful fault |
| Inconclusive | Baseline failure, unavailable dependency, harness crash, unrelated test failure, generic timeout, or missing result | No; repair execution and rerun within an explicitly declared budget |
| Equivalent | A documented review establishes the mutation cannot change supported behavior under the recorded contract/source identity | Only as an explicit justified exclusion; seek a meaningful replacement fault |

An unrelated test failure cannot be relabeled Killed. A timeout alone does not prove the intended fault was detected. The expected assertion remains unchanged between baseline and mutant. Do not weaken tests, delete a case or silently alter the scope to obtain a green gate. Surviving non-equivalent critical variants, invalid/inconclusive substitutes and missing required results keep the phase open.

## Execution and isolation

1. Pass the unmodified baseline using the same selected tests, trusted dependencies and toolchain. Bind results to the baseline source/build identity so a stale artifact cannot kill a new mutant.
2. Apply exactly one reviewed semantic source mutation to an isolated non-secret snapshot with a separate build directory. Do not modify the working checkout, operator executable or tests under evaluation. When testing an observer, keep its external meta-test independent and unchanged.
3. Run within fixed build, test, memory/disk and cleanup budgets declared before execution. A budget extension is an explicit new attempt, not invisible deadline refresh. Record patch identity, intended and actual assertion/test outcome, elapsed time and cleanup.
4. Dangerous ownership/deletion/credential mutants execute offline against pure or provider-boundary fixtures. They receive no real AWS credential, `test-secrets.dhall`, elevated input, operator data root, current kubeconfig, unrestricted runtime socket or artifact publication capability. Enforce isolation through the process/container boundary; environment clearing alone is insufficient.
5. Build with prepared trusted dependencies and no provider egress. An unmodified outer runner may create a reviewed disposable local fixture and expose only its exact scoped interface. It verifies cleanup independently; a mutant cannot authorize its own boundary or certify its own resource absence.
6. Never deploy/publish mutated images or binaries to production or real AWS. Live provider/public-edge qualification runs separately identified unmodified code. Mutation evidence demonstrates test sensitivity, not actual AWS/Kubernetes success.

Re-run affected variants when implementation, relevant tests, observers, patch definitions or supported contracts change. Reuse the same named invariant across the offline mutant and real acceptance scenario. Maintain small selected cases around changed critical code rather than a global mutation percentage or a mutation of every expression.

## Delivery order and cost

Phase 0 defines the catalog, result schema and closure rule and runs M00 with current build/test tooling in safe scratch copies. It does not wait for a general mutation runner. Phase 1 implements the minimal bounded executor in the existing scenario/evidence path, proves isolation and outcome classification, and reruns M00 plus M01/M02 through it. Include a real compiled surviving calibration fault and separate invalid/inconclusive executions so “any nonzero exit means killed” cannot pass.

Expose named cases through the same scenario registry, including `test run mutations`; cumulative phase execution includes the relevant owned variants. Exact-source and expected-test selectors are data in this Markdown catalog and its implementation bindings, not a second test orchestrator. Pure build/fixture cases may enter `dev check` within its declared budget. Do not run a real cloud campaign per mutant or make a generic mutation framework a prerequisite for product delivery.

Each later phase adds its current-capability variants and includes them in its own closure. Phase 10 reruns the final affected catalog; it is not the first point at which earlier mutations must detect their faults. State mutation outcome counts and scope without treating their percentage as a reliability guarantee.
