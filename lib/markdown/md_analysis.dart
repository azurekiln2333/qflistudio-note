/// Markdown 源码层面的纯函数分析：大纲、统计、Front Matter、任务列表。
///
/// 这里只做逐行扫描，不依赖解析器，所以编辑器每次按键都能调用。
library;

/// 大纲里的一个标题。
class OutlineEntry {
  const OutlineEntry({
    required this.level,
    required this.title,
    required this.line,
    required this.offset,
    required this.index,
  });

  /// 1 - 6。
  final int level;
  final String title;

  /// 0 起的行号。
  final int line;

  /// 标题行在源码中的字符偏移。
  final int offset;

  /// 顶层标题的出现序号。与预览里顶层标题的渲染顺序一一对应，
  /// 用来在不依赖 slug 的情况下把大纲跳转映射到预览位置。
  final int index;
}

/// 字数统计。中文按字计，拉丁文按词计，与 Typora / 语雀的口径一致。
class DocumentStats {
  const DocumentStats({
    required this.characters,
    required this.charactersNoSpaces,
    required this.words,
    required this.cjkCharacters,
    required this.latinWords,
    required this.lines,
    required this.paragraphs,
  });

  final int characters;
  final int charactersNoSpaces;
  final int words;
  final int cjkCharacters;
  final int latinWords;
  final int lines;
  final int paragraphs;

  /// 阅读时长（分钟，至少 1）：中文 400 字/分钟，英文 200 词/分钟。
  int get readingMinutes {
    final minutes = cjkCharacters / 400 + latinWords / 200;
    return minutes < 1 ? 1 : minutes.ceil();
  }
}

/// 文件开头的 YAML Front Matter。
class FrontMatter {
  const FrontMatter({
    required this.raw,
    required this.entries,
    required this.endOffset,
  });

  /// 两条 `---` 之间的原文。
  final String raw;

  /// 简单的 `key: value` 键值对（嵌套结构按原文保留在 [raw] 里）。
  final Map<String, String> entries;

  /// Front Matter 结束后正文开始的偏移。
  final int endOffset;
}

abstract final class MarkdownAnalysis {
  static final RegExp _fence = RegExp(r'^\s{0,3}(`{3,}|~{3,})');
  static final RegExp _atxHeading = RegExp(r'^ {0,3}(#{1,6})(?:[ \t]+(.*?))?[ \t]*#*[ \t]*$');
  static final RegExp _setextH1 = RegExp(r'^ {0,3}=+[ \t]*$');
  static final RegExp _setextH2 = RegExp(r'^ {0,3}-+[ \t]*$');
  static final RegExp _task = RegExp(r'^((?:\s*>)*\s*(?:[-+*]|\d{1,9}[.)])\s+\[)([ xX])(\])');
  static final RegExp _cjk = RegExp(
    r'[぀-ヿ㐀-䶿一-鿿豈-﫿가-힯]',
  );
  static final RegExp _slugChar = RegExp(r'[\p{L}\p{N}\p{M}]', unicode: true);
  static final RegExp _latinWord = RegExp(r"[A-Za-z0-9À-ɏ]+(?:['’][A-Za-z]+)*");

  /// 按行切分，同时给出每行起始偏移。
  static List<({String text, int offset})> lines(String source) {
    final result = <({String text, int offset})>[];
    var start = 0;
    while (true) {
      final end = source.indexOf('\n', start);
      if (end < 0) {
        result.add((text: _stripCr(source.substring(start)), offset: start));
        return result;
      }
      result.add((text: _stripCr(source.substring(start, end)), offset: start));
      start = end + 1;
    }
  }

  static String _stripCr(String line) =>
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line;

