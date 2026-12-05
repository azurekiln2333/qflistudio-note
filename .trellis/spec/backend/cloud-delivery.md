# Cloud delivery contract

## 1. Scope and trigger

Apply this contract to GitHub Actions, packaging helpers, dependency checkout and
migration evidence. Root AGENTS.md cloud-only policy overrides historical local
validation examples. Edit source and inspect text/Git locally. Execute builds,
tests, lint, analysis and dependency/SDK installation only on GitHub-hosted runners.

## 2. Entry points

- `.github/workflows/cloud-validation.yml`: source validation and Flutter tests.
- `.github/workflows/native-artifacts.yml`: native and Flutter intermediate output.
- `.github/workflows/app-installers.yml`: six-platform candidate packaging.
- `.github/workflows/ohos-build.yml`: reusable and directly triggered hosted OHOS build.

All four workflows accept pull requests. Code and workflow changes require green
PR workflows before merge. Direct OHOS events use the event SHA and the same
immutable default core/Flutter/engine pins as the packaging caller. Reusable
calls preserve their explicit inputs. Never skip OHOS on PR events while reporting
the six-platform installer workflow as successful.

The central signer reads `.github/release-artifacts.json` schema 1 on main.
Both platforms identify `app-installers.yml`. Android selects
`qflistudio-note-android-candidate` and `*.apk`. OHOS selects
`qflistudio-note-ohos-candidate-ohos-arm64`, `*.hap` and `*.app`.
Both package identifiers are `com.azurekiln.qfli.note`. The manifest contains
metadata, never signing inputs. Keep OHOS signingConfigs empty and generate the
App Pack through the pinned Flutter/Hvigor assembleApp route.

Read workflow results with `gh run view <run-id> --repo azurekiln2333/qflistudio-note`.
Read artifact metadata through the Actions API. Do not download artifacts locally.

## 3. Contracts

Check out Note and core as siblings named `qflistudio-note` and `qflistudio-core`.
Use a full immutable core commit supplied by its coordinator. Keep Dart identifier
`qfli_studio_core` and both dependency paths rooted at `../qflistudio-core`.
Record Note SHA, core SHA, tool revisions and platform in artifact provenance.

The 2026-11-28 03:30 wave approves `CORE_REF`
`8e031313ffc8d531c5a6b4d131f721f35da04c86`. Source is the sole writer and gate
owner. Target only fast-forwards after a confirmed gate PASS. Preserve every
assertion. Final `done.json` requires passing CI at this published core SHA;
pending hosted acceptance does not invalidate a recorded migration checkpoint.

Every real Flutter job must invoke the sibling core's
`tool/ci/prepare_flutter_core.py` after SDK setup and before pub or compilation.
Require the immutable framework revision, SDK root and PATH executables to agree.
Official Flutter uses `--flavor official`; OHOS uses `--flavor ohos` with the
Flutter fork root, never the HarmonyOS CLT root. Keep the helper's stdout JSON
separate from stderr, retain its view hash and fail on nonzero exit. The OHOS
result must preserve the native view. Synthetic audit fixtures and package-only
jobs do not run this preparation.

The hosted command is `python <core>/tool/ci/prepare_flutter_core.py --flavor
<official|ohos> --sdk-root <flutter-root> --sdk-revision <40-char-framework-sha>`.
Its success JSON contains `flavor`, `sdk_revision`, `core_root`, `view`, `changed`,
`native_ohos_view_preserved` and `view_sha256`. The helper requires
`GITHUB_ACTIONS=true` and `RUNNER_ENVIRONMENT=github-hosted`. Errors use stderr
and exit 1; no report file or previous success may override that failure.

After pub, require package_config roots for Note, core, vendored re_editor,
vendored xterm and the selected Flutter SDK. Retain configuration and lock
hashes with the preparation report in the existing hosted diagnostics. Core's
direct vendor/xterm dependency propagates to Note; keep the existing re_editor
override and do not add a competing xterm override. Recheck roots if a later
build can resolve packages again. Generate lock data only on GitHub.

Diagnostics and native/Flutter intermediates have 3-day retention. Candidate
packages and required native transport payloads have 14-day retention. Do not
upload SDK caches, dependency caches, local signing profiles or secret values.

