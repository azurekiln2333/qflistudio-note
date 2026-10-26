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

## 8. Note host supervisor contracts (current source)

Source of record, git-ignored under `build/note-audit/current-host-20261026/`:

| File | SHA256 | Bytes |
|---|---|---|
| `run_note_host_observer.ps1` | `d19930c814e78581c899b2be8e3c38252bf885b081d5674ed9d4aadb88ebba8b` | 51225 |
| `run_note_host_window.ps1` | `a61d8945c64cae698415991b59616164d1d6eaa23153f11eeef55868e80978a4` | 80111 |
| `note_host_inputs.ps1` | `5995c4a470684e64d500eae128eaefcd347928b23563e05f7d113fd7ca7dc2b2` | 63135 |
| `prepare_note_host_source.ps1` | `39154bb82b87bf9b215c0e8387c44f14703e65095165f4ab410e4754bdfabaf4` | 14040 |

A **future** prepared manifest MUST pin these exact hashes. No prepared
manifest has been generated against them yet, so none of this is a completed
preparation. Any edit to any of these files invalidates the pin and requires a
fresh preparation and a fresh review.

The prepare binding lists ten helpers. Beyond the four above it covers
`note_job_bridge.py`, `note_owned_job.py`, `invoke_note_host_grant.ps1`,
`verify_note_host_terminal.py`, `observe_note_host_root.js` and
`publish_note_host_root.py` (`prepare:112-116`).

The external verifier (`5c8f4ba50ff89f7bff717c295e774d94fd4911fc456842291b5c2bb4f88573c6`,
59082 B) and the root JavaScript and publisher drafts are still SOURCE BLOCKED
after independent mutations. They are named in the binding, and that is not an
endorsement. Source contracts recorded here do not establish readiness. Full
controls and every SDK step remain UNRUN.

This section records source behaviour only. No control, SDK, device, Flutter or
build command has been launched against these bytes.

### 8.1 ACK-before-dispatch fixed QPC origin

The observer samples `Stopwatch.Frequency` and `GetTimestamp()` once, before the
ACK text is written or sent (`observer:263-271`). Window ticks are
`seconds * frequency`. Only millisecond reserves and caps are divided by 1000
(`observer:275-277`). `parentTotalDeadlineQpc` and `parentWorkDeadlineQpc` are
frozen there and published as `originPolicy =
conservative-origin-frozen-before-ack-dispatch` (`observer:279-291`).
An origin earlier than the published ACK is acceptable, because it can only
shrink an admitted window. No downstream deadline may be rebuilt from a
remaining duration.

### 8.2 Identical effective outer deadline, with cleanup reserve

One value is fixed before the child command is built, then used both in that
command and in the request as `ExplicitDeadlineQpc`, so the child and the
request share one identical bound (`observer:303-316`). The relative form is
`min(parentBound - reserve, phaseEntry + cap)`. Phase entry is the only
admissible origin, so elapsed setup is never re-granted.

Reserves are 24000 ms for `validation-outer`, 30000 ms for an `ack` phase and
11000 ms otherwise. `validation-outer` derives from `parentWorkDeadlineQpc`.
Every other phase derives from `parentTotalDeadlineQpc`.

Final admission is re-checked after all setup, immediately before
`Process.Start`: refuse when `admissionQpc` has reached the fixed bound minus
reserve or this request's deadline, and reject a deadline above the cap or above
the fixed bound (`observer:356-380`). Refusal is HOLD with no child started and
`launchAttempted` still false. The bridge repeats the same absolute check before
child creation, before suspended-child creation and around Job drain
(`bridge:126-141`), so hash, startup and file IO all consume the shared budget.
The QPC sample is taken after the final membership observation, so a late
terminal/active0 reading cannot become an in-budget pass (`bridge:161-168`).

### 8.3 Retained custodians until positive terminal and Job active0

`preservesCustodian` is true for exactly one role, `validation-outer`
(`bridge:80-83`). An expired deadline must never terminate that root, because
terminating it destroys evidence the inner Jobs still own (`bridge:18-22`,
`bridge:170-175`). Any other role may stop its exact private Job, then wait out
`cleanupMilliseconds`. No global or PID scan is permitted.

The observer promotes a bridge only when every condition holds: exit code 0,
`status == passed`, no errors, `cleanupVerified`, `handlesClosed`,
`descendantsTerminalAndEmpty`, not `timedOut`, root `terminal`, Job active
processes zero, created suspended and assigned before resume, non-empty
creation time, and image equal to the bound shell (`observer:401-419`).
A refused publisher reports `launchAttempted=false` and `terminal=true`, so it is
a closed branch that never invents a live child (`observer:399`).

### 8.4 Formatter refresh: exact six lib and seven test files

The owned set is exactly 13 files: six under `lib/` and seven under `test/`
(`prepare:126-143`). The runner rejects any other size
(`runner:1009`). Formatting those files is the only permitted mutation.

Refresh happens at most once. A second refresh is `FAIL_OR_INCONCLUSIVE`
(`runner:1032-1034`). `Get-FormatGraphRefreshProof` (`runner:457`) requires all
of the following:

