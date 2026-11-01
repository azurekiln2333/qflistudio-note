/// Markdown 源码诊断：纯 Dart、无 Flutter 依赖，源码波浪线与 Problems 面板共用。
///
/// 设计原则是「宁缺勿错」：只报告能 100% 确定的源码问题。
/// 代码块（围栏 / 缩进）、Front Matter、行内代码和原始 HTML 块里的文本一律不参与检查。
/// 页内锚点直接与真实解析器（[MarkdownParser] + [assignHeadingIds]）算出的锚点集合比对。
/// 因此不会出现「预览里能跳转、编辑器却标红」的假报警。
///
/// HTML 块边界交给 installed `HtmlBlockSyntax` 判定，不手写 CommonMark 规则。
/// 链接目标与可选标题按 `LinkSyntax` 的规则切分，因此带标题的合法链接不再产生误报。
library;

import 'package:markdown/markdown.dart' as md;

import 'md_analysis.dart';
import 'md_export.dart';
import 'md_syntax.dart';

/// 诊断级别。预览/Problems 用它决定图标与波浪线颜色。
enum MdDiagnosticSeverity { error, warning, info }

/// 一条源码诊断。区间是 UTF-16 偏移，[start] 含、[end] 不含，且不会包含 `\r`。
class MarkdownDiagnostic {
  const MarkdownDiagnostic({
    required this.code,
    required this.severity,
    required this.message,
    required this.start,
    required this.end,
    required this.line,
    required this.column,
  });

  /// 稳定的诊断代码，测试与「忽略此类问题」都按它匹配。
  final String code;
  final MdDiagnosticSeverity severity;

  /// 给用户看的中文说明。
  final String message;

  /// 源码中的起始偏移（UTF-16，含）。
  final int start;

  /// 源码中的结束偏移（UTF-16，不含）。
  final int end;

  /// 1 起的行号。
  final int line;

  /// 1 起的列号（以 UTF-16 单元计）。
  final int column;

  int get length => end - start;

  /// 代码对应的简短标题（Problems 面板的标签）。
  String get title => switch (code) {
        unclosedFenceCode => '未闭合代码块',
        brokenAnchorCode => '锚点不存在',
        undefinedReferenceCode => '引用未定义',
        duplicateHeadingCode => '重复标题',
        _ => code,
      };

  static const String unclosedFenceCode = 'unclosed-fence';
  static const String brokenAnchorCode = 'broken-anchor';
  static const String undefinedReferenceCode = 'undefined-reference';
  static const String duplicateHeadingCode = 'duplicate-heading';

  /// 整体平移区间（文本在诊断前被插入/删除时重新定位用）。
  MarkdownDiagnostic withOffsetShift(int delta) => MarkdownDiagnostic(
        code: code,
        severity: severity,
        message: message,
        start: start + delta,
        end: end + delta,
        line: line,
        column: column,
      );

  @override
  bool operator ==(Object other) =>
      other is MarkdownDiagnostic &&
      other.code == code &&
      other.severity == severity &&
      other.message == message &&
      other.start == start &&
      other.end == end &&
      other.line == line &&
      other.column == column;

  @override
  int get hashCode => Object.hash(code, severity, message, start, end, line, column);

  @override
  String toString() => 'MarkdownDiagnostic($code@$line:$column $start..$end "$message")';
}

/// 诊断入口。返回结果按 [MarkdownDiagnostic.start] 升序，起点相同按 [code] 排序。
abstract final class MarkdownDiagnostics {
  /// 全部支持的诊断代码。
  static const List<String> codes = [
    MarkdownDiagnostic.unclosedFenceCode,
    MarkdownDiagnostic.brokenAnchorCode,
    MarkdownDiagnostic.undefinedReferenceCode,
    MarkdownDiagnostic.duplicateHeadingCode,
  ];

