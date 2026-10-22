/// 「功能」页里的 Markdown 工具：直接可用的源码编辑 + 实时预览 + 大纲 +
/// 统计 + 表格对齐 + HTML 工具。
///
/// 设计取舍（对照官方工具的取证见任务报告的 research 说明）：
/// - VS Code 的 Markdown 支持把「大纲」做成常驻的文档结构视图、预览与编辑器并排
///   且滚动同步；JetBrains 的 Markdown 插件默认在源码旁边显示实时预览，并允许
///   在竖屏下改成上下分栏（Editor / Preview 切换），另外提供
///   「Generate / Update Table of Contents」和表格对齐（Align Left/Center/Right）。
/// - 所以这里**不**再放一个二级工具菜单，也不放「点进去才见到工具」的启动卡片：
///   大纲、统计、表格对齐、目录生成、HTML 复制全部一字排开直接可点。
///
/// 预览复用的是工作台同一个 [MarkdownPreview]（同一套 `MarkdownParser` +
/// 导出锚点），源码框复用 [MarkdownHighlightController]，表格对齐复用
/// [MarkdownCommands] 的算法——工具页只是把它们摆到明面上，不另写一套解析。
///
/// 全部功能离线可用：预览与导出共用中央资源策略，源码始终保持作者原样。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_studio_core/editor/editor_fonts.dart';

import '../document/note_store.dart';
import '../markdown/md_analysis.dart';
import '../markdown/md_commands.dart';
import '../markdown/md_export.dart';
import '../markdown/md_highlight_controller.dart';
import '../markdown/md_preview.dart';
import '../markdown/md_resource_policy.dart';
import '../markdown/md_syntax.dart';

/// 工具页的默认草稿：一份能立刻试出每个工具的短文档。
const String markdownToolsScratchpad = r'''# Markdown 工具页

在左边直接改，右边立刻渲染。大纲、字数、表格对齐、目录和 HTML 复制都在这一页上，全部离线。

## 试试表格

| 工具 | 作用 |
| --- | --- |
| 对齐表格 | 补齐竖线两侧的空白，按分隔行决定左中右 |
| 插入目录 | 按当前标题生成带锚点的目录 |

## 试试任务

- [ ] 在预览里勾选，源码会同步改写
- [ ] 点「插入目录」把目录写进光标处
''';

/// 工具页背后的纯函数：可以脱离界面单独测试。
///
/// 离线资源策略、HTML 导出和预览渲染都**不在这里**实现：它们由
/// `MarkdownResourcePolicy` / `MarkdownHtmlExporter` / `MarkdownPreview` 共享，
/// 工具页只调用同一份实现，不另写一套正则消毒器。
abstract final class MarkdownToolkit {
  /// 严格意义上的表格行：非空且含竖线。
  static bool _isTableRow(String line) =>
      line.trim().isNotEmpty && line.contains('|');

  /// 表格分隔行：`| --- | :--: |` 之类。
  static bool _isTableSeparator(String line) {
    final trimmed = line.trim();
    if (!trimmed.contains('-')) return false;
    var body = trimmed;
    if (body.startsWith('|')) body = body.substring(1);
    if (body.endsWith('|')) body = body.substring(0, body.length - 1);
    final cells = body.split('|');
    if (cells.isEmpty) return false;
    final cell = RegExp(r'^\s*:?-+:?\s*$');
    for (final value in cells) {
      if (!cell.hasMatch(value)) return false;
    }
    return true;
  }

  /// 文档里 GFM 表格的块数（围栏代码块里的竖线不算）。
  static int tableCount(String source) => _tableBlocks(source).length;

  /// 文本里每个表格块的行区间（0 起、含首尾行）。
  static List<({int start, int end})> _tableBlocks(String source) {
    final all = MarkdownAnalysis.lines(source);
    final mask = MarkdownAnalysis.codeMask(all);
    final blocks = <({int start, int end})>[];
    var i = 0;
    while (i < all.length) {
      if (mask[i] || !_isTableRow(all[i].text)) {
        i++;
        continue;
      }
      var end = i;
      while (end + 1 < all.length &&
          !mask[end + 1] &&
          _isTableRow(all[end + 1].text)) {
        end++;
      }
      // 表头 + 分隔行至少两行，且第二行必须是分隔行。
      final candidate = all
          .sublist(i, end + 1)
          .map((line) => line.text)
          .join('\n');
      final inBody =
          all[i].offset >=
          (MarkdownAnalysis.frontMatter(source)?.endOffset ?? 0);
      if (inBody &&
          end > i &&
          _isTableSeparator(all[i + 1].text) &&
          MarkdownParser.parse(
            candidate,
          ).any((node) => node is md.Element && node.tag == 'table')) {
        blocks.add((start: i, end: end));
        i = end + 1;
      } else {
        i = end + 1;
      }
    }
    return blocks;
  }

