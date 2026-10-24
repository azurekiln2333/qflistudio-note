# Note audit continuation — 2026-10-23

The original all-product objective remains active. This report records Note-only
progress; host tests, signatures, packages and actual OHOS execution are separate.
Nothing here closes the baseline-first target requirement, normal native IO or
the shared/all-product acceptance gates.

## Committed native closure

`82092c1 fix(note): refuse online OHOS platform actions` rejects `openAgreement`,
`openUrl` and Huawei `login` with `OFFLINE_ONLY` before argument processing or
online effects. INTERNET was removed; persistent document/paste permissions and
share/picker/URI/lifecycle handling remain. Both current worktree and the exact
staged EntryAbility passed all three SDK-transpiled native harness groups.

The commit deliberately excludes the pre-existing router/AgreementReader WIP.
Staged source was constructed from HEAD plus owned hunks and exercised through
the same actual-source harness using an ignored temporary input. No Git remote
exists, so no push was possible. New ArkTS PackageHap/device proof is pending.

Android's equivalent actual `openUrl` system-browser path was found and patched
to refuse URL/agreement calls before parsing. `tool/verify_android_offline_bridge.ps1`
and `tool/native/AndroidOfflineBridgeCheck.java` compile the actual production
Kotlin against installed API36/Flutter embedding, then execute its private
handler with a runtime-only FlutterActivity base shim. The shim only avoids
Android View static initialization; it does not replace the production handler.
Compilation/execution of the current Kotlin is still pending the serial slot.
The Java checker itself compiled, and the earlier real compiled Android source
was rejected at the intended assertion (`INVALID_URL` versus `OFFLINE_ONLY`).
This is a meaningful old-code negative control, not a current-source pass.

## Complete renderer audit

New audit-only files are `lib/audit/note_device_audit{,_app}.dart`,
`tool/note_device_audit_main.dart` and `test/note_device_audit_test.dart`.
The real runner keeps 244 expected cases: the two pre-existing built-ins first,
then all 220 examples and 22 lesson bodies loaded from packaged rootBundle.

The driver uses the actual production MarkdownPreview/parser/exporter. It checks
authored HTML/text/style expectations, 29 syntax languages, complete code glyphs
reaching the viewport over real scroll frames, clipping/opacity, task/table
structure, real PNG codec frames and decoded RawImage population. Missing input,
exceptions and timeouts remain in the denominator. Runtime records exact source,
identity, check details, metrics, failures and partial/final reports privately.

Worker evidence: the earlier 15-test focused suite passed (latest count check in
14+1 split runs after external memory pressure), plus the subsequent five-field
identity regression and scoped analysis passed. The current file has 16 tests.
Its full-inventory test was then changed to run the real complete runner and
optionally export assembled host evidence with `NOTE_AUDIT_HOST_REPORT` beneath
`build/`. That final integration/export path has only been formatted and
statically reviewed; rerun it before claiming the current full suite passes.

Four real Note consumer widget tests passed: full asset/filter/badge/detail
integration; unsaved source diagnostics/waves/Problems selection and clearing;
multi-root tab/cursor ownership and independent tree expansion reconstruction.
See `note-core-consumer.md`. These bind the then-current shared working tree;
the final composed shared core still requires revalidation.

## Independent collection and packaging

`tool/ohos/collect_note_device_audit.py` freezes the independently pinned IDs,
exact sources/origins, authored oracles, fence payloads, all product inputs and
dirty shared-core/editor/assets. It rejects partial/conflicting/foreign logs,
omitted failures/assertions, wrong oracle details, zero/undersized painted code,
missing styles/tokens/PNG frames, malformed numeric metrics and non-OHOS results.
It also binds SDK inspection, signed HAP, five compile identities and independently
recorded device metadata/install hash/profile UDID hash. Fatal attempts overwrite
an older accepted result with accepted:false before any fallible input read.

Independent review found actual false-pass gaps in the initial collector. Those
were fixed with regressions, including stale accepted output, wrong oracle
details, missing image/code paint, missing language-resolution assertions and
substituted literal code payloads. The Python suite currently has 13 collector
and 7 package-corruption tests, all passed. Synthetic report fixtures explicitly
do not constitute device acceptance.

The separate bundle `com.azurekiln.qfli.note.audit` has build/sign/inspect tooling,
using the SDK public test identity without changing production signing or
copying private keys. The builder verifies exact source/dependency hashes before
and after; temporary public metadata is restored in finally under an actual OS
file lock. A real-metadata fake-Hvigor exit17 test passed exact byte, timestamp,
attribute, production-profile and lock restoration checks. It found/fixed the
LastAccess side effect of read-only hashing. See `note-audit-signing.md`.

No real audit HAP was built or signed yet. SDK verification is not device trust.
Production Note signing files are still missing. No device, daemon or emulator
was installed, launched, stopped, restarted or reconfigured by Note.

