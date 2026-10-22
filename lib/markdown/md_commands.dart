import 'package:flutter/services.dart';

/// 行前缀类工具栏命令。
enum LinePrefix { quote, bullet, ordered, task }

/// 编辑器命令：全部是 `TextEditingValue -> TextEditingValue` 的纯函数，
/// 工具栏、快捷键和测试共用一套实现。
abstract final class MarkdownCommands {
  static final RegExp _listItem = RegExp(
    r'^(\s*)((?:>\s?)*)(\s*)(?:([-+*])|(\d{1,9})([.)]))([ \t]+)(\[[ xX]\][ \t]+)?',
  );
  static final RegExp _quoteOnly = RegExp(r'^(\s*(?:>[ \t]?)+)');
  static final RegExp _heading = RegExp(r'^(\s{0,3})(#{1,6})[ \t]+');
  static final RegExp _tableSeparator = RegExp(
    r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$',
  );

  // ---------------------------------------------------------------- helpers

  static TextSelection _selection(TextEditingValue value) {
    final s = value.selection;
    if (!s.isValid) return TextSelection.collapsed(offset: value.text.length);
    return TextSelection(baseOffset: s.start, extentOffset: s.end);
  }

  /// 覆盖 [from, to] 的整行范围；选区恰好停在下一行行首时不把那一行算进来。
  static ({int start, int end}) lineRange(String text, int from, int to) {
    var last = to;
    if (last > from && last > 0 && text.codeUnitAt(last - 1) == 0x0A) last--;
    final start = from == 0 ? 0 : text.lastIndexOf('\n', from - 1) + 1;
    var end = text.indexOf('\n', last);
    if (end < 0) end = text.length;
    return (start: start, end: end);
  }

  static TextEditingValue _value(String text, TextSelection selection) =>
      TextEditingValue(text: text, selection: selection);

  /// 用 [text] 替换选区，光标落在插入内容之后。
  static TextEditingValue insertText(TextEditingValue value, String text) {
    final s = _selection(value);
    final next = value.text.replaceRange(s.start, s.end, text);
    return _value(next, TextSelection.collapsed(offset: s.start + text.length));
  }

  // ------------------------------------------------------------ inline wrap

  /// 行内包裹（加粗、斜体、删除线、行内代码、高亮等），再次执行即取消。
  ///
  /// 没有选区时插入 [placeholder] 并选中它，方便直接输入。
  static TextEditingValue wrap(
    TextEditingValue value,
    String before, {
    String? after,
    String placeholder = '',
  }) {
    final close = after ?? before;
    final s = _selection(value);
    final text = value.text;
    final selected = text.substring(s.start, s.end);

    // 选区本身带着标记：去掉。
    if (selected.length >= before.length + close.length &&
        selected.startsWith(before) &&
        selected.endsWith(close)) {
      final inner = selected.substring(before.length, selected.length - close.length);
      return _value(
        text.replaceRange(s.start, s.end, inner),
        TextSelection(baseOffset: s.start, extentOffset: s.start + inner.length),
      );
    }
    // 标记在选区外侧：去掉。
    if (s.start >= before.length &&
        s.end + close.length <= text.length &&
        text.substring(s.start - before.length, s.start) == before &&
        text.substring(s.end, s.end + close.length) == close &&
        !_isLongerRun(text, s.start - before.length, s.end + close.length, before)) {
      final next = text.replaceRange(s.end, s.end + close.length, '').replaceRange(
            s.start - before.length,
            s.start,
            '',
          );
      final start = s.start - before.length;
      return _value(
        next,
        TextSelection(baseOffset: start, extentOffset: start + selected.length),
      );
    }
    final inner = selected.isEmpty ? placeholder : selected;
    final next = text.replaceRange(s.start, s.end, '$before$inner$close');
    final innerStart = s.start + before.length;
    return _value(
      next,
      TextSelection(baseOffset: innerStart, extentOffset: innerStart + inner.length),
    );
  }

