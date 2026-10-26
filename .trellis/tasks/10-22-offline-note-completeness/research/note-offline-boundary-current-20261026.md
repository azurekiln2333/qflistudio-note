# Note offline resource boundary — current-state read-only review (2026-10-26)

Verdict: **no network-request defect found in the four traced surfaces** (Markdown preview, images, links, HTML export). All four route through one policy module. Found 1 real product-content defect, 1 adjacent entry that skips the policy, 1 performance observation.

Scope: source-only static reading. I ran no build, SDK, Flutter, native compile, or device command. I did not modify any product source, shared core, spec, or signature file. This is an independent conclusion; other agents' edits were left untouched.

## 1. Traced call chains

### Images
- Preview images: `lib/markdown/md_preview_inline.dart:115` (Markdown `img`) and `:214` (raw-HTML `<img>`) both call `:253 image()`, which builds `_PreviewImage` at `:261`.
- Resolution: `lib/markdown/md_preview_widgets.dart:8 resolveImage`. `:12` can only produce `MemoryImage(UriData.parse(...))`. `:21` can only produce `FileImage(File)`. `:20` gates on `existsSync`.
- Every `Image`/`ImageProvider` site outside `lib/audit` is exactly three: `md_preview_widgets.dart:12`, `:21`, `:82`. `:82` and `:117` both reuse the provider from `resolveImage`.
- Decision entry: `lib/markdown/md_resource_policy.dart` `dataImageUrl` and `resolveLocalPath` return null for remote, protocol-relative, and custom-scheme references.
- Consequence: no `NetworkImage` and no `Image.network` exists in these chains. No `DecorationImage`, `FadeInImage`, or `precacheImage` either.

### Links
- `lib/markdown/md_preview.dart:133` creates a recognizer per `<a>`. `:139 _openLink` handles in-document anchors. `:148` forwards everything else to `widget.onLink`.
- `onLink` has exactly two wiring points: `lib/workspace/workspace_layout.dart:543` → `lib/workspace/workspace_actions.dart:142`; and `lib/workspace/markdown_tools.dart:771` → `markdown_tools.dart:442`.
- `workspace_actions.dart:145` classifies first. `:159-161` block `remoteHttp` and `blocked` with a snackbar only. `:167` resolves `localPath`.
- `markdown_tools.dart:443` also classifies first. `:446` blocks remote. `:449` refuses to open any address from the Tools tab.
- System launch has one exit: `workspace_actions.dart:195 openExternal`. `:196` requires `classifyNavigation == localPath` **and** `resolveLocalPath(url, null) != null`. `:203` uses `explorer.exe` on Windows. `:206` uses `RunnerService.openUrl` elsewhere.
- `RunnerService.openUrl` (`qfli_studio_core/lib/services/runner_service.dart:226`) reaches `UrlOpener.open` (`qfli_studio_core/lib/services/local_web_server.dart:202-212`), which launches any URL it is given (`cmd /c start`, `open`, `xdg-open`). That guard at `workspace_actions.dart:196` is therefore the sole barrier, and none of the four surfaces bypasses it.

### Raw HTML
- Block-level HTML becomes text at `lib/markdown/md_preview_blocks.dart:57`, then goes to `md_preview_inline.dart:161 html()`.
- `html()` handles only `br`, `img`, `hr`, and a small inline-format whitelist. `<img>` goes to `:253 image()` and stays policy-gated.
- `iframe`, `video`, `audio`, `source`, `link`, `object`, `embed` produce no widget and no request in preview.
- Export drops active tags wholesale via `md_export.dart:158 _droppedTags`. `:222 _sanitize` drops `on*`, `src`, `href`, `srcset`, `poster`, `background`, `formaction`, `xlink:href`. `:219` and `:328` filter `style` twice (character whitelist, then `url(`/`expression(`/`import` detection).

