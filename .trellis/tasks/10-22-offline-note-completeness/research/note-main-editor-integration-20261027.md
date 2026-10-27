# Main editor and native startup integration, 2026-10-27

The user reported two product gaps after the signed package checkpoint.
OHOS lacked a native startup progress bar.
The project book button opened a second editor for the active Markdown file.
This batch continues the existing in-progress task under R12 and R13.
Remote pushes remain paused.

## Confirmed causes

Note's native Index previously passed only viewId to FlutterPage.
The platform channel lacked startupProgress handling.
The Dart entry did not defer the first engine frame or forward bootstrap progress.
Other local language products already used the embedding's native splash builder.

The project editor's book action created a DocumentToolRequest with a source string.
It pushed MarkdownWorkspace, which created a separate controller and undo history.
Saving copied that source back to the project editor.
Embedding that widget without changing ownership would retain the duplicate buffer.

## Implementation boundary

Native changes stay in Note's entry, progress helper and native startup files.
AppStorage retains the latest finite progress value before the native view mounts.
The actual bootstrap callbacks drive progress without fixed startup delays.
First-frame release waits for the ready layout and runs in a finally block.
External-document readiness and offline platform refusals remain separate.

The main editor integration keeps core OpenFile resources authoritative.
The new product contribution wraps the existing source widget.
It adds no second source editor or project-file editing route.
Note contributes the outline, preview modes, formatting bar and document actions.
The existing main More menu receives the product actions.
Core save, owner validation, diagnostics, find and tab history retain ownership.

The latest user request authorizes the required narrow core editing seam.
Coordination notice1043 records the exact two core paths.
It has no coordinator acknowledgement and is not an SDK or device grant.
Root reviews candidate copies and checks captured baselines before applying them.
Other shared-core WIP remains outside this batch.

Root subsequently applied the independently reviewed two-file candidate.
Both actual core baselines still matched before application.
The applied hashes are recorded in `note-inline-editor-api-20261027.md`.
Targeted analysis of those core files exited0 with no issues.
Tool chunk91f55b records that result in2.8541934 seconds.

## Actual startup validation

Root ran these commands against the changed source:

```text
node tool/verify_native_document_bridges.cjs
<flutter-ohos-sdk>/bin/flutter.bat test --no-pub --concurrency 1 test/ohos_startup_test.dart
```

The actual-handler harness exited0 in0.6304812 seconds, tool chunk796478.
It passed document ordering, picker permissions and offline platform checks.
Its new startup assertions passed retained updates, finite bounds, invalid input refusal and engine reset.

The focused Flutter run exited0 in3.8104781 seconds, tool chunk69977a.
All six tests passed.
They cover ready-page layout before release, initialization failure, missing handler,
platform error, pending channel replies and bounded finite progress.
These are host behavior results.
They do not prove ArkUI compilation or visibility on a device.

## Actual controller validation

The first adapter run failed one selection assertion.
The fixture treated the fold end as inclusive.
The installed fork uses an exclusive end.
The corrected fixture now proves both visible and physical line indices.

Independent Pi4 review also found a real folded-parent data-loss risk.
A multiline replacement can rebuild its parent without folded children.
The adapter now expands the affected parent before replacing its range.
The regression preserves hidden text through the edit, undo and redo.
Live read-only checks and valid collapsed composition also refuse edits.

Root reran the focused controller gate after that correction:

```text
<flutter-ohos-sdk>/bin/flutter.bat test --no-pub --concurrency 1 test/main_document_adapter_test.dart
```

The run exited0 in2.9173852 seconds, tool chunk1a18a6.
All seven tests passed.
They cover multiline commands, CRLF, CR, reverse UTF-16 selection,
folded navigation, folded-parent insertion, undo and composition refusal.
Uniform line endings retain the existing core format.
Mixed line endings retain the existing single-format core limitation.

## Composed verification

Root ran the final composed gate against the actual project editor:

```text
flutter test --no-pub --concurrency 1 --timeout 30s test/main_markdown_editor_test.dart test/note_main_editor_integration_test.dart
dart analyze lib test tool
dart run tool/verify_note_content.dart
```

All 17 product widget cases and four real project cases passed.
Session91426 reached actual exit0, tool chunk828b8a.
The log is `build/note-main-editor-20261027/note-focused-final.log`.
The real project cases preserve controller/delegate identity and one-step undo.
They cover unsaved preview, outline, narrow and low-height layout, tab isolation,
per-file focus and focused Ctrl+S through the original disk save owner.
The product cases cover active IME, real soft-keyboard action and input delta,
persisted preferences, alias imports, help anchors and revoked image-import owners.