Candidate formats are Windows Inno Setup EXE, Linux AppImage, macOS DMG, iOS IPA,
Android APK/AAB, and OHOS HAP/App Pack. Record whether each candidate is unsigned,
debug signed, ad hoc signed or appropriately release signed. An unsigned Apple or
OHOS candidate does not establish device installability or production acceptance.
No production publication is implied by successful artifact upload.

For official Flutter `ae9b586f34a8443573f82ef57c3bf914a908cbf7`, keep Android's
wrapper/plugin tuple aligned with the pinned template: Gradle 9.5.0, AGP 9.3.1
and Kotlin 2.4.20. Keep Java and Kotlin targets at 17. Use typed
`kotlin.compilerOptions` and the documented legacy-KGP compatibility flags;
deprecated `kotlinOptions` is an error with these Kotlin versions. Update
`prepare_native.py` contract checks together with the Gradle source. Its guard
must reject mismatches before seed creation. Never bypass Flutter dependency
validation. The Linux runner must resolve libsecret-1 >= 0.18.4 through
`libsecret-1-dev` before native compilation.

Run Android build tools with Temurin runtime `21.0.13+9`, selected through
setup-java's exact catalog SemVer `21.0.13+9.0.LTS`. Build metadata must match
the action catalog. The shorter runtime display version does not match it.
Retain Java and Kotlin bytecode targets at 17. AGP 9.3.1's lint calls Java 21 APIs.
Select the same JDK through `flutter config --jdk-dir "$JAVA_HOME"` and retain
runtime/configuration evidence. Do not disable lint to hide runtime mismatch.
The independent Windows harness resolves an explicit `QFLI_KOTLINC` first,
otherwise the runner's `kotlinc.bat` on PATH. Fail with the missing input's name;
require actual compiler files and Gradle-resolved dependencies. Preserve every
harness assertion and negative control.

Keep the macOS Podfile and all Runner deployment configurations aligned with the
pinned Flutter template (12.0 for this framework revision). Preserve checked-in
Podfiles during hosted seed preparation. Missing iOS signing keys do not justify
inventing a team or hiding a no-codesign build failure. Capture verbose device
build diagnostics and categorical effective signing settings, then re-raise the
original build failure even if diagnostic capture fails. Cap the saved verbose
tail at 8 MiB, retain the truncation marker and upload it through the existing
three-day diagnostics path. Diagnose the actual Xcode failure before changing
signing settings.

Keep macOS Flutter xcconfigs connected through the pinned CocoaPods setup
contract's optional Pods-Runner debug/release imports. Retain the generated
Flutter include and custom AppInfo settings. Before emitting macOS transport,
verify effective Runner CocoaPods paths for Release and Profile and retain hashes
of their generated framework file lists in the existing diagnostics. Do not set
PODS_ROOT manually or bypass file-list checks.

Use UTF-8 when replaying Flutter logs through Python stdout/stderr on Windows.
Preserve the child log and nonzero exit. For iOS, query the effective Runner
Release/iphoneos settings with the build's same BUILD_DIR and unsigned options.
Verify the checkout, SDK, configuration and exact target object directory before
collecting bounded compiler/linker outputs. Do not guess a checkout-relative
Intermediates directory or scan all DerivedData. Require nonempty object evidence,
reject symlinks and retain safe archive paths plus checksums within the existing
2,000-file/128-MiB limit.

The pinned OHOS TypeScript Hvigor plugin consumes split runtime HARs from the
selected SDK's engine cache. Validate and hash those exact inputs in place; never
upload them or require a project-local runtime HAR that this route does not emit.
Require nonempty requested-ABI libflutter.so in the produced HAP, alongside the
existing libapp checksum, assets and module checks. Retain real project compiler
outputs separately and preserve verified-HAP staging when App Pack later fails.

Before HAP verification, write `hap-libapp-checksum.json` in hosted diagnostics.
Record the requested ABI and independent expected path, byte count and SHA-256.
Record the selected HAP path, byte count and SHA-256.
List matching `libapp.so` entries with their own names, sizes and hashes.
Require one nonempty canonical `libs/<ABI>/libapp.so` entry.
Reject duplicate entries and alternate requested-ABI libapp paths.
Use the same ZIP entry identity in diagnostics and verification.
Use checkout-relative file paths. Preserve this evidence when verification fails.
A mismatch remains fatal and must expose both digests before candidate staging.
Do not switch inputs or weaken equality without evidence of the actual build path.

