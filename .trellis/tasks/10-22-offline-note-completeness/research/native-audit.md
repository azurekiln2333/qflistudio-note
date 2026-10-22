# Research: Native document bridge and OHOS delivery audit

- Query: Audit existing Note open-with/document bridges, profile wiring, offline boundaries, and actual OHOS delivery blockers; identify bounded fixes for the coordinator.
- Scope: mixed; read-only application and shared-core tracing, installed SDK contracts, existing build/test evidence, and official OpenHarmony documentation. Only this research file was written.
- Date: 2026-10-22
- Task: `.trellis/tasks/10-22-offline-note-completeness`

## Findings

### Current evidence and boundaries

- Read the user's attachment, `.trellis/workflow.md`, task `prd.md`, `design.md`, `implement.md`, and relevant specs before tracing code. Research-role context isolation means `implement.jsonl` and `check.jsonl` were intentionally not loaded.
- The inherited baseline log `build/offline-note/baseline-test.log` ends with 66 passing tests. It covers Dart argument parsing, queued/native method messages using mocks, local encoding round trips, NoteStore persistence, renderer/editor widgets, and profile assertions. It does not execute ArkTS, Android Kotlin, Apple delegates, real picker providers, persisted URI grants, or actual external-open events.
- Read-only `hdc list targets` using `<local-machine-path>/Huawei/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe` returned `[Empty]` during this audit. Device acceptance is open.
- Other agents are actively changing application/shared-core files. Line references below describe the inspected snapshot and must be checked again at integration.

### P1: Actual OHOS build reaches packaging and fails signing

- `build/offline-note/ohos-build.log:50` records `CompileArkTS` success; line 53 records `PackageHap` success. Lines 953-965 record `SignHap` failure `00303107 Configuration Error`, invalid `storeFile` in the app build profile.
- `ohos/build-profile.json5:22,25,27` refer to a Note certificate/profile/keystore triplet with basename `<private-signing-basename>`. `Test-Path` on the configured `.p12` returned false. Do not publish or copy signing passwords into task artifacts.
- The output directory contains `ohos/entry/build/default/outputs/default/entry-default-unsigned.hap` (120419796 bytes at audit time). This proves packaging, not installable signed delivery.
- Read-only extraction of `bundle-name` from the six installed `.p7b` files found profiles for `com.azurekiln.qfli.java`, `.script`, `.dartwing`, `.go`, `com.azurekiln.cloudterminal`, and `.cpp`. Each has an accompanying `.p12` and `.cer`; none is for `com.azurekiln.qfli.note`. Pointing at one of these other product profiles cannot correctly sign Note. Restore or regenerate a profile for the Note bundle and matching certificate/key material; preserve the Note bundle identity.
- `ohos/local.properties` selects `<flutter-ohos-sdk>` and the DevEco SDK. Installed `sdk/default/sdk-pkg.json` reports HarmonyOS 26.0.0/API 26, version 26.0.0.105. `ohos/build-profile.json5:36-38` configures compatible API18 and target API24. The existing build compiled against this installed SDK successfully.
- Nonfatal compiler warnings include legacy picker/fs imports and `EntryAbility.ets:40` phone unavailability for the startup background-color path. That path is inside `try/catch`; it is not the signing failure.

### P1: Direct tools are not yet connected to the direct tab hook

- `lib/main.dart:26-45` correctly sets `id:note`, `isOffline:true`, Markdown templates, `documentToolBuilder`, and Markdown entry files before bootstrap (`main.dart:60`).
- However `lib/main.dart:37` only sets `toolsPageBuilder:_notesHub`.
- Shared `../qfli_studio_core/lib/pages/home_page.dart:229-244` constructs `FunctionsTab` with `profile.toolsTabBuilder`; the old `toolsPageBuilder` is used only through `ContentToolsPage` after a launcher tap.
- Shared `../qfli_studio_core/lib/pages/quick_tools_page.dart:33-50` renders direct tools only when `toolsTabBuilder` exists. Its fallback lines 53-85 still creates the old dedicated tool section and secondary route.
- Bounded integration fix: set the already-supported `toolsTabBuilder` in `noteProfile` to the Note direct tool view. Check whether `NoteHubPage` should expose its body without nesting a second Scaffold/AppBar, then run the actual home functions-tab widget at narrow width and large text. Merely rendering `NoteHubPage` in isolation does not prove direct-tab acceptance.