  /// 解析文件开头的 Front Matter；没有时返回 null。
  static FrontMatter? frontMatter(String source) {
    final text = source.startsWith('﻿') ? source.substring(1) : source;
    final bom = source.length - text.length;
    if (!text.startsWith('---')) return null;
    final all = lines(text);
    if (all.isEmpty || all.first.text.trim() != '---') return null;
    for (var i = 1; i < all.length; i++) {
      final line = all[i].text.trim();
      if (line == '---' || line == '...') {
        final bodyStart = all[1].offset;
        final raw = i == 1 ? '' : text.substring(bodyStart, all[i].offset - 1);
        final entries = <String, String>{};
        for (final entry in lines(raw)) {
          final match = RegExp(r'^([A-Za-z0-9_\-一-鿿]+)\s*:\s*(.*)$').firstMatch(entry.text);
          if (match == null) continue;
          var value = match.group(2)!.trim();
          if (value.length >= 2 &&
              ((value.startsWith('"') && value.endsWith('"')) ||
                  (value.startsWith("'") && value.endsWith("'")))) {
            value = value.substring(1, value.length - 1);
          }
          entries[match.group(1)!] = value;
        }
        final endLine = all[i];
        final end = endLine.offset + endLine.text.length;
        final endOffset = end < text.length ? end + 1 : end;
        return FrontMatter(raw: raw, entries: entries, endOffset: endOffset + bom);
      }
    }
    return null;
  }

  /// 去掉 Front Matter 后的正文（预览渲染用）。
  static String body(String source) {
    final fm = frontMatter(source);
    return fm == null ? source : source.substring(fm.endOffset);
  }

  /// 每行是否位于围栏代码块内（含围栏行本身）。
  static List<bool> codeMask(List<({String text, int offset})> all, {int startLine = 0}) {
    final mask = List<bool>.filled(all.length, false);
    String? fence;
    for (var i = startLine; i < all.length; i++) {
      final line = all[i].text;
      final match = _fence.firstMatch(line);
      if (fence == null) {
        if (match != null) {
          fence = match.group(1)!;
          mask[i] = true;
        }
      } else {
        mask[i] = true;
        if (match != null &&
            match.group(1)![0] == fence[0] &&
            match.group(1)!.length >= fence.length &&
            line.trim() == match.group(1)) {
          fence = null;
        }
      }
    }
    return mask;
  }

  static int _bodyStartLine(String source, List<({String text, int offset})> all) {
    final fm = frontMatter(source);
    if (fm == null) return 0;
    for (var i = 0; i < all.length; i++) {
      if (all[i].offset >= fm.endOffset) return i;
    }
    return all.length;
  }

  /// 顶层标题大纲（ATX `#` 与 Setext `===` / `---` 两种写法）。
  ///
  /// 只收录不在引用/列表里的标题：预览同样只给顶层标题建锚点，两边序号才能对齐。
  static List<OutlineEntry> outline(String source) {
    final all = lines(source);
    final start = _bodyStartLine(source, all);
    final mask = codeMask(all, startLine: start);
    final result = <OutlineEntry>[];
    var previousBlank = true;
    for (var i = start; i < all.length; i++) {
      final line = all[i].text;
      if (mask[i]) {
        previousBlank = false;
        continue;
      }
      final atx = _atxHeading.firstMatch(line);
      if (atx != null) {
        result.add(OutlineEntry(
          level: atx.group(1)!.length,
          title: plainInline(atx.group(2) ?? ''),
          line: i,
          offset: all[i].offset,
          index: result.length,
        ));
        previousBlank = false;
        continue;
      }
      if (i > start && !previousBlank && !mask[i - 1]) {
        final prev = all[i - 1].text;
        final isH1 = _setextH1.hasMatch(line);
        final isH2 = !isH1 && _setextH2.hasMatch(line) && line.trim().length >= 2;
        if ((isH1 || isH2) && _canBeSetextContent(prev)) {
          result.add(OutlineEntry(
            level: isH1 ? 1 : 2,
            title: plainInline(prev.trim()),
            line: i - 1,
            offset: all[i - 1].offset,
            index: result.length,
          ));
          previousBlank = false;
          continue;
        }
      }
      previousBlank = line.trim().isEmpty;
    }
    return result;
  }