If module and HAP member hashes differ, record independent AOT, module and
packaging-stage paths and hashes at the HAP process boundaries. Keep probes
bounded to declared paths and immediate build entries. Record selected tool and
plugin versions with source hashes. Missing probes remain missing evidence.
Enable verbose commands to expose the actual task order and native transform.
For the sole exact member, bounded raw headers and byte-difference offsets may
help distinguish transformations. They never define the expected checksum.
Do not infer stripping from equal sizes or from another toolchain version.
Diagnostic failures must not bypass the existing strict verifier or turn its
failure into success. Keep App Pack acceptance and production signing separate.

Run `46163220402` establishes the packaging-stage input for the pinned toolchain.
The independent file is
`ohos/entry/build/default/intermediates/stripped_native_libs/default/<ABI>/libapp.so`.
Use only that exact requested-ABI path after the fresh HAP build.
Require a nonempty file and reject symlinks in the file or its ancestors.
The existing hosted cleanup must remove the entry build tree before compilation.
Keep the pre-packaging module required and retain its separate hash/diff evidence.
Pass the independent packaging-stage file to `verify_hap` as `expected_native`.
Missing or empty stage input is fatal. No fallback or HAP-derived input is allowed.
Keep module provenance and retained module bytes distinct from expected-stage data.
Schema 3 diagnostics retain `regeneratedInput` for the pre-packaging module.
`packagingInput` records the independent expected stage path, size and hash.
The module/member `binaryDifference` remains observational.
HAP provenance keeps `flutterNativeLibrarySha256` as the module hash.
`flutterNativeLibraryPath` and `packagedNativeLibrary` identify both stages.
Equality remains a full SHA-256 comparison before any HAP candidate staging.
Observed task names and hashes do not identify an uncaptured strip executable.

For migration evidence record exact SHA/tree, remote fetch/push URLs, clean status,
branch disposition, run ID/job conclusions, artifact names/checksums/expiry,
signing limitations, cleanup holds and receiver acknowledgement. Keep secrets and
private originals in the external preservation location, outside every repository.

Privacy review must cover original signing values, full paths, filenames and
filename stems across all reachable revisions and current publication files.
Match private values in memory and report only paths, categories and counts.
Review public SDK fixtures separately. A full-path scan alone misses filenames
quoted without their directory in historical research.

The 2026-11-27 CI-decoupled decision separates repository migration from hosted
acceptance. After the gated push, finish target sync, branch disposition, cleanup
inventory and independent receiver ACK while CI runs. Record `migrated.json`
with the pushed SHA/tree, clean parity, ACK, cleanup path and known run IDs.
Pending CI is allowed in that file. `done.json` additionally requires passing
final-SHA CI after the final core wave. Repeat parity and ACK if SHA changes.

## 4. Validation and error matrix

| Condition | Required outcome |
| --- | --- |
| Build/test/package command fails | Failed job; retain available diagnostics |
| Expected installer missing or malformed | Packaging blocker, never a successful installer claim |
| Native build succeeds but compiler evidence is absent | Fail evidence collection; report build success separately from package acceptance |
| CocoaPods effective paths or required generated file lists differ | Fail before macOS transport; retain filtered settings without signing values |
| Signing credentials absent | Clearly labeled candidate where tooling permits; no production claim |
| Hosted OHOS runner lacks capacity | Failed attempt with disk telemetry and explicit capacity blocker |
| Core revision unavailable | Dependency blocker; never silently follow main |
| Flutter PATH/root/revision or prepared core contract differs | Fail before pub or compilation; retain diagnostics |
| Resolved core/vendor/Flutter root differs from the selected checkout | Fail before accepting compilation/package evidence |
| Approved old core fails compilation during the held wave | Notify core owner with file:line; preserve migrated checkpoint; defer done until final core CI passes |
| Source/remote/target SHA or tree differs | Parity incomplete; preserve all directories |
| Target acknowledgement missing | Handoff incomplete |
| Private content found | Preserve externally and redact before any publication |
| Verified HAP followed by App Pack or diagnostic failure | Preserve HAP/provenance upload eligibility; fail incomplete packaging |
| Independent packaging-stage libapp and HAP member hashes differ | Retain both digests and fail before candidate staging |
| Exact packaging-stage input is missing, empty or linked | Fail without fallback or candidate staging |
| HAP libapp entry is duplicate, empty or noncanonical | Fail before candidate staging |
| Infrastructure-only hosted failure | Rerun failed jobs once; fix workflow configuration if repeated |
| Release manifest artifact or identifier differs from actual output | Fix metadata or producer before central signing |
| Direct PR event lacks reusable workflow inputs | Resolve the event SHA and immutable defaults; run normal strict verification |
| Migration-caused hosted failure | Fix source, use the push gate, and refresh SHA/parity/ACK |
| Failure proven on pre-migration GitHub main | Record immutable baseline evidence and a follow-up; do not invent a baseline |

