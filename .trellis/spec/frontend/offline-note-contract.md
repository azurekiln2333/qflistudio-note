# Offline QFLINote contract

## Existing architecture

`lib/main.dart` installs `noteProfile` before bootstrap.
The profile stays offline and uses the Markdown preview runtime.
`MainMarkdownEditor` contributes tools inside the existing project editor.
`MarkdownWorkspace` retains standalone document locations.
Save paths and native document URIs use `lib/document/note_document.dart`.
Preferences and recent files use `NoteStore`.

`MarkdownParser` is the common pure-Dart AST producer. `MarkdownPreview` and `MarkdownHtmlExporter` must share heading anchors, task behavior and supported extension semantics. `MarkdownHighlightController` owns source spans and must preserve editing selection and composing ranges.

## Required behavior

- All product features operate offline. Resource resolution must never create a network image/provider, download a script/style/font, or launch a remote URL. Preserve remote references as readable source or placeholders; local file/data images and local Markdown links remain useful.
- Export is standalone HTML with inline style and inert unsupported source (including math/Mermaid). Do not introduce remote dependencies or execute raw user HTML.
- Tools belong directly on the tools tab. Reuse the actual editor/preview/analyzer rather than maintain a different toy parser.
- Diagnostics are conservative Markdown findings with exact source ranges. Share the diagnostic result between source markers and Problems entries; jump to the selected range. Suppress misleading findings inside fenced/indented code and supported HTML where appropriate.
- Store content in the product repository. Verify the full authored inventory and expected behavior, not a selected prefix or count-only test.
- Keep controllers owned by mounted state until disposal; cancel timers/listeners in `dispose`, and guard asynchronous UI work with `mounted`.
- Report host tests, OHOS package compilation and actual device execution separately. Do not call a host renderer test an OHOS runtime pass.

## Verification

Run `dart analyze lib test`, meaningful focused tests and the full `flutter test` suite. Rendering/interaction tests cover narrow widths and large text where layout changes. Preserve user WIP and other agents' files; commits list explicit reviewed paths.

## Executable integration contract

### 1. Scope / Trigger

Applies when editing the Note profile, preview/export, Tools tab, content repository or diagnostic adapter. Common core is owned by the C coordinator; product adapters consume its API without duplicating editor scheduling or multi-root persistence.

### 2. Signatures

- `MarkdownResourcePolicy.classifyNavigation(href)` and `resolveLocalPath(href, baseDirectory)` guard workspace navigation; `exportImageSource(src, baseDirectory)` guards emitted images.
- `MarkdownDiagnostics.analyze(String)` returns findings with UTF-16 half-open `start`/`end`, one-based `line`/`column`, code, message and severity.
- `NoteCodeAnalyzer.analyze(CodeAnalysisRequest)` maps the matching active unsaved snapshot to core diagnostics. Missing/stale snapshots and unsupported extensions return `unavailableReason`.
- `NoteHubPage.tab(ProjectStore, VoidCallback)` embeds the actual tools and forwards the shell terminal callback.
- `NoteContentRepository()` is registered with `StudioProfile.contentRepositoryFactory`; content is packaged under `assets/content/`.

### 3. Contracts

Workspace diagnostics and highlight spans receive the same findings; text changes clear stale findings immediately, then refresh after the preview debounce. Problems selection sets the real editor selection and focus. Standalone Output records actual preview/actions, retains at most 100 entries and supports clearing. Project Output uses the core buffer's 128 Ki UTF-16-unit limit and surrogate-safe truncation, with the existing clear action.

Content IDs and shard membership are pinned independently in `note_content_manifest.dart`. JSON `count` alone cannot bind inventory. Expected visible text and HTML are authored oracles, not regenerated from renderer output. Code fences display source and never promise execution of their indicated language.

Document locality checks precede filesystem construction/probes and native URI
calls, including persisted recent-file entries. Reject UNC, remote-host file
URIs and network schemes. Convert permitted localhost file URIs after removing
the host, so Windows does not turn them into UNC paths. Preserve ordinary local
IO and the platform's authorized content/document-provider routes separately.

