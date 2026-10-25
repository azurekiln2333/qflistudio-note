# Note actual-HAP runner: prelaunch source review

Result: **PASS for prelaunch readiness; no open blocking findings.** Reassessed after root's runner fixes (disposition at the end). Source-only review of `build/note-audit/run_actual_build_window.py` and `build/note-audit/test_actual_build_window.py`. No SDK/compiler/node/java/Hvigor/device execution, no source changes, no reimplementation of the prior controls or the 2 independent checks.

Actual HAP execution remains **UNRUN**; this review authorizes nothing by itself.

## Execution blockers — none found
- Every invoked CLI matches the callee's real signature: `build_note_audit.ps1` accepts all 11 passed flags including `-Architecture` (`ValidateSet('ohos-x64','ohos-arm64')`); `collect_note_device_audit.py` has `manifest`/`environment` with `--root`/`--flutter-sdk`/`--output`; `inspect_note_audit.py` has `--build-directory`/`--unsigned`/`--report`.
- Imported contract symbols exist: `BUILD_CONFIG_INPUTS` (line 31) and `concrete_identity` (line 54).
- `validate_inspection` fields are all emitted by the unsigned inspector: `status`, `identity`, `buildEnvironment`, `requestedArchitecture`, `artifact.sha256`, and all-false `signature`/`deviceExecuted`/`installationAccepted`.
- Host prerequisites resolve: `pwsh.exe` (PowerShell 7), `node.exe`, `trellis.cmd`, Python 3.13, `flutter.version.json`.
- `validate_args` runs before metadata reads and output creation, so a bad grant/budget writes nothing.

## Lifecycle 110s and cleanup — correct, reserve now enforced
- Budget split is as documented: work deadline `budget-14` (96s), cleanup deadline `budget-6` (104s).
- **F1 (was: residual risk) — RESOLVED.** Publication now drains to `started+budget-2` (108s), not `budget`. Both the publication work deadline (`min(budget-2, now+4)`) and its cleanup deadline use budget-2, so 2s remain for `quarantine_incomplete_records`, `release-message.md` and the final `save()`. The prior tail risk of a full-length channel send making `withinGrantedBudget` false no longer applies.
- `run_phase` always reaches `finally` for a launched or failed-suspended root, stops non-terminal jobs, and records `terminalConfirmed` from `job_terminal` (empty + terminal + zero active). Non-terminal cleanup errors set `cleanupError`/`closeError`, which force `FAIL_OR_INCOMPLETE`.

## Metadata recovery — correct
- `recover_public` refuses to run for a non-terminal job, so records owned by a live child are never mutated; status degrades to `HOLD/UNRELEASED`.
- Recovery matches original capture hash or a plan-listed temporary hash, restores bytes, then restores atime/mtime, then requires unchanged creation time/attributes. Unknown concurrent edits raise while other safe files still recover, and `recovered`/`issues` are preserved into the report.
- `metadataRestored` requires every `metadataRecovery` stage to succeed, including the final access-time restoration after the last hash reads. Profile access is hash/stat-only and never rewrites changed bytes.

## Source freeze — correct
- Pre-build: `prepare_identity` binds manifest `sourceFiles` to the parent's captured public bytes, requires `expectedCount == 244`, manifest/environment/SDK equality, both config-input hashes, and well-formed Note/core HEADs.
- Post-build: `environment-final`/`manifest-final`/`note-head-final` are compared to the frozen objects, and `sourceDrift` is true on any difference; tool hashes are compared before/after.

## Publication — correct, both paths pinned
- Notice is written as `PUBLISHING/UNRELEASED` with an explicit "does not release or transfer" clause, `requiresFinalMainRelay: true`, and no successor publisher is launched.
- **F2 (was: must fix before relaunch) — RESOLVED.** `publication` now carries `launchAttempted: false` and `run_phase` is only reached after `channel_command` succeeds. When command construction throws, no `job_factory` call and no publisher process occur: status stays `UNRUN`, no `root` record is attached, `launchAttempted` stays false, result is `FAIL_OR_INCOMPLETE`, quarantine runs, and main relay remains required. `terminalConfirmed: true` in that case means "no live owned child", which is why quarantining the outputs is safe; `launchAttempted`/`UNRUN` now distinguish a never-launched publisher from a live uncertain Job, and the test asserts result is never success.

## Stale success — correct
- Unique per-run output directory, report written with `accepted:false`/`result:FAIL_OR_INCOMPLETE` before any fallible read.
- `quarantine_incomplete_records` moves `build.json` and `unsigned-inspection.json` only after `terminalConfirmed`, keeps diagnostic copies under `incomplete-records/`, continues past a single move failure, and returns `DEFERRED_UNCONFIRMED_JOB` (HOLD) when a job stays uncertain.
- Source drift, tool drift, and every non-PASS result trigger quarantine; `test_added_native_source_invalidates_entire_frozen_manifest` and `test_tool_drift_also_quarantines_active_success` cover both.

## Control coverage (count corrected)
The original reviewed revision had **13 test methods**; it now has **15** after root's 2 additions. One original method (`test_child_writes_records_then_stalls_records_are_quarantined_after_terminal`) runs two stall subtests, so method count and logical scenarios differ. Covered: full flow, failed build with skipped inspection, unknown-edit preservation with HOLD, profile drift, source drift, both stall-and-quarantine paths, tool drift, unconfirmed publisher, non-terminal recovery guard, missing grant/successor, over-budget rejection before output, suspended-start exception, and active-child timeout. Added by root: `test_publisher_drain_leaves_the_planned_report_reserve` (asserts publisher cleanup deadline == budget-2) and `test_missing_channel_command_is_explicitly_unlaunched_and_not_success`.

## Disposition
F1 and F2 are both closed by source; neither remains a blocker for the actual HAP run. Actual HAP execution is still **UNRUN**, and no host or synthetic control authorizes device acceptance.
