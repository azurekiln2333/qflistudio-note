# Android transport: smallest next slice — December 6, 2026

## Decision and bounded deliverable

The next proposed implementation is a **debug-only installed Note-UID native
supervisor / Kotlin process-owner vertical slice**. It must exercise the real
owner with fixed executable fixtures before that owner receives the renderer.
It adds no Dart channel, UI integration, production payload, route, capability,
Core adoption or release eligibility. This report implements none of it.

The fixed-three-fixture probe is merged mechanism evidence. It is not a
production supervisor or real-renderer ownership proof. Do not turn its visible
`/proc` census into a complete dynamic-tree census. Keep the reviewed transport
proposal's ownership prerequisite open until a supported mechanism is reviewed
and exercised through the actual owner.

Standalone **Core package adoption remains paused under the recorded CLI
priority**. Its accepted implementation is
`78ce55729e0c09fc64262703ebf6e666d54e9b84`, not the current Note consumer pin.
Preserve accepted S3 `97cad7ed134f6f9f3f1dae00a1a4a51586b4a524` and the synchronized
receiver bytes. Source: `core-distribution-receipt.md:3-9,43-70` in this research
directory. Native-owner preparation does not resume that adoption.

## Inspection identity and authority

- Local source inspected: `d580de613096c9a2d95a727a173445612fed396a` on `main`.
  Initial Git status contained only untracked `icon/`. This worker preserves it.
- Task `task.json` records `status=in_progress`, `completedAt=null`, merged
  coordinator PR #5 and fixed-fixture probe PR #7. No new task was created.
- Read `AGENTS.md`, the full `.trellis/workflow.md`, task PRD/design/implementation
  plan and every `check.jsonl` entry. Also read the three assigned research
  records and the assigned source files.
- `tool/note_renderer_backend.dart` does not exist at the inspected checkout.
  The existing research identifies `tool/renderer/bin/render_snapshot.dart`
  and `tool/renderer/src/backend_protocol.dart` as the private backend entry and
  framing implementation. Those paths are not a Next request/event codec.
- Contract authority remains revision 1 amendment 5,
  `67b384e0be946af43796852ceb920f15ee0b5c42`, design blob
  `40c81bc0e2da3c9339ecaab8c0069627d92c637a`.
- `android-product-transport.md` is a reviewed source proposal, not an implemented
  supervisor. Its QNP1 control framing and payload layout remain proposed.
  This report neither freezes that framing nor changes the backend protocol.
- All findings below describe inspected source or explicitly identified hosted
  runs. They are not a claim about an uninspected upstream implementation.

## Current interfaces to preserve

| Existing interface | Exact contract and source |
| --- | --- |
| `NotePreviewSnapshot.fromAdmittedBytes({required String entry, required List<int> sourceUtf8, Map<String, List<int>> admittedAssets = const {}})` | Accepts already-admitted bytes. The caller still owns complete capture, MIME admission and no-follow access. Copies source/assets and counts the entry within 32 MiB / 4096 files. `lib/preview/note_preview_snapshot.dart:7-16,18-48,63-85`. |
| `NoteBackendRun NoteBackendTransport.start(Stream<List<int>> request)` | Returns a handle synchronously, even while spawn is pending. A synchronous throw guarantees no child or retained request. There is deliberately no production launcher. `lib/preview/note_backend_client.dart:9-17`. |
| `Future<NoteBackendCapture> completed`, `void requestCancel()`, `Future<void> cleanedUp` | Stable futures. Cancel is idempotent and includes late spawn. Cleanup requires settled spawn, reap and stream closure. Failure retains run-owned input/runtime leases. `lib/preview/note_backend_client.dart:19-29`. |
| `NoteBackendFrames.encodeRequest(snapshot)` | Emits metadata length, metadata bytes, source length, source bytes, then stream completion. Close child stdin only after all bytes reach it. Metadata contains admitted asset **paths**, not resource bytes. Do not reinterpret the stream as text or forward control frames into it. `lib/preview/note_backend_client.dart:87-116`. |
| Capture and response validation | Metadata request cap is 2 MiB. Complete stdout response cap is 128 MiB. Stderr capture cap is 64 KiB. A successful reply requires exit zero, empty stderr, no input error, exact two-frame length, title/entry equality and admitted asset mapping. `lib/preview/note_backend_client.dart:32-68,89-91,120-196`. |
| `NotePreviewCoordinator.replace`, `cancel`, `dispose` | Owns one active run and latest pending snapshot. Revokes old document access immediately. Defaults remain 45 s render / 3 s cleanup. Cancel requests stop but release waits for cleanup. `lib/preview/note_preview_coordinator.dart:53-115`. |
| Cleanup and late-result fence | Startup is registered before transport call. Reentrant cancellation reaches the returned late handle. Cleanup failure quarantines the coordinator. Publication/release requires confirmed cleanup. Late settlement does not clear that failed coordinator. `lib/preview/note_preview_coordinator.dart:127-199,240-307`. |
| Existing Android activity | Registers document and platform channels only. Its single IO executor serves document IO and shuts down at activity destruction. Do not reuse it for blocking input, both drains or supervision. Preserve readiness, pending-document delivery and offline refusal. `android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt:23-74,130-134,174-203`. |

