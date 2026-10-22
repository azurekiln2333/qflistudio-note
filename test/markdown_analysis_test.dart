import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_note/markdown/md_analysis.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_syntax.dart';

void main() {
  group('大纲', () {
    test('ATX 与 Setext 标题，跳过代码块和 Front Matter', () {
      const source = '---\ntitle: x\n---\n# 一\n\n```\n# 不是标题\n```\n\n二级\n---\n\n### **三** [链接](u)\n';
      final outline = MarkdownAnalysis.outline(source);
      expect(outline.map((e) => (e.level, e.title)), [(1, '一'), (2, '二级'), (3, '三 链接')]);
      expect(outline.map((e) => e.index), [0, 1, 2]);
      expect(source.substring(outline.first.offset).startsWith('# 一'), isTrue);
    });

    test('大纲序号与预览顶层标题一一对应', () {
      const source = '# A\n> # 引用里的不算\n\nB\n===\n- ## 列表里的不算\n## C\n';
      final outline = MarkdownAnalysis.outline(source);
      final headings = assignHeadingIds(MarkdownParser.parse(source));
      expect(outline.map((e) => e.title), headings.map((h) => h.title));
    });
  });

  group('统计', () {
    test('中文按字、英文按词，代码块不计字数', () {
      final stats = MarkdownAnalysis.stats('你好世界 hello world\n\n```\nignored words here\n```\n');
      expect(stats.cjkCharacters, 4);
      expect(stats.latinWords, 2);
      expect(stats.words, 6);
      expect(stats.paragraphs, 2);
      expect(stats.readingMinutes, 1);
    });
  });

  group('Front Matter', () {
    test('解析键值与正文起点', () {
      const source = '---\ntitle: "标题"\ntags: a\n---\n正文';
      final fm = MarkdownAnalysis.frontMatter(source)!;
      expect(fm.entries, {'title': '标题', 'tags': 'a'});
      expect(MarkdownAnalysis.body(source), '正文');
    });

    test('分隔线不是 Front Matter', () {
      expect(MarkdownAnalysis.frontMatter('text\n---\n'), isNull);
      expect(MarkdownAnalysis.frontMatter('---\nno end'), isNull);
    });
  });

  group('任务列表', () {
    test('按顺序切换，跳过代码块', () {
      const source = '- [ ] a\n```\n- [ ] code\n```\n> 1. [x] b\n';
      expect(MarkdownAnalysis.taskOffsets(source), hasLength(2));
      final toggled = MarkdownAnalysis.toggleTask(source, 0, true);
      expect(toggled.startsWith('- [x] a'), isTrue);
      final unchecked = MarkdownAnalysis.toggleTask(source, 1, false);
      expect(unchecked.endsWith('> 1. [ ] b\n'), isTrue);
      expect(MarkdownAnalysis.toggleTask(source, 5, true), source);
    });
  });

  group('slug', () {
    test('保留中文，空格转连字符', () {
      expect(MarkdownAnalysis.slugify('Hello World!'), 'hello-world');
      expect(MarkdownAnalysis.slugify('快速 上手'), '快速-上手');
    });

    test('重复标题加序号', () {
      final headings = assignHeadingIds(MarkdownParser.parse('# A\n# A\n# A'));
      expect(headings.map((h) => h.id), ['a', 'a-1', 'a-2']);
    });
  });

  group('解析扩展', () {
    List<md.Node> parse(String s) => MarkdownParser.parse(s);
    String html(String s) => md.HtmlRenderer().render(MarkdownParser.parse(s, forHtml: true));

    test('行内与块级公式', () {
      expect(html(r'a $x^2$ b'), contains('<span class="math math-inline">x^2</span>'));
      expect(html('\$\$\n\\sum x\n\$\$'), contains('<div class="math math-display">\\sum x</div>'));
    });

    test('价格文本不当成公式', () {
      expect(html(r'花了 $5 和 $10'), isNot(contains('math')));
    });

    test('代码里的 \$ 不受影响', () {
      expect(html(r'`$x$`'), contains(r'<code>$x$</code>'));
    });

    test('高亮与双链', () {
      expect(html('==重点=='), contains('<mark>重点</mark>'));
      expect(html('[[笔记|显示]]'), contains('href="%E7%AC%94%E8%AE%B0.md"'));
      expect(html('[[a#小节]]'), contains('a.md#'));
    });

    test('GFM：表格、任务、删除线、脚注、提示块', () {
      final out = html('| a |\n|---|\n| 1 |\n\n- [x] t\n\n~~d~~ x[^1]\n\n> [!WARNING]\n> w\n\n[^1]: n');
      expect(out, contains('<table>'));
      expect(out, contains('checkbox'));
      expect(out, contains('<del>d</del>'));
      expect(out, contains('footnote'));
      expect(out, contains('markdown-alert-warning'));
    });

    test('预览解析不转义 HTML 实体', () {
      final nodes = parse('a & b');
      expect(nodes.first.textContent, 'a & b');
    });
  });

  group('TeX 可读化', () {
    test('常见命令', () {
      expect(TexPrettifier.prettify(r'\alpha^2 + \frac{a}{b} \le \sqrt{x}'), 'α² + (a)/(b) ≤ √(x)');
      expect(TexPrettifier.prettify(r'x_{i}'), 'xᵢ');
    });
  });

  group('HTML 导出', () {
    test('完整文档：标题、目录、Mermaid 保留源码，且无 CDN 脚本', () {
      const source = '---\ntitle: 导出测试\n---\n[TOC]\n\n# 第一章\n\n\$x\$\n\n```mermaid\ngraph TD\n```\n\n- [ ] t';
      final html = MarkdownHtmlExporter.renderDocument(source, title: 'fallback');
      expect(html, contains('<title>导出测试</title>'));
      expect(html, contains('<h1 id="第一章">'));
      expect(html, contains('href="#%E7%AC%AC%E4%B8%80%E7%AB%A0"'));
      // 离线：Mermaid 只保留可读源码，不再加载 mermaid.js / KaTeX。
      expect(html, contains('<pre class="mermaid">'));
      expect(html, isNot(contains('katex')));
      expect(html, isNot(contains('<script')));
      expect(html, contains('checkbox" disabled'));
      expect(html, isNot(contains('title: 导出测试')));
    });

    test('正文里的 HTML 特殊字符被转义', () {
      final body = MarkdownHtmlExporter.renderBody('a < b & c');
      expect(body, contains('a &lt; b &amp; c'));
    });
  });
}