  /// 分析 [source]；[disabledCodes] 里的代码会被完全跳过（用户/场景级抑制）。
  static List<MarkdownDiagnostic> analyze(
    String source, {
    Set<String> disabledCodes = const <String>{},
  }) {
    if (source.isEmpty) return const [];
    final lines = MarkdownAnalysis.lines(source);
    final scan = _Scan(source, lines);
    final out = <MarkdownDiagnostic>[];
    if (!disabledCodes.contains(MarkdownDiagnostic.unclosedFenceCode)) {
      out.addAll(scan.unclosedFences());
    }
    if (!disabledCodes.contains(MarkdownDiagnostic.brokenAnchorCode)) {
      out.addAll(scan.brokenAnchors());
    }
    if (!disabledCodes.contains(MarkdownDiagnostic.undefinedReferenceCode)) {
      out.addAll(scan.undefinedReferences());
    }
    if (!disabledCodes.contains(MarkdownDiagnostic.duplicateHeadingCode)) {
      out.addAll(scan.duplicateHeadings());
    }
    out.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.code.compareTo(b.code);
    });
    return out;
  }

  /// 便于 UI 显示：按级别统计条数。
  static Map<MdDiagnosticSeverity, int> countBySeverity(Iterable<MarkdownDiagnostic> findings) =>
      countSeverities(findings.map((finding) => finding.severity));

  /// 按级别统计条数（已有级别列表时用，例如 Problems 面板的视图模型）。
  static Map<MdDiagnosticSeverity, int> countSeverities(Iterable<MdDiagnosticSeverity> severities) {
    final counts = {for (final s in MdDiagnosticSeverity.values) s: 0};
    for (final severity in severities) {
      counts[severity] = counts[severity]! + 1;
    }
    return counts;
  }
}

/// Source adapters for markdown 7.3.1; only public parser APIs are used.
/// Quotes, alerts and footnotes retain one child per consumed source line.
/// Lists remove empty edge lines.
class _HtmlLineOrigins {
  _HtmlLineOrigins(List<md.Line> lines, this.mask) {
    for (var i = 0; i < lines.length; i++) {
      _source[lines[i]] = i;
    }
  }

  final List<bool> mask;
  final _source = Map<md.Line, int>.identity();
  final _seen = Set<md.BlockParser>.identity();
  final _positions = Map<md.BlockParser, Map<md.Line, int>>.identity();
  final _lists = <_HtmlListFrame>[];
  ({md.BlockParser parser, int start})? _footnote;

  int position(md.BlockParser parser) {
    if (parser.isDone) return parser.lines.length;
    final positions = _positions.putIfAbsent(parser, () => {
          for (var i = 0; i < parser.lines.length; i++) parser.lines[i]: i,
        });
    return positions[parser.current]!;
  }

  void observe(md.BlockParser parser) {
    if (!_seen.add(parser)) return;
    final footnote = _footnote;
    // FootnoteDefSyntax omits parentSyntax on its one recursive parser.
    if (footnote != null && parser.parentSyntax == null) {
      _footnote = null;
      contiguousLines(footnote.parser, footnote.start, parser.lines);
      return;
    }
    if (_lists.isEmpty) return;
    final frame = _lists.last;
    // An untracked container must never borrow a later list item's lines.
    if (!identical(parser.parentSyntax, frame.syntax) || frame.failed) return;
    final end = position(frame.parser);
    var cursor = frame.next;
    final mapped = Map<md.Line, int>.identity();
    for (final child in parser.lines) {
      while (cursor < end && !_matches(frame.parser.lines[cursor], child)) {
        if (!_discardedListLine(frame.parser.lines[cursor])) {
          frame.failed = true;
          return;
        }
        cursor++;
      }
      if (cursor >= end) {
        frame.failed = true;
        return;
      }
      final origin = _source[frame.parser.lines[cursor]];
      if (origin != null) mapped[child] = origin;
      cursor++;
    }
    _source.addAll(mapped);
    frame.next = cursor;
  }

  // ListSyntax keeps all nonempty source lines in order. Never search past
  // unmatched content: identical tags in earlier code must keep their origins.
  static bool _matches(md.Line parent, md.Line child) => child.isBlankLine
      ? _discardedListLine(parent)
      : parent.content.endsWith(child.content);

  static bool _discardedListLine(md.Line line) {
    if (line.isBlankLine) return true;
    final match = const md.UnorderedListWithCheckboxSyntax().pattern.firstMatch(line.content);
    if (match == null) return false;
    final content = match[2] ?? '';
    return content.trim().isEmpty || _emptyTask.hasMatch(content);
  }