The resource snapshot remains retained by its owner. The proposed byte transport
must not add original workspace/provider paths, asset collection, a second
renderer or a second parser to these interfaces.

## Source-backed gap table

| Area | Present evidence | Missing boundary / smallest next action |
| --- | --- | --- |
| Installed identity | Instrumentation resolves only `ApplicationInfo.nativeLibraryDir/libqfli_note_ownership_probe.so`, checks installed SHA-256, rejects root/shell UID and requires x86_64. `android/app/src/androidTest/java/com/azurekiln/qfli/note/NativeOwnershipTest.java:30-85`. | This launches a fixed probe, not the VM/Kernel or transport owner. Give the new owner its own debug-only fixed member and installed identity evidence. Do not rename/relabel the probe. |
| Child topology | C defines exactly leader, group child and escaped child. Fixtures finish creating children before stable observations. `tool/ci/native/note_ownership_probe.c:18-24,106-154`. | No dynamic spawning, repeated adoption/freeze loop or arbitrary-tree startup census is established. Bound fixture claims and keep general ownership blocked. |
| Census | Numeric `/proc` enumeration selects PPid equal to self, permits counted ENOENT/ESRCH/EACCES/EPERM skips and caps matching children at three. Output explicitly says `universalCompleteness=false`. Same C file `:224-301,538-550`. | Directory EOF/self observation cannot account for invisible or racing children. An unavailable/incomplete ownership mechanism must prohibit GO or quarantine a spawned run, never downgrade to root-only cleanup. |
| Signal ownership | WNOWAIT, start ticks, parent, PGID and SID are checked. The pinned leader reserves the group ID. Pre-adoption leaves return ECHILD without signaling. Same C file `:321-385,447-478`. | Production must retain sole-waiter identities across every signal, reparenting and final reap. Same UID/name/ancestry is not authority. |
| Native EOF / reap | Fixed fixtures produce EAGAIN while a descendant holds writers, then native read returns zero on both pipes and final wait returns ECHILD. Same C file `:387-400,472-501`. | No VM input/control loop, continuous bounded dual drain or native CLEANED record exists. Java wait/drain completion is insufficient. Preserve native evidence in the actual owner. |
| Failure cleanup | Instrumentation explicitly labels `destroyForcibly()` fallback root containment only. `NativeOwnershipTest.java:150-165,178-183`. C recovery is bounded and does not emit success on failure. `note_ownership_probe.c:503-527,589-597`. | Supervisor death, forced stream closure or timeout cannot confirm descendants/EOF. Retain quarantine and leases. Do not reuse instrumentation fallback as product cleanup. |
| Late spawn / cancel | Dart specifies synchronous ownership and explicitly handles cancellation during reentrant startup. `note_backend_client.dart:9-29`; `note_preview_coordinator.dart:127-156,197-223`. | No asynchronous Android registry, GO/STOP ordering, pending ProcessBuilder owner or actual late-spawn observation exists in inspected Android source. Test these in Kotlin before adding a Dart bridge. |
| Flow control | Existing request is a stream with metadata/source frames. Capture is bounded. `note_backend_client.dart:89-116,120-134`. | No bounded native input queue, ACK byte conservation or cancellation under blocked writes exists. The owner must drain independently of UI callbacks. |
| Renderer / package identity | Assigned transport research proposes fixed supervisor/VM/Kernel members, but labels them future inputs. | Actual installed runtime/Kernel retention, dependency closure, live exec identity, renderer corpus and same-ABI product/extension identity remain separate gates. |

