import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_studio_core/editor/editor_fonts.dart';

import 'md_analysis.dart';
import 'md_code_highlight.dart';
import 'md_export.dart';
import 'md_resource_policy.dart';
import 'md_syntax.dart';

part 'md_preview_blocks.dart';
part 'md_preview_inline.dart';
part 'md_preview_widgets.dart';

/// Markdown 渲染预览（GFM + 笔记扩展），全部由 Flutter 原生组件绘制，
/// 不依赖 WebView，所以鸿蒙、桌面和移动端表现一致。
class MarkdownPreview extends StatefulWidget {
  const MarkdownPreview({
    super.key,
    required this.source,
    this.baseDirectory,
    this.imageBuilder,
    this.controller,
    this.onToggleTask,
    this.onLink,
    this.textScale = 1.0,
    this.strictLineBreaks = false,
    this.padding = const EdgeInsets.fromLTRB(24, 20, 24, 64),
    this.maxWidth = 880,
  });

  final String source;

  /// 相对路径图片、链接的解析基准（通常是文档所在目录）。
  final String? baseDirectory;

  /// Overrides all Markdown and HTML image loads for a scoped preview.
  final Widget Function(
    String src,
    String alt,
    double? width,
    VoidCallback? link,
  )? imageBuilder;
  final ScrollController? controller;

  /// 预览里勾选任务项。[index] 是源码里第几个任务项（见 [MarkdownAnalysis.taskOffsets]）。
  final void Function(int index, bool checked)? onToggleTask;

  /// 页内锚点之外的链接（外部网址、相对文档）。
  final ValueChanged<String>? onLink;
  final double textScale;

  /// true：段落内的单个换行按 CommonMark 渲染成空格；false：保留为换行（笔记软件的习惯）。
  final bool strictLineBreaks;
  final EdgeInsets padding;
  final double maxWidth;

  @override
  State<MarkdownPreview> createState() => MarkdownPreviewState();
}

class MarkdownPreviewState extends State<MarkdownPreview> {
  String? _parsedSource;
  List<md.Node> _nodes = const [];
  List<HeadingAnchor> _headings = const [];
  FrontMatter? _frontMatter;
  Map<String, int> _headingIndex = const {};
  List<GlobalKey> _headingKeys = [];
  final Map<String, GlobalKey> _footnoteKeys = {};
  final List<TapGestureRecognizer> _recognizers = [];
  int _taskIndex = 0;

  /// 当前文档的顶层标题（与编辑器大纲序号一致）。
  List<HeadingAnchor> get headings {
    _parse();
    return _headings;
  }

  void _parse() {
    if (_parsedSource == widget.source) return;
    _parsedSource = widget.source;
    _frontMatter = MarkdownAnalysis.frontMatter(widget.source);
    final body = _frontMatter == null
        ? widget.source
        : widget.source.substring(_frontMatter!.endOffset);
    try {
      // 保留原始 HTML 与转义文本的边界：先识别真实标签，再在显示文字时解码。
      // encodeHtml:false 会把 &lt;img&gt; 提前还原并与原始标签混为一谈。
      _nodes = MarkdownParser.parse(body, forHtml: true);
    } catch (_) {
      // 解析器异常时退化成纯文本，至少让用户看到内容。
      _nodes = [
        md.Element('pre', [
          md.Element('code', [
            md.Text(MarkdownResourcePolicy.escapeAttribute(body)),
          ]),
        ]),
      ];
    }
    _headings = assignHeadingIds(_nodes, encodedHtml: true);
    _headingIndex = {
      for (var i = 0; i < _headings.length; i++) _headings[i].id: i,
    };
    final old = _headingKeys;
    _headingKeys = [
      for (var i = 0; i < _headings.length; i++)
        i < old.length ? old[i] : GlobalKey(),
    ];
  }

  /// 滚动到第 [index] 个顶层标题；标题尚未布局时返回 false。
  bool scrollToHeading(int index) {
    if (index < 0 || index >= _headingKeys.length) return false;
    return _ensureVisible(_headingKeys[index]);
  }

  /// 滚动到页内锚点（标题 slug 或脚注 id）。
  bool scrollToAnchor(String id) {
    final index =
        _headingIndex[id] ?? _headingIndex[MarkdownAnalysis.slugify(id)];
    if (index != null) return scrollToHeading(index);
    return _ensureVisible(_footnoteKeys[id]);
  }

  bool _ensureVisible(GlobalKey? key) {
    final target = key?.currentContext;
    if (target == null) return false;
    Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: 0.02,
    );
    return true;
  }

  TapGestureRecognizer _recognizer(String href) {
    final recognizer = TapGestureRecognizer()..onTap = () => _openLink(href);
    _recognizers.add(recognizer);
    return recognizer;
  }

  void _openLink(String href) {
    if (href.startsWith('#')) {
      var id = href.substring(1);
      try {
        id = Uri.decodeComponent(id);
      } catch (_) {}
      if (scrollToAnchor(id)) return;
      if (id.startsWith('fnref')) return;
    }
    widget.onLink?.call(href);
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _parse();
    _disposeRecognizers();
    _taskIndex = 0;
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge!.copyWith(
      fontSize: 15.5 * widget.textScale,
      height: 1.7,
      color: theme.colorScheme.onSurface,
    );
    final renderer = _BlockRenderer(this, context, base);
    final children = <Widget>[
      if (_frontMatter != null)
        _FrontMatterCard(frontMatter: _frontMatter!, base: base),
      for (final node in _nodes) renderer.block(node, topLevel: true),
    ];
    if (widget.source.trim().isEmpty) {
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Center(
            child: Text(
              '空白文档：在编辑区输入 Markdown，这里会实时渲染。',
              style: base.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }
    return SelectionArea(
      child: SingleChildScrollView(
        controller: widget.controller,
        padding: widget.padding,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
