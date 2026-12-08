# Phase 5 Validation Evidence, 2026-12-07

**Status**: Reference only
**Supersedes**: N/A
**Generated sections**: none
**Applicability**: Phase 5 live storage-canary lifecycle, independent observation, scoped quota and source mutations.
**Phase**: 5

> **Purpose**: Bind the Phase 5 acceptance and cleanup results to the public operator, exact test scopes and independent observations.

Relative transcripts in this record are under `.build/phase5-independent-canary-inventory-20261206.rRVss1/`. They and the published reports were read in this checkout. Earlier refusals and their supported recoveries remain in the [phase record](../phase_05_first_complete_aws_lifecycle.md).

## Build and scope

Both consecutive cycles used source manifest `cac8d2acd7fa1561dc027846eaf40b84f9de894653f6b4082b1d172dd1490d8b` under `prodbox-source-manifest` version 1. The operator SHA-256 was `7c3a6bceae5f6aad81915ad7639967638c9b4604911aaa2e9f9e8b05dec83cdb`, with scenario binary binding `a086ccea0ac94ddf54670a128db59a898942e5d159a3ee56270034b28ab11fa1`. The saved runtime image configuration digest was `sha256:d34d93f1b92692d9c5c7bd399c85f7cea59837b1e83f9ee21deeb2f54ff66168` in both test roots. The scope-bound bootstrap inputs were the kind executable SHA-256 `50030de23cf40a18505f20426f6a8506bedf13c6e509244bd1fa9463721b0f54` and node archive SHA-256 `14bb2d45444f0ece9bb26daadc440f4ca59d51ef64b8782fd5c9c6839efc4a07`. The exact images and artifact bindings are in `pair-qualified-identity.log`, SHA-256 `5e7f87278d5cd97ba7ab5c7a072be58fce05f57e8bfb3290cf1213121dce46a1`.

Each run executed `prodbox --config <selected-test-config> test run phase-05` against its own local kind, Vault and Authority and the authorized AWS test account `751103452346` in `us-west-2`. The launcher required 5.5 GB free, measured 6,297,477,120 and 5,578,125,312 bytes before the two launches, and ran each scenario with swap disabled. The declared budgets were 50 minutes for primary work, 65 minutes through cleanup, 1 GiB memory, 1,200 CPU seconds and USD 1. Actual billing was unmeasured. The declared workload was a single temporary versioned S3 bucket, two sample versions, one delete marker and one intentional residue version per scope. The runs exercised the management stack and the listed faults sequentially.

| Cycle and UTC interval | Selected deployment and root generation | Non-secret config projection | Scenario run and operation |
|---|---|---|---|
| 1, 2026-12-06 23:25:44–23:54:30 | `run-a032d3fce26e5720d644f78fb1dcf16d`, `ccf0e1e5a1035ac91ee0905b46dbae17` | `2980f96ef39ab5e90814746b549a8bcb1b4861e70f4b94446906e24485f6d025` | `0c3ae617bcce9924a9dacb8e19a37441`, `753b162926291100eae34e3a1062a80b` |
| 2, 2026-12-06 23:54:32 to 2026-12-07 00:23:03 | `run-9bafd63392a5a50f38e7568d3c848451`, `8fdab5d20102006c2e9fb9c0303ba98b` | `53294435dbdf8f94fab9f72246a9e3e8f72e6b5f9da5bec479290fa87b2207d5` | `dbb33e6c98ecc80f83e53487d6f5977d`, `712d2eea1021dfb6728f4fc1f4b66141` |

## Real acceptance and settlement

Both public scenarios exited 0. Each published six satisfied claimed and six satisfied independent observations with `PrimarySucceeded`, `CleanupConfirmed` and `EvidenceChecksSatisfied`.