  /// `*` 包裹时，外侧其实是 `**`（加粗）就不当成斜体去掉。
  static bool _isLongerRun(String text, int start, int end, String marker) {
    if (marker.length != 1) return false;
    final ch = marker.codeUnitAt(0);
    final beforeRun = start > 0 && text.codeUnitAt(start - 1) == ch;
    final afterRun = end < text.length && text.codeUnitAt(end) == ch;
    return beforeRun && afterRun;
  }

  // ---------------------------------------------------------- line prefixes

  static String _prefixFor(LinePrefix kind, int n) => switch (kind) {
        LinePrefix.quote => '> ',
        LinePrefix.bullet => '- ',
        LinePrefix.ordered => '$n. ',
        LinePrefix.task => '- [ ] ',
      };

  static bool _hasPrefix(String line, LinePrefix kind) {
    final trimmed = line.trimLeft();
    return switch (kind) {
      LinePrefix.quote => trimmed.startsWith('>'),
      LinePrefix.bullet =>
        RegExp(r'^[-+*][ \t]+(?!\[[ xX]\])').hasMatch(trimmed) ||
            RegExp(r'^[-+*]$').hasMatch(trimmed),
      LinePrefix.ordered => RegExp(r'^\d{1,9}[.)][ \t]+').hasMatch(trimmed),
      LinePrefix.task => RegExp(r'^([-+*]|\d{1,9}[.)])[ \t]+\[[ xX]\]').hasMatch(trimmed),
    };
  }

  static String _stripListMarker(String trimmed) => trimmed.replaceFirst(
        RegExp(r'^([-+*]|\d{1,9}[.)])[ \t]+(\[[ xX]\][ \t]+)?'),
        '',
      );

  /// 引用 / 无序 / 有序 / 任务列表：多行一起切换；列表类型之间互相转换。
  static TextEditingValue toggleLinePrefix(TextEditingValue value, LinePrefix kind) {
    final s = _selection(value);
    final text = value.text;
    final range = lineRange(text, s.start, s.end);
    final lines = text.substring(range.start, range.end).split('\n');
    final nonEmpty = lines.where((l) => l.trim().isNotEmpty);
    final remove = nonEmpty.isNotEmpty && nonEmpty.every((l) => _hasPrefix(l, kind));

    var n = 0;
    final out = <String>[];
    for (final line in lines) {
      if (line.trim().isEmpty && lines.length > 1) {
        out.add(line);
        continue;
      }
      final indent = line.substring(0, line.length - line.trimLeft().length);
      final trimmed = line.trimLeft();
      if (remove) {
        out.add(kind == LinePrefix.quote
            ? indent + trimmed.replaceFirst(RegExp(r'^>[ \t]?'), '')
            : indent + _stripListMarker(trimmed));
      } else {
        n++;
        final body = kind == LinePrefix.quote ? trimmed : _stripListMarker(trimmed);
        out.add(indent + _prefixFor(kind, n) + body);
      }
    }
    final replaced = out.join('\n');
    final next = text.replaceRange(range.start, range.end, replaced);
    if (s.isCollapsed && lines.length == 1) {
      final delta = replaced.length - (range.end - range.start);
      final caret = (s.start + delta).clamp(range.start, range.start + replaced.length);
      return _value(next, TextSelection.collapsed(offset: caret));
    }
    return _value(
      next,
      TextSelection(baseOffset: range.start, extentOffset: range.start + replaced.length),
    );
  }

