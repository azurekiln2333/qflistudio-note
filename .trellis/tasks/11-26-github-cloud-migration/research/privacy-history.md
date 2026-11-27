# Isolated history privacy handoff — 2026-11-27

## Status and boundary

P3's isolated history sanitization is complete. This is a static Git/text/hash privacy result, not build, test, analyzer, signing, installation, or device acceptance.

- Original unpublished main: `759ed709f7d927e484efd17c178b26f58b278b30`.
- Final sanitized main: `24928e9d0ba05b202956d5dc5c3fe0a73a81e357`.
- Final sanitized tree: `c53381b99d39bd9180bf7b9820afaf1cf99ad929`.
- Superseded candidate: `526e3a0d9dcb88a2abf60bb65e7cf23c9853ec81`. Main had imported this candidate before the scoped component correction. It must not be published.
- Original commits retained: **38 of 38**. No commit was dropped or squashed.
- The component correction writes only a new external isolated repository and evidence. Its source before/after snapshots show unchanged refs, symbolic HEAD, index, and all 587 inventoried current files. Main's source remained on the superseded candidate during this work.
- All earlier candidate sanitized SHAs are superseded by the final SHA above.
- Original unpublished objects, signing material, original files, private maps, and tooling remain outside every public repository. Do not publish the external backup, isolated object database, or original bundle.
- Source integration belongs exclusively to w5Z:p1. P3 did not import the graph, stage files, change source refs, push, or touch the target checkout. Main authorized only this current public report update after final graph validation.

## Verification evidence

| Check | Result |
| --- | --- |
| Original and sanitized commit counts | 38 / 38 |
| Parent order and topology | Verified for all 38 mapped commits |
| Author, committer, dates, other non-tree/parent headers | Byte-preserved for all 38 |
| Commit messages | All 38 checked; no prohibited Co-Authored-By or Generated with lines; zero removals needed |
| Unique original / sanitized blobs | 522 / 522 |
| Unique blob/path pairs scanned | 583 / 583 |
| Historical changed paths | 34 |
| Unchanged file entries, including mode/type/blob | 9,616 |
| Synthetic path/URI fixture entries preserved byte-for-byte | 96 |
| JSON blob/path pairs parsed | 49 |
| Unsigned OHOS profile revisions | 38 |
| Private residual findings, built-in scan | 0 |
| Private residual findings, independent scan | 0 |
| Exact original signing-value residuals | 0 |
| Signing component candidates | 9 full paths, 9 basenames, 5 distinct stems |
| Prior candidate component residual | 1 stem-only occurrence in 1 blob, carried by 29 revisions |
| Final component residuals, raw/decoded/path/commit scans | 0 |
| Scope relative to prior candidate | 1 blob/path changed across 29 revisions; 10,225 other file entries unchanged |
| Independent deterministic graph/hash comparison | Matches for all 38 commits; 9 commits unchanged from prior candidate |
| Generated/cache/runtime/build-output path findings | 0 |
| Source refs, symbolic HEAD and index during correction | Unchanged |
| Original preservation bundle | Verified |
| Sanitized bundle | Verified; advertises only refs/heads/sanitized-main |

The independent verifier does not import the rewrite module. It reads Git objects directly, checks the complete mapping, mapped parents, metadata, messages, path sets, modes/types, unaffected blobs, fixture bytes, profile structure, JSON, binary/generated inventory, and source-ref/index hashes. Both scanners deduplicate findings by `(blob_oid, path)` and report only categories, paths, and counts. A separate value scan compares original signing-field values in memory without emitting those values.

### Scoped signing-component correction

Main's static diff found that the superseded candidate retained an original private signing stem in `native-audit.md`. The earlier full-profile-value scan missed this stem-only prose occurrence. Its zero-residual result did not establish component coverage.

The followup derives 9 basenames and 5 distinct stems from original historical signing paths and the preserved working profile. The scan found one stem-only occurrence in one `native-audit.md` blob carried by 29 revisions. It found no full-basename, tracked-path, or commit-object component matches. The isolated correction replaces only that occurrence with `<private-signing-basename>`. Every other file entry and all commit messages, non-tree/parent headers, modes, path sets, and mapped parent order remain unchanged relative to the prior candidate.

