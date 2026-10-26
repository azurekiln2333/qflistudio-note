# Signing retry failure handling checkpoint

The signer previously validated a new UDID before revoking an older signing
success. An early retry failure could leave signed build metadata and a signed
inspection PASS active. This batch repairs that failure path in the actual
PowerShell signer.

After acquiring the existing output lock, the signer independently invalidates
the signed inspection and signing fields in the build record. It preserves
unsigned build identity and artifact provenance. It aggregates metadata errors
and stops before new attempt inputs, the inspector or SDK work if either record
cannot be invalidated. A read-only record can remain unchanged, and the attempt
reports that error. Lock contention preserves the current owner's records.

Build JSON must have the exact `System.Management.Automation.PSCustomObject`
root type. `ConvertFrom-Json -NoEnumerate` preserves arrays. The explicit type
guard also rejects wrapped booleans, numbers, strings and null before mutation.
PowerShell's `-is [PSCustomObject]` alone does not establish an object root.

## Verification

The implementer ran 13 test methods with 16 actual production-script invocations
in 7.483 seconds. The existing caller-workspace Pi5 independently reran the same
frozen files. All 13 methods passed in 6.906 seconds, with exit code 0 and a
7.035-second recorded wall interval. Source hashes remained unchanged.

The fixtures supply absent SDK/JDK paths and a rejecting inspector trap. They
cover missing or invalid UDID, wrong bundle/entrypoint, unrestored metadata,
changed unsigned bytes, singleton-array and scalar/null JSON roots, each or both
read-only records, and lock contention. They assert independent invalidation,
preserved unsigned provenance or original malformed bytes, no inspector call
and lock release in the same live PowerShell caller. Pi5 observed the lock free
after the suite. PowerShell parsing, Python AST and scoped diff checks passed.

Exact source and log hashes are in `note-signing-retry-evidence-20261026.json`.
The final independent report is `note-signing-retry-final-review-20261026.md`.
The earlier review remains a historical record of the defects found before the
repairs. Its open findings are superseded by the final review.

## Limits

These checks establish failure-preflight behavior only. Real SDK signing,
cryptographic verification, successful signing, device trust, installation and
target execution remain unverified. A fresh independent signed inspection is
still required after any successful signing attempt. No production signing
profile, shared core, device or consumed host grant was used by this batch.

The unified task stays in progress. The separate current Dart document,
diagnostic, highlighting and cheat-sheet repairs have not passed a new Flutter
gate. Historical host or unsigned-package results do not verify those changes.
