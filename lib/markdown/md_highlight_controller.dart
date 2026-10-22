import 'package:flutter/material.dart';

import 'md_diagnostics.dart';

/// 源码高亮用到的语义类别。
enum MdToken {
  plain,
  marker,
  heading,
  headingMarker,
  bold,
  italic,
  strike,
  code,
  codeBlock,
  fence,
  link,
  url,
  quote,
  listMarker,
  taskDone,
  rule,
  html,
  math,
  frontMatter,
  table,
  highlight,
}

class _Segment {
  const _Segment(this.start, this.end, this.token);

  final int start;
  final int end;
  final MdToken token;
}

/// 带 Markdown 语法高亮的输入框控制器。
///
/// 只按行做轻量正则扫描（不跑完整解析），并缓存上一次的分段结果，
/// 光标移动、选区变化这类不改文本的重建不会重新扫描。
class MarkdownHighlightController extends TextEditingController {
  MarkdownHighlightController({super.text});

  /// 超过这个长度就只显示纯文本，保证大文件仍然流畅。
  static const int maxHighlightLength = 200000;

  bool highlightEnabled = true;

  /// 与 Problems 面板同源的源码诊断：每条都在源码上画一条波浪线。
  ///
  /// 只认 [_ranges] 里合法的区间；文本改短后残留的越界区间会被忽略，
  /// 由调用方在下一次分析时整体替换。
  List<MarkdownDiagnostic> diagnostics = const [];

  /// 诊断波浪线的线宽；测试与无障碍场景按它断言。
  static const double diagnosticUnderlineThickness = 1.2;

  /// 设置诊断（不触发重扫，只重画）：Problems 面板与源码波浪线永远一致。
  void setDiagnostics(List<MarkdownDiagnostic> findings) {
    if (_sameDiagnostics(diagnostics, findings)) return;
    diagnostics = List<MarkdownDiagnostic>.unmodifiable(findings);
    notifyListeners();
  }

  /// 清空诊断。
  void clearDiagnostics() {
    if (diagnostics.isEmpty) return;
    diagnostics = const [];
    notifyListeners();
  }