  /// 把整篇文档里的每个表格都对齐；[tables] 是实际处理的表格数。
  static ({String text, int tables}) formatTables(String source) {
    final blocks = _tableBlocks(source);
    if (blocks.isEmpty) return (text: source, tables: 0);
    final all = MarkdownAnalysis.lines(source);
    final eol = source.contains('\r\n') ? '\r\n' : '\n';
    final buffer = StringBuffer();
    var cursor = 0;
    var formatted = 0;
    for (final block in blocks) {
      final start = all[block.start].offset;
      final last = all[block.end];
      final end = last.offset + last.text.length;
      final original = source.substring(start, end);
      final rows = [
        for (var i = block.start; i <= block.end; i++) all[i].text,
      ].join('\n');
      final result = MarkdownCommands.formatTableText(rows);
      buffer.write(source.substring(cursor, start));
      if (result == null) {
        buffer.write(original);
      } else {
        buffer.write(result.split('\n').join(eol));
        formatted++;
      }
      cursor = end;
    }
    buffer.write(source.substring(cursor));
    return (text: buffer.toString(), tables: formatted);
  }

  /// 按当前标题生成 Markdown 目录（含个数与锚点），缩进按最高级标题对齐。
  ///
  /// 锚点和预览 / 导出用的是同一个 [MarkdownAnalysis.slugify]，所以生成的目录
  /// 在预览里点得动、导出的 HTML 里也跳得准。
  static String buildToc(String source, {int maxLevel = 6}) {
    final headings = [
      for (final heading in assignHeadingIds(
        MarkdownParser.parse(MarkdownAnalysis.body(source)),
      ))
        if (heading.level >= 1 && heading.level <= maxLevel) heading,
    ];
    if (headings.isEmpty) return '';
    final top = headings.map((h) => h.level).reduce(math.min);
    final buffer = StringBuffer();
    for (final heading in headings) {
      final title = heading.title.trim().isEmpty
          ? '（无标题）'
          : heading.title.trim();
      final label = title
          .replaceAll('\\', r'\\')
          .replaceAll('[', r'\[')
          .replaceAll(']', r'\]');
      buffer.writeln(
        '${'  ' * (heading.level - top)}- [$label](#${heading.id})',
      );
    }
    return buffer.toString().trimRight();
  }
}

/// 工具页主体。直接铺在「功能」页上，外部只负责文档入口（新建 / 打开 / 最近）。
class MarkdownToolsView extends StatefulWidget {
  const MarkdownToolsView({
    super.key,
    this.initialText = markdownToolsScratchpad,
    this.store,
    this.header,
    this.onOpenTerminal,
    this.footer = const [],
  });

  final String initialText;

  /// 读编辑器字号 / 预览缩放等偏好；不传时用 [NoteStore.instance]。
  final NoteStore? store;

  /// 内容顶部的附加区域（内嵌进 shell 的 tab 时用来放文档入口）。
  final Widget? header;

  /// shell 已有的全屏本地终端路由（`StudioProfile.toolsTabBuilder` 的
  /// `onOpenTerminal`）。这里只负责提供一个真实入口，不重建终端实现。
  final VoidCallback? onOpenTerminal;

  /// 页面末尾追加的内容（「功能」页用来列最近打开过的文档）。
  final List<Widget> footer;

  @override
  State<MarkdownToolsView> createState() => MarkdownToolsViewState();
}

class MarkdownToolsViewState extends State<MarkdownToolsView> {
  /// 窗口宽度达到这个值就把源码和预览并排；否则上下分栏（JetBrains 的竖屏布局）。
  static const double sideBySideBreakpoint = 900;

  late final NoteStore store = widget.store ?? NoteStore.instance;

  final MarkdownHighlightController source = MarkdownHighlightController();
  final FocusNode editorFocus = FocusNode(debugLabel: 'markdown-tools-editor');
  final ScrollController editorScroll = ScrollController();
  final ScrollController previewScroll = ScrollController();
  final GlobalKey<MarkdownPreviewState> previewKey = GlobalKey();
  final GlobalKey editorKey = GlobalKey();

  /// 送进共享预览的原始源码。
  String rendered = '';
  List<OutlineEntry> outline = const [];
  DocumentStats stats = MarkdownAnalysis.stats('');
  int tables = 0;
  int caretLine = 0;

