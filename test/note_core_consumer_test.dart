import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:qfli_note/content/note_content_manifest.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/main.dart' show noteProfile;
import 'package:qfli_studio_core/editor/editor_analysis_controller.dart';
import 'package:qfli_studio_core/editor/editor_controller.dart';
import 'package:qfli_studio_core/editor/editor_page.dart';
import 'package:qfli_studio_core/editor/editor_problems_bar.dart';
import 'package:qfli_studio_core/editor/open_file.dart';
import 'package:qfli_studio_core/editor/project_history.dart';
import 'package:qfli_studio_core/i18n/studio_localizations.dart';
import 'package:qfli_studio_core/models/project.dart';
import 'package:qfli_studio_core/pages/local_content_pages.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:qfli_studio_core/store/auth_store.dart';
import 'package:qfli_studio_core/store/project_store.dart';
import 'package:qfli_studio_core/store/settings_store.dart';
import 'package:qfli_studio_core/widgets/code_snippet.dart';
import 'package:qfli_studio_core/widgets/language_badge.dart';

/// Consumer acceptance against the current shared UI, the actual Note profile,
/// packaged content assets and local project files. No analyzer/repository fake
/// replaces the seams these tests are intended to protect.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  StudioProfile? previousProfile;
  late Directory noteStorage;
  late PathProviderPlatform previousPaths;

  setUpAll(() async {
    noteStorage = await Directory.systemTemp.createTemp('note-consumer-prefs-');
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryNotePaths(noteStorage.path);
    await File(p.join(noteStorage.path, 'qfli_note.json')).writeAsString(
      jsonEncode({
        'preferences': {'autoSave': false},
      }),
    );
    await NoteStore.instance.load();
    expect(NoteStore.instance.preferences.autoSave, isFalse);
  });

  tearDownAll(() async {
    PathProviderPlatform.instance = previousPaths;
    await noteStorage.delete(recursive: true);
  });

  setUp(() {
    previousProfile = StudioProfile.current;
    StudioProfile.current = noteProfile;
  });
  tearDown(() => StudioProfile.current = previousProfile);

  testWidgets(
    'Note factory supplies all 220 examples to real example filters and detail',
    (tester) async {
      _useLargeSurface(tester);
      final repository = noteProfile.contentRepositoryFactory!();
      final catalog = (await tester.runAsync(repository.load))!;
      expect(catalog.examples, hasLength(220));
      expect(catalog.examples.map((example) => example.id).toSet(), {
        for (final ids in noteAuthoredExampleIdsByFile.values) ...ids,
      });

      await tester.pumpWidget(
        _app(ExampleCodeTab(language: 'markdown', repository: repository)),
      );
      await _waitFor(
        tester,
        () => find.text('220 examples').evaluate().isNotEmpty,
      );
      expect(find.text('220 examples'), findsOneWidget);
      _expectCapsuleMarkdownBadge(
        tester,
        find.ancestor(of: find.text('一级标题'), matching: find.byType(ListTile)),
      );

      await tester.tap(find.byKey(const ValueKey('content-language-markdown')));
      await tester.tap(find.byKey(const ValueKey('content-level-advanced')));
      await tester.enterText(
        find.byKey(const ValueKey('content-query')),
        '一级标题',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-no-results')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('content-level-beginner')));
      await tester.pumpAndSettle();
      expect(find.text('1 examples'), findsOneWidget);
      final title = find.descendant(
        of: find.byType(ListTile),
        matching: find.text('一级标题'),
      );
      expect(title, findsOneWidget);
      await tester.tap(title);
      await tester.pumpAndSettle();

      _expectCapsuleMarkdownBadge(tester, find.byType(AppBar));
      final snippet = tester.widget<CodeSnippet>(find.byType(CodeSnippet));
      expect(snippet.example.id, 'heading-h1');
      expect(snippet.example.code, '# 一级标题\n');
      expect(snippet.controller!.text, '# 一级标题\n');
      expect(find.text('h1 元素，id 为中文标题的 slug“一级标题”。'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('content-reset')));
      await tester.pumpAndSettle();
      expect(find.text('220 examples'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'Note factory supplies all 22 lessons to real tutorial filters and detail',
    (tester) async {
      _useLargeSurface(tester);
      final repository = noteProfile.contentRepositoryFactory!();
      final catalog = (await tester.runAsync(repository.load))!;
      final lessons = [
        for (final tutorial in catalog.tutorials) ...tutorial.lessons,
      ];
      expect(lessons, hasLength(22));
      expect(lessons.map((lesson) => lesson.id).toSet(), {
        for (final ids in noteAuthoredLessonIdsByTutorial.values) ...ids,
      });

      await tester.pumpWidget(
        _app(LocalTutorialsTab(language: 'markdown', repository: repository)),
      );
      await _waitFor(
        tester,
        () => find.text('22 lessons').evaluate().isNotEmpty,
      );
      expect(find.text('22 lessons'), findsOneWidget);
      _expectCapsuleMarkdownBadge(
        tester,
        find.ancestor(
          of: find.text('强调：加粗与斜体'),
          matching: find.byType(ListTile),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('content-language-markdown')));
      await tester.tap(find.byKey(const ValueKey('content-level-beginner')));
      await tester.enterText(
        find.byKey(const ValueKey('content-query')),
        'diagnostics',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('content-no-results')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('content-level-advanced')));
      await tester.pumpAndSettle();
      expect(find.text('1 lessons'), findsOneWidget);
      expect(find.text('书写错误的典型形状'), findsOneWidget);
      await tester.tap(find.text('书写错误的典型形状'));
      await tester.pumpAndSettle();

      _expectCapsuleMarkdownBadge(tester, find.byType(AppBar));
      expect(find.text('能识别几类会悄悄改变输出的 Markdown 书写错误。'), findsOneWidget);
      // The shared detail list is lazy. Scroll to the actual code surface.
      await tester.scrollUntilVisible(
        find.byType(CodeSnippet),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      final snippet = tester.widget<CodeSnippet>(find.byType(CodeSnippet));
      expect(snippet.example.id, 'lesson-workflow-diagnostics');
      expect(snippet.example.language, 'markdown');
      expect(snippet.example.code, '# 代码\n\n```dart\nvoid main() {}\n');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('content-reset')));
      await tester.pumpAndSettle();
      expect(find.text('22 lessons'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'real Note EditorPage diagnoses unsaved text, draws waves and navigates Problems',
    (tester) async {
      _useLargeSurface(tester);
      final fixture = (await tester.runAsync(_EditorFixture.create))!;
      addTearDown(() => fixture.dispose(tester));
      final editor = await fixture.mount(tester);
      final analysis = _analysis(tester);
      expect(analysis.analyzer, same(noteProfile.codeAnalyzer));
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, isEmpty);
      final file = editor.current!;
      const draft =
          '# 笔记 😀\r\n\r\n[跳转](#missing)\r\n\r\n```dart\r\nvoid main() {}\r\n';
      file.controller.text = draft;
      expect(analysis.problems, isEmpty);
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems.map((problem) => problem.code).toSet(), {
        'broken-anchor',
        'unclosed-fence',
      });
      final anchor = analysis.problems.singleWhere(
        (problem) => problem.code == 'broken-anchor',
      );
      final fence = analysis.problems.singleWhere(
        (problem) => problem.code == 'unclosed-fence',
      );
      expect(fence.severity, CodeDiagnosticSeverity.warning);
      expect(
        analysis.problems.every((problem) => problem.filePath == file.path),
        isTrue,
      );
      expect(file.diagnostics!.problems, analysis.problems);
      final anchorText = draft.substring(anchor.startOffset, anchor.endOffset);
      expect(anchorText, contains('missing'));
      expect(_lineWaves(tester, file, 2), anchorText);
      expect(_lineWaves(tester, file, 4), '```dart');
      expect(File(file.path).readAsStringSync(), '# First notes\r\n');
      expect(file.dirty, isTrue);

      await tester.tap(
        find.byKey(const ValueKey('editor-problems-status')).hitTestable(),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('editor-problems-list')),
        findsOneWidget,
      );
      expect(find.text(fence.message), findsOneWidget);
      await tester.tap(find.text(anchor.message));
      await tester.pump();
      expect(file.controller.selectedText, anchorText);
      expect(file.controller.selection.baseIndex, 2);
      expect(file.controller.text, draft);

      file.controller.text = '# Fixed\r\n\r\n[跳转](#fixed)\r\n';
      expect(analysis.problems, isEmpty);
      expect(file.diagnostics!.problems, isEmpty);
      expect(_lineWaves(tester, file, 2), isEmpty);
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, isEmpty);
      expect(find.text(fence.message), findsNothing);
      expect(find.text(anchor.message), findsNothing);
      expect(find.text('本地检查未发现问题'), findsWidgets);

      file.controller.text = draft;
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, hasLength(2));
      editor.select(1);
      expect(analysis.problems, isEmpty);
      expect(file.diagnostics!.problems, isEmpty);
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, isEmpty);
      expect(editor.current!.projectRootPath, fixture.first.path);
      editor.select(0);
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, hasLength(2));
      editor.select(2);
      expect(analysis.problems, isEmpty);
      expect(file.diagnostics!.problems, isEmpty);
      await _waitFor(tester, () => analysis.checked && !analysis.pending);
      expect(analysis.problems, isEmpty);
      expect(editor.current!.projectRootPath, fixture.second.path);
      expect(File(file.path).readAsStringSync(), '# First notes\r\n');
      expect(tester.takeException(), isNull);
      await fixture.dispose(tester);
    },
  );

  testWidgets(
    'Note EditorPage reopens cross-root Markdown tabs and independent tree expansion',
    (tester) async {
      _useLargeSurface(tester);
      final fixture = (await tester.runAsync(_EditorFixture.create))!;
      addTearDown(() => fixture.dispose(tester));
      var editor = await fixture.mount(tester);
      await tester.tap(find.byTooltip('打开文件树'));
      await tester.pumpAndSettle();
      await _waitFor(
        tester,
        () => fixture.entry(fixture.second, 'docs').evaluate().isNotEmpty,
      );
      for (final project in [fixture.first, fixture.second]) {
        await tester.tap(fixture.entry(project, 'docs'));
        await _waitFor(
          tester,
          () => fixture.entry(project, 'chapter.md').evaluate().isNotEmpty,
        );
      }
      await tester.tap(fixture.entry(fixture.second, fixture.second.name));
      await tester.pump();
      expect(fixture.entry(fixture.second, 'docs'), findsNothing);
      editor.select(2);
      editor.current!.controller.selection = editor
          .current!
          .controller
          .selection
          .copyWith(
            baseIndex: 0,
            baseOffset: 2,
            extentIndex: 0,
            extentOffset: 8,
          );
      await tester.pump();
      await fixture.unmount(tester);
      final session = await fixture.readHistory(tester, fixture.first);
      expect(session.documents.map((document) => document.relativePath), [
        'README.md',
        'docs/chapter.md',
        'README.md',
      ]);
      expect(session.documents.last.projectPath, fixture.second.path);
      expect(session.documents.last.isActive, isTrue);
      expect(session.workspaceRoots.toSet(), {
        fixture.first.path,
        fixture.second.path,
      });

      editor = await fixture.mount(tester);
      expect(editor.current!.controller.selectedText, 'Second');
      // Non-collapsed selections intentionally replace the AppBar actions.
      final selection = editor.current!.controller.selection;
      editor.current!.controller.selection = selection.copyWith(
        extentIndex: selection.baseIndex,
        extentOffset: selection.baseOffset,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('打开文件树'));
      await tester.pumpAndSettle();
      await _waitFor(
        tester,
        () =>
            fixture.entry(fixture.first, 'chapter.md').evaluate().isNotEmpty &&
            fixture.root(fixture.second).evaluate().isNotEmpty,
      );
      expect(fixture.entry(fixture.second, 'docs'), findsNothing);
      expect(editor.files.map((file) => file.projectRootPath), [
        fixture.first.path,
        fixture.first.path,
        fixture.second.path,
      ]);
      expect(editor.current!.path, p.join(fixture.second.path, 'README.md'));
      expect(editor.current!.ownerProjectName, fixture.second.name);
      expect(editor.current!.projectType, 'markdown');
      expect(editor.files.every((file) => !file.dirty), isTrue);
      await _waitFor(tester, () => _analysis(tester).checked);
      expect(_analysis(tester).problems, isEmpty);
      await tester.tap(fixture.entry(fixture.second, fixture.second.name));
      await _waitFor(
        tester,
        () => fixture.entry(fixture.second, 'chapter.md').evaluate().isNotEmpty,
      );
      expect(tester.takeException(), isNull);
      await fixture.dispose(tester);
    },
  );
}

