# Note content audit: baseline, inventory and expansion contract

Audited 2026-10-22 against the current toolchain (`<flutter-ohos-sdk>`,
Flutter 3.27.5-ohos-1.0.1 / Dart 3.11.5). Authoritative command output:
`build/offline-note/baseline-test.log`, `build/offline-note/baseline-analyze.log`.

## 1. Baseline evidence (gate for expansion)

| Check | Command | Result |
|---|---|---|
| Static analysis | `dart analyze lib test` | `No issues found!` (42 bytes log) |
| Full host suite | `flutter test` | `All tests passed!` — 66 tests, exit 0 |

Both artifacts establish a green host baseline. The user's device-first gate remains unmet: the new authored library is candidate content until actual OHOS rendering is verified. Host success does not waive that gate.

What the baseline already proves (host only, not OHOS device):

- `test/markdown_analysis_test.dart` — outline/ATX+Setext, stats, front matter,
  task offsets, slug/slug dedupe, math (inline/block/price/code negative cases),
  highlight, wiki links, GFM table/task/strikethrough/footnote/alert,
  TeX prettifier, HTML export body/document escaping.
- `test/markdown_widgets_test.dart` — cheat sheet renders end to end
  (Table + 2 Checkboxes + alert label + TOC block), task toggle offset mapping,
  anchor scroll vs. external-link callback, split/narrow workspace, local file
  open + Ctrl+S write-back, Ctrl+B, list continuation, project save hand-back,
  find/replace.
- `test/markdown_commands_test.dart` — inline wrapping, line prefixes, tables,
  block/line commands.
- `test/external_open_test.dart`, `test/note_app_test.dart` — document bridge,
  encoding write-back, profile narrowing, entry-file resolution.

Not covered by the baseline: the bundled example library. Before this task the
only shipped Markdown content is `lib/workspace/cheat_sheet.dart`
(`markdownCheatSheet`, ~70 lines) plus `newNoteTemplate`. There is no
`assets/content/` directory and no content repository in this app.

### Existing content inventory (the "before" list)