OHOS must record free space before and after scoped disposable-runner cleanup.
Attempt the approved standard runner. Do not purchase compute or alter account or
repository ownership. Do not mask required failures with `continue-on-error`.

## 5. Good, base and bad cases

Good: all requested hosted jobs pass, real candidate files are verified, metadata
records exact inputs and signing limits, and the target independently confirms
matching SHA/tree and clean status.

Base: unsigned candidates build successfully. Record signing and device-acceptance
limits separately from build success.

Bad: only a folder or renamed archive exists, a native dependency came from a local
binary, or a failed/missing platform is reported as completed six-platform delivery.

## 6. Required verification

On GitHub, validate source and platform packaging, assert required output files are
nonempty and structurally valid, and emit checksums and input provenance. Inspect
job conclusions and uploaded artifact metadata by API. Preserve original 19 specs,
all reviewed durable task/research progress, portable helper sources and intended
journal sessions. Review every newly included public file and reachable revision.

For the release manifest, compare Android/OHOS identifiers with native source,
artifact names with uploads and candidate formats with the hosted packaging run.
Review all PR workflow results before merge, then verify the latest main SHA.
Chinese README lint targets docs/README.zh-CN.md and docs/README.zh-TW.md.

For pull-request evidence, record the API head SHA and the actual checked-out
synthetic merge SHA separately. Manual main runs must identify the exact main
commit. Keep artifact archive digests distinct from individual package hashes;
the artifacts API does not enumerate files inside an archive. Use the successful
package verifier and its hosted log for HAP/App Pack names and file hashes.
Documentation-only closeout commits still require final-main workflow results.
Record their receipt externally to avoid an endless evidence-commit cycle.

For the core wave, inspect each real-SDK job's preparation and package-resolution
reports. Require exact flavor/framework/core identity, vendored re_editor/xterm
roots, and OHOS native-view preservation. A successful synthetic audit fixture
does not establish these real-SDK contracts.

For final parity compare source and target Git trees, tracked file contents, and
clean statuses against the exact GitHub main SHA. Normalize Git-declared text line
endings for Git content comparison and report raw-byte differences explicitly.
Never create build/test outputs in the target checkout.

On GitHub, verify that a failed App Pack or intermediate-copy operation cannot
clear the already staged verified HAP outputs. Candidate retention must not rely
on diagnostic collection succeeding. The job still reports failure when required
App Pack packaging or evidence is incomplete.

For a HAP checksum mismatch, inspect both file digests and every matching member.
Confirm that the pre-comparison JSON survives and no candidate is accepted.
On the next hosted run, require the exact packaging-stage digest to equal the
sole requested-ABI member. Keep module and stage evidence separately attributable.
Missing, empty, linked or unequal stage inputs must remain hard failures.

## 7. Wrong and correct

Wrong: run Flutter locally to validate a workflow or label an unsigned IPA as a
production installer.

Correct: dispatch the repository workflow on GitHub, read its logs/API results,
record the immutable run evidence, and label the IPA signing limitation explicitly.

## 8. Standalone Note runtime process evidence

### Scope and trigger

`note-runtime-probe.yml` builds the pinned Android Dart VM and renderer Kernel.
Its x86_64 row also runs `check_note_android_process.py` on two hosted emulators.
This gate measures execution as Android shell UID 2000. Arm64 remains build-only.
Keep product integration, installed APK execution, Next UID, same-ABI product and
extension identity, and release eligibility as separate acceptance gates.

### Command

From the Note checkout on a GitHub-hosted Linux runner:

```sh
python3 tool/ci/check_note_android_process.py \
  --evidence "$PWD/build/ci/runtime-probe/evidence" \
  --host-sdk "$FLUTTER_ROOT/bin/cache/dart-sdk" \
  --expected-api 35 --expected-page-size 16384 \
  --image-package 'system-images;android-35;google_apis_ps16k;x86_64'
```

