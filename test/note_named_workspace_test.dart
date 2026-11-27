import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
// Use the same temporary-path seam as the shared core's Home tests.
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/main.dart' show noteProfile;
import 'package:qfli_studio_core/app.dart';
import 'package:qfli_studio_core/editor/editor_controller.dart';
import 'package:qfli_studio_core/editor/editor_page.dart';
import 'package:qfli_studio_core/editor/editor_problems_bar.dart';
import 'package:qfli_studio_core/editor/file_explorer.dart';
import 'package:qfli_studio_core/editor/project_history.dart';
import 'package:qfli_studio_core/layout/app_form_factor.dart';
import 'package:qfli_studio_core/models/project.dart';
import 'package:qfli_studio_core/services/app_paths.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';
import 'package:qfli_studio_core/store/auth_store.dart';
import 'package:qfli_studio_core/store/project_store.dart';
import 'package:qfli_studio_core/store/settings_store.dart';
import 'package:qfli_studio_core/workspace/saved_workspace.dart';
import 'package:qfli_studio_core/workspace/workspace_store.dart';

const _name = 'Markdown writing workspace';
const _primarySource = '# Primary notes\r\n\r\n本地笔记 😀\r\n';
const _secondarySource = '# Secondary notes\r\n\r\n第二个项目\r\n';
const _workspaceDraft =
    '# Secondary draft 😀\r\n\r\nOnly in this workspace.\r\n';
const _standaloneDraft =
    '# Standalone draft\r\n\r\nSeparate editor buffer.\r\n';
