import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/workspace/main_markdown_editor.dart';
import 'package:qfli_note/workspace/workspace_dialogs.dart';
import 'package:qfli_studio_core/editor/editor_fonts.dart';
import 'package:qfli_studio_core/services/picker_service.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:re_editor/re_editor.dart';

// Exercise the product callback through the vendor's mobile applyNewLine path.
// The actual EditorPage wrapper is covered by the project integration fixture.
class _BorrowedSourceController extends CodeLineEditingControllerDelegate {
  _BorrowedSourceController(CodeLineEditingController original, this.newLine)
    : super(delegate: original);

  final VoidCallback newLine;

  @override
  void applyNewLine() => newLine();

  @override
  void dispose() {}
}

class _FixtureNoteStore extends NoteStore {
  _FixtureNoteStore({required super.storagePathOverride});

  int pendingWrites = 0;

  @override
  Future<void> updatePreferences(
    void Function(NotePreferences prefs) change,
  ) async {
    pendingWrites++;
    try {
      await super.updatePreferences(change);
    } finally {
      pendingWrites--;
    }
  }
}

class _DeferredNoteStore extends _FixtureNoteStore {
  _DeferredNoteStore({required super.storagePathOverride});
  final _released = Completer<void>();

  void release() {
    if (!_released.isCompleted) {
      _released.complete();
    }
  }

  @override
  Future<void> load() async {
    await _released.future;
    await super.load();
  }
}

class _EditorFixture {
  _EditorFixture._(
    String text, {
    bool readOnly = false,
    TextLineBreak lineBreak = TextLineBreak.lf,
    String? preferencesJson,
    bool deferPreferences = false,
  }) {
    root = Directory.systemTemp.createTempSync('note_inline_');
    controller = CodeLineEditingController.fromText(
      text,
      CodeLineOptions(lineBreak: lineBreak),
    );
    finder = CodeFindController(controller);
    final preferencesPath = p.join(root.path, 'preferences.json');
    store = deferPreferences
        ? _DeferredNoteStore(storagePathOverride: preferencesPath)
        : _FixtureNoteStore(storagePathOverride: preferencesPath);
    if (preferencesJson == null) {
      store.preferences.autoSave = false;
    } else {
      File(store.storagePathOverride!).writeAsStringSync(preferencesJson);
    }
    savedText = controller.text;
    request = InlineDocumentRequest(
      path: p.join(root.path, 'document.md'),
      name: 'document.md',
      projectPath: root.path,
      readOnly: readOnly,
      readEncoding: () => 'UTF-8',
      readDirty: () => savedText != controller.text,
      controller: controller,
      focusNode: focus,
      scrollController: scroll,
      findController: finder,
      save: () async {
        savedText = controller.text;
        saves++;
        return null;
      },
      openFile: (path) async {
        opened.add(path);
        return null;
      },
      showProblems: () => problems++,
      showOutput: () => outputs++,
      recordOutput: messages.add,
      isAvailable: () => available,
      setFocusMode: (value) => focusMode = value,
    );
    editor = MainMarkdownEditor(request, store: store);
    sourceDelegate = _BorrowedSourceController(
      controller,
      editor.onSourceNewLine,
    );
  }

  static Future<_EditorFixture> create(
    WidgetTester tester,
    String text, {
    bool readOnly = false,
    TextLineBreak lineBreak = TextLineBreak.lf,
    String? preferencesJson,
    bool deferPreferences = false,
  }) async {
    // The store's eager load and persistence queue must start in the real zone.
    // runAsync cannot await a load whose continuations belong to fake async.
    final fixture = await tester.runAsync(() async {
      return _EditorFixture._(
        text,
        readOnly: readOnly,
        lineBreak: lineBreak,
        preferencesJson: preferencesJson,
        deferPreferences: deferPreferences,
      );
    });
    return fixture!;
  }

