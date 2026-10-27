// Integration acceptance for the note main editor surface.
//
// Owned by the read-only acceptance review lane for
// `.trellis/tasks/10-22-offline-note-completeness`.
//
// These tests mount the REAL core `EditorPage` with the REAL `noteProfile`
// (`inlineDocumentEditorFactory: MainMarkdownEditor.new`) and drive the REAL
// product surface (`MainMarkdownEditor`) around the REAL shared
// `CodeEditor` / `CodeLineEditingController`.
//
// No `skip:` and no null-factory guard: the integration has landed, so a
// regression must fail here loudly rather than be conditionally skipped.
//
// NOT EXECUTED at authoring time: no Dart/Flutter/SDK/HDC/device run was
// performed for this revision. Authored source is not execution proof.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/main.dart' show noteProfile;
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/workspace/markdown_workspace.dart';
import 'package:qfli_studio_core/editor/editor_controller.dart';
import 'package:qfli_studio_core/editor/editor_page.dart';
import 'package:qfli_studio_core/editor/editor_problems_bar.dart';
import 'package:qfli_studio_core/editor/open_file.dart';
import 'package:qfli_studio_core/editor/project_history.dart';
import 'package:qfli_studio_core/i18n/studio_localizations.dart';
import 'package:qfli_studio_core/models/project.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:qfli_studio_core/store/auth_store.dart';
import 'package:qfli_studio_core/store/project_store.dart';
import 'package:qfli_studio_core/store/settings_store.dart';
import 'package:re_editor/re_editor.dart';

const _entryName = 'README.md';

// Line 0: heading, line 1: blank, line 2: body paragraph, line 3: blank.
const _initialSource = '# 初始标题\n\n第一段正文。\n';
const _bodyLine = 2;
const _bodyLineLength = 6; // '第一段正文。'

const _dirtyHeading = '未保存的标题';
const _dirtySecond = '第二节';
const _dirtySource = '# $_dirtyHeading\n\n## $_dirtySecond\n\n正文。\n';

// Drafts for the two-tab regression. Each must reach only its own file.
const _firstDraft = '# 首个草稿\n\n只属于第一个文件。\n';
const _secondDraft = '# 第二个草稿\n\n只属于第二个文件。\n';
const _secondEntryName = 'nested/detail.md';
const _secondEntrySource = '# Nested\n';