class _TemporaryNotePaths extends PathProviderPlatform {
  _TemporaryNotePaths(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;

  @override
  Future<String?> getTemporaryPath() async => p.join(root, 'tmp');
}

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: const [StudioLocalizations.delegate],
  home: home,
);

void _useLargeSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _expectCapsuleMarkdownBadge(WidgetTester tester, Finder titleOwner) {
  final badgeFinder = find.descendant(
    of: titleOwner,
    matching: find.byType(LanguageBadge),
  );
  expect(badgeFinder, findsOneWidget);
  final badge = tester.widget<LanguageBadge>(badgeFinder);
  expect(badge.language, 'markdown');
  final capsule = find.descendant(
    of: badgeFinder,
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).shape == BoxShape.rectangle &&
          (widget.decoration! as BoxDecoration).borderRadius ==
              BorderRadius.circular(badge.size / 2),
    ),
  );
  expect(capsule, findsOneWidget);
  expect(
    find.descendant(of: badgeFinder, matching: find.text('MD')),
    findsOneWidget,
  );
}

EditorAnalysisController _analysis(WidgetTester tester) => tester
    .widget<EditorProblemsBar>(find.byType(EditorProblemsBar).first)
    .analysis;

String _lineWaves(WidgetTester tester, OpenFile file, int index) {
  final source = file.controller.codeLines[index].text;
  final span = file.controller.buildTextSpan(
    context: tester.element(find.byType(EditorPage)),
    index: index,
    textSpan: TextSpan(text: source),
    style: const TextStyle(),
  );
  expect(span.toPlainText(), source);
  String visit(TextSpan span, TextStyle inherited) {
    final style = inherited.merge(span.style);
    return [
      if (style.decorationStyle == TextDecorationStyle.wavy) span.text ?? '',
      for (final child in span.children ?? const <InlineSpan>[])
        if (child is TextSpan) visit(child, style),
    ].join();
  }

  return visit(span, const TextStyle());
}

