# Note actual-HAP runner: follow-up review of the publication-reserve and launchAttempted change (2026-10-26)

Scope: the two edits only. `build/note-audit/run_actual_build_window.py` lines 374, 384-390 (launchAttempted, publication deadline) and the two new tests in `build/note-audit/test_actual_build_window.py` (`test_publisher_drain_leaves_the_planned_report_reserve`, `test_missing_channel_command_is_explicitly_unlaunched_and_not_success`). No runtime, SDK, compiler, or device command ran. No source was edited. Reuses `note-actual-hap-runner-review-20261026.md`; its Finding 1 and Finding 2 are the baseline.

Actual HAP execution remains **UNRUN**.

## Verdict: PASS. Finding 2 resolved. Finding 1 mitigated, with residual.

## The empty-slot release is correct, verified independently

The claimed invariant holds by construction. `launchAttempted` is initialized `False` (line 374) and set `True` (line 385) only after `channel_command` returns (line 384). `channel_command` is the only statement between them that can raise before any job exists; `run_host_window.channel_command` raises `FileNotFoundError` when the Trellis shim or the node/CLI entry is missing (run_host_window.py 174-181). `notice.write_text` (line 378) and the preceding `save` create no process.

Therefore:
- `launchAttempted is False` implies the publisher branch was never entered, so `run_phase` never called `job_factory`, so no publisher process and no live handle exist. The retained `terminalConfirmed: True` (line 374) is then vacuous, not uncertain. Releasing the empty slot is truthful.
- In that path `status` still reads `RELEASE` (line 394), but the record carries `publication.status="UNRUN"`, `launchAttempted=False`, `delivered=False` (line 390 never runs), `result="FAIL_OR_INCOMPLETE"`, `requiresFinalMainRelay=True`, and no `publication["root"]` key. Quarantine (line 403) moves `build.json` and `unsigned-inspection.json`. No publisher success is invented.

## A real started unconfirmed publisher still HOLDS

`run_phase` computes `terminal` in `finally` from `job_terminal`, and `terminalConfirmed` becomes `False` while the job is not terminal/empty. Line 393 then ANDs it with payload terminality, so `status` falls to `HOLD/UNRELEASED`. `test_unconfirmed_publisher_prevents_release` exercises exactly this: its synthetic `stop()` deliberately refuses to clear `stuck` in `publisher-unconfirmed` mode, so the drain cannot reach terminal, and the test asserts `HOLD/UNRELEASED`, `publication.terminalConfirmed` false, and `DEFERRED_UNCONFIRMED_JOB` quarantine. The started-then-failed-suspended path also ends `terminalConfirmed=True` only after the root is confirmed stopped (covered by `test_suspended_start_exception_still_stops_exact_root`).

This verification of the real `OwnedJob` terminal semantics rests on the prior review's validated `job_terminal` definition plus the synthetic fakes, not on new execution.

## Publication reserve

`publication_deadline = started + budget - 2` (line 387), used for both the work cap and the cleanup drain (lines 388-389). The publisher may no longer drain to `started + budget`, so 2s is now actually reserved. `test_publisher_drain_leaves_the_planned_report_reserve` asserts `cleanup_deadline == 1108.0` for budget 110, which encodes the reserve.

**Residual (prior Finding 1, reduced):** post-publication work still has no hard deadline: `quarantine_incomplete_records`, `release-message.md`, and two `save` calls run after the drain. They now have at most 2s instead of 0s. Exceeding it still flips a successful run to `FAIL_OR_INCOMPLETE` via `withinGrantedBudget`. The reserve is a planning figure, not an enforced bound.

## Residual clarity risks (not correctness)

- R1: `final_message` (line 248) prints `publisher terminal/empty: True` for a never-launched publisher, because it reads only `terminalConfirmed`. The JSON is unambiguous, but the human relay line can read as if a publisher existed and was confirmed. Printing `launchAttempted` there would close this.
- R2: `launchAttempted` records branch entry, not process creation. If the budget is already exhausted, `run_phase` returns `UNRUN` with `launchAttempted=True` and no `root` key. Distinguishable downstream by the absent `root`, but the flag alone overstates.

## Test-strength notes

- T1: `assertLessEqual(work_deadline, 1108.0)` is trivially true because `min(publication_deadline, now+4)` cannot exceed `publication_deadline`. The meaningful assertion in that test is `cleanup_deadline == 1108.0`.
- T2: `test_missing_channel_command_...` deliberately leaves `report["status"]` unpinned. That matches the accepted semantics (empty-slot release may read `RELEASE`), but a future change that flips this case to `HOLD` would not be caught. It does pin `result=FAIL_OR_INCOMPLETE` and `delivered=False`, so an invented success would be caught.

## Not re-reviewed

The 13 prior controls and 2 independent checks beyond the two new tests; their coverage is unchanged.