// Stable product keys (see lib/workspace/main_markdown_layout.dart).
const _kEditor = ValueKey('main-markdown-editor');
const _kToolbar = ValueKey('main-markdown-toolbar');
const _kModePreview = ValueKey('main-markdown-mode-preview');
const _kOutline = ValueKey('main-markdown-outline');
const _kExitFocus = ValueKey('main-markdown-exit-focus');
const _kBold = ValueKey('main-markdown-tool-加粗 (Ctrl+B)');
const _kUndo = ValueKey('main-markdown-tool-撤销 (Ctrl+Z)');
const _kRedo = ValueKey('main-markdown-tool-重做 (Ctrl+Y)');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory storageRoot;
  late PathProviderPlatform previousPaths;
  StudioProfile? previousProfile;
  late _Fixture fixture;
  var sequence = 0;

  setUpAll(() async {
    storageRoot = await Directory.systemTemp.createTemp('note_main_editor_');
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryPaths(storageRoot.path);
  });

  setUp(() async {
    previousProfile = StudioProfile.current;
    StudioProfile.current = noteProfile;
    // A fresh project root per test: its own README.md and its own
    // history.json, so no debounced history write or autosave from a previous
    // test can race this test's session restore.
    sequence++;
    fixture = await _Fixture.create(storageRoot, sequence);
  });

  tearDown(() async {
    StudioProfile.current = previousProfile;
    await _deleteWithRetry(fixture.projectDirectory);
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = previousPaths;
    await _deleteWithRetry(storageRoot);
  });

  testWidgets(
    'main editor shares one controller and edits, undoes and redoes from the product toolbar',
    (tester) async {
      _useSurface(tester, const Size(1200, 900));
      addTearDown(() => fixture.cleanup(tester));
      try {
        expect(
          noteProfile.inlineDocumentEditorFactory,
          isNotNull,
          reason:
              'noteProfile must publish the main editor inline contribution.',
        );

        await fixture.mountEditor(tester);
        final file = _editor(tester).current!;
        expect(file.name, _entryName);
        expect(file.controller.text, _initialSource);

        // ---- shared controller identity: one buffer, wrapped once ----
        // Core wraps the platform input path in a stable
        // CodeLineEditingControllerDelegate that targets the original
        // OpenFile controller. The editor must therefore expose that delegate,
        // and the delegate must point at the very same OpenFile buffer.
        final codeEditorFinder = find.byType(CodeEditor);
        expect(codeEditorFinder, findsOneWidget);
        final codeEditor = tester.widget<CodeEditor>(codeEditorFinder);
        final editorController = codeEditor.controller;
        expect(
          editorController,
          isA<CodeLineEditingControllerDelegate>(),
          reason:
              'The main editor must drive CodeEditor through the stable '
              'CodeLineEditingControllerDelegate seam, not the bare buffer.',
        );
        final delegate = editorController as CodeLineEditingControllerDelegate;
        expect(
          identical(delegate.delegate, file.controller),
          isTrue,
          reason:
              'The delegate must target the original OpenFile controller. '
              'A different target would be a second buffer.',
        );

        // Find/focus/scroll resources stay the original core instances.
        expect(identical(codeEditor.focusNode, file.focusNode), isTrue);
        expect(
          identical(codeEditor.scrollController, file.scrollController),
          isTrue,
        );
        expect(
          identical(codeEditor.findController, file.findController),
          isTrue,
        );

        // The delegate is a view over the same document, not a copy.
        expect(delegate.text, file.controller.text);
        expect(delegate.value, same(file.controller.value));
        expect(delegate.codeLines, same(file.controller.codeLines));
        expect(
          delegate.selection.baseIndex,
          file.controller.selection.baseIndex,
        );
        expect(
          delegate.selection.baseOffset,
          file.controller.selection.baseOffset,
        );

        // ---- the removed standalone route is not reachable here ----
        expect(find.byType(MarkdownWorkspace), findsNothing);
        expect(find.byTooltip('编辑与预览'), findsNothing);
        expect(find.byIcon(Icons.chrome_reader_mode_outlined), findsNothing);

        // ---- the product surface wraps the core editor ----
        expect(find.byKey(_kEditor), findsOneWidget);
        expect(find.byKey(_kToolbar), findsOneWidget);

        // ---- toolbar edit over the shared buffer ----
        // Finish input activation before measuring the command's undo boundary.
        file.focusNode.requestFocus();
        await tester.pump(const Duration(milliseconds: 20));
        // Select the body paragraph after focus has settled.
        file.controller.selection = const CodeLineSelection(
          baseIndex: _bodyLine,
          baseOffset: 0,
          extentIndex: _bodyLine,
          extentOffset: _bodyLineLength,
        );
        await tester.pump();
        expect(file.dirty, isFalse);

        final bold = find.byKey(_kBold);
        expect(bold, findsOneWidget);
        expect(
          tester.widget<IconButton>(bold).onPressed,
          isNotNull,
          reason: 'The bold tool must be enabled for a writable document.',
        );
        await tester.ensureVisible(bold);
        await tester.pump();
        // Selection-only setup also participates in the vendor history cache.
        file.controller.clearHistory();
        expect(file.controller.canUndo, isFalse);
        await tester.tap(bold);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          file.controller.text,
          '# 初始标题\n\n**第一段正文。**\n',
          reason: 'The toolbar must edit the shared controller in place.',
        );
        expect(file.dirty, isTrue);

        // The delegate view observes the same edit: one buffer, no copy.
        expect(
          delegate.text,
          file.controller.text,
          reason: 'The delegate must not hold a separate buffer.',
        );

        // ---- undo through the product toolbar ----
        final undo = find.byKey(_kUndo);
        expect(undo, findsOneWidget);
        expect(
          tester.widget<IconButton>(undo).onPressed,
          isNotNull,
          reason: 'Undo must be enabled once the product edit exists.',
        );
        await tester.ensureVisible(undo);
        await tester.pump();
        await tester.tap(undo);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          file.controller.text,
          _initialSource,
          reason: 'The product undo must revert the shared buffer.',
        );
        expect(
          delegate.text,
          _initialSource,
          reason:
              'Undo routed through the original controller must be visible '
              'through the delegate, proving a single undo history.',
        );
        expect(
          file.controller.canUndo,
          isFalse,
          reason: 'One product edit must consume exactly one undo step.',
        );
        expect(file.controller.canRedo, isTrue);
        expect(delegate.canRedo, isTrue);

        // ---- redo through the product toolbar ----
        final redo = find.byKey(_kRedo);
        expect(redo, findsOneWidget);
        await tester.ensureVisible(redo);
        await tester.pump();
        await tester.tap(redo);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(file.controller.text, '# 初始标题\n\n**第一段正文。**\n');
        expect(
          delegate.text,
          file.controller.text,
          reason: 'Redo must also be shared through the single undo history.',
        );

        // A newline typed into the editor goes through the delegate seam and
        // must land in the same original buffer.
        final beforeNewLine = file.controller.text;
        delegate.applyNewLine();
        await tester.pump();
        expect(
          file.controller.text,
          isNot(beforeNewLine),
          reason:
              'applyNewLine through the delegate must reach the original '
              'OpenFile controller.',
        );
        expect(delegate.text, file.controller.text);
      } finally {
        await fixture.cleanup(tester);
      }
    },
  );

  testWidgets(
    'unsaved text drives the live preview and outline navigation without a save',
    (tester) async {
      _useSurface(tester, const Size(1200, 900));
      addTearDown(() => fixture.cleanup(tester));
      try {
        expect(noteProfile.inlineDocumentEditorFactory, isNotNull);

        await fixture.mountEditor(tester);
        final file = _editor(tester).current!;

        // Unsaved edit: this test never calls save.
        file.controller.text = _dirtySource;
        await tester.pump();
        expect(file.dirty, isTrue);

        // ---- unsaved preview ----
        final previewMode = find.byKey(_kModePreview);
        expect(previewMode, findsOneWidget);
        await tester.tap(previewMode);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pump();

        expect(
          find.byType(MarkdownPreview),
          findsWidgets,
          reason: 'Preview mode must render the product preview surface.',
        );
        expect(
          find.textContaining(_dirtyHeading, skipOffstage: false),
          findsWidgets,
          reason: 'The preview must render unsaved text before any save.',
        );
        expect(
          file.dirty,
          isTrue,
          reason: 'Rendering a preview must not clear the dirty flag.',
        );

        // ---- unsaved outline ----
        final outlineAction = find.byKey(
          const ValueKey('inline-action-markdown-outline'),
        );
        expect(outlineAction, findsOneWidget);
        await tester.tap(outlineAction);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.byKey(_kOutline),
          findsOneWidget,
          reason: 'The outline panel must open from the unsaved buffer.',
        );
        expect(
          find.byKey(const ValueKey('main-markdown-heading-0')),
          findsOneWidget,
        );
        final second = find.byKey(const ValueKey('main-markdown-heading-1'));
        expect(
          second,
          findsOneWidget,
          reason: 'The outline must list every heading, not only the first.',
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('main-markdown-heading-1')),
            matching: find.textContaining(_dirtySecond),
          ),
          findsOneWidget,
        );

        // ---- outline navigation moves the shared controller ----
        // '_dirtySource' puts '## 第二节' on line 2.
        await tester.tap(second);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          file.controller.selection.baseIndex,
          2,
          reason: 'Tapping an outline heading must select that heading line.',
        );
        expect(file.controller.selection.baseOffset, 0);
        expect(
          find.byKey(_kOutline),
          findsNothing,
          reason: 'Selecting an outline heading closes the outline.',
        );
        expect(file.dirty, isTrue);
      } finally {
        await fixture.cleanup(tester);
      }
    },
  );

  testWidgets(
    'narrow, low-height and large-text surfaces keep a positive-height editor',
    (tester) async {
      _useSurface(tester, const Size(1200, 900));
      addTearDown(() => fixture.cleanup(tester));
      try {
        expect(noteProfile.inlineDocumentEditorFactory, isNotNull);

        await fixture.mountEditor(tester);
        final file = _editor(tester).current!;

        // ---- large text ----
        final large = StringBuffer();
        for (var line = 0; line < 1500; line++) {
          large.writeln('## 标题 $line\n\n第 $line 段正文内容。\n');
        }
        file.controller.text = large.toString();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          tester.getSize(find.byKey(_kEditor)).height,
          greaterThan(0),
          reason: 'The product surface must keep a positive height.',
        );
        expect(
          tester.getSize(find.byType(CodeEditor)).height,
          greaterThan(0),
          reason: 're_editor asserts when its height reaches zero.',
        );

        // ---- narrow width ----
        tester.view.physicalSize = const Size(600, 800);
        tester.view.devicePixelRatio = 1;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(_kEditor), findsOneWidget);
        expect(
          tester.getSize(find.byType(CodeEditor)).height,
          greaterThan(0),
          reason: 'A 600 px wide surface must still render the source editor.',
        );

        // ---- low height: the product goes compact and sheds optional chrome ----
        tester.view.physicalSize = const Size(600, 150);
        tester.view.devicePixelRatio = 1;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(_kEditor), findsOneWidget);
        expect(
          find.byKey(_kToolbar),
          findsNothing,
          reason: 'Below 180 px the product is compact and omits the toolbar.',
        );
        expect(
          tester.getSize(find.byType(CodeEditor)).height,
          greaterThan(0),
          reason: 'The compact layout must not starve the code view to zero.',
        );

        // ---- recover ----
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(_kToolbar), findsOneWidget);
        expect(tester.getSize(find.byType(CodeEditor)).height, greaterThan(0));
      } finally {
        await fixture.cleanup(tester);
      }
    },
  );

  testWidgets(
    'two tabs keep independent dirty buffers and per-file focus, and focused Ctrl+S writes original bytes',
    (tester) async {
      _useSurface(tester, const Size(1200, 900));
      addTearDown(() => fixture.cleanup(tester));
      try {
        await fixture.mountEditor(tester);
        final editor = _editor(tester);
        final first = editor.current!;
        expect(first.name, _entryName);

        // Newline forwarding delegate for the first document, captured while it
        // is the active view. It must target that file's original controller.
        final firstDelegateBefore = _delegateFor(tester, first);
        expect(
          identical(firstDelegateBefore.delegate, first.controller),
          isTrue,
        );

        // ---- enter focus mode on the first tab (product F11 shortcut) ----
        first.focusNode.requestFocus();
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(_kExitFocus).hitTestable(),
          findsWidgets,
          reason: 'F11 must enter focus mode on the active document.',
        );
        expect(
          find.byKey(_kToolbar).hitTestable(),
          findsNothing,
          reason: 'Focus mode hides the source toolbar.',
        );

        // ---- open the second document: it must not inherit focus mode ----
        final secondPath = p.join(fixture.project.path, _secondEntryName);
        await tester.runAsync(
          () => editor.openPath(
            secondPath,
            ownerProjectPath: fixture.project.path,
          ),
        );
        await tester.pump();
        await _until(
          tester,
          () => editor.files.length == 2,
          'The second document did not open as a second tab.',
        );
        final second = editor.current!;
        expect(second.path, secondPath);
        expect(second.name, 'detail.md');
        expect(
          find.byKey(_kExitFocus).hitTestable(),
          findsNothing,
          reason: 'A newly opened document must render in normal mode.',
        );
        expect(
          find.byKey(_kToolbar).hitTestable(),
          findsWidgets,
          reason: 'The second document keeps its normal toolbar.',
        );

        final secondDelegate = _delegateFor(tester, second);
        expect(identical(secondDelegate.delegate, second.controller), isTrue);
        expect(
          identical(firstDelegateBefore, secondDelegate),
          isFalse,
          reason: 'Each file must get its own forwarding delegate.',
        );

        // ---- independent dirty buffers ----
        first.controller.text = _firstDraft;
        second.controller.text = _secondDraft;
        await tester.pump();
        expect(first.dirty, isTrue);
        expect(second.dirty, isTrue);
        expect(first.controller.text, _firstDraft);
        expect(second.controller.text, _secondDraft);
        expect(first.controller.text, isNot(_secondDraft));
        expect(second.controller.text, isNot(_firstDraft));

        // ---- return to the first tab: its focus mode must be retained ----
        editor.select(0);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(identical(editor.current, first), isTrue);
        expect(
          find.byKey(_kExitFocus).hitTestable(),
          findsWidgets,
          reason:
              'Focus state is retained per document, so returning to the first '
              'tab must still be in focus mode.',
        );

        // The delegate is cached per file and survives the tab round trip.
        final firstDelegateAfter = _delegateFor(tester, first);
        expect(
          identical(firstDelegateBefore, firstDelegateAfter),
          isTrue,
          reason: 'The forwarding delegate is cached per file.',
        );

        // ---- Ctrl+S in focus mode writes the focused original bytes ----
        first.focusNode.requestFocus();
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        await _until(
          tester,
          () => !first.dirty,
          'Ctrl+S did not save the focused document.',
        );

        expect(
          fixture.entry.readAsStringSync(),
          _firstDraft,
          reason:
              'Core owner save must write the focused document\'s original '
              'buffer to its original path.',
        );
        expect(
          fixture.entry.readAsStringSync(),
          isNot(_secondDraft),
          reason: 'The save must not leak the other tab\'s buffer.',
        );
        expect(
          second.dirty,
          isTrue,
          reason: 'The unfocused tab must stay unsaved (autosave is disabled).',
        );
        expect(
          File(secondPath).readAsStringSync(),
          _secondEntrySource,
          reason: 'The unfocused original file must be untouched on disk.',
        );

        // ---- exit focus mode ----
        await tester.sendKeyEvent(LogicalKeyboardKey.f11);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(_kExitFocus).hitTestable(), findsNothing);
        expect(find.byKey(_kToolbar).hitTestable(), findsWidgets);
      } finally {
        await fixture.cleanup(tester);
      }
    },
  );
}