## Current coordination and next actions

Global channel `qfli-core-release-sync`: main explicitly released its serial host
window at sequences263/264. Queue is SQL224 -> Go236 -> Rust205 -> C211, then
the existing named ready owners; Note request247 remains later. SQL accepted at
273. Device SQL122 is a separate reservation; the exact earlier local target
was reported unavailable. Do not infer a handoff from elapsed time or zero
processes, and do not claim another discovered target.

When explicitly granted an adequate-memory host window:

1. Run the current 16 audit tests/host export and compare its per-case evidence
   with the independent manifest. A truthful host identity must remain rejected.
2. Run analysis, current full Note suite/concurrency1 and content verifier;
   compile/run the Android checker with its restored-online negative control.
3. Freeze a fresh manifest after shared-core/native changes settle; build x64
   audit HAP, inspect exact inputs/kernel/assets/ABI/restoration, obtain the actual
   target's UDID read-only, sign with the SDK public test profile and verify it.
4. Request/accept a separate explicit device window, then execute all244 cases
   and strict collection. Preserve every failure and rerun the complete set.
5. Verify normal Note open/save/permission persistence with legitimate production
   signing; record target/physical ARM64/shared/all-product gates separately.
6. Commit only reviewed owned paths; keep task in_progress and never archive or
   complete the original goal from host or package evidence.

## Verified continuation — 2026-10-24 local

The old Dart341 slot was already consumed by main. Note revalidated the live
channel, deferred the crossed Lua grant to C, then accepted JSON420's actual
terminal release at global424. One private-job bounded run completed in
10.781203s and automatically released to Web at425. Root80124 (creation FILETIME
134372708634887590) exited0 and its job had zero active processes; publication
root80608 also exited0/job0. There was no source drift or device/core write.

All **16 current audit tests passed**, including the actual complete runner and
optional host export. It executed both baselines first, all220 examples and
22 lessons, retained244 terminal checkpoints, and passed244/244 renderer cases.
The independent collector then checked every real source/kind/origin/ID,
checkpoint and oracle/paint/style/image observation: zero item evidence errors.
Truthful host acceptance was rejected for exactly seven expected global reasons
(host platform, accepted:false, five unspecified compile identities). No result
was relabeled as OHOS. Both process and fresh parity snapshots identify shared
core HEAD `43d145d1ae649cfa2c8db576cf7a42729cfdcde8` plus its dirty inputs.

Evidence directory: `build/note-audit/host-20261023T231423Z-afb72e6b/`:
`process-handle-report.json`, `stdout.log`, `stderr.log`, `host-report.json`,
`host-parity.json` and `host-parity-manifest.json`. Parity result SHA256:
`d4bd631b4d356790a69bccb1ab187d6a81a18aaa53ee9784524b3fc0356b00f8`.

Independent source review also fixed collector bool/int coercion, placeholder
identity, literal block denominator and SDK-inspected profile/device/ABI scope
binding. Current Python suite is24/24 (17 collector +7 package). Android checker
now freezes actual source/helper inputs, uses unique class directories, rejects
drift and requires the intended negative-control assertion. Its current compile
and execution still await a later named window.

`test/note_named_workspace_test.dart` is source-ready with actual offline
noteProfile Home save/reopen, two-root source/cursor/tree ownership and retained
dirty-buffer isolation. No product identity override or shared write is used.
It remains UNRUN; current full Note suite/analysis/content verifier, Android
compile, real HAP/signature/target execution and all-product gates remain open.
Named-workspace capability is coordinated C/JSON code, not a Note shared edit.

The subsequent C438 terminal/Java439 explicit defer authorized Note440's new
bounded final window. Offline resolution passed using the existing locked
path-provider interface2.1.2 as a declared test dependency; only lock/package
metadata changed. Six owned Dart files were formatted (only the new named test
changed). The full285-test inventory then ran: **284 passed, one failed** at the
new named-workspace fixture's toolbar click before the sidebar animation made
that IconButton hit-testable. Analysis, content CLI and Android compile were
explicitly UNRUN after this failure. Every owned phase/job terminated; no drift;
elapsed55.309737s; automatic RELEASE to Web at441.

Exact evidence is in `build/note-audit/final-20261023T233911Z-824d7ea1/`.
Source-only fixture repair starts the AnimatedAlign with a zero pump, advances
300ms, then awaits the real scoped IconButton before tapping. Named save/reopen,
actual profile, owner and reconstruction assertions remain. This fix is UNRUN;
the next bounded gate will execute it first before the full suite. Core36697b0
and later coordinated workspace changes also require fresh input fingerprints.

## Current full-suite gate — 2026-10-24 03:10 UTC

