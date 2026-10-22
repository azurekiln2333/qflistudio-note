import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/workspace/cheat_sheet.dart';
import 'package:qfli_note/workspace/markdown_workspace.dart';
import 'package:qfli_studio_core/services/studio_profile.dart';

Widget host(Widget child, {Size size = const Size(1200, 800)}) => MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(home: child),
    );

void main() {
  late Directory temp;
  late NoteStore store;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('qfli_note_widget');
    store = NoteStore(storagePathOverride: p.join(temp.path, 'note.json'));
  });

  tearDown(() {
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  testWidgets('预览渲染语法速查里的全部语法且无异常', (tester) async {
    tester.view.physicalSize = const Size(1000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(const Scaffold(body: MarkdownPreview(source: markdownCheatSheet))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Markdown 语法速查'), findsWidgets);
    expect(find.byType(Table), findsWidgets);
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(find.textContaining('代码块支持', findRichText: true), findsOneWidget);
    expect(find.text('目录'), findsOneWidget);
    expect(find.text('提示'), findsOneWidget);
  });

  testWidgets('预览里勾选任务回调源码序号', (tester) async {
    final toggled = <(int, bool)>[];
    await tester.pumpWidget(host(Scaffold(
      body: MarkdownPreview(
        source: '- [ ] a\n- [x] b\n',
        onToggleTask: (i, v) => toggled.add((i, v)),
      ),
    )));
    await tester.tap(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).last);
    expect(toggled, [(0, true), (1, false)]);
  });

  testWidgets('页内锚点链接滚动到标题，外部链接交给回调', (tester) async {
    final links = <String>[];
    final key = GlobalKey<MarkdownPreviewState>();
    final source = '[跳](#尾部) [外](https://example.com)\n\n${'段落\n\n' * 80}# 尾部\n';
    await tester.pumpWidget(host(Scaffold(
      body: MarkdownPreview(key: key, source: source, onLink: links.add),
    )));
    final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, 0);
    expect(key.currentState!.scrollToAnchor('尾部'), isTrue);
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(links, isEmpty);
  });

  testWidgets('工作台：分栏实时预览、勾选任务写回源码', (tester) async {
    await tester.pumpWidget(host(MarkdownWorkspace(initialText: '# 标题\n\n- [ ] 待办\n', store: store)));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(MarkdownPreview), findsOneWidget);

    await tester.enterText(find.byType(TextField), '# 新标题\n\n- [ ] 待办\n');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('新标题'), findsWidgets);

    await tester.tap(find.byType(Checkbox));
    await tester.pump(const Duration(milliseconds: 300));
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, contains('- [x] 待办'));
  });

  testWidgets('工作台：窄屏在编辑与预览之间切换', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(MarkdownWorkspace(initialText: '**粗**', store: store), size: const Size(400, 800)));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(MarkdownPreview), findsNothing);
    await tester.tap(find.byTooltip('预览 (Ctrl+/)'));
    await tester.pumpAndSettle();
    expect(find.byType(MarkdownPreview), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('工作台：打开本地文件、编辑后 Ctrl+S 写回', (tester) async {
    final file = File(p.join(temp.path, 'doc.md'))..writeAsStringSync('# 原文\n');
    // 真实文件 IO 必须在 runAsync 里跑，假时钟不会推进它。
    Future<void> settleIo() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump();
      }
    }

    await tester.runAsync(() async {
      await tester.pumpWidget(host(MarkdownWorkspace(location: DocumentLocation.path(file.path), store: store)));
    });
    await settleIo();
    expect(find.text('doc.md'), findsOneWidget);
    final editor = tester.widget<TextField>(find.byType(TextField));
    expect(editor.controller!.text, '# 原文\n');

    await tester.enterText(find.byType(TextField), '# 改过\n');
    await tester.pump();
    await tester.runAsync(() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    });
    await settleIo();
    expect(file.readAsStringSync(), '# 改过\n');
    expect(store.recent.first.location.path, file.path);
  });

  testWidgets('工作台：Ctrl+B 加粗、回车续写列表', (tester) async {
    await tester.pumpWidget(host(MarkdownWorkspace(initialText: '', store: store)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    final controller = field.controller!;

    controller.value = const TextEditingValue(text: 'word', selection: TextSelection(baseOffset: 0, extentOffset: 4));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(controller.text, '**word**');

    controller.value = const TextEditingValue(text: '- a', selection: TextSelection.collapsed(offset: 3));
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(text: '- a\n', selection: TextSelection.collapsed(offset: 4)),
    );
    await tester.pump();
    expect(controller.text, '- a\n- ');
  });

  testWidgets('项目内文件：保存交回项目编辑器', (tester) async {
    String? saved;
    final request = DocumentToolRequest(
      path: p.join(temp.path, 'README.md'),
      name: 'README.md',
      text: '# 项目',
      projectPath: temp.path,
      readOnly: false,
      save: (text) async {
        saved = text;
        return null;
      },
    );
    await tester.pumpWidget(host(MarkdownWorkspace.forRequest(request, store: store)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '# 项目改');
    await tester.tap(find.byTooltip('保存 (Ctrl+S)'));
    await tester.pumpAndSettle();
    expect(saved, '# 项目改');
  });

  testWidgets('查找：命中计数与替换全部', (tester) async {
    await tester.pumpWidget(host(MarkdownWorkspace(initialText: 'cat dog cat\ncat', store: store)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'cat');
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    await tester.enterText(fields.at(1), 'bird');
    await tester.tap(find.text('全部替换'));
    await tester.pumpAndSettle();
    final editor = tester.widget<TextField>(fields.last);
    expect(editor.controller!.text, 'bird dog bird\nbird');
  });
}