| Case | Observation in both cycles |
|---|---|
| A05-01 | The scoped canary reconcile reported two verified versions and a delete marker. The independent signed inventory checked both stored versions and their contents, the marker and an empty multipart inventory. Ordinary delete and replay each returned 0. Independent observations confirmed the exact bucket, Provider IAM and Vault Target absent. Replay reported the Authority's recorded AWS retirement, and an independent node query confirmed the management node was Ready. |
| A05-02 | The retained operation was present before the effect and the independent pre-create inventory established absence. The Worker deliberately withheld the response after real AWS creation. Signed bucket tags independently confirmed the exact owned bucket. The original digest and submission resumed through the public recovery command. Both retained operations were epoch 1 and sequence 2 on `registered-slot/100/generation/1`, with request digests `2cd68227b924e64f78410b3c7d325f0711dfd6ceb182ee847f7ebd9d5b8fa126` and `58546254cc5db81cf2f94dc3c51fe7dc2f747ad4c76f4ffd9d4cd742fe15eff3`. |
| A05-03 | The runner removed the exact admission projection during the registered control and restored it. Ordinary delete refused and the independent S3 observer still read both versions and the marker. The actual version inventory with a mismatched expected owner returned HTTP 403 after the correct owner query succeeded. The offline controls also exercised unanswered and accepted negative probes and a transient read followed by complete inventory. |
| A05-04 | The registered residue operation left an extra actual object version. The independent signed inventory observed that version and the public status rejected the mismatched inventory. Ordinary delete independently read the exact bucket absent after cleanup. |
| A05-05 | The scoped policy and privilege exercise addressed the installed Provider. The attested quota action returned `CURRENT_SATISFIED`, and the public check and status matched the separate signed AWS observations before and after. The quota exercise required no increase. The recovery command refused the wrong digest before dispatch and the stale digest after completion. |

Separate control deletion retired each test node. The original Docker node, volume and network IDs were read before teardown and independently observed absent on the same daemon afterwards. Both original test-root identities and their retained records were present. For the exact cloud and control records, see the following transcripts and published reports.

| Raw record | Cycle 1 SHA-256 | Cycle 2 SHA-256 |
|---|---|---|
| `scenario.log` in each cycle directory | `333a91e93446add845c00b9572076d67261bb68f1c4d347184ae065062faf761` | `1d8e1fba4ca2e125277b95d2be4345f3b7106f7adb417e1b67153e5e38a9cc8d` |
| Published report under `.build/scenario-evidence/<run>/phase-5-case-1-operation-<operation>.json` | `13f99b6b1346689cba43219b49551712d17fb517cd329c95716b5c74ef2774e3` | `cd8388f1e27b988bee8fdb82833cd5c935ef663581416be40938c7a2840393ae` |
| `independent-started-control-identities.log` | `8b82bef5205fb00ce1ac2baf0b913091ffe97460f2618072dfe2e1bed4aaf698` | `d3e51bd0f30d50dda16b9c2e8425846d333e444f2f24c3665457732dfe8f156f` |
| `independent-retired-control-identities.log` | `2e8b97877ed21d9f463c950cc2b54d0ee29742e733500d824e4484623aefa7b6` | `0179d79a906c1c2946717651813aa86880bbb81d49262cdf6e34dce747f8ae33` |

## Critical source mutations and gate

M07 exercises exact resource absence, independent delete read-back and retained recovery custody. M08 exercises independent detection of retained residue and the refusal to infer absence from denied or unanswered inventory.

Campaign `438631799181934` ran `test run mutations:phase-05` on source manifest `baf3937130b5067a981eac90388ced72a74f72742d857752927143b8798ff36b`. It reported all seven designated failures, with isolation and cleanup confirmed. The log is `.build/phase5-corrected-gate-20261206.3DT9OX/mutations.log`, SHA-256 `b65b6ef8bb9d9abc382a2aa2eaba6440da2cc8e099e299ab1522af3f75a14561`. The independent cleanup checks found all 56 recorded container IDs, their seven disk volumes and the case workspace pairs absent. The mutation source and designated tests for M07b, M08a, M08b, M01 and M01-authority-fence remained the same across the later refinements and their unmodified tests passed on the qualifying build. [Reviewed source and assertion bindings](../mutation_cases.md#phase-5-assertion-bindings).

The refreshed M07a ran in exact isolated campaign `452130621572068` on source manifest `fefd686b9a248d5354dc281ec146e1629c281dcd83cc42a329341e94600df0d5`. Its unchanged baseline passed, the mutant compiled, and the selected assertion `delete.requires_resource_absence` failed. The attempt took 1,547.7 seconds. Its log SHA-256 is `36a180cf0d991d9be3a59bf328aeeea7eb6fa1d3fb3f17d6f1a1fda2502c2ae2`. The independent audit found all eight recorded container IDs, the exact work volume and the case workspaces absent. Its transcript SHA-256 is `c7214aabe083ec75821421cf7095d55e2d5069656863c4d2cd724b18dbf9660a`.

The refreshed M07c ran from 00:23:11Z through 00:51:26Z in isolated campaign `457298422793092` on the live pair's source manifest. The unchanged baseline passed. The mutant compiled and failed `delete.preserves_recovery_custody`. The isolated attempt took 1,621.6 seconds and reported `MutationKilled`, confirmed isolation and confirmed cleanup. The baseline binary binding is `3f8e01b294ee58de80b37d0a5dbb8df88b8f512cc81d26d250ac5926498d1a5e`, the patch binding is `84988d6b0f34ec581af56ec1fa362b852ccd14e1eec0c26bc4bc80e5839fa9ed`, and the mutant binary binding is `99b294ecaadb101df71b9d8159996b71ecfcaa587aae663e746edffe91ffc63c`. `M07c-current.log` has SHA-256 `678523354feef101bbf5990aaebbb7d57168946e7c0310eec1ddf8d1d9f987dd`. The independent audit confirmed the eight recorded container IDs, exact work volume and case workspaces absent. `M07c-current-mutation-settlement.log` has SHA-256 `813ffbfc879eb45045f79d44c0ea63a6c8a741bfc4147b42b90d3e4e7c04f230`.

The canonical `prodbox dev check` exited 0 at 23:36:01Z on the qualifying operator. It passed 10,380 main unit tests, 27 Authority admission tests, 35 authentication tests and 935 authenticated transport tests. `dev-check.log` has SHA-256 `466b6d9ef0c66f34a17fd5b9bab3172f678840bd38e35233d38547cc3c072c1e`. The focused independent-observer tests also passed, along with the seven designated unmodified test selections. The two focused assertion transcripts have SHA-256 values `e7a9ac50502739670ff0adb8b83bc0fc6e1723ca0650e0b1d7589146a5d42620` and `94190f1dfa7a6d0c4abd90aa74512f49e775abe09dec13ff80b5a3a3ad0631ea`.

The four retained Phase 4 credential and backup retirement assertions also passed on the qualifying build. The source SHA-256 values for their mutation sites match the reviewed Phase 4 bindings. The source identity and four-test transcript is `phase4-retirement-assertion-regression.log`, SHA-256 `f8ad4d7be623e841755623717e3e81d04e42f9090c5c8924859018593b853bb2`.

## Validation disk maintenance

These actions concerned already-settled earlier test scopes or isolated dependency copies. The qualifying live scopes used their supported cleanup paths. The transcripts identify the exact originals, current consumers, verified replacement bytes and observed free space. The measurements include other work on the same filesystem.

| Hand-action transcript | Free bytes before → after | SHA-256 |
|---|---|---|
| `archived-settled-third-fourth-and-fifth-contexts.log` | 6,141,833,216 → 6,214,930,432 | `916d8ab90cc2e414bb40a5d62dfc37ce653ec07a8fd9b85c7673b4666619aa86` |
| `settled-seventh-scope-and-M07a-runner-archive.log` | 5,208,322,048 → 5,363,892,224 | `0e408d3649bd3431b91631fd65e636109064ea7da1276743f6ad8f14ecffd762` |
| `retired-settled-phase4-e4cf-image.log` | 1,657,675,776 → 1,938,259,968 | `340368b0239294365f6867042860d75c1ffe4fd190e0aab9c71babbeb0147bb2` |
| `archived-settled-phase4-e4cf-runtime-contexts.log` | 2,192,973,824 → 2,645,430,272 | `5ec179e48096c2bbeb52018ad59fb7fae040d1b4f704782df5539a8ac54bf5ea` |
| `archived-settled-first-and-second-pilot-contexts.log` | 5,046,800,384 → 5,077,770,240 | `2b6e2644a123bf39b30df36349e7f593545f0799624c789bb8d848816da81f1b` |
| `archived-settled-phase4-combined-context.log` | 961,155,072 → 1,116,078,080 | `71ffe973b49063643c71b4bd80d738352418dfcc6df864e14cab141c67cf3760` |
| `settled-M07a-dependency-archive-consolidation.log` | 1,477,263,360 → 1,881,600,000 | `b1e22114a8c962189d205891a2469f175d3c28cf0bf9da35ce10bc274c5c4214` |
| `M07c-current-mutation-settlement.log` | 3,086,499,840 → 4,114,681,856 | `813ffbfc879eb45045f79d44c0ea63a6c8a741bfc4147b42b90d3e4e7c04f230` |

Quoted digests identify public artifacts and bounded, non-secret evidence. Raw fixture contents and ephemeral credentials stay outside the evidence records.