  /// 设置标题级别；与当前级别相同则取消，[level] 为 0 表示变回正文。
  static TextEditingValue setHeading(TextEditingValue value, int level) {
    final s = _selection(value);
    final text = value.text;
    final range = lineRange(text, s.start, s.end);
    final lines = text.substring(range.start, range.end).split('\n');
    final out = <String>[];
    for (final line in lines) {
      final match = _heading.firstMatch(line);
      final current = match?.group(2)!.length ?? 0;
      final body = match == null ? line.trimLeft() : line.substring(match.end);
      if (level == 0 || current == level) {
        out.add(body);
      } else {
        out.add('${'#' * level} $body');
      }
    }
    final replaced = out.join('\n');
    final next = text.replaceRange(range.start, range.end, replaced);
    if (s.isCollapsed && lines.length == 1) {
      return _value(next, TextSelection.collapsed(offset: range.start + replaced.length));
    }
    return _value(
      next,
      TextSelection(baseOffset: range.start, extentOffset: range.start + replaced.length),
    );
  }

  /// 当前行的标题级别（0 表示正文）。
  static int headingLevelAt(TextEditingValue value) {
    final s = _selection(value);
    final range = lineRange(value.text, s.start, s.start);
    final match = _heading.firstMatch(value.text.substring(range.start, range.end));
    return match?.group(2)!.length ?? 0;
  }

  // ------------------------------------------------------------------ blocks

  /// 把 [block] 作为独立块插入：前后自动补空行。
  ///
  /// [caretInBlock] 为块内光标位置（相对 [block] 起点）；为 null 时光标放到块后。
  static TextEditingValue insertBlock(
    TextEditingValue value,
    String block, {
    int? caretInBlock,
    int? selectLength,
  }) {
    final s = _selection(value);
    final text = value.text;
    final beforeText = text.substring(0, s.start);
    final afterText = text.substring(s.end);
    var lead = '';
    if (beforeText.isNotEmpty && !beforeText.endsWith('\n\n')) {
      lead = beforeText.endsWith('\n') ? '\n' : '\n\n';
    }
    var trail = '';
    if (afterText.isEmpty) {
      trail = '\n';
    } else if (!afterText.startsWith('\n\n')) {
      trail = afterText.startsWith('\n') ? '\n' : '\n\n';
    }
    final inserted = '$lead$block$trail';
    final next = text.replaceRange(s.start, s.end, inserted);
    final blockStart = s.start + lead.length;
    if (caretInBlock != null) {
      final base = blockStart + caretInBlock;
      return _value(
        next,
        TextSelection(baseOffset: base, extentOffset: base + (selectLength ?? 0)),
      );
    }
    return _value(next, TextSelection.collapsed(offset: s.start + inserted.length));
  }

  /// 围栏代码块：有选区时包住选中的行，否则插入空代码块并把光标放进去。
  static TextEditingValue codeBlock(TextEditingValue value, {String language = ''}) {
    final s = _selection(value);
    final text = value.text;
    if (!s.isCollapsed) {
      final range = lineRange(text, s.start, s.end);
      final body = text.substring(range.start, range.end);
      final wrapped = '```$language\n$body\n```';
      final next = text.replaceRange(range.start, range.end, wrapped);
      return _value(
        next,
        TextSelection.collapsed(offset: range.start + 3 + language.length),
      );
    }
    final block = '```$language\n\n```';
    return insertBlock(value, block, caretInBlock: 4 + language.length);
  }

  static TextEditingValue horizontalRule(TextEditingValue value) =>
      insertBlock(value, '---');

  static TextEditingValue mathBlock(TextEditingValue value) {
    final s = _selection(value);
    final selected = value.text.substring(s.start, s.end);
    final body = selected.isEmpty ? 'E = mc^2' : selected;
    return insertBlock(value, '\$\$\n$body\n\$\$', caretInBlock: 3, selectLength: body.length);
  }

  /// 链接：选中文字变成链接文字，并选中 URL 占位让用户直接粘贴。
  static TextEditingValue link(
    TextEditingValue value, {
    String url = 'https://',
    String placeholder = '链接文字',
    bool image = false,
  }) {
    final s = _selection(value);
    final text = value.text;
    final selected = text.substring(s.start, s.end);
    final label = selected.isEmpty ? placeholder : selected;
    final bang = image ? '!' : '';
    final inserted = '$bang[$label]($url)';
    final next = text.replaceRange(s.start, s.end, inserted);
    if (selected.isEmpty) {
      final start = s.start + bang.length + 1;
      return _value(next, TextSelection(baseOffset: start, extentOffset: start + label.length));
    }
    final urlStart = s.start + bang.length + label.length + 3;
    return _value(next, TextSelection(baseOffset: urlStart, extentOffset: urlStart + url.length));
  }

  /// 生成 [rows] 行（不含表头）[columns] 列的空表格。
  static String tableTemplate(int rows, int columns) {
    final header = [for (var c = 1; c <= columns; c++) '列$c'];
    final buffer = StringBuffer()
      ..writeln('| ${header.join(' | ')} |')
      ..writeln('|${List.filled(columns, ' --- ').join('|')}|');
    for (var r = 0; r < rows; r++) {
      buffer.writeln('|${List.filled(columns, '     ').join('|')}|');
    }
    return formatTableText(buffer.toString().trimRight()) ?? buffer.toString().trimRight();
  }

  static TextEditingValue insertTable(TextEditingValue value, int rows, int columns) {
    final table = tableTemplate(rows, columns);
    // 选中第一个表头单元格，方便直接改列名。
    return insertBlock(value, table, caretInBlock: 2, selectLength: 2);
  }

  // ---------------------------------------------------------- smart editing

  /// 在列表 / 引用 / 缩进行里回车时自动续写前缀；
  /// 在空列表项上回车则结束列表。普通行返回 null（交给默认换行）。
  static TextEditingValue? continueBlock(TextEditingValue value) {
    final s = _selection(value);
    final text = value.text;
    final lineStart = s.start == 0 ? 0 : text.lastIndexOf('\n', s.start - 1) + 1;
    var lineEnd = text.indexOf('\n', s.end);
    if (lineEnd < 0) lineEnd = text.length;
    final head = text.substring(lineStart, s.start);
    final tail = text.substring(s.end, lineEnd);

    final item = _listItem.firstMatch(head);
    if (item != null) {
      final content = head.substring(item.end);
      final quote = '${item.group(1)}${item.group(2)}${item.group(3)}';
      if (content.trim().isEmpty && tail.trim().isEmpty) {
        // 空列表项：去掉标记，结束列表。
        final next = text.replaceRange(lineStart, lineEnd, quote.trimRight());
        return _value(
          next,
          TextSelection.collapsed(offset: lineStart + quote.trimRight().length),
        );
      }
      final bullet = item.group(4);
      final number = item.group(5);
      final marker = bullet ?? '${int.parse(number!) + 1}${item.group(6)}';
      final task = item.group(8) != null ? '[ ] ' : '';
      final prefix = '\n$quote$marker${item.group(7)}$task';
      final next = text.replaceRange(s.start, s.end, prefix);
      return _value(next, TextSelection.collapsed(offset: s.start + prefix.length));
    }

    final quote = _quoteOnly.firstMatch(head);
    if (quote != null) {
      final prefix = quote.group(1)!;
      if (head.substring(prefix.length).trim().isEmpty && tail.trim().isEmpty) {
        final next = text.replaceRange(lineStart, lineEnd, '');
        return _value(next, TextSelection.collapsed(offset: lineStart));
      }
      final inserted = '\n${prefix.endsWith(' ') ? prefix : '$prefix '}';
      final next = text.replaceRange(s.start, s.end, inserted);
      return _value(next, TextSelection.collapsed(offset: s.start + inserted.length));
    }

    final indent = RegExp(r'^[ \t]+').firstMatch(head)?.group(0);
    if (indent != null && head.trim().isNotEmpty) {
      final inserted = '\n$indent';
      final next = text.replaceRange(s.start, s.end, inserted);
      return _value(next, TextSelection.collapsed(offset: s.start + inserted.length));
    }
    return null;
  }

  static int _indentOf(String line) => line.length - line.trimLeft().length;

  /// Tab / Shift+Tab：列表项按父级内容列缩进，普通光标位置插入两个空格。
  static TextEditingValue indent(TextEditingValue value, {bool outdent = false}) {
    final s = _selection(value);
    final text = value.text;
    final range = lineRange(text, s.start, s.end);
    final firstLine = text.substring(range.start, range.end).split('\n');
    final isList = _listItem.hasMatch(firstLine.first);
    if (!outdent && s.isCollapsed && firstLine.length == 1 && !isList) {
      return insertText(value, '  ');
    }

    final previous = range.start == 0
        ? <String>[]
        : text.substring(0, range.start - 1).split('\n');
    final out = <String>[];
    for (final line in firstLine) {
      if (line.trim().isEmpty) {
        out.add(line);
        continue;
      }
      final current = _indentOf(line);
      var target = outdent ? (current - 2).clamp(0, current) : current + 2;
      for (var i = previous.length - 1; i >= 0; i--) {
        final prev = previous[i];
        if (prev.trim().isEmpty) continue;
        final match = _listItem.firstMatch(prev);
        final prevIndent = _indentOf(prev);
        if (outdent) {
          if (match != null && prevIndent < current) {
            target = prevIndent;
            break;
          }
          if (prevIndent < current && match == null) break;
        } else {
          if (match != null) {
            if (prevIndent > current) {
              // 上一项嵌套得更深：缩进到与它平级。
              target = prevIndent;
            } else {
              // 缩进到上一项的内容列，成为它的子项（`1. ` 要 3 格，`- ` 要 2 格）。
              final content = match.end - (match.group(8)?.length ?? 0);
              if (current < content) target = content;
            }
          }
          break;
        }
      }
      out.add(' ' * target + line.trimLeft());
    }
    final replaced = out.join('\n');
    final next = text.replaceRange(range.start, range.end, replaced);
    final delta = replaced.length - (range.end - range.start);
    if (s.isCollapsed && firstLine.length == 1) {
      final caret = (s.start + delta).clamp(range.start, range.start + replaced.length);
      return _value(next, TextSelection.collapsed(offset: caret));
    }
    return _value(
      next,
      TextSelection(baseOffset: range.start, extentOffset: range.start + replaced.length),
    );
  }

  /// Alt+↑ / Alt+↓：整行上移 / 下移。
  static TextEditingValue moveLines(TextEditingValue value, {required bool up}) {
    final s = _selection(value);
    final text = value.text;
    final range = lineRange(text, s.start, s.end);
    if (up && range.start == 0) return value;
    if (!up && range.end >= text.length) return value;
    final block = text.substring(range.start, range.end);
    if (up) {
      final prevStart = range.start == 1 ? 0 : text.lastIndexOf('\n', range.start - 2) + 1;
      final prev = text.substring(prevStart, range.start - 1);
      final next = text.replaceRange(prevStart, range.end, '$block\n$prev');
      final shift = prev.length + 1;
      return _value(
        next,
        TextSelection(baseOffset: s.baseOffset - shift, extentOffset: s.extentOffset - shift),
      );
    }
    var nextEnd = text.indexOf('\n', range.end + 1);
    if (nextEnd < 0) nextEnd = text.length;
    final following = text.substring(range.end + 1, nextEnd);
    final next = text.replaceRange(range.start, nextEnd, '$following\n$block');
    final shift = following.length + 1;
    return _value(
      next,
      TextSelection(baseOffset: s.baseOffset + shift, extentOffset: s.extentOffset + shift),
    );
  }

  /// Ctrl+Shift+D：复制当前行（或选中的行）到下方。
  static TextEditingValue duplicateLines(TextEditingValue value) {
    final s = _selection(value);
    final text = value.text;
    final range = lineRange(text, s.start, s.end);
    final block = text.substring(range.start, range.end);
    final next = text.replaceRange(range.end, range.end, '\n$block');
    final shift = block.length + 1;
    return _value(
      next,
      TextSelection(baseOffset: s.baseOffset + shift, extentOffset: s.extentOffset + shift),
    );
  }

  // ------------------------------------------------------------------ tables

  /// 显示宽度：中日韩全角字符按 2 计，表格对齐时用。
  static int displayWidth(String text) {
    var width = 0;
    for (final rune in text.runes) {
      if ((rune >= 0x1100 && rune <= 0x115F) ||
          (rune >= 0x2E80 && rune <= 0xA4CF) ||
          (rune >= 0xAC00 && rune <= 0xD7A3) ||
          (rune >= 0xF900 && rune <= 0xFAFF) ||
          (rune >= 0xFE30 && rune <= 0xFE4F) ||
          (rune >= 0xFF00 && rune <= 0xFF60) ||
          (rune >= 0xFFE0 && rune <= 0xFFE6) ||
          rune >= 0x1F300) {
        width += 2;
      } else {
        width += 1;
      }
    }
    return width;
  }

  static List<String> _cells(String row) {
    var body = row.trim();
    if (body.startsWith('|')) body = body.substring(1);
    if (body.endsWith('|') && !body.endsWith(r'\|')) {
      body = body.substring(0, body.length - 1);
    }
    final cells = <String>[];
    final buffer = StringBuffer();
    var inCode = false;
    for (var i = 0; i < body.length; i++) {
      final ch = body[i];
      if (ch == '\\' && i + 1 < body.length && body[i + 1] == '|') {
        buffer.write(r'\|');
        i++;
        continue;
      }
      if (ch == '`') inCode = !inCode;
      if (ch == '|' && !inCode) {
        cells.add(buffer.toString().trim());
        buffer.clear();
        continue;
      }
      buffer.write(ch);
    }
    cells.add(buffer.toString().trim());
    return cells;
  }

  /// 对齐一段表格文本；不是合法表格时返回 null。
  static String? formatTableText(String table) {
    final rows = table.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (rows.length < 2 || !_tableSeparator.hasMatch(rows[1])) return null;
    final grid = [for (final row in rows) _cells(row)];
    final columns = grid.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    for (final row in grid) {
      while (row.length < columns) {
        row.add('');
      }
    }
    final aligns = [
      for (final cell in grid[1])
        cell.startsWith(':') && cell.endsWith(':')
            ? 'c'
            : cell.endsWith(':')
                ? 'r'
                : cell.startsWith(':')
                    ? 'l'
                    : '',
    ];
    while (aligns.length < columns) {
      aligns.add('');
    }
    final widths = List<int>.filled(columns, 3);
    for (var r = 0; r < grid.length; r++) {
      if (r == 1) continue;
      for (var c = 0; c < columns; c++) {
        final w = displayWidth(grid[r][c]);
        if (w > widths[c]) widths[c] = w;
      }
    }
    String pad(String cell, int width, String align) {
      final gap = width - displayWidth(cell);
      if (gap <= 0) return cell;
      return switch (align) {
        'r' => '${' ' * gap}$cell',
        'c' => '${' ' * (gap ~/ 2)}$cell${' ' * (gap - gap ~/ 2)}',
        _ => '$cell${' ' * gap}',
      };
    }

    final out = <String>[];
    for (var r = 0; r < grid.length; r++) {
      if (r == 1) {
        final seps = [
          for (var c = 0; c < columns; c++)
            switch (aligns[c]) {
              'l' => ':${'-' * (widths[c] - 1)}',
              'r' => '${'-' * (widths[c] - 1)}:',
              'c' => ':${'-' * (widths[c] - 2)}:',
              _ => '-' * widths[c],
            },
        ];
        out.add('| ${seps.join(' | ')} |');
        continue;
      }
      final cells = [for (var c = 0; c < columns; c++) pad(grid[r][c], widths[c], aligns[c])];
      out.add('| ${cells.join(' | ')} |');
    }
    return out.join('\n');
  }

  /// 光标所在的表格行范围；不在表格里返回 null。
  static ({int start, int end, int firstLine, int cursorLine})? _tableAt(TextEditingValue value) {
    final s = _selection(value);
    final lines = value.text.split('\n');
    var offset = 0;
    var cursorLine = 0;
    for (var i = 0; i < lines.length; i++) {
      if (s.start <= offset + lines[i].length) {
        cursorLine = i;
        break;
      }
      offset += lines[i].length + 1;
    }
    bool isRow(int i) => i >= 0 && i < lines.length && lines[i].contains('|') && lines[i].trim().isNotEmpty;
    if (!isRow(cursorLine)) return null;
    var first = cursorLine;
    while (isRow(first - 1)) {
      first--;
    }
    var last = cursorLine;
    while (isRow(last + 1)) {
      last++;
    }
    if (last - first < 1 || !_tableSeparator.hasMatch(lines[first + 1])) return null;
    var start = 0;
    for (var i = 0; i < first; i++) {
      start += lines[i].length + 1;
    }
    var end = start;
    for (var i = first; i <= last; i++) {
      end += lines[i].length + (i == last ? 0 : 1);
    }
    return (start: start, end: end, firstLine: first, cursorLine: cursorLine);
  }

  static TextEditingValue _replaceTable(
    TextEditingValue value,
    ({int start, int end, int firstLine, int cursorLine}) table,
    String formatted,
    int caretRow,
  ) {
    final next = value.text.replaceRange(table.start, table.end, formatted);
    final rows = formatted.split('\n');
    var caret = table.start;
    for (var i = 0; i < caretRow && i < rows.length; i++) {
      caret += rows[i].length + 1;
    }
    return _value(next, TextSelection.collapsed(offset: (caret + 2).clamp(0, next.length)));
  }

  /// 对齐光标所在的表格；不在表格里时返回 null。
  static TextEditingValue? formatTable(TextEditingValue value) {
    final table = _tableAt(value);
    if (table == null) return null;
    final formatted = formatTableText(value.text.substring(table.start, table.end));
    if (formatted == null) return null;
    return _replaceTable(value, table, formatted, table.cursorLine - table.firstLine);
  }

  /// 在光标所在行下方插入一个空行（在表头上时插到分隔行下方）。
  static TextEditingValue? tableAddRow(TextEditingValue value) {
    final table = _tableAt(value);
    if (table == null) return null;
    final rows = value.text.substring(table.start, table.end).split('\n');
    final columns = _cells(rows.first).length;
    var at = table.cursorLine - table.firstLine;
    if (at < 1) at = 1;
    rows.insert(at + 1, '|${List.filled(columns, '  ').join('|')}|');
    final formatted = formatTableText(rows.join('\n'))!;
    return _replaceTable(value, table, formatted, at + 1);
  }

  /// 在表格末尾追加一列。
  static TextEditingValue? tableAddColumn(TextEditingValue value) {
    final table = _tableAt(value);
    if (table == null) return null;
    final rows = value.text.substring(table.start, table.end).split('\n');
    final columns = _cells(rows.first).length;
    final out = <String>[];
    for (var i = 0; i < rows.length; i++) {
      final cells = _cells(rows[i]);
      cells.add(i == 0 ? '列${columns + 1}' : i == 1 ? '---' : '');
      out.add('| ${cells.join(' | ')} |');
    }
    final formatted = formatTableText(out.join('\n'))!;
    return _replaceTable(value, table, formatted, table.cursorLine - table.firstLine);
  }
}

/// 把「插入单个换行」识别出来交给 [MarkdownCommands.continueBlock]。
///
/// 输入法组合输入期间不介入，避免打断中文候选。
class MarkdownNewlineFormatter extends TextInputFormatter {
  const MarkdownNewlineFormatter({this.enabled = true});

  final bool enabled;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!enabled) return newValue;
    if (oldValue.composing.isValid && !oldValue.composing.isCollapsed) return newValue;
    final s = oldValue.selection;
    if (!s.isValid) return newValue;
    final expected = oldValue.text.replaceRange(s.start, s.end, '\n');
    if (newValue.text != expected ||
        !newValue.selection.isCollapsed ||
        newValue.selection.baseOffset != s.start + 1) {
      return newValue;
    }
    return MarkdownCommands.continueBlock(oldValue) ?? newValue;
  }
}
