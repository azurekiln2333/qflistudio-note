# Remaining Dirty Native Paths: Scope Audit (2026-10-26)

Method: `git status`/`git diff` on ios, macos, ohos, windows plus the current bridge
spec (`.trellis/spec/backend/document-bridge.md`, clean at HEAD). No SDK, compiler,
build, node, java or device commands. **Source review only; source leads are not
runtime proof.** No native or shared-core files modified or staged.

Signing values in `ohos/build-profile.json5` were never printed; that file was handled
by hash/stat and by value-change booleans only.

## 1. Classification

**Offline-task fixes (in scope, plausibly committable):**

| Path | Change |
| --- | --- |
| `ios/Runner/AppDelegate.swift` (+71) | `DocumentsPlugin`: channel `qfli_note/documents`, `takePending`, security-scoped access, AppDelegate + SceneDelegate paths |
| `ios/Runner/Info.plist` (+44) | `CFBundleDocumentTypes`, `UTImportedTypeDeclarations` (markdown), `LSSupportsOpeningDocumentsInPlace` |
| `macos/Runner/AppDelegate.swift` (+38) | documents channel, `pendingDocuments` queue, `takePending` |
| `macos/Runner/Info.plist` (+49) | document types + imported UTI |
| `macos/Runner/{DebugProfile,Release}.entitlements` (+4 each) | `files.user-selected.read-write` (needed for Finder open under sandbox) |

These match spec section 2: native returns `{uri,name}`; "Dart additionally accepts
path/shared-text forms". The `{path,name}` shape is spec-sanctioned and covered by
`test/external_open_test.dart:44`.

**Unrelated WIP (exclude from an offline commit):**

- `ohos/.../EntryAbility.ets` (+17): the comment change is cosmetic, but it adds an
  `openAgreement` → `router.pushUrl('pages/AgreementReader')` draft at :79-88.
- `ohos/.../main_pages.json` (+1): registers `pages/AgreementReader`, companion to that draft.
- `ohos/entry/src/main/ets/pages/AgreementReader.ets` (untracked, dated 9/27): the draft page.
- `ohos/build-profile.json5`: all five signing values changed (`certpath`, `keyPassword`,
  `profile`, `storeFile`, `storePassword`; lengths unchanged, values differ). Local
  signing material. **Must not be committed.**
- `windows/runner/Runner.rc` (+8/-4): metadata rename `qfli_c` → `QFLINote`/`qfli_note`.
  This now matches `windows/CMakeLists.txt:7 BINARY_NAME "qfli_note"`, so it is a real
  correctness fix, but it is unrelated to offline behavior and out of spec scope.

## 2. Concrete offline defects and risks

- **D1 (defect, fix before commit).** `EntryAbility.ets:75-77` returns `OFFLINE_ONLY` for
  both `openAgreement` and `openUrl`, so the added branch at :79-88 is unreachable dead
  code. Spec section 3 requires "OFFLINE_ONLY before reading any argument or invoking a
  router/system activity" and section 7 calls a retained callable online handler wrong.
  Dead code still contradicts "zero router calls". Remove :79-88 and the `router` import
  (:11) before committing OHOS.
- **D2 (policy conflict).** `com.apple.security.network.client` was added to **both**
  macOS entitlements. Nothing in the document-open path needs it, and the product is
  documented as offline (spec: "Remove OHOS INTERNET; retain FILE_ACCESS_PERSIST").
  Granting outbound network in Release silently widens capability. Drop it from Release,
  or record an explicit reason.
- **D3 (fragility).** `macos/Runner/AppDelegate.swift` `attachDocumentsChannel()` is
  single-shot: if `mainFlutterWindow?.contentViewController` is not yet a
  `FlutterViewController` at `applicationDidFinishLaunching`, `documentsChannel` stays nil
  forever and `takePending` is never registered. The storyboard path
  (`MainFlutterWindow.awakeFromNib` sets `contentViewController`) makes this likely fine,
  and pending documents are still queued — but there is no retry and no fallback.
- **D4 (minor).** iOS `pending` is unbounded if Dart never calls `takePending`. Same shape
  as Android, so consistent rather than novel.
- Not defects: `windows/runner/Runner.rc` `OriginalFilename`/`InternalName` now equal the
  actual `qfli_note.exe`; iOS deployment target is 13.0, so the unconditional
  `FlutterSceneLifeCycleDelegate` conformance compiles.

## 3. Existing evidence, and what it does not cover

- **OHOS:** `node tool/verify_native_document_bridges.cjs` transpiles and runs the actual
  `EntryAbility` handler; it asserts `OFFLINE_ONLY` before URL/account actions, zero
  router/startAbility/auth calls, and no INTERNET permission. It covers the **tracked**
  file. It would not detect the dead router branch added in the working copy, because the
  :75 guard still returns first.
- **Android:** C599, 23/23 assertions plus restored-online negative control, recorded in
  `build/note-android-offline/result.json` (gitignored; `deviceExecuted:false`).
- **Dart:** `test/external_open_test.dart` covers ordering, argv parsing, and both `{uri}`
  and `{path}` forms.
- **No host gate exists for iOS, macOS or Windows.** Swift/AppKit cannot compile on this
  host. These five hunks are source-review-only and must not be presented as verified.

## 4. Gates required before commit

1. Remove the dead `openAgreement` router branch (D1) and the `router` import.
2. Re-run `node tool/verify_native_document_bridges.cjs` on the resulting `EntryAbility.ets`
   and require PASS; the current PASS was obtained before this dirty copy.
3. Resolve D2: drop `network.client` from `Release.entitlements`, or get explicit sign-off.
4. Keep `ohos/build-profile.json5` out of the commit entirely (signing material). Restore
   it or stage only non-signing hunks; do not commit changed credentials or paths.
5. Split the commit: offline document bridge (iOS/macOS) separate from the Windows
   metadata rename and separate from the OHOS agreement-reader WIP.
6. State the limits in the commit/acceptance record: iOS/macOS/Windows are
   source-reviewed only; no device, picker, persisted-grant or signed-install proof.

Do not stage the untracked `AgreementReader.ets`, `main_pages.json` addition, or the
generated registrant files as part of the offline fix.
