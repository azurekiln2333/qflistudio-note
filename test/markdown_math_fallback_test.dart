import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/markdown/md_syntax.dart';

void main() {
  group('unsupported TeX environment fallback', () {
    const environments = <String>[
      r'\begin{matrix} a & b \\ c & d \end{matrix}',
      r'\begin{pmatrix} \alpha^{2} & \frac{1}{2} \\ x_i & \sqrt{x} \end{pmatrix}',
      r'x^2 + \begin{aligned} a &= b \\ c &= d \end{aligned} + \alpha',
      '\\begin{cases}\n x^{2} & x > 0 \\\\\n 0 & x \\le 0\n\\end{cases}',
      r'\begin{outer}\begin{matrix} {a} & {b} \end{matrix}\end{outer}',
      r'\begin {custom*}{argument} \unknown{nested{groups}} \end {custom*}',
      r'\begin{matrix} a & b',
      r'\begin{matrix} a & b \end{array}',
      r'\end{matrix}',
    ];

    for (var i = 0; i < environments.length; i++) {
      test('preserves complete environment source $i', () {
        final source = environments[i];
        expect(TexPrettifier.prettify(source), source);
      });
    }

    testWidgets(
      'preview displays the matrix source without losing delimiters',
      (tester) async {
        const tex = r'\begin{matrix} a & b \\ c & d \end{matrix}';
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: MarkdownPreview(source: '\$\$\n$tex\n\$\$')),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text(tex), findsOneWidget);
        expect(find.textContaining(r'\beginmatrix'), findsNothing);
      },
    );

    test('offline HTML preserves TeX and escapes markup characters', () {
      const source =
          '\$\$\n\\begin{matrix} a < b & c \\\\ d & e \\end{matrix}\n\$\$';
      final html = MarkdownHtmlExporter.renderDocument(source, title: 'matrix');
      expect(
        html,
        contains(r'\begin{matrix} a &lt; b &amp; c \\ d &amp; e \end{matrix}'),
      );
      expect(html, isNot(contains('<script')));
      expect(html, isNot(contains('cdn.jsdelivr')));
    });
  });

  group('supported Unicode math formatting remains unchanged', () {
    const cases = <String, String>{
      r'\alpha^2 + \frac{a}{b} \le \sqrt{x}': 'α² + (a)/(b) ≤ √(x)',
      r'x_{i} + y^{n}': 'xᵢ + yⁿ',
      r'\alpha \le \beta \to \gamma': 'α ≤ β → γ',
      r'\sum_{i=1}^{n} i = \frac{n(n+1)}{2}': '∑ᵢ₌₁ⁿ i = (n(n+1))/(2)',
      r'\frac{1}{\sqrt{x}}': '(1)/(√(x))',
      r'\text{area} = x^{2}': 'area = x²',
      r'\left(x + y\right)\,\times\;z': '(x + y) × z',
      r'x_{total} + y^{abc}': 'x_(total) + y^(abc)',
      r'a \\ b': 'a \n b',
    };
    for (final entry in cases.entries) {
      test(entry.key, () {
        expect(TexPrettifier.prettify(entry.key), entry.value);
      });
    }
  });
}
