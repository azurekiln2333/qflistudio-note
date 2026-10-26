# Note document/recent offline follow-up — independent review (2026-10-26)

Read-only source review. No source edit, no Dart/Flutter/SDK/build/device/core command, no
commit. **Tests are UNRUN.** Every statement below comes from tracing current bytes on disk, not
from the Pi2 report.

## 1. Reviewed hashes (computed by this review)

| File | SHA256 |
| --- | --- |
| `lib/document/note_document.dart` | `738ffb966a7c121938b63bf2bbf3b0d40d846fc77a57c8b330d11964a763e442` |
| `lib/workspace/note_hub_page.dart` | `d4e34a08018339bcd8ee123507b02245def8e0887efa3945a64818521893c78b` |
| `test/note_document_offline_test.dart` | `d840668b044330e46b69833a77dfce7822a37a848e8cb3d44dbd31d7717786ac` |
| `test/note_recent_offline_test.dart` | `c205c892a1f5a5f266f75a96cdb3884795f3918e47932709b126bd7d2400aace` |
| `lib/document/external_open.dart` | `dc30ee7df1f9fcbf0b74fb0d97498b7d926b36ce4d5c788b7b2bfc5c3807a9bf` |
| `test/external_open_test.dart` | `daf729a9b6369641cdeecf2d48dbb297b670e49b2c013d30fea1e4ee87c055a5` |
| `lib/document/note_store.dart` (reference, unmodified) | `ad308e74a352e21dad6dd9f298d5652779778e8b52c233df83dc0593b227aa38` |

The four follow-up hashes match the table in `note-document-offline-followup-20261026.md`, and
independently match `note-offline-boundary-current-20261026.md` section 5.3.

## 2. Guard before probe — confirmed

`note_hub_page.dart:95-110`, `_openRecent`:

```dart
if (location.isPath) {
  final path = location.path!;
  if (!NoteDocumentIO.isLocalFilePath(path)) { _snack('已移除网络位置的条目'); await store.remove(location); return; }
  if (!File(path).existsSync()) { _snack('文件已不存在，已从列表移除'); await store.remove(location); return; }
}
```

`File(path)` is constructed only after the locality test returns true, so a UNC recent entry never
reaches a filesystem call. The predicate itself is probe-free: `isLocalFilePath`
(`note_document.dart:135-141`) calls `_hasUriScheme` and `MarkdownResourcePolicy.classify`, both
pure string work. `_probe` (`:177-178`) is `DocumentLocation._tryDecode` plus slash replacement and
lowercasing. No `File`/`Directory` is touched.

Reachability of `classify` for the network shapes (`md_resource_policy.dart`): a leading `//` or a
leading `\` returns `protocolRelative` before any scheme test, so `\\server\share\a.md`,
`//server/share/a.md` and `\host\share` all fail closed and never become `localFile`.

`external_open.dart:30-38` (`parseArguments`) has the same ordering: `fileUriToLocalPath(arg) ?? arg`,
then `if (!isLocalFilePath(path)) continue;`, and only then `File(path).existsSync()` inside a
`try`. A UNC argument therefore never constructs a `File`.

## 3. Loopback normalization, with userinfo and port rejected

`note_document.dart:153-173`, `fileUriToLocalPath`, order of gates: `_probe` prefix, then
`classify == localFile`, then scheme, then the explicit host test, then
`parsed.replace(host: '')` and `toFilePath()`.

The SDK behaviour the fix depends on is confirmed at
`<flutter-ohos-sdk>/bin/cache/dart-sdk/lib/core/uri.dart:3464-3482`
(`_toWindowsFilePath`): the host is prefixed only when non-empty —

```dart
if (uri.hasAuthority) { var host = uri.host; if (host.isNotEmpty) { result.write(r"\"); result.write(host); result.write(r"\"); } }
```

so an empty host yields no UNC prefix. With `hasDriveLetter` true, no leading `\` is written
either, so `file://localhost/C:/a.md` becomes `C:\a.md`.

`userInfo` and port are rejected upstream in `_fileUriHostsNetwork`
(`md_resource_policy.dart`, `if (uri.userInfo.isNotEmpty || uri.hasPort) return true;`). **That
check is load-bearing, not redundant**: `Uri.replace(host: '')` keeps the port and the userinfo, so
without it `file://localhost:445/C:/a.md` and `file://me@localhost/C:/a.md` would have reached
`toFilePath()` and produced a valid `C:\a.md`. The explicit host test alone would not have stopped
them, because their host is literally `localhost`.

Net effect: only an exact `localhost` host with no userinfo and no port converts; every other host,
and all UNC/`//` shapes, return null.

Behaviour change worth recording: on POSIX the pre-fix `toFilePath()` threw for a non-empty host, so
a loopback `file:` URI returned null there. It now converts, which is correct for a genuine loopback
URI and is platform-independent.

## 4. Assertion quality — real negative and local positive

`test/note_recent_offline_test.dart`, negative case:

- Control liveness: inside the `IOOverrides` zone it asserts that constructing
  `File(temp/control.md)` throws `StateError`. This is genuine because `File(String path)`
  consults `IOOverrides.current.createFile` (`.../dart-sdk/lib/io/file.dart:201-208`), so the trap
  really intercepts production `File(...)` calls.