Derive diagnostic HTML masks from actual parser-consumed blocks. Preserve
source-line origins through quote, list, alert and footnote containers. Keep
the installed parser's syntax order and concrete container types. Reject
ambiguous origin mapping instead of borrowing a later identical tag. These
adapters depend on Markdown7.3.1 behavior and need review after parser upgrades.
HTML outside actual blocks must leave genuine Markdown diagnostics visible.

Measure leading indentation in visual columns with four-column tab stops.
Keep list-marker padding compatible with the installed Markdown7.3.1 parser:
its dedent amount uses whitespace character counts and `tabRemaining`, rather
than a pure visual-column formula. Do not replace that arithmetic based only on
tab-stop intuition. Convert container columns to UTF-16 source indices before
slicing or emitting highlight ranges. A tab can straddle a container boundary.
Preserve its residual columns for classification while emitting the original
source text unchanged.
Indented code cannot interrupt an open paragraph. Quote eligibility is relative
to the containing list item, while top-level four-column quotes remain code or
paragraph continuation according to their block context.

### 4. Validation & Error Matrix

| Input/condition | Required outcome |
|---|---|
| HTTP/custom/protocol-relative/UNC or remote-host file reference | Inert placeholder/link text; no provider/system launch |
| Entity-encoded raw HTML URL | Decode once before policy; escape emitted attributes fully |
| Relative local path with a path-based document | Resolve against original directory, including export to another folder |
| URI-backed document without authorized directory | No invented sibling path/grant; report missing local base |
| Edited buffer/revision mismatch | Discard stale findings or return unavailable |
| Remove entry and decrement its JSON count | Independent ID manifest rejects deletion |

### 5. Good/Base/Bad Cases

Good: local PNG successfully decodes; unsaved broken anchor navigates from Problems; 360px tools with 1.8x text work directly. Base: an empty diagnostic result is a real successful analysis. Bad: a provider/widget exists but only displays an error fallback; self-declared counts shrink with deleted content; host rendering is called OHOS proof.

### 6. Tests Required

Run the full inventory validator, actual per-example/lesson widgets, complete code-fence visibility, real PNG frame decode, negative resource cases, source/IME offsets and real FunctionsTab interactions. File IO in widget tests starts outside fake async; alternate `runAsync` and `pump` while observing real load/persist completion before deleting fixtures. Do not await a fake-zone IO chain from teardown.

Real `noteProfile` named-workspace tests must save through Home/FileExplorer,
destroy the app/store and reopen the named Home card. Pin both root owners,
source bytes, cursor, expanded paths and dirty-buffer isolation from the
standalone editor. Start sidebar animation with a zero-duration `pump` before
advancing time, then wait for the scoped button to be hit-testable. Before
recording standalone history bytes, advance the actual 1500ms save debounce,
drain queued writes and independently verify its primary document/owner/cursor.
Queue drains do not execute future timers. Keep the final byte-equality check
after disposal; unmount and drain all persistence before deleting fixtures.

Fixtures that exercise phone-only Home/minimize controls must select
`QfliApp(formFactor: AppFormFactor.phone)` explicitly. A large test surface
otherwise selects desktop and omits those controls and their Problems observer.
Keep the existing size, persistence assertions and interactions unchanged.

Shared catalog/detail badges follow Core's capsule contract. Require exactly one
`LanguageBadge`, language `markdown`, and exactly one `MD` label. Require exactly
one descendant Container with BoxDecoration, `BoxShape.rectangle`, and
`BorderRadius.circular(badge.size / 2)`. Do not substitute a loose count or a
shape-agnostic predicate. A Note-specific circle design needs separate planning.

Document regressions need live IOOverrides controls, zero network-location
probes/channel calls and real local-file positives. Mount NoteHubPage against a
real seeded NoteStore to cover recent-file routing. HTML regressions need both
suppressed block content and reported Markdown before/after the same container,
including repeated tag text and CRLF/emoji ranges. Highlighting regressions need
actual token styles and exact joined source for tab continuations, partial-tab
container boundaries, short lines and paragraph/code reverse controls.
Trace disputed marker-padding cases through actual ListSyntax child lines and
block state before changing expectations. First-item tab-code highlighting
remains a separate baseline limitation until its complete parser state is modeled.
For footnotes, trace `FootnoteDefSyntax` block termination before changing masks.
The installed parser treats an unindented `[` line as a new block.
Prefix a lazy continuation fixture with ordinary text when testing footnote HTML.