`markdownCheatSheet` demonstrates, once each: front matter, H1, `[TOC]`,
bold/italic/strike/highlight/inline-code, raw `<kbd>` HTML, hard line break
(`\`), heading-scaling note, unordered/nested/ordered lists, task list
(checked + unchecked), blockquote + nested quote, TIP alert, `dart` fence,
aligned 3-column table, external link, in-page anchor, bare autolink, wiki link,
**remote** image (`https://commonmark.org/...`), inline + block math, footnote,
thematic break, and two shortcut tables.

Fence languages referenced by shipped content: only `dart`. The highlighter
actually supports 29 canonical languages plus aliases (`md_code_highlight.dart`),
none of which had bundled examples before this task.

### Defects found in the baseline audit (NOT owned by this content task)

These belong to the product-wiring work (execution plan steps 4/5/6, root
coordinator) and are recorded here so nobody mistakes them for content gaps:

1. `lib/markdown/md_preview_widgets.dart` `resolveImage` returned
   `NetworkImage` for `http(s)` sources — violated the offline invariant. The
   cheat sheet's remote example image therefore triggered a network provider.
2. `lib/markdown/md_export.dart` injected KaTeX/Mermaid `cdn.jsdelivr.net`
   `<script>`/`<link>` tags — remote asset loads in exported HTML.
3. `lib/workspace/workspace_actions.dart` opened external URLs.

**Status while this content task ran:** another worker (root side) replaced
(1) and (2) with `lib/markdown/md_resource_policy.dart` + a sanitizing exporter:
preview/export now share one policy, remote images become readable
“已阻止远程资源” placeholders, remote links degrade to inert text, raw HTML is
whitelisted, and export has inline CSS only. This task's expectations were
authored against that **current** pipeline (verified by the validator), and the
content itself now exercises the policy positively (blocked images, blocked
schemes, local links, data images). Item (3) is still root's to verify.

Consequence for this task: **no bundled example may use a remote image source.**
Examples in this library use relative paths, `data:` URIs (memory images) and
plain links only, so rendering them never creates a network provider. A content
level assertion enforces this (see `forbiddenHtml` in section 4).

## 2. Target vs. baseline split

| Layer | Owner of evidence | Covered here |
|---|---|---|
| Markdown parser/renderer/editor correctness | existing suite (baseline) | no change |
| Authored example library (180+ distinct entries) | **this task** | yes, full enumeration |
| Expected-output correctness per example | **this task** | yes, real parser + real preview widget |
| Content repository adapter (core-compatible) | **this task** | yes |
| Asset registration in `pubspec.yaml`, NoteHub entry, tools tab | root coordinator (`lib/main.dart`, `pubspec.yaml`, `note_hub_page.dart` are off-limits here) | no |
| OHOS HAP compile/package | root coordinator | no |
| OHOS device rendering of every example | root coordinator (`hdc list targets` is empty) | no |

Explicitly: a host `flutter test` render of an example is **not** a device pass.
Code fences in the library are *displayed* Markdown/GFM examples; the app never
executes fenced code, and no example claims that an arbitrary fence language
runs on OHOS. Fence-language examples only assert which highlighter a language
name resolves to (`CodeHighlighter.resolve`).

## 3. Library shape (what was authored)

**Final inventory: 220 examples + 4 tutorials / 22 lessons.**

Split into category files so the inventory is reviewable and diffable:

| File | Entries | Focus |
|---|---|---|
| `assets/content/note_examples_inline.json` | 30 | inline emphasis, code, escapes, entities, raw HTML |
| `assets/content/note_examples_blocks.json` | 49 | headings, lists, quotes, fences, rules, line breaks |
| `assets/content/note_examples_tables.json` | 20 | table alignment, escaping, inline content, widths |
| `assets/content/note_examples_links.json` | 29 | links, references, autolinks, images, wiki links, footnotes |
| `assets/content/note_examples_math.json` | 18 | inline/display math, prettifier, negative cases |
| `assets/content/note_examples_gfm.json` | 23 | alerts, task lists, TOC, front matter, front-matter edge cases |
| `assets/content/note_examples_documents.json` | 28 | full documents, CJK, mixed features, diagnostics-shape cases |
| `assets/content/note_examples_languages.json` | 23 | one fence example per remaining highlighted language |
| `assets/content/note_tutorials.json` | 4 / 22 lessons | tutorial lessons that teach the features |

Coverage printed by the validator:

- categories `{blocks:72, documents:28, gfm:23, inline:30, links:29, math:18, tables:20}`
- levels `{beginner:59, intermediate:108, advanced:53}`
- all 29 `CodeHighlighter` canonical languages appear in a fence example (bash,
  c, cpp, csharp, css, dart, diff, dockerfile, go, ini, java, javascript, json,
  kotlin, lua, makefile, markdown, objectivec, php, powershell, python, ruby,
  rust, scala, sql, swift, typescript, xml, yaml), plus `mermaid`, `text` and an
  unknown `brainfuck` negative case
- every example carries at least one machine assertion (220/220)

Every example carries: `id`, `category`, `level`, `title`, `summary`,
`concepts`, `code`, `expectedOutput`, `expectedHtml` (required fragments),
`forbiddenHtml` (negative assertions), plus optional behavior expectations
(`expectedOutline`, `expectedTaskCount`, `expectedFrontMatter` — an explicit
`null` meaning "no front matter", `expectedStats`, `expectedText`,
`fenceLanguage`/`expectedFenceLanguage`), `source` attribution, `license` and
`updatedAt`.

## 3b. App-owned code (files this task owns)

| File | Purpose |
|---|---|
| `lib/content/note_content.dart` | pure-Dart models, JSON parsing, `toContentCatalog()` |
| `lib/content/note_content_repository.dart` | `NoteContentRepository implements ContentRepository`, injectable loader, `rootBundle` default, disk loader for tests/CLI |
| `lib/content/note_content_validator.dart` | full-inventory, parser-backed validator |
| `tool/verify_note_content.dart` | pure-Dart CLI (`--root`, `--json`) |
| `test/note_content_test.dart` | validator, negative cases, repository/core compat, per-example preview render |

## 3c. Integration API handed to root

Root owns `pubspec.yaml`, `lib/main.dart` and `note_hub_page.dart`; this task
made **no** edits there. Asset keys (exact, from `noteContentAssetKeys`):

```
assets/content/note_examples_inline.json
assets/content/note_examples_blocks.json
assets/content/note_examples_tables.json
assets/content/note_examples_links.json
assets/content/note_examples_math.json
assets/content/note_examples_gfm.json
assets/content/note_examples_documents.json
assets/content/note_examples_languages.json
assets/content/note_tutorials.json
```

Expected `pubspec.yaml` addition (root owns pubspec):

```yaml
flutter:
  assets:
    - assets/app_icon.png
    - assets/content/
```

Repository usage:

```dart
import 'package:qfli_note/content/note_content_repository.dart';

final repository = NoteContentRepository();     // rootBundle, offline only
final catalog = await repository.load();         // core ContentCatalog
final inventory = await repository.inventory();  // note models
final report = NoteContentValidator.validate(inventory);
final examples = await repository.examples(
  filter: ContentFilter.forProduct('note'),      // product -> {'markdown'}
);
// Legacy pages keep working through the core adapter:
final list = await LocalContentAdapter.loadExamples(
  repository: repository, language: 'markdown', productKey: 'note');
```

## 4. Verification contract

`tool/verify_note_content.dart` (pure Dart, host-side) and
`test/note_content_test.dart` (Flutter) both consume `lib/content/**` and
enumerate the **entire** inventory read from the JSON files. They fail on:

- inventory/count drift (declared `count` vs. actual entries per file),
- duplicate ids, duplicate titles, or duplicate normalized sources,
- near-duplicate sources (character 4-gram Jaccard ≥ 0.85) — catches "numeric
  variants of one template",
- any example whose `expectedHtml` fragment is absent from the real
  `MarkdownHtmlExporter.renderBody` output, or whose `forbiddenHtml` fragment is
  present,
- outline / task-offset / front-matter / stats / fence-language mismatches,
- a remote image source, `<script`, or `cdn.jsdelivr` in the rendered body,
- tutorial lessons that reference unknown example ids or lack explanation,
- a category or level that ends up empty,
- widget-level: each example must render in `MarkdownPreview` without an
  exception and produce its expected visible text.

The reviewed validator binds JSON entries to the independent per-shard IDs in
`lib/content/note_content_manifest.dart`. The original self-declared-count check
alone was insufficient: removing an entry and decrementing its count could pass.
The independent manifest plus a synchronized-deletion regression now rejects
that case, renaming, missing shards and missing lessons.

### Near-duplicate metric

Similarity uses character 4-gram shingles over the whitespace-normalized source
(punctuation and structural markers retained), with Jaccard ≥ 0.85 flagged. A
token-set metric was rejected during authoring because `- a\n- b` and
`> - a\n> - b` collapse to the same token set and produced false positives.

### Evidence (2026-10-22)

| Command | Result | Artifact |
|---|---|---|
| `dart run tool/verify_note_content.dart` | 220 examples / 22 lessons, `结论：通过`, exit 0 | `build/offline-note/verify-note-content.log` |
| `dart analyze lib test` | `No issues found!` | `build/offline-note/content-expansion-analyze.log` |
| `flutter test test/note_content_test.dart` | `All tests passed!` (+28) | terminal |
| `flutter test` (whole repo) | `+185 -4`; all four failures live in **other workers' in-flight** files (`test/markdown_tools_test.dart`, `test/offline_workspace_test.dart`) | `build/offline-note/content-expansion-test.log` |

What `test/note_content_test.dart` proves:

- enumerates the whole inventory from disk, runs the validator, requires zero
  issues, and binds counts and IDs to the independent reviewed manifest;
- all 220 expected-HTML fragments present, all forbidden fragments absent;
- whole-library render contains no remote image `src`, no `<script>`, no CDN;
- every tutorial `exampleIds` reference resolves, and each lesson explains ≥ 60
  characters and has exercises with answers;
- all 29 canonical languages present in fences and `CodeHighlighter.resolve`
  agrees with each `expectedFenceLanguage`;
- reverse cases prove the validator is not a rubber stamp: duplicate id, wrong
  expected HTML, shard-count truncation, near-duplicate template variant,
  unknown lesson example id, and empty inventory all fail;
- `NoteContentRepository` satisfies the core contract (`ContentFilter`,
  `LocalContentAdapter`, `ContentCatalogValidator`) and `ContentCatalog.fromJson`
  parses the same documents;
- every example and every lesson code sample renders in the real
  `MarkdownPreview` with no exception, with expected visible text, task-checkbox
  counts, tables and `data:` image decoding asserted.

### Deliberate non-claims

- Host `flutter test` rendering is **not** OHOS device evidence.
- Fenced code is displayed, never executed; examples only assert which
  highlighter language a fence resolves to.
- Remote images/links are asserted to be *blocked/degraded*, not to work.
- Asset registration, HAP packaging and device runs remain root's gate.

## Final reviewed host evidence

Supersedes interim 28-test/count-only claims above: content suite **33 passing**;
root full suite **264 passing**; CLI **220/220 examples, 4 tutorials/22 lessons**.
Every fence body must be completely visible, heading anchors/table dimensions/
task states are checked, complete HTML documents remain offline, and PNGs must
decode to an actual frame (widget/provider existence alone is insufficient).
Literal entity text, unsupported TeX environments and unique suffix anchors have
additional cross-renderer regressions. Root HAP inspection verifies all nine
bundled JSON files byte-for-byte against source. No device-rendering claim is made.