- Then it asserts: no probe path contains `server`; no probe path contains `远程`; no `readUri` or
  `writeUri` call; the entry is gone from `store.recent`; the tile is gone; the snack
  `已移除网络位置的条目` is shown; no `MarkdownWorkspace` appears.
- The channel watched is `qflistudio/platform` (`test:34`), which is exactly
  `NoteDocumentIO._channel` (`note_document.dart:117`), so the zero-channel assertion is not
  vacuous.

Positive case: a real temp file, real `NoteStore` seeded through the product's own JSON shape,
tap opens `MarkdownWorkspace`, load completes, `loadError` null, controller text equals the file
content, and the entry stays in `store.recent`.

`test/note_document_offline_test.dart` adds the matching unit-level proofs: loopback converts and
does not start with `\\` and does not retain `localhost` (`:138-148`); `localhost:445` and
`me@localhost` return null (`:150-156`); the retained negatives
`file://server/share/a.md`, `file:////server/share/a.md`, `file://%5C%5Cserver/share/a.md`,
`file://server:8080/share/a.md` all refuse; and `expectNoProbeNoChannel` (`:49-64`) runs the body
with `trap: true` and asserts both zero probes and zero channel calls.

`test/external_open_test.dart` adds two pure tests asserting `parseArguments` returns empty for the
remote/UNC/provider shapes. They prove rejection, not probe-absence; probe-absence is covered by the
`expectNoProbeNoChannel` group.

## 5. Fixture and async risks

- **F1 (real subprocess, medium-low).** `note_hub_page.dart:67` runs
  `if (DesktopFileAssociation.supported) unawaited(_checkAssociation())`, and
  `file_association.dart:43-46` shells out to `Process.run('reg', [...])` on Windows. Both UI tests
  mount the real `NoteHubPage`, so each one spawns a real registry query. `Process.run` does not go
  through `IOOverrides`, so it does not pollute the probe list, and `setState` is `mounted`-guarded.
  Residual risk is flakiness or a process handle still open at teardown, not a false pass.
- **F2 (filter, not count, medium-low).** The negative case filters probes by the substrings
  `server` and `远程` instead of asserting a total count, because `NoteStore._persist` legitimately
  constructs `File(storagePathOverride)` inside the zone (that throw is swallowed by
  `_persist`'s internal `catch`). The consequence: a regression that probed a remote host not
  literally named `server` would evade the filter. Counting probes outside the temp directory
  would be stricter.
- **F3 (vacuous on non-desktop, low).** `test/note_document_offline_test.dart:160`
  (`回环主机 file URI 能真实读到内容`) starts with `if (!AppPaths.isDesktop) return;`, so it passes
  without asserting anything off a desktop host. On this Windows host it does run.
- **F4 (latent fragility, low).** The trap only fires while the code under test runs inside the
  zone. It works today because `_openRecent` reaches `File(path)` synchronously: `isLocalFilePath`
  is pure and there is no `await` before the guard. If a future edit inserts an `await` above the
  guard, the interception could silently stop covering the probe.
- **F5 (drain, low).** `_persist` chains through `_saving`; the tests unmount with
  `pumpWidget(const SizedBox())` and then `await tester.runAsync(store.clearRecent)` to drain.
  Unmount is safe because `markdown_workspace.dart:197-201` cancels `_previewTimer` and
  `_autosaveTimer` in `dispose` (independently verified, not taken from the Pi2 report).
- **F6 (not injectable, low).** `AppPaths.isDesktop` is a static getter, so an end-to-end channel
  test for the `file://docs` provider route is out of reach; only the predicate is testable.

## 6. New blockers

**None found.** Both fixes are correct on the current bytes, the ordering is right in both call
sites, the loopback rejection is genuinely load-bearing, and the negatives have liveness controls.

Two non-blocking edge notes:

- `fileUriToLocalPath('file://localhost')` returns the empty string rather than null, because
  `toFilePath()` on an empty path yields `''`. `isAllowedDocumentUri` would then accept it. The
  same class already existed for `file://`, so no new class of input appears; `parseArguments`
  rejects it anyway because `isLocalFilePath('')` is false.
- Extended-length Windows paths (`\\?\C:\...`) probe to `//?/C:/...` and are classified
  `protocolRelative`, so they are rejected. This fails closed; it is a usability limitation, not a
  safety gap.

## 7. Limits

- Tests UNRUN. No `flutter test`, `dart analyze`, build, device or core run was performed, so
  nothing here is a runtime result.
- `File`/`IOOverrides` behaviour was verified by reading the SDK source cited above, not by
  executing it.
- The review covers only the document/recent follow-up surface and `external_open`. It does not
  re-audit the wider offline boundary or the diagnostics/highlighting work owned by others.

## 8. Companion correction

`research/note-current-host-plan-review-20261026.md` is corrected in the same pass: stage 0 now
stops the gate on offline dependency failure with no plain/network `pub get` fallback, and the
`node tool/verify_native_document_bridges.cjs` stage is removed because that tool performs actual
SDK transpilation and a harness, not a static no-SDK check.