### HTML export
- `md_export.dart:78 renderBody` calls `:222 _sanitize`. Images pass `exportImageSource` at `:235` (and `:381` for raw-HTML images). Links pass `isExportableHref` at `:261`.
- An exported file has inline `<style>` only: no `script`, no `link`, no CDN. `:141` sets `referrer=no-referrer`.
- Three call sites: `workspace_actions.dart:242 exportHtml` passes `baseDirectory`; `:273 previewInBrowser` writes to a temp directory but still passes `baseDirectory`, so relative images become absolute `file:` URIs; `:291 copyHtml` uses `renderBody` without `baseDirectory` (clipboard text only).
- `baseDirectory` for a URI-backed document is null by design: `lib/document/note_document.dart:51` returns null when `path == null`, so no sibling path or grant is invented.

## 2. Findings

### D1 — Built-in cheat sheet ships a remote image that the policy always blocks (real, low severity, product content)
- Trigger: open the "语法速查" document (`workspace_actions.dart:226 openCheatSheet`).
- Content: `lib/workspace/cheat_sheet.dart:63` — `![示例图片](https://commonmark.org/help/images/favicon.png)`.
- Real chain: `cheat_sheet.dart:63` → `lib/markdown/md_syntax.dart:8 MarkdownParser.parse` → `md_preview_inline.dart:115` → `:253 image()` → `md_preview_widgets.dart:80 resolveImage` → `md_resource_policy.dart` `dataImageUrl`/`resolveLocalPath` both return null → `:41 _fallback` → `:44 isRemoteReference` is true → `:46 blockedImageLabel`.
- Outcome: the only image example in the shipped teaching document always renders the blocked placeholder "示例图片（已阻止远程资源：https://…）". Export degrades that line to plain text.
- Minimal fix: change that line to a bundled asset or a local relative path, or delete the image example line.

### D2 — Document-open entry does not classify `file://` remote hosts (adjacent, outside the four traced surfaces)
- Location: `lib/document/external_open.dart:31-43`.
- Trigger input: a command-line argument `file://remote-host/share/a.md`, or a platform-delivered URI of that shape.
- Real chain: `:33 startsWith('file://')` → `:35 Uri.parse(...).toFilePath()` → UNC `\\remote-host\share\a.md` → `:40 File(path).existsSync()` performs synchronous SMB access.
- Same shape elsewhere: `lib/document/note_document.dart:90` and `:145` convert `file://` to a path and then read/write directly.
- Why it is not counted as a four-surface defect: this is a user-initiated document open, not Markdown reference resolution. The spec error matrix targets Markdown references.
- Minimal fix: call `MarkdownResourcePolicy.classify` before `toFilePath`, and accept only `localFile`.

### D3 — Preview performs synchronous filesystem probes during build (observation, not a defect)
- Location: `md_preview_widgets.dart:20 File(path).existsSync()`, reached from the build path at `:80`.
- Effect: scrolling and relayout may repeat stats. It does not affect offline semantics.

## 3. Explicitly not found
- No `NetworkImage`, `Image.network`, `HttpClient`, `Socket`, `WebView`, or `url_launcher` call in the four surfaces.
- Network and system-launch APIs across all of `lib` outside `lib/audit` appear only at `workspace_actions.dart:203`, `:206`, `:313`, and `lib/document/file_association.dart:34`.
- `lib/markdown/md_commands.dart:279` only inserts the text `https://`; it issues no request.
- `lib/workspace/workspace_dialogs.dart:13` composes link text only. `:114 _pickAndCopyImage` copies local images; it contains no remote download.

## 4. Evidence limits
- Static reading only. I ran no `dart analyze`, no `flutter test`, no build, and no device command, so nothing here is a runtime result.
- I did not trace the native delivery side. D2's exploitability depends on whether a platform actually delivers a `file://` URI carrying a host.
- In shared core I read only `RunnerService.openUrl` and `UrlOpener.open`. I did not audit `lib/audit`, which is not a product path.
- I did not verify how `md_preview_widgets.dart:12 UriData.parse` behaves for a very large `data:` URI; that is a memory concern, not a network one.

## 5. Follow-up repair (20261026)