### P1: OHOS recent URI access is temporary but persisted as reusable

- `ohos/entry/src/main/ets/entryability/PickerBridge.ets:75-77` returns picker URIs immediately; lines 93-95 do the same for saving.
- `PickerBridge.ets:110-128` opens URIs with `fs.open` for each read/write but does not restore persistent grants. There is no `fileShare.persistPermission` or `activatePermission` call in the product.
- `ohos/entry/src/main/module.json5` does not request `ohos.permission.FILE_ACCESS_PERSIST`.
- `lib/document/note_store.dart` serializes URI documents in the same recent list as local paths; `lib/workspace/note_hub_page.dart:65-73` reopens such entries without a fresh picker. The native bridge's own comment (`DocumentBridge.ets:5`) acknowledges temporary URI permissions.
- Official OpenHarmony guidance explicitly describes this exact document-editor history case: picker grants disappear on app/device restart; applications wanting historical reopening must persist permitted grants and reactivate them on subsequent starts. Check `canIUse('SystemCapability.FileManagement.AppFileService.FolderAuthorization')` before using that capability. Persist only actually granted modes; offer a clear reselect action if the provider/device cannot persist.
- Installed primary SDK declarations `@ohos.fileshare.d.ts:215-261` expose `persistPermission` and `activatePermission`, require `FILE_ACCESS_PERSIST`, and report unsupported capability as error 801. `toolchains/lib/PermissionDefinitions.json` marks the permission normal/system_grant. This is a permission-lifecycle fix, not a request for broad filesystem access.
- Bounded fix surface: `PickerBridge.ets`, `DocumentBridge.ets` as needed for incoming grants, `module.json5`, and typed document/recent metadata only if the UI needs to distinguish reopening capability. Preserve initially readable documents when persistence is unavailable. Device proof: pick/save a document, edit it, force-stop/relaunch, open from history, read/save again; repeat with read-only or denied grants and verify useful reselect handling.

### P1/P2: Android persists modes it was not necessarily granted

- `android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt:228-234` calls `takePersistableUriPermission` with hardcoded READ|WRITE for open/save, rather than intersecting with `data.flags`. A provider granting read only cannot satisfy the WRITE request; the call throws SecurityException, swallowed by the catch, so even the available read grant is not persisted.
- Contrast the same file's external-intent path `documentFor` at lines 87-94, which correctly masks `intent.flags` to READ/WRITE before attempting persistence.
- Bounded fix: use `data.flags and (READ|WRITE)` for picker results and persist only those modes (prefer a helper reused by both call sites); do not claim a read-only URI is writable. Persisted read-only documents should retain access after process death and offer Save As for edits.
- Native Android compilation was not run by this research role. Kotlin package `com.azurekiln.qfli.note` matches the current Gradle namespace/applicationId despite the historical source directory name containing `com/example/qflistudio/c`.

### P2: Native open delivery has no Dart-ready handshake

- Dart installs the `qfli_note/documents` method handler in `ExternalOpenService.install` (`lib/document/external_open.dart:48-58`) and requests `takePending` only after bootstrap (`main.dart:77-82`, `external_open.dart:71-89`). Once installed, Dart correctly queues events until a UI handler attaches.
- OHOS `DocumentBridge.ets:62-69` sends immediately whenever the native channel exists. The channel is created during engine configuration (`EntryAbility.ets:54-58`), before Dart main necessarily installs its handler. A second `onNewWant` in that interval is dropped rather than queued.
- Android `MainActivity.kt:40-41` and macOS `AppDelegate.swift:26-29` use the same native-channel-exists condition. Android and Apple native channels similarly precede the Dart handler. iOS `accept(...notify:true)` at `AppDelegate.swift:55-58` has the same issue for events during initialization; its scene cold-start path separately queues correctly.
- Bounded fix: mark native delivery ready only when Dart calls `takePending`, queue incoming documents until then, and reset on engine teardown. `takePending` must atomically mark ready and drain pending documents. Native channel construction alone is not readiness.
- Required behavioral proof: deliver cold-start document A, inject another open B after native channel creation but before Dart handshake, then handshake; both arrive exactly once in order. Test post-handshake C too. Existing mocked Dart tests do not simulate this native gap.