### 7. Wrong vs Correct

Wrong: intercept Markdown source with a second regex sanitizer in Tools, or export without the original directory. Correct: pass exact source to shared preview/export and use their centralized resource policy with `baseDirectory`. Wrong: assert `Image` exists. Correct: resolve its image stream and verify a decoded frame.

## Host-independent offline file paths

`MarkdownResourcePolicy.resolveLocalPath(raw, baseDirectory)` must recognize
drive-qualified `file:` paths independently of the runner OS. Remove an allowed
localhost authority before `toFilePath(windows: true)`. Keep absolute drive paths
out of the host-relative base-directory branch. `exportImageSource` must use the
same Windows syntax in `Uri.file` when serializing that result.

Do not add another percent-decoding layer. Windows conversion rejects encoded
backslashes inside a path segment; retain the existing null catch and prevent a
failed file URI from entering the raw relative-path fallback. Remote authorities,
UNC references, controls and unsupported schemes remain blocked by the existing
central policy.

`DocumentLocation.displayName` may use Windows basename semantics for a Windows
absolute path that is not POSIX absolute. This affects display only. Preserve the
stored path, key, explicit-name priority and rejection before filesystem probes.

On GitHub, preserve the existing assertions in `markdown_offline_test.dart` for
drive URI conversion and encoded network-path rejection, plus the UNC recent
entry display/removal assertion in `note_recent_offline_test.dart`. Review the
surrounding document/remote/data-image cases without weakening any assertion.

Wrong: let a Linux runner turn a drive URI into `/C:/...` or turn a rejected URI
back into an exported source. Correct: select path syntax explicitly and retain
the existing fail-closed conversion path.

## Main editor contribution

The Note profile supplies `inlineDocumentEditorFactory` for Markdown files.
Core retains one contribution per `OpenFile`.
The contribution wraps the supplied source widget.
It borrows the same controller, focus, scroll and find resources.
It must not dispose those resources.
Project actions must not push a second `MarkdownWorkspace` for that file.

Preview, outline and formatting commands read the live unsaved core buffer.
Product menu actions join the main More menu.
Problems and Output open the existing core panels.
Core retains save queues, revisions, file ownership and tab history.
New and imported documents open as project tabs.
Provider imports create an explicitly named project copy.
Accepted standalone aliases import as a `.md` project copy.
Project creation keeps the existing `.md` and `.markdown` extension scope.
Save As exports a copy without changing the current buffer's save owner.

`MainDocumentAdapter` maps normalized LF offsets to physical source lines.
Commands use minimal `replaceSelection` operations with the existing undo history.
The controller's `edit(TextEditingValue)` handles line-local input.
It must not receive a whole-document Markdown command result.
Expand affected folded parents before multiline replacement.
Otherwise the vendor replacement can discard their hidden children.
Preserve reverse UTF-16 selections and the configured uniform line ending.
Mixed line endings retain the core's existing single-format limitation.

Shortcut overrides must enforce availability, read-only and composition guards.
The vendor's default guards do not wrap these overrides.
Valid collapsed composition also defers document transformations.
Mobile input calls `applyNewLine` without the shortcut dispatcher.
Core retains one forwarding controller per inline contribution.
Its delegate is the original `OpenFile.controller`.
Only its newline entry point invokes `onSourceNewLine`.
Its disposal removes listeners without disposing the borrowed controller.
Before preferences load, plain newline input remains available.
Automatic saves wait for loaded preferences.
Each file retains its own focus mode through tab switching.
Toolbar focus must preserve the active source selection on mobile.
Wrap formatting controls in `CodeEditorTapRegion` as well as `ExcludeFocus`.
Otherwise the source's outside-tap handler blurs and folds the selection.
Invalidate retained selections after find or outline navigation.
Note typography and highlighting preferences affect the same source widget.
Dispose contribution listeners and timers when the core closes its file.

