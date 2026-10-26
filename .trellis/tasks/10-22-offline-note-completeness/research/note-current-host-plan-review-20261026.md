# Note current host plan review (2026-10-26)

Historical plan snapshot. The current launch design is recorded in
`INPUT-REPAIR.md` and `note-host-supervisor-source-review-20261026.md`.
Those later reports replace the wrapper commands below with pinned direct
snapshot vectors and bounded child environment settings. Known cache-route
refusal is not a general network sandbox. Root withdrew protocol request857 at
global870. The current source candidate has no execution grant or READY claim.

Read-only source and verification-plan review. No Dart/Flutter execution, no SDK, compiler,
build, device or core write, no host acceptance or reservation, no commit. English is used;
`scripts/ste-lint-zh.py` does not apply. Owner of this file only.

This is a **plan review, not a readiness claim**. Pi2 (document/recent), Pi4 (highlighting) and
the native diagnostic worker are still changing source, so any host run started now would be
invalidated by the next edit.

## 1. Environment facts (verified by reading, not by running)

| Fact | Value | Evidence |
| --- | --- | --- |
| Host Flutter / Dart | `<flutter-ohos-sdk>\bin\flutter`, `...\bin\dart`, Dart 3.11.5 | `where.exe flutter`, `bin/cache/dart-sdk/version` |
| Flutter resolved by pub | `file:///<flutter-ohos-sdk>/packages/flutter` | `.dart_tool/package_config.json` |
| Declared SDK range | `sdk: ^3.11.5` (Dart 3.11.5 satisfies it) | `pubspec.yaml` |
| Core and editor wiring | `qfli_studio_core` path dep, `re_editor` path override into core `vendor/` | `pubspec.yaml` |
| Line endings | working files LF-only; `core.autocrlf=true`, `core.eol` unset | byte scan, `git config` |
| Analyzer config | `package:flutter_lints/flutter.yaml`, `vendor/**` excluded | `analysis_options.yaml` |

The host engine is the **OHOS fork**. A host widget-test pass is therefore a pass on that fork's
host engine, not an OHOS device or target runtime result.

## 2. Pi2 claim verification: `NoteStore.writing` "pre-existing getter issue"

**Claim does not reproduce. There is no pre-existing issue, and HEAD already satisfies the
test.** The tests supply the member themselves; production `NoteStore` is not required to
declare it.

Evidence:

| Location | Content | Status |
| --- | --- | --- |
| `test/markdown_tools_test.dart:21` | `bool writing = false;` inside `class _TrackingNoteStore extends NoteStore` (`:18`) | HEAD (file is byte-identical to HEAD; `git diff --stat` empty) |
| `test/markdown_tools_test.dart:25,29` | sets `writing = true` / `false` around `super.touch(location)` in the `touch` override (`:23-31`) | HEAD |
| `test/markdown_tools_test.dart:580,588` | `store.writing` read in the wait loop and the assertion | HEAD |
| `lib/document/note_store.dart:52` | `class NoteStore extends ChangeNotifier`; members are `recent`, `loaded`, `load`, `touch`, `remove`, `clearRecent`, `updatePreferences` | HEAD (unmodified) |
| `offline_workspace_test.dart:13,17,21,102,111` | the same self-declared `bool writing` pattern | HEAD |

`grep` for `writing` across `lib/` finds only an unrelated comment in
`lib/audit/note_device_audit.dart:904`. No `get writing`, `bool writing`, or `void writing` exists
anywhere in `lib/` or in `qfli_studio_core/lib/`.

Because the field is declared on the subclass and `store` is typed `_TrackingNoteStore`, the reads
resolve locally and no base-class member is needed. HEAD already has this, so the claim is false
as stated. The only residual, non-blocking observation: `_TrackingNoteStore.touch` only observes
writing for calls made on that instance, which is fine here because the tests construct and pass
that instance.

## 3. Source-level compile risks

Checks performed (all read-only):

1. **Import resolution.** Every relative, `package:qfli_note`, `package:qfli_studio_core` and
   `package:re_editor` import and every `part` directive across `lib`, `test`, `tool` resolves to
   an existing file. Result: all resolve.
2. **Version-sensitive supertype.** `abstract base class IOOverrides` (Dart 3.11.5,
   `bin/cache/dart-sdk/lib/io/overrides.dart:32`). `test/note_recent_offline_test.dart:16`
   declares `base class _FileProbeCounter extends IOOverrides`, which is **required** and correct;
   the `createFile` / `createDirectory` signatures (`:217`, `:189`) match the overrides used.
   A plain `class` here would be a compile error. This is correct now but is bound to the SDK's
   `base` modifier.
3. **Token and model visibility.** `test/markdown_indented_highlighting_test.dart` imports only
   `md_highlight_controller.dart`, and `MdToken` is declared in that same file (`:6`), so the
   import is sufficient. `MarkdownDiagnostic` is in `md_diagnostics.dart:22`.
4. **Diagnostics API surface.** Members the diagnostics tests call
   (`analyze`, `codes`, `countBySeverity`, `countSeverities`) all exist, including
   `static const List<String> codes` (`md_diagnostics.dart:100`). No missing member.
5. **Lint trigger scan.** The lint that previously failed the gate is
   `curly_braces_in_flow_control_structures`. Scanning the changed and new files for multi-line
   brace-less `if`/`for`/`while` produced only **collection-literal** `if`/`for` elements
   (`md_diagnostics.dart:365-370`, `:553-565`; `note_hub_page.dart:192,225,241,260,265,281`;
   test helpers at `markdown_diagnostics_test.dart:470,663`,
   `markdown_indented_highlighting_test.dart:38`, `note_document_offline_test.dart:252`).
   Collection elements are not flow-control statements and are not flagged. The repo-wide count
   of that shape is 82, all of the same collection-element kind, which matches the historical run
   reporting only four unrelated infos.