The final graph retains all 38 commits. Exactly 29 commit/tree IDs change from the prior candidate; the first 9 commits remain identical. An independent read-only scan compares case-insensitive component substrings across all 583 reachable blob/path pairs, decoded quoted strings, tracked paths, and commit objects. It reports zero residuals. Independent content-hash recomputation matches the complete replacement graph. Original private commits and the prior residual blob are not reachable from the final branch. No private values or matched excerpts appear in component evidence.

Historical verifier preservation was also checked beyond assertions: the entire native-verifier implementation from `function loadBridge` onward is byte-identical in 30 revision entries. The Android verifier from its Gradle-cache declaration onward is byte-identical in 19 revision entries. Only tool-input defaults and preflight guards were changed.

### Reviewed non-private exceptions

These are not private residuals:

- Synthetic URI/path regression specimens in `test/external_open_test.dart`, `test/markdown_offline_test.dart`, `test/note_document_offline_test.dart`, and `tool/ohos/test_collect_note_device_audit.py` retain original bytes.
- Generic path-normalization examples in `.codex/hooks/session-start.py` and `.trae/hooks/session-start.py` retain original bytes. They do not identify a real user or installation.
- Historical `tool/ohos/sign_note_audit.ps1` references the documented public SDK signing-test fixture. No key, certificate store, SDK binary, or private credential blob is included. This exception does not permit production signing material.
- Binary history entries are source image/icon assets, including app icons. No binary was modified. No generated package, native library, key store, cache, or build output was found by the path inventory.
- Author/committer identities are deliberately preserved as commit metadata, not silently redacted.

## Remediation category/path map

| Path or scope | Category | Treatment |
| --- | --- | --- |
| `ohos/build-profile.json5` | Signing fields, references, local signing comments | Remove completely; retain products, modules, targets, modes and SDK values |
| `.trellis/workspace/project/index.md`, `journal-1.md` | Identity-named historical workspace and headings | Neutral destination and headings; retain dated sessions and progress |
| Historical `.trellis/tasks/**` task/research artifacts | Machine roots, cache/SDK paths, attachment paths, task identity fields | Neutralize private roots/identities; preserve useful suffixes and technical evidence; parse JSON strings before replacement |
| Historical signing research | Signing basenames and public test-password prose | Neutral descriptions; preserve surrounding evidence |
| `tool/ohos/build_note_audit.ps1` | Machine-specific executable defaults | Explicit inputs or QFLI_FLUTTER_SDK / QFLI_HVIGOR / QFLI_JSON5_MODULE; keep stale-success invalidation before input failure |
| `tool/ohos/inspect_note_audit.py` | Machine-specific SDK/JDK defaults | Explicit inputs or documented environment inputs; require SDK/JDK only within signed inspection |
| `tool/ohos/sign_note_audit.ps1` | Machine-specific SDK/JDK defaults | Explicit/environment inputs, forward SDK/JDK to inspector, preserve revocation preflight before tool checks |
| `tool/ohos/test_build_note_audit.ps1` | Installed Flutter version-file path | Derive from QFLI_FLUTTER_SDK |
| `tool/verify_android_offline_bridge.ps1` | Historical compiler/JDK/Android JAR defaults | Explicit inputs or QFLI_KOTLINC / JAVA_HOME / QFLI_ANDROID_JAR; retain harness implementation and assertions |
| `tool/verify_native_document_bridges.cjs` | Historical ETS-loader default | Require OHOS_ETS_LOADER and its typescript/json5 modules; retain fixtures, implementation and assertions |

Absolute shared-core roots are changed to the neutral canonical relative directory. The `vendor/re_editor` suffix is retained. Ordinary historical package identifiers and unrelated relative-directory references are not globally renamed by this privacy rewrite; current dependency portability integration is separate.

## Current owned helper snapshot

The four current owned files were reviewed as text and hashed. Their original external copies were independently compared to original-HEAD blobs: all four match. No original backup was overwritten.