const _standaloneCursor = FileCursor(
  baseIndex: 2,
  baseOffset: 5,
  extentIndex: 2,
  extentOffset: 5,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Fixture fixture;
  late PathProviderPlatform previousPaths;
  StudioProfile? previousProfile;

  setUpAll(() async {
    fixture = await _Fixture.create();
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _TemporaryPaths(fixture.directory.path);
    // Home uses WorkspaceStore.instance. Resolve its real AppPaths dependency
    // into this file's isolated temporary directory before mounting any UI.
    expect(await AppPaths.storageDirectory(), fixture.directory.path);
    // This test measures dirty-buffer isolation without saving either draft.
    await File(p.join(fixture.directory.path, 'qfli_note.json')).writeAsString(
      jsonEncode({
        'preferences': {'autoSave': false},
      }),
    );
    await NoteStore.instance.load();
    expect(NoteStore.instance.preferences.autoSave, isFalse);
    await WorkspaceStore.instance.load();
  });

  setUp(() {
    previousProfile = StudioProfile.current;
    StudioProfile.current = noteProfile;
  });
  tearDown(() => StudioProfile.current = previousProfile);
  tearDownAll(() async {
    PathProviderPlatform.instance = previousPaths;
    fixture.disposeStores();
    await fixture.directory.delete(recursive: true);
  });

  testWidgets(
    'real Note Home saves a named workspace and reopens both owners after app reconstruction',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() => fixture.unmountAndDrain(tester));
      expect(StudioProfile.current, same(noteProfile));
      expect(noteProfile.productKey, StudioProductCatalog.noteKey);
      expect(noteProfile.offlineOnly, isTrue);

      await fixture.mountHome(tester);
      expect(find.text('云端项目'), findsNothing);
      expect(find.byType(FilterChip), findsNothing);
      await tester.tap(find.text(fixture.primary.name).hitTestable());
      await _until(
        tester,
        () => fixture.editor(tester)?.files.length == 1,
        'Opening the Note Home project did not restore its primary document.',
      );
      await fixture.showTree(tester);
      expect(find.byType(FileExplorer).hitTestable(), findsOneWidget);

      // This must be the named dialog exposed by the actual child profile.
      // A legacy membership-only dialog has no name field and fails here.
      final workspaceAction = find.descendant(
        of: find.byType(FileExplorer),
        matching: find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == '工作区项目',
        ),
      );
      await _until(
        tester,
        () => workspaceAction.hitTestable().evaluate().isNotEmpty,
        'The actual Note workspace settings button did not become interactive.',
      );
      await tester.tap(workspaceAction.hitTestable());
      final nameField = find.byKey(const ValueKey('workspace-name-field'));
      await _until(
        tester,
        () => nameField.evaluate().isNotEmpty,
        'The real Note profile did not expose named workspace saving.',
      );
      final secondaryChoice = find.byKey(
        ValueKey('workspace-project-${fixture.secondary.id}'),
      );
      expect(tester.widget<CheckboxListTile>(secondaryChoice).value, isFalse);
      await tester.tap(secondaryChoice);
      await tester.enterText(nameField, _name);
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await _until(
        tester,
        () =>
            WorkspaceStore.instance.workspaces.length == 1 &&
            find.byType(AlertDialog).evaluate().isEmpty &&
            fixture.root(fixture.secondary).evaluate().isNotEmpty,
        'Saving the Note workspace did not attach both project roots.',
      );
      await tester.pump(const Duration(milliseconds: 300));
      final saved = WorkspaceStore.instance.workspaces.single;
      expect(saved.name, _name);
      expect(saved.memberPaths, [fixture.primary.path, fixture.secondary.path]);
      expect(fixture.document(saved).existsSync(), isTrue);
      expect(
        tester.widget<EditorPage>(find.byType(EditorPage)).workspace?.id,
        saved.id,
      );
      await fixture.drain(tester);
      final initialProjectHistory = fixture.history.readAsBytesSync();

      // Both file operations and tree changes go through the actual editor.
      await fixture.expand(tester, fixture.primary);
      await fixture.expand(tester, fixture.secondary);
      await tester.tap(fixture.entry(fixture.secondary, 'README.md'));
      await _until(
        tester,
        () =>
            fixture.editor(tester)?.files.length == 2 &&
            fixture.editor(tester)?.current?.projectRootPath ==
                fixture.secondary.path,
        'The secondary README.md did not open with its own owner.',
      );
      final editor = fixture.editor(tester)!;
      expect(editor.files.map((file) => file.path), [
        fixture.source(fixture.primary).path,
        fixture.source(fixture.secondary).path,
      ]);
      _select(editor, 0, line: 1, offset: 0);
      _select(editor, 1, line: 2, offset: 4);
      await tester.pump();
      await tester.tap(find.byTooltip('收起文件树').hitTestable());
      await tester.pump(const Duration(milliseconds: 300));
      await fixture.showTree(tester);
      expect(fixture.entry(fixture.primary, 'detail.md'), findsOneWidget);
      expect(fixture.entry(fixture.secondary, 'detail.md'), findsOneWidget);
      await fixture.drain(tester);
      expect(
        fixture.history.readAsBytesSync(),
        orderedEquals(initialProjectHistory),
      );

      // Minimize preserves the live named editor, including unsaved text. The
      // same project's standalone Home card must own a separate buffer/tree.
      editor.current!.controller.text = _workspaceDraft;
      expect(editor.current!.dirty, isTrue);
      await fixture.minimize(tester);
      await tester.tap(find.text(fixture.primary.name).hitTestable());
      await _until(
        tester,
        () =>
            fixture.editor(tester) != null &&
            !identical(fixture.editor(tester), editor) &&
            fixture.editor(tester)!.files.length == 1,
        'The standalone Note project reused the named workspace buffer.',
      );
      final standalone = fixture.editor(tester)!;
      expect(standalone.files.single.projectRootPath, fixture.primary.path);
      expect(standalone.files.single.controller.text, _primarySource);
      await fixture.showTree(tester);
      expect(fixture.root(fixture.secondary), findsNothing);
      standalone.current!.controller.text = _standaloneDraft;
      _select(standalone, 0, line: 2, offset: 5);
      expect(standalone.current!.dirty, isTrue);
      await fixture.minimize(tester);
      final savedTab = find.widgetWithText(Tab, '工作区');
      expect(savedTab, findsOneWidget);
      await tester.tap(savedTab);
      await _until(
        tester,
        () => find.text(_name).hitTestable().evaluate().isNotEmpty,
        'The actual Note Home did not expose its named workspace card.',
      );
      await tester.tap(find.text(_name).hitTestable());
      await _until(
        tester,
        () => identical(fixture.editor(tester), editor),
        'Reopening the Note workspace did not resume its retained editor.',
      );
      expect(editor.files.first.controller.text, _primarySource);
      expect(editor.files.last.controller.text, _workspaceDraft);
      expect(editor.files.first.dirty, isFalse);
      expect(editor.files.last.dirty, isTrue);
      expect(standalone.current!.controller.text, _standaloneDraft);
      fixture.expectSourceBytes();

      // Restore the draft in memory before the separate app-reconstruction
      // check. Persistence below covers clean files/cursors/tree, not draft
      // recovery after process death.
      editor.files.last.controller.text = _secondarySource;
      _select(editor, 0, line: 1, offset: 0);
      _select(editor, 1, line: 2, offset: 4);
      // The retained standalone editor also has a legitimate 1500ms history
      // debounce. drain() observes queued writes, not a timer that has not fired
      // yet; dispose would otherwise be the first writer after this snapshot.
      await tester.pump(const Duration(milliseconds: 1600));
      await fixture.drain(tester);
      final standaloneHistory = (await tester.runAsync(
        () => ProjectHistory.load(fixture.primary.path),
      ))!;
      expect(standaloneHistory.openFiles, ['README.md']);
      expect(standaloneHistory.activeFile, 'README.md');
      expect(standaloneHistory.workspaceRoots, isEmpty);
      expect(
        standaloneHistory.documents.map((document) => document.toJson()),
        [
          ProjectDocumentSession(
            projectPath: fixture.primary.path,
            relativePath: 'README.md',
            cursor: _standaloneCursor,
            isActive: true,
          ).toJson(),
        ],
        reason: 'Standalone history must contain only its own file and cursor.',
      );
      expect(
        standaloneHistory.cursors.map(
          (relativePath, cursor) => MapEntry(relativePath, cursor.toJson()),
        ),
        {'README.md': _standaloneCursor.toJson()},
      );
      // Further named-session persistence must leave this independently
      // verified standalone snapshot byte-identical, including at disposal.
      final projectHistory = fixture.history.readAsBytesSync();

      // Destroy QfliApp and its retained editor controller, not just the sidebar.
      await fixture.unmountAndDrain(tester);
      final latest = WorkspaceStore.instance.byId(saved.id)!;
      expect(latest.session.documents.map((document) => document.projectPath), [
        fixture.primary.path,
        fixture.secondary.path,
      ]);
      expect(latest.session.documents.map((document) => document.isActive), [
        false,
        true,
      ]);
      expect(latest.session.documents.first.cursor.baseIndex, 1);
      expect(latest.session.documents.first.cursor.baseOffset, 0);
      expect(latest.session.documents.last.cursor.baseIndex, 2);
      expect(latest.session.documents.last.cursor.baseOffset, 4);
      for (final project in [fixture.primary, fixture.secondary]) {
        expect(latest.session.expandedDirs[project.path], contains('nested'));
      }
      // Named sessions own their state; editing their tabs/tree does not
      // overwrite the project's pre-existing standalone history.
      expect(
        fixture.history.readAsBytesSync(),
        orderedEquals(projectHistory),
        reason:
            'Named session disposal must not alter drained standalone history. '
            'Expected JSON: ${jsonDecode(utf8.decode(projectHistory))}; '
            'actual JSON: ${jsonDecode(fixture.history.readAsStringSync())}',
      );
      fixture.expectSourceBytes();

      await tester.runAsync(() async {
        await WorkspaceStore.instance.load(force: true);
        await fixture.recreateStores();
      });
      await fixture.mountHome(tester);
      final workspaceTab = find.widgetWithText(Tab, '工作区');
      expect(workspaceTab, findsOneWidget);
      await tester.tap(workspaceTab);
      await _until(
        tester,
        () => find.text(_name).hitTestable().evaluate().isNotEmpty,
        'The actual Note Home workspace scope did not list the saved document.',
      );
      await tester.tap(find.text(_name).hitTestable());
      await _until(
        tester,
        () =>
            fixture.editor(tester)?.files.length == 2 &&
            fixture.editor(tester)?.current?.projectRootPath ==
                fixture.secondary.path,
        'The actual Home card did not reconstruct the named Note session.',
      );
      final restored = fixture.editor(tester)!;
      expect(restored, isNot(same(editor)));
      expect(
        tester.widget<EditorPage>(find.byType(EditorPage)).workspace?.id,
        saved.id,
      );
      expect(restored.files.map((file) => file.path), [
        fixture.source(fixture.primary).path,
        fixture.source(fixture.secondary).path,
      ]);
      expect(restored.files.map((file) => file.ownerProjectName), [
        fixture.primary.name,
        fixture.secondary.name,
      ]);
      expect(
        restored.files.every((file) => file.projectType == 'markdown'),
        isTrue,
      );
      expect(restored.files.every((file) => !file.dirty), isTrue);
      expect(restored.files.first.controller.selection.baseIndex, 1);
      expect(restored.files.first.controller.selection.baseOffset, 0);
      expect(restored.current!.controller.selection.baseIndex, 2);
      expect(restored.current!.controller.selection.baseOffset, 4);
      await fixture.showTree(tester);
      await _until(
        tester,
        () =>
            fixture.entry(fixture.primary, 'detail.md').evaluate().isNotEmpty &&
            fixture.entry(fixture.secondary, 'detail.md').evaluate().isNotEmpty,
        'The named workspace did not restore both roots\' expanded directories.',
      );
      fixture.expectSourceBytes();
      expect(StudioProfile.current, same(noteProfile));
      expect(tester.takeException(), isNull);
    },
  );
}