Run `main_document_adapter_test.dart` for command mapping and folding.
Run `note_main_editor_integration_test.dart` against the real project editor.
Cover unsaved preview, outline navigation, toolbar undo and tab isolation.
Verify disk writes through the core save path.
Test narrow widths, low heights and large text.
Finish widget unmounting and timer cleanup before the test callback returns.
Use `addTearDown` only as an idempotent fallback for that cleanup.
Never return a cached fake-zone Future from a real-zone teardown.
Register persistence completion in its original zone and alternate pumps with real IO.
Settle source focus before measuring a document command's undo boundary.

Project preview links follow the same alias-import policy as the Open action.
Read-only help previews own their anchor keys.
Help links must not navigate the active document's preview by accident.

## Immutable cross-app Markdown snapshots

### 1. Scope / Trigger

Applies to `md_snapshot_renderer.dart`, exporter resource callbacks and their
future product/extension callers. The current adapter is pure Dart source. It
does not establish Android process execution, OHOS receiver delivery or an
available preview capability.

### 2. Signatures

- `MarkdownSnapshotRenderer.render(source:, entry:, admittedAssets:)` returns
  `MarkdownSnapshotRender` with HTML, UTF-8 bytes, title, entry and used assets.
- `MarkdownSnapshotRenderer.validateEntry` and `validatePath` reject invalid
  snapshot paths with `ArgumentError` before rendering.
- `MarkdownHtmlExporter.renderBody` and `renderDocument` accept an optional
  `MarkdownExportResourceResolver`. Its image, link and link-fallback callbacks
  apply to Markdown nodes and sanitized raw HTML. Omitting it preserves ordinary
  local export behavior.

### 3. Contracts

Use the captured source verbatim, including empty and unsaved text. A nonblank
frontmatter title wins; otherwise use the entry basename without its extension.
The session adapter uses `dark=false`. Entry and inventory paths are canonical
relative paths, at most 240 UTF-8 bytes and 64 components. Reject controls,
colons, backslashes, empty/dot/parent segments and unpaired UTF-16 surrogates.

The caller admits resource bytes and enforces the snapshot lease, size, MIME,
ownership and no-follow rules. The renderer performs no IO. Resolve source image
references against the entry's parent and split the raw reference on literal `/`.
For each segment, encode non-ASCII runs with `Uri.encodeComponent`, then decode
the segment once with `Uri.decodeComponent`. Both `Uri.decodeFull` and
`Uri.decodeComponent` decode percent escapes; segment-wise handling preserves raw
path boundaries. After decoding, reject separators, controls, colons and encoded
dot segments. Reject malformed/truncated escapes and invalid UTF-8; never fall
back to a whole-reference decode or the raw reference. Normalize only literal
`.` / `..` within the snapshot root, then map only exact admitted canonical
paths to `assets/<encoded segments>`. This keeps `img/%2500.png` mapped to the
literal admitted filename `img/%00.png` without applying a second decoding pass.

Retain safe fragment navigation and bounded raster data images. Missing or
disallowed image targets produce placeholders. Resource callbacks must not append
the blocked original URI to a fallback label. This is a resource-reference
policy; user-authored prose and escaped code remain visible source content.
The output inventory and byte list are immutable copies.

Snapshot rendering limits generated table-of-contents entries to 65,536.
`MarkdownHtmlExporter.renderBody` and `renderDocument` accept the optional
`maxGeneratedTocEntries` budget. Ordinary exports leave it null and preserve
their existing behavior. After parsing and assigning headings, count the same
top-level TOC markers that the exporter expands. Reject when the marker count
exceeds `budget ~/ headingCount`, before allocating any generated TOC nodes.
An overrun throws `ArgumentError` and returns no partial document. This bounds
the identified marker-by-heading expansion; the separate backend frame cap
does not bound parsing, HTML encoding or total process memory.

If a standalone Android renderer is selected, product preview and extension
preview must execute the same backend and byte-identical same-ABI runtime
artifacts. Shared Dart sources alone are insufficient. Keep availability false
until the actual platform and Next-UID gates pass.

