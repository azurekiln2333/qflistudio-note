import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/main.dart' show noteProfile;
import 'package:qfli_note/workspace/markdown_workspace.dart';
import 'package:qfli_studio_core/pages/quick_tools_page.dart';
import 'package:qfli_note/workspace/markdown_tools.dart';
import 'package:qfli_note/workspace/note_hub_page.dart';
import 'package:qfli_studio_core/store/project_store.dart';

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

/// 工具页的真实交互测试：直接驱动 [MarkdownToolsView] 的按钮和输入框，
/// 断言的是「工具做了什么」，不是「有没有渲染出某个常量」。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late _TrackingNoteStore store;
  String? clipboard;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('qfli_note_tools');
    store = _TrackingNoteStore(
      storagePathOverride: p.join(temp.path, 'note.json'),
    );
    await store.load();
    await NoteStore.instance.load();
    clipboard = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    store.dispose();
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  // MaterialApp 会用自己的 MediaQuery 覆盖外层，所以只设置 view 尺寸，
  // 字号缩放用 builder 在 Scaffold 之上再叠一层。
  Widget host(Widget child, {double textScale = 1}) => MaterialApp(
    home: child,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: inner!,
    ),
  );

  void sizeView(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  TextEditingController editorOf(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  String statText(WidgetTester tester, String id) {
    final chip = find.byKey(ValueKey('stat-$id'));
    expect(chip, findsOneWidget, reason: '缺少统计项 $id');
    final texts = tester.widgetList<Text>(
      find.descendant(of: chip, matching: find.byType(Text)),
    );
    return texts.first.data!;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('MarkdownToolkit（纯函数）', () {
    test('整篇表格对齐：逐块补齐 | 两侧空白，围栏代码里的表格不动', () {
      const source = '# t\n\n|a|bb|\n|-|-|\n|1|2|\n\n```\n|x|y|\n|-|-|\n```\n';
      final result = MarkdownToolkit.formatTables(source);
      expect(result.tables, 1);
      expect(
        result.text,
        '# t\n\n'
        '| a   | bb  |\n'
        '| --- | --- |\n'
        '| 1   | 2   |\n'
        '\n```\n|x|y|\n|-|-|\n```\n',
      );
      // 代码块里的表格保持原样，编辑器的原文没有被「顺手格式化」。
      expect(result.text, contains('|x|y|'));
    });

    test('表格对齐：空文档与只有散文时返回原文、计数为 0', () {
      expect(MarkdownToolkit.formatTables('').tables, 0);
      expect(MarkdownToolkit.formatTables('普通段落\n\n- 列表').text, '普通段落\n\n- 列表');
      // 只有竖线没有分隔行 → 不是表格。
      expect(MarkdownToolkit.tableCount('|a|b|\n|c|d|'), 0);
    });

    test('表格对齐保留 CRLF 换行与对齐标记', () {
      final result = MarkdownToolkit.formatTables(
        '|l|c|r|\r\n|:--|:-:|--:|\r\n|1|2|3|',
      );
      expect(result.tables, 1);
      expect(result.text.split('\r\n'), hasLength(3));
      // 对齐标记原样保留，列宽至少 3（与 MarkdownCommands 的算法一致）。
      expect(result.text, contains('| :-- | :-: | --: |'));
      expect(result.text, contains('| 1   |  2  |   3 |'));
    });

    test('tableCount 统计多张表并忽略代码围栏里的表', () {
      const source = '|a|b|\n|-|-|\n\n```\n|c|d|\n|-|-|\n```\n\n|e|f|\n|-|-|\n';
      expect(MarkdownToolkit.tableCount(source), 2);
      expect(MarkdownToolkit.tableCount('```\n|c|d|\n|-|-|\n```\n'), 0);
      expect(MarkdownToolkit.tableCount('|a|b|\n|-|-|\n\n|c|d|\n|-|-|\n'), 2);
    });

    test('目录：按标题层级缩进，锚点与预览/导出同源', () {
      final toc = MarkdownToolkit.buildToc(
        '# 一级\n\n## 二级 标题\n\n### 三级\n\n# 另一个一级\n',
      );
      expect(
        toc,
        '- [一级](#一级)\n  - [二级 标题](#二级-标题)\n    - [三级](#三级)\n- [另一个一级](#另一个一级)',
      );
      expect(MarkdownToolkit.buildToc('没有标题'), isEmpty);
      expect(
        MarkdownToolkit.buildToc('# A\n\n## B\n', maxLevel: 1),
        '- [A](#a)',
        reason: 'maxLevel 要真的过滤掉更深的标题',
      );
    });

    test('目录跳过围栏代码块里的伪标题', () {
      final toc = MarkdownToolkit.buildToc('# 真标题\n\n```\n# 假标题\n```\n');
      expect(toc, '- [真标题](#真标题)');
    });

    test('目录复用解析器的重复标题锚点并转义 Markdown 标签', () {
      const source = '# Same\n\n## Same\n\n# Same\n\n# A [b]\n';
      final toc = MarkdownToolkit.buildToc(source);
      expect(toc, contains('- [Same](#same)'));
      expect(toc, contains('  - [Same](#same-1)'));
      expect(toc, contains('- [Same](#same-2)'));
      expect(toc, contains(r'- [A \[b\]](#a-b)'));
      expect(
        MarkdownToolkit.buildToc(source, maxLevel: 1),
        contains('#same-2'),
      );
      final html = MarkdownHtmlExporter.renderBody('$toc\n\n$source');
      for (final id in ['same', 'same-1', 'same-2', 'a-b']) {
        expect(html, contains('href="#$id"'));
        expect(html, contains('id="$id"'));
      }
    });

    test('表格工具保留缩进代码与 Front Matter 原文', () {
      const source =
          '---\n|meta|value|\n|-|-|\n---\n\n'
          '    |code|sample|\n    |-|-|\n\n'
          '|a|b|\n|-|-|\n';
      final result = MarkdownToolkit.formatTables(source);
      expect(result.tables, 1);
      expect(result.text, startsWith('---\n|meta|value|\n|-|-|\n---'));
      expect(result.text, contains('    |code|sample|\n    |-|-|'));
      expect(result.text, endsWith('| a   | b   |\n| --- | --- |\n'));
    });

    test('独立 HTML：内联样式、无脚本 / 外链 / 远程资源', () {
      const source =
          '# 标题\n\n![远程](https://x/y.png)\n\n<script src="https://evil/x.js"></script>\n';
      final html = MarkdownHtmlExporter.renderDocument(
        source,
        title: '测试 "标题"',
      );
      expect(html, contains('<title>测试 &quot;标题&quot;</title>'));
      expect(html, contains('<h1'));
      expect(html, isNot(contains('<script')));
      expect(html, isNot(contains('<link')));
      expect(
        html,
        isNot(
          matches(RegExp(r'<(?:img|script|iframe)\b[^>]*\bsrc="https?://')),
        ),
      );
      expect(html, contains('&lt;script src="https://evil/x.js"&gt;'));
      expect(html, contains('<style>'));
    });

    test('Front Matter 标题优先于文件名', () {
      final html = MarkdownHtmlExporter.renderDocument(
        '---\ntitle: 文章标题\n---\n\n正文\n',
        title: '文件名',
      );
      expect(html, contains('<title>文章标题</title>'));
    });
  });

  group('工具页界面', () {
    testWidgets('源码直接可编辑，预览走同一个解析器并实时更新', (tester) async {
      await tester.pumpWidget(
        host(Scaffold(body: MarkdownToolsView(store: store))),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
      expect(find.byType(MarkdownPreview), findsOneWidget);

      await tester.enterText(find.byType(TextField), '# 新的标题\n\n**粗体**\n');
      await settle(tester);

      final preview = tester.widget<MarkdownPreview>(
        find.byType(MarkdownPreview),
      );
      expect(preview.source, contains('# 新的标题'));
      expect(
        find.text('新的标题'),
        findsWidgets,
        reason: '预览应由共享 MarkdownParser 渲染出 h1',
      );
      expect(find.byType(MarkdownPreview), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('统计随输入更新', (tester) async {
      await tester.pumpWidget(
        host(Scaffold(body: MarkdownToolsView(store: store))),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        '你好世界\n\nhello markdown\n',
      );
      await settle(tester);

      // 4 个汉字 + 2 个英文词。
      expect(statText(tester, 'words'), '6');
      expect(statText(tester, 'lines'), '4');
      expect(statText(tester, 'paragraphs'), '2');
      expect(
        statText(tester, 'characters'),
        '${'你好世界\n\nhello markdown\n'.length}',
      );
    });

    testWidgets('大纲列出标题，点一下就跳到源码里的位置', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField),
        '# 甲\n\n正文\n\n## 乙\n\n正文\n',
      );
      await settle(tester);

      expect(find.byKey(const ValueKey('outline-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('outline-1')), findsOneWidget);
      expect(statText(tester, 'headings'), '2');

      await tester.tap(find.byKey(const ValueKey('outline-1')));
      await tester.pumpAndSettle();
      expect(editorOf(tester).selection.baseOffset, '# 甲\n\n正文\n\n'.length);
    });

    testWidgets('「对齐表格」直接改源码并提示数量；没有表格时给出说明', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();
      expect(find.text('没有找到可以对齐的表格'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '|a|bb|\n|-|-|\n|1|2|\n');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();

      expect(find.text('已对齐 1 个表格'), findsOneWidget);
      expect(
        editorOf(tester).text,
        '| a   | bb  |\n| --- | --- |\n| 1   | 2   |\n',
      );
      expect(statText(tester, 'tables'), '1');
    });

    testWidgets('光标在表格里时只对齐当前表格', (tester) async {
      const text = '|a|b|\n|-|-|\n|1|2|\n\n|ccc|d|\n|-|-|\n|3|4|\n';
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: text),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final controller = editorOf(tester);
      controller.selection = TextSelection.collapsed(
        offset: text.indexOf('|1|') + 1,
      );
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();

      expect(find.text('已对齐光标所在的表格'), findsOneWidget);
      expect(controller.text, contains('| a   | b   |'));
      // 第二张表没被光标的表格操作波及。
      expect(controller.text, contains('|ccc|d|'));
    });

    testWidgets('光标在代码围栏内不会改写示例表格', (tester) async {
      const text = '```markdown\n|sample|code|\n|-|-|\n```\n\n|a|b|\n|-|-|\n';
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: text),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final controller = editorOf(tester);
      controller.selection = const TextSelection.collapsed(offset: 15);
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();
      expect(
        controller.text,
        startsWith('```markdown\n|sample|code|\n|-|-|\n```'),
      );
      expect(controller.text, endsWith('| a   | b   |\n| --- | --- |\n'));
      expect(find.text('已对齐 1 个表格'), findsOneWidget);
    });

    testWidgets('当前表格对齐保留 CRLF 换行', (tester) async {
      const text = '|a|b|\r\n|-|-|\r\n|1|2|\r\n';
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: text),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final controller = editorOf(tester);
      controller.selection = const TextSelection.collapsed(offset: 2);
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();
      expect(
        controller.text,
        '| a   | b   |\r\n| --- | --- |\r\n| 1   | 2   |\r\n',
      );
    });

    testWidgets('「插入目录」在光标处写入带锚点的目录', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: ''),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tool-insert-toc')));
      await tester.pumpAndSettle();
      expect(find.text('文档里还没有标题，先写几个 # 标题'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '# 用法\n\n## 安装\n');
      await settle(tester);
      final controller = editorOf(tester);
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
      await tester.tap(find.byKey(const ValueKey('tool-insert-toc')));
      await tester.pumpAndSettle();

      expect(controller.text, '# 用法\n\n## 安装\n\n- [用法](#用法)\n  - [安装](#安装)\n');
    });

    testWidgets('复制 HTML 与复制完整 HTML 都把内容写进剪贴板', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(store: store, initialText: '# 甲\n'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('tool-copy-html')));
      await tester.pumpAndSettle();
      expect(clipboard, contains('<h1'));
      expect(clipboard, isNot(contains('<!DOCTYPE')));

      await tester.tap(find.byKey(const ValueKey('tool-copy-document')));
      await tester.pumpAndSettle();
      expect(clipboard, contains('<!DOCTYPE html>'));
      expect(clipboard, contains('<h1'));
      expect(clipboard, isNot(contains('<script')));
      expect(clipboard, isNot(contains('cdn.jsdelivr.net')));
      expect(find.textContaining('已复制完整 HTML'), findsOneWidget);
    });

    testWidgets('预览里勾选任务会写回源码', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(
              store: store,
              initialText: '- [ ] 甲\n- [ ] 乙\n',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(editorOf(tester).text, '- [x] 甲\n- [ ] 乙\n');
    });

    testWidgets('离线：远程图片变成占位、远程链接只提示不发请求', (tester) async {
      await tester.pumpWidget(
        host(
          Scaffold(
            body: MarkdownToolsView(
              store: store,
              initialText:
                  '![远程图](https://example.com/a.png)\n\n[外链](https://example.com/page)\n',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final preview = tester.widget<MarkdownPreview>(
        find.byType(MarkdownPreview),
      );
      expect(preview.source, editorOf(tester).text, reason: '预览必须收到未经改写的完整源码');
      // 由中央资源策略阻止自动加载，源码和预览输入都保持作者原样。
      expect(editorOf(tester).text, contains('https://example.com/a.png'));
      expect(find.textContaining('已阻止远程资源'), findsOneWidget);
      expect(
        find.byType(Image),
        findsNothing,
        reason: '不能为远程图片构造 ImageProvider',
      );

      final link = find.descendant(
        of: find.byType(MarkdownPreview),
        matching: find.text('外链', findRichText: true),
      );
      expect(link, findsOneWidget);
      // 段落 Text 是整行宽，直接点控件中心会落在文字之外，必须点文字范围。
      await tester.tapOnText(find.textRange.ofSubstring('外链'));
      await tester.pumpAndSettle();
      expect(find.textContaining('离线模式：不打开外部链接'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('窄屏 + 大字号：工具都直接可见可点，无溢出', (tester) async {
      sizeView(tester, const Size(360, 640));
      await tester.pumpWidget(
        host(Scaffold(body: MarkdownToolsView(store: store)), textScale: 1.8),
      );
      await tester.pumpAndSettle();

      // 上下分栏：源码与预览同时存在，工具按钮不用翻菜单。
      expect(find.byType(MarkdownPreview), findsOneWidget);
      expect(find.byType(PopupMenuButton), findsNothing);
      for (final key in [
        'tool-format-tables',
        'tool-insert-toc',
        'tool-copy-html',
        'tool-copy-document',
      ]) {
        expect(find.byKey(ValueKey(key)), findsOneWidget, reason: '$key 应直接可见');
      }
      expect(statText(tester, 'words'), isNotEmpty);

      await tester.enterText(find.byType(TextField), '|a|bb|\n|-|-|\n|1|2|\n');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();
      expect(find.text('已对齐 1 个表格'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('宽屏并排显示源码与预览', (tester) async {
      sizeView(tester, const Size(1200, 900));
      await tester.pumpWidget(
        host(Scaffold(body: MarkdownToolsView(store: store))),
      );
      await tester.pumpAndSettle();
      final editorRect = tester.getRect(find.byType(TextField));
      final previewRect = tester.getRect(find.byType(MarkdownPreview));
      expect(
        previewRect.left,
        greaterThan(editorRect.right),
        reason: '宽屏应是左右并排',
      );
    });
  });

  group('「功能」页', () {
    testWidgets('工具直接铺在页面上，最近文档仍可打开', (tester) async {
      sizeView(tester, const Size(1200, 900));
      final file = File(p.join(temp.path, '笔记.md'))..writeAsStringSync('# 甲\n');
      await tester.runAsync(
        () => store.touch(DocumentLocation.path(file.path)),
      );
      // 先把偏好 / 最近文件读完：否则「最近打开」区会一直转圈，pumpAndSettle 永不结束。
      await tester.runAsync(store.load);

      await tester.pumpWidget(host(NoteHubPage(store: store)));
      await tester.pumpAndSettle();

      expect(find.byType(MarkdownToolsView), findsOneWidget);
      expect(find.byType(MarkdownPreview), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-format-tables')), findsOneWidget);
      // 没有「点进去才见到工具」的启动卡片，也没有二级工具菜单。
      expect(find.byType(PopupMenuButton), findsNothing);
      // 文档入口还在：工具栏按钮 + 最近打开列表。
      expect(find.byTooltip('打开文件'), findsOneWidget);
      expect(find.byTooltip('新建笔记'), findsOneWidget);
      expect(find.text('笔记.md'), findsOneWidget);

      // 点最近文档进入工作台（真实文件 IO，用 runAsync 推进）。
      await tester.ensureVisible(find.text('笔记.md'));
      await tester.tap(find.text('笔记.md'));
      await tester.pump();
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (find.byType(MarkdownWorkspace).evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(find.byType(MarkdownWorkspace), findsOneWidget);
      final workspace = tester.state<MarkdownWorkspaceState>(
        find.byType(MarkdownWorkspace),
      );
      while ((workspace.loading || store.writing) &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(workspace.loading, isFalse, reason: '等待真实文件读取完成');
      expect(store.writing, isFalse, reason: '等待真实加载触发的最近文档存储队列');
      expect(workspace.loadError, isNull);
      expect(workspace.controller.text, '# 甲\n');
      await tester.pumpAndSettle();
      expect(
        find.byType(MarkdownToolsView),
        findsNothing,
        reason: '打开文档应进入工作台',
      );
      expect(find.text('笔记.md'), findsWidgets);
    });

    testWidgets('内嵌 tab 模式：不嵌套 Scaffold/AppBar，工具仍直接可见', (tester) async {
      sizeView(tester, const Size(1000, 800));
      // 模拟 shell 的 FunctionsTab：外层已有 Scaffold + AppBar。
      await tester.runAsync(store.load);
      await tester.pumpWidget(
        host(
          Scaffold(
            appBar: AppBar(title: const Text('功能')),
            body: NoteHubPage(store: store, embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byType(Scaffold),
        findsOneWidget,
        reason: '内嵌模式不能再建 Scaffold',
      );
      expect(find.byType(AppBar), findsOneWidget, reason: 'AppBar 只属于外层 shell');
      expect(find.byType(MarkdownToolsView), findsOneWidget);
      expect(find.byKey(const ValueKey('tool-format-tables')), findsOneWidget);
      // 内嵌模式没有 AppBar，文档入口落在内容顶部。
      expect(find.text('新建笔记'), findsOneWidget);
      expect(find.text('打开文件'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '|a|bb|\n|-|-|\n|1|2|\n');
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('tool-format-tables')));
      await tester.pumpAndSettle();
      expect(find.text('已对齐 1 个表格'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('profile 的真实 FunctionsTab 入口使用内嵌工具', (tester) async {
      sizeView(tester, const Size(1000, 800));
      await tester.runAsync(store.load);
      await tester.pumpWidget(
        host(
          FunctionsTab(
            store: ProjectStore(),
            onOpenTerminal: () {},
            toolsTabBuilder: noteProfile.toolsTabBuilder,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byType(MarkdownToolsView), findsOneWidget);
      expect(find.byType(MarkdownPreview), findsOneWidget);
    });

    for (final width in [360.0, 1200.0]) {
      testWidgets('真实 FunctionsTab 在 $width 宽度直接完成工具交互', (tester) async {
        sizeView(tester, Size(width, 900));
        final projects = ProjectStore();
        var terminalOpened = 0;
        await tester.pumpWidget(
          host(
            FunctionsTab(
              store: projects,
              onOpenTerminal: () => terminalOpened++,
              toolsTabBuilder: noteProfile.toolsTabBuilder,
            ),
            textScale: width < 900 ? 1.8 : 1,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Scaffold), findsOneWidget);
        expect(find.byType(AppBar), findsOneWidget);
        expect(find.byType(MarkdownToolsView), findsOneWidget);
        expect(find.byType(PopupMenuButton), findsNothing);
        await tester.tap(find.byKey(const ValueKey('tool-open-terminal')));
        expect(terminalOpened, 1, reason: '终端必须调用 shell 传入的真实回调');

        const text = '# 文档\n\n## 子节\n\n|a|bb|\n|-|-|\n|1|2|\n';
        await tester.enterText(find.byType(TextField), text);
        await settle(tester);
        expect(statText(tester, 'headings'), '2');
        expect(statText(tester, 'tables'), '1');
        expect(
          tester.widget<MarkdownPreview>(find.byType(MarkdownPreview)).source,
          text,
        );

        final format = find.byKey(const ValueKey('tool-format-tables'));
        await tester.ensureVisible(format);
        await tester.tap(format);
        await tester.pumpAndSettle();
        expect(editorOf(tester).text, contains('| a   | bb  |'));

        final controller = editorOf(tester);
        controller.selection = TextSelection.collapsed(
          offset: controller.text.length,
        );
        final toc = find.byKey(const ValueKey('tool-insert-toc'));
        await tester.ensureVisible(toc);
        await tester.tap(toc);
        await tester.pumpAndSettle();
        expect(controller.text, contains('- [文档](#文档)\n  - [子节](#子节)'));
        expect(
          tester.widget<MarkdownPreview>(find.byType(MarkdownPreview)).source,
          controller.text,
        );

        final copyBody = find.byKey(const ValueKey('tool-copy-html'));
        await tester.ensureVisible(copyBody);
        await tester.tap(copyBody);
        await tester.pumpAndSettle();
        expect(clipboard, MarkdownHtmlExporter.renderBody(controller.text));

        final copyDocument = find.byKey(const ValueKey('tool-copy-document'));
        await tester.ensureVisible(copyDocument);
        await tester.tap(copyDocument);
        await tester.pumpAndSettle();
        expect(
          clipboard,
          MarkdownHtmlExporter.renderDocument(
            controller.text,
            title: 'Markdown 工具页',
          ),
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        projects.dispose();
      });
    }
  });
}
