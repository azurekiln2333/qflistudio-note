# Note document/recent offline follow-up — final report (20261026)

Status: implementation frozen. Tests UNRUN. This report adds no source change.

For this report I ran only read-only inspection, hash computation, and the Chinese lint on an extracted text file. I ran no Dart, Flutter, SDK, compiler, build, native, device, or core command, and I made no commit.

## 1. Frozen files and final hashes

Hashes were recomputed after the last edit, so they are the current on-disk values.

| File | Bytes | SHA256 (final) |
| --- | --- | --- |
| `lib/document/note_document.dart` | 14206 | `738ffb966a7c121938b63bf2bbf3b0d40d846fc77a57c8b330d11964a763e442` |
| `lib/workspace/note_hub_page.dart` | 10536 | `d4e34a08018339bcd8ee123507b02245def8e0887efa3945a64818521893c78b` |
| `test/note_document_offline_test.dart` | 13524 | `d840668b044330e46b69833a77dfce7822a37a848e8cb3d44dbd31d7717786ac` |
| `test/note_recent_offline_test.dart` | 7267 | `c205c892a1f5a5f266f75a96cdb3884795f3918e47932709b126bd7d2400aace` |

These four values match the table recorded in `note-offline-boundary-current-20261026.md` section 5.3. No other owner's file was modified in this follow-up.

## 2. Fix A — a loopback host no longer becomes a UNC path

Owner file: `lib/document/note_document.dart`. Function `fileUriToLocalPath`, lines 160-173.

Exact final form:

```dart
if (parsed.host.isNotEmpty && parsed.host.toLowerCase() != 'localhost') {
  return null;
}
// Windows 会把回环主机拼进路径，得到 UNC 形式。
// 先按中央策略去掉 host 再转路径，非回环主机已在上面拒绝。
final normalized = parsed.host.isEmpty ? parsed : parsed.replace(host: '');
return normalized.toFilePath();
```

Why the pre-fix code failed: `MarkdownResourcePolicy.classify` accepts a permitted loopback host as `localFile`, so the early gate passed and `toFilePath()` ran with a non-empty host.

SDK cause, read from `<flutter-ohos-sdk>/bin/cache/dart-sdk/lib/core/uri.dart:3477-3486` (`_toWindowsFilePath`): when `uri.hasAuthority && uri.host.isNotEmpty`, the result writes `\` + host + `\`. The output was `\localhost\C:\...`, and `File` then treats it as a root-relative path on a remote host.

Behaviour kept on purpose:

- A remote host, `userInfo`, and a port still refuse. The `classify` gate rejects `userInfo` and `hasPort`; the explicit host check rejects every other host.
- An empty host keeps its existing semantics.
- On POSIX, pre-fix `toFilePath()` raised for a non-empty host, so a loopback `file:` URI silently returned null there. The fix makes the conversion platform-independent.

## 3. Fix B — recent entry guard before any probe

Owner file: `lib/workspace/note_hub_page.dart`. Method `_openRecent`, lines 95-113.

Exact final form:

```dart
if (location.isPath) {
  final path = location.path!;
  // 探测网络共享会真的发起连接，所以先判本机路径。
  if (!NoteDocumentIO.isLocalFilePath(path)) {
    _snack('已移除网络位置的条目');
    await store.remove(location);
    return;
  }
  if (!File(path).existsSync()) {
    _snack('文件已不存在，已从列表移除');
    await store.remove(location);
    return;
  }
}
```

Why the pre-fix code failed: the old condition `location.isPath && !File(location.path!).existsSync()` constructed and probed `File(path)` before any locality check. A persisted recent entry holding a UNC path therefore issued a synchronous network probe.

Considered alternative, and why the current form was still chosen: `if (!isLocal || !existsSync())` also keeps probe ordering, because `||` short-circuits. When the path is remote, `!isLocal` is true, so Dart does not evaluate `!existsSync()` and no probe runs. My earlier claim that this form still probes on a remote path was wrong, and this report corrects it.

The current two-branch form was kept for message fidelity, not for ordering. A remote entry reports `已移除网络位置的条目`. A missing local file reports `文件已不存在，已从列表移除`, which is the message the pre-fix code already used. The one-line form cannot separate those two cases, because it yields a single branch body for both.

Behaviour kept on purpose: a local missing file still removes the entry with the original message. A URI location (`isPath` false) skips the guard and opens as before.

## 4. Regression cases added

`test/note_document_offline_test.dart`:

1. A loopback URI converts to the real local path. The test asserts no `\\` prefix and no leftover host.
2. A loopback URI reads from disk and returns the file text. The probe counter is live, and no recorded probe path is UNC or contains `localhost`.
3. A loopback command-line argument resolves to the local path, not to a UNC form.
4. `file://localhost:445/C:/a.md` and `file://me@localhost/C:/a.md` return null.

