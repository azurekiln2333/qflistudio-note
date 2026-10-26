# Note device audit

## 1. Scope / Trigger

Applies to the separate OHOS content audit entrypoint and its evidence tools.
The normal Note application, real picker persistence and physical ARM64 still
need their own acceptance. This audit cannot close the all-product objective.

## 2. Signatures

- Entrypoint: `tool/note_device_audit_main.dart`.
- Separate bundle: `com.azurekiln.qfli.note.audit`.
- Manifest: `python tool/ohos/collect_note_device_audit.py manifest --output <build/manifest.json>`.
- Environment: `collect_note_device_audit.py environment --root <repo> --flutter-sdk <sdk> --output <build/environment.json>`.
- Build/sign: `tool/ohos/build_note_audit.ps1`, `sign_note_audit.ps1`.
- SDK/static inspection: `python tool/ohos/inspect_note_audit.py --build-directory <build/dir>`.
- Collection: `collect_note_device_audit.py collect --log <raw> --run-id <id> --manifest <frozen> --build-record <build.json> --hap <signed> --inspection <inspection.json> --device-record <device.json> --output <build/evidence>`.

## 3. Contracts

Runtime executes both pre-existing baselines first, then all 220 examples and
22 lesson bodies from `NoteContentRepository(rootBundle)`. The full denominator
is 244 even after load failures, exceptions or timeouts. Save exact sources and
terminal item records, inventory/journal failures and the final report.

Five non-placeholder compile defines are required: `NOTE_AUDIT_BUILD_REVISION`,
`NOTE_AUDIT_CORE_REVISION`, `NOTE_AUDIT_MANIFEST_SHA256`,
`NOTE_AUDIT_FLUTTER_VERSION`, `NOTE_AUDIT_ENGINE_REVISION`. Actual platform must
be OHOS. Code language fences are display specimens, not executable runtimes.

Log prefix is `QFLI_NOTE_AUDIT `. Chunk events contain `runId`, `record`
(`item:<id>` or `report`), zero-based `index`, `total`, `encoding=base64-utf8`
and at most 1536 ASCII data characters. Reassemble before UTF-8 decoding and
validate the complete captured log, including conflicting later chunks.

The independent manifest pins authored IDs, source/kind/origin, HTML/text/style/
token expectations and literal fence payloads. It hashes product source/native
metadata/assets and current shared-core plus vendored-editor source/assets;
a Git HEAD alone does not bind dirty shared-core code. Build scripts verify
these hashes before/after compilation, restore exact temporary metadata in
`finally`, leave production signing untouched and hold an OS file lock.

`buildEnvironment` is required in the manifest, build record and SDK inspection.
It contains `schemaVersion:1`, `inputHashes` for
`.dart_tool/package_config.json` and `ohos/local.properties`, canonical absolute
`packageRoots` for `qfli_note`, `qfli_studio_core`, `re_editor` and `flutter`, and
`flutterSdk`. Resolve package `rootUri` against the config file URI, retain
`packageUri:lib/`, and require the exact audited product/core/vendor roots.
Hvigor's escaped `flutter.sdk` must equal the requested SDK and Flutter package
root; also bind `flutterRoot` when supplied. Both config hashes belong to
`sourceFiles`. The builder compares the helper's direct environment object
before and after compilation; inspector/collector recompute actual inputs.
Do not commit local generated configuration paths as portable source.

Invalidate an active older `build.json` under the output lock before fallible
preflight reads. Inspector likewise writes `status:FAIL`, `deviceExecuted:false`
and `installationAccepted:false` before fallible input/SDK work, so interruption
or malformed nested JSON cannot leave a previous active PASS. On failure before
temporary metadata is written, restore
read-induced LastAccess only when bytes still match the original capture.
Restore temporary metadata exactly when its current bytes match either known
original or temporary bytes; preserve concurrent edits and report failure.
Before the first temporary write, emit `metadata-restore-plan.json` under the
ignored build output with exact public paths and original/temporary SHA256s.
A bounded parent must capture the two original public files before launch and
recover them only after the child Job is terminal/empty. Match both original
capture hash and known temporary hash; preserve unknown content. Recover each
safe file even when another file/plan fails, then report all cleanup failures.
PowerShell `finally` alone cannot recover files after forced process termination.
Keep signing-profile handling hash/stat-only: restore read-induced LastAccess
after the final hash read only if bytes still match, preserve current LastWrite,
and never write or export signing-profile contents. Failure-injection fixtures
also retain only signing-profile SHA256/stat; exact-byte buffers are reserved
for the public app/module files. Reject changed content before restoring
read-induced access metadata.

An outer bounded coordinator can fail after a child has already published a
build/inspection success. After every payload Job is confirmed terminal/empty,
quarantine active `build.json` and `unsigned-inspection.json` on any incomplete
outer gate, including timeout and late source/tool drift. Retain diagnostic
copies, continue processing the other record after one quarantine failure,
and report failure. If a Job remains uncertain, preserve records and HOLD;
never mutate outputs still owned by a live child. A unique output directory
alone does not prevent same-attempt stale success.

The publisher's in-flight notice is UNRELEASED and grants no successor slot.
After the runner and publisher are both terminal/empty, main relays the final
exact RELEASE/HOLD checkpoint. A source-ready coordinator or unsigned static
inspection does not authorize a target action.

Measure a granted total window from ACK through actual outer termination and
final publication. A fast runner does not establish this deadline. Record a
late terminal RELEASE separately from `FAILED_BUDGET`. Keep the original
failed relay and its timing. Do not replay the consumed grant. After terminal
proof, quarantine active build/inspection success records for a failed outer
gate even when the unsigned payload itself passed.