### P2: HTML export omits the existing local-resource base argument

- `lib/markdown/md_export.dart:101-109` accepts `baseDirectory` and passes it into the image sanitizer; `md_resource_policy.dart:220-230` can turn relative local images into absolute local file URIs.
- `lib/workspace/workspace_actions.dart:219-225` calls `renderDocument` without that argument. Saving HTML in a different directory keeps relative image srcs pointing into the export folder, so local images fail even though the editor had a known document directory.
- Bounded fix: pass `baseDirectory:baseDirectory` in the workspace export call; recheck copy-HTML/tool export callers for their actual source base. For browser preview, use the existing base argument consistently instead of relying only on post-render `<base>` injection.
- Proof: open a path-based Markdown document with sibling local PNG, export HTML to another folder, assert exported source resolves to the original PNG and inspect rendered output. Keep remote URLs blocked.

### Other platform limitations that acceptance must record

- Relative images/Markdown links have no base for URI-backed external documents: `DocumentLocation.directory` at `note_document.dart:50-51` intentionally returns null for URIs, `MarkdownWorkspace.baseDirectory` at `markdown_workspace.dart:110-113` passes that through, and preview reads only `FileImage`/local filesystem paths (`md_preview_widgets.dart:8-21`). Thus an OHOS `file://docs/.../note.md` or Android content URI can render the Markdown text but not sibling `images/x.png` by the current path resolver. File URI grants also do not automatically grant siblings. Local-resource acceptance cannot be claimed globally from path-based tests. Supporting this needs an authorized directory/resource bridge or explicit image import; do not strip URI strings into paths and assume permissions.
- iOS fallback Save As (`note_document.dart:224-234`) saves into the app Documents directory and claims Files exposure, but `ios/Runner/Info.plist` lacks `UIFileSharingEnabled`. Add that key if Files app access is intended, alongside existing `LSSupportsOpeningDocumentsInPlace`. A newly saved document should be visible under On My iPhone and reopen correctly.
- iOS external files are held with security-scoped URLs only for the current process (`ios/Runner/AppDelegate.swift:51-59,84-86`); NoteStore records raw paths only. Reopening external documents after restart needs a persistent bookmark or explicit reselect flow. macOS has no stored bookmarks either. No Apple host/device execution was available in this audit.
- Windows runner passes `GetCommandLineArguments()` to Dart (`windows/runner/main.cpp:22-25`), and Linux forwards argv without argv[0] (`linux/runner/my_application.cc:85-88`). Dart normalizes existing paths and file URIs. Existing tests cover paths with spaces and file URIs. Linux uses `G_APPLICATION_NON_UNIQUE` intentionally, so opening another file creates another process/window; no single-instance reuse is promised.

### Offline boundary audit

- Note profile `isOffline:true` implies `offlineOnly:true` in the shared constructor. Shared homepage filters cloud projects and skips auth-driven activity refresh for offline products; AppBootstrap's AuthStore load is local JSON, not an HTTP fetch.
- Active Note preview uses local/data resource policy and no network image provider. Current workspace navigation rejects remote/custom schemes before invoking any system URL action (`workspace_actions.dart:130-150,176-186`). An offline worker owns this implementation; final tests must cover its integrated state.
- OHOS still contains account login, agreement WebView, generic `openUrl` bridge handlers and INTERNET permission. The normal offline UI currently hides those account flows, so their mere presence is not evidence of a reached network request. Product pruning could remove these unused capabilities, but do not report network execution without tracing a reachable UI/runtime path.
- Generic shared HTML execution starts a loopback static server and opens the browser (`runner_service.dart:144-148`). This is local functionality; its ability to render arbitrary user HTML needs separate resource policy review if exposed as an offline product feature. Markdown fenced languages are display/highlight content, not executable runtimes.

## Files Found