6. **Symbol existence.** `NoteDocumentIO.isLocalFilePath` (`note_document.dart:135`),
   `AppPaths.isDesktop` (used at `note_document.dart:90`), `DesktopFileAssociation`
   (`file_association.dart:14`), `readUri` / `writeUri` / `takePending` channel methods all exist.

**No blocking compile risk found in the current tree.** Two things to keep in view:

- **R1 (gate, not compile):** `dart analyze` is reported to fail on infos, not only errors. The
  recorded 2026-10-24 run exited 1 with four info-level lints. The gate therefore needs a clean
  analyze, and any new info in the still-changing files will fail it.
- **R2 (environment):** the host run uses the OHOS-forked Flutter/Dart from `flutter_ohos`, so
  results are scoped to that toolchain. Do not present them as a stock-Flutter or target result.

## 4. Proposed smallest meaningful host command sequence

Run only after the three owners freeze. Each stage is a separate terminal check so a failure
cannot masquerade as a pass of a later stage.

**Stage 0 — resolve (offline only, hard stop).**
The former draft used `flutter pub get --offline`. It did not prove that the
wrapper performs no network access. Do not execute that wrapper from this plan.
The later input design binds the executable, snapshot, both package graphs and
runtime inputs. It preserves Flutter wrapper flags in direct pinned vectors.
Offline resolution failure stops the gate. No online fallback is permitted.
Neither source reading nor those environment settings establish a general
network sandbox. Actual execution remains pending a separate fresh grant.

**Stage 1 — format only owned files.**
`dart format <owned files>` (per-owner subsets; union is the 10 modified plus 3 new files:
`lib/document/note_document.dart`, `lib/document/external_open.dart`,
`lib/markdown/md_diagnostics.dart`, `lib/markdown/md_highlight_controller.dart`,
`lib/workspace/note_hub_page.dart`, `lib/workspace/cheat_sheet.dart`,
`test/external_open_test.dart`, `test/markdown_diagnostics_test.dart`,
`test/markdown_highlighting_test.dart`, `test/markdown_offline_test.dart`,
`test/note_document_offline_test.dart`, `test/note_recent_offline_test.dart`,
`test/markdown_indented_highlighting_test.dart`).
Formatting must not touch files another owner has not frozen. Expect no content change if the
files are already formatted; a diff here means the earlier stages were run on unformatted source.

**Stage 2 — focused offline-document / recent / external-open tests.**
`flutter test --no-pub --concurrency 1 test/note_document_offline_test.dart test/note_recent_offline_test.dart test/external_open_test.dart`
Covers the Pi2 boundary: UNC/network locations must not be probed, must not enter the native
channel, must be removed, and must not open the workspace; local files must still open.

**Stage 3 — focused diagnostics / highlighting / image tests.**
`flutter test --no-pub --concurrency 1 test/markdown_diagnostics_test.dart test/markdown_highlighting_test.dart test/markdown_indented_highlighting_test.dart test/markdown_offline_test.dart`
Covers the Pi4 highlighting and diagnostics surface plus the offline image provider/decode
regression. `--concurrency 1` keeps the real-file-IO widget tests from contending.

**Stage 4 — named-workspace and offline-workspace regression.**
`flutter test --no-pub --concurrency 1 test/note_named_workspace_test.dart test/offline_workspace_test.dart`
These are the previously gated core-consumer regressions and are cheap to re-confirm.

**Stage 5 — current full suite.**
`flutter test --no-pub --concurrency 1`
Do **not** reuse 285 as the expected denominator: the tree now holds 21 test files with roughly
95 `testWidgets` and 224 `test` call sites. Record the actual count and name any skip.

**Stage 6 — static analysis.**
`dart analyze lib test tool`
Pass criterion is a clean exit with zero issues, not "no errors". Any info fails this gate per R1.

**Stage 7 — content validator.**
`dart run tool/verify_note_content.dart`
Add `--json` when a machine-readable report is needed. This validates the full authored inventory
through the real export pipeline; it is the pure-Dart content gate, distinct from
`test/note_content_test.dart`.

## 5. Explicit non-goals

Not in this plan and not implied by any stage above: `python tool/verify_note_package.py`
(needs a HAP), Android compile or negative control, OHOS build, signing or inspection, any device
or emulator interaction, and any full `tool/ohos` suite or failure injection. Those remain
separate gates with their own reservations.

`node tool/verify_native_document_bridges.cjs` is **also excluded**. It is not a static or
no-SDK check: it runs actual SDK transpilation and a harness per the backend spec, so it belongs
to a separate backend/SDK gate, not to this host-only sequence.

## 6. Limits

- No command in this plan was executed. All statements are static source review.
- The compile-risk checks cover import resolution, supertype modifiers, token/model visibility,
  diagnostics members, lint-trigger shapes and channel symbols. They are not a substitute for
  `dart analyze`, which is stage 6 for exactly that reason.
- Source is still changing, so any run must be followed by a before/after hash check on the exact
  inputs; a clean result on a moving tree proves nothing.
- Cross-check: `test/note_recent_offline_test.dart` currently hashes to
  `sha256:c205c892a1f5…`, matching the digest recorded in
  `note-offline-boundary-current-20261026.md:94`, so that report's reference is still current.