  Timer? _pending;
  String _lastText = '';

  @override
  void initState() {
    super.initState();
    source.text = widget.initialText;
    source.highlightEnabled = store.preferences.highlightSource;
    source.addListener(_onSourceChanged);
    store.addListener(_onPreferencesChanged);
    unawaited(store.load());
    _recompute();
  }

  @override
  void dispose() {
    _pending?.cancel();
    store.removeListener(_onPreferencesChanged);
    source.removeListener(_onSourceChanged);
    editorScroll.dispose();
    previewScroll.dispose();
    editorFocus.dispose();
    source.dispose();
    super.dispose();
  }

  NotePreferences get prefs => store.preferences;

  void _onSourceChanged() {
    final text = source.text;
    if (text == _lastText) {
      _updateCaret();
      return;
    }
    _lastText = text;
    _updateCaret();
    _schedule();
  }

  void _updateCaret() {
    final selection = source.selection;
    final offset = selection.isValid
        ? selection.extentOffset.clamp(0, source.text.length)
        : 0;
    final line = MarkdownAnalysis.lineOfOffset(source.text, offset);
    if (line != caretLine && mounted) {
      setState(() => caretLine = line);
    }
  }

  void _onPreferencesChanged() {
    if (!mounted) return;
    source.highlightEnabled = prefs.highlightSource;
    setState(() {});
  }

  void _schedule() {
    _pending?.cancel();
    final length = source.text.length;
    final delay = length < 20000
        ? 120
        : length < 100000
        ? 260
        : 600;
    _pending = Timer(Duration(milliseconds: delay), _recompute);
  }

  /// 重新计算预览、大纲与统计。工具动作改完文本后也会立刻调它。
  void _recompute() {
    _pending?.cancel();
    if (!mounted) return;
    final text = source.text;
    setState(() {
      rendered = text;
      outline = MarkdownAnalysis.outline(text);
      stats = MarkdownAnalysis.stats(text);
      tables = MarkdownToolkit.tableCount(text);
    });
  }

