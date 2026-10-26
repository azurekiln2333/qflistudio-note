# Offline QFLINote contract

## Existing architecture

`lib/main.dart` installs `noteProfile` (`isOffline: true`, `runtimeKind: markdown-preview`) before bootstrap. `MarkdownWorkspace` supports standalone document locations and `DocumentToolRequest` from the common editor. Save paths and native content/file URIs go through `lib/document/note_document.dart`; preferences and recent files use `NoteStore`.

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

Workspace diagnostics and highlight spans receive the same findings; text changes clear stale findings immediately, then refresh after the preview debounce. Problems selection sets the real editor selection and focus. Output records actual preview/actions, retains at most 100 entries and supports clearing.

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

### 7. Wrong vs Correct

Wrong: intercept Markdown source with a second regex sanitizer in Tools, or export without the original directory. Correct: pass exact source to shared preview/export and use their centralized resource policy with `baseDirectory`. Wrong: assert `Image` exists. Correct: resolve its image stream and verify a decoded frame.