Retained negatives in the same file: `file://server/share/a.md`, `file:////server/share/a.md`, `file://%5C%5Cserver/share/a.md`, and `file://server:8080/share/a.md` all still refuse with zero probes and zero channel calls.

`test/note_recent_offline_test.dart` (new file):

- Negative case: a persisted UNC recent entry. The test mounts the real `NoteHubPage` over a real `NoteStore` seeded with the product's own JSON format. A control `File(...)` inside the `IOOverrides` zone throws and is recorded, which proves the counter and the trap are live. Assertions: no probe path contains `server`; no probe path contains `远程`; no `readUri` or `writeUri` channel call; the entry is gone from `store.recent`; the tile is gone; the snack `已移除网络位置的条目` is shown; no `MarkdownWorkspace` route appears.
- Positive case: a persisted local recent entry over a real temp file. Tapping it opens `MarkdownWorkspace`, loading completes, `loadError` is null, the controller text equals the file content, and the entry stays in `store.recent`.

The new tests mount the product widget and the product store. They do not copy a private function.

## 5. Verification performed, and not performed

Performed:

- Final SHA256 recomputation for the four files, after every edit.
- Presence assertion for all 36 newly added Chinese fragments against the four files on disk.
- Chinese lint of the extracted new text: `python scripts/ste-lint-zh.py` on the extracted file reported hard violations 0, exit 0, 493 characters.
- Bracket and parenthesis parity by count: `note_document.dart` 203/203, 70/70, 18/18; `note_hub_page.dart` 155/155, 21/21, 9/9; `note_document_offline_test.dart` 277/277, 65/65, 23/23; `note_recent_offline_test.dart` 167/167, 21/21, 6/6.
- Read-only SDK confirmation of three facts the tests depend on: `File(String)` consults `IOOverrides.current.createFile`; `IOOverrides` is `abstract base`; `_toWindowsFilePath` writes the host as described above.
- Read-only confirmation that `markdown_workspace.dart:200` cancels both workspace timers on dispose, which makes the unmount step in the positive case safe.

Not performed, and therefore not established:

- No `dart analyze`, no `flutter test`, no build, no device run, no core run.
- Both test files remain UNRUN. Neither the zero-probe property nor the local positive is a runtime result.

## 6. Remaining risks

- All four files are UNRUN and unverified at runtime. Nothing in sections 2 and 3 is a runtime result.
- The UI test mounts the real `NoteHubPage`. On this Windows host `DesktopFileAssociation.supported` is true, so the mount runs a real `reg query` through `isRegistered()`. The mock channel records only `qflistudio/platform`, and the asserted channel set is limited to `readUri` and `writeUri`.
- The `IOOverrides` zone wraps `tester.tap` and `tester.pump`. Precedent for tester calls inside a nested zone is `markdown_widgets_test.dart:116`.
- The zero-remote-probe assertion filters by path, not by total count, because the store persists after removal and its own fixture probes are expected inside the zone. A control probe supplies liveness.
- The local positive case reads real content, but that only holds on a desktop host. The loopback read case carries an explicit `AppPaths.isDesktop` guard.
- `AppPaths.isDesktop` is not injectable, so an end-to-end channel test for the `file://docs` provider route is still out of reach.
- `file://localhost` with an empty path now returns the empty string rather than null. This shape already existed for `file://`, so the change introduces no new class. I left it unchanged, because tightening it is speculative work outside the two proven gaps.
- The remote recent entry is removed from the list and reports `已移除网络位置的条目`. A reviewer may prefer refusal without removal. I chose removal because the entry can never open, and I did not change the existing missing-file message.

## 7. Correction: the `NoteStore.writing` claim is retracted

An earlier message from me claimed that `test/markdown_tools_test.dart` referenced a non-existent `NoteStore.writing` getter, and called it a pre-existing compile issue. That claim was wrong. I had not traced the variable.

Trace now performed, with locations:

- `test/markdown_tools_test.dart:18` declares `class _TrackingNoteStore extends NoteStore`.
- `:21` declares `bool writing = false;` on that subclass.
- `:25` and `:29` set the field around persistence.
- `:40` declares `late _TrackingNoteStore store;`, and `:45` constructs it.
- The reads at `:580` and `:588` therefore resolve to the subclass field.

`lib/document/note_store.dart` does not declare `writing`. That is consistent with the trace and is not a defect.

Conclusion: no compile issue exists in that test file. The earlier claim is retracted.

Pi5 independently checks this conclusion.