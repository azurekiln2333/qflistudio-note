import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/workspace/markdown_workspace.dart';

class _TrackingNoteStore extends NoteStore {
  _TrackingNoteStore({required super.storagePathOverride});

  bool writing = false;

  @override
  Future<void> touch(DocumentLocation location) async {
    writing = true;
    try {
      await super.touch(location);
    } finally {
      writing = false;
    }
  }
}

void main() {
  late Directory directory;
  late _TrackingNoteStore store;

  setUp(() async {
    directory = Directory.systemTemp.createTempSync('note-offline-workspace-');
    store = _TrackingNoteStore(
      storagePathOverride: p.join(directory.path, 'recent.json'),
    );
    await store.load();
  });

  tearDown(() {
    store.dispose();
    directory.deleteSync(recursive: true);
  });

  Future<MarkdownWorkspaceState> open(WidgetTester tester) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
    });
    final key = GlobalKey<MarkdownWorkspaceState>();
    await tester.pumpWidget(
      MaterialApp(
        home: MarkdownWorkspace(
          key: key,
          store: store,
          location: DocumentLocation.path(p.join(directory.path, 'README.md')),
          initialText: '# 本地笔记\n',
        ),
      ),
    );
    await tester.pumpAndSettle();
    return key.currentState!;
  }

  testWidgets(
    'remote links stay in the document and report the offline policy',
    (tester) async {
      final state = await open(tester);
      for (final url in [
        'https://example.com',
        '//example.com/notes.md',
        'javascript:alert(1)',
        'mailto:test@example.com',
        'file://remote.example/share/document.md',
      ]) {
        await state.openLink(url);
        await tester.pumpAndSettle();
        expect(find.textContaining('离线模式不打开外部链接'), findsOneWidget);
        expect(find.byType(MarkdownWorkspace), findsOneWidget);
        expect(state.controller.text, '# 本地笔记\n');
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'local relative Markdown links open through the local document reader',
    (tester) async {
      File(p.join(directory.path, '另一份笔记.md')).writeAsStringSync('# 已打开本地文件\n');
      final state = await open(tester);
      final navigation = state.openLink(Uri.encodeComponent('另一份笔记.md'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final current = tester
          .stateList<MarkdownWorkspaceState>(
            find.byType(MarkdownWorkspace, skipOffstage: false),
          )
          .singleWhere(
            (state) =>
                state.location?.path == p.join(directory.path, '另一份笔记.md'),
          );
      for (
        var attempt = 0;
        attempt < 100 && (current.loading || store.writing);
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(current.loading, isFalse);
      expect(store.writing, isFalse);
      expect(current.controller.text, '# 已打开本地文件\n');
      expect(current.location!.path, p.join(directory.path, '另一份笔记.md'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(current.context).pop();
      await tester.pumpAndSettle();
      await navigation;
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'missing anchors report the local target instead of opening a file',
    (tester) async {
      final state = await open(tester);
      await state.openLink('#不存在');
      await tester.pumpAndSettle();
      expect(find.text('找不到文内标题：不存在'), findsOneWidget);
      expect(find.byType(MarkdownWorkspace), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
