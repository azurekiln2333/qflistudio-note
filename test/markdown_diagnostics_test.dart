import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_diagnostics.dart';
import 'package:qfli_note/markdown/md_highlight_controller.dart';
import 'package:qfli_note/workspace/cheat_sheet.dart';
import 'package:qfli_note/workspace/markdown_problems.dart';
import 'package:qfli_studio_core/services/code_analysis.dart';

/// 取出源码里 [start, end) 的原文，方便断言「波浪线正好落在这几个字符上」。
String slice(String source, MarkdownDiagnostic finding) => source.substring(finding.start, finding.end);

List<MarkdownDiagnostic> byCode(String source, String code) =>
    MarkdownDiagnostics.analyze(source).where((f) => f.code == code).toList();

void main() {
  group('未闭合代码块', () {
    test('围栏未闭合时报在开围栏行，且区间正好是围栏标记', () {
      const source = '# 标题\n\n```dart\nvoid main() {}\n\n# 后面的内容\n';
      final findings = byCode(source, MarkdownDiagnostic.unclosedFenceCode);
      expect(findings, hasLength(1));
      final finding = findings.single;
      expect(slice(source, finding), '```dart');
      expect(finding.start, source.indexOf('```dart'));
      expect(finding.end, source.indexOf('```dart') + '```dart'.length);
      expect(finding.line, 3);
      expect(finding.column, 1);
      expect(finding.severity, MdDiagnosticSeverity.warning);
    });

    test('~ 围栏同样检查，闭合后不再报', () {
      expect(byCode('~~~\ncode\n', MarkdownDiagnostic.unclosedFenceCode), hasLength(1));
      expect(byCode('~~~\ncode\n~~~\n', MarkdownDiagnostic.unclosedFenceCode), isEmpty);
      expect(byCode('```\ncode\n````\nafter\n', MarkdownDiagnostic.unclosedFenceCode), isEmpty);
    });

    test('未闭合围栏里的其他问题不再重复报', () {
      const source = '# A\n\n```\n[c](#不存在)\n[x][missing]\n';
      final findings = MarkdownDiagnostics.analyze(source);
      expect(findings.map((f) => f.code), [MarkdownDiagnostic.unclosedFenceCode]);
    });

    test('缩进的围栏行属于缩进代码，不算开围栏', () {
      expect(byCode('# A\n\n    ```\n    code\n', MarkdownDiagnostic.unclosedFenceCode), isEmpty);
    });
  });

  group('页内锚点', () {
    test('缺失的锚点精确标在 #锚点 上', () {
      const source = '# 第一章\n\n正文 [跳转](#不存在的标题) 结束\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#不存在的标题');
      expect(finding.line, 3);
      expect(finding.message, contains('不存在的标题'));
    });

    test('与真实解析器一致：中文标题、重复标题的序号锚点都有效', () {
      const source = '# 安装 步骤\n\n'
          '[a](#安装-步骤) [b](#%E5%AE%89%E8%A3%85-%E6%AD%A5%E9%AA%A4) [c](#安装)\n\n'
          '## 重复\n\n## 重复\n\n[d](#重复-1) [e](#重复-2)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      // `#安装` 缺少 `-步骤`；两个同名标题只产生 `重复` 与 `重复-1`，`重复-2` 不存在。
      expect(findings.map((f) => slice(source, f)), ['#安装', '#重复-2']);
    });

    test('顶层标题才算锚点：引用/列表里的标题不能当锚点（与预览一致）', () {
      const source = '> # 引用里的\n\n- ## 列表里的\n\n[a](#引用里的) [b](#列表里的)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#引用里的', '#列表里的']);
    });

    test('引号定义、HTML id、脚注锚点不误报', () {
      const source = '# A\n\n'
          '<h2 id="custom">自定义</h2>\n\n'
          '[x](#custom) [y][def] 正文[^1]\n\n'
          '[def]: #a\n\n[^1]: 脚注\n';
      expect(byCode(source, MarkdownDiagnostic.brokenAnchorCode), isEmpty);
    });

    test('引用式定义里的锚点也会检查', () {
      const source = '# A\n\n[y][def]\n\n[def]: #nope\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#nope');
    });

    test('转义的反方括号不是链接', () {
      expect(byCode(r'# A' '\n\n\\[a](#nope)\n', MarkdownDiagnostic.brokenAnchorCode), isEmpty);
    });

    test('没有标题的文档里所有页内锚点都算缺失', () {
      const source = '[a](#任意)\n';
      expect(byCode(source, MarkdownDiagnostic.brokenAnchorCode), hasLength(1));
    });

    test('合法链接标题（双引号 / 单引号 / 圆括号）不再误报', () {
      const source = '# X\n\n'
          '[a](#x "标题") [b](#x \'标题\') [c](#x (标题))\n';
      expect(byCode(source, MarkdownDiagnostic.brokenAnchorCode), isEmpty);
    });

    test('尖括号目标加标题同样合法，缺失时区间只覆盖锚点', () {
      const ok = '# X\n\n[a](<#x> "标题")\n';
      expect(byCode(ok, MarkdownDiagnostic.brokenAnchorCode), isEmpty);
      const missing = '# X\n\n[a](<#缺失> "标题")\n';
      final finding = byCode(missing, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(missing, finding), '#缺失');
    });

    test('缺失锚点：波浪线只落到目标上，不含标题与尖括号', () {
      const source = '# X\n\n'
          '[a](#缺失 "标题") [b](#也缺失 (标题)) [c](<#还缺失>)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#缺失', '#也缺失', '#还缺失']);
    });

    test('标题必须跟在空白之后，否则这段括号不构成链接', () {
      // 目标后面直接跟字符：按解析器规则不是链接，不报。
      expect(byCode('# X\n\n[a](#x y)\n', MarkdownDiagnostic.brokenAnchorCode), isEmpty);
      expect(byCode('# X\n\n[a](<#x>"t")\n', MarkdownDiagnostic.brokenAnchorCode), isEmpty);
    });

    test('标题必须完整闭合，否则整段不算链接', () {
      // 标题没闭合、标题后还有多余内容，都不构成链接，不报。
      expect(
        byCode('# X\n\n[a](#missing "未闭合)\n', MarkdownDiagnostic.brokenAnchorCode),
        isEmpty,
      );
      expect(
        byCode('# X\n\n[a](#missing "标题" 多余)\n', MarkdownDiagnostic.brokenAnchorCode),
        isEmpty,
      );
    });

    test('标题完整时仍然报告，区间只到目标', () {
      for (final source in [
        '# X\n\n[a](#missing "标题")\n',
        '# X\n\n[a](#missing (标题))\n',
        '# X\n\n[a](#missing "a\\"b")\n',
      ]) {
        final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
        expect(slice(source, finding), '#missing');
        expect(finding.line, 3);
      }
    });

    test('引用式定义里的标题不参与比对，区间仍然精确', () {
      const source = '# X\n\n[y][def]\n\n[def]: #缺失 "标题"\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#缺失');
      expect(byCode('# X\n\n[def]: <#x>\n', MarkdownDiagnostic.brokenAnchorCode), isEmpty);
    });

    test('CRLF 与 emoji 下，带标题链接的偏移与行列仍然精确', () {
      const source = '😀 # X\r\n\r\n[a](#缺失 "标题") 尾\r\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#缺失');
      expect(source.substring(finding.start, finding.end).contains('\r'), isFalse);
      expect(finding.line, 3);
      expect(finding.column, 5);
    });
  });

  group('引用未定义', () {
    test('完整引用与折叠引用都检查，定义后不再报', () {
      const source = '[x][missing] [y][ok] [z][]\n\n[ok]: https://example.com\n';
      final findings = byCode(source, MarkdownDiagnostic.undefinedReferenceCode);
      expect(findings.map((f) => slice(source, f)), ['missing', 'z']);
      expect(findings.first.line, 1);
      expect(findings.first.column, 5);
    });

    test('标签不区分大小写、空白折叠', () {
      expect(
        byCode('[x][My  Label]\n\n[my label]: https://e.com\n', MarkdownDiagnostic.undefinedReferenceCode),
        isEmpty,
      );
    });

    test('脚注、双链、图片引用不误报', () {
      const source = '正文[^1] [[笔记|显示]] [[a#b]]\n\n[^1]: 脚注\n';
      expect(byCode(source, MarkdownDiagnostic.undefinedReferenceCode), isEmpty);
      expect(byCode('![图][missing]\n', MarkdownDiagnostic.undefinedReferenceCode), isEmpty);
    });
  });

  group('重复标题', () {
    test('第二个同名标题标在标题行上，提示锚点序号', () {
      const source = '# 标题\n\n## 标题\n';
      final finding = byCode(source, MarkdownDiagnostic.duplicateHeadingCode).single;
      expect(slice(source, finding), '## 标题');
      expect(finding.line, 3);
      expect(finding.severity, MdDiagnosticSeverity.info);
      expect(finding.message, contains('#标题-1'));
    });

    test('不同标题不报；大小写/标点归一后相同才算重复', () {
      expect(byCode('# A\n\n## B\n', MarkdownDiagnostic.duplicateHeadingCode), isEmpty);
      expect(byCode('# Hello, World!\n\n## hello world\n', MarkdownDiagnostic.duplicateHeadingCode), hasLength(1));
    });

    test('大纲与解析器标题数不一致时放弃检查（避免误报）', () {
      // HTML 块里的标题由解析器处理，序号无法与源码大纲对齐，此处宁可不报。
      const source = '<div>\n# 标题\n</div>\n\n# 标题\n';
      expect(byCode(source, MarkdownDiagnostic.duplicateHeadingCode), isEmpty);
    });
  });

  group('忽略区域', () {
    test('围栏代码、缩进代码、Front Matter、行内代码、裸 HTML 预格式块', () {
      const source = '---\ntitle: "[c](#x)"\n---\n\n'
          '```\n[c](#x)\n[p][missing]\n```\n\n'
          '    [c](#x)\n    [p][missing]\n\n'
          'use `[c](#x)` and ``[p][missing]``\n\n'
          '<pre>\n[c](#x)\n</pre>\n';
      expect(MarkdownDiagnostics.analyze(source), isEmpty);
    });

    test('列表续行里的缩进不当作代码（但引用未定义仍可能真有问题）', () {
      const source = '- 项目\n\n      [a](#不存在)\n';
      // 6 空格缩进在列表里可能是代码，这里选择少报而不是误报。
      expect(MarkdownDiagnostics.analyze(source), isEmpty);
    });

    test('真实 HTML 块（type 6 块级标签）里的链接与引用不检查', () {
      const source = '<div>\n[a](#missing) [p][missing]\n</div>\n\n'
          '<table>\n<tr><td>[b](#missing) [q][missing]</td></tr>\n</table>\n';
      expect(MarkdownDiagnostics.analyze(source), isEmpty);
    });

    test('引用内的 HTML 只遮罩块内文本', () {
      for (final tag in ['pre', 'code', 'script', 'style', 'textarea', 'div']) {
        final source = '> [a](#before)\n>\n'
            '> <$tag>\n> [b](#hidden) [p][hidden]\n> </$tag>\n>\n'
            '> [c](#after) [q][after]\n';
        final findings = MarkdownDiagnostics.analyze(source);
        expect(
          findings.map((f) => '${f.code}:${slice(source, f)}'),
          ['broken-anchor:#before', 'broken-anchor:#after', 'undefined-reference:after'],
          reason: tag,
        );
      }
    });

    test('列表内的 HTML 保留块前后的诊断', () {
      for (final marker in ['-', '1.', '- [x]']) {
        for (final tag in ['pre', 'div']) {
          final indent = marker.startsWith('1') ? '   ' : '  ';
          final source = '$marker [a](#before)\n\n'
              '$indent<$tag>\n$indent[b](#hidden) [p][hidden]\n$indent</$tag>\n\n'
              '$indent[c](#after) [q][after]\n';
          final findings = MarkdownDiagnostics.analyze(source);
          expect(
            findings.map((f) => '${f.code}:${slice(source, f)}'),
            ['broken-anchor:#before', 'broken-anchor:#after', 'undefined-reference:after'],
            reason: '$marker $tag',
          );
        }
      }
    });

    test('列表和引用嵌套时仍映射到原行', () {
      const source = '1. > - [a](#before)\n   >\n'
          '   >   <div>\n   >   [b](#hidden) [p][hidden]\n   >   </div>\n   >\n'
          '   >   [c](#after)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#before', '#after']);
      expect(findings.map((f) => f.line), [1, 7]);
      expect(byCode(source, MarkdownDiagnostic.undefinedReferenceCode), isEmpty);
    });

    test('空列表项和代码项不抢占后续 HTML 的来源', () {
      const source = '-\n- [ ] \n-     <pre>\n\n'
          '- <pre>\n  [a](#hidden) [p][hidden]\n  </pre>\n\n'
          '  [b](#after)\n';
      final findings = MarkdownDiagnostics.analyze(source);
      expect(findings.map((f) => '${f.code}:${slice(source, f)}'), ['broken-anchor:#after']);
      expect(findings.single.line, 9);
    });

    test('提示块内的 HTML 不遮罩后续列表项', () {
      const source = '- > [!NOTE]\n  > [a](#before)\n  >\n'
          '  > <pre> [a](#missing)\n  > </pre>\n  >\n  > [b](#after)\n\n'
          '- 正文 <pre> [a](#missing)\n  </pre>\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#before', '#after', '#missing']);
      expect(findings.map((f) => f.line), [2, 7, 9]);
      expect(findings.last.start, source.lastIndexOf('#missing'));
    });

    test('脚注内的 HTML 保留块前后的诊断', () {
      const source = '[^note]: [a](#before)\n    <pre> [b](#missing)\n'
          '续行 [c](#missing)\n    </pre>\n[d](#after)\n\n'
          '正文 <pre> [e](#missing)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#before', '#after', '#missing']);
      expect(findings.map((f) => f.line), [1, 5, 7]);
      expect(findings.last.start, source.lastIndexOf('#missing'));
    });

    test('列表中的脚注只遮罩原行的 HTML', () {
      const source = '- [^note]: <pre> [a](#missing)\n  续行 [b](#missing)\n      </pre>\n\n'
          '- 正文 <pre> [c](#missing)\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(finding.start, source.lastIndexOf('#missing'));
      expect(finding.line, 5);
    });

    test('未缩进的方括号行结束脚注块', () {
      const source = '[^note]: <pre> [a](#hidden)\n'
          '[b](#outside)\n    </pre>\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#outside');
      expect(finding.line, 2);
    });

    test('嵌套 HTML 后的 CRLF 和 emoji 区间保持原样', () {
      const source = '> <pre>\r\n> [a](#hidden)\r\n> </pre>\r\n>\r\n'
          '> 😀 [b](#missing "标题")\r\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#missing');
      expect(finding.start, source.indexOf('#missing'));
      expect(finding.end, source.indexOf('#missing') + '#missing'.length);
      expect(finding.line, 5);
      expect(finding.column, 10);
    });

    test('HTML 注释、处理指令、CDATA、DOCTYPE 按真实结束条件收尾', () {
      const source = '<!--\n[a](#missing)\n-->\n\n'
          '<?php\n[b](#missing)\n?>\n\n'
          '<![CDATA[\n[c](#missing)\n]]>\n';
      expect(MarkdownDiagnostics.analyze(source), isEmpty);
    });

    test('单行 HTML 声明只遮罩自己那一行', () {
      const source = '<!DOCTYPE html>\n[a](#missing)\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#missing');
      expect(finding.line, 2);
    });

    test('HTML 块结束后，块外的普通 Markdown 照常报告', () {
      const source = '<pre>\n[c](#x)\n</pre>\n\n# A\n\n[b](#missing) [p][missing]\n';
      final findings = MarkdownDiagnostics.analyze(source);
      expect(
        findings.map((f) => '${f.code}:${slice(source, f)}'),
        ['broken-anchor:#missing', 'undefined-reference:missing'],
      );
    });

    test('围栏代码里的 <pre> 不会遮蔽后面真正的链接', () {
      const source = '```\n<pre>\n```\n[a](#missing)\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#missing');
    });

    test('围栏代码里的 <div> 不会遮蔽后面真正的引用', () {
      const source = '```\n<div>\n```\n[p][missing]\n';
      final finding =
          byCode(source, MarkdownDiagnostic.undefinedReferenceCode).single;
      expect(slice(source, finding), 'missing');
    });

    test('引用代码中的同名标签不遮罩后续 Markdown', () {
      const source = '> ```\n> <pre>\n> ```\n> [a](#before)\n>\n'
          '> <pre>\n> [b](#hidden)\n> </pre>\n> [c](#after)\n';
      final findings = byCode(source, MarkdownDiagnostic.brokenAnchorCode);
      expect(findings.map((f) => slice(source, f)), ['#before', '#after']);
    });

    test('缩进代码中的标签不遮罩后续引用', () {
      const source = '    <div>\n\n> [a](#missing) [p][missing]\n';
      final findings = MarkdownDiagnostics.analyze(source);
      expect(
        findings.map((f) => '${f.code}:${slice(source, f)}'),
        ['broken-anchor:#missing', 'undefined-reference:missing'],
      );
    });

    test('行内 HTML 不算块，同一行里的链接照常检查', () {
      const source = '# X\n\n文字 <span>标签</span> [a](#missing)\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#missing');
    });
  });

  group('区间与位置', () {
    test('CRLF：区间不含 \\r，行列按行计算', () {
      const source = '# A\r\n\r\n[跳](#不存在)\r\n';
      final crlf = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, crlf), '#不存在');
      expect(source.substring(crlf.start, crlf.end).contains('\r'), isFalse);
      expect(crlf.line, 3);
      expect(crlf.column, 5);
      // 相同的 LF 文档除换行符外偏移应完全一致（不会把 \\r 计入）。
      final lf = '# A\n\n[跳](#不存在)\n';
      final lfFinding = byCode(lf, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(crlf.start, lfFinding.start + 2);
      expect(crlf.end, lfFinding.end + 2);
      expect(crlf.column, lfFinding.column);
    });

    test('Unicode：偏移是 UTF-16 单元，emoji / 中文都不影响定位', () {
      const source = '😀😀 中文 # 标题\n\n正文 [跳](#不存在) 结尾\n';
      final finding = byCode(source, MarkdownDiagnostic.brokenAnchorCode).single;
      expect(slice(source, finding), '#不存在');
      expect(finding.line, 3);
      expect(finding.column, source.split('\n')[2].indexOf('#') + 1);
    });

    test('结果按起点排序，起点相同按代码排序', () {
      final findings = MarkdownDiagnostics.analyze('# A\n\n[跳](#x) [p][missing]\n');
      expect(findings, isNotEmpty);
      for (var i = 1; i < findings.length; i++) {
        final prev = findings[i - 1];
        final cur = findings[i];
        expect(prev.start < cur.start || (prev.start == cur.start && prev.code.compareTo(cur.code) <= 0), isTrue);
      }
    });

    test('每个区间都在源码范围内且非空', () {
      const source = '# A\n\n```\n[c](#x)\n\n[跳](#nope) [p][missing]\n\n# A\n';
      for (final finding in MarkdownDiagnostics.analyze(source)) {
        expect(finding.start, greaterThanOrEqualTo(0));
        expect(finding.end, greaterThan(finding.start));
        expect(finding.end, lessThanOrEqualTo(source.length));
        expect(finding.length, finding.end - finding.start);
      }
    });
  });

  group('抑制与逐级统计', () {
    test('disabledCodes 抑制指定代码', () {
      const source = '```\ncode\n```\n\n[跳](#nope)\n';
      final all = MarkdownDiagnostics.analyze(source);
      expect(all.map((f) => f.code), [MarkdownDiagnostic.brokenAnchorCode]);
      // 未闭合围栏会把后面的内容吞进代码块，因此只有围栏一条问题。
      const unclosed = '```\nopen\n\n[跳](#nope)\n';
      expect(MarkdownDiagnostics.analyze(unclosed).map((f) => f.code), [MarkdownDiagnostic.unclosedFenceCode]);
      expect(
        MarkdownDiagnostics.analyze(unclosed, disabledCodes: {MarkdownDiagnostic.unclosedFenceCode}),
        isEmpty,
      );
      expect(MarkdownDiagnostics.analyze(source, disabledCodes: MarkdownDiagnostics.codes.toSet()), isEmpty);
    });

    test('countBySeverity 统计各级别', () {
      const source = '[跳](#nope)\n\n# A\n\n# A\n';
      final findings = MarkdownDiagnostics.analyze(source);
      final counts = MarkdownDiagnostics.countBySeverity(findings);
      expect(counts[MdDiagnosticSeverity.warning], 1);
      expect(counts[MdDiagnosticSeverity.info], 1);
      expect(counts[MdDiagnosticSeverity.error], 0);
      expect(MarkdownDiagnostics.countSeverities([MdDiagnosticSeverity.info, MdDiagnosticSeverity.info]),
          {MdDiagnosticSeverity.error: 0, MdDiagnosticSeverity.warning: 0, MdDiagnosticSeverity.info: 2});
    });

    test('诊断是不可变值对象：相等性与平移', () {
      const source = '[跳](#nope)\n';
      final a = MarkdownDiagnostics.analyze(source).single;
      final b = MarkdownDiagnostics.analyze(source).single;
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.withOffsetShift(3).start, a.start + 3);
      expect(a.withOffsetShift(3).end, a.end + 3);
      expect(a.toString(), contains('broken-anchor'));
    });

    test('空文档与无问题文档返回空列表', () {
      expect(MarkdownDiagnostics.analyze(''), isEmpty);
      expect(MarkdownDiagnostics.analyze('# 标题\n\n正文 [a](#标题)\n'), isEmpty);
    });
  });

  group('编辑器波浪线', () {
    Future<TextSpan> spanFor(
      WidgetTester tester,
      MarkdownHighlightController controller, {
      bool withComposing = true,
      TextRange? composing,
    }) async {
      late TextSpan span;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) {
          if (composing != null) {
            controller.value = controller.value.copyWith(composing: composing);
          }
          span = controller.buildTextSpan(
            context: context,
            style: const TextStyle(fontSize: 14),
            withComposing: withComposing,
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

    testWidgets('波浪线只落在诊断区间，且保留语法高亮样式', (tester) async {
      const source = '# 标题\n\n**粗体** [跳](#不存在) 结束\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      final span = await spanFor(tester, controller);
      final children = flatten(span);
      // 文本拼起来必须与原文一致：叠加层没有吞字或重复。
      expect(children.map((c) => c.text).join(), source);
      final wavy = children.where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy).toList();
      expect(wavy, hasLength(1));
      expect(wavy.single.text, '#不存在');
      expect(
        wavy.single.style!.decorationThickness,
        MarkdownHighlightController.diagnosticUnderlineThickness,
      );
      // 标题仍保留语法高亮（主色、加粗）。
      final heading = children.firstWhere((c) => c.text == '# 标题'.substring(0, 1));
      expect(heading.style?.fontWeight, FontWeight.w700);
    });

    testWidgets('删除线文本加波浪线时两种装饰共存', (tester) async {
      const source = '~~[跳](#不存在)~~\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      final span = await spanFor(tester, controller);
      final target = flatten(span).firstWhere((c) => c.text == '#不存在');
      expect(target.style!.decoration, isNotNull);
      expect(target.style!.decoration!.contains(TextDecoration.underline), isTrue);
      expect(target.style!.decoration!.contains(TextDecoration.lineThrough), isTrue);
      expect(target.style!.decorationStyle, TextDecorationStyle.wavy);
    });

    testWidgets('查找命中与诊断、输入法组合区可以同时存在', (tester) async {
      const source = '[跳](#不存在) 尾部\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      controller.setSearchMatches([const TextRange(start: 0, end: 3)], 0);
      final span = await spanFor(tester, controller, composing: const TextRange(start: 10, end: 12));
      final children = flatten(span);
      expect(children.map((c) => c.text).join(), source);
      final wavy = children.where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy).toList();
      expect(wavy.single.text, '#不存在');
      final highlighted = children.where((c) => c.style?.backgroundColor != null).toList();
      expect(highlighted.map((c) => c.text).join(), contains('[跳]'));
      // 组合区（“尾部”）带下划线。
      final composing = children.where((c) => c.style?.decoration != null).toList();
      expect(composing.map((c) => c.text).join(), contains('尾部'));
    });

    testWidgets('未保存的编辑后重新分析：旧区间失效、新区间生效', (tester) async {
      const source = '[跳](#不存在)\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      expect(controller.diagnostics, hasLength(1));

      // 用户改好了：锚点改成真实标题。
      controller.text = '# 不存在\n\n[跳](#不存在)\n';
      final findings = MarkdownDiagnostics.analyze(controller.text);
      expect(findings, isEmpty);
      controller.setDiagnostics(findings);
      expect(controller.diagnostics, isEmpty);
      final span = await spanFor(tester, controller);
      expect(flatten(span).where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy), isEmpty);

      // 又改坏了：诊断重新出现并落在新位置。
      controller.text = '# A\n\n[跳](#不存在)\n';
      controller.setDiagnostics(MarkdownDiagnostics.analyze(controller.text));
      final span2 = await spanFor(tester, controller);
      final wavy = flatten(span2).where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy).toList();
      expect(wavy.single.text, '#不存在');
    });

    testWidgets('setDiagnostics 保留选区与输入法组合状态', (tester) async {
      const source = '第一行\n[跳](#不存在)\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.value = const TextEditingValue(
        text: source,
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 1, end: 3),
      );
      var notified = 0;
      controller.addListener(() => notified++);
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      expect(controller.selection, const TextSelection.collapsed(offset: 3));
      expect(controller.value.composing, const TextRange(start: 1, end: 3));
      expect(controller.text, source);
      expect(notified, 1);
      // 相同结果不重复通知，避免每次按键多重建一次。
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      expect(notified, 1);
      controller.clearDiagnostics();
      expect(notified, 2);
      expect(controller.diagnostics, isEmpty);
    });

    testWidgets('关闭语法高亮时仍然显示诊断波浪线', (tester) async {
      const source = '[跳](#不存在)\n';
      final controller = MarkdownHighlightController(text: source);
      addTearDown(controller.dispose);
      controller.highlightEnabled = false;
      controller.setDiagnostics(MarkdownDiagnostics.analyze(source));
      final span = await spanFor(tester, controller);
      final children = flatten(span);
      expect(children.map((c) => c.text).join(), source);
      expect(children.where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy), hasLength(1));
    });

    testWidgets('越界的旧区间被忽略，不会画出错位的波浪线', (tester) async {
      final controller = MarkdownHighlightController(text: '短文本\n');
      addTearDown(controller.dispose);
      controller.setDiagnostics(MarkdownDiagnostics.analyze('[跳](#不存在)\n这是一段更长的文本用于制造越界区间\n'));
      expect(controller.diagnostics.single.end, greaterThan(controller.text.length));
      final span = await spanFor(tester, controller);
      expect(flatten(span).map((c) => c.text).join(), '短文本\n');
      expect(flatten(span).where((c) => c.style?.decorationStyle == TextDecorationStyle.wavy), isEmpty);
      expect(tester.takeException(), isNull);
    });
  });


  group('Problems 面板', () {
    const source = '[跳](#不存在)\n\n```\ncode\n```\n\n[x][missing]\n\n# A\n\n# A\n';
    final findings = MarkdownDiagnostics.analyze(source);

    Widget host(Widget child, {Size size = const Size(420, 600), double textScale = 1.0}) => MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
          child: MaterialApp(home: Scaffold(body: child)),
        );

    MarkdownProblems panel(
      List<MarkdownDiagnostic> items, {
      void Function(MarkdownDiagnostic)? onSelect,
      MarkdownDiagnostic? selected,
    }) =>
        MarkdownProblems.diagnostics(
          findings: items,
          onSelect: onSelect ?? (_) {},
          selected: selected,
        );

    testWidgets('列出全部问题，点击回调对应条目', (tester) async {
      final tapped = <MarkdownDiagnostic>[];
      await tester.pumpWidget(host(panel(findings, onSelect: tapped.add)));
      await tester.pumpAndSettle();
      expect(find.text('问题'), findsOneWidget);
      for (final finding in findings) {
        expect(find.text(finding.message), findsOneWidget);
      }
      expect(find.textContaining('引用未定义'), findsOneWidget);
      expect(find.textContaining('警告'), findsWidgets);
      await tester.tap(find.text(findings.first.message));
      await tester.pump();
      expect(tapped.single, findings.first);
      expect(tester.takeException(), isNull);
    });

    testWidgets('点击条目回调的是该问题的精确区间', (tester) async {
      final tapped = <MarkdownDiagnostic>[];
      await tester.pumpWidget(host(panel(findings, onSelect: tapped.add)));
      await tester.pumpAndSettle();
      final broken = findings.firstWhere((f) => f.code == MarkdownDiagnostic.brokenAnchorCode);
      await tester.tap(find.text(broken.message));
      await tester.pump();
      expect(tapped.single.start, broken.start);
      expect(tapped.single.end, broken.end);
      expect(source.substring(tapped.single.start, tapped.single.end), '#不存在');
    });

    testWidgets('窄屏 + 大字号不溢出（260 宽 / 2.0 缩放）', (tester) async {
      tester.view.physicalSize = const Size(260, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(host(
        panel(findings),
        size: const Size(260, 600),
        textScale: 2.0,
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(MarkdownProblems), findsOneWidget);
    });

    testWidgets('有界高度时列表自己滚动，只渲染可见项', (tester) async {
      final many = [
        for (var i = 0; i < 60; i++)
          MarkdownDiagnostic(
            code: MarkdownDiagnostic.brokenAnchorCode,
            severity: MdDiagnosticSeverity.warning,
            message: '第 $i 条问题',
            start: i,
            end: i + 1,
            line: i + 1,
            column: 1,
          ),
      ];
      await tester.pumpWidget(host(SizedBox(height: 240, child: panel(many))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('第 0 条问题'), findsOneWidget);
      expect(find.text('第 59 条问题'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('第 59 条问题'),
        300,
        scrollable: find.descendant(
          of: find.byKey(MarkdownProblems.listKey),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('第 59 条问题'), findsOneWidget);
    });

    testWidgets('无界高度（放进 Column）也能渲染', (tester) async {
      await tester.pumpWidget(host(SingleChildScrollView(child: Column(children: [panel(findings)]))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(findings.first.message), findsOneWidget);
    });

    testWidgets('空结果给出提示，选中项高亮', (tester) async {
      await tester.pumpWidget(host(panel(const [])));
      await tester.pumpAndSettle();
      expect(find.text('没有发现 Markdown 问题。'), findsOneWidget);

      await tester.pumpWidget(host(panel(findings, selected: findings.first)));
      await tester.pumpAndSettle();
      final material = tester.widget<Material>(
        find.ancestor(of: find.text(findings.first.message), matching: find.byType(Material)).first,
      );
      expect(material.color, isNot(Colors.transparent));
    });

    testWidgets('级别过滤：隐藏后条目消失', (tester) async {
      Set<MdDiagnosticSeverity>? requested;
      await tester.pumpWidget(host(MarkdownProblems.diagnostics(
        findings: findings,
        onSelect: (_) {},
        severities: {MdDiagnosticSeverity.warning},
        onFilterChanged: (value) => requested = value,
      )));
      await tester.pumpAndSettle();
      final info = findings.firstWhere((f) => f.severity == MdDiagnosticSeverity.info);
      expect(find.text(info.message), findsNothing);
      await tester.tap(find.textContaining('提示'));
      await tester.pump();
      expect(requested, isNotNull);
      expect(requested!.contains(MdDiagnosticSeverity.info), isTrue);
    });

    test('共享内核诊断可以直接接入面板（codeAnalyzer 适配器）', () {
      const text = '# A\n\n[跳](#nope)\n';
      final item = MarkdownProblemItem.fromCodeDiagnostic(
        const CodeDiagnostic(
          filePath: '/tmp/a.md',
          startOffset: 9,
          endOffset: 14,
          message: '页内锚点不存在',
          severity: CodeDiagnosticSeverity.warning,
          source: 'qfli-note',
          code: MarkdownDiagnostic.brokenAnchorCode,
        ),
        text: text,
      );
      expect(item.line, 3);
      expect(item.column, 5);
      expect(text.substring(item.start, item.end), '#nope');
      expect(item.severity, MdDiagnosticSeverity.warning);
      expect(item.displayTitle, '锚点不存在');
      expect(item.filePath, '/tmp/a.md');

      // information / hint 都归到「提示」一级。
      for (final severity in [CodeDiagnosticSeverity.information, CodeDiagnosticSeverity.hint]) {
        final mapped = MarkdownProblemItem.fromCodeDiagnostic(
          CodeDiagnostic(filePath: 'a.md', startOffset: 0, endOffset: 1, message: 'm', severity: severity, code: 'x'),
          text: text,
        );
        expect(mapped.severity, MdDiagnosticSeverity.info);
      }
    });

    test('两种来源的面板条目区间与定位一致', () {
      final finding = findings.firstWhere((f) => f.code == MarkdownDiagnostic.brokenAnchorCode);
      final fromCode = MarkdownProblemItem.fromCodeDiagnostic(
        CodeDiagnostic(
          filePath: 'note.md',
          startOffset: finding.start,
          endOffset: finding.end,
          message: finding.message,
          severity: CodeDiagnosticSeverity.warning,
          code: finding.code,
        ),
        text: source,
      );
      final native = MarkdownProblemItem.fromDiagnostic(finding);
      expect(fromCode.start, native.start);
      expect(fromCode.end, native.end);
      expect(fromCode.line, native.line);
      expect(fromCode.column, native.column);
      expect(fromCode.severity, native.severity);
      expect(fromCode.displayTitle, native.displayTitle);
    });
  });

  group('真实内容与性能', () {
    test('App 自带的语法速查没有误报（真实内容回归）', () {
      // 速查文档里全是「故意写出来」的语法样例，任何报告都说明遮罩漏了。
      expect(MarkdownDiagnostics.analyze(markdownCheatSheet), isEmpty);
      expect(MarkdownDiagnostics.analyze(newNoteTemplate), isEmpty);
    });

    test('几百 KB 的文档也能在合理时间内分析完（不随字数平方增长）', () {
      final buffer = StringBuffer();
      for (var i = 0; i < 2000; i++) {
        buffer.write('## 小节 $i\n\n段落 $i 里有一个[页内链接](#小节-0)和[外链](https://example.com/$i)。\n\n');
      }
      final source = buffer.toString();
      expect(source.length, greaterThan(120000));
      final watch = Stopwatch()..start();
      final findings = MarkdownDiagnostics.analyze(source);
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
      // 2000 个同名 slug 会被解析器编号，只有 siffix 对得上的才不报。
      expect(findings.where((f) => f.code == MarkdownDiagnostic.brokenAnchorCode), isEmpty);
      expect(findings.where((f) => f.code == MarkdownDiagnostic.duplicateHeadingCode), isEmpty);
    });
  });
}