## Minimal proposed owned file set

These are **future ownership requests for main**, not files edited by this
worker. Keep the historical six-file coordinator chunk and fixed probe intact.
Do not add a Dart transport or MethodChannel in this first implementation.

| Proposed exact path | Narrow responsibility |
| --- | --- |
| `android/app/src/main/cpp/note_backend_supervisor.c` (new) | One single-threaded native owner: control decoder, fixed child spawn seam, monotonic watchdog, bounded native IO and identity-bound cleanup. Build only into the opted-in debug slice initially. No release payload or arbitrary command support. |
| `android/app/src/main/kotlin/com/example/qflistudio/c/NoteBackendProcess.kt` (new) | Application-scoped operation registry and process owner. Fixed installed subject only, synchronous handle, serialized writer and independent drains. Not registered with Flutter or an activity callback. |
| `android/app/src/androidTest/cpp/note_backend_fixtures.c` (new) | Compile-time fixed executable fixture entrypoints for the same supervisor owner. No runtime argv/path selection. Record exact fixture topology and bounds. No generic fixture launcher. |
| `android/app/src/androidTest/java/com/azurekiln/qfli/note/NoteBackendProcessTest.java` (new) | Instrument the actual Kotlin owner under the target Note UID. Drive byte/backpressure/cancel/failure cases and carry native observations without manufacturing EOF/reap. |
| `tool/ci/check_note_backend_transport.py` (new) | Hosted-only install/instrumentation checker. Bind target/test APKs, installed subject, source and per-case native proof. Reject partial, stale or wrong-scope evidence. |
| `tool/ci/test_note_backend_transport.py` (new) | Hosted checker rejection cases. Authored receipts prove checker behavior only. |
| `android/app/build.gradle.kts` (scoped future edit) | Opt-in debug staging/extraction and test-source linkage for the new subject only. Preserve Flutter/NDK defaults, release payloads and existing probe exclusion. |
| `.github/workflows/note-native-ownership.yml` (scoped future edit) | Add a separately named transport-owner job/report with explicit PR paths and source inventory. Keep the current fixed-probe job and schema unchanged. Build/run only on hosted runners. |

A new native source is not permission to ship it. Component provenance,
licensing, Bionic/API29 support and a viable child-ownership mechanism require
review before implementation. If that review rejects this owner, stop the code
slice and record the blocker rather than broaden launch authority.

## Proposed internal API contracts

### Kotlin operation owner, not a public channel

Proposed names in `NoteBackendProcess.kt`:

```kotlin
internal object NoteBackendProcess {
    fun start(context: Context): Run
    internal class Run {
        fun write(bytes: ByteArray): CompletableFuture<Unit>
        fun endInput(): CompletableFuture<Unit>
        fun requestCancel()
        val completed: CompletableFuture<Capture>
        val cleanedUp: CompletableFuture<Void>
    }
}
```

This is a contract sketch, not compiled API evidence or a new dependency.
`Context`, `ByteArray` and JDK futures require no new package. `Capture` retains
exit status, separate bounded stdout/stderr and any input failure. It is not a
protocol acceptance receipt.

- Register and return `Run` before any asynchronous ProcessBuilder work. Once
  registration retains anything, errors settle futures instead of throwing away
  ownership. Stable futures never throw from their getters.
- The registry derives a fresh internal operation ID and private working root.
  Caller data selects no executable, argv, environment, directory or URI.
  Debug fixture selection is linked at build time, not supplied to `start`.
- `write` copies 1..65536 bytes before returning. Permit one outstanding write.
  Its future succeeds only after a complete matching native INPUT_ACK.
  Reject additional concurrent writes rather than build an unbounded queue.
- `endInput` is one-shot and follows all acknowledged writes. It succeeds only
  after native INPUT_CLOSED. Stream pause and cancel never synthesize it.
- `requestCancel` latches synchronously and idempotently before any await. STOP
  takes precedence over future DATA/GO. Cancellation never waits behind an ACK
  from blocked child stdin. A late ProcessBuilder result remains owned.
