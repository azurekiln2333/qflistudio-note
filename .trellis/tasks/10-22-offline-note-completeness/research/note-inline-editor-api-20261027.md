# Main Markdown editor: candidate core seam

## Scope and status

This section records the first candidate freeze for R13, dated 2026-10-27.
The later applied IME correction below supersedes its source hashes.
The candidate lives in `build/note-main-editor-20261027/core-candidate/`.
It changes only proposed copies of `lib/services/studio_profile.dart` and
`lib/editor/editor_page.dart` from `../qflistudio-core`.
The implementer has not edited the actual shared-core files.
Root owns baseline reconciliation, application, execution gates and commits.

The user authorized the necessary narrow main-editor seam.
Root published coordination request1043.
This document does not claim a C coordinator acknowledgement of that request.
Any conflicting ownership or changed baseline must be reconciled before application.

## Frozen files

| Relative core path | Baseline SHA256 | Proposed SHA256 |
| --- | --- | --- |
| `lib/services/studio_profile.dart` | `0368fe6860309229369814dedd656ec370f47d2db7f6f3d9e0141cd5cda9c81c` | `c4fd0b37af20d66ff25844f3f8062e7b17a11623da25a608478e4eaf3a3a87f5` |
| `lib/editor/editor_page.dart` | `8549c7e4d00692c27876636d436811100a231d04cb842f263d50eaaab7c07ca4` | `e5701596b7a2919c8d48c2316587452aada9bf088bf815443d39b58b35292d7e` |

`core-inline-editor.patch` SHA256:
`2500fc81db4f7a88d5544b51552dc722115f361ec2d580f2b15d6af6a4404111`.
Both proposed files use LF, matching the captured baselines.
`manifest.json` records lengths, hashes and actual-source baseline comparisons.

## Public API

`StudioProfile` adds this optional constructor argument and field:

```dart
final InlineDocumentEditor Function(InlineDocumentRequest request)?
    inlineDocumentEditorFactory;
```

The factory applies to the profile's `supportedFileExtensions`.
Core creates one contribution per live `OpenFile`.
A null factory or an unmatched extension keeps the existing editor path.

```dart
abstract class InlineDocumentEditor extends ChangeNotifier {
  Widget build(BuildContext context, Widget sourceEditor);

  List<InlineDocumentAction> get actions => const [];
  List<InlineDocumentAction> get menuActions => const [];
  Map<Type, Action<Intent>> get shortcutOverrideActions => const {};
  TextStyle? get sourceTextStyle => null;
  ValueChanged<double>? get onSourceFontSizeChanged => null;
  bool? get sourceHighlightEnabled => null;
  bool get showCoreSymbols => false;
  bool get showCoreStatus => false;
}
```

The supplied `sourceEditor` is the existing core `CodeEditor`.
The contribution must place that widget in its layout.
It must not create a second source controller or editor route.
Changes to contribution state or preferences must call `notifyListeners()`.
Its `AnimatedBuilder` rebuilds both the wrapper and the source widget.
This also updates source preferences inside retained tabs.

`actions` appends product icons to the current main app bar.
Products should keep this list short at narrow widths.
`menuActions` prepends entries to the existing main More menu.
There is no second product More popup in core.
Core captures the originating file and rejects stale action invocation after
that file closes or another tab becomes active.

```dart
class InlineDocumentAction {
  const InlineDocumentAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.invoke,
    this.enabled = true,
  });

  final String id;
  final String label;
  final IconData icon;
  final FutureOr<void> Function(BuildContext context) invoke;
  final bool enabled;
}
```

Each action ID must be stable and unique within its list.
Core uses `inline-action-ID` and `inline-menu-ID` keys.
The main menu dispatch value is `inline:ID`.

`shortcutOverrideActions` spreads after `editorShortcutOverrides(controller)`.
The existing core override handles only `CodeShortcutDeleteIntent`.
Product overrides therefore reach the inner editor shortcut dispatcher.
The product must preserve read-only, source-focus and IME composition guards.

`sourceTextStyle == null` preserves core typography.
A non-null style replaces source typography, including its font family.
A null font family in that replacement uses the platform default.
Its font size also applies to the source line numbers.
A product that specifies a font size supplies `onSourceFontSizeChanged`.
Core captures this callback when a pinch starts and sends each pinch update.
The callback must update and persist the product preference.
Core rejects updates after the captured document or contribution is gone.
Without a callback, core retains its existing font persistence path.

`sourceHighlightEnabled == false` disables the source code theme.
Null and true retain core's configured highlighting policy.
This does not disable diagnostics or mutate source.

## Borrowed live resources

