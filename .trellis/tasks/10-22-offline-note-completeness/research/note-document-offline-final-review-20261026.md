# Offline document open/save: independent source review

Date: 2026-10-26. Reviewer: source-review only. Tests were **not run** (no Dart/Flutter/SDK/build/device execution).

## Scope and exact hashes (SHA-256)

| file | SHA-256 |
| --- | --- |
| `lib/document/external_open.dart` | `DC30EE7DF1F9FCBF0B74FB0D97498B7D926B36CE4D5C788B7B2BFC5C3807A9BF` |
| `lib/document/note_document.dart` | `2CA8C5F47147B784BDBC3F62509A7C0BE63F2C6EC1D3A2485EA9F28AEAACD2D7` |
| `test/external_open_test.dart` | `DAF729A9B6369641CDEECF2D48DBB297B670E49B2C013D30FEA1E4EE87C055A5` |
| `test/note_document_offline_test.dart` | `5F976AA77585EE5A5141F2BD4532ED962ABB04233944C74F9831ABA8F3929579` |

Supporting files read (not owned, unmodified): `lib/markdown/md_resource_policy.dart`, `lib/document/note_store.dart`, `lib/workspace/note_hub_page.dart`, `lib/workspace/workspace_actions.dart`, `lib/workspace/workspace_dialogs.dart`, `lib/markdown/md_preview_widgets.dart`, `android/.../MainActivity.kt`, `ohos/.../DocumentBridge.ets`, `ohos/.../PickerBridge.ets`, `ios/Runner/AppDelegate.swift`, `macos/Runner/AppDelegate.swift`, `../qfli_studio_core/lib/services/app_paths.dart`, Dart SDK `lib/io/overrides.dart`, `lib/io/file.dart`, `lib/io/file_system_entity.dart`, `lib/core/uri.dart`.

Git state: `external_open.dart`, `note_document.dart`, `external_open_test.dart` modified; `note_document_offline_test.dart` untracked.

## Verdict

The guard ordering inside the four reviewed files is correct: every remote/UNC/network rejection happens **before** any filesystem probe or channel call, on every platform branch. The negative tests are real (they fail on HEAD) and do assert zero probes and zero channel calls. Local path IO, provider URIs, and the mobile routes are preserved.

Two concrete defects remain, one of them outside the reviewed files but on the documented-open path, and it violates exactly the ordering property under review.

## Defect 1 (Medium): recent-file probe bypasses the guard

`lib/workspace/note_hub_page.dart:97`

```dart
if (location.isPath && !File(location.path!).existsSync()) {
```

`_openRecent` probes `location.path` directly instead of going through `NoteDocumentIO`. The path is not validated anywhere upstream:

- `recent.location` comes from `NoteStore` (`lib/document/note_store.dart:83` `jsonDecode`, `:91` `DocumentLocation.fromJson`).
- `DocumentLocation.fromJson` accepts any non-empty `path` with no validation (`lib/document/note_document.dart:73`).
- The store is a plain app-writable JSON file (`qfli_note.json`, `note_store.dart:71-74`).

So a `\\server\share\a.md` or `//server/share/a.md` entry in that file is probed over the network before any `NoteDocumentIO` guard runs. A `DocumentLocation.path` holding a UNC value is also constructible from the string form of native `open` payloads (`note_document.dart:84`, `raw.contains('://')` is false for `\\server\share\a.md`).

Minimal fix: reject before probing.

```dart
if (location.isPath &&
    (!NoteDocumentIO.isLocalFilePath(location.path!) || !File(location.path!).existsSync())) {
```

This keeps the existing "file is gone, drop it" behaviour and adds the ordering guarantee. `isLocalFilePath` needs to be reachable at this callsite (it is static and public).

Note: this is the only unguarded `File(...)` on a document-derived path. The other `File(...)` uses in `lib` operate on workspace, picker, app-data, or policy-resolved paths (`workspace_actions.dart:173/187/279`, `workspace_dialogs.dart:123`, `note_document.dart:323`, `md_preview_widgets.dart:19`, `file_association.dart`), not on an opened document location.

## Defect 2 (Low, Windows only): a `localhost` file URI converts to a UNC path