  void snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// 替换源码里的 [start, end)，并尽量保留光标位置。
  void replaceRange(int start, int end, String replacement) {
    final text = source.text;
    final safeStart = start.clamp(0, text.length);
    final safeEnd = end.clamp(safeStart, text.length);
    final next = text.replaceRange(safeStart, safeEnd, replacement);
    source.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(
        offset: (safeStart + replacement.length).clamp(0, next.length),
      ),
    );
    _recompute();
  }

  /// 把光标移到 [offset] 并滚动源码框到可见位置。
  void revealOffset(int offset) {
    final state = editorKey.currentState;
    if (state is! TextSelectionGestureDetectorBuilderDelegate) return;
    final editable = (state as TextSelectionGestureDetectorBuilderDelegate)
        .editableTextKey
        .currentState;
    if (editable == null || !editorScroll.hasClients) return;
    final position = TextPosition(offset: offset.clamp(0, source.text.length));
    final rect = editable.renderEditable.getLocalRectForCaret(position);
    final target = (editorScroll.offset + rect.top - 32).clamp(
      0.0,
      editorScroll.position.maxScrollExtent,
    );
    editorScroll.jumpTo(target);
  }

  // ---------------------------------------------------------------- tools

  /// 对齐表格：光标在表格里就只对齐那一张，否则对齐全文所有表格。
  void formatTables() {
    final all = MarkdownAnalysis.lines(source.text);
    for (final block in MarkdownToolkit._tableBlocks(source.text)) {
      final start = all[block.start].offset;
      final last = all[block.end];
      final end = last.offset + last.text.length;
      if (source.selection.isValid &&
          source.selection.start >= start &&
          source.selection.end <= end) {
        final result = MarkdownToolkit.formatTables(
          source.text.substring(start, end),
        );
        if (result.tables > 0) {
          replaceRange(start, end, result.text);
          snack('已对齐光标所在的表格');
          return;
        }
      }
    }
    final result = MarkdownToolkit.formatTables(source.text);
    if (result.tables == 0) {
      snack('没有找到可以对齐的表格');
      return;
    }
    final selection = source.selection;
    source.value = TextEditingValue(
      text: result.text,
      selection: selection.isValid && selection.end <= result.text.length
          ? selection
          : TextSelection.collapsed(offset: result.text.length),
    );
    _recompute();
    snack('已对齐 ${result.tables} 个表格');
  }

  /// 在光标处插入按当前标题生成的目录。
  void insertToc() {
    final toc = MarkdownToolkit.buildToc(source.text);
    if (toc.isEmpty) {
      snack('文档里还没有标题，先写几个 # 标题');
      return;
    }
    final selection = source.selection;
    final start = selection.isValid ? selection.start : source.text.length;
    final end = selection.isValid ? selection.end : source.text.length;
    final needsLeading =
        start > 0 && !source.text.substring(0, start).endsWith('\n\n');
    final prefix = needsLeading
        ? (source.text.substring(0, start).endsWith('\n') ? '\n' : '\n\n')
        : '';
    replaceRange(start, end, '$prefix$toc\n');
    snack(
      '已插入目录（${MarkdownToolkit.buildToc(source.text).split('\n').length} 行）',
    );
  }

  Future<void> copyHtml() async {
    final html = MarkdownHtmlExporter.renderBody(source.text);
    await Clipboard.setData(ClipboardData(text: html));
    snack('已复制 HTML（${html.length} 字符）');
  }

  Future<void> copyStandaloneHtml() async {
    final html = MarkdownHtmlExporter.renderDocument(
      source.text,
      title: 'Markdown 工具页',
    );
    await Clipboard.setData(ClipboardData(text: html));
    snack('已复制完整 HTML（自带样式，不引用远程资源）');
  }

  /// 预览里勾选任务：直接改源码（与工作台同一套偏移算法）。
  void toggleTask(int index, bool checked) {
    final next = MarkdownAnalysis.toggleTask(source.text, index, checked);
    if (next == source.text) return;
    final selection = source.selection;
    source.value = TextEditingValue(
      text: next,
      selection: selection.isValid && selection.end <= next.length
          ? selection
          : const TextSelection.collapsed(offset: 0),
    );
    _recompute();
  }

  /// 预览里的链接：页内锚点由预览自己处理，其余在离线模式下不打开。
  void openLink(String href) {
    final navigation = MarkdownResourcePolicy.classifyNavigation(href);
    if (navigation == MarkdownNavigationKind.remoteHttp ||
        navigation == MarkdownNavigationKind.blocked) {
      snack('离线模式：不打开外部链接 $href');
      return;
    }
    snack('工具页没有绑定文件位置，相对链接请在工作台里打开');
  }

  void jumpToOutline(OutlineEntry entry) {
    source.selection = TextSelection.collapsed(offset: entry.offset);
    editorFocus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      revealOffset(entry.offset);
      final preview = previewKey.currentState;
      if (preview == null) return;
      final headings = preview.headings;
      var index = entry.index;
      if (index >= headings.length || headings[index].title != entry.title) {
        final byTitle = headings.indexWhere((h) => h.title == entry.title);
        if (byTitle >= 0) index = byTitle;
      }
      preview.scrollToHeading(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide = constraints.maxWidth >= sideBySideBreakpoint;
        final theme = Theme.of(context);
        // 整页一次构建：工具区、统计、大纲、源码、预览都在同一棵子树里，
        // 滚动不会把预览「卸载」掉（预览持有解析结果和锚点，重建成新实例会丢）。
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.header != null) ...[
                widget.header!,
                const SizedBox(height: 12),
              ],
              _toolRow(context),
              const SizedBox(height: 12),
              _statsRow(context),
              if (outline.isNotEmpty) ...[
                const SizedBox(height: 8),
                _outlineSection(context),
              ],
              const SizedBox(height: 16),
              if (sideBySide)
                SizedBox(
                  height: (constraints.maxHeight * 0.66).clamp(320.0, 720.0),
                  child: Row(
                    children: [
                      Expanded(child: _sourcePane(context, theme)),
                      const SizedBox(width: 12),
                      Expanded(child: _previewPane(context, theme)),
                    ],
                  ),
                )
              else ...[
                SizedBox(height: 320, child: _sourcePane(context, theme)),
                const SizedBox(height: 12),
                SizedBox(height: 420, child: _previewPane(context, theme)),
              ],
              ...widget.footer,
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------- sections

  Widget _toolRow(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.tonalIcon(
          key: const ValueKey('tool-format-tables'),
          onPressed: formatTables,
          icon: const Icon(Icons.table_rows_outlined, size: 18),
          label: const Text('对齐表格'),
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('tool-insert-toc'),
          onPressed: insertToc,
          icon: const Icon(Icons.format_list_bulleted, size: 18),
          label: const Text('插入目录'),
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('tool-copy-html'),
          onPressed: copyHtml,
          icon: const Icon(Icons.code, size: 18),
          label: const Text('复制 HTML'),
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('tool-copy-document'),
          onPressed: copyStandaloneHtml,
          icon: const Icon(Icons.file_download_outlined, size: 18),
          label: const Text('复制完整 HTML'),
        ),
        if (widget.onOpenTerminal != null)
          FilledButton.tonalIcon(
            key: const ValueKey('tool-terminal'),
            onPressed: widget.onOpenTerminal,
            icon: const Icon(Icons.terminal, size: 18),
            label: const Text('本地终端'),
          ),
      ],
    );
  }

  Widget _statsRow(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _StatChip(
          id: 'words',
          icon: Icons.text_fields,
          value: '${stats.words}',
          label: '字',
        ),
        _StatChip(
          id: 'characters',
          icon: Icons.abc,
          value: '${stats.characters}',
          label: '字符',
        ),
        _StatChip(
          id: 'lines',
          icon: Icons.format_list_numbered,
          value: '${stats.lines}',
          label: '行',
        ),
        _StatChip(
          id: 'paragraphs',
          icon: Icons.notes,
          value: '${stats.paragraphs}',
          label: '段',
        ),
        _StatChip(
          id: 'reading',
          icon: Icons.schedule,
          value: '${stats.readingMinutes}',
          label: '分钟',
        ),
        _StatChip(
          id: 'headings',
          icon: Icons.title,
          value: '${outline.length}',
          label: '标题',
        ),
        _StatChip(
          id: 'tables',
          icon: Icons.grid_on,
          value: '$tables',
          label: '表格',
        ),
      ],
    );
  }

  Widget _outlineSection(BuildContext context) {
    final theme = Theme.of(context);
    final top = outline.map((entry) => entry.level).reduce(math.min);
    // 光标所在的最近一个标题，作为「当前章节」高亮。
    var current = -1;
    for (var i = 0; i < outline.length; i++) {
      if (outline[i].line <= caretLine) current = i;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '大纲',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final entry in outline)
              ActionChip(
                key: ValueKey('outline-${entry.index}'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  entry.title.isEmpty ? '（空标题）' : entry.title,
                  overflow: TextOverflow.ellipsis,
                ),
                avatar: Text(
                  'H${entry.level}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: entry.level <= top
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                backgroundColor: entry.index == current
                    ? theme.colorScheme.primaryContainer
                    : null,
                onPressed: () => jumpToOutline(entry),
              ),
          ],
        ),
      ],
    );
  }

  Widget _paneHeader(BuildContext context, String title, {Widget? trailing}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(title, style: theme.textTheme.labelLarge),
          const SizedBox(width: 8),
          if (trailing != null) Expanded(child: trailing),
        ],
      ),
    );
  }

  Widget _sourcePane(BuildContext context, ThemeData theme) {
    final scheme = theme.colorScheme;
    final style = TextStyle(
      fontSize: prefs.editorFontSize,
      height: 1.6,
      color: scheme.onSurface,
      fontFamily: prefs.monospaceEditor ? EditorFonts.bundledFamily : null,
      fontFamilyFallback: const [
        'PingFang SC',
        'Microsoft YaHei',
        'HarmonyOS Sans SC',
        'Noto Sans CJK SC',
      ],
    );
    source.highlightEnabled = prefs.highlightSource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paneHeader(
          context,
          '源码',
          trailing: Text(
            '第 ${caretLine + 1} 行',
            textAlign: TextAlign.right,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: TextField(
              key: editorKey,
              controller: source,
              focusNode: editorFocus,
              scrollController: editorScroll,
              expands: true,
              maxLines: null,
              minLines: null,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textAlignVertical: TextAlignVertical.top,
              inputFormatters: [
                MarkdownNewlineFormatter(enabled: prefs.smartLists),
              ],
              style: style,
              cursorColor: scheme.primary,
              decoration: const InputDecoration(
                border: InputBorder.none,
                isCollapsed: true,
                hintText: '在这里写 Markdown…',
                contentPadding: EdgeInsets.fromLTRB(12, 10, 12, 12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _previewPane(BuildContext context, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paneHeader(
          context,
          '预览',
          trailing: Text(
            '离线渲染',
            textAlign: TextAlign.right,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: theme.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: MarkdownPreview(
                key: previewKey,
                source: rendered,
                controller: previewScroll,
                textScale: prefs.previewScale,
                strictLineBreaks: prefs.strictLineBreaks,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                onToggleTask: toggleTask,
                onLink: openLink,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 统计圆角标签：数字和单位分开，窄屏 + 大字号下靠 [Wrap] 自动换行。
class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.id,
    required this.icon,
    required this.value,
    required this.label,
  });

  final String id;
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: ValueKey('stat-$id'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            value,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
