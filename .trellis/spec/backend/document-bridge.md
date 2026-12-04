# Native document bridge

## 1. Scope / Trigger

OHOS/Android and Apple system open-with integration. Dart owns the UI queue;
native bridges own access and delivery readiness. Each platform needs its own
build and provider evidence. Apple must not inherit target acceptance from OHOS.

## 2. Signatures

Channel `qfli_note/documents`: Dart invokes `takePending`; native returns a list of `{uri: String, name: String}` (Dart additionally accepts path/shared-text forms). After readiness native invokes `open` with one document. Dart installs its method handler before bootstrap and attaches navigation after the first ready UI frame.

OHOS exports `attachDocumentChannel`, `detachDocumentChannel`, `queueDocument` and `deliverDocument`. Picker URI read/write uses the existing `qflistudio/platform` channel.

OHOS startup uses `qflistudio/platform.startupProgress` with a finite numeric
`progress` field. EntryAbility clamps it to0..1 and retains it in
`AppStorage.noteStartupProgress`. The native `StartupSplash` reads that retained
value through `StorageLink`, including updates sent before it mounts.

Apple sends `{path: String, name: String}` through the same channel. iOS uses
`DocumentsPlugin.register(with:)`, `handle(_:result:)` and
`detachFromEngine(for:)`. macOS uses `DocumentsBridge.shared.attach(controller:)`,
`deliver(_:)` and `reset()` from the app-owned window lifecycle.

## 3. Contracts

Channel construction does not imply Dart readiness. Queue cold opens and any new Want/Intent until `takePending` atomically drains the older queue and sets ready. Reset readiness at the platform's supported teardown boundary. Dart holds live events arriving during handshake response and delivers them after older queued native events, exactly once in order.

OHOS displays native startup UI through FlutterPage.splashScreenView.
Defer its first Flutter frame before runApp.
Initialize stores through the existing bootstrap progress callback.
Wait for the ready page's framework layout before releasing the frame.
Release in a finally block if initialization fails.
Missing, failed or pending progress-channel replies must not hold startup.
Do not add fixed delays to simulate progress or native subscription readiness.
Reset retained progress for a new ability or engine.
Keep the external-document readiness handshake independent of this transport.

iOS publishes the plugin with `registrar.publish(instance)` so Flutter invokes
`@objc(detachFromEngineForRegistrar:)` through Swift
`detachFromEngine(for:)` when the engine deallocates. Remove the channel handler,
clear readiness/pending and release each successful security-scope start once.
Scope cleanup also runs on deinit and clears its array to avoid double stops.
This callback does not establish hot-restart cleanup or persisted bookmarks.

macOS attaches the document channel in `MainFlutterWindow.awakeFromNib()` before
assigning the controller to the window. The installed SDK starts Dart from
`viewWillAppear`, while Dart attempts its startup handshake only once. A later
Finder-open attachment cannot repair a missed startup handshake. `close()`
resets the bridge before calling `super.close()`: remove the old handler before
dropping the channel and clearing readiness/pending. macOS has no public plugin
detach callback in this SDK. This window-close boundary does not cover arbitrary
engine replacement/shutdown or hot restart. Do not add unsupported superclass
launch/termination calls; this SDK delivers plugin app lifecycle via notifications.

Both Info.plists import `net.daringfireball.markdown`, with Editor/Alternate
document handling, extensions `md`, `markdown`, `mdown`, `mkd`, `mkdn` and MIME
types `text/markdown`, `text/x-markdown`. Keep macOS legacy extensions equal to
the imported UTI list. iOS supports in-place opening without a document browser.
These declarations do not prove system association or IO. Do not register all
text files just because the Dart parser accepts them.

Mask returned grants to actual READ/WRITE flags. Persist only granted modes, independently; capability-check OHOS FolderAuthorization. Activate persisted access before IO. Unsupported persistence must preserve currently valid temporary access; actual IO failure gives actionable reselect/Save As guidance. Do not assume a read-only provider grants writing.

The offline native platform channel rejects `openUrl` and `openAgreement` with
`OFFLINE_ONLY` before reading any argument or invoking a router/system activity.
OHOS keeps `qflistudio/huawei_account` compatibility but rejects `login` with
the same code without constructing Account Kit objects. Remove OHOS INTERNET;
retain FILE_ACCESS_PERSIST and local paste access. Preserve local share/picker/
URI IO and document readiness independently of this refusal.

macOS DebugProfile and Release grant `files.user-selected.read-write` for local
Open/Save selections without adding `network.client`. Preserve the original
DebugProfile incoming-connection and JIT exceptions used by Flutter tooling.
Property-list validation does not establish a macOS build or document-provider
acceptance. Those require a macOS host and actual local IO verification.

## 4. Validation & Error Matrix

| Condition | Required behavior |
|---|---|
| A cold open, B before handshake, C during response | A then B then C, no lost/double delivery |
| Engine detached | Stop direct dispatch and clear readiness |
| iOS engine deallocated | Published plugin detach clears handler/queue/readiness and releases successful scopes once |
| macOS window closes | Reset bridge before `super.close()` without asserting controller destruction |
| macOS initial view appears | Handler already registered before the one-time Dart handshake |
| Apple hot restart/arbitrary engine replacement | Unverified; do not infer coverage from detach/window-close source |
| READ only | Never request/persist invented WRITE grant |
| Persistence unavailable | Keep temporary access; do not fail valid IO solely for this |
| Expired/revoked URI | Actual IO reports failure and reselect guidance |
| Content/file URI has no authorized directory | No assumed sibling-resource access |
| URL/agreement call, including null/local/custom arguments | OFFLINE_ONLY before argument processing; zero router/browser calls |
| OHOS login | OFFLINE_ONLY; zero Account Kit requests |