`lib/document/note_document.dart:166-169` deliberately allows the `localhost` host, then calls `parsed.toFilePath()`:

```dart
if (parsed.host.isNotEmpty && parsed.host.toLowerCase() != 'localhost') return null;
return parsed.toFilePath();
```

Dart applies Windows semantics on Windows: a non-empty host is emitted as a UNC prefix (`Dart SDK lib/core/uri.dart:3477-3484` `_toWindowsFilePath`; documented at `uri.dart:703`, `Uri.parse("file://server/share/file") // \\server\share\file`). So `file://localhost/C:/notes/a.md` becomes `\\localhost\C:\notes\a.md`.

Two consequences:

1. `ExternalOpenService.parseArguments` drops a legitimate local file URI. The converted path fails `isLocalFilePath` (probe `//localhost/c:/notes/a.md` starts with `//`, so `MarkdownResourcePolicy.classify` returns `protocolRelative`), and `external_open.dart:34` `continue`s. The document silently does not open.
2. `_readUri`'s desktop branch trusts `fileUriToLocalPath` without re-checking the result (`note_document.dart:219-224`):

```dart
final path = fileUriToLocalPath(uri);
if (path == null) { throw FileSystemException(...); }
return File(path).readAsBytes();
```

so that line is read as a UNC share. Host is restricted to `localhost` or empty, so this is not remote-network reach. It still contradicts the stated invariant that UNC is not a local file, and it disagrees with `MarkdownResourcePolicy.resolveLocalPath`, which solves the same problem by dropping the loopback host first (`md_resource_policy.dart`: `uri.host.isEmpty ? uri : uri.replace(host: '')` before `toFilePath`).

Minimal fix: mirror the policy in `fileUriToLocalPath`.

```dart
final normalized = parsed.host.isEmpty ? parsed : parsed.replace(host: '');
return normalized.toFilePath();
```

Severity is low: it needs a `file://localhost/...` argument or payload, and macOS/iOS send real paths, Windows/Linux use argv. It is worth fixing because the two file-URI-to-path converters in the codebase must not disagree.

## Verified correct (evidence)

### 1. Rejection precedes all IO and channel calls, on all branches

| call | rejection | first probe or channel call |
| --- | --- | --- |
| `parseArguments` | `:34` `isLocalFilePath` | `:36` `File(path).existsSync()` |
| `read` (path) | `:205` | `:208` `File(path).readAsBytes()` |
| `read` (`file:` on desktop) | `:219-222` | `:224` `File(path).readAsBytes()` |
| `read` (URI, incl. non-desktop) | `:227` | `:230` `invokeMethod('readUri')` |
| `write` (path) | `:243` | `:246` `File(path)`, `:247` `parent.create` |
| `write` (URI) | `:262` | `:265` `invokeMethod('writeUri')` |
| `saveBytesAs` (path) | `:337` | `:340` write |
| `saveBytesAs` (URI) | `:344` | `:347` `invokeMethod('writeUri')` |

`read` returns early for `isShared` (no file). `write` computes bytes before the guard (pure CPU, no IO). `DocumentLocation.fromPlatform`'s desktop `file://` conversion (`:92`) uses `fileUriToLocalPath` and returns `null` for remote hosts, so no path is fabricated. `isLocalFilePath`, `isAllowedDocumentUri`, `fileUriToLocalPath`, `_probe`, `_startsWith`, `_isDocumentProvider`, `_hasUriScheme` are all pure (no IO, no channel).

### 2. Negative tests observe zero IO and zero channel calls

`test/note_document_offline_test.dart` `expectNoProbeNoChannel` runs the body under `IOOverrides.runZoned(createFile:, createDirectory:)` with `trap: true`. Two properties make it sound:

- The probe path is recorded **before** the trap throws, so a caller that swallows the error in `try { } catch (_) {}` (which `parseArguments` does) still fails the `probes isEmpty` assertion.
- `File(path)` is a factory that delegates to `IOOverrides.createFile` (`Dart SDK lib/io/file.dart:201-206`), so every probe in the reviewed code originates at that interception point: `existsSync`, `readAsBytes`, `writeAsBytes`, and `file.parent.create` all need a `File`/`Directory` object first.

