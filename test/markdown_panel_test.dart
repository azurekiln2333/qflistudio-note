import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/workspace/markdown_problems.dart';
import 'package:qfli_note/workspace/markdown_workspace.dart';

void main() {
  late Directory directory;
  late NoteStore store;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('markdown-panel-');
    store = NoteStore(
      storagePathOverride: p.join(directory.path, 'settings.json'),
    );
  });
  tearDown(() => directory.deleteSync(recursive: true));

  testWidgets(
    'unsaved edits update both source diagnostics and navigable Problems',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<MarkdownWorkspaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: MarkdownWorkspace(
            key: key,
            initialText: '# Note\n\n[跳转](#missing)\n',
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final state = key.currentState!;
      expect(
        state.diagnostics.value.map((d) => d.code),
        contains('broken-anchor'),
      );
      expect(state.controller.diagnostics, state.diagnostics.value);
      state.togglePanel();
      await tester.pumpAndSettle();
      final panel = tester.widget<MarkdownProblems>(
        find.byType(MarkdownProblems),
      );
      final item = panel.items.singleWhere((p) => p.code == 'broken-anchor');
      // Invoke the actual panel selection callback and verify the real editor state.
      panel.onSelect(item);
      await tester.pumpAndSettle();
      expect(state.controller.selection.baseOffset, item.start);
      expect(state.controller.selection.extentOffset, item.end);
      expect(state.editorFocus.hasFocus, isTrue);
      await tester.enterText(
        find.byType(TextField).first,
        '# Note\n\n[跳转](#note)\n',
      );
      await tester.pump(const Duration(milliseconds: 160));
      await tester.pump();
      expect(state.diagnostics.value, isEmpty);
      expect(state.controller.diagnostics, isEmpty);
      expect(find.text('问题 (0)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Output shows real activity, supports clear, and bounds its history',
    (tester) async {
      final key = GlobalKey<MarkdownWorkspaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: MarkdownWorkspace(
            key: key,
            initialText: '# Offline\n',
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final state = key.currentState!;
      state.togglePanel();
      await tester.pumpAndSettle();
      await tester.tap(find.text('输出'));
      await tester.pumpAndSettle();
      expect(find.textContaining('预览已更新'), findsWidgets);
      for (var i = 0; i < 125; i++) {
        state.recordOutput('事件 $i');
      }
      await tester.pump();
      expect(state.output.value.length, 100);
      expect(state.output.value.first, '事件 25');
      expect(state.output.value.last, '事件 124');
      await tester.tap(find.text('清空输出'));
      await tester.pump();
      expect(state.output.value, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