- flat inventory changes confined to the 13 permitted keys, with no addition and
  no deletion.
- every permitted key is still present.
- the authorized package `qfli_note` is taken verbatim from the baseline, never
  prefix-matched and never trimmed.
- exactly four derived drift lines when an owned `lib/` file changed, and none
  when it did not (`runner:1042-1056`).
- unchanged config membership, `sourceFileCount`, `duplicateRoots` and
  `multiRootNames` in both graphs (`runner:512-548`).
- unchanged `boundScopes` for every package, including the authorized one
  (`runner:525-531`).
- `sourceBytes` change allowed only for package `product/qfli_note`.
- every bound scope of the authorized package covered by the flat proof, else
  refuse and disclose `uncoveredBoundScopes` (`runner:552-566`).

The comparator pins `unionCount`, `productCount`, `toolsCount` and
`sharedRootCount` for equality (`inputs:848-854`), and the binding pins 65
product and 103 tools packages (`inputs:705-706`, `inputs:666-667`).

On success the effective baseline becomes `prepared+owned-format-refresh` while
the prepared graph stays immutable evidence (`runner:1057-1078`). A test-only
format must leave the graph entirely still.

A package resolving outside the reviewed roots is tagged `scope = 'external'`
and raises an issue, so the graph is not ok (`inputs:641-649`). Such a root
cannot be introduced by a refresh.

### 8.5 Canonical root equality