## 5. Good/Base/Bad Cases

Good: read-only document opens and offers Save As when in-place write fails. Base: no pending documents returns an empty list. Bad: immediate dispatch merely because a MethodChannel exists, or reusing another product's signing profile/bundle identity.

## 6. Tests Required

`test/external_open_test.dart` covers Dart ordering and argv parsing. Compile the actual Android Kotlin and OHOS ArkTS sources; test native queue, detach and permission combinations with an SDK-backed harness. Actual target picker/open/save, process-restart permission persistence and signed install remain separate gates. An unsigned HAP proves packaging only.

Apple tests must invoke the actual handlers through a recording messenger or
registrar. Assert cold A/B queue drain, live C after the handshake, rejected
non-file URLs, repeated teardown, balanced successful scope starts/stops and
fresh-channel readiness. Do not duplicate a queue model or use source regexes
as runtime evidence. Native tests and Swift compilation require an Apple host.
Verify Files/Finder cold/warm delivery, scoped read/write, Save As and embedded
entitlements separately. Metadata parsing and Dart mock tests leave these gates
open. The macOS scheme's four app references and all three RunnerTests TEST_HOST
paths must match `Runner/Configs/AppInfo.xcconfig` product `QFLINote`; test bundle
and target/bundle/signing identities stay unchanged.

`node tool/verify_native_document_bridges.cjs` also runs the actual SDK-transpiled
EntryAbility handler: malformed/local/remote URL refusals, no argument reads,
zero online calls, and retained local share/picker/read/write/lifecycle behavior.
Do not treat SDK transpilation/mocks as an actual OHOS install or URI provider.

`tool/verify_android_offline_bridge.ps1 -CheckNegativeControl` compiles a
byte-identical capture of the production Kotlin handler against the installed
Android/Flutter jars. Freeze source/checker/shim hashes before compilation and
reject input drift afterwards. Use unique class directories so stale product
classes cannot precede the freshly compiled jar. The host-only FlutterActivity
shim skips Android View construction; it must not replace the actual handler.
The negative copy restores online behavior and must fail at the refusal
assertion after successful compilation. A JVM crash or failed negative compile
does not prove that regression. Keep `accepted:false` and `deviceExecuted:false`
even when all host assertions pass.

On Windows invoke the installed Kotlin preloader/compiler through the native
`java.exe` argument array with explicit Kotlin home and stdlib classpath. Batch
forwarding can split the semicolon classpath and report dependency JARs as
Kotlin source files. Hash compiler/preloader inputs along with the actual
handler/helper/shim; a launch failure is not a handler behavior failure.

Compile against the genuine dependencies of the selected Flutter embedding.
Resolve `androidx.lifecycle:lifecycle-common` from its cached POM and include
the actual cached JAR in compilation and both runtime classpaths; hash the POM
and JAR before/after the check. Missing `LifecycleOwner` is a checker dependency
failure, not evidence about handler behavior. Do not replace that supertype with
a stub to obtain a successful compile.

## 7. Wrong vs Correct

Wrong: persist `READ | WRITE` unconditionally. Correct: mask provider-returned flags and persist each granted mode. Wrong: send whenever channel is non-null. Correct: require the Dart-ready handshake and reset it on detach.

Wrong: hide online UI while leaving a callable browser/login handler. Correct:
refuse at the native channel boundary and test that no online side effect ran.

## Cross-app receiver input-release gate

### Scope and signatures

This gate applies to the separate OHOS toolchain receiver, not the existing
document-open queue. At accepted Core S3 `97cad7ed`,
`ReceiverProjectStage.release(): Promise<boolean>` must await actual temporary
input cleanup without cancellation. The receiver host stops the runtime, awaits
release, then attempts the correlated terminal. Unconfirmed cleanup retains
registry and lease ownership. See the immutable identities in
`../../tasks/12-02-cross-app-toolchains/research/core-distribution-receipt.md`.

### Contract and error cases

| Observation | Required outcome |
| --- | --- |
| Initial public Want read succeeds | Establish initial access only |
| FD closed or Ability destroyed | Do not infer input grant release |
| Persisted grant revoked | Do not infer temporary Want grant release |
| Input release returns false or is unconfirmed | Retain failure, registry and lease ownership |
| Output expires after 900000 ms | Apply only to output artifacts |
| Actual input release and correlated terminal are independently observed | Evaluate the remaining platform gates |

### Cases and required assertions

Base case: copied admitted Markdown bytes can be rendered by an internal view
while the receiver profile remains unavailable. Good route evidence must show
an initial successful open, then a denied fresh open on the same still-existing
URI under the same recipient identity, then delivered correlated terminal.
Cover ordinary-app API18/24 as applicable and stop/failure paths. Bad case:
deleting the source file to cause the denied open proves no permission change.

Next owns the SDK/lifecycle receipt or a reviewed amendment that defines who
releases, observes and reports, including lost-terminal handling. Mock host
tests, successful HAP compilation and source synchronization do not establish
these OS observations. Keep the receiver unavailable until adoption.

Wrong: return release=true after FD close and report confirmedStop. Correct:
wait for the adopted actual-release route; retain ownership when unconfirmed.