  static final _emptyTask = RegExp(r'^ {0,3}\[[ xX]\][ \t]+$');

  void contiguousLines(md.BlockParser parser, int start, List<md.Line> children) {
    if (position(parser) - start != children.length) return;
    for (var i = 0; i < children.length; i++) {
      final origin = _source[parser.lines[start + i]];
      if (origin != null) _source[children[i]] = origin;
    }
  }

  md.Node list(md.BlockParser parser, md.ListSyntax syntax, md.Node Function() parse) {
    final frame = _HtmlListFrame(parser, syntax, position(parser));
    _lists.add(frame);
    try {
      return parse();
    } finally {
      _lists.removeLast();
    }
  }

  md.Node? footnote(md.BlockParser parser, md.Node? Function() parse) {
    final previous = _footnote;
    _footnote = (parser: parser, start: position(parser));
    try {
      return parse();
    } finally {
      _footnote = previous;
    }
  }

  void htmlLines(List<md.Line> children) {
    for (final line in children) {
      final origin = _source[line];
      if (origin != null) mask[origin] = true;
    }
  }
}

class _HtmlListFrame {
  _HtmlListFrame(this.parser, this.syntax, this.next);

  final md.BlockParser parser;
  final md.ListSyntax syntax;
  int next;
  bool failed = false;
}

/// Observe every item, including items containing only code or math.
class _ObserveHtmlLines extends md.BlockSyntax {
  _ObserveHtmlLines(this.origins);

  final _HtmlLineOrigins origins;

  @override
  RegExp get pattern => _never;

  static final _never = RegExp(r'(?!)');

  @override
  bool canParse(md.BlockParser parser) {
    origins.observe(parser);
    return false;
  }

  @override
  md.Node? parse(md.BlockParser parser) => null;
}

class _SourceHtmlBlockSyntax extends md.HtmlBlockSyntax {
  _SourceHtmlBlockSyntax(this.origins);

  final _HtmlLineOrigins origins;

  @override
  List<md.Line> parseChildLines(md.BlockParser parser) {
    final children = super.parseChildLines(parser);
    origins.htmlLines(children);
    return children;
  }
}

class _SourceBlockquoteSyntax extends md.BlockquoteSyntax {
  _SourceBlockquoteSyntax(this.origins);

  final _HtmlLineOrigins origins;

  @override
  List<md.Line> parseChildLines(md.BlockParser parser) {
    final start = origins.position(parser);
    final children = super.parseChildLines(parser);
    origins.contiguousLines(parser, start, children);
    return children;
  }
}

class _SourceAlertBlockSyntax extends md.AlertBlockSyntax {
  _SourceAlertBlockSyntax(this.origins);

  final _HtmlLineOrigins origins;

  @override
  List<md.Line> parseChildLines(md.BlockParser parser) {
    final start = origins.position(parser);
    final children = super.parseChildLines(parser);
    origins.contiguousLines(parser, start, children);
    return children;
  }
}

class _SourceFootnoteDefSyntax extends md.FootnoteDefSyntax {
  _SourceFootnoteDefSyntax(this.origins);

  final _HtmlLineOrigins origins;

  @override
  md.Node? parse(md.BlockParser parser) => origins.footnote(parser, () => super.parse(parser));
}

mixin _SourceListSyntax on md.ListSyntax {
  _HtmlLineOrigins get origins;

  @override
  md.Node parse(md.BlockParser parser) => origins.list(parser, this, () => super.parse(parser));
}

class _SourceUnorderedListSyntax extends md.UnorderedListWithCheckboxSyntax with _SourceListSyntax {
  _SourceUnorderedListSyntax(this.origins);

  @override
  final _HtmlLineOrigins origins;
}

class _SourceOrderedListSyntax extends md.OrderedListWithCheckboxSyntax with _SourceListSyntax {
  _SourceOrderedListSyntax(this.origins);

  @override
  final _HtmlLineOrigins origins;
}