Channel calls are counted through a mocked `qflistudio/platform`, and `qfli_note/documents` is not used by these paths.

### 3. The negative tests would fail on HEAD

HEAD versions, from `git diff`:

- `read`: `File(location.path!).readAsBytes()` with no check.
- `_readUri`: `if (uri.startsWith('file://') && AppPaths.isDesktop) return File(Uri.parse(uri).toFilePath()).readAsBytes();` then an unconditional `writeUri`/`readUri` channel call.
- `write` / `saveBytesAs`: unconditional `writeUri`.
- `parseArguments`: `File(path).existsSync()` for every argument after a `file://` conversion, including `//server/...`, `http://server/a.md`, and `file://server/share/a.md` (which converts to `\\server\share\a.md`).
- `fromPlatform`: `DocumentLocation.path(Uri.parse(uri).toFilePath())` with no host check.

Each of those produces a recorded probe or a recorded channel call, so `probes isEmpty` / `calls isEmpty` fail.

### 4. Real local IO still happens

`isLocalFilePath` accepts absolute, relative, and `C:\` forms (test covers `p.join(temp.path,'a.md')`, `/tmp/a.md`, `C:\notes\a.md`, `notes/a.md`). The positive tests assert a real round trip and assert `probes isNotEmpty`, which also proves the counter observes real probes rather than being vacuously empty.

### 5. URI write and export are guarded

`write` and `saveBytesAs` both call `isAllowedDocumentUri` before `writeUri`. Export goes through `saveBytesAs` (`workspace_actions.dart:248`). Export image `src` goes through `MarkdownResourcePolicy.exportImageSource`, which returns `null` for remote, protocol-relative, and unsupported schemes.

### 6. No mobile regression (checked against the native contract)

- **Android**: `MainActivity.kt:174-189` implements `readUri`/`writeUri` with `contentResolver.openInputStream`/`openOutputStream`, and `documentFor` (`:98-101`) sends `{uri, name}` with `uri.toString()`. The channel accepts `content://` and a local `file://`, which is exactly the ContentResolver contract.
- **OHOS**: `DocumentBridge.ets` `describe()` accepts only URIs starting with `file://`; `PickerBridge.ets:155-176` `readUri`/`writeUri` use `fs.open` after `activatePermission`, with permissions persisted by `persistDocumentPermission`. Dart accepts `file://docs/…` through `_isDocumentProvider` because OHOS is non-desktop, and non-file, remote, and UNC forms are rejected before the channel.
- **iOS**: `AppDelegate.swift` sends `{path, name}` built from `url.path`, and the plugin implements only `takePending`. There is no `qflistudio/platform` handler on iOS. Because documents arrive as real paths, the guarded path route is used and the security scope is opened natively. iOS never needed `readUri`, so routing changes cannot break it.
- **macOS**: sends `{path, name}` from `url.path` for `url.isFileURL` only, same path route.
- A `file://docs/…` URI on desktop is rejected by design (provider hosts are not desktop routes).

## Limits of this review

- All tests are **UNRUN**. No claim here is a test result.
- `saveBytesAs`'s URI guard is **untested**. On desktop `pickSave` always returns a path, so the URI branch is unreachable; on mobile reaching it needs the native picker. The guard is correct by inspection only.
- The probe counter intercepts `File`/`Directory` construction only. `FileSystemEntity.typeSync` / `statSync` / `isLink` call the VM directly and do not consult `IOOverrides` (`Dart SDK lib/io/file_system_entity.dart:722-723`), so a future static probe would be invisible to the "zero IO" assertions. The current code does not use one on a document path.
- `_hasUriScheme` treats a single-letter scheme as a URI only when `parsed.path` is empty, so `c:` alone is classed as a URI (harmless).
- `isAllowedDocumentUri` prefix-matches the percent-decoded, lowercased probe, so `content%3A//x` is accepted and then fails inside the native `Uri.parse`. This is a false accept with no network reach.
- `ExternalOpenService.resetForTest` clears `_pending` and `_handler` but not `_installed`, so the singleton's channel handler is registered once per isolate. Tests are unaffected because each test installs a mock handler for the same channel. Pre-existing, outside this change.