/// One isolated note project per test.
class _Fixture {
  _Fixture(this.projectDirectory, this.project);

  final Directory projectDirectory;
  final Project project;

  late ProjectStore store;
  late AuthStore auth;
  late SettingsStore settings;

  File get entry => File(p.join(project.path, _entryName));

  static Future<_Fixture> create(Directory root, int sequence) async {
    final projectDirectory = Directory(p.join(root.path, 'project-$sequence'));
    await projectDirectory.create(recursive: true);
    final project = Project.create(
      name: 'Note Main Editor $sequence',
      path: projectDirectory.path,
      language: 'Markdown',
      type: 'markdown',
    );
    final fixture = _Fixture(projectDirectory, project);
    await Directory(p.join(project.path, 'nested')).create(recursive: true);
    await File(
      p.join(project.path, 'nested', 'detail.md'),
    ).writeAsString('# Nested\n');
    await fixture.entry.writeAsString(_initialSource);
    await ProjectHistory.save(
      project.path,
      cursors: const {},
      openFiles: const [_entryName],
      activeFile: _entryName,
    );
    await fixture._createStores();
    return fixture;
  }

  Future<void> _createStores() async {
    store = ProjectStore(
      storageFile: File(p.join(projectDirectory.path, 'projects.json')),
    );
    auth = AuthStore();
    settings = SettingsStore(
      storageFile: File(p.join(projectDirectory.path, 'settings.json')),
    );
    await store.load();
  }