- `completed` can fail before cleanup. Normal capture requires complete bounded
  output and settled input. No stopped run produces a successful render.
- `cleanedUp` succeeds only after a matching complete native cleanup record,
  byte-count reconciliation, settled writer/readers and successful supervisor
  wait. Error/timeout retains the registry and leases and blocks another launch.
  Detach does not discard the owner. Late settlement cannot erase failure.

### Native control boundary

Reuse the reviewed **proposal** in `android-product-transport.md`; do not invent
another renderer framing. Review and approve that private encoding before a code
slice consumes it. No Next/Core request, HTTP or capability field is added.

| Boundary | Required invariant from the existing proposal |
| --- | --- |
| QNP1 envelope | 16-byte header, at most 65536 payload bytes, per-direction increasing sequence, zero flags/reserved fields, at most 16384 frames. Reject invalid/truncated frames before allocation. |
| INIT / READY / GO | INIT is exactly 24 bytes. READY is exactly 36 bytes with operation/UID/start identity. Startup watchdog begins at process entry. GO authorizes at most one fixed child and is forbidden after latched stop. Missing INIT cannot produce CLEANED. |
| DATA / INPUT_ACK | Exactly one outstanding DATA. ACK identifies its sequence and full payload length only after actual child-stdin delivery. No full ACK for a partial write interrupted by STOP. |
| END_INPUT / STOP | END_INPUT closes only drained child stdin. STOP remains separately serviceable and never means success or cleanup. Deadlines may shorten, never reset/extend. |
| STDOUT / STDERR / VM_EXIT | Preserve raw distinct streams. VM_EXIT is not descendant termination, reap or EOF. Supervisor diagnostics are not renderer stderr. |
| CLEANED | Exactly 44 bytes with matching operation ID and actual IO counts. Spawned flag tuple is `0x3f`; no-spawn tuple is `0x47` with zero counts. No-spawn must not claim EOF on pipes that never existed. Require complete receipt plus parent settlement. |

Normal sent DATA bytes must equal acknowledged bytes and CLEANED input bytes.
Received STDOUT/STDERR payload totals must equal CLEANED totals. Overflow and
intentional discard fail capture rather than silently truncate into success.
If control is lost, native stop/drain/reap continues without blocking on report
writes. Missing or partial CLEANED never completes parent cleanup.

## Work order and stop points

1. **Review the ownership prerequisite.** Resolve the old proposal's startup
   dependency on `/proc/self/task/<tid>/children`. The assigned research records
   ENOENT on API29/API35 and its replacement explicitly proves only fixed
   fixtures. Do not substitute the merged census for a general ownership proof.
   Keep generic CLEANED acceptance blocked without a reviewed viable mechanism.
2. **Implement only the debug fixed-owner path.** Main assigns the file set
   above on its coordinated branch. Keep the existing probe unchanged. Exercise
   the actual Kotlin/native owner with compile-time fixtures. No activity,
   document bridge, Dart channel or product-preview routing changes.
3. **Run its hosted rejection and installed-UID cases.** Start with API29
   x86_64 / 4096-byte pages, then API35 x86_64 / observed 16384-byte pages.
   Both profiles are mandatory for slice acceptance. Failure preserves evidence
   and a blocked result. Passing bounded fixtures does not accept a dynamic tree.
4. **Stop after the owner slice.** Report the exact topology/mechanism proven,
   unresolved ownership assumptions and source/run identities. Keep renderer,
   general transport, Core adoption and availability gates pending.
5. **Later, separately assigned real-backend slice.** Package the fixed
   same-build runtime/Kernel, verify installed identities and drive the existing
   private renderer corpus through this same tested owner. No UI routing until
   that result exists. Next-UID and NOTE-RUNTIME-1 remain later acceptance.

Mandatory owner cases: cancel before registration completes, before/during
ProcessBuilder, before GO, after GO but before STARTED, during a partial write,
and after root exit. Exercise malformed/truncated control, fragmented headers,
raw NUL/CR/LF/non-ASCII bytes, blocked input, simultaneous output above pipe
capacity, exact output tails, parent loss, supervisor death, census/identity
failure, TERM resistance, escaped descendants, repeated adoption and held pipe
writers. Controlled fixture sets must explicitly describe their bounds.