/// 一次扫描的状态：逐行遮罩（代码块 / Front Matter）+ 行内遮罩（行内代码）。
class _Scan {
  _Scan(this.source, this.lines) {
    _computeBlockMask();
    _computeInlineCodeMask();
  }

  final String source;
  final List<({String text, int offset})> lines;

  /// 每行是否处于「不检查」的块级区域（Front Matter、围栏代码、缩进代码）。
  /// 原始 HTML 块单独的遮罩见 [_htmlMask]。
  late final List<bool> _blockMask = List<bool>.filled(lines.length, false);

  /// 每行首字符之前累积的换行数，用于快速算行号。
  late final List<int> _lineStarts = [for (final line in lines) line.offset];

  /// 围栏代码块的开围栏行号（未闭合的围栏在这里记录）。
  late final List<int> _unclosedFenceLines = [];

  /// 行内代码区间，按偏移升序（全局坐标）。
  late final List<({int start, int end})> _inlineCode = [];

  /// 原始 HTML 块的逐行遮罩。边界由 installed `HtmlBlockSyntax` 给出。
  late final List<bool> _htmlMask = _computeHtmlMask();

  /// 用真实解析器判定 HTML 块覆盖的行。
  /// 容器适配器记录来源。
  /// 容器适配器保留语法顺序。
  List<bool> _computeHtmlMask() {
    final mask = List<bool>.filled(lines.length, false);
    // 引用和列表前缀可能挡住 HTML 起始模式。
    if (!lines.any((line) => line.text.contains('<'))) return mask;
    final parsed = [for (final line in lines) md.Line(line.text)];
    final origins = _HtmlLineOrigins(parsed, mask);
    final syntaxes = md.BlockParser(
      const [],
      md.Document(
        extensionSet: md.ExtensionSet.gitHubWeb,
        blockSyntaxes: const [MathBlockSyntax()],
      ),
    ).blockSyntaxes;
    final document = md.Document(
      withDefaultBlockSyntaxes: false,
      blockSyntaxes: [
        _ObserveHtmlLines(origins),
        for (final syntax in syntaxes)
          if (syntax is md.HtmlBlockSyntax)
            _SourceHtmlBlockSyntax(origins)
          else if (syntax is md.BlockquoteSyntax)
            _SourceBlockquoteSyntax(origins)
          else if (syntax is md.AlertBlockSyntax)
            _SourceAlertBlockSyntax(origins)
          else if (syntax is md.FootnoteDefSyntax)
            _SourceFootnoteDefSyntax(origins)
          else if (syntax is md.UnorderedListWithCheckboxSyntax)
            _SourceUnorderedListSyntax(origins)
          else if (syntax is md.OrderedListWithCheckboxSyntax)
            _SourceOrderedListSyntax(origins)
          else
            syntax,
      ],
    );
    md.BlockParser(parsed, document).parseLines();
    return mask;
  }