  Future<void> mountEditor(WidgetTester tester) async {
    await tester.pumpWidget(
      _app(
        EditorPage(
          project: project,
          auth: auth,
          store: store,
          settings: settings,
          initialOpenPath: _entryName,
        ),
      ),
    );
    await _until(
      tester,
      () => _editorOrNull(tester)?.files.isNotEmpty ?? false,
      'The real note EditorPage did not open its entry document.',
    );
    await tester.pump(const Duration(milliseconds: 40));
    // The product gates every toolbar command on `store.loaded`
    // (MainMarkdownEditor._canEdit). Wait for the real load rather than
    // bypassing the guard; NoteStore.load() is idempotent.
    unawaited(NoteStore.instance.load());
    await _until(
      tester,
      () => NoteStore.instance.loaded,
      'The product NoteStore never finished loading, so the toolbar would '
      'stay disabled.',
    );
    await tester.pump();
    // The product autosaves on focus loss and on a 1500 ms debounce
    // (NotePreferences.autoSave defaults to true). That would make save
    // attribution ambiguous and could clean a buffer behind the test's back,
    // so switch it off through the product's own preference object. This does
    // not bypass the store.loaded guard above; it only removes autosave.
    NoteStore.instance.preferences.autoSave = false;
    await tester.pump();
  }