Require native dual read EOF, final ECHILD, settled input and identity-bound
reaps. Exercise no-spawn separately. Verify no unrelated same-UID process is
signaled. Forced closure, deadline expiry, output overflow and missing cleanup
receipt must quarantine, never permit the next launch. Test exact/one-over
128-MiB stdout and 64-KiB stderr bounds without interpreting truncated output as
a valid response.

## Hard blockers that remain explicit

- **Process-tree ownership:** a visible PPid scan with permitted skips does not
  establish all children. General startup census, dynamic adoption, freeze and
  sole-waiter signal ownership need a reviewed mechanism and hosted negative
  controls. Unsupported capabilities block launch or confirmation. No root-only
  fallback and no claim of hostile same-UID isolation.
- **Native EOF/reap:** fixture native observations do not prove the eventual VM
  pipes. Real owner must observe both native EOFs plus all identity-bound reaps
  and ECHILD. Java root exit, stream close, PGID disappearance and timeout do
  not substitute. Supervisor death leaves parent cleanup unconfirmed.
- **Late spawn:** no current Android implementation retains asynchronous launch
  ownership. Stop-before-GO must prohibit launch. If launch already won, a late
  process must be terminated and observed. A cancelled Future does not settle
  ProcessBuilder or release its resources.
- **Cancellation:** blocked stdin, full output/control pipes, lost peer,
  engine detach and exhausted cleanup budget must not lose STOP or leases.
  Existing Dart cleanup quarantine is not evidence of native enforcement.
- **Real backend / runtime:** fixed fixtures run no Markdown renderer. Installed
  VM and Kernel bytes, packaging retention, live exec identity and dependency
  providers remain unproved by this slice. Arm64 execution is separate.

## Exact existing hosted validation locations

All commands in this section are **GitHub-hosted-runner locations only**. This
worker ran none of their build, test, analyzer, lint or installation commands.

| Existing workflow / job | Existing tests/checkers and claim boundary |
| --- | --- |
| `.github/workflows/cloud-validation.yml:130-187`, job `flutter` | Runs analysis and the full Flutter suite on GitHub. Existing focused files are `test/note_preview_snapshot_test.dart`, `test/note_backend_client_test.dart`, `test/note_preview_coordinator_test.dart` and `test/markdown_snapshot_renderer_test.dart`. Fakes establish internal coordinator/framing behavior, not Android ownership. |
| `.github/workflows/note-native-ownership.yml:43-58,174-178,269-359,361-462`, job `ownership` | Runs `tool/ci/test_note_native_ownership.py`, builds `tool/ci/native/note_ownership_probe.c`, installs target/test APKs and invokes `tool/ci/check_note_native_ownership.py`. Instrumentation is `com.azurekiln.qfli.note.NativeOwnershipTest#testNativeOwnership`. Current schema remains fixed-three-fixture mechanism evidence. |
| Same workflow `:361-413,415-462` | API29 `system-images;android-29;google_apis;x86_64`, 4096 bytes. API35 `system-images;android-35;google_apis_ps16k;x86_64`, live 16384 bytes. Requires each original action outcome and exact completed checker marker `0\n`, with same checkout/run/attempt/job/APK identities. |
| `.github/workflows/note-renderer-backend.yml:28-30,115-136`, job `backend-process-parity` | Existing isolated package `tool/renderer`, its `bin`, `src` and `test` sources, and the Kernel subprocess/in-process comparison. Host backend parity only, not installed Note UID. |
| `.github/workflows/note-runtime-probe.yml:39-40,259-325,325-383`, job `probe` | `tool/ci/probe_note_runtime.py` and `tool/ci/check_note_android_process.py`. x86_64 shell UID 2000 feasibility, API29/API35, with mandatory aggregate enforcement. Arm64 row builds only. Not a product supervisor or Next-UID gate. |
| `.github/workflows/toolchain-scaffold.yml`, job `scaffold`; `.github/workflows/native-artifacts.yml`; `.github/workflows/app-installers.yml` | Preserve scaffold/package/product regressions and unavailable profiles. Successful packaging is not renderer, identity or release acceptance. |

