# Note signing retry: final independent signer review (2026-10-26)

Reviewer owns only this report plus ignored `build/` output. No product, tool or spec file was
edited by this review. English is used; `scripts/ste-lint-zh.py` does not apply.

## 0. Verdict

**PASS for the failure-preflight scope.** The 13-method / 16-invocation suite ran green against
the frozen signer, and every reviewed contract clause holds. This is not signing, device or
host-ready acceptance (see §7).

## 1. Frozen inputs and before/after hashes

| File | Expected | Before run | After run | Match |
| --- | --- | --- | --- | --- |
| `tool/ohos/sign_note_audit.ps1` | `0e00fe84a5ea0f5cb89a10856b4f79635736b05213db9bea6a798f7c45ed5503` | same | same | yes |
| `tool/ohos/test_sign_note_audit.py` | `ccb52204ada16183692bc7a6919ab3eb976b239f8a3a9247d1cf55580ad44371` | same | same | yes |

Before and after are byte-identical, so the run caused no source drift and no concurrent edit
occurred.

## 2. Reviewed diff

Guard, `sign_note_audit.ps1:34-39`:

```powershell
$build = Get-Content -Raw -LiteralPath $recordPath | ConvertFrom-Json -NoEnumerate
# JSON scalars also satisfy -is [PSCustomObject]; require the exact object type.
if ($null -eq $build -or $build -is [Array] -or
    $build.GetType().FullName -ne 'System.Management.Automation.PSCustomObject') {
    throw 'Expected an audit build record object.'
}
```

- `$null -eq $build` is first, so `.GetType()` is never evaluated on `$null` (`-or` short-circuits).
- Scalars now fail the exact-type test; arrays fail the `-is [Array]` test; only a real JSON
  object root is admitted.
- The guard still precedes every `Add-Member` and every write, so a rejected root cannot mutate
  or destroy the record.

New regression, `test_sign_note_audit.py:194-205`, four subTests (`boolean`, `integer`, `string`,
`null`):

- asserts the exact aggregated message
  `Unable to revoke prior signing state: build.json: Expected an audit build record object.`
  via `assertEqual`, which also catches message drift;
- asserts `original == record_path.read_bytes()`, which is the assertion that fails the old
  source, where a boolean or numeric root was rewritten to `{"value": ...}`;
- asserts the inspection record was still revoked, proving per-record independence;
- uses `missing-udid.txt`, so if the guard failed to fire the signer would continue and report
  `does not exist` instead, which `assertEqual` would reject.

The 12 pre-existing fixture methods are unchanged in intent and all still pass.

## 3. Test run

Command (the only suite executed):

```
python -B -X utf8 -m unittest discover -s tool/ohos -p test_sign_note_audit.py -v
```

Result: `Ran 13 tests in 6.906s` / `OK` / `exit_code=0`, wall `elapsed_ms=7035`.
The implementer's independent run reported 7.483s; the difference is ordinary host variance.

All 13 methods passed, including `test_scalar_and_null_roots_are_rejected_before_attempt_inputs`
and `test_singleton_array_is_rejected_before_attempt_inputs`.

## 4. Invocation and assertion accounting

16 actual production-script invocations, matching the implementer's count:

| Path | Invocations |
| --- | --- |
| `assert_failed_attempt` (7 tests) | 7 |
| singleton array | 1 |
| scalar/null (4 subTests) | 4 |
| read-only inspection | 1 |
| read-only build | 1 |
| both read-only | 1 |
| busy output lock | 1 |
| **total** | **16** |

Every one of the 13 methods asserts `inspectorCalled == false`: 12 through
`assert_preflight_stopped`, and the busy-lock test directly. All 16 invocations therefore prove
no static inspector and no SDK launch.

The full unsigned-provenance assertion survives unchanged and is exercised by **8 methods**
(`assert_build_revoked` at `:161` inside the `assert_failed_attempt` helper, plus `:215` in
`test_readonly_inspection_still_revokes_writable_build`): the seven helper-based tests plus the
read-only-inspection test. It requires all six trust flags to be exactly `false`, all five
signing-scope fields to be absent, and `identity`, `unsignedSha256`, `artifact`, `bundleName`,
`target`, `metadataRestored`, `productionSigningProfileUnchanged` plus the unsigned HAP bytes to
be unchanged.

Five methods assert whole-file byte equality instead, which is stricter for their cases: the two
malformed-root methods (`test_singleton_array_is_rejected_before_attempt_inputs`,
`test_scalar_and_null_roots_are_rejected_before_attempt_inputs`) plus
`test_readonly_build_still_revokes_writable_inspection`,
`test_both_readonly_metadata_errors_are_retained` and
`test_busy_output_lock_preserves_other_owner_records`.

## 5. Requirement-by-requirement result

| Requirement | Result | Evidence |
| --- | --- | --- |
| Exact null + Array + `GetType().FullName` guard | pass | `:36-39`; scalars and null rejected in the run |
| Singleton array still strictly rejected | pass | array test green; record bytes preserved |
| Independent per-record invalidation | pass | `inspection.json` and `build.json` each in their own try/catch; read-only tests green |
| Aggregate errors, stop before attempt inputs | pass | aggregated throw precedes UDID read, unsigned-hash read and inspector |
| Unsigned provenance preserved | pass | 8 methods assert the seven fields and the unsigned bytes; 5 other methods assert whole-file byte equality |
| Contender lock leaves records unmutated | pass | busy-lock test green; owner records byte-identical |
| Lock always released | pass | `lockReleased` asserted true in 12 methods, false-by-owner in the busy case; lock observed FREE after the run |
| No SDK/JDK on tested branches | pass | absent-SDK/JDK paths supplied; no signing artefact appeared; all messages are preflight errors |
| No inspector invocation across all cases | pass | `inspectorCalled == false` in all 13 methods |
| Processes terminal | pass | no `unittest`/harness process after the run; no stray fixture directories |

## 6. D1 history (resolved)

The earlier revision of this report recorded **D1**: `-isnot [PSCustomObject]` is `True` for no
non-null object, so JSON scalars (`true`, `1`, `"text"`) were admitted as valid roots. Replaying
the old sequence showed a boolean or numeric root being destructively rewritten to
`{"value": ..., "signed": false, ...}` and a string root being rewritten to identical bytes
while the code treated revocation as successful.

That is now fixed by the exact-type guard above, and the new four-way table test fails the old
source on both the exact message and byte equality. D1 is closed; it is retained here only as
history.

## 7. Limits

- Failure-preflight acceptance only. No real SDK, crypto, signing, compiler, native build,
  Flutter, device, shared-core or full `tool/ohos` suite execution, and no
  `test_build_note_audit.ps1` injection. None of that is claimed.
- The fixtures deliberately supply absent SDK/JDK paths and a rejecting `python` trap, so the
  successful-signing path is still unexercised by this suite by design.
- The fixtures ran under PowerShell 7.6.3 only; no other PowerShell version was validated.
- Signed inspection remains a separate, explicit step after any real signing attempt.

## 8. Artefacts

| Artefact | Value |
| --- | --- |
| Run log | `build/reports/sign_note_audit_final_20261026.log` (gitignored, `.gitignore:36 **/build/`) |
| Log SHA256 | `ba2d022888534f023223be02cc7fee229f25b75374931b83116ffd081c216c72` |
| Result | 13 tests, `OK`, `exit_code=0`, `elapsed_ms=7035`, test time 6.906s |
| Earlier type probe | `build/reports/sign-root-type-probe-20261026.log` (D1 evidence, superseded) |