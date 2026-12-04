# Installed Note-UID native ownership slice

## Authorized boundary

The Android shell-UID backend corpus passed at PR head
`1d57267c304817c29a53174e800c975451d2219f`, run `47315715860`.
The next independent question is whether installed Note-UID execution supports
the native child-ownership mechanisms required by the reviewed transport design.
This slice measures those mechanisms before implementing that transport.

Use base main `7fe3c85198187256529eb4d8cf7d742175fc2b68`. Preserve the product
entry point, document bridge, preview, SDK defaults and release payloads. The
probe is a real NDK-built PIE packaged only in the debug instrumentation target.
It is not the renderer or an extension driver. No feature becomes available.

## Files and ownership

- `tool/ci/native/note_ownership_probe.c`: dedicated single-threaded executable
  with bounded real fork fixtures and machine-readable syscall observations.
- `android/app/src/androidTest/java/com/azurekiln/qfli/note/NativeOwnershipTest.java`:
  launch only the fixed installed native-library member through ProcessBuilder
  from target instrumentation, collect bounded output and assert target UID.
- `android/app/build.gradle.kts`: test runner and debug-only extraction/no-strip
  configuration needed by this probe. Preserve all existing product defaults.
- `.github/workflows/note-native-ownership.yml`: hosted source/payload identity,
  NDK build, debug/test APK build, installation and API29/actual16KiB execution.
- `tool/ci/check_note_native_ownership.py`: hosted-only instrumentation invocation
  and strict result/evidence check. Download no artifact to a local checkout.

## Shared component interface

The staged executable path is
`android/app/src/debug/jniLibs/x86_64/libqfli_note_ownership_probe.so`.
Its on-device path comes only from target ApplicationInfo.nativeLibraryDir.
It is built as an executable PIE with PT_INTERP, not renamed FFI/JNI code.
The source file is tracked; generated jniLibs bytes remain ignored.

The probe takes no caller command/path arguments. Its stdout is one UTF-8 JSON
object plus LF, with schema 1 and scope `note-uid-native-ownership`; stderr is
empty on success and exit status is zero. Required result fields are `uid`,
`pid`, `pageSize`, `subreaperVerified`, `childCensusVerified`, `wnowaitVerified`,
`termToKillVerified`, `escapedDescendantReaped`, `rootExitHeldWriterObserved`,
`nativeStdoutEof`, `nativeStderrEof`, `noChildren` and `success`. All boolean
fields must be true for success. Include raw child IDs and wait statuses in
`observations` for independent audit. Failure must exit nonzero and retain
bounded diagnostics; missing/partial proof never passes.

Native fixtures verify PR_SET_CHILD_SUBREAPER plus readback, direct-child census,
waitid WNOWAIT before final reap, actual TERM-to-KILL escalation, a root that
exits while a descendant retains output pipes, and a setsid escaped descendant.
Retain identities until final signals/reaps. Prove ECHILD plus real read EOF on
both native pipes. Signal only this dedicated probe's wait-owned children.
Use monotonic deadlines from process entry, bounded fixture count and bounded IO.
No Java synthetic EOF or root exit may substitute for native child/pipe evidence.

Instrumentation is `com.azurekiln.qfli.note.NativeOwnershipTest`, method
`testNativeOwnership`, runner `android.test.InstrumentationTestRunner`.
It runs in target package `com.azurekiln.qfli.note`. It accepts the instrumentation
argument `expected_probe_sha256`, compares installed bytes before launch, and
asserts native UID == target process UID, excluding UID 0 and 2000. Emit one
instrumentation status string named `qfliOwnershipProof` containing compact JSON
with the native result plus `targetPackage`, `targetUid`, `installedPath`,
`installedSha256`, `api`, and `abi`. The hosted checker must also require the
instrumentation test's actual success, not just a marker string.

### Exact proof interface

`qfliOwnershipProof` has exactly `schema` (integer 1), `scope` (the literal
`note-uid-native-ownership`), `native` (the complete native result object),
`targetPackage`, `targetUid`, `installedPath`, `installedSha256`, `api` and `abi`.
The package/path/hash/ABI fields are strings. Both UID and API are integers.
Hash the built PIE, its sole `lib/x86_64/libqfli_note_ownership_probe.so` member
in the target debug APK, and the installed target file; require all three hashes
equal. The test APK must have no probe member. Exclude the probe from the release
source sets. Bind the expected instrumentation argument to the built PIE hash.

The native `observations` object contains the following fixed nested objects.
PIDs, PGIDs, session IDs, wait codes, signal numbers, errno values, read counts
and elapsed milliseconds are JSON integers. Start ticks are positive decimal
strings. `termAcknowledged` and `pinnedAtGroupKill` are booleans.

- `probeStartTicks`, `elapsedMs`.
- `leader`: `pid`, `startTicks`, `pgid`, `sid`, `waitidCode`, `waitidStatus`,
  `waitStatus`, `pinnedAtGroupKill`. The group leader exits 23, with CLD_EXITED
  code 1, status 23 and raw wait status 5888. Its PGID equals its PID and its
  unreaped identity is still pinned at the group KILL.
- `groupChild`, `escapedChild`: each has `pid`, `startTicks`, `pgid`, `sid`,
  `adoptedBy`, `termAcknowledged`, `termSignal`, `killSignal`, `waitidCode`,
  `waitidStatus`, `waitStatus`. The former retains the leader's PGID/SID. The
  latter leads a separate session and group. Both report their actual probe
  parent PID, acknowledge TERM 15 and exit by KILL 9 (CLD_KILLED 2, status 9,
  raw wait status 9). All four process IDs are positive and distinct.
- `childCensus`: `afterRootExit` contains exactly the three fixture PIDs in any
  order, `afterCleanup` is empty.
- `heldPipes`: `stdoutRead`, `stdoutErrno`, `stderrRead`, `stderrErrno`,
  `stdoutBytes`, `stderrBytes`. Both reads return -1 with EAGAIN 11 after four
  bytes per stream while the escaped child still owns the writers.
- `finalPipes`: `stdoutRead` and `stderrRead` are both 0. `finalWait`: `return`
  is -1 and `errno` is ECHILD 10. The checker requires these observations plus
  the successful booleans and installed UID/hash bindings.

## Hosted acceptance

Pin official Flutter/Core inputs consistently with current main. Build with one
pinned NDK and 16KiB-compatible linker flags. Record exact source SHA, PR head
separately from synthetic checkout, run/attempt/job, APK hashes, executable hash,
ELF headers/interpreter/load alignment and final ZIP alignment. Install APKs
with adb only on hosted runners; launch the subject through instrumentation.
ADB shell/run-as launch of the subject is not this gate.

Run x86_64 API29 (4096-byte pages) and API35 google_apis_ps16k with actual
sysconf/getconf PAGE_SIZE 16384. Require original emulator action success and a
completed checker marker for each profile. Preserve diagnostics on failure.
Scope is installed Note-UID native mechanism feasibility only: no actual renderer,
Next UID, product/extension byte identity, public transport, HTTP, OHOS or release
acceptance. Arm64 execution is outside this first slice.
