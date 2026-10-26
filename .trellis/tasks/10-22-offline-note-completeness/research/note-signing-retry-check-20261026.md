# Signing retry independent review

Date: 2026-10-26. Scope: `tool/ohos/sign_note_audit.ps1` and
`tool/ohos/test_sign_note_audit.py`. The reviewer owns only this report.
No product source was edited by this review.

## Findings (fixed)

None by the reviewer. The current repair moves ordinary stale signing-state
invalidation inside the exclusive OS lock and ahead of UDID/preflight reads.
Its eight existing fixtures pass, but two additional error paths remain below.

## Findings (not fixed)

1. **Inspection write failure retains complete stale success.** Making the
   fixture's old `inspection.json` read-only causes the initial `WriteAllText`
   to throw before `build.json` is invalidated. The actual signer returns an
   error and releases the lock, while `build.signed` remains true and
   `inspection.status` remains PASS. No inspector/SDK call occurs. Attempt both
   record invalidations independently, aggregate errors and stop before any
   new attempt-input or SDK work if invalidation cannot complete. Add a
   metadata-write failure regression.
2. **A one-element JSON array bypasses the new object-shape guard.** PowerShell
   pipeline enumeration unwraps `[record]` into a PSCustomObject before the
   `-isnot [PSCustomObject]` check. The actual signer rewrites this malformed
   root as an object, then fails at the fixture's missing UDID. Preserve the
   JSON root with `ConvertFrom-Json -NoEnumerate` and add an array regression.

Both concrete findings were sent to main. No code fix was made because the
reviewer's ownership excludes the implementation files.

## Verification

- `python -m unittest tool.ohos.test_sign_note_audit -v`: 8/8 PASS, exit 0.
  These tests invoke the actual production PowerShell signer. They do not
  reimplement its invalidation model. Seven failure cases cover missing,
  malformed and out-of-build UDID paths, wrong bundle/target, unrestored
  metadata and unsigned-hash mismatch. The eighth holds the actual OS lock
  and proves a rejected contender preserves the other owner's records.
- All seven preflight fixtures assert the six trust/acceptance flags are
  false, all five signed-artifact/signing-scope fields are absent, unsigned
  identity/provenance and bytes remain unchanged, signed inspection is FAIL,
  the fake inspector was never called and the lock is released before the
  PowerShell process exits.
- Two additional isolated fixtures reused the same actual-signer harness.
  They confirmed the two findings above. Both use synthetic build records,
  deliberately absent SDK/JDK paths and the rejecting Python-inspector
  callback. Both completed with `inspectorCalled:false` and released locks.
- The builder's current record nesting fits the existing depth-8 serialization
  contract: identity, artifact, environment and dependency/input lists. No
  additional depth truncation was found for the actual schema. Successful
  signing still leaves independent signed inspection invalid until a fresh
  explicit inspection. Old signed HAP bytes have no active signed reference
  after successful invalidation and may remain diagnostic output.
- Source inspection found no production signing-profile read/write in this
  change. Public SDK identity operations remain after preflight. This review
  did not execute them.
- PowerShell syntax is exercised by actual fixture invocation. Formal lint:
  UNRUN. Real SDK, crypto/signing, native build, compiler, Flutter, device,
  WSL, shared-core writes and old-grant replay: UNRUN.

Disposition: existing fixture suite PASS. Source gate requires the two concrete
error-path repairs before approval. No signing or device acceptance is claimed.