Future<void> _waitFor(WidgetTester tester, bool Function() complete) async {
  for (var attempt = 0; attempt < 200; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 20));
    if (complete()) return;
  }
  fail('The real Note consumer did not finish loading or updating.');
}

const _origin = FileCursor(
  baseIndex: 0,
  baseOffset: 0,
  extentIndex: 0,
  extentOffset: 0,
);

class _EditorFixture {
  _EditorFixture(this.directory, this.store, this.first, this.second)
    : settings = SettingsStore(
        storageFile: File(p.join(directory.path, 'settings.json')),
      );

  final Directory directory;
  final ProjectStore store;
  final Project first;
  final Project second;
  final auth = AuthStore();
  final SettingsStore settings;
  bool _disposed = false;

  static Future<_EditorFixture> create() async {
    final directory = await Directory.systemTemp.createTemp('note-consumer-');
    final projects = [
      for (final name in ['First notes', 'Second notes'])
        Project.create(
          name: name,
          path: p.join(directory.path, name),
          type: 'markdown',
          language: 'Markdown',
        ),
    ];
    for (final project in projects) {
      Directory(p.join(project.path, 'docs')).createSync(recursive: true);
      File(
        p.join(project.path, 'README.md'),
      ).writeAsStringSync('# ${project.name}\r\n');
      File(
        p.join(project.path, 'docs', 'chapter.md'),
      ).writeAsStringSync('# Chapter\n\nLocal notes.\n');
    }
    final registry = File(p.join(directory.path, 'projects.json'))
      ..writeAsStringSync(
        jsonEncode({
          'projects': [for (final project in projects) project.toJson()],
        }),
      );
    final store = ProjectStore(storageFile: registry);
    await store.load();
    final fixture = _EditorFixture(
      directory,
      store,
      projects.first,
      projects.last,
    );
    await ProjectHistory.save(
      fixture.first.path,
      cursors: const {},
      openFiles: const [],
      activeFile: null,
      documents: [
        ProjectDocumentSession(
          projectPath: fixture.first.path,
          relativePath: 'README.md',
          cursor: _origin,
          isActive: true,
        ),
        ProjectDocumentSession(
          projectPath: fixture.first.path,
          relativePath: 'docs/chapter.md',
          cursor: _origin,
        ),
        ProjectDocumentSession(
          projectPath: fixture.second.path,
          relativePath: 'README.md',
          cursor: _origin,
        ),
      ],
    );
    await ProjectHistory.saveWorkspaceRoots(fixture.first.path, [
      fixture.first.path,
      fixture.second.path,
    ]);
    return fixture;
  }