The other reviewed profile uses API 29, page size 4096, and
`system-images;android-29;google_apis;x86_64`. Run each action with a distinct AVD
name and one folded YAML script command. The emulator action splits literal
multiline scripts into separate commands, so shell continuations cannot join them.

### Inputs and evidence

Bind the runtime, Kernel, ELF inspection, compiler inputs and source records to
the actual checkout, run ID, attempt, job and ABI. Keep the PR head distinct from
the synthetic checkout. Read only same-job staged subjects and verify their
individual sizes and SHA-256 values before and after execution. Artifact archive
digests do not replace these file hashes.

Require `GITHUB_ACTIONS=true`, `RUNNER_ENVIRONMENT=github-hosted`, and Linux before
creating output or starting processes. Validate the installed image's exact
`package.xml` identity and tags. The `google_apis_ps16k` directory is not a tag:
its metadata declares `page_size_16kb`. Also require live `getconf PAGE_SIZE`,
API, ABI, UID and boot identity; selecting an image name alone is insufficient.

Parse `adb -s <serial> features` as one feature per line. Its CLI output is not
the comma-separated transport representation. Require the exact `shell_v2`
feature, then calibrate raw binary/EOF behavior and a nonzero remote exit with
`adb -s <serial> shell -T -e none -n 'exit 37'`. Require exit 37 with empty
stdout/stderr; a successful zero-exit command cannot establish exit propagation.
Query the installed emulator with `-no-window -version` on headless runners.
Keep the bounded command output and exit status before rejecting version-query
failure, so the next investigation can distinguish launcher errors from missing
identity. Preserve the mandatory zero-exit version query and all device checks.

### Validation and errors

The two emulator actions may use `continue-on-error` only to collect both
profiles before a mandatory aggregate step. That step runs with `always()` and
must require each action's original `outcome == success` and its checker marker
to contain `0`. Do not use the adjusted action conclusion. Each wrapper writes
`started` before invoking the checker, then records its exit code. A missing or
incomplete marker, any nonzero exit, or a failed action after checker success
fails the job. Marker absence cannot distinguish an emulator startup failure
from shell parsing or marker IO failure. Preserve summary and diagnostics upload
under `always()` after aggregate failure.

The hosted x64 preflight must verify that `/dev/kvm` is a character device and
the runner has read and write access after the udev rule and `udevadm settle`.
Record existence, type and permissions so a missing device is distinct from an
access failure. Do not replace this prerequisite with `-no-accel`: emulator
37.3.10 rejected software CPU emulation in run `47272330024`, then the action
waited for a device that never booted.

| Condition | Result |
| --- | --- |
| Missing/inaccessible KVM, emulator startup failure or missing checker marker | Fail the job and retain diagnostics; no execution evidence |
| Wrong image, API, ABI, page size, UID or source identity | Fail before accepting execution evidence |
| Missing or unequal staged runtime/Kernel hash | Fail without substituting a host binary |
| Missing corpus case or differing framed response | Fail the execution gate |
| Output overflow, deadline, interrupted transport or unconfirmed cleanup | Fail and preserve bounded diagnostics |
| Shell execution succeeds | Record only the observed shell-UID execution scope |

### Good, base and bad cases

Good: both emulator profiles execute the same-job x86_64 subjects, all required
corpus responses match the host oracle, and cancellation confirms process and
pipe cleanup. Base: arm64 ELF and Kernel build evidence is available without an
arm64 execution claim. Bad: report shell execution as Next-UID or APK acceptance.

### Hosted assertions

Require both profiles' original action outcomes and completed checker markers.
Keep failed-start, started-without-exit, checker nonzero and post-checker action
failure as rejected gate cases. A successful workflow alone cannot retroactively
prove execution for older runs with suppressed startup failures.

Compare C01–C08 and BOM01 metadata and HTML bytes without normalization. Check
the literal corpus expectations as well as byte parity. Hold a complete request
open without EOF, then cancel and confirm the real child was waited/reaped and
the transport closed. Keep PID/start identity checks and bounded cleanup on
success, failure and cancellation. Do not erase device staging before owned
processes and pipes have been accounted for.