Analysis exited0 with no issues, tool chunka80ec2.
The content validator exited0, tool chunkd222e5.
It checked220 examples and all22 lessons in four tutorials.
Logs retain these results under `build/note-main-editor-20261027/`.

The earlier failures were repaired rather than omitted.
Widget cleanup now runs before callback return and timer invariants.
Real-zone teardown does not await a cached fake-zone cleanup Future.
Preference and history fixtures observe actual completion while pumping both zones.
The project test also exposed a product focus bug.
The vendor's outside-tap handler blurred the editor when the toolbar was tapped.
That collapsed selection and added an unwanted undo-history entry.
The toolbar now joins `CodeEditorTapRegion` and retains `ExcludeFocus`.
The same strict undo test passed after this change.
Temporary phase and undo traces were removed before the final gate.

The full Note suite is recorded in the final result section below.
Native ArkUI packaging and actual device cold startup remain pending.
The earlier signed package cannot represent these later source changes.
No HDC transfer or installation belongs to this source correction.

## Final full-suite result

Root completed the final current-workspace gate:

```text
dart analyze lib test tool
flutter test --no-pub --concurrency 1
```

Analysis found no issues.
All433 Flutter tests passed in1:09.
The actual invocation reached terminal exit0 in session92200, tool chunk8b1ec7.
Logs are `note-analysis-final-v2.log` and `note-full-final-v3.log`
under `build/note-main-editor-20261027/`.
No test was skipped to obtain this result.
The complete244-case renderer inventory also passed within the suite.
These are host tests against the current workspace, including retained drafts.
They do not establish OHOS packaging or device acceptance.

The first complete attempts exposed additional existing-fixture assumptions.
Consumer and named-workspace tests now load isolated `autoSave:false` preferences.
Their original disk-byte and dirty-buffer assertions remain intact.
Audit fixtures drive real codec work and fake frame timing without deadlock.
The help-image oracle now explicitly expects the authored local data PNG.
Remote-resource refusals and actual image/glyph assertions remain intact.
The recent-file fixture advances the real registry-query zero-duration timer.

The two footnote failures came from invalid lazy-continuation fixtures.
The installed `FootnoteDefSyntax` ends a footnote at an unindented `[` line.
The HTML tests now prefix the intended continuation with ordinary text.
An additional boundary test checks the unindented-bracket behavior.
All71 diagnostics tests passed.
The production diagnostics file remains byte-identical to its captured baseline:
`d26bad114f1ce72999342736f44ca84f40e53d9c919a594d60fd2a59ae4adc1b`.
Those diagnostics and recent-file draft tests remain with their existing WIP.
The local commit does not absorb their broader product-source drafts.

## Shared-core evidence

The first core freeze passed the complete suite with991 passes and two skips.
That run took4:02 and ended with actual session4819 exit0.
The later reviewed IME and per-file focus delta passed analysis of both files.
Its21 targeted core regressions passed in24 seconds, session43178 exit0.
The final files match the reviewed hashes in the adjacent API record.
Unrelated whole-file formatting changes were removed before this freeze.
No other shared-core WIP belongs to this batch.
The reviewed two-file core change is committed locally as `95033e1`.

## Commit boundary

The core commit contains only `studio_profile.dart` and `editor_page.dart`.
The Note commit contains the four new main-editor source files and their tests.
It also includes the narrow main wiring, image-import owner guard and dependency.
Existing consumer and named-workspace fixtures now disable automatic saves.
The audit fixture preserves real frame and codec assertions.
The local help PNG and its explicit baseline oracle form one reviewed unit.
The new UI requires `NoteDocumentIO.isLocalFilePath`.
Its minimal commit dependency comprises that helper, its policy import,
`_hasUriScheme` and `_probe`.
Provider/read/write rewrites in the same working file remain separate WIP.
EntryAbility staging includes startup resets and the progress branch only.
Its unrelated protocol-router draft remains separate WIP.
Remote pushes remain paused by the user's explicit instruction.

The four original Herdr Pi panes provide independent startup, feature-parity,
controller-adapter and test-acceptance reviews.
Root observed real request failures in Pi2 and Pi5.
Pi2 resumed after automatic compaction.
Root resubmitted Pi5's task after its connection retries were exhausted.
Successful submission is not a completed review.