  Finder root(Project project) =>
      find.byKey(ValueKey('workspace-root-${project.path}'));

  Finder entry(Project project, String name) =>
      find.descendant(of: root(project), matching: find.text(name));

  Future<EditorController> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      _app(
        EditorPage(
          project: first,
          auth: auth,
          store: store,
          settings: settings,
        ),
      ),
    );
    await _waitFor(
      tester,
      () =>
          find.byType(EditorProblemsBar).evaluate().isNotEmpty &&
          _analysis(tester).editor.files.length == 3,
    );
    // Let restoreSession select the remembered active tab after the last read.
    await tester.pump(const Duration(milliseconds: 40));
    return _analysis(tester).editor;
  }

  Future<ProjectSession> readHistory(
    WidgetTester tester,
    Project project,
  ) async {
    ProjectSession? session;
    ProjectHistory.load(project.path).then((value) => session = value);
    await _waitFor(tester, () => session != null);
    return session!;
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await readHistory(tester, first);
    await readHistory(tester, second);
  }

  Future<void> dispose(WidgetTester tester) async {
    if (_disposed) return;
    _disposed = true;
    await unmount(tester);
    auth.dispose();
    settings.dispose();
    store.dispose();
    await tester.runAsync(() => directory.delete(recursive: true));
  }
}