  static bool _canBeSetextContent(String line) {
    final trimmed = line.trimLeft();
    if (trimmed.isEmpty) return false;
    if (line.length - trimmed.length >= 4) return false;
    if (RegExp(r'^([-+*]|\d{1,9}[.)])\s').hasMatch(trimmed)) return false;
    if (trimmed.startsWith('>') || trimmed.startsWith('#') || trimmed.startsWith('|')) {
      return false;
    }
    return true;
  }

  /// 把行内标记剥成纯文本（大纲标题、导出目录用）。
  static String plainInline(String text) {
    var out = text;
    out = out.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!);
    out = out.replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1)!);
    out = out.replaceAllMapped(RegExp(r'\[([^\]]*)\]\[[^\]]*\]'), (m) => m.group(1)!);
    out = out.replaceAllMapped(RegExp(r'`([^`]*)`'), (m) => m.group(1)!);
    out = out.replaceAll(RegExp(r'(\*\*|__|~~|\*|_)'), '');
    out = out.replaceAll(RegExp(r'<[^>]+>'), '');
    return out.trim();
  }

  /// GitHub 风格的锚点 slug：小写、去标点、空白转 `-`。
  static String slugify(String text) {
    final lower = text.trim().toLowerCase();
    final buffer = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      if (ch == ' ' || ch == '\t') {
        buffer.write('-');
      } else if (ch == '-' || ch == '_') {
        buffer.write(ch);
      } else if (_slugChar.hasMatch(ch)) {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// 统计字数。围栏代码块照常计入字符，但不计入字数与阅读时长。
  static DocumentStats stats(String source) {
    final all = lines(source);
    final mask = codeMask(all);
    var cjk = 0;
    var latin = 0;
    var paragraphs = 0;
    var inParagraph = false;
    for (var i = 0; i < all.length; i++) {
      final line = all[i].text;
      if (line.trim().isEmpty) {
        inParagraph = false;
        continue;
      }
      if (!inParagraph) {
        paragraphs++;
        inParagraph = true;
      }
      if (mask[i]) continue;
      cjk += _cjk.allMatches(line).length;
      latin += _latinWord.allMatches(line.replaceAll(_cjk, ' ')).length;
    }
    final noSpaces = source.replaceAll(RegExp(r'\s'), '').length;
    return DocumentStats(
      characters: source.length,
      charactersNoSpaces: noSpaces,
      words: cjk + latin,
      cjkCharacters: cjk,
      latinWords: latin,
      lines: source.isEmpty ? 0 : all.length,
      paragraphs: paragraphs,
    );
  }

  /// 源码里全部任务项（`- [ ]` / `1. [x]`）复选框的字符偏移，按出现顺序。
  ///
  /// 预览里第 n 个复选框对应这里第 n 项，勾选时直接改这个偏移处的字符。
  static List<int> taskOffsets(String source) {
    final all = lines(source);
    final start = _bodyStartLine(source, all);
    final mask = codeMask(all, startLine: start);
    final result = <int>[];
    for (var i = start; i < all.length; i++) {
      if (mask[i]) continue;
      final match = _task.firstMatch(all[i].text);
      if (match == null) continue;
      result.add(all[i].offset + match.group(1)!.length);
    }
    return result;
  }

  /// 切换第 [index] 个任务项的勾选状态；越界时原样返回。
  static String toggleTask(String source, int index, bool checked) {
    final offsets = taskOffsets(source);
    if (index < 0 || index >= offsets.length) return source;
    final at = offsets[index];
    return source.replaceRange(at, at + 1, checked ? 'x' : ' ');
  }

  /// 偏移所在的 0 起行号。
  static int lineOfOffset(String source, int offset) {
    var line = 0;
    final end = offset.clamp(0, source.length);
    for (var i = 0; i < end; i++) {
      if (source.codeUnitAt(i) == 0x0A) line++;
    }
    return line;
  }
}