| Path | Role |
| --- | --- |
| `lib/main.dart` | Note profile installation, bootstrap, external-open navigation |
| `lib/document/note_document.dart` | Document identity, encoding-aware IO, native/Desktop picker/save dispatch |
| `lib/document/external_open.dart` | argv parsing, Dart native-method receiver and pending drain |
| `lib/document/note_store.dart` | Persistent recent URIs/paths and editor preferences |
| `lib/document/file_association.dart` | Windows per-user registrations and Linux desktop MIME associations |
| `lib/workspace/note_hub_page.dart` | Current direct tool implementation and recent-open action |
| `lib/workspace/workspace_actions.dart` | Document save/export and local-link navigation |
| `lib/markdown/md_export.dart`, `md_resource_policy.dart`, `md_preview_widgets.dart` | Shared preview/export resource behavior |
| `ohos/entry/src/main/ets/entryability/{EntryAbility,DocumentBridge,PickerBridge}.ets` | OHOS lifecycle, open handoff and URI picker/read/write |
| `ohos/entry/src/main/module.json5` | File intents, permissions and ability metadata |
| `ohos/build-profile.json5`, `ohos/local.properties` | Actual SDK/signing configuration |
| `android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt` | Android intent handoff, picker/grant and content resolver IO |
| `android/app/src/main/AndroidManifest.xml` | Android Markdown view/edit/share declarations |
| `macos/Runner/{AppDelegate.swift,Info.plist}` | Finder documents and Markdown type registration |
| `ios/Runner/{AppDelegate.swift,Info.plist}` | Scene/application file URLs, security scopes, document declarations |
| `windows/runner/{main.cpp,utils.cpp}`, `linux/runner/my_application.cc` | argv to Dart entry point |
| `test/{external_open_test,note_app_test}.dart` | Current host/mocked bridge and profile assertions |
| `build/offline-note/{baseline-test,ohos-build}.log` | Existing authoritative validation output inspected read-only |

## External References

- Official OpenHarmony guide: `https://raw.githubusercontent.com/openharmony/docs/master/zh-cn/application-dev/file-management/file-persistPermission.md` (retrieved 2026-10-22). Temporary grant lifecycle, capability detection, persistent permission and reactivation behavior.
- Official installed API26 declarations: `<local-machine-path>/Huawei/DevEco Studio/sdk/default/openharmony/ets/api/@ohos.fileshare.d.ts`, `@ohos.file.picker.d.ts`, `@ohos.file.fs.d.ts`, `@ohos.data.uniformTypeDescriptor.d.ts`. `general.markdown` is valid (`uniformTypeDescriptor:339`); context-bound DocumentViewPicker construction and fs APIs used here exist.
- Installed Flutter OHOS StandardMessageCodec, under `ohos/oh_modules/.ohpm/@ohos+flutter_ohos@edtpnjcmw5l0apfumunwtejisxjatpeccqtbl8fxk18=/oh_modules/@ohos/flutter_ohos/src/main/ets/plugin/common/StandardMessageCodec.ets:297-302,349-350`, copies decoded byte arrays into fresh buffers. A proposed concern about `bytes.buffer` including method-message prefix bytes is disproven for the currently installed codec; do not file that as a defect.

## Related Specs

- `.trellis/spec/frontend/offline-note-contract.md`: keep Note entirely offline; local resources useful; declare host/device evidence separately; preserve editing selection/composition.
- `.trellis/spec/guides/cross-layer-thinking-guide.md`: trace complete API/URI/permission data flow and verify interface contracts.
- `.trellis/spec/guides/index.md`: substantiate each proposed issue against actual sources.
- Frontend/backend indexes and backend error-handling guide are mostly unfilled scaffolds; they supply no extra native-file permission contract.

## Caveats / Not Found

- No product, shared-core, platform configuration, git state, signing materials, or sibling repositories were modified by this research task. No commits or pushes were attempted.
- No native/device execution was possible with the current empty OHOS target list. Build packaging does not prove picker/open/save correctness or all examples on device.
- Signed HAP delivery remains blocked on matching Note signing materials; unsigned HAP is available as compile/package evidence.
- The native readiness race, Android read-only-provider scenario, and Apple persistence limitations follow directly from source/API lifecycle, but are not device-reproduced results; final validation must state that distinction.
- Search/browse tooling returned no usable web result content; the official OpenHarmony primary guide was retrieved directly with read-only HTTP. Android platform grant behavior should additionally be validated against a real read-only DocumentsProvider during native testing.
