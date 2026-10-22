import 'package:flutter/material.dart';
import 'package:qfli_studio_core/services/code_analysis.dart';

import '../markdown/md_diagnostics.dart';
import '../markdown/md_highlight_controller.dart';

/// Problems 面板里的一条问题。
///
/// 它把两种来源统一起来，面板只认这一种视图模型：
/// - 本产品的纯 Dart 分析结果 [MarkdownDiagnostic]（源码波浪线与面板同源）；
/// - 共享内核 `StudioProfile.codeAnalyzer` 适配器产出的 [CodeDiagnostic]。
///
/// 偏移是 UTF-16 单元、左闭右开，解析与编辑器/text field 一致。
class MarkdownProblemItem {
  const MarkdownProblemItem({
    required this.code,
    required this.severity,
    required this.message,
    required this.start,
    required this.end,
    required this.line,
    required this.column,
    this.title,
    this.filePath,
  });

  /// 来自产品自身的 Markdown 分析结果。
  factory MarkdownProblemItem.fromDiagnostic(MarkdownDiagnostic diagnostic) => MarkdownProblemItem(
        code: diagnostic.code,
        severity: diagnostic.severity,
        message: diagnostic.message,
        start: diagnostic.start,
        end: diagnostic.end,
        line: diagnostic.line,
        column: diagnostic.column,
        title: diagnostic.title,
        filePath: null,
      );

  /// 来自共享内核 [CodeDiagnostic]。
  ///
  /// [text] 是分析时的源码快照；给了就能换算出 1 起的行号/列号，
  /// 用于面板上的定位文字（内核的诊断只带偏移）。
  factory MarkdownProblemItem.fromCodeDiagnostic(CodeDiagnostic diagnostic, {String? text}) {
    final start = diagnostic.startOffset;
    final end = diagnostic.endOffset < start ? start : diagnostic.endOffset;
    var line = 1;
    var lineStart = 0;
    if (text != null) {
      final limit = start.clamp(0, text.length);
      for (var i = 0; i < limit; i++) {
        if (text.codeUnitAt(i) == 0x0A) {
          line++;
          lineStart = i + 1;
        }
      }
    }
    return MarkdownProblemItem(
      code: diagnostic.code,
      severity: switch (diagnostic.severity) {
        CodeDiagnosticSeverity.error => MdDiagnosticSeverity.error,
        CodeDiagnosticSeverity.warning => MdDiagnosticSeverity.warning,
        // 内核的 information/hint 在面板里都归到「提示」一级。
        CodeDiagnosticSeverity.information || CodeDiagnosticSeverity.hint => MdDiagnosticSeverity.info,
      },
      message: diagnostic.message,
      start: start,
      end: end,
      line: line,
      column: text == null ? 1 : start - lineStart + 1,
      title: titleForCode(diagnostic.code),
      filePath: diagnostic.filePath.isEmpty ? null : diagnostic.filePath,
    );
  }

  /// 稳定的诊断代码（`unclosed-fence` 等）。
  final String code;
  final MdDiagnosticSeverity severity;
  final String message;

  /// 源码区间（UTF-16，左闭右开）。
  final int start;
  final int end;

  /// 1 起的行号 / 列号，用于面板定位文字。
  final int line;
  final int column;

  /// 面板上的短标签；为空时按 [code] 推断。
  final String? title;

  /// 多文件面板时用来显示来源文件；单文件为 null。
  final String? filePath;

  String get displayTitle => title ?? titleForCode(code);

  int get length => end - start;

  /// 已知代码的中文短标题；未知代码直接用代码本身。
  static String titleForCode(String code) => switch (code) {
        MarkdownDiagnostic.unclosedFenceCode => '未闭合代码块',
        MarkdownDiagnostic.brokenAnchorCode => '锚点不存在',
        MarkdownDiagnostic.undefinedReferenceCode => '引用未定义',
        MarkdownDiagnostic.duplicateHeadingCode => '重复标题',
        _ => code.isEmpty ? '问题' : code,
      };