A final publisher rejected before launch must explicitly report
`launchAttempted:false`, `terminal:true`, and `delivered:false`. This permits
safe output quarantine without inventing a live publisher. Set the attempt
flag before starting a process. A started or uncertain publisher still needs
positive terminal/active0 proof. Test both branches with synthetic controls.

The SDK public test identity is limited to the distinct audit bundle and one
device. Record only the hashed UDID in durable results. SDK signature validation
does not prove device trust or execution. Collection requires the exact signed
HAP hash, successful SDK inspection, matching five-field identity and separately
captured target/UDID hash/OS/ABI/install record.

Before signing preflight reads the new UDID or unsigned artifact, acquire the
output lock and revoke both previous signing claims and signed inspection.
Preserve unsigned identity/provenance. Clear signed/verified/trust/execution/
acceptance flags and old signed-artifact/device-scope fields. Attempt the two
record invalidations independently. Aggregate metadata errors and stop before
any inspector or SDK work if either invalidation fails. A read-only record may
remain unchanged. Report that failure rather than claim complete revocation.
Always release the acquired lock. Lock contention must preserve the other
owner's records. Parse the build record with `ConvertFrom-Json -NoEnumerate`.
Reject null, arrays and any root whose actual type is not
`System.Management.Automation.PSCustomObject` before changing it. PowerShell's
`-is [PSCustomObject]` also accepts PSObject-wrapped arrays and scalars. That
predicate alone cannot establish an object root.
Successful signing still requires a fresh independent signed inspection.

Collector identity checks use the same trimmed placeholder rules as Dart.
Widget observations retain exact JSON types: heading levels and table dimensions
are integers, task states are booleans. Python's `True == 1` must never turn
malformed structure evidence into a pass. Literal source blocks independently
bound both the code-glyph and code-paragraph denominators.

Bind `inspection.signature.deviceUdidSha256` to both the signing build record
and device record; also check its audit bundle, one-device count, debug type and
normal APL. `inspection.requestedArchitecture` and `inspection.flutterEngineAbis` must
agree with the requested build/device architecture. SDK-observed scope cannot
be replaced by mutually consistent, edited build/device JSON.

## 4. Validation & Error Matrix

| Condition | Required outcome |
|---|---|
| Missing/duplicate item, wrong source, inventory shrink | Rejected; retain the complete expected inventory |
| Wrong HTML/text oracle detail or omitted style/token/fence assertion | Rejected even if status says passed |
| Integer task states, boolean heading levels or absent literal code blocks | Rejected despite Python equality or claimed paint completeness |
| Placeholder build identity or SDK-profile/device/ABI scope mismatch | Rejected independently of report acceptance flags |
| Full string retained behind clipping/opacity | Actual glyph paint coverage fails |
| PNG provider without codec/RawImage frame | Rejected |
| Conflicting chunk, missing chunk, foreign/stale run | Rejected; retain raw and partial reconstructed evidence |
| Fatal new CLI input with an older output directory | Write accepted:false before fallible reads; never retain an older pass |
| Temporary metadata changed by another writer | Refuse to overwrite it; preserve original public bytes in ignored output |
| Dirty shared core changes during build | Reject the artifact snapshot |
| Package root redirect, missing config hash, or actual Hvigor SDK mismatch | Reject before compilation; never infer resolution from sibling HEAD alone |
| Early manifest/SDK preflight failure | No active stale success; unchanged public metadata access times restored and lock released |

## 5. Good/Base/Bad Cases

Good: all 244 authored cases pass the actual target renderer, real code glyphs
reach the viewport, and collector validates the complete bound run. Base:
startup/load failure retains missing items and accepted:false. Bad: a host
renderer pass, a signed archive or a self-declared count becomes device proof.

## 6. Tests Required

Run focused Flutter audit/consumer tests, current full Note suite and analysis
under the coordinated serial host window. `NOTE_AUDIT_HOST_REPORT` optionally
exports the real full-inventory host report beneath `build/`; default writes
nothing. The collector must reject its truthful host identity.

Run `python -m unittest discover -s tool/ohos -p test_*.py` and the coordinated
`tool/ohos/test_build_note_audit.ps1` failure injection. Check deleted inventory,
wrong oracle details, zero paint, malformed metrics, conflicting chunks, stale
accepted output, wrong ABI/entrypoint/permission/assets and dirty dependencies.
Include redirected core/editor/Flutter roots, escaped/space-containing local
paths and configuration byte drift. Failure injection distinguishes actual
fake-Hvigor exit17, SDK preflight mismatch before metadata replacement and early
manifest-digest mismatch; assert exact bytes/times/attributes, signing-profile
preservation, no stale active build record and released OS lock in every case.
Never mutate device lifecycle without the explicit exclusive queue handoff.

Signing retry fixtures invoke the actual PowerShell script with absent SDK/JDK
paths and an inspector trap. Cover early input/scope/hash errors, singleton-array
and scalar build JSON, each read-only metadata record, both read-only records and lock
contention. Assert independent invalidation attempts, retained unsigned
provenance, no inspector call and lock release in the same live caller. These
fixtures establish failure handling only. They do not establish SDK signing.

## 7. Wrong vs Correct

Wrong: `accepted = report['accepted']`. Correct: independently verify exact
inventory/source/oracles, recorded check details, renderer evidence, build and
device bindings. Wrong: accept the first complete report and ignore later
conflicts. Correct: validate the whole immutable captured log.