The future owner job belongs in `note-native-ownership.yml` under a distinct
proposed ID `transport-owner`, with new checker/test paths listed above and
separate evidence scope. Extend its PR path filters and exact source inventory
for every new subject. Do not alter the current fixed-probe schema to imply the
new owner already passed. Keep hosted outputs on GitHub. Bind per-member size
and SHA-256, installed bytes, UID, API, ABI, live page size, NDK/source identity,
run/attempt/job, PR head and synthetic checkout. Preserve actual native waits,
EOF and input/output counts. Archive digest is not an APK/member digest.

### Read-only hosted observations collected for this report

`gh run list` and `gh run view` were used without dispatch, rerun or artifact
download. These observations do not validate this uncommitted report or a future
implementation.

| Exact source / run | Observed conclusion and scope |
| --- | --- |
| PR #7 head `d286ec58ba02cfe5db951af7d678c7f442e0d662`; runs `47496706000`, `47496706004`, `47496706019`, `47496706029`, `47496706035`, `47496706046` | All six listed PR workflows are completed/success. Task metadata records 25 successful checks and merge `2c947c2db783ace7e79700f61db33f9e992b2e1b`. This includes the fixed-fixture probe, not transport acceptance. |
| Inspected head `d580de613096c9a2d95a727a173445612fed396a`; run `47506973168`, attempt 1, job `145633383839` | Installed Note-UID ownership success. Both API29 and actual-16-KiB steps and aggregate succeeded. Workflow explicitly retains renderer/Next-UID/parity/release acceptance as false. |
| Same head; run `47506962991`, attempt 1, job `145633350507` | Host Kernel subprocess parity success. No installed renderer-owner conclusion. |
| Same head; runtime run `47506967350`, attempt 2, x64 job `145647490927` | Failure at `Enforce Android checker results`. Failed-step log records API29 checker `1` / original action `failure`, API35 original outcome `success`. Therefore this exact-head runtime workflow is not all-green. No root cause or acceptance is inferred from the aggregate alone. |
| Same runtime run; arm64 job `145647492559` | Build job success. Android execution steps skipped. No arm64 execution proof. |

The remote main run list also showed a later queued source
`e275fe876424163cc9b63fb5743ab93a11b3631f` during inspection. This report remains
anchored to the inspected `d580de6` source and does not attribute its old runs to
that newer source. Main owns exact-current-head verification and Git operations.

For main's read-only result review:

```powershell
gh run view 47506973168 --repo azurekiln2333/qflistudio-note --attempt 1
gh run view 47506967350 --repo azurekiln2333/qflistudio-note --attempt 2 --log-failed
gh run list --repo azurekiln2333/qflistudio-note --branch main
gh run list --repo azurekiln2333/qflistudio-note --commit <exact-head-sha>
```

## Pending acceptance and handoff

- [ ] Review a viable general child-ownership/startup census mechanism.
- [ ] Assign and implement the debug native/Kotlin owner slice on main's branch.
- [ ] Pass its actual installed-UID byte/cancel/failure cases on both profiles.
- [ ] Package and execute the real fixed renderer through that same owner.
- [ ] Add the concrete Dart adapter and actual bridge race evidence separately.
- [ ] Prove all three Android product surfaces consume backend HTML, with no
      silent Flutter renderer fallback. UI/presenter work is not in this slice.
- [ ] Pass NOTE-RUNTIME-1 using byte-identical same-ABI product/extension
      backend/runtime members and corpus outputs.
- [ ] Resume standalone Core adoption only after its recorded pause is lifted.
      Keep its accepted delivery distinct from Note adoption.
- [ ] Obtain accepted Next implementation/Next-UID harness/uploader/verifier
      pins, real two-APK execution and implemented A37–A46 owner-boundary cases.
- [ ] Complete independent OHOS ports/Ability and actual input-release/terminal
      evidence. This Android report changes none of those holds.
- [ ] Complete candidate/gate/promotion and signing gates separately.
- [ ] Require all applicable exact-PR-head checks before merge and exact-main
      workflows afterward. Existing runtime failure remains an open receipt.

**Only owned result:**
`.trellis/tasks/12-02-cross-app-toolchains/research/android-transport-next-slice-20261206.md`.
Main owns its review and commit. This worker made no production source edit,
branch change, commit, push, merge, deletion, new pane, subagent or temporary
file/worktree. No local validation, dependency/SDK installation, emulator run or
artifact download was performed. Neither platform gains availability.