### 4. Validation & Error Matrix

| Input | Required result |
|---|---|
| Invalid entry or admitted path | `ArgumentError`, no partial result |
| `docs/a.md` references `../img/a.png`, admitted as `img/a.png` | `assets/img/a.png` |
| Encoded filename `img/a%3Fb.png`, admitted as `img/a?b.png` | One decoding pass and encoded output segment |
| Raw HTML `img/图%20一.png`, admitted as `img/图 一.png` | `assets/img/%E5%9B%BE%20%E4%B8%80.png` |
| Malformed/truncated percent escape or invalid UTF-8 in a reference | Placeholder, no active resource URL |
| `img/%2500.png`, admitted as literal `img/%00.png` | Literal percent filename, no second decoding |
| Encoded slash, backslash, traversal, remote/file/absolute target or missing asset | Placeholder, no active resource URL |
| Raw HTML image | Same resolver and escaping as a Markdown image |
| Generated TOC entry count equals the configured budget | Exact ordinary-export bytes |
| Generated TOC entry count exceeds the configured budget | `ArgumentError` before TOC generation, no truncated document |

### 5. Good / Base / Bad Cases

Good: an unsaved nested document maps its admitted image into the session route.
Base: an empty source yields a complete light-theme HTML document and no assets.
Bad: resolve an original workspace path, decode an admitted filename twice, or
call the standalone backend and then display a separately rendered Flutter AST.

### 6. Tests Required

Run `markdown_snapshot_renderer_test.dart` and the existing export/offline tests
on GitHub-hosted runners. Assert title precedence, authored HTML/anchor output,
resource inventory, ordinary-export compatibility, raw HTML parity, bounded data
images, path byte/component limits, surrogate rejection and reserved filenames.
For a budget of 128 entries, eight TOC markers and 16 headings must preserve
ordinary-export bytes. Eight markers and 17 headings must reject the render.
The hosted backend checker sends 2,048 markers and 2,048 headings and requires
fixed stderr with empty stdout, preventing a return to quadratic TOC allocation.
Runtime and package gates separately prove shared backend bytes, imported HTML,
image bytes, process identity, cancellation and route expiry.

### 7. Wrong vs Correct

Wrong: decode the whole reference before checking path structure, or retain a
malformed escape as a raw resource URL. `Uri.decodeFull` is not itself wrong;
it also decodes percent escapes.

Correct: split on literal `/`, encode non-ASCII runs in each segment with
`Uri.encodeComponent`, then decode each segment once with `Uri.decodeComponent`.
Reject invalid escapes/UTF-8 and encoded structural characters before path
normalization, then look up the exact admitted path and encode output segments.

## Internal preview ownership

`NotePreviewSnapshot.fromAdmittedBytes` accepts already-admitted bytes, not a
filesystem root or provider URI. Copy the source and assets synchronously,
preserve their bytes and count the entry in the 4096-file/32-MiB total. The caller
retains responsibility for complete capture, MIME admission and no-follow IO.

`NoteBackendFrames` speaks only the existing private backend framing. Validate
the exact entry/title and unique used assets against the frozen inventory. Do
not decode resource paths again or render the returned HTML a second time.
Request metadata is bounded at 2 MiB; the complete response is bounded at
128 MiB. These are distinct limits in the existing private protocol.

`NoteBackendTransport.start` returns its cancellable handle synchronously.
Result completion and `cleanedUp` are distinct futures. Cleanup succeeds only
after spawn settles, the child is reaped and all input/output streams close.
`NotePreviewCoordinator` revokes the prior document synchronously, coalesces
pending snapshots and starts or publishes only after confirmed cleanup. A
cleanup timeout/failure retains active ownership and blocks further launches.
Observe late results and cleanup without publishing a stale generation.

The three `note_preview_*`/`note_backend_client_test.dart` test files cover
immutable bytes, frame parity against the existing backend corpus, replacement,
reentry, cancellation and cleanup races on GitHub-hosted runners. Fake transport
controls establish internal behavior only. Product routing, concrete transport,
same-ABI APK bytes and Next-UID execution require separate integration evidence.