Record failed-case stdout/stderr size, hash and at most 4096 trailing bytes from
the closed fixed-corpus captures before raising the final gate error. Separate
failure-time ADB status/observed byte counts from cleanup-time wait and exit
records. A VM that exits before request transmission is a startup failure, even
when its supervisor supplies an identity-bound wait record; it is not observed
successful launch or fast corpus completion.

For Android mksh background launches, preserve the original input in the parent
with `exec 3<&0`, launch the child with `<&3 3<&- &`, save `$!`, then close the
parent's descriptor 3. `<&0 &` is insufficient: mksh redirects background stdin
to `/dev/null` before applying the child's explicit redirections. Preserve the
single supervised VM, binary stdout/stderr and existing wait/reap identity.

### Wrong and correct

Wrong: infer 16 KiB execution from ELF alignment or the SDK package directory.
Correct: retain ELF evidence separately and record the live 16384-byte page size
with successful process results on the selected emulator.

## 9. Installed Note-UID ownership probe

### Scope and trigger

`note-native-ownership.yml` measures a debug-only executable with three fixed
child fixtures under the installed Note application UID. It does not execute
the renderer or establish arbitrary-tree containment, Next UID, product and
extension parity, OHOS access, or release acceptance. Keep these claims false
in the aggregate evidence even when both emulator profiles pass.

### Command

On a GitHub-hosted runner, after building the target and instrumentation APKs:

```sh
python3 tool/ci/check_note_native_ownership.py \
  --probe "$PROBE_PATH" --target-apk "$TARGET_APK" --test-apk "$TEST_APK" \
  --expected-api 35 --expected-page-size 16384 --evidence "$EVIDENCE_ROOT/api35-16kb"
```

The other accepted tuple is API 29 with 4096-byte pages. The target is
`com.azurekiln.qfli.note`; instrumentation launches the subject as that target
UID. ADB installs and starts instrumentation, but shell or `run-as` execution
does not satisfy this gate. The probe exists only in the opted-in debug build.

### Inputs and evidence

Bind the source checkout, PR head, run, attempt and job to the built probe,
target APK, test APK and installed payload. Require exactly one unchanged
`lib/x86_64/libqfli_note_ownership_probe.so` in the target APK and none in the
test APK. Check executable PIE, interpreter, native alignment, both final APK
ZIP alignments, installed hash, target UID, live API, ABI and page size.

The native census reports `method=proc-numeric-pid-ppid`,
`claim=fixed-three-fixtures` and `universalCompleteness=false`. Its six stages
must contain, in order: no child, the leader, all three fixture PIDs, all three
fixture PIDs, all three fixture PIDs, and no child. Directory traversal must
complete, observe self and account for parsed and skipped entries. Missing
fixtures fail; known-PID lookups cannot fill in a missing census observation.

### Validation and error matrix

| Condition | Required result |
| --- | --- |
| Missing, duplicate, unexpected or incomplete fixture census | Fail the mechanism gate |
| Same UID without direct wait ownership | ECHILD negative control; no signal |
| Leader exits while descendants retain output writers | Observe EAGAIN; root exit is not native EOF |
| Ownership, start ticks, PGID or SID differs | Reject signaling or acceptance |
| TERM-resistant group or escaped fixture remains | Require actual KILL and identity-bound reap |
| Either native EOF or final ECHILD is absent | Fail cleanup evidence |
| Emulator action, checker marker or source identity differs | Fail aggregate workflow |

### Good, base and bad cases

Good: both installed-UID profiles prove the fixed fixtures, identity-bound
waits, escalation, native EOFs and final ECHILD. Base: one profile succeeds
while the other fails; retain that evidence and fail the aggregate. Bad: turn
these fixture observations into a general supervisor or real-renderer claim.

### Required hosted assertions

Run `test_note_native_ownership.py` on GitHub to reject incomplete fixture sets,
unaccounted scans, missing ECHILD controls, incorrect package/UID/hash bindings
and absent final EOFs. Both real emulator actions must independently succeed,
write exact `0\n` completion markers and bind their reports to the same built
APKs, checkout, run, attempt and job. Keep failure diagnostics available.

### Wrong and correct

Wrong: interpret `directoryReadComplete` as a universal census of every process
or use Java stream closure as native-pipe cleanup proof.
Correct: retain the fixed-three-fixture scope, actual native read/wait evidence
and separate requirements for the eventual product supervisor.
