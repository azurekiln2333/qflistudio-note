import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_highlight_controller.dart';

/// 编辑器高亮的缩进代码回归。
///
/// 目标：顶层缩进且形如列表项的文本按代码块高亮。
/// 同时不误伤列表续行、规范列表、引用内容与段落续行。
/// 子列表退回时保留父列表上下文，不得重判为顶层代码。
/// 段落未结束时缩进行不算代码。标题、围栏与 Front Matter 之后照常。
/// 段落续行里的缩进列表符号与四列引用符号都按段落文字处理。
/// 引用标记的上限相对列表项正文缩进计算。
/// 视觉列与源串下标分开换算。
void main() {
  late Color codeBlock;
  late Color listMarker;
  late Color quote;

  Future<TextSpan> spanFor(WidgetTester tester, String source) async {
    final controller = MarkdownHighlightController(text: source);
    addTearDown(controller.dispose);
    late TextSpan span;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        final colors = MarkdownHighlightController.palette(scheme);
        codeBlock = colors[MdToken.codeBlock]!.color!;
        listMarker = colors[MdToken.listMarker]!.color!;
        quote = colors[MdToken.quote]!.color!;
        span = controller.buildTextSpan(
          context: context,
          style: const TextStyle(fontSize: 14),
          withComposing: false,
        );
        return const SizedBox();
      }),
    ));
    return span;
  }

  List<TextSpan> flatten(TextSpan span) => [
        for (final child in span.children ?? const <InlineSpan>[])
          if (child is TextSpan) child,
      ];

  String colored(List<TextSpan> children, Color color) => children
      .where((c) => c.style?.color == color)
      .map((c) => c.text ?? '')
      .join();

  testWidgets('顶层缩进且形如列表的行按代码块高亮', (tester) async {
    const source = '\n    - 不是列表\n    * 仍是代码\n    1. 也是代码\n';
    final children = flatten(await spanFor(tester, source));
    // 原文完整保留，覆盖层不吞字。
    expect(children.map((c) => c.text).join(), source);
    final code = colored(children, codeBlock);
    expect(code, contains('- 不是列表'));
    expect(code, contains('* 仍是代码'));
    expect(code, contains('1. 也是代码'));
    // 这些行不是列表项，不能带列表标记颜色。
    expect(colored(children, listMarker), isNot(contains('不是列表')));
  });

  testWidgets('子列表退回后保留父列表上下文', (tester) async {
    // 子列表正文缩进 6。退回 4 时应回到父列表（正文缩进 2），
    // 这一行是父项的段落续行，不是顶层代码块。
    const source = '- parent\n    - child\n\n    parent continuation\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, listMarker), isNot(isEmpty));
  });

  testWidgets('列表结束后才能开始顶层代码块', (tester) async {
    const source = '- 事项\n\n说明段落\n\n    代码行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    final code = colored(children, codeBlock);
    expect(code, contains('代码行'));
    expect(code, isNot(contains('说明段落')));
    expect(code, isNot(contains('事项')));
  });

  testWidgets('顶层制表符缩进算代码块', (tester) async {
    const source = '\n\t代码行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('代码行'));
  });

  testWidgets('空格混杂制表符按制表位计宽', (tester) async {
    // 两空格加制表符停在第四列，不足父项正文缩进 2 + 4，所以是段落续行。
    const source = '- 项目\n\n  \t续行文字\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('连续缩进行属于同一个代码块', (tester) async {
    const source = '段落\n\n    第一行\n    第二行\n\n    第三行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    final code = colored(children, codeBlock);
    expect(code, contains('第一行'));
    expect(code, contains('第二行'));
    expect(code, contains('第三行'));
    expect(code, isNot(contains('段落')));
  });

  testWidgets('代码块结束于非缩进行', (tester) async {
    const source = '\n    代码行\n普通段落\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    final code = colored(children, codeBlock);
    expect(code, contains('代码行'));
    expect(code, isNot(contains('普通段落')));
  });

  testWidgets('列表项内的续行不算代码块', (tester) async {
    const source = '- 事项\n    续行文字\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    // 列表标记仍然高亮。
    expect(colored(children, listMarker), contains('-'));
    // 续行不是代码块。
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('规范列表按列表标记高亮而非代码块', (tester) async {
    const source = '- 事项\n\n    - 子事项\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, listMarker), contains('    -'));
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('列表项内的深层缩进仍是代码块', (tester) async {
    const source = '- 事项\n\n      深层代码\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('深层代码'));
  });

  testWidgets('段落紧跟的缩进行不算代码块', (tester) async {
    const source = '段落\n    看起来像代码\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('标题后的缩进代码不需要空行', (tester) async {
    const source = '# 标题\n    代码行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('代码行'));
  });

  testWidgets('围栏后的缩进代码不需要空行', (tester) async {
    const source = '```\nx\n```\n    代码行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('代码行'));
  });

  testWidgets('Front Matter 后的缩进代码不需要空行', (tester) async {
    const source = '---\ntitle: x\n---\n    代码行\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('代码行'));
  });

  testWidgets('段落后的缩进列表符号仍是段落文字', (tester) async {
    // 缩进代码不能打断段落，四列处的列表符号也不是列表项。
    const source = '段落\n    - 不算列表\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, listMarker), isEmpty);
  });

  testWidgets('段落后的缩进有序列表符号同样是段落文字', (tester) async {
    const source = '段落\n    1. 不算列表\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, listMarker), isEmpty);
  });

  testWidgets('标题后的缩进列表符号是代码而不是列表', (tester) async {
    const source = '# 标题\n    - 仍是代码\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('- 仍是代码'));
    expect(colored(children, listMarker), isEmpty);
  });

  testWidgets('零到三列缩进的列表仍能打断段落', (tester) async {
    // 反向控制：修复不能把真正的列表也当成段落续行。
    const source = '段落\n- 真列表\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, listMarker), contains('-'));
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('缩进四列的引用符号是代码块而不是引用', (tester) async {
    // 引用标记只允许 0 到 3 个前导空格。四列处是缩进代码。
    // 引用与列表标记同用 tertiary 色，所以断言列表标记为空即覆盖引用。
    const source = '段落\n\n    > 引用\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('> 引用'));
    expect(colored(children, listMarker), isEmpty);
  });

  testWidgets('列表项内的缩进引用仍按引用高亮', (tester) async {
    // 无序标记正文缩进 2。两列处的 > 在 0 到 3 的上限内。
    const source = '- a\n    > q\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), contains('>'));
  });

  testWidgets('有序列表项内的缩进引用仍按引用高亮', (tester) async {
    // 有序标记正文缩进 3。一列处的 > 仍是引用。
    const source = '1. a\n    > q\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), contains('>'));
  });

  testWidgets('嵌套列表退回后的缩进引用仍按引用高亮', (tester) async {
    // 退回后容器是父项正文缩进 2。两列处的 > 仍是引用。
    const source = '- a\n    - b\n    > q\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), contains('>'));
  });

  testWidgets('顶层缩进四列的引用符号仍是代码块', (tester) async {
    // 反向控制。顶层容器为 0，四列超出上限。
    const source = '段落\n\n    > 引用\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), contains('> 引用'));
    expect(colored(children, quote), isEmpty);
  });

  testWidgets('段落后的缩进引用文字不是引用', (tester) async {
    // 段落未结束时缩进行是续行文字。既不按代码也不按引用着色。
    const source = '段落\n    > 不算引用\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), isEmpty);
  });

  testWidgets('双制表符短行不越界且仍按引用高亮', (tester) async {
    // 正文缩进 7 列，下一行两枚制表符折成 8 列。
    // 源串下标不能直接用列数，否则越界。
    const source = '12345. a\n\t\t> q\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), contains('>'));
  });

  testWidgets('制表符内的容器列仍按引用高亮', (tester) async {
    // 一枚制表符占一格源串、四列宽。容器列 2 落在制表符内。
    const source = '- a\n\t> q\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    expect(colored(children, codeBlock), isEmpty);
    expect(colored(children, quote), contains('>'));
  });

  testWidgets('引用内的缩进行不算顶层代码块', (tester) async {
    const source = '> 引用\n>\n>     仍在引用\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    // 引用内容保持原样，不提升为顶层代码块。
    expect(colored(children, codeBlock), isEmpty);
  });

  testWidgets('围栏代码块不受影响', (tester) async {
    const source = '```dart\nvoid main() {}\n```\n';
    final children = flatten(await spanFor(tester, source));
    expect(children.map((c) => c.text).join(), source);
    // 围栏内容本身按代码块着色，围栏记号另有样式。
    expect(colored(children, codeBlock), contains('void main() {}'));
  });
}