- `build_note_audit.ps1`: canonical `../qflistudio-core` directory paths; unchanged package/manifest key `qfli_studio_core`; actual environment names in diagnostics; missing-tool input checks occur after old build-success invalidation.
- `test_build_note_audit.ps1`: canonical sibling directory and environment-derived Flutter version record.
- `sign_note_audit.ps1`: environment resolution remains early, but SDK/JDK existence checks occur only after output-lock acquisition, independent stale-success revocation, device/bundle/metadata/hash preflight and unsigned inspection. Explicit SDK/JDK values are forwarded to the inspector. The original revocation block is byte-preserved.
- `inspect_note_audit.py`: canonical sibling directory, explicit/environment tool inputs, no SDK/JDK requirement for unsigned mode, signed-input requirements inside signed inspection, and stale inspection FAIL publication before fallible work. Existing tests that patch a Namespace without SDK/JDK attributes remain supported.
- Drive-root literals in the four current files: **0**.
- Existing `test_sign_note_audit.py` and `test_inspect_note_audit.py` were read as text. They were not run. Main will arrange execution on GitHub.
- Current root verifiers and three collector/test files owned by other workers were not edited by P3.

## External artifact checksums

Artifact names below are relative to the private external `history/component-followup/` directory. These final artifacts supersede the prior candidate for coordinator import. Prior artifacts remain preserved in their original external locations. The artifacts are not public repository inclusions.

| Artifact | SHA-256 |
| --- | --- |
| `sanitized-main.bundle` | `67b279c88f5e4f87af964c5055d79ca50a037437be9922663edf2bb793e0c542` |
| `old-new-commit-map.json` | `1e3db2cee31d67ed8187e15ef89ec79719d53b63fcb90db3a9759d3824077850` |
| `prior-final-commit-map.json` | `21c0c7d2ce2a1b86222761f2984730c1c137d96a23a3757ebcad041b9609cc90` |
| `stable-graph.json` | `e6c7fa7b0b17d5793add9c9a6bb1cd0c25010b2e2568455a011231e5ab501582` |
| `final-evidence.json` | `a08b4b45db43e2b2fe5195bc5e67149c6d809f307ccb61d01f59ad58f540bd64` |

`independent-component-verification.json` records the separate raw/decoded substring scan. `checksums.json` includes its checksum and all final evidence checksums. The original preservation bundle is unchanged.

The prior `history/main-only-import.md` identifies the superseded SHA and must not be used as current import instructions. Main must use the final bundle, head, tree, and checksums above. Import only its explicitly named `refs/heads/sanitized-main`; never import all refs or copy the isolated object store. Do not merge the original main into sanitized history, because that would restore private ancestry.

## Complete 38-commit map