class _Fixture {
  _Fixture(this.directory, this.primary, this.secondary);

  final Directory directory;
  final Project primary;
  final Project secondary;
  late ProjectStore store;
  late AuthStore auth;
  late SettingsStore settings;

  File get registry => File(p.join(directory.path, 'projects.json'));
  File get history => File(p.join(primary.path, 'history.json'));
  File source(Project project) => File(p.join(project.path, 'README.md'));
  File document(SavedWorkspace workspace) =>
      File(p.join(directory.path, 'workspaces', '${workspace.id}.json'));
  Finder root(Project project) =>
      find.byKey(ValueKey('workspace-root-${project.path}'));
  Finder entry(Project project, String name) =>
      find.descendant(of: root(project), matching: find.text(name));

  static Future<_Fixture> create() async {
    final directory = await Directory.systemTemp.createTemp('note_named_ws_');
    Project project(String name, String folder) => Project.create(
      name: name,
      path: p.join(directory.path, folder),
      language: 'Markdown',
      type: 'markdown',
    );
    final fixture = _Fixture(
      directory,
      project('Primary Note', 'primary'),
      project('Secondary Note', 'secondary'),
    );
    for (final project in [fixture.primary, fixture.secondary]) {
      await Directory(p.join(project.path, 'nested')).create(recursive: true);
      await File(
        p.join(project.path, 'nested', 'detail.md'),
      ).writeAsString('# Nested notes\n');
    }
    await fixture.source(fixture.primary).writeAsString(_primarySource);
    await fixture.source(fixture.secondary).writeAsString(_secondarySource);
    await fixture.registry.writeAsString(
      jsonEncode({
        'projects': [fixture.primary.toJson(), fixture.secondary.toJson()],
      }),
    );
    await ProjectHistory.save(
      fixture.primary.path,
      cursors: const {},
      openFiles: const ['README.md'],
      activeFile: 'README.md',
    );
    await fixture._createStores();
    return fixture;
  }

