# Android product transport — supervisor design proposal

Date: 2026-12-04. Status: implementation preparation, not implemented.
The ownership design passed independent review with the startup-deadline and
byte-conservation clarifications below. The first authorized implementation is
the installed Note-UID capability slice, before the complete transport. The
proposed QNP1 framing and product payload layout remain future design inputs;
this record changes no HTTP route or Next/Core wire contract.

## Scope and immutable source evidence

The proposed unit runs the fixed standalone Note backend under Note's Android
product UID. It leaves UI, export, capability flags and the renderer's existing
two-frame protocol unchanged. Missing Next-UID implementation pins do not block
this Note-owned design. No execution or package-identity result is claimed.

Source baseline for Note paths below:
`63820cb51d7ff50932484639b15e75f8f396f343`. Proposed paths/messages are explicitly
marked and have no implementation at that baseline.

| Source | Finding and reuse boundary |
| --- | --- |
| Note `android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt:46-74` | Channel registration and engine/activity teardown seams. Preserve document readiness/queue, picker behavior and offline refusal. |
| Note same file `:29,174-198` | One document-IO executor and `ByteArray` transfer. Do not put blocking process input, two drains and cancellation on that executor. |
| Note `lib/preview/note_backend_client.dart:9-29,63,90-115` | Synchronous run handle, latched cancel intent, separate result/confirmed cleanup and bounded binary frames. |
| Note `lib/preview/note_preview_coordinator.dart:240-299` | Unconfirmed cleanup retains ownership and blocks replacement. |
| Note `tool/renderer/src/backend_protocol.dart:62-66,172-176`; `bin/render_snapshot.dart:7-14` under `tool/renderer/` | Source frames require EOF; success writes two response frames, failure a fixed stderr diagnostic. |
| Core `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524`, `lib/services/process_supervisor.dart:36-40,332-392` | `_captureLinuxTree` requires `Platform.isLinux`. Android therefore takes root-only POSIX termination, not the Linux descendant-capture path. Registration/drain principles are reusable, not an Android tree guarantee. |
| Same Core SHA, `lib/services/process_identity_ffi.dart:12-18,58-64` | Both identity acquisition and binding load reject non-Linux platforms. The optional libc `pidfd_open`/`pidfd_send_signal` bindings are not an Android implementation. Changing only the platform predicate would not prove kernel, symbol or SELinux support. |
| Local Next snapshot `ce6de100593c33f48d326b0a9cb18a7cfcd25e4b`, `android/app/src/main/kotlin/com/azurekiln/qflistudio/MainActivity.kt:15-35,45-61,105-108` | Registers share/form-factor channels, not a process supervisor. The exact `android/` and `lib/` tree and source search contain no process/native supervisor implementation. This is a bounded local-snapshot finding, **not** a remote-current claim or a missing-delivery conclusion. |

These findings leave no verified drop-in Android supervisor in the inspected
inputs. An out-of-process native supervision boundary is the candidate below;
audited reusable code can implement it. The findings do not require a custom
implementation. Component selection, licensing, Android support and the private
framing below remain review gates, not adopted protocol amendments.

## ProcessBuilder API 29 limitations

Previously inspected AOSP reference: `android-10.0.0_r1` in platform/libcore.
These are source findings, not results from Note's installed product.