| Original unpublished commit | Sanitized commit |
| --- | --- |
| `fa97d11ab24dc91a7bc9d7883a026bd55fdd8cb5` | `444dd06073e1899e21579e333a85510f922d60e1` |
| `db25ab004d408a507b9aac73d026fcade090cb93` | `e5feb5909fe09d9c83b226e6bd5d20c849cd52ce` |
| `7eabfdb70b3cf27784e4b37ce364298ec017ed93` | `6ab42fbe411964016faae118c920de449eac47bc` |
| `1edc89efbf26b63501b81985d31aede82d793325` | `de0d5904e7899b7e9bee56fe4d69cc67a40342d0` |
| `38a9e995003ee38710c603ffc78449eaa8e86095` | `abdd899cffa0a22ff74ae66dc77f6ca0963c7976` |
| `3f0e71ab32f589d2edb7a48c7cd80870dceea6d2` | `ee68a2ee9de865e19e1015b4ac7af6a9f87ef24a` |
| `951df4f04055761f5886b398c4435dfed2ff294d` | `350798ecff7e06d8837743f455857542a91d0ff2` |
| `06e998be1ede9ee16207aa6c59c348342f5cf513` | `3dc3dca0524776f9374a97da78f44d6379688a5e` |
| `a7509155e6c68d5a7e372506536a4dc2888858df` | `1612f9f64b0bf6cc1e51d8775121efd8b055055a` |
| `16e6a38892ae9d0a41eb5cb157d563ccadd3f9ab` | `c97a8d5e9dc1c72bdcc756a647abad3360d612f2` |
| `82092c100977cf6e15d1c268010e2bdd6509a39e` | `b82ce2137aa11f76abab953cc40a2a47b244b9eb` |
| `1d1b39e7cb7a88c777bbf006d0664832db768d4e` | `575066a56d19f5141a55b0d2106c016df69a157e` |
| `980448cfefcfb1920980a2fc0b30402b1912c8b8` | `eef68cf03f8ce57503e446c5ccf60343e4ea9d73` |
| `08a9a97d83fadac658f4b8e329d1df135697e645` | `f288498cbe61132a87b036db19c4552c55772568` |
| `c7ad17e3e8620dd7c4ac20f5b4775da44a8a1d5d` | `2370e1b7f1e7c0decaedb933b2631f197cd91881` |
| `a90162259bdb7175cf15469eeb5523f7ef64f9b3` | `2adf1084edf3764d50cff58dd1fadafd309f8f70` |
| `fce69a89070b6d08eb7f3135be7c884fc60a5c24` | `a76afb862f8df780ef92742af508605762e5d00c` |
| `9ff748ea25a47583bc289ff443203af3fb68dac5` | `3bb84bdb32ca4f6dcd426fc5fed9098484099304` |
| `640c8f18394a9f83d9f47675b1557a22793ce6e9` | `5d0c5d179ecda75e72180549ab362f116208e1cc` |
| `efe92fdf0c974cd33886e5c5384b34a30fcef3ad` | `5dbb3885f511af088feb959cd926f6edc5afe6c3` |
| `58198d86b9269c22aa21c523a2cc5b03a50ecae2` | `fb759258bbaedd4e8539a7fdf1d08a17f64c9ef1` |
| `ddb984c0e468ea0c503f67d9b6afeafd490c851d` | `f1b71d903837ea863629c26aedb9fc3d70db6cd5` |
| `45b347527cfdfa066e7bb9a12cae707ecc3b862c` | `740714bc0b621f44f83f4997031580eddcf5db2a` |
| `dd9cff8b23db1387c825f3233a0b3f9f3e60ef18` | `6b15b0eb8894bd0d9ab0c1ccab51454767ee3bd0` |
| `869bd0274abbea4149c271b777ff6280a0610410` | `fa22d844cf8c789ac3a3615dca5c6695d7c1e9a9` |
| `d49f48c981cc37cc5be99af642fd66ac55dd4fd5` | `49c752ee791f404f9823486697331a58cd136912` |
| `ade0488efd25dc9ed131208d66bd01574506b1ec` | `821f5c4cb42f8d0c77003bb4690c9ff7057c0da6` |
| `c0cd12687da5ba1e149408ad82a84c6c15031fb1` | `6bd28a0cb9fb3ed7954bbda4057fb58e0ca79835` |
| `e86b97565ab2f174bf59cc09477a3a5ebaa374cf` | `2503da8b07e4716397eb3be1bdf4c13895e81e77` |
| `74a0c7188aa3ce06b6975e653a860acf4327e199` | `a731f02dbe7533995407a2c264b7ec474ea2bc5f` |
| `a960504c43ad4de7bcdd98ef264ad925d0726821` | `2852e5297007078fcbf8aecd2c60551fbd7ae644` |
| `7d6b30d0fc73614c6c20cd6443a8d165f7840342` | `109362e00c8b28438b41cb47474d3cae474e4172` |
| `6193fa92fab6acebd6f02b7c0d67fe5db14db634` | `d4ca5f43645126288b8d4d111005a13a477f2626` |
| `f2215fbf98fc11c83b34819b3fa50b15bcbf8fdd` | `6d00249df230ce5c17518d343ec119e9147305e2` |
| `475295a6d0246e3f872a9e6706a515f221547e06` | `a3f34fc754b8deadf134cde9674f99b0f92a6588` |
| `4b776b3c3e50cd37d9cfcfddfb40bf8d14c9e2c0` | `f22399681b6e6bc2f7d3db837df1d84b37849925` |
| `e71d8d02217ac18cbf469512e6d1ceaab2c4bb15` | `a12eb117f1b3d59036fb18ce7f04cdabe71d3695` |
| `759ed709f7d927e484efd17c178b26f58b278b30` | `24928e9d0ba05b202956d5dc5c3fe0a73a81e357` |

## Remaining acceptance work

There is no remaining P3 isolated-history privacy blocker in the scanned scope. Coordinator integration, final whole-public-tree privacy review, immutable dependency/workflow integration, hosted tests, cloud packaging/signing assessment, publication gate and target parity remain separate acceptance work. Keep the target idle until its coordinator authorizes that phase. Do not infer any hosted or device result from this report.