  @override
  bool operator ==(Object other) =>
      other is MarkdownProblemItem &&
      other.code == code &&
      other.severity == severity &&
      other.message == message &&
      other.start == start &&
      other.end == end &&
      other.line == line &&
      other.column == column &&
      other.title == title &&
      other.filePath == filePath;

  @override
  int get hashCode => Object.hash(code, severity, message, start, end, line, column, title, filePath);

  @override
  String toString() => 'MarkdownProblemItem($code@$line:$column $start..$end "$message")';
}

/// Markdown 文档问题列表（Problems 面板）。
///
/// 只负责展示和「跳转」：条目与源码波浪线共用同一份分析结果，所以点条目能
/// 精确定位到 [MarkdownProblemItem.start]。组件本身不持有分析状态；选中项与
/// 过滤条件都由外部（工作台）传入，便于点击后同时滚动编辑区和预览。
///
/// 布局约束：
/// - 宽度自适应：窄屏把「标题 + 行号」换行显示，不出现溢出；
/// - 高度自适应：有界高度时列表自己滚动，无界高度时按内容撑开（可放进 Column）；
/// - 跟随系统字号缩放，大字号下条目变高而不是被裁掉。
class MarkdownProblems extends StatelessWidget {
  const MarkdownProblems({
    super.key,
    required this.items,
    required this.onSelect,
    this.selected,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 12),
    this.showSeverityFilter = true,
    this.onFilterChanged,
    this.severities,
    this.emptyHint = '没有发现 Markdown 问题。',
    this.showFile = false,
  });

  /// 直接使用产品自身的 Markdown 分析结果。
  MarkdownProblems.diagnostics({
    Key? key,
    required List<MarkdownDiagnostic> findings,
    required ValueChanged<MarkdownDiagnostic> onSelect,
    MarkdownDiagnostic? selected,
    EdgeInsets padding = const EdgeInsets.fromLTRB(12, 8, 12, 12),
    bool showSeverityFilter = true,
    ValueChanged<Set<MdDiagnosticSeverity>>? onFilterChanged,
    Set<MdDiagnosticSeverity>? severities,
    String emptyHint = '没有发现 Markdown 问题。',
  }) : this(
          key: key,
          items: [for (final finding in findings) MarkdownProblemItem.fromDiagnostic(finding)],
          onSelect: (item) => onSelect(findings.firstWhere(
            (finding) =>
                finding.start == item.start &&
                finding.end == item.end &&
                finding.code == item.code,
            orElse: () => findings.first,
          )),
          selected: selected == null ? null : MarkdownProblemItem.fromDiagnostic(selected),
          padding: padding,
          showSeverityFilter: showSeverityFilter,
          onFilterChanged: onFilterChanged,
          severities: severities,
          emptyHint: emptyHint,
        );

  /// 与源码波浪线同源的问题列表，通常按起点升序。
  final List<MarkdownProblemItem> items;

  /// 点击某条问题：工作台据此把光标/选区移到 [MarkdownProblemItem.start]。
  final ValueChanged<MarkdownProblemItem> onSelect;

  /// 当前选中项（通常来自编辑器光标位置），用于高亮显示。
  final MarkdownProblemItem? selected;

  final EdgeInsets padding;

  /// 是否显示「错误 / 警告 / 提示」过滤开关。
  final bool showSeverityFilter;

  /// 过滤变化回调；为 null 时过滤开关只在本组件内部生效。
  final ValueChanged<Set<MdDiagnosticSeverity>>? onFilterChanged;

  /// 外部受控的过滤集合；为 null 时显示全部级别。
  final Set<MdDiagnosticSeverity>? severities;

  final String emptyHint;

  /// 是否在条目上显示来源文件（多文件场景）。
  final bool showFile;

  /// 面板内列表的 key，便于测试与工作台定位滚动。
  static const Key listKey = ValueKey('markdown-problems-list');

  @override
  Widget build(BuildContext context) {
    final active = severities ?? MdDiagnosticSeverity.values.toSet();
    final visible = items.where((f) => active.contains(f.severity)).toList(growable: false);
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 320;
        final header = _header(context, theme, active);
        final body = visible.isEmpty
            ? _empty(theme)
            : ListView.separated(
                key: listKey,
                shrinkWrap: !constraints.hasBoundedHeight,
                physics: constraints.hasBoundedHeight
                    ? const ClampingScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                padding: padding,
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(height: 2),
                itemBuilder: (context, index) => _item(context, theme, visible[index], narrow),
              );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            const Divider(height: 1),
            if (constraints.hasBoundedHeight) Expanded(child: body) else body,
          ],
        );
      },
    );
  }

  Widget _header(BuildContext context, ThemeData theme, Set<MdDiagnosticSeverity> active) {
    final counts = MarkdownDiagnostics.countSeverities(items.map((item) => item.severity));
    final style = theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text('问题', style: theme.textTheme.titleSmall),
          if (items.isEmpty)
            Text('无', style: style)
          else
            for (final severity in MdDiagnosticSeverity.values)
              if (counts[severity]! > 0)
                _severityChip(theme, severity, counts[severity]!, active: active.contains(severity)),
        ],
      ),
    );
  }

  Widget _severityChip(ThemeData theme, MdDiagnosticSeverity severity, int count, {required bool active}) {
    final color = diagnosticColor(theme.colorScheme, severity);
    final label = '${severityLabel(severity)} $count';
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: active ? 0.14 : 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: active ? 0.5 : 0.15)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: active ? color : color.withValues(alpha: 0.5),
          fontWeight: active ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
    );
    if (!showSeverityFilter) return chip;
    return Tooltip(
      message: active ? '隐藏$label' : '显示$label',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => onFilterChanged?.call(_toggle(severity)),
        child: chip,
      ),
    );
  }

  Set<MdDiagnosticSeverity> _toggle(MdDiagnosticSeverity severity) {
    final next = (severities ?? MdDiagnosticSeverity.values.toSet()).toSet();
    if (!next.remove(severity)) next.add(severity);
    return next;
  }

  Widget _empty(ThemeData theme) => Padding(
        padding: padding,
        child: Row(
          children: [
            Icon(Icons.check_circle_outline, size: 18, color: theme.colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                emptyHint,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );

  Widget _item(BuildContext context, ThemeData theme, MarkdownProblemItem item, bool narrow) {
    final color = diagnosticColor(theme.colorScheme, item.severity);
    final isSelected = selected == item;
    final location = '第 ${item.line} 行，第 ${item.column} 列';
    final meta = Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            item.displayTitle,
            style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          location,
          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (showFile && item.filePath != null)
          Text(
            item.filePath!,
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
    return Material(
      color: isSelected ? theme.colorScheme.secondaryContainer.withValues(alpha: 0.6) : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => onSelect(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 8),
                child: Icon(severityIcon(item.severity), size: 16, color: color),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(item.message, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 2),
                    if (narrow) meta else Align(alignment: Alignment.centerLeft, child: meta),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String severityLabel(MdDiagnosticSeverity severity) => switch (severity) {
        MdDiagnosticSeverity.error => '错误',
        MdDiagnosticSeverity.warning => '警告',
        MdDiagnosticSeverity.info => '提示',
      };

  static IconData severityIcon(MdDiagnosticSeverity severity) => switch (severity) {
        MdDiagnosticSeverity.error => Icons.error_outline,
        MdDiagnosticSeverity.warning => Icons.warning_amber_outlined,
        MdDiagnosticSeverity.info => Icons.info_outline,
      };

  /// 复用 [MarkdownHighlightController.diagnosticColor]：面板里的图标/标签颜色
  /// 与源码波浪线颜色永远一致。
  static Color diagnosticColor(ColorScheme scheme, MdDiagnosticSeverity severity) =>
      MarkdownHighlightController.diagnosticColor(scheme, severity);
}