Independent review `note-document-offline-final-review-20261026.md` confirmed the guard ordering inside the four reviewed files and raised two defects. Both are now repaired in owned files only. Every test stays UNRUN.

### 5.1 `file://localhost/...` produced a UNC path (review defect 1)
- Chain before repair: `note_document.dart fileUriToLocalPath` → `classify` accepts the loopback host as `localFile` → `Uri.parse(value).toFilePath()`.
- Confirmed in the SDK: `uri.dart:3477-3486 _toWindowsFilePath` writes `\` + host + `\` whenever `uri.hasAuthority && uri.host.isNotEmpty`. The result is `\localhost\C:\...`, and `File` then treats it as a root-relative path on a remote host.
- Repair: mirror `MarkdownResourcePolicy.resolveLocalPath`. Keep the remote-host refusal, then strip the permitted host before `toFilePath`.
- New positives: a loopback URI converts to the real local path with no `\\` prefix and no leftover host; a loopback URI is read from disk; a loopback argv entry resolves to the local path. `file://localhost:445/...` and `file://me@localhost/...` still refuse.
- Note: on POSIX `toFilePath()` raised before this repair, so a loopback `file:` URI returned null there. The repair makes the conversion platform-independent.

### 5.2 `NoteHubPage._openRecent` probed before any guard (review defect 2)
- Chain before repair: `note_hub_page.dart:97 if (location.isPath && !File(location.path!).existsSync())`.
- Trigger: a persisted recent entry whose location is a UNC path. The probe ran before any locality check, so `File(...)` on `\\host\share\...` issues a synchronous network probe.
- Repair: reject a non-local path location first with `NoteDocumentIO.isLocalFilePath`, then keep the existing missing-file removal behaviour on the local branch.
- Retracted explanation: the one-line form `if (!isLocal || !existsSync())`
  does short-circuit when `!isLocal` is true. It does not probe the non-local
  path. The expanded guard is retained for clarity. The real defect was the
  earlier missing locality guard, not an incorrect `||` implementation. See
  `note-document-offline-followup-20261026.md` section3.
- The new UI regression mounts the real product widget. It does not copy a private function.

### 5.3 Files and hashes

| File | SHA256 | Change |
| --- | --- | --- |
| `lib/document/note_document.dart` | `738ffb966a7c121938b63bf2bbf3b0d40d846fc77a57c8b330d11964a763e442` | strip the permitted host before `toFilePath` |
| `lib/workspace/note_hub_page.dart` | `d4e34a08018339bcd8ee123507b02245def8e0887efa3945a64818521893c78b` | reject non-local locations before the probe |
| `test/note_document_offline_test.dart` | `d840668b044330e46b69833a77dfce7822a37a848e8cb3d44dbd31d7717786ac` | loopback conversion, read and argv positives |
| `test/note_recent_offline_test.dart` | `c205c892a1f5a5f266f75a96cdb3884795f3918e47932709b126bd7d2400aace` | new recent-item UI regression |

### 5.4 Limits of this follow-up
- Both tests are UNRUN. No Dart or Flutter host grant exists, so nothing in section 5 is a runtime result.
- The UI test mounts the real `NoteHubPage`. On Windows `DesktopFileAssociation.supported` is true, so the mount runs a real `reg query`. The mock channel records only `qflistudio/platform`, and the assertion counts only `readUri` and `writeUri`.
- An `IOOverrides` zone wraps `tester.tap` and `tester.pump`. Precedent exists at `markdown_widgets_test.dart:116`, where `pumpWidget` itself runs inside `tester.runAsync`.
- The zero-remote-probe assertion filters by path, not by total count. The store persists after removal, so its own fixture probes are expected inside the zone. A control probe proves the counter and the trap are live.
- The local positive asserts the loaded text. That proves the local path still reaches the filesystem, but only on a desktop host.
- The `MarkdownWorkspace` route is only asserted, never settled. The test unmounts before teardown, and `markdown_workspace.dart:200` cancels both timers on dispose.