  late final Directory root;
  late final CodeLineEditingController controller;
  final focus = FocusNode();
  final scroll = CodeScrollController();
  late final CodeFindController finder;
  late final _FixtureNoteStore store;
  late final InlineDocumentRequest request;
  late final MainMarkdownEditor editor;
  late final _BorrowedSourceController sourceDelegate;
  late String savedText;
  int saves = 0;
  int problems = 0;
  int outputs = 0;
  bool available = true;
  bool focusMode = false;
  bool _disposed = false;
  final opened = <String>[];
  final messages = <String>[];

  Widget host({double textScale = 1}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: AnimatedBuilder(
          animation: editor,
          builder: (context, _) {
            final typography = editor.sourceTextStyle;
            return editor.build(
              context,
              CodeEditor(
                key: const ValueKey('borrowed-main-source'),
                controller: sourceDelegate,
                focusNode: focus,
                scrollController: scroll,
                findController: finder,
                readOnly: request.readOnly,
                autofocus: false,
                shortcutOverrideActions: editor.shortcutOverrideActions,
                style: CodeEditorStyle(
                  fontSize: typography.fontSize,
                  fontFamily: typography.fontFamily,
                  fontFamilyFallback: typography.fontFamilyFallback,
                  fontHeight: typography.height,
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Future<void> mount(WidgetTester tester, {double textScale = 1}) async {
    await tester.runAsync(() async {
      final pendingStore = store;
      if (pendingStore is _DeferredNoteStore) {
        pendingStore.release();
      }
      await store.load();
    });
    await tester.pumpWidget(host(textScale: textScale));
    await tester.pump();
  }

  Future<void> dispose(WidgetTester tester) async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await tester.pumpWidget(const SizedBox());
    // The vendor retries caret geometry once after 10 ms when focus changes.
    await tester.pump(const Duration(milliseconds: 20));
    editor.dispose();
    await tester.runAsync(() async {
      final pendingStore = store;
      if (pendingStore is _DeferredNoteStore) {
        pendingStore.release();
      }
      await store.load();
    });
    finder.dispose();
    controller.dispose();
    focus.dispose();
    scroll.dispose();
    scroll.verticalScroller.dispose();
    scroll.horizontalScroller.dispose();
    // A source preference callback returns void while persistence keeps running.
    // Alternate both zones until every actual write completes before cleanup.
    for (var attempt = 0; attempt < 100 && store.pendingWrites > 0; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
    expect(store.pendingWrites, 0, reason: 'Preference writes did not drain.');
    store.dispose();
    await tester.runAsync(() async {
      if (root.existsSync()) await root.delete(recursive: true);
    });
  }
}

Future<void> _control(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump();
}

Future<void> _until(
  WidgetTester tester,
  bool Function() complete,
  String reason,
) async {
  for (var attempt = 0; attempt < 100 && !complete(); attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  expect(complete(), isTrue, reason: reason);
}

void main() {
  testWidgets(
    'toolbar edits, preview tasks and modes retain the same source and undo',
    (tester) async {
      final fixture = await _EditorFixture.create(
        tester,
        '# Heading\n\nword\n\n- [ ] Task',
      );
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        await tester.pump();
        fixture.focus.requestFocus();
        await tester.pump(const Duration(milliseconds: 20));
        final sourceState = tester.state(find.byType(CodeEditor));
        fixture.controller.selection = const CodeLineSelection(
          baseIndex: 2,
          baseOffset: 0,
          extentIndex: 2,
          extentOffset: 4,
        );
        fixture.controller.clearHistory();
        await tester.pump();
        await tester.tap(find.byTooltip('加粗 (Ctrl+B)'));
        await tester.pump();
        expect(fixture.controller.text, '# Heading\n\n**word**\n\n- [ ] Task');
        await tester.tap(find.byTooltip('撤销 (Ctrl+Z)'));
        await tester.pump();
        expect(fixture.controller.text, '# Heading\n\nword\n\n- [ ] Task');
        await tester.tap(
          find.byKey(const ValueKey('main-markdown-mode-preview')),
        );
        await tester.pump();
        expect(
          tester.state(find.byType(CodeEditor, skipOffstage: false)),
          same(sourceState),
        );
        final preview = tester.widget<MarkdownPreview>(
          find.byType(MarkdownPreview),
        );
        expect(preview.source, fixture.controller.text);
        await tester.tap(find.byType(Checkbox));
        await tester.pump(const Duration(milliseconds: 150));
        expect(fixture.controller.text, contains('- [x] Task'));
        fixture.controller.undo();
        await tester.pump(const Duration(milliseconds: 150));
        expect(fixture.controller.text, contains('- [ ] Task'));
        await tester.tap(find.byKey(const ValueKey('main-markdown-mode-edit')));
        await tester.pump();
        expect(tester.state(find.byType(CodeEditor)), same(sourceState));
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'focused shortcuts save through core and smart Enter remains undoable',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, '- first');
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        fixture.controller.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 7,
        );
        fixture.controller.clearHistory();
        fixture.focus.requestFocus();
        await tester.pump();
        expect(fixture.focus.hasFocus, isTrue);
        expect(fixture.editor.adapter.value.selection.extentOffset, 7);
        expect(fixture.controller.composing.isValid, isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(fixture.controller.text, '- first\n- ');
        expect(fixture.sourceDelegate.delegate, same(fixture.controller));
        expect(
          fixture.sourceDelegate.codeLines,
          same(fixture.controller.codeLines),
        );
        fixture.controller.undo();
        await tester.pump();
        expect(fixture.controller.text, '- first');
        fixture.controller.replaceSelection(' changed');
        await tester.pump();
        await _control(tester, LogicalKeyboardKey.keyS);
        expect(fixture.saves, 1);
        expect(fixture.savedText, '- first changed');
        await _control(tester, LogicalKeyboardKey.slash);
        expect(fixture.editor.mode, MainMarkdownMode.preview);
        await _control(tester, LogicalKeyboardKey.slash);
        expect(fixture.editor.mode, MainMarkdownMode.edit);
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'outline navigates unsaved folded CRLF headings in the main source',
    (tester) async {
      final fixture = await _EditorFixture.create(
        tester,
        '# One\r\nhidden\r\n## Two',
        lineBreak: TextLineBreak.crlf,
      );
      addTearDown(() => fixture.dispose(tester));
      try {
        fixture.controller.collapseChunk(0, 3);
        await fixture.mount(tester);
        fixture.editor.toggleOutline();
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('main-markdown-heading-1')));
        await tester.pump();
        expect(fixture.controller.unfoldLineSelection.baseIndex, 2);
        expect(fixture.controller.selection.baseOffset, 0);
        expect(fixture.controller.text, '# One\r\nhidden\r\n## Two');
        expect(
          find.byKey(const ValueKey('main-markdown-outline')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'read-only and composing source reject formatting and save shortcuts',
    (tester) async {
      final fixture = await _EditorFixture.create(
        tester,
        'word',
        readOnly: true,
      );
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        fixture.focus.requestFocus();
        await tester.pump();
        await _control(tester, LogicalKeyboardKey.keyB);
        await _control(tester, LogicalKeyboardKey.keyS);
        expect(fixture.controller.text, 'word');
        expect(fixture.saves, 0);
        expect(
          find.byKey(const ValueKey('main-markdown-toolbar')),
          findsNothing,
        );
        expect(
          fixture.editor.menuActions
              .singleWhere((a) => a.id == 'markdown-replace')
              .enabled,
          isFalse,
        );
        expect(
          fixture.editor.menuActions
              .singleWhere((a) => a.id == 'markdown-save-copy')
              .enabled,
          isTrue,
        );
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'active IME composition blocks transforms without clearing composition',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, '正在输入');
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        fixture.focus.requestFocus();
        await tester.pump();
        fixture.controller.composing = const TextRange(start: 0, end: 2);
        await tester.pump();
        await _control(tester, LogicalKeyboardKey.keyB);
        await _control(tester, LogicalKeyboardKey.keyS);
        expect(fixture.controller.text, '正在输入');
        expect(fixture.controller.composing, const TextRange(start: 0, end: 2));
        expect(fixture.saves, 0);
        final boldButton = find.descendant(
          of: find.byKey(const ValueKey('main-markdown-toolbar')),
          matching: find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == '加粗 (Ctrl+B)',
          ),
        );
        expect(boldButton, findsOneWidget);
        final button = tester.widget<IconButton>(boldButton);
        expect(button.onPressed, isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'narrow large-text and reduced-height layouts retain mode and focus exit',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, '# Heading\n\nText');
      addTearDown(() => fixture.dispose(tester));
      try {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await fixture.mount(tester, textScale: 1.8);
        await tester.tap(
          find.byKey(const ValueKey('main-markdown-mode-split')),
        );
        await tester.pump();
        expect(find.byType(CodeEditor), findsOneWidget);
        expect(find.byType(MarkdownPreview), findsOneWidget);
        expect(tester.takeException(), isNull);
        fixture.editor.toggleFocusMode();
        await tester.pump();
        expect(fixture.focusMode, isTrue);
        tester.view.physicalSize = const Size(360, 160);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('main-markdown-exit-focus')),
          findsOneWidget,
        );
        expect(find.byType(CodeEditor), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(
          find.byKey(const ValueKey('main-markdown-exit-focus')),
        );
        await tester.pump();
        expect(fixture.focusMode, isFalse);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'preferences update the actual borrowed source typography and autosave',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, 'source');
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        await tester.runAsync(
          () => fixture.store.updatePreferences((prefs) {
            prefs.editorFontSize = 22;
            prefs.monospaceEditor = true;
            prefs.smartLists = false;
            prefs.autoSave = true;
          }),
        );
        await tester.pump();
        var source = tester.widget<CodeEditor>(find.byType(CodeEditor));
        expect(source.style!.fontSize, 22);
        expect(source.style!.fontFamily, EditorFonts.bundledFamily);
        fixture.focus.requestFocus();
        fixture.controller.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 6,
        );
        fixture.controller.replaceSelection(' changed');
        await tester.pump(const Duration(milliseconds: 1499));
        expect(fixture.saves, 0);
        await tester.pump(const Duration(milliseconds: 2));
        expect(fixture.saves, 1);
        expect(fixture.savedText, 'source changed');
        await tester.runAsync(
          () async => fixture.editor.onSourceFontSizeChanged(24),
        );
        await tester.pump();
        source = tester.widget<CodeEditor>(find.byType(CodeEditor));
        expect(source.style!.fontSize, 24);
        expect(fixture.store.preferences.editorFontSize, 24);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets('find and document panels reuse core callbacks', (tester) async {
    final fixture = await _EditorFixture.create(tester, 'word');
    addTearDown(() => fixture.dispose(tester));
    try {
      await fixture.mount(tester);
      final context = tester.element(
        find.byKey(const ValueKey('main-markdown-editor')),
      );
      await fixture.editor.menuActions
          .singleWhere((a) => a.id == 'markdown-find')
          .invoke(context);
      expect(fixture.finder.value, isNotNull);
      await fixture.editor.menuActions
          .singleWhere((a) => a.id == 'markdown-problems')
          .invoke(context);
      await fixture.editor.menuActions
          .singleWhere((a) => a.id == 'markdown-output')
          .invoke(context);
      expect(fixture.problems, 1);
      expect(fixture.outputs, 1);
      expect(find.byType(TextField), findsNothing);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets(
    'direct project entry loads persisted preferences before autosave',
    (tester) async {
      const stored =
          '{"version":1,"preferences":{"autoSave":false,"editorFontSize":23,"monospaceEditor":true},"recent":[]}';
      final fixture = await _EditorFixture.create(
        tester,
        'source',
        preferencesJson: stored,
        deferPreferences: true,
      );
      addTearDown(() => fixture.dispose(tester));
      try {
        expect(fixture.store.loaded, isFalse);
        expect(fixture.store.preferences.autoSave, isTrue);
        fixture.controller.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 6,
        );
        fixture.controller.replaceSelection(' unsaved');
        await fixture.mount(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(fixture.store.loaded, isTrue);
        expect(fixture.store.preferences.autoSave, isFalse);
        expect(fixture.saves, 0);
        expect(fixture.savedText, 'source');
        expect(
          tester.widget<CodeEditor>(find.byType(CodeEditor)).style!.fontSize,
          23,
        );
        final bytes = await tester.runAsync(
          () => File(fixture.store.storagePathOverride!).readAsString(),
        );
        expect(bytes, stored);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'soft keyboard action and insertion delta continue one undoable list',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, '- first');
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        fixture.focus.requestFocus();
        fixture.controller.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 7,
        );
        fixture.controller.clearHistory();
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.testTextInput.hasAnyClients, isTrue);
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        await tester.pump();
        expect(fixture.controller.text, '- first\n- ');
        fixture.controller.undo();
        await tester.pump();
        expect(fixture.controller.text, '- first');
        expect(fixture.controller.canUndo, isFalse);

        // Send the genuine delta-channel shape, including the vendor's mobile
        // prefix in the last editing state. The actual input client dispatches it.
        final state = tester.testTextInput.editingState!;
        final oldText = state['text'] as String;
        final offset = state['selectionExtent'] as int;
        final client =
            (tester.testTextInput.log
                        .lastWhere(
                          (call) => call.method == 'TextInput.setClient',
                        )
                        .arguments
                    as List)
                .first;
        expect(tester.testTextInput.setClientArgs!['enableDeltaModel'], isTrue);
        await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          SystemChannels.textInput.name,
          SystemChannels.textInput.codec.encodeMethodCall(
            MethodCall('TextInputClient.updateEditingStateWithDeltas', [
              client,
              {
                'deltas': [
                  {
                    'oldText': oldText,
                    'deltaText': '\n',
                    'deltaStart': offset,
                    'deltaEnd': offset,
                    'selectionBase': offset + 1,
                    'selectionExtent': offset + 1,
                    'selectionAffinity': 'TextAffinity.downstream',
                    'selectionIsDirectional': false,
                    'composingBase': -1,
                    'composingExtent': -1,
                  },
                ],
              },
            ]),
          ),
          (_) {},
        );
        await tester.pump();
        expect(fixture.controller.text, '- first\n- ');
        fixture.controller.undo();
        await tester.pump();
        expect(fixture.controller.text, '- first');
        expect(fixture.controller.canUndo, isFalse);
        await tester.runAsync(
          () => fixture.store.updatePreferences(
            (prefs) => prefs.smartLists = false,
          ),
        );
        await tester.pump();
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        await tester.pump();
        expect(fixture.controller.text, '- first\n');
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets(
    'pending preference load permits plain Return and prevents autosave',
    (tester) async {
      final fixture = await _EditorFixture.create(
        tester,
        '- first',
        deferPreferences: true,
      );
      addTearDown(() => fixture.dispose(tester));
      try {
        fixture.store.preferences.autoSave = true;
        await tester.pumpWidget(fixture.host());
        fixture.focus.requestFocus();
        fixture.controller.selection = const CodeLineSelection.collapsed(
          index: 0,
          offset: 7,
        );
        await tester.pump(const Duration(milliseconds: 20));
        expect(fixture.store.loaded, isFalse);
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        await tester.pump(const Duration(seconds: 2));
        expect(fixture.controller.text, '- first\n');
        expect(fixture.saves, 0);
        final deferred = fixture.store as _DeferredNoteStore;
        await tester.runAsync(() async {
          deferred.release();
          await deferred.load();
        });
        await tester.pump();
        expect(fixture.store.loaded, isTrue);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  testWidgets('unfocused source navigation replaces the old blur range', (
    tester,
  ) async {
    final fixture = await _EditorFixture.create(tester, 'alpha beta');
    addTearDown(() => fixture.dispose(tester));
    try {
      await fixture.mount(tester);
      fixture.focus.requestFocus();
      await tester.pump(const Duration(milliseconds: 20));
      fixture.controller.selection = const CodeLineSelection(
        baseIndex: 0,
        baseOffset: 0,
        extentIndex: 0,
        extentOffset: 5,
      );
      fixture.focus.unfocus();
      await tester.pump(const Duration(milliseconds: 20));
      expect(fixture.focus.hasFocus, isFalse);
      // Navigate with the real main-controller adapter while focus stays in the
      // surrounding surface, just as preview outline and core Problems do.
      expect(fixture.editor.adapter.selectSourceRange(6, 10), isTrue);
      await tester.pump();
      await tester.tap(find.byTooltip('加粗 (Ctrl+B)'));
      await tester.pump();
      expect(fixture.controller.text, 'alpha **beta**');
      expect(tester.takeException(), isNull);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('new project document rejects aliases that lack inline support', (
    tester,
  ) async {
    final fixture = await _EditorFixture.create(tester, 'source');
    addTearDown(() => fixture.dispose(tester));
    try {
      await fixture.mount(tester);
      final context = tester.element(
        find.byKey(const ValueKey('main-markdown-editor')),
      );
      final pending = Future<void>.sync(
        () => fixture.editor.menuActions
            .singleWhere((action) => action.id == 'markdown-new')
            .invoke(context),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('项目文档使用 .md 或 .markdown'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('main-markdown-project-filename')),
        'alias.txt',
      );
      await tester.tap(find.widgetWithText(FilledButton, '创建'));
      await tester.pump();
      expect(find.text('请使用 .md 或 .markdown 扩展名'), findsOneWidget);
      expect(
        File(p.join(fixture.root.path, 'alias.txt')).existsSync(),
        isFalse,
      );
      expect(fixture.opened, isEmpty);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pump(const Duration(milliseconds: 300));
      await pending;
      expect(tester.takeException(), isNull);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets('preview alias links request an explicit md project copy', (
    tester,
  ) async {
    final fixture = await _EditorFixture.create(tester, '[Alias](alias.mdown)');
    addTearDown(() => fixture.dispose(tester));
    try {
      final original = File(p.join(fixture.root.path, 'alias.mdown'));
      original.writeAsStringSync('# Imported');
      await fixture.mount(tester);
      fixture.editor.setMode(MainMarkdownMode.preview);
      await tester.pump();
      final preview = tester.widget<MarkdownPreview>(
        find.byType(MarkdownPreview),
      );
      preview.onLink!('alias.mdown');
      await _until(
        tester,
        () => find
            .byKey(const ValueKey('main-markdown-project-filename'))
            .evaluate()
            .isNotEmpty,
        'An alias link must offer an explicit project import.',
      );
      await tester.pump(const Duration(milliseconds: 300));
      final filename = tester.widget<TextField>(
        find.byKey(const ValueKey('main-markdown-project-filename')),
      );
      expect(filename.controller!.text, 'alias.md');
      expect(find.text('创建项目副本。原文档保持原样。'), findsOneWidget);
      expect(fixture.opened, isEmpty);
      expect(File(p.join(fixture.root.path, 'alias.md')).existsSync(), isFalse);
      expect(original.readAsStringSync(), '# Imported');
      expect(fixture.controller.text, '[Alias](alias.mdown)');
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(fixture.opened, isEmpty);
      expect(tester.takeException(), isNull);
    } finally {
      await fixture.dispose(tester);
    }
  });

  testWidgets(
    'help anchors scroll its own preview and project links close help',
    (tester) async {
      final fixture = await _EditorFixture.create(tester, '# Main\n\nOriginal');
      addTearDown(() => fixture.dispose(tester));
      try {
        final linked = File(p.join(fixture.root.path, 'linked.md'));
        linked.writeAsStringSync('# Linked');
        await fixture.mount(tester);
        fixture.editor.setMode(MainMarkdownMode.preview);
        await tester.pump();
        final context = tester.element(
          find.byKey(const ValueKey('main-markdown-editor')),
        );
        final pending = Future<void>.sync(
          () => fixture.editor.menuActions
              .singleWhere((action) => action.id == 'markdown-cheat-sheet')
              .invoke(context),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final helpFinder = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(MarkdownPreview),
        );
        expect(helpFinder, findsOneWidget);
        final help = tester.widget<MarkdownPreview>(helpFinder);
        expect(help.key, isA<GlobalKey<MarkdownPreviewState>>());
        expect(help.key, isNot(same(fixture.editor.previewKey)));
        expect(help.onToggleTask, isNull);
        final helpPosition = tester
            .state<ScrollableState>(
              find
                  .descendant(of: helpFinder, matching: find.byType(Scrollable))
                  .first,
            )
            .position;
        expect(helpPosition.pixels, 0);
        expect(fixture.editor.previewScroll.offset, 0);
        // Exercise the product's anchor callback, including its fallback routing.
        help.onLink!('#表格');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(helpPosition.pixels, greaterThan(0));
        expect(fixture.editor.previewScroll.offset, 0);
        expect(
          fixture.messages.where((message) => message.contains('找不到文内标题')),
          isEmpty,
        );
        expect(fixture.controller.text, '# Main\n\nOriginal');
        help.onLink!('linked.md');
        await _until(
          tester,
          () => fixture.opened.contains(linked.path),
          'The help link must open the project document.',
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(Dialog), findsNothing);
        await pending;
        expect(fixture.controller.text, '# Main\n\nOriginal');
        expect(linked.readAsStringSync(), '# Linked');
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    },
  );

  for (final stage in ['picker', 'read']) {
    testWidgets('image import rejects an owner revoked after $stage', (
      tester,
    ) async {
      final fixture = await _EditorFixture.create(tester, 'source');
      addTearDown(() => fixture.dispose(tester));
      try {
        await fixture.mount(tester);
        var canWrite = true;
        var readCalls = 0;
        final gate = Completer<Object?>();
        const photos = [
          {'uri': 'file://docs/photo.png', 'name': 'photo.png'},
        ];
        const channel = MethodChannel('qflistudio/platform');
        final previousForce = PickerService.forcePlatformChannel;
        PickerService.forcePlatformChannel = true;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            if (call.method == 'pickPhotos') {
              return stage == 'picker' ? gate.future : photos;
            }
            if (call.method == 'readUri') {
              readCalls++;
              return gate.future;
            }
            throw MissingPluginException(call.method);
          },
        );
        addTearDown(() {
          PickerService.forcePlatformChannel = previousForce;
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
        });
        final context = tester.element(
          find.byKey(const ValueKey('main-markdown-editor')),
        );
        final pending = Future<({String alt, String src})?>.sync(
          () => showImageDialog(
            context,
            documentDirectory: fixture.root.path,
            canWrite: () => canWrite,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byTooltip('选择本地图片'));
        await tester.pump();
        canWrite = false;
        gate.complete(stage == 'picker' ? photos : [1, 2, 3]);
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('项目已不可用'), findsOneWidget);
        expect(readCalls, stage == 'picker' ? 0 : 1);
        expect(
          Directory(p.join(fixture.root.path, 'assets')).existsSync(),
          isFalse,
        );
        expect(fixture.controller.text, 'source');
        await tester.tap(find.widgetWithText(TextButton, '取消'));
        await tester.pump(const Duration(milliseconds: 300));
        expect(await pending, isNull);
        expect(tester.takeException(), isNull);
      } finally {
        await fixture.dispose(tester);
      }
    });
  }
}