`InlineDocumentRequest` has these fields and live getters:

```dart
final String path;
final String name;
final String projectPath;
final bool readOnly;
String get encoding;
bool get dirty;
final CodeLineEditingController controller;
final FocusNode focusNode;
final CodeScrollController scrollController;
final CodeFindController findController;
final Future<String?> Function() save;
final Future<String?> Function(String path) openFile;
final VoidCallback showProblems;
final VoidCallback showOutput;
final ValueChanged<String> recordOutput;
final bool Function() isAvailable;
final ValueChanged<bool> setFocusMode;
```

The constructor receives `readEncoding` and `readDirty` callbacks for the getters.
Core owns and disposes the controller, focus, scroll and find resources.
The contribution removes its listeners but must not dispose those resources.
Core retains contributions through tab switching and disposes them on file close
or page disposal.

`isAvailable()` rejects closed, disposed and orphaned-owner states.
The product must recheck it around asynchronous commands.
`save()` calls core's existing save logic for this exact `OpenFile`.
It preserves owner checks, captured revision, task activity and cloud behavior.
It returns an error string on refusal or failure, and null on success.

`openFile(path)` accepts a local path or a project-relative local path.
It rejects UNC paths and nonlocal URI schemes before filesystem access.
Core selects the longest matching registered local owner root.
It verifies lexical containment and resolved physical containment.
It rechecks the source and target owner after asynchronous probes.
The actual open uses core owner metadata and its existing cancellation guard.

`recordOutput` appends exact chunks to core's bounded output buffer.
The caller includes any required line ending.
`showProblems` and `showOutput` reuse the existing panels.
`setFocusMode(true)` hides app bar, tree, tab bar, symbols and status chrome.
The product must show an exit control inside its own layout.
Switching the active document clears core focus mode.

## Product command contract

Preview, outline and statistics read unsaved text from the borrowed controller.
Document commands translate whole-document UTF-16 ranges into line selections.
The adapter must account for folded lines and the existing line-break style.
It must use the controller's undo transaction APIs.
`CodeLineEditingController.edit(TextEditingValue)` is line-local IME handling.
It is not a whole-document replacement API.
No snapshot buffer may become the owner of dirty state, undo, find or save.

## Static verification and pending execution

The implementer compared the actual shared-core files with captured baselines.
Both original hashes still matched at candidate freeze.
`git apply --check` accepted the patch against actual shared core with exit0.
`git diff --no-index --check` found no whitespace errors in either candidate.
Its exit1 reports file differences.
Git also printed CRLF conversion warnings.
`python scripts/ste-lint-zh.py` passed for this API document with zero findings.

No formatter, analyzer, compiler, Flutter test, SDK build or device command ran.
Static review cannot establish runtime acceptance.
Root must verify the composed product against the real controller before commit.
Coverage must include preview and outline from unsaved text, undo and selection,
smart-list shortcuts, IME composition, read-only history, orphan save refusal,
multiple tabs, preference changes in retained tabs, pinch resizing, focus exit,
narrow widths and keyboard-height layouts.

The native OHOS startup change belongs to another worker.
It is not part of this core candidate or its evidence.

## Later applied IME and focus correction

Mobile IME actions bypass the source shortcut dispatcher.
The final contribution adds `VoidCallback? get onSourceNewLine => null`.
Core caches one forwarding controller per contribution.
`CodeEditor.controller` is that wrapper.
Its public `delegate` is the exact original `OpenFile.controller`.
The wrapper stores no separate source or undo history.
The callback edits the original controller to avoid recursion.
Null retains the original newline behavior.
Cleanup removes only the wrapper's listeners.
It never calls the destructive base delegate disposal.

Core now retains focus mode in a set of file sessions.
Switching tabs updates the outer chrome without clearing the product's state.
Each session retains its own flag until exit or file close.
This supersedes the earlier description of clearing focus on tab switch.

Root applied this independently reviewed correction after exact baseline checks.
The final source hashes are:

| Core file | SHA256 |
| --- | --- |
| `lib/services/studio_profile.dart` | `ed0c836c80276504210ba7cef24da6047221d350963879d910811a29828e11ae` |
| `lib/editor/editor_page.dart` | `cd556c657f689b0d223882bd66271aeb9d88879da644e0d6a85a03d7b1506eab` |

The combined delta patch hash is
`d82ed3fb7575e54c9b58592562d90b80599ba7cf1cf8a0427224106f1d0aa94c`.
Root removed unrelated whole-file formatter changes before finalizing scope.
The reviewed source bytes above remain authoritative.
Current execution results belong in `note-main-editor-integration-20261027.md`.
