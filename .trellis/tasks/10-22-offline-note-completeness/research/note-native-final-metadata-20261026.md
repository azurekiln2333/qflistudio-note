# Note native-repair metadata stage review (C599)

Date: 2026-10-26. Read-only source and evidence review. No SDK, node, java, build, or test command was run. No metadata was modified.
Scope: `tool/ohos/test_build_note_audit.ps1` and `build/note-audit/native-repair-20261025T175905Z-342c19a7/` (metadata-checks results, build-failure-injection logs, process-handle-report.json, release-message.md). No signing field was read or disclosed.

## Verdict: PASS

All five claims have both source and evidence support.

## 1. actual3 scenarios: PASS
- `test_build_note_audit.ps1` defines three scenarios: `hvigor` (CompilerReached=true, expects `Audit PackageHap failed*`), `preflight` (false, expects `Flutter/engine identity differs*`), and `manifest-digest` (false, expects `Audit manifest digest differs*`).
- All three subdirectories exist in the evidence. Line 1 of `hvigor/build.log` is `FAKE_HVIGOR_REACHED`, so the compiler boundary was reached. `manifest-digest` holds only `previous-build.json`, so it failed before the environment gate. `preflight` holds `build-environment-before.json` with no `build.log`, so it failed after the environment gate and before the compiler.
- The script asserts the boundary through `CompilerReached`. A wrong boundary raises `Failure occurred at the wrong injection boundary`.

## 2. Exact restoration: PASS
- `hvigor/metadata-restore-plan.json` records original and temporary digests for `app.json5` and `module.json5`. Each pair differs, so the temporary content was written.
- Current digests equal the plan originals: `app.json5` = `a18aad4c…82c4` and `module.json5` = `4623058d…4eb7`. Restoration reached the pre-audit bytes.
- The script asserts equal bytes plus equal Creation, LastWrite, LastAccess and Attributes for all three metadata files (`foreach ($property in @('Creation','LastWrite','LastAccess','Attributes'))`).
- `build-profile.json5` is only compared with `Get-FileHash` before and after. In source, `$profilePath` is read and passed to `SetLastAccessTimeUtc` only, with no write path. The current digest `3074fa6c…0885` equals the pre-run value recorded in process-handle-report. The production signing profile is unchanged by structural proof and by hash proof.

## 3. No signing-field disclosure: PASS
- Across the whole metadata-checks tree, `signingConfig|certificate|keystore|password|storePassword|keyAlias|.p12|.cer` returns 0 matches, and no related filename exists.
- The restore plan holds paths and digests only. `build-environment-before.json` holds two input hashes, four package roots, and the Flutter SDK path only.

## 4. Stale-success invalidation: PASS
- Each scenario pre-seeds `build.json` = `{"staleSuccess":true}`. All three `previous-build.json` files contain `{"staleSuccess":true}`, and no `build.json` remains anywhere in the tree.
- This matches the source. `Move-Item … previous-build.json` is the first statement in the try block, before manifest digest validation. Earliest failures such as `manifest-digest` therefore still invalidate an older success.

## 5. Lock release: PASS
- After each scenario the test opens `build/.note-audit.lock` with `FileShare::None` and releases it. A still-held lock would raise IOException and fail the test.
- Independent check: this read-only review acquired the same lock with `FileShare::None` and released it, so no handle remains. The lock file is 0 bytes, its last write is 2026/10/23, and the run did not rewrite it.

## Independent corroboration and limits
- `process-handle-report.json`: phase `build-failure-injection`, pid 71124, `exitCode` 0, `terminalConfirmed` true, `jobActiveProcesses` 0, `sourceDrift` [], `parentMetadataRecovery` []. This matches the test's self-reported PASS, so the result is not self-attested only.
- Run preconditions held: `grant` = C599-Note110-20261026, `status` = RELEASE, `deviceExecuted` false.
- The evidence came from a byte-identical copy of the current script. The digest of `test_build_note_audit.ps1` is `8d68288f…4e08`, equal to the value recorded in process-handle-report.
- Limit 1: write plus restore was exercised only in the `hvigor` scenario. `preflight` and `manifest-digest` prove "no write", which is not restoration evidence.
- Limit 2: the test temporarily rewrites the real `app.json5` and `module.json5`. The script header requires the coordinator to grant exclusive ownership. This PASS holds only under serialized exclusive access and must not run concurrently with other work.
- Limit 3: `result.json` is written by the test itself. Its trust rests on the process-handle-report and hash corroboration above. No independent third-party validator checked it.
- Not covered: signing and device execution after Hvigor. Both `signed` and `deviceExecuted` are false, and this stage does not address them.
