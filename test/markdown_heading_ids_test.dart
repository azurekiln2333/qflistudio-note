import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_note/markdown/md_diagnostics.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/markdown/md_syntax.dart';
import 'package:qfli_note/workspace/markdown_tools.dart';

void main() {
  test(
    'generated HTML TOC preserves literal entity text in decoded titles',
    () {
      const source = '[TOC]\n\n# A &amp;amp; B\n\n# A &amp;lt;B&amp;gt;';
      final html = MarkdownHtmlExporter.renderBody(source);
      expect(html, contains('<a href="#a-amp-b">A &amp;amp; B</a>'));
      expect(html, contains('<a href="#a-ltbgt">A &amp;lt;B&amp;gt;</a>'));
    },
  );
  group('unique shared heading anchors', () {
    final cases = <String, List<String>>{
      '# A\n# A\n# A-1': ['a', 'a-1', 'a-1-1'],
      '# A\n# A-1\n# A': ['a', 'a-1', 'a-2'],
      '# A-1\n# A\n# A\n# A-1-1\n# A-1': ['a-1', 'a', 'a-2', 'a-1-1', 'a-1-2'],
      '# !!!\n# section\n# section-1\n# !!!': [
        'section',
        'section-1',
        'section-1-1',
        'section-2',
      ],
      '# 安装\n## 安装\n# 安装-1': ['安装', '安装-1', '安装-1-1'],
    };

    for (final entry in cases.entries) {
      test(
        'never reuses an emitted id: ${entry.key.replaceAll('\n', ', ')}',
        () {
          final nodes = MarkdownParser.parse(entry.key);
          final headings = assignHeadingIds(nodes);
          final ids = headings.map((heading) => heading.id).toList();
          expect(ids, entry.value);
          expect(ids.toSet(), hasLength(ids.length));
          expect(assignHeadingIds(nodes).map((heading) => heading.id), ids);
          expect(
            nodes.whereType<md.Element>().map((node) => node.attributes['id']),
            ids,
          );
        },
      );
    }

    test('only top-level headings consume ids', () {
      const source = '> # A\n\n- # A\n\n# A\n\n```\n# A\n```\n\n# A';
      expect(
        assignHeadingIds(
          MarkdownParser.parse(source),
        ).map((heading) => heading.id),
        ['a', 'a-1'],
      );
    });

    test('encoded HTML titles are decoded exactly once', () {
      const source =
          '# A &amp; B\n\n# A &amp;amp; B\n\n# A &lt;B&gt;\n\n# A &amp;lt;B&amp;gt;';
      final raw = assignHeadingIds(MarkdownParser.parse(source));
      final encoded = assignHeadingIds(
        MarkdownParser.parse(source, forHtml: true),
        encodedHtml: true,
      );
      expect(raw.map((heading) => heading.title), [
        'A & B',
        'A &amp; B',
        'A <B>',
        'A &lt;B&gt;',
      ]);
      expect(
        encoded.map((heading) => heading.title),
        raw.map((heading) => heading.title),
      );
      expect(
        encoded.map((heading) => heading.id),
        raw.map((heading) => heading.id),
      );
      expect(raw.map((heading) => heading.id), [
        'a--b',
        'a-amp-b',
        'a-b',
        'a-ltbgt',
      ]);
    });

    test(
      'duplicate heading messages name the actual allocated id after collisions',
      () {
        const source = '# A\n\n# A-1\n\n# A\n\n# A-1';
        final findings = MarkdownDiagnostics.analyze(source)
            .where(
              (finding) =>
                  finding.code == MarkdownDiagnostic.duplicateHeadingCode,
            )
            .toList();
        expect(findings, hasLength(2));
        expect(findings[0].message, contains('#a-2，'));
        expect(findings[1].message, contains('#a-1-1，'));
      },
    );

    test(
      'export, generated TOC and source diagnostics use every emitted id',
      () {
        const headings = '# A\n\n# A\n\n# A-1\n\n# A-1-1\n\n# A';
        final ids = assignHeadingIds(
          MarkdownParser.parse(headings),
        ).map((heading) => heading.id).toList();
        final links = ids.map((id) => '[jump](#$id)').join(' ');
        final source = '$links\n\n[TOC]\n\n$headings';
        final html = MarkdownHtmlExporter.renderBody(source);
        final toc = MarkdownToolkit.buildToc(headings);
        final actual = RegExp(
          r'<h[1-6] id="([^"]+)"',
        ).allMatches(html).map((match) => match.group(1));
        expect(actual, ids);
        for (final id in ids) {
          expect(toc, contains('](#$id)'));
          expect(html, contains('href="#$id"'));
        }
        final findings =
            MarkdownDiagnostics.analyze('$source\n\n[missing](#a-99)').where(
              (finding) => finding.code == MarkdownDiagnostic.brokenAnchorCode,
            );
        expect(findings, hasLength(1));
        expect(findings.single.message, contains('a-99'));
      },
    );

    testWidgets(
      'entity heading titles agree across preview, export, TOC and diagnostics',
      (tester) async {
        const source =
            '# A &amp; B\n\n# A &amp;amp; B\n\n# A &lt;B&gt;\n\n# A &amp;lt;B&amp;gt;';
        const expected = ['a--b', 'a-amp-b', 'a-b', 'a-ltbgt'];
        final key = GlobalKey<MarkdownPreviewState>();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MarkdownPreview(key: key, source: source),
            ),
          ),
        );
        expect(
          key.currentState!.headings.map((heading) => heading.id),
          expected,
        );
        final html = MarkdownHtmlExporter.renderBody(source);
        final actual = RegExp(
          r'<h[1-6] id="([^"]+)"',
        ).allMatches(html).map((match) => match.group(1));
        expect(actual, expected);
        final toc = MarkdownToolkit.buildToc(source);
        for (final id in expected) {
          expect(toc, contains('](#$id)'));
        }
        final links = expected.map((id) => '[jump](#$id)').join(' ');
        expect(
          MarkdownDiagnostics.analyze('$links\n\n$source').where(
            (finding) => finding.code == MarkdownDiagnostic.brokenAnchorCode,
          ),
          isEmpty,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preview headings match export and tools through prefix collisions',
      (tester) async {
        const source = '# A\n\n# A\n\n# A-1\n\n# A-1-1\n\n# A';
        final key = GlobalKey<MarkdownPreviewState>();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MarkdownPreview(key: key, source: source),
            ),
          ),
        );
        final ids = key.currentState!.headings
            .map((heading) => heading.id)
            .toList();
        expect(ids, ['a', 'a-1', 'a-1-1', 'a-1-1-1', 'a-2']);
        final html = MarkdownHtmlExporter.renderBody(source);
        for (final id in ids) {
          expect(html, contains('id="$id"'));
          expect(MarkdownToolkit.buildToc(source), contains('](#$id)'));
          expect(key.currentState!.scrollToAnchor(id), isTrue);
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull);
      },
    );
  });
}