- [`Process.java:244-246`](https://android.googlesource.com/platform/libcore/+/android-10.0.0_r1/ojluni/src/main/java/java/lang/Process.java#244):
  `destroyForcibly()` delegates to `destroy()`; this reference's UNIXProcess has
  no overriding force method.
- [`UNIXProcess.java:221-234`](https://android.googlesource.com/platform/libcore/+/android-10.0.0_r1/ojluni/src/main/java/java/lang/UNIXProcess.java#221)
  signals the root and closes Java stdin/stdout/stderr. Its native
  [`UNIXProcess_md.c:988-992`](https://android.googlesource.com/platform/libcore/+/android-10.0.0_r1/ojluni/src/main/native/UNIXProcess_md.c#988)
  sends SIGTERM, not SIGKILL or a process-tree signal.
- [`UNIXProcess.java:177-191,273-303`](https://android.googlesource.com/platform/libcore/+/android-10.0.0_r1/ojluni/src/main/java/java/lang/UNIXProcess.java#273):
  root exit triggers available-byte draining and closure/replacement of output
  streams. `waitFor()` and Java reader completion alone do not prove descendant
  termination or genuine EOF from all inherited writers.

Do not use force-method names, local stream closure, a timeout or root exit as
cleanup proof. Do not merge stderr into framed stdout, use line/text codecs,
signal all same-UID processes or infer ownership from a process name.

## Proposed component and installed-path boundary

Suggested files, not existing implementations:

| Component | Proposed responsibility |
| --- | --- |
| `lib/preview/note_android_backend_transport.dart` | Implement the existing port, return its run handle before awaits, retain pending-spawn cancel intent, transmit bytes with bounded backpressure and complete result/cleanup independently. |
| `NoteBackendBridge.kt`, beside MainActivity | A separate Note-private channel registry; fixed run IDs, bounded byte chunks and native operation handles. No arbitrary executable/argv or UI dependency. |
| `NoteBackendProcess.kt`, same directory | Start/retain the supervisor through `ProcessBuilder`, continuously consume its framed output, serialize its framed input and retain ownership across channel detach. |
| An audited Android native supervisor executable | Own VM spawn, native pipes, descendants, signal escalation, waits and EOF evidence. Reuse or source implementation is subject to review. JNI is optional glue, not permission to fork the multithreaded Flutter/ART process. |
| Product payload/build wiring and instrumentation | Install actual executables and test the actual process owner under Note UID. No interface-only or fake-success completion. |

Resolve `N` once from this product's `ApplicationInfo.nativeLibraryDir`. A proposed
fixed layout is `N/libqfli_note_supervisor.so` and `N/libqfli_note_dartvm.so`, both
verified executable PIEs, plus `N/libqfli_note_backend.so` containing the original
linked JIT Kernel. The Kernel is **data of kind vm-kernel**, not an ELF or a JNI
library. These basenames/layout are proposals, not existing manifest members.
The supervisor resolves them internally; a channel caller supplies no path.

The first real-backend packaging gate must prove the pinned AGP/installer retain
and extract the Kernel member unchanged despite its packaging suffix. If that
layout is unsupported, stop and review the installed-data layout. Do not silently
copy code-bearing payloads into files/cache, rename another binary, load Kernel
as JNI, substitute Flutter `libapp.so`, or change SDK/application defaults.

Record source/build receipt, requested ABI, member kind/size/hash, ELF interpreter,
16 KiB alignment, dynamic dependency closure and final APK alignment. Compare
installed payload hashes before launch. `android/app/build.gradle.kts:8-34` has no
such wiring; extension `android/toolchain/app/build.gradle.kts:180,198-200` is only
a staging/extraction/no-stripping precedent. It proves no product payload.

Open payloads without following links or writable-path fallback and retain their
identities/leases through cleanup. Use only fixed argument arrays, no shell/PATH
lookup or environment-supplied runtime. Derive data root `R` internally as
`Context.noBackupFilesDir/note-preview/<32-lowercase-hex operation ID>/`, fresh
and mode 0700 with no-follow checks. Set ProcessBuilder cwd to R and bounded
allowlisted environment HOME=`R/home`, TMPDIR=`R/tmp`. The supervisor obtains N
from its verified installed executable location, not a caller-controlled env
value. No channel argument chooses R, N, a document-provider path or original
workspace. No network/dependency resolution occurs. Hold the data/payload lease
through cleanup; timeout or detach never releases it.

## Proposed private control framing

`ProcessBuilder` starts only the supervisor. Its stdin/stdout carry an outer
transport envelope; raw VM stdin/stdout/stderr use separate internal native
pipes. No extra inherited Java FD, public socket, HTTP route or Next event is
required. The VM still receives the **unchanged** renderer two-frame request.

Proposed envelope: 16-byte header followed by its declared payload. Header fields
are ASCII magic `QNP1` (4), type (u8), flags (u8, zero), reserved (u16, zero),
payload length (big-endian u32) and sequence (big-endian u32). Sequences start at
zero per direction, increase by one, and never wrap. Payloads are at most 65536
bytes; each direction has at most 16384 frames. Decode incrementally without
assuming read/write boundaries; reject bad magic, lengths, reserved bits, type,
sequence, state transitions and truncated control frames before allocation.
All multi-byte integers are unsigned big-endian. Type codes follow table order:
INIT=1, READY=2, GO=3, STARTED=4, DATA=5, INPUT_ACK=6, END_INPUT=7,
INPUT_CLOSED=8, STOP=9, STDOUT=10, STDERR=11, VM_EXIT=12, ERROR=13,
QUARANTINED=14, CLEANED=15. No extension/unknown type is accepted.

| Direction / type | Closed payload and meaning |
| --- | --- |
| Parent `INIT` | 16-byte random operation ID, u32 remaining operation milliseconds, u32 cleanup-budget milliseconds. Exactly 24 bytes. No path, command or renderer option. |
| Supervisor `READY` | Same ID, u32 supervisor PID, u32 UID, u32 required-feature bitset, u64 `/proc` start ticks. Exactly 36 bytes. Sent only after capability and payload checks; no VM exists yet. |
| Parent `GO` | Empty. Authorizes the one fixed VM spawn. A stop latched before sending GO prohibits GO; if GO already won that ordering, stop owns and terminates any late child. |
| Supervisor `STARTED` | u32 VM PID, u32 PGID, u32 UID, u64 start ticks. Exactly 20 bytes. Requires successful group setup, no exec-error report, live installed-runtime executable identity and no observed terminal wait status. Exec-error-pipe EOF alone is insufficient. |
| Parent `DATA` / supervisor `INPUT_ACK` | DATA is 1..65536 raw request bytes. Normal delivery requires exactly one full ACK per DATA: its u32 header sequence and u32 entire payload length, exactly 8 bytes, only after all bytes reach VM stdin. Duplicate, partial or mismatched ACKs are invalid. At most one DATA is outstanding. STOP during a partial write must not emit a full ACK. |
| Parent `END_INPUT` / supervisor `INPUT_CLOSED` | Empty. END_INPUT is legal once all DATA is acknowledged; close the VM write end only after its queue empties. Never add a newline or synthesize END_INPUT on stream pause. |
| Parent `STOP` | u32 reason (`cancel`, `timeout`, `input-error`, `detach`, `protocol-error` encoded 1..5) and u32 remaining cleanup milliseconds. Exactly 8 bytes. Idempotently latch stop; it is not cleanup confirmation. |
| Supervisor `STDOUT` / `STDERR` | 1..65536 raw VM bytes, kept as separate streams. These payloads alone feed `NoteBackendCapture`. |
| Supervisor `VM_EXIT` | u32 status kind (`exit` or `signal`, 1..2) and u32 status value. Exactly 8 bytes. Not tree/pipe cleanup. |
| Supervisor `ERROR` / `QUARANTINED` | u32 closed error enum and u32 errno (zero when inapplicable), exactly 8 bytes. Neither is a cleanup acknowledgement. |
| Supervisor `CLEANED` | Operation ID, u32 confirmation flags, u64 input/stdout/stderr byte counts. Exactly 44 bytes. Spawned runs require flags 0x3f; no-spawn runs require 0x47 and zero counts. Any different combination is rejected. |

READY feature bits 0..3 mean verified subreaper, permitted child census,
WNOWAIT/group identity support and nonblocking native pipes; require exactly
0x0f. CLEANED bits 0..6 mean spawn settled, ECHILD confirmed, input settled,
stdout native EOF, stderr native EOF, VM reaped, and no child ever spawned.
Thus no-spawn cleanup does not pretend a never-created pipe produced EOF.
Error enums are fixed: 1 capability, 2 payload, 3 control, 4 spawn/exec,
5 IO/capture-limit, 6 ownership, 7 deadline, 8 internal. Unknown values fail.
READY/STARTED PIDs/start ticks must be nonzero and UID must match Note's UID.
INIT and READY occur once; GO occurs at most once. DATA requires STARTED and
precedes END_INPUT; STOP is accepted in every nonterminal state. After STOP no
DATA/GO is accepted, although final output/VM_EXIT/cleanup frames remain valid.
An invalid response or early supervisor exit is a transport error, not a cleanup
record. INIT/READY and control bytes never reach the renderer's stdin/stdout.

This is a reviewable **product-private transport proposal**, not an approved
wire/schema amendment. Kotlin/Dart channel encoding must preserve these meanings
without exposing a second generic command launcher. Keep supervisor diagnostics
separate from VM stderr; a supervisor diagnostic/fault fails the operation.

The Kotlin writer prioritizes STOP after finishing its current bounded frame and
never waits for INPUT_ACK to enqueue STOP. The supervisor always reads a complete
DATA frame into one bounded buffer, then continues servicing control while that
buffer waits for VM write readiness. It acknowledges only after VM delivery.
Thus blocked VM input cannot fill an unbounded queue or hide cancellation behind
another DATA frame. Native output queues are also bounded and nonblocking; input,
control, both drains, child status and deadlines remain serviced during pressure.
Coalesce tiny VM reads into bounded output frames so control-frame limits do not
silently lower the documented byte limits. Kotlin continuously drains native
frames independently of Flutter/UI callbacks. Capture overflow fails and stops
the operation while bounded drain/discard and cleanup continue; discarded bytes
can never be accepted as a complete response. Outer-stream EPIPE marks the peer
lost; native cleanup continues without blocking on reporting to that peer. A
partial/unreceived CLEANED record cannot satisfy the parent's cleanup future.

## Proposed Android-native ownership and lifecycle

The supervisor is a dedicated **single-threaded process**, not the app process.
It enables `PR_SET_CHILD_SUBREAPER` and verifies that setting before READY. A
permitted direct-child census (`/proc/self/task/<tid>/children` on the selected
kernel) is a startup prerequisite. Missing prctl/proc/FD/signal support returns
ERROR and clean no-spawn shutdown; never advertise degraded root-only cleanup.
Use Android-compatible Bionic/NDK calls and runtime capability checks. pidfds may
strengthen identities where available, but API 29 must not depend on newer libc
symbols, Java ProcessHandle/descendants APIs or hidden API reflection.

The native loop owns all internal FDs with close-on-exec defaults, uses poll and
a signal-notification FD/self-pipe, handles EINTR/partial IO, suppresses SIGPIPE
as a process-killing default, and keeps a monotonic native watchdog independent
of Dart timers. Preserve wait ownership: never ignore SIGCHLD or set SA_NOCLDWAIT.
Arm the native monotonic startup deadline on process entry, before reading INIT.
A valid INIT may only shorten that deadline, never arm, reset or extend it.
Missing or incomplete INIT fails startup on EOF/deadline without spawning a VM
or emitting CLEANED, even if its operation ID was already parsed. Supervisor
exit alone cannot manufacture a cleanup acknowledgement.
INIT budgets must be positive and no larger than the operation's remaining
configured bounds; STOP can shorten, never extend, the original deadline.
TERM grace is at most 500 ms within that cleanup bound. Pass remaining budgets;
do not alter the coordinator's existing render/cleanup defaults. Parent-control
EOF or malformed control latches STOP. A normal END_INPUT closes only VM stdin
and leaves cancellation control usable.

1. **Registered / preparing.** Register the operation before ProcessBuilder work.
   Return the synchronous Dart handle immediately. Start Java readers and native
   INIT/READY negotiation on dedicated workers, not the UI/document executor.
   Cancellation before or during spawn remains latched. GO is prohibited after
   stop. A late ProcessBuilder success must still be stopped and observed.
2. **Spawn / running.** After GO, fork once in the single-threaded supervisor.
   Establish a separate VM process group in both parent and child before exec;
   a gate/exec-error pipe prevents running with unverified setup. The supervisor
   stays outside that group. Close unused input/output/control ends in both
   processes. VM argv names only the fixed runtime and fixed Kernel. No control
   descriptor leaks into VM or its descendants. Before STARTED, inspect the live
   child's `/proc/<pid>/exe` against the retained runtime file identity plus its
   UID, start ticks and PGID. A child exiting before that sample is a launch
   failure even if the exec-error pipe closed without an errno record.
3. **Observe root without losing ownership.** Record kernel child identity and
   wait status. Keep the VM group leader unreaped with `waitid(..., WNOWAIT)`
   while any group signal can still be needed. It pins the numeric group ID
   against reuse. Verify PGID==leader PID before group signaling; an ownership
   mismatch blocks that signal and confirmation. Do not reap the leader and
   later signal a cached PGID. Root termination enters bounded drain/cleanup
   whether exit was natural or requested. If owned descendants remain, latch an
   ownership failure and stop them; do not wait indefinitely for normal output.
4. **Stop / escalate.** Stop accepting DATA and cancel upstream input. STOP is
   never converted into END_INPUT or success. Do not wait for a blocked input
   close before signaling. Deliver SIGTERM to the owned group with a bounded
   grace inside the cleanup budget, then use a real native SIGKILL path for
   remaining owned execution. Do not call Java destroy methods as the
   authoritative signal/drain mechanism. Continue draining both native output
   pipes and servicing child events throughout; settle VM stdin as part of
   termination, not as a replacement for it.
5. **Escaped descendants.** Group signaling alone misses setsid/setpgid escape.
   Root/parent exit reparents descendants to this subreaper. Repeatedly census
   direct children, freeze discovered live parents before further cleanup, and
   observe their stop/exit before treating them as frozen. Terminate/reap adopted
   generations until none remain, retaining the group leader separately until
   group signaling ends. Only signal verified wait-owned children: sole-waiter
   discipline retains each PID until its final signal/reap, so no other thread
   can recycle it. A dedicated supervisor forks no unrelated children. Never
   infer ancestry from cwd/name/UID or scan-and-kill
   all app processes. `/proc` is a census, not a substitute for wait ownership.
6. **Confirm.** After the final group signal, reap the pinned leader and every
   adopted child. Require `waitpid(-1, ..., WNOHANG)` to report ECHILD, not zero
   (live children remain). Also require native read(2) EOF on both VM output
   pipes, input queue/FD settlement and no pending spawn. Unexpected descendants
   make the renderer result fail even when their eventual cleanup succeeds.
   Only then emit CLEANED, finish writing its complete frame and exit normally.
7. **Finish in Kotlin/Dart.** Require the matching CLEANED record, settled Java
   writer/drains, a complete control stream and supervisor wait success before
   succeeding `cleanedUp`. VM success additionally requires exit zero, empty VM
   stderr, complete bounded framing and no input/control error. Require
   INPUT_CLOSED and exactly one matching full ACK for every sent DATA, with none
   outstanding. CLEANED input count must equal both total sent DATA payload bytes
   and total acknowledged bytes. Its stdout/stderr counts must equal the received
   STDOUT/STDERR payload totals, excluding control headers. A mismatch invalidates
   the success/cleanup claim. Stopped runs report actual input written, including
   any unacknowledged partial DATA, without a fabricated full ACK or render success.
   Result failure may precede cleanup; neither VM_EXIT nor STOP acknowledgement
   releases a lease.
8. **Quarantine.** Cleanup deadline, census ambiguity, excess descendants, reader
   error, supervisor death or forced local pipe closure is unconfirmed cleanup.
   Retain the operation/leases and block replacements; continue bounded native
   observation and termination attempts where the supervisor survives. No
   timeout, process-group disappearance alone, app restart, Java synthetic EOF
   or local FD closure may manufacture CLEANED. Late verified settlement may
   release resources, but does not clear the coordinator's failed/quarantine
   outcome. Engine detach must not discard the registry or kill its observer.

This handles cooperating fixed-renderer descendants, including double-fork and
process-group escape through subreaper adoption. It is not a hostile same-UID
sandbox: external FD transfer, uninspectable kernel tasks or defeated ownership
assumptions block confirmation. Startup capability checks and hosted negative
controls must establish these limits, not hide them. If reusable native code
cannot meet them on a required API, report a blocker for this proposal rather
than silently relax cleanup or claim arbitrary-tree containment.

## Smallest independently testable hosted step

After design review, implement an installed native-supervisor/Kotlin-process-owner
vertical slice with **real executable fixtures** in the Note instrumentation
variant. It must run actual spawn, byte transport, native group/subreaper waits,
SIGKILL escalation and EOF confirmation. No Dart interface stub, UI, HTTP,
production availability flag or test-only substitute for the process owner is
part of this step. Production code accepts only the fixed backend; fixture
selection is compiled into the instrumentation variant, never a public command.

Run first on a GitHub-hosted API 29 x86_64 emulator under the target Note app UID.
Using ADB to install/start instrumentation is allowed there; using ADB shell or
`run-as` to launch the subject instead of the target app is not this gate.
Record source SHA, run/attempt/job, APK and installed member hashes, UID, ABI,
API, page size, supervisor/child identities and raw waits. No production signing
material is required or authorized.

Mandatory native-slice cases:

- INIT/GO/STOP ordering, malformed/truncated control and cancellation before GO;
  late startup cannot lose its operation owner or launch after a latched stop.
- Raw NUL/CR/LF/non-ASCII bytes, fragmented outer headers, blocked VM stdin,
  simultaneous outputs larger than pipe capacity and exact final output tails.
  Normal END_INPUT creates peer EOF; stopping a blocked writer remains bounded.
- A fixture ignoring SIGTERM proves actual SIGKILL, wait/reap and both native
  EOFs. A root-exits-first fixture with a pipe-holding child must not cause Java
  reaper EOF to become CLEANED. Test double-fork, stubborn grandchildren and
  setsid/setpgid escape. After cleanup there is no wait-owned child or zombie.
- Forced supervisor death, post-spawn census failure, withheld output/control,
  capture overflow and cleanup timeout produce quarantine, no next run and no
  unrelated same-UID victim. Missing capability before GO must instead fail
  without a child and prove the no-spawn CLEANED tuple. Repeat runs to check
  pipe tasks, FDs and run leases.

Only after this slice passes, add the fixed same-build runtime/Kernel and the
Dart/channel adapter through the same tested owner. Run the **real backend**
C01-C08/BOM01 byte-exact corpus, nonzero exit and full request held without EOF.
Keep stdout <=128 MiB and stderr <=64 KiB, with equality/one-over tests. Repeat
on API 35 x86_64 with observed PAGE_SIZE=16384; record arm64 execution separately.
Also exercise coordinator replacement, detach/dispose and pending-spawn races
through the actual bridge. Fixtures supplement, never replace, real-backend
positive cases and installed-payload identity gates.

No tests or new CI results were produced by this document. Source-level reuse
findings, fake-port tests, native-fixture tests, shell-UID evidence and installed
Note-UID real-backend results remain distinct records.

## Later integration boundary

The three product owners remain `main_markdown_editor.dart:189-216` /
`main_markdown_layout.dart:249`, `markdown_workspace.dart:265-268` /
`workspace_layout.dart:535`, and `markdown_tools.dart:302-311,763` under
`lib/workspace/`. Later wiring must use captured unsaved bytes and the same
backend result without introducing a second renderer or silent Flutter fallback.

`lib/markdown/md_snapshot_renderer.dart:208-231` already delegates to the common
HTML exporter. Preserve ordinary export semantics documented at
`lib/markdown/md_export.dart:30-33,117-121`; preview-relative `assets/` URLs are
not automatically portable export resources. This unit changes no export,
interaction, presenter, UI layout or HTTP route. NOTE-RUNTIME-1 and same-ABI
product/extension package equality remain later hosted gates. No shared contract
or product default is changed here.

Only this research file was edited. No local build, test, lint, analyzer, install,
generator, artifact download, Git mutation, CI retry or external message was
performed for this update. Remote-current Next source was not queried.