  static bool _sameDiagnostics(List<MarkdownDiagnostic> a, List<MarkdownDiagnostic> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  String? _cachedText;
  List<_Segment> _cached = const [];

  static final RegExp _fence = RegExp(r'^(\s{0,3})(`{3,}|~{3,})(.*)$');
  static final RegExp _heading = RegExp(r'^(\s{0,3}#{1,6})(\s.*|$)');
  static final RegExp _rule = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');
  static final RegExp _quote = RegExp(r'^(\s*(?:>\s?)+)');
  static final RegExp _list = RegExp(r'^(\s*(?:[-+*]|\d{1,9}[.)]))(\s+)(\[[ xX]\](?=\s))?');
  static final RegExp _inline = RegExp(
    r'(?<code>(`+)[^`\n]+?\2)'
    r'|(?<image>!\[[^\]\n]*\]\([^)\n]*\))'
    r'|(?<link>\[[^\]\n]+\]\([^)\n]*\))'
    r'|(?<refLink>\[[^\]\n]+\]\[[^\]\n]*\])'
    r'|(?<bold>(\*\*|__)(?=\S)[^\n]*?\S\7)'
    r'|(?<strike>~~(?=\S)[^\n]*?\S~~)'
    r'|(?<mark>==(?=\S)[^\n]*?\S==)'
    r'|(?<italic>(?<![\w*])\*(?=[^\s*])[^*\n]*?[^\s*]\*(?![\w*])|(?<![\w_])_(?=[^\s_])[^_\n]*?[^\s_]_(?![\w_]))'
    r'|(?<math>\$(?=\S)[^$\n]+?(?<=\S)\$)'
    r'|(?<foot>\[\^[^\]\n]+\])'
    r'|(?<auto><https?://[^>\s]+>|https?://[^\s<>()]+)'
    r'|(?<html></?[A-Za-z][A-Za-z0-9-]*(?:\s[^<>]*)?/?>)',
  );

  List<_Segment> _segments(String text) {
    if (_cachedText == text) return _cached;
    final out = <_Segment>[];
    var offset = 0;
    String? fence;
    var inFrontMatter = text.startsWith('---\n') || text.startsWith('---\r\n');
    var lineNo = 0;
    for (final raw in text.split('\n')) {
      final line = raw;
      final start = offset;
      final end = offset + line.length;
      offset = end + 1;
      if (inFrontMatter) {
        out.add(_Segment(start, end, MdToken.frontMatter));
        if (lineNo > 0 && (line.trim() == '---' || line.trim() == '...')) {
          inFrontMatter = false;
        }
        lineNo++;
        continue;
      }
      lineNo++;
      final fenceMatch = _fence.firstMatch(line);
      if (fence != null) {
        if (fenceMatch != null &&
            fenceMatch.group(2)![0] == fence[0] &&
            fenceMatch.group(2)!.length >= fence.length &&
            fenceMatch.group(3)!.trim().isEmpty) {
          fence = null;
          out.add(_Segment(start, end, MdToken.fence));
        } else {
          out.add(_Segment(start, end, MdToken.codeBlock));
        }
        continue;
      }
      if (fenceMatch != null) {
        fence = fenceMatch.group(2);
        out.add(_Segment(start, end, MdToken.fence));
        continue;
      }
      _scanLine(line, start, out);
    }
    _cachedText = text;
    _cached = out;
    return out;
  }

  void _scanLine(String line, int base, List<_Segment> out) {
    if (line.isEmpty) return;
    final heading = _heading.firstMatch(line);
    if (heading != null) {
      out.add(_Segment(base, base + heading.group(1)!.length, MdToken.headingMarker));
      out.add(_Segment(base + heading.group(1)!.length, base + line.length, MdToken.heading));
      return;
    }
    if (_rule.hasMatch(line)) {
      out.add(_Segment(base, base + line.length, MdToken.rule));
      return;
    }
    var cursor = 0;
    final quote = _quote.firstMatch(line);
    if (quote != null) {
      out.add(_Segment(base, base + quote.end, MdToken.quote));
      cursor = quote.end;
    }
    final rest = line.substring(cursor);
    final nestedHeading = quote != null ? _heading.firstMatch(rest) : null;
    if (nestedHeading != null) {
      out.add(_Segment(base + cursor, base + line.length, MdToken.heading));
      return;
    }
    final list = _list.firstMatch(rest);
    var done = false;
    if (list != null) {
      out.add(_Segment(base + cursor, base + cursor + list.group(1)!.length, MdToken.listMarker));
      if (list.group(3) != null) {
        final boxStart = cursor + list.group(1)!.length + list.group(2)!.length;
        out.add(_Segment(base + boxStart, base + boxStart + 3, MdToken.listMarker));
        done = list.group(3)!.toLowerCase() == '[x]';
      }
      cursor += list.end;
    } else if (quote == null && RegExp(r'^( {4}|\t)').hasMatch(line)) {
      out.add(_Segment(base, base + line.length, MdToken.codeBlock));
      return;
    }
    final isTable = line.contains('|') && RegExp(r'^\s*\|').hasMatch(line);
    _scanInline(line, cursor, base, out, done: done, table: isTable);
  }

  void _scanInline(
    String line,
    int from,
    int base,
    List<_Segment> out, {
    bool done = false,
    bool table = false,
  }) {
    var cursor = from;
    void plain(int until) {
      if (until <= cursor) return;
      if (done) {
        out.add(_Segment(base + cursor, base + until, MdToken.taskDone));
      } else if (table) {
        for (var i = cursor; i < until; i++) {
          if (line.codeUnitAt(i) == 0x7C) {
            out.add(_Segment(base + i, base + i + 1, MdToken.table));
          }
        }
      }
      cursor = until;
    }

    for (final m in _inline.allMatches(line, from)) {
      plain(m.start);
      final s = base + m.start;
      final e = base + m.end;
      if (m.namedGroup('code') != null) {
        out.add(_Segment(s, e, MdToken.code));
      } else if (m.namedGroup('image') != null || m.namedGroup('link') != null) {
        final text = m.group(0)!;
        final split = text.indexOf('](');
        final bang = text.startsWith('!') ? 1 : 0;
        out.add(_Segment(s, s + bang + 1, MdToken.marker));
        out.add(_Segment(s + bang + 1, s + split, MdToken.link));
        out.add(_Segment(s + split, s + split + 2, MdToken.marker));
        out.add(_Segment(s + split + 2, e - 1, MdToken.url));
        out.add(_Segment(e - 1, e, MdToken.marker));
      } else if (m.namedGroup('refLink') != null) {
        out.add(_Segment(s, e, MdToken.link));
      } else if (m.namedGroup('bold') != null) {
        out.add(_Segment(s, s + 2, MdToken.marker));
        out.add(_Segment(s + 2, e - 2, MdToken.bold));
        out.add(_Segment(e - 2, e, MdToken.marker));
      } else if (m.namedGroup('strike') != null) {
        out.add(_Segment(s, s + 2, MdToken.marker));
        out.add(_Segment(s + 2, e - 2, MdToken.strike));
        out.add(_Segment(e - 2, e, MdToken.marker));
      } else if (m.namedGroup('mark') != null) {
        out.add(_Segment(s, s + 2, MdToken.marker));
        out.add(_Segment(s + 2, e - 2, MdToken.highlight));
        out.add(_Segment(e - 2, e, MdToken.marker));
      } else if (m.namedGroup('italic') != null) {
        out.add(_Segment(s, s + 1, MdToken.marker));
        out.add(_Segment(s + 1, e - 1, MdToken.italic));
        out.add(_Segment(e - 1, e, MdToken.marker));
      } else if (m.namedGroup('math') != null) {
        out.add(_Segment(s, e, MdToken.math));
      } else if (m.namedGroup('foot') != null) {
        out.add(_Segment(s, e, MdToken.link));
      } else if (m.namedGroup('auto') != null) {
        out.add(_Segment(s, e, MdToken.url));
      } else if (m.namedGroup('html') != null) {
        out.add(_Segment(s, e, MdToken.html));
      }
      cursor = m.end;
    }
    plain(line.length);
  }

  static Map<MdToken, TextStyle> palette(ColorScheme scheme) {
    final dark = scheme.brightness == Brightness.dark;
    final muted = scheme.onSurfaceVariant.withValues(alpha: 0.75);
    final codeBg = dark ? const Color(0x33FFFFFF) : const Color(0x14000000);
    final green = dark ? const Color(0xFF98C379) : const Color(0xFF22863A);
    final orange = dark ? const Color(0xFFD19A66) : const Color(0xFFB45309);
    final purple = dark ? const Color(0xFFC678DD) : const Color(0xFF6F42C1);
    return {
      MdToken.plain: const TextStyle(),
      MdToken.marker: TextStyle(color: muted),
      MdToken.heading: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
      MdToken.headingMarker: TextStyle(
        color: scheme.primary.withValues(alpha: 0.6),
        fontWeight: FontWeight.w700,
      ),
      MdToken.bold: const TextStyle(fontWeight: FontWeight.w700),
      MdToken.italic: const TextStyle(fontStyle: FontStyle.italic),
      MdToken.strike: TextStyle(
        decoration: TextDecoration.lineThrough,
        color: muted,
      ),
      MdToken.code: TextStyle(color: orange, backgroundColor: codeBg),
      MdToken.codeBlock: TextStyle(color: green),
      MdToken.fence: TextStyle(color: muted),
      MdToken.link: TextStyle(color: scheme.primary),
      MdToken.url: TextStyle(color: muted, decoration: TextDecoration.underline),
      MdToken.quote: TextStyle(color: scheme.tertiary, fontWeight: FontWeight.w700),
      MdToken.listMarker: TextStyle(color: scheme.tertiary, fontWeight: FontWeight.w700),
      MdToken.taskDone: TextStyle(color: muted, decoration: TextDecoration.lineThrough),
      MdToken.rule: TextStyle(color: muted),
      MdToken.html: TextStyle(color: purple),
      MdToken.math: TextStyle(color: purple),
      MdToken.frontMatter: TextStyle(color: muted, fontStyle: FontStyle.italic),
      MdToken.table: TextStyle(color: muted),
      MdToken.highlight: TextStyle(
        backgroundColor: dark ? const Color(0x55B58900) : const Color(0x66FFE58F),
      ),
    };
  }

  ColorScheme? _scheme;
  Map<MdToken, TextStyle>? _palette;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!highlightEnabled || text.length > maxHighlightLength) {
      // 语法高亮关掉 / 文件太大时不跑分段扫描，但诊断波浪线仍然要显示。
      if (diagnostics.isEmpty) {
        return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
      }
      final scheme = Theme.of(context).colorScheme;
      final plain = super.buildTextSpan(context: context, style: style, withComposing: withComposing);
      // 退化路径只叠一层波浪线；输入法组合区自己补下划线，否则会丢组合区样式。
      return TextSpan(
        style: plain.style,
        children: _diagnosticOnlySpans(
          scheme,
          composing: withComposing && value.isComposingRangeValid ? value.composing : null,
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    if (!identical(_scheme, scheme)) {
      _scheme = scheme;
      _palette = palette(scheme);
    }
    final colors = _palette!;
    // 叠加层：查找命中（背景色）、输入法组合区（下划线）、诊断（波浪线），
    // 都保留下面的语法高亮样式。
    final overlays = <({int start, int end, TextStyle style})>[];
    final dark = scheme.brightness == Brightness.dark;
    for (var i = 0; i < searchMatches.length; i++) {
      final m = searchMatches[i];
      if (m.end <= m.start || m.end > text.length) continue;
      final active = i == activeMatch;
      overlays.add((
        start: m.start,
        end: m.end,
        style: TextStyle(
          backgroundColor: active
              ? (dark ? const Color(0xCCB26A00) : const Color(0xFFFF9632))
              : (dark ? const Color(0x668A6D00) : const Color(0x88FFE58F)),
        ),
      ));
    }
    overlays.addAll(_diagnosticOverlays(scheme));
    if (withComposing && value.isComposingRangeValid) {
      final c = value.composing;
      overlays.add((start: c.start, end: c.end, style: const TextStyle(decoration: TextDecoration.underline)));
    }
    overlays.sort((a, b) => a.start.compareTo(b.start));
    final children = <TextSpan>[];
    var o = 0;

    void emit(int start, int end, TextStyle? tokenStyle) {
      var s = start;
      while (s < end) {
        while (o < overlays.length && overlays[o].end <= s) {
          o++;
        }
        if (o >= overlays.length || overlays[o].start >= end) {
          children.add(TextSpan(text: text.substring(s, end), style: tokenStyle));
          return;
        }
        final ov = overlays[o];
        if (ov.start > s) {
          children.add(TextSpan(text: text.substring(s, ov.start), style: tokenStyle));
          s = ov.start;
        }
        final e = ov.end < end ? ov.end : end;
        children.add(TextSpan(
          text: text.substring(s, e),
          style: _mergeOverlay(tokenStyle, ov.style),
        ));
        s = e;
      }
    }

    var cursor = 0;
    for (final segment in _segments(text)) {
      if (segment.start < cursor) continue;
      emit(cursor, segment.start, null);
      emit(segment.start, segment.end, colors[segment.token]);
      cursor = segment.end;
    }
    emit(cursor, text.length, null);
    return TextSpan(style: style, children: children);
  }

  /// 语法样式 + 叠加层样式。叠加层只加装饰线时要与原有删除线等共存，
  /// 例如删除线（`~~x~~`）里的失效链接仍应同时显示删除线与波浪线。
  static TextStyle _mergeOverlay(TextStyle? tokenStyle, TextStyle overlay) {
    if (tokenStyle == null) return overlay;
    final merged = tokenStyle.merge(overlay);
    final base = tokenStyle.decoration;
    final extra = overlay.decoration;
    if (base == null || extra == null || base == extra) return merged;
    return merged.copyWith(decoration: TextDecoration.combine([base, extra]));
  }

  /// 每条诊断一条波浪线，区间与 Problems 面板里的条目完全一致。
  List<({int start, int end, TextStyle style})> _diagnosticOverlays(ColorScheme scheme) {
    if (diagnostics.isEmpty) return const [];
    final out = <({int start, int end, TextStyle style})>[];
    for (final finding in diagnostics) {
      if (finding.start < 0 || finding.end <= finding.start || finding.end > text.length) continue;
      out.add((
        start: finding.start,
        end: finding.end,
        style: TextStyle(
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.wavy,
          decorationColor: diagnosticColor(scheme, finding.severity),
          decorationThickness: diagnosticUnderlineThickness,
        ),
      ));
    }
    return out;
  }

  /// 诊断级别的颜色：错误红、警告橙、提示蓝。
  static Color diagnosticColor(ColorScheme scheme, MdDiagnosticSeverity severity) => switch (severity) {
        MdDiagnosticSeverity.error => scheme.error,
        MdDiagnosticSeverity.warning =>
          scheme.brightness == Brightness.dark ? const Color(0xFFE5C07B) : const Color(0xFFB45309),
        MdDiagnosticSeverity.info => scheme.tertiary,
      };

  /// 高亮关闭/超大文件时的退化路径：只重建诊断波浪线，其余交还给基类样式。
  List<TextSpan> _diagnosticOnlySpans(ColorScheme scheme, {TextRange? composing}) {
    final ranges = <({int start, int end, TextStyle style})>[..._diagnosticOverlays(scheme)];
    if (composing != null && composing.end > composing.start && composing.end <= text.length) {
      ranges.add((start: composing.start, end: composing.end, style: const TextStyle(decoration: TextDecoration.underline)));
    }
    if (ranges.isEmpty) return [TextSpan(text: text)];
    ranges.sort((a, b) => a.start.compareTo(b.start));
    final children = <TextSpan>[];
    var cursor = 0;
    for (final range in ranges) {
      if (range.start < cursor) continue;
      if (range.start > cursor) children.add(TextSpan(text: text.substring(cursor, range.start)));
      children.add(TextSpan(text: text.substring(range.start, range.end), style: range.style));
      cursor = range.end;
    }
    if (cursor < text.length) children.add(TextSpan(text: text.substring(cursor)));
    return children;
  }

  /// 查找命中的区间，按起点升序；[activeMatch] 为当前项。
  List<TextRange> searchMatches = const [];
  int activeMatch = -1;

  void setSearchMatches(List<TextRange> matches, int active) {
    searchMatches = matches;
    activeMatch = active;
    notifyListeners();
  }
}
