import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_commands.dart';

/// `|` 标记光标；`[` `]` 标记选区。
TextEditingValue v(String marked) {
  final caret = marked.indexOf('|');
  if (caret >= 0) {
    return TextEditingValue(
      text: marked.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: caret),
    );
  }
  final start = marked.indexOf('[');
  final end = marked.indexOf(']') - 1;
  return TextEditingValue(
    text: marked.replaceFirst('[', '').replaceFirst(']', ''),
    selection: TextSelection(baseOffset: start, extentOffset: end),
  );
}

String show(TextEditingValue value) {
  final s = value.selection;
  if (s.isCollapsed) return value.text.replaceRange(s.start, s.start, '|');
  return value.text.replaceRange(s.end, s.end, ']').replaceRange(s.start, s.start, '[');
}

void main() {
  group('行内包裹', () {
    test('选中文字加粗，再按一次取消', () {
      final bold = MarkdownCommands.wrap(v('a [bc] d'), '**');
      expect(show(bold), 'a **[bc]** d');
      expect(show(MarkdownCommands.wrap(bold, '**')), 'a [bc] d');
    });

    test('无选区时插入占位并选中', () {
      expect(show(MarkdownCommands.wrap(v('x|'), '`', placeholder: 'code')), 'x`[code]`');
    });

    test('斜体不会误删加粗的星号', () {
      final value = v('**[b]**');
      expect(show(MarkdownCommands.wrap(value, '*')), '***[b]***');
    });
  });

  group('行前缀', () {
    test('多行一起转无序列表，再转有序列表', () {
      final bullets = MarkdownCommands.toggleLinePrefix(v('[a\nb]'), LinePrefix.bullet);
      expect(bullets.text, '- a\n- b');
      final ordered = MarkdownCommands.toggleLinePrefix(bullets, LinePrefix.ordered);
      expect(ordered.text, '1. a\n2. b');
      final removed = MarkdownCommands.toggleLinePrefix(ordered, LinePrefix.ordered);
      expect(removed.text, 'a\nb');
    });

    test('任务列表与引用', () {
      expect(MarkdownCommands.toggleLinePrefix(v('todo|'), LinePrefix.task).text, '- [ ] todo');
      expect(MarkdownCommands.toggleLinePrefix(v('> q|'), LinePrefix.quote).text, 'q');
    });

    test('标题级别切换与取消', () {
      final h2 = MarkdownCommands.setHeading(v('Title|'), 2);
      expect(h2.text, '## Title');
      expect(MarkdownCommands.setHeading(h2, 3).text, '### Title');
      expect(MarkdownCommands.setHeading(MarkdownCommands.setHeading(h2, 3), 3).text, 'Title');
    });
  });

  group('回车续写', () {
    TextEditingValue enter(String marked) =>
        MarkdownCommands.continueBlock(v(marked)) ?? v(marked);

    test('无序列表续写', () => expect(show(enter('- a|')), '- a\n- |'));
    test('有序列表递增', () => expect(show(enter('9. a|')), '9. a\n10. |'));
    test('任务列表续写成未勾选', () => expect(show(enter('- [x] done|')), '- [x] done\n- [ ] |'));
    test('引用里的列表', () => expect(show(enter('> - a|')), '> - a\n> - |'));
    test('空列表项结束列表', () => expect(show(enter('- a\n- |')), '- a\n|'));
    test('引用续写与结束', () {
      expect(show(enter('> hi|')), '> hi\n> |');
      expect(show(enter('> hi\n> |')), '> hi\n|');
    });
    test('普通行交给默认换行', () => expect(MarkdownCommands.continueBlock(v('text|')), isNull));

    test('格式化器只处理单次回车', () {
      const formatter = MarkdownNewlineFormatter();
      final old = v('- a|');
      final typed = TextEditingValue(text: '- a\n', selection: const TextSelection.collapsed(offset: 4));
      expect(show(formatter.formatEditUpdate(old, typed)), '- a\n- |');
      final pasted = TextEditingValue(text: '- ab', selection: const TextSelection.collapsed(offset: 4));
      expect(formatter.formatEditUpdate(old, pasted), pasted);
    });
  });

  group('缩进', () {
    test('Tab 让列表项成为上一项的子项', () {
      expect(show(MarkdownCommands.indent(v('- a\n- b|'))), '- a\n  - b|');
      expect(show(MarkdownCommands.indent(v('1. a\n1. b|'))), '1. a\n   1. b|');
    });
    test('Shift+Tab 回到父级', () {
      expect(show(MarkdownCommands.indent(v('- a\n  - b|'), outdent: true)), '- a\n- b|');
    });
    test('普通文字 Tab 插入两个空格', () {
      expect(show(MarkdownCommands.indent(v('ab|'))), 'ab  |');
    });
  });

  group('表格', () {
    test('对齐表格（中文按双宽度）', () {
      final formatted = MarkdownCommands.formatTableText('|名称|b|\n|:-|-:|\n|长一点的名字|1|');
      expect(formatted, '| 名称         |   b |\n'
          '| :----------- | --: |\n'
          '| 长一点的名字 |   1 |');
    });

    test('插入表格生成合法表格', () {
      final table = MarkdownCommands.tableTemplate(2, 3);
      final lines = table.split('\n');
      expect(lines, hasLength(4));
      expect(MarkdownCommands.formatTableText(table), table);
    });

    test('光标在表格里时加行加列', () {
      final value = v('| a | b |\n| --- | --- |\n| 1 | 2 |');
      final inTable = value.copyWith(selection: const TextSelection.collapsed(offset: 2));
      final withRow = MarkdownCommands.tableAddRow(inTable)!;
      expect(withRow.text.split('\n'), hasLength(4));
      final withColumn = MarkdownCommands.tableAddColumn(inTable)!;
      expect(withColumn.text.split('\n').first, contains('列3'));
    });

    test('不在表格里返回 null', () {
      expect(MarkdownCommands.formatTable(v('text|')), isNull);
    });
  });

  group('块与行操作', () {
    test('代码块前后补空行，光标在块内', () {
      expect(show(MarkdownCommands.codeBlock(v('para|'))), 'para\n\n```\n|\n```\n');
    });
    test('行上移 / 下移 / 复制', () {
      expect(show(MarkdownCommands.moveLines(v('a\nb|'), up: true)), 'b|\na');
      expect(show(MarkdownCommands.moveLines(v('a|\nb'), up: false)), 'b\na|');
      expect(show(MarkdownCommands.duplicateLines(v('a|'))), 'a\na|');
    });
    test('链接包住选中文字并选中网址', () {
      expect(show(MarkdownCommands.link(v('[文字]'))), '[文字]([https://])');
    });
  });
}