  bool _cleaned = false;

  /// Idempotent cleanup: unmounts, drains queued history writes, releases the
  /// stores. Called from the test callback's `finally` so it runs before the
  /// Flutter timer invariants; `addTearDown` is only an idempotent fallback.
  Future<void> cleanup(WidgetTester tester) async {
    if (_cleaned) return;
    _cleaned = true;
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    // ProjectHistory debounces 1500 ms; advance fake time so the queued write
    // starts before unmounting.
    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    // Register completion in the fake zone, then alternate fake pumps with
    // short real delays (note_named_workspace_test pattern). Awaiting
    // ProjectHistory.load directly inside runAsync deadlocks whenever the read
    // is chained to a write queued in the fake zone.
    var drained = false;
    final pending = ProjectHistory.load(project.path);
    pending.then((_) => drained = true);
    await _until(
      tester,
      () => drained,
      'Queued project history writes did not drain.',
    );
    await pending;
    store.dispose();
    auth.dispose();
    settings.dispose();
  }
}

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: const [StudioLocalizations.delegate],
  home: home,
);

void _useSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

EditorController _editor(WidgetTester tester) => _editorOrNull(tester)!;

/// The one forwarding delegate that targets [file]'s original controller.
///
/// Fails if the editor exposes a bare buffer (no delegate) or more than one
/// delegate for the same file, both of which would break the single-buffer
/// guarantee.
CodeLineEditingControllerDelegate _delegateFor(
  WidgetTester tester,
  OpenFile file,
) {
  final matches = tester
      .widgetList<CodeEditor>(find.byType(CodeEditor, skipOffstage: false))
      .map((editor) => editor.controller)
      .whereType<CodeLineEditingControllerDelegate>()
      .where((delegate) => identical(delegate.delegate, file.controller))
      .toList();
  expect(
    matches,
    hasLength(1),
    reason:
        'Expected exactly one CodeLineEditingControllerDelegate targeting '
        '${file.name}, found ${matches.length}.',
  );
  return matches.single;
}

EditorController? _editorOrNull(WidgetTester tester) {
  final bar = find.byType(EditorProblemsBar);
  if (bar.evaluate().isEmpty) return null;
  return tester.widget<EditorProblemsBar>(bar.first).analysis.editor;
}

Future<void> _until(
  WidgetTester tester,
  bool Function() complete,
  String reason,
) async {
  for (var attempt = 0; attempt < 240; attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (complete()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(complete(), isTrue, reason: reason);
}

/// Windows can briefly hold a handle after a writer finishes; retry the delete
/// and let the final attempt throw instead of silently leaving the directory.
Future<void> _deleteWithRetry(Directory directory) async {
  for (var attempt = 1; attempt <= 20; attempt++) {
    if (!directory.existsSync()) return;
    try {
      await directory.delete(recursive: true);
      return;
    } on FileSystemException {
      if (attempt == 20) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}

class _TemporaryPaths extends PathProviderPlatform {
  _TemporaryPaths(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
  @override
  Future<String?> getApplicationDocumentsPath() async => root;
  @override
  Future<String?> getTemporaryPath() async => p.join(root, 'tmp');
}