  Future<void> _createStores() async {
    store = ProjectStore(storageFile: registry);
    auth = AuthStore();
    settings = SettingsStore(
      storageFile: File(p.join(directory.path, 'settings.json')),
    );
    await store.load();
  }

  Future<void> recreateStores() async {
    disposeStores();
    await _createStores();
  }

  void disposeStores() {
    store.dispose();
    auth.dispose();
    settings.dispose();
  }

  Future<void> mountHome(WidgetTester tester) async {
    // This fixture explicitly exercises the phone Home/minimize scenario.
    await tester.pumpWidget(
      QfliApp(
        store: store,
        auth: auth,
        settings: settings,
        formFactor: AppFormFactor.phone,
      ),
    );
    await _until(
      tester,
      () => find.text(primary.name).hitTestable().evaluate().isNotEmpty,
      'The actual Note Home did not show its registered project.',
    );
  }

  EditorController? editor(WidgetTester tester) {
    final bar = find.byType(EditorProblemsBar).hitTestable();
    if (bar.evaluate().isEmpty) return null;
    return tester.widget<EditorProblemsBar>(bar).analysis.editor;
  }

  Future<void> showTree(WidgetTester tester) async {
    await _until(
      tester,
      () =>
          find.byTooltip('打开文件树').hitTestable().evaluate().isNotEmpty ||
          find.byTooltip('收起文件树').hitTestable().evaluate().isNotEmpty,
      'The editor tree toggle did not become interactive.',
    );
    final closed = find.byTooltip('打开文件树').hitTestable();
    if (closed.evaluate().isNotEmpty) await tester.tap(closed);
    // Start AnimatedAlign at the current fake time before advancing it. A
    // single duration pump starts the animation at its end time, when the
    // root's center can be visible while the settings button is still clipped.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await _until(
      tester,
      () => root(primary).hitTestable().evaluate().isNotEmpty,
      'The primary project tree did not open.',
    );
  }

  Future<void> minimize(WidgetTester tester) async {
    await tester.tap(find.byTooltip('暂时收起编辑器').hitTestable());
    await _until(
      tester,
      () => editor(tester) == null,
      'The actual Note editor did not minimize to Home.',
    );
  }

  Future<void> expand(WidgetTester tester, Project project) async {
    await _until(
      tester,
      () => entry(project, 'nested').evaluate().isNotEmpty,
      'The ${project.name} folder did not load.',
    );
    await tester.tap(entry(project, 'nested'));
    await _until(
      tester,
      () => entry(project, 'detail.md').evaluate().isNotEmpty,
      'The ${project.name} folder did not expand.',
    );
  }

  Future<void> unmountAndDrain(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await drain(tester);
  }

  Future<void> drain(WidgetTester tester) async {
    var done = false;
    final pending = Future.wait([
      WorkspaceStore.instance.settle(),
      ProjectHistory.load(primary.path),
      store.refresh(),
    ]);
    pending.then((_) => done = true);
    await _until(
      tester,
      () => done,
      'Queued workspace/history writes did not drain.',
    );
    await pending;
  }

  void expectSourceBytes() {
    expect(source(primary).readAsStringSync(), _primarySource);
    expect(source(secondary).readAsStringSync(), _secondarySource);
    for (final project in [primary, secondary]) {
      expect(
        File(p.join(project.path, 'nested', 'detail.md')).readAsStringSync(),
        '# Nested notes\n',
      );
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

void _select(
  EditorController editor,
  int fileIndex, {
  required int line,
  required int offset,
}) {
  final controller = editor.files[fileIndex].controller;
  controller.selection = controller.selection.copyWith(
    baseIndex: line,
    baseOffset: offset,
    extentIndex: line,
    extentOffset: offset,
  );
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