Note477 consumed Lua466 once and released at478 after13.94466s. The focused
test passed its initial sidebar interaction but failed comparing standalone
history bytes after app disposal. Investigation traced a real1500ms history
debounce that had not fired before the baseline snapshot; draining existing
writes alone did not flush that future timer. The repair advances1600ms,
drains writes and independently pins the standalone primary file/owner/cursor
before retaining the final byte-equality isolation assertion. No shared leak
was established and no shared source was edited.

Note499 then accepted the NEW Lua495 terminal release to request491. With
published shared core `2f9039a3ba95449679b17257b0313c1ee3644a2c`, actual focused
`noteProfile` named-workspace flow passed1/1 and the complete suite passed
**285/285**. Offline dependency resolution, owned formatting and full content
verification passed. Analysis retained four braces-only infos; Android failed
at compiler launch, before handler checks, because batch forwarding split its
classpath. These failures keep the overall result FAIL_OR_INCOMPLETE.

All seven phase Jobs and the publisher were terminal/empty, source drift was
zero, elapsed74.072916s. Automatic RELEASE501 went to ready Web489. Exact logs
and inputs: `build/note-audit/final-20261024T031025Z-5ac8ad2d/`. Lint braces and
direct installed Kotlin compiler invocation are repaired source-only, UNRUN.
Fresh Note request511 is for analysis/Android/build-failure injection after
current named peers; Note holds no idle reservation or device grant.

The environment-binding helper now requires actual product/core/vendor/Flutter
package roots and Hvigor SDK equality, hashes package_config/local.properties
and propagates `buildEnvironment` through build/inspection/collection. Root
independently reran33/33 Python regressions successfully. Independent review
also fixed stale PASS inspection output on interruption or malformed JSON;
the inspector writes a fresh FAIL before fallible input/SDK work. PowerShell build
pre/post binding, preflight LastAccess restoration and early stale-record
invalidation have source-ready failure injection (fake Hvigor, SDK mismatch,
manifest digest mismatch), still UNRUN. Actual audit HAP/signature/device and
production IO/physical ARM64/all-product acceptance remain open.

Reviewed real-profile consumer/named persistence tests and the existing locked
test dependency were committed as `1d1b39e test(note): cover real profile
workspace persistence`. The full285 PASS above covers those exact test bytes;
unrelated platform WIP and pending native/audit tooling remain unstaged.
Parent recovery now has6 isolated temporary-file controls PASS, including
best-effort second-file recovery after a concurrent edit/malformed plan and
hash/stat-only signing-profile access restoration. No production metadata or
SDK was touched by those controls. New metadata/Android runtime checks still
await the explicit Note511 host handoff; no idle reservation is claimed.

## Verified repair gate — 2026-10-24 06:27 UTC

Fresh Web549 was accepted once at Note550. Analysis now reports No issues
across lib/test/tool; dependency resolution, eight-owned-file formatting,
content verification and Python33/33 PASS. All three actual-public-metadata
failure injections PASS: fake Hvigor17, SDK preflight mismatch and manifest
digest mismatch. Every scenario verifies exact bytes/times/attributes,
unchanged production signing, lock release and stale-success invalidation.
No successful build record or device execution is asserted. Manifest inventory
is244, SHA256 d6188b7055d6ae0d7942fe7d7ab30a97c5aa66bbfdce31de7d487676453fd4c7.

All seven phase Jobs and publisher terminated with active count0; source
drift/errors0, elapsed19.566987s, automatic RELEASE551 to C546. Normal child
finally restored public metadata; parent fallback was empty and read-only
signing-profile access restoration succeeded. Exact evidence and artifact
hashes are in `note-repair-host-evidence-20261024.json` and ignored run
`build/note-audit/repair-20261024T062703Z-0c423bda/`.

Overall FAIL_OR_INCOMPLETE is retained. Android now passes the batch-launch
boundary but cannot compile FlutterActivity's LifecycleOwner supertype without
the genuine lifecycle-common dependency. Positive handler and restored-online
negative assertions did not run. Source-only repair derives lifecycle-common2.7.0
from the selected embedding POM, adds the actual cached JAR to all classpaths
and binds JAR/POM hashes. New Android-only request560 follows named peers;
old Web549 is consumed. No production handler failure or shared-core bug was
established. Actual audit HAP, SDK signature/inspection and all target/native IO
and all-product gates remain open.

Final source review additionally changed only the failure-injection test's
signing-profile capture to SHA256/stat, retaining exact byte buffers for the
public app/module. Four isolated production-loop fixture checks pass, along
with four PowerShell/five Python ASTs. Current actual metadata execution is
pending again for those revised test bytes; the earlier550 result remains
historical evidence. Request560 was explicitly refreshed at564/566 before any
acceptance to one native-repair gate: Android plus three metadata scenarios,
with no repetition of the clean Flutter/Python/content gates. Wrapper exact
two-phase routing is independently reviewed. Java563 explicitly deferred to
C because Java is paused; no Note onward grant is inferred.