`ConvertTo-NoteHostDirectoryIdentity` trims exactly one trailing separator when
the value is longer than its own path root (`inputs:434-442`). A drive root such
as `D:\` or `C:`, a bare `\`, and an extended-length root `\\?\D:\` are
returned unchanged and remain roots.

A UNC share root behaves differently and must not be described as preserved.
.NET `GetPathRoot` returns a UNC share root without a trailing separator, so
`\\server\share\` is longer than its root and is trimmed to `\\server\share`.
That matches `TrimEndingDirectorySeparator`, which trims it too. The two
spellings therefore normalize to one identical identity, and directory identity
is unaffected by which spelling a config happened to use (`inputs:425-433`).

Normalization touches the two comparison operands only. The stored graph
representation keeps whatever the resolver produced (`inputs:483-493`), and the
returned `roots` map keeps the resolved form. A trailing separator that
`Uri.LocalPath` adds for a relative `rootUri` such as `../` likewise no longer
rejects the same directory. Comparison stays exact. There is no prefix match and
no rewriting. Duplicate canonical roots are rejected rather than tolerated
(`inputs:638-641`).

### 8.6 Source-ready is not execution authority

A frozen source and a READY record authorize nothing. The observer refuses to
ACK when `sourceFrozen` is not true, when frozen input drift is non-zero, when
canonical roots changed, or when the channel confirmation fails
(`observer:130`, `observer:170-173`, `observer:192`).

Every persisted record carries `nextSdkGrantReady = false`, `accepted = false`,
`deviceExecuted = false`, `hostEvidenceOnly = true` and
`observerSelfTerminalClaimed = false`.

### 8.7 External tool terminal, then the final relay terminal decides the budget

The observer cannot attest its own termination. Every record states
`externalObserverTerminalRequired = true`, `externalObserverTerminalObserved =
false` and `finalPublicationAuthority = 'root-external-after-tool-exit'`
(`observer:231-232`, `observer:642`, `observer:663`).

The publisher runs inside a reserve derived from the frozen total bound minus
11000 ms and capped at 20000 ms (`observer:550-553`). Its text must carry
`PENDING-UNRELEASED` and must never match `OWNERSHIP\s+RELEASE`. Both are
enforced by throw before send (`observer:558-564`).

Publishing is not the deciding event. The whole coordination budget is decided
only after the actual final relay tool reaches its own terminal. A delivered
publication can precede that terminal by a wide margin, so the budget is
measured to the terminal observation and never to the delivery.

The recorded run shows the gap directly. `publicationDeliveredAt` was
`20:31:49.490`, `publisherTerminalObservedAt` was `20:34:02.375`, and the
recorded `ackToTerminalObservedSeconds` of `726.359372` derives from the later
value. A RELEASE can therefore be terminal and still be `FAILED_BUDGET`. The
final relay tool terminal closes the budget question, not the publication act.

### 8.8 Release separate from budget and from the product gate

`resourceRelease.released` is the conjunction of validation root terminal,
payload Jobs empty, publisher terminal and active processes zero
(`observer:586`). `validationResult` is recorded independently of release and of
budget (`observer:527`). A failed validation still permits ownership release,
because release concerns ownership rather than success (`observer:30-31`,
`observer:593`).

`coordinationBudgetPassed` and `nextSdkGrantReady` stay false in every persisted
record. `budgetVerdict` is carried but not decided (`observer:589-591`,
`observer:613-615`, `observer:635-637`). The runner reports
`coordinationBudgetVerdict = 'PROVISIONAL_EXTERNAL'` (`runner:363`,
`runner:1235`).

A terminal RELEASE is recorded separately from `FAILED_BUDGET`. The original
failed relay and its timing are kept, and a consumed grant is never replayed.

When payload Jobs are proven empty but the validation result is not PASS, the
active run record is quarantined under `incomplete-records/`. When payload Jobs
are unproven, records are preserved and the outcome is HOLD
(`observer:597-610`).

### 8.9 Ordinal deterministic digests

Four digest sites sort with `[Array]::Sort(..., [StringComparer]::Ordinal)`:
the per-package relative-set digest (`inputs:543`), the per-config graph
aggregate (`inputs:673`), the union key order (`inputs:770`), and the shared key
helper used on both sides of every comparison (`inputs:830`, `inputs:826`).

Ordinal is a correctness requirement, not a style choice. `Sort-Object
-CaseSensitive` uses the NLS comparer on Windows PowerShell 5.1 and ICU on
PowerShell 7. The same composed line set can therefore sort two ways on the same
machine, so one unchanged tree could yield two different digests and be reported
as drift. Ordinal removes that environment dependence.

The digested line set does not change. Only the comparer changes, so every
recorded digest stays comparable with digests produced by the same rule. Both
sides of a comparison must use the same comparer, and a mixed ordinal and
cultural sort on the two operands would break equality.

## 9. Host supervisor invalid cases and required assertions

| Condition | Required outcome |
|---|---|
| ACK dispatched before the QPC origin is frozen, or a deadline rebuilt from a remaining duration | Refuse to ACK. No child started. |
| Request deadline above the fixed parent bound minus reserve, or above the phase cap | Reject. HOLD before `Process.Start`. |
| Setup consumes the fixed bound before launch | HOLD. `launchAttempted` stays false. |
| Custodian `validation-outer` terminated on an expired deadline | Forbidden. Retain and report HOLD. |
| Bridge exits 0 with `timedOut`, errors, unclosed handles or a live Job | Not promoted. HOLD. |
| Second format refresh, or a change outside the 13 permitted keys | `FAIL_OR_INCONCLUSIVE`. |
| Owned format moves config membership, `sourceFileCount`, `boundScopes`, `duplicateRoots` or an out-of-scope `sourceBytes` | `FAIL_OR_INCONCLUSIVE`. Disclose `rejected`. |
| Authorized package binds a scope the flat proof does not cover | Refuse the refresh. Disclose `uncoveredBoundScopes`. |
| Roots differ only by a trailing separator | Accepted. Stored representations kept. |
| UNC share root written with a trailing separator | Trimmed for comparison only. Stored form kept. |
| Package resolves outside the reviewed roots | Rejected as `scope=external`. Graph not ok. |
| Publisher text claims `OWNERSHIP RELEASE` or omits `PENDING-UNRELEASED` | Throw before send. |
| Publisher refused before launch | `launchAttempted=false`, `terminal=true`, `delivered=false`. Quarantine permitted. |
| Payload Jobs empty but validation is not PASS | Quarantine the active run record. |
| Payload Jobs unproven | Preserve records. HOLD. |
| Coordination verdict inferred from the observer's own clock | Forbidden. The verdict stays external. |
| Budget verdict taken at publication delivery instead of the relay terminal | Forbidden. Measure to the terminal observation. |
| `FAILED_BUDGET` written as an ownership RELEASE, or the reverse | Forbidden. Keep both facts separate. |

Required assertions, all trap-based or in-memory. They must not launch a control,
SDK, device, Flutter or build command.

These source fixtures supplement genuine Windows control execution. They do not
replace it and they do not forbid it. Real Job, timeout, orphan and cleanup
controls still have to run once a separate grant authorises them, and passing
these fixtures is not evidence that those controls passed.

- `frozenClock.originPolicy` is exactly
  `conservative-origin-frozen-before-ack-dispatch`, and
  `parentTotalDeadlineQpc - qpcOrigin` equals `totalSeconds * qpcFrequency`.
- The deadline in the child command equals the request's `executionDeadlineQpc`.
- A failed final admission starts no child and leaves `admission.launchAttempted`
  false.
- A custodian timeout appends `retained without termination` and leaves the Job
  alive.
- Promotion fails when any single one of the nine conditions is falsified.
- A second format refresh fails and the prepared graph bytes are unchanged.
- The refresh proof rejects one injected change per protected field
  (`sourceFileCount`, `boundScopes`, `duplicateRoots`, membership, out-of-scope
  `sourceBytes`) while the four-line case passes.
- An added unbound scope makes `uncoveredBoundScopes` non-empty and refuses the
  refresh.
- A trailing-separator-only difference passes. Any other root difference fails.
- A UNC share root with and without its trailing separator yields one identical
  identity, while the stored representation of each stays unchanged.
- A drive root `D:\`, a drive root `C:` and a bare `\` are returned unchanged.
- `resourceRelease.released` is true on a failed validation with proven
  terminals, while `coordinationBudgetPassed` remains false.
- Quarantine moves the run record only when payload Jobs are empty.
