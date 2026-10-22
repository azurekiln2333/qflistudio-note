/// Markdown 源码诊断：纯 Dart、无 Flutter 依赖，源码波浪线与 Problems 面板共用。
///
/// 设计原则是「宁缺勿错」：只报告能 100% 确定的源码问题，代码块（围栏 / 缩进）、
/// Front Matter、行内代码和原始 HTML 里的文本一律不参与检查。页内锚点直接与
/// 真实解析器（[MarkdownParser] + [assignHeadingIds]）算出的锚点集合比对，
/// 因此不会出现「预览里能跳转、编辑器却标红」的假报警。
library;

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

/// 一次扫描的状态：逐行遮罩（代码块 / Front Matter）+ 行内遮罩（行内代码）。
class _Scan {
  _Scan(this.source, this.lines) {
    _computeBlockMask();
    _computeInlineCodeMask();
  }

  final String source;
  final List<({String text, int offset})> lines;

  /// 每行是否处于「不检查」的块级区域（Front Matter、围栏代码、缩进代码、裸 HTML 预格式块）。
  late final List<bool> _blockMask = List<bool>.filled(lines.length, false);

  /// 每行首字符之前累积的换行数，用于快速算行号。
  late final List<int> _lineStarts = [for (final line in lines) line.offset];

  /// 围栏代码块的开围栏行号（未闭合的围栏在这里记录）。
  late final List<int> _unclosedFenceLines = [];

  /// 行内代码区间，按偏移升序（全局坐标）。
  late final List<({int start, int end})> _inlineCode = [];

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
    var inRawHtmlPre = false;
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
      if (inRawHtmlPre) {
        _blockMask[i] = true;
        if (RegExp(r'</(?:pre|code|script|style)\s*>', caseSensitive: false).hasMatch(line)) {
          inRawHtmlPre = false;
        }
        previousBlank = false;
        continue;
      }
      final rawOpen = RegExp(r'<(?<tag>pre|code|script|style)\b', caseSensitive: false).firstMatch(line);
      if (rawOpen != null) {
        _blockMask[i] = true;
        final tag = rawOpen.namedGroup('tag')!;
        if (!RegExp('</${RegExp.escape(tag)}\\s*>', caseSensitive: false).hasMatch(line.substring(rawOpen.end))) {
          inRawHtmlPre = true;
        }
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
    return _blockMask[lineIndex];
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

  static final RegExp _inlineLink = RegExp(r'(?<!!)\[([^\[\]\n]*)\]\(([^()\n]*)\)');
  static final RegExp _definition = RegExp(r'^ {0,3}\[([^\[\]\n]+)\]:[ \t]*(.*)$');

  List<MarkdownDiagnostic> brokenAnchors() {
    final out = <MarkdownDiagnostic>[];
    for (var i = 0; i < lines.length; i++) {
      if (_masked(i)) continue;
      final line = lines[i].text;
      final base = lines[i].offset;
      for (final match in _inlineLink.allMatches(line)) {
        final destination = match.group(2)!.trim();
        if (!destination.startsWith('#')) continue;
        if (_suppressedAt(base + match.start)) continue;
        if (_escaped(base + match.start)) continue;
        final decoded = _decode(destination.substring(1));
        if (_anchorExists(decoded)) continue;
        // 只标记锚点本身（`#…`），波浪线正好落在出错的位置。
        final anchorStart = base + match.start + match.group(0)!.lastIndexOf(destination);
        out.add(_make(
          MarkdownDiagnostic.brokenAnchorCode,
          MdDiagnosticSeverity.warning,
          '页内锚点「#$decoded」在本文档里不存在',
          anchorStart,
          anchorStart + destination.length,
        ));
      }
      // 引用式定义里的链接目标：`[id]: #anchor`
      final def = _definition.firstMatch(line);
      if (def == null) continue;
      final destination = def.group(2)!.trim().split(RegExp(r'\s+')).first;
      if (!destination.startsWith('#')) continue;
      if (_suppressedAt(base + def.start)) continue;
      final decoded = _decode(destination.substring(1));
      if (_anchorExists(decoded)) continue;
      final anchorStart = base + def.start + def.group(0)!.lastIndexOf(destination);
      out.add(_make(
        MarkdownDiagnostic.brokenAnchorCode,
        MdDiagnosticSeverity.warning,
        '页内锚点「#$decoded」在本文档里不存在',
        anchorStart,
        anchorStart + destination.length,
      ));
    }
    return out;
  }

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