  void _computeBlockMask() {
    final fm = MarkdownAnalysis.frontMatter(source);
    if (fm != null) {
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].offset < fm.endOffset) _blockMask[i] = true;
      }
    }
    String? fence;
    var fenceLine = -1;
    var fenceChar = '';
    var fenceLength = 0;
    var inIndented = false;
    var previousBlank = true;
    var previousIndented = false;
    for (var i = 0; i < lines.length; i++) {
      if (_blockMask[i]) {
        // Front Matter 里的行不参与围栏/缩进判断。
        continue;
      }
      final line = lines[i].text;
      final trimmed = line.trimRight();
      if (trimmed.isEmpty) {
        // 空行不打断围栏，但会终止缩进代码块的续行判断以外的逻辑。
        previousBlank = true;
        continue;
      }
      final match = _fencePattern.firstMatch(line);
      if (fence != null) {
        _blockMask[i] = true;
        final marker = match?.group(2);
        if (marker != null && marker[0] == fenceChar && marker.length >= fenceLength && marker == trimmed.trim()) {
          fence = null;
        }
        previousBlank = false;
        continue;
      }
      final fenceMarker = match?.group(2);
      if (fenceMarker != null) {
        fence = fenceMarker;
        fenceChar = fenceMarker[0];
        fenceLength = fenceMarker.length;
        fenceLine = i;
        _blockMask[i] = true;
        previousBlank = false;
        continue;
      }
      // CommonMark 的缩进代码块：距离上一段超过一个空行，或者紧接在缩进行之后，
      // 4 个空格的缩进就是代码。判断不确定时一律当成代码（少报，不误报）。
      final indented = _isIndented(line, 4) || line.trimLeft().startsWith('\t');
      if (indented && (previousBlank || previousIndented)) inIndented = true;
      if (inIndented && indented) _blockMask[i] = true;
      previousBlank = false;
      previousIndented = indented;
      if (!indented) inIndented = false;
    }
    if (fence != null) _unclosedFenceLines.add(fenceLine);
  }

  static final RegExp _fencePattern = RegExp(r'^( {0,3})(`{3,}|~{3,})(.*)$');

  static bool _isIndented(String line, int spaces) {
    var count = 0;
    for (var i = 0; i < line.length; i++) {
      final ch = line.codeUnitAt(i);
      if (ch == 0x20) {
        count++;
        if (count >= spaces) return true;
      } else if (ch == 0x09) {
        return true;
      } else {
        return false;
      }
    }
    return false;
  }

  /// 行内代码 `` `…` `` 与 ```` ``…`` ```` 的区间；反引号数量必须成对相同。
  void _computeInlineCodeMask() {
    for (var i = 0; i < lines.length; i++) {
      if (_blockMask[i]) continue;
      final line = lines[i].text;
      final base = lines[i].offset;
      var cursor = 0;
      while (cursor < line.length) {
        final open = line.indexOf('`', cursor);
        if (open < 0) break;
        var run = 0;
        while (open + run < line.length && line.codeUnitAt(open + run) == 0x60) {
          run++;
        }
        final marker = '`' * run;
        final close = line.indexOf(marker, open + run);
        if (close < 0) {
          cursor = open + run;
          continue;
        }
        // 闭合处必须正好是 run 个反引号（`` ` `` 不能闭合 ``` `` ```）。
        var closeRun = 0;
        while (close + closeRun < line.length && line.codeUnitAt(close + closeRun) == 0x60) {
          closeRun++;
        }
        if (closeRun != run) {
          cursor = close + closeRun;
          continue;
        }
        _inlineCode.add((start: base + open, end: base + close + run));
        cursor = close + run;
      }
    }
  }

  bool _masked(int lineIndex) {
    if (lineIndex < 0 || lineIndex >= lines.length) return true;
    return _blockMask[lineIndex] || _htmlMask[lineIndex];
  }

  bool _inInlineCode(int offset) =>
      _inlineCode.any((range) => offset >= range.start && offset < range.end);

  /// 字符 [offset] 处的方括号是否被反斜杠转义（`\[a](#x)` 不是链接）。
  bool _escaped(int offset) {
    var backslashes = 0;
    for (var i = offset - 1; i >= 0 && source.codeUnitAt(i) == 0x5C; i--) {
      backslashes++;
    }
    return backslashes.isOdd;
  }

  /// 跳过检查的区域：块级代码、行内代码。
  bool _suppressedAt(int offset) {
    if (_masked(_lineIndexOf(offset))) return true;
    return _inInlineCode(offset);
  }

  int _lineIndexOf(int offset) {
    var low = 0;
    var high = lines.length - 1;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (_lineStarts[mid] <= offset) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return low;
  }

  MarkdownDiagnostic _make(
    String code,
    MdDiagnosticSeverity severity,
    String message,
    int start,
    int end,
  ) {
    final lineIndex = _lineIndexOf(start);
    final column = start - lines[lineIndex].offset + 1;
    return MarkdownDiagnostic(
      code: code,
      severity: severity,
      message: message,
      start: start,
      end: end,
      line: lineIndex + 1,
      column: column,
    );
  }

  // ------------------------------------------------------------ 未闭合围栏

  List<MarkdownDiagnostic> unclosedFences() => [
        for (final index in _unclosedFenceLines)
          () {
            final line = lines[index];
            final trimmed = line.text.trimRight();
            final leading = trimmed.length - trimmed.trimLeft().length;
            return _make(
              MarkdownDiagnostic.unclosedFenceCode,
              MdDiagnosticSeverity.warning,
              '代码块围栏没有闭合，后面的内容都会被当成代码',
              line.offset + leading,
              line.offset + trimmed.length,
            );
          }(),
      ];

  // ------------------------------------------------------------ 页内锚点

  /// 真实解析器算出的顶标题锚点序号（null 表示解析器抛异常，此时放弃相关检查）。
  /// 只解析一次，锚点校验与重复标题检查共用，避免每次按键重复解析大文档。
  late final List<String>? _parsedHeadingIds = () {
    try {
      return [for (final anchor in assignHeadingIds(MarkdownParser.parse(MarkdownAnalysis.body(source)))) anchor.id];
    } catch (_) {
      return null;
    }
  }();

  /// 与预览完全一致的锚点集合：[assignHeadingIds] 的结果 + 源码里显式写的 HTML id/name。
  late final Set<String> _validAnchors = _collectAnchors();

  Set<String> _collectAnchors() {
    final ids = _parsedHeadingIds;
    if (ids == null) return const <String>{};
    final set = <String>{...ids};
    // 原始 HTML 里的 id / name 也能当锚点，预览会滚动到对应的 DOM 结构，
    // 这里放宽（只可能少报，不会多报）。
    for (final match in RegExp(r'''\b(?:id|name)\s*=\s*["']([^"']+)["']''', caseSensitive: false).allMatches(source)) {
      set.add(match.group(1)!);
    }
    return set;
  }

  bool _anchorExists(String raw) {
    var id = raw;
    if (id.toLowerCase().startsWith('user-content-')) id = id.substring('user-content-'.length);
    if (id.isEmpty) return true;
    // 脚注锚点由解析器按序号生成（fn-1 / fnref-1），不在此处校验。
    if (RegExp(r'^fn(?:ref)?-\d+$').hasMatch(id)) return true;
    if (_validAnchors.contains(id)) return true;
    final slug = MarkdownAnalysis.slugify(id);
    if (slug.isNotEmpty && _validAnchors.contains(slug)) return true;
    if (id.toLowerCase().startsWith('fnref')) return true;
    return false;
  }

  // 允许标题包含一层圆括号。
  // 示例：`#x (标题)`。
  // 扫描器仍检查这类合法链接。
  static final RegExp _inlineLink = RegExp(
    r'(?<!!)\[([^\[\]\n]*)\]\(((?:[^()\n]|\([^()\n]*\))*)\)',
  );
  static final RegExp _definition = RegExp(r'^ {0,3}\[([^\[\]\n]+)\]:[ \t]*(.*)$');

  List<MarkdownDiagnostic> brokenAnchors() {
    final out = <MarkdownDiagnostic>[];
    for (var i = 0; i < lines.length; i++) {
      if (_masked(i)) continue;
      final line = lines[i].text;
      final base = lines[i].offset;
      for (final match in _inlineLink.allMatches(line)) {
        final label = match.group(1)!;
        final target = _linkTarget(match.group(2)!);
        if (target == null) continue;
        if (!target.destination.startsWith('#')) continue;
        if (_suppressedAt(base + match.start)) continue;
        if (_escaped(base + match.start)) continue;
        final decoded = _decode(target.destination.substring(1));
        if (_anchorExists(decoded)) continue;
        // 只标记目标本身（`#…`）。标题与尖括号留在区间外。
        final anchorStart = base + match.start + label.length + 3 + target.start;
        out.add(_make(
          MarkdownDiagnostic.brokenAnchorCode,
          MdDiagnosticSeverity.warning,
          '页内锚点「#$decoded」在本文档里不存在',
          anchorStart,
          anchorStart + (target.end - target.start),
        ));
      }
      // 引用式定义里的链接目标：`[id]: #anchor`
      final def = _definition.firstMatch(line);
      if (def == null) continue;
      final rest = def.group(2)!;
      final target = _linkTarget(rest);
      if (target == null) continue;
      if (!target.destination.startsWith('#')) continue;
      if (_suppressedAt(base + def.start)) continue;
      final decoded = _decode(target.destination.substring(1));
      if (_anchorExists(decoded)) continue;
      final anchorStart = base + def.start + (def.group(0)!.length - rest.length) + target.start;
      out.add(_make(
        MarkdownDiagnostic.brokenAnchorCode,
        MdDiagnosticSeverity.warning,
        '页内锚点「#$decoded」在本文档里不存在',
        anchorStart,
        anchorStart + (target.end - target.start),
      ));
    }
    return out;
  }

  /// 按 `LinkSyntax` 的规则切出目标和可选标题。
  ///
  /// 目标可以写成 `<…>`，也可以直接写。
  /// 目标之后允许「至少一个空白 + 标题」。
  /// 标题用 `"`、`'` 或 `(...)` 包，并且必须完整闭合。
  /// 任一处不符合链接规则时返回 null。
  /// 返回的 [start]/[end] 相对传入文本，只覆盖目标本身。
  static ({String destination, int start, int end})? _linkTarget(String inner) {
    var i = 0;
    while (i < inner.length && _isLinkSpace(inner.codeUnitAt(i))) {
      i++;
    }
    if (i >= inner.length) return null;
    final int start;
    final int end;
    if (inner.codeUnitAt(i) == 0x3C) {
      // `<…>` 形式：内部允许空格，不允许换行。
      final close = inner.indexOf('>', i + 1);
      if (close < 0) return null;
      start = i + 1;
      end = close;
      i = close + 1;
    } else {
      start = i;
      var depth = 0;
      while (i < inner.length) {
        final ch = inner.codeUnitAt(i);
        if (_isLinkSpace(ch)) break;
        if (ch == 0x5C) {
          // 反斜杠转义的下一个字符属于目标。
          i += i + 1 < inner.length ? 2 : 1;
          continue;
        }
        if (ch == 0x28) {
          // 成对的圆括号算目标的一部分。
          depth++;
          i++;
          continue;
        }
        if (ch == 0x29) {
          // 没有配对开括号的 `)` 是链接的结束符。
          if (depth == 0) break;
          depth--;
          i++;
          continue;
        }
        i++;
      }
      end = i;
    }
    if (end == start) return null;
    // 目标之后只允许「至少一个空白 + 完整标题」，或者直接到末尾。
    final spaceStart = i;
    while (i < inner.length && _isLinkSpace(inner.codeUnitAt(i))) {
      i++;
    }
    if (i < inner.length) {
      // 目标与标题之间必须有空白，否则整段括号不构成链接。
      if (i == spaceStart) return null;
      final titleEnd = _titleEnd(inner, i);
      if (titleEnd < 0) return null;
      var j = titleEnd;
      while (j < inner.length && _isLinkSpace(inner.codeUnitAt(j))) {
        j++;
      }
      // 标题闭合后不该再有别的内容。
      if (j != inner.length) return null;
    }
    return (destination: inner.substring(start, end), start: start, end: end);
  }

  /// 从 [from] 开始解析标题，返回标题闭合后的下标。不合法返回 -1。
  ///
  /// 标题用 `"`、`'` 包，或用 `(...)` 包。反斜杠可以转义闭合符。
  static int _titleEnd(String text, int from) {
    final open = text.codeUnitAt(from);
    final int close;
    if (open == 0x22) {
      close = 0x22;
    } else if (open == 0x27) {
      close = 0x27;
    } else if (open == 0x28) {
      close = 0x29;
    } else {
      return -1;
    }
    var i = from + 1;
    while (i < text.length) {
      final ch = text.codeUnitAt(i);
      if (ch == 0x5C) {
        i += i + 1 < text.length ? 2 : 1;
        continue;
      }
      if (ch == close) return i + 1;
      i++;
    }
    return -1;
  }

  static bool _isLinkSpace(int codeUnit) =>
      codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0B || codeUnit == 0x0C;

  static String _decode(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  // --------------------------------------------------------- 引用未定义

  /// CommonMark 的链接标签归一化：小写、空白折叠、去首尾空白。
  static String _normalizeLabel(String label) =>
      label.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  late final Set<String> _definitions = _collectDefinitions();

  Set<String> _collectDefinitions() {
    final set = <String>{};
    for (var i = 0; i < lines.length; i++) {
      if (_masked(i)) continue;
      final match = _definition.firstMatch(lines[i].text);
      if (match == null) continue;
      final label = match.group(1)!;
      if (label.startsWith('^')) continue; // 脚注定义
      if (match.group(2)!.trim().isEmpty) continue;
      set.add(_normalizeLabel(label));
    }
    return set;
  }

  static final RegExp _fullReference = RegExp(r'(?<!!)\[([^\[\]\n]*)\]\[([^\[\]\n]*)\]');

  List<MarkdownDiagnostic> undefinedReferences() {
    final out = <MarkdownDiagnostic>[];
    for (var i = 0; i < lines.length; i++) {
      if (_masked(i)) continue;
      final line = lines[i].text;
      final base = lines[i].offset;
      // 定义行本身不是引用。
      if (_definition.hasMatch(line)) continue;
      for (final match in _fullReference.allMatches(line)) {
        final text = match.group(1)!;
        final rawLabel = match.group(2)!.isEmpty ? text : match.group(2)!;
        final label = _normalizeLabel(rawLabel);
        if (label.isEmpty) continue;
        if (label.startsWith('^')) continue; // 脚注引用
        if (_suppressedAt(base + match.start)) continue;
        if (_escaped(base + match.start)) continue;
        if (_definitions.contains(label)) continue;
        // `[[双链]]` 是笔记扩展语法，不是引用式链接：前后紧邻方括号时跳过。
        if (match.start > 0 && line[match.start - 1] == '[') continue;
        if (match.end < line.length && line[match.end] == ']') continue;
        final labelStart = base + match.start + 1 + text.length + 2;
        // 折叠式 `[x][]` 的标签就是前面的文字本身，波浪线落在文字上。
        if (match.group(2)!.isEmpty) {
          final textStart = base + match.start + 1;
          out.add(_make(
            MarkdownDiagnostic.undefinedReferenceCode,
            MdDiagnosticSeverity.warning,
            '引用「$rawLabel」没有对应的定义（缺少「[$rawLabel]: 链接」）',
            textStart,
            textStart + text.length,
          ));
        } else {
          out.add(_make(
            MarkdownDiagnostic.undefinedReferenceCode,
            MdDiagnosticSeverity.warning,
            '引用「$rawLabel」没有对应的定义（缺少「[$rawLabel]: 链接」）',
            labelStart,
            labelStart + match.group(2)!.length,
          ));
        }
      }
    }
    return out;
  }

  // ------------------------------------------------------------ 重复标题

  List<MarkdownDiagnostic> duplicateHeadings() {
    final outline = MarkdownAnalysis.outline(source);
    if (outline.isEmpty) return const [];
    // 大纲与真实解析器的顶层标题数量不一致时（例如 HTML 块里写了标题），
    // 无法保证锚点序号对应，直接放弃检查，避免误报。
    final parsedIds = _parsedHeadingIds;
    if (parsedIds == null) return const [];
    if (parsedIds.length != outline.length) return const [];
    for (final entry in outline) {
      final id = MarkdownAnalysis.slugify(entry.title);
      final expected = id.isEmpty ? 'section' : id;
      final actual = parsedIds[entry.index];
      if (actual != expected &&
          !RegExp('^${RegExp.escape(expected)}-[0-9]+\$').hasMatch(actual)) {
        return const [];
      }
    }
    final seen = <String, int>{};
    final out = <MarkdownDiagnostic>[];
    for (final entry in outline) {
      if (_masked(entry.line)) continue;
      final base = MarkdownAnalysis.slugify(entry.title);
      final slug = base.isEmpty ? 'section' : base;
      final previous = seen[slug];
      seen[slug] = (previous ?? 0) + 1;
      if (previous == null) continue;
      final line = lines[entry.line];
      final trimmed = line.text.trimRight();
      final leading = trimmed.length - trimmed.trimLeft().length;
      out.add(_make(
        MarkdownDiagnostic.duplicateHeadingCode,
        MdDiagnosticSeverity.info,
        '标题「${entry.title}」重复，锚点变为 #${parsedIds[entry.index]}，页内链接容易指错',
        line.offset + leading,
        line.offset + trimmed.length,
      ));
    }
    return out;
  }
}
