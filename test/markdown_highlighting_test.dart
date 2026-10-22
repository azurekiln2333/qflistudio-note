import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_code_highlight.dart';

void main() {
  const examples = {
    'c': '#include <stdio.h>\nint main(void) { return 0; }',
    'C++': '#include <vector>\nint main() { std::vector<int> a; }',
    'lua': 'local count = 42\nprint(count)',
    'shell': 'if [ -f note.md ]; then echo "local"; fi',
    'rust': 'fn main() { let count: i32 = 42; }',
    'go': 'package main\nfunc main() { println(42) }',
    'java': 'public class Main { public static void main(String[] args) {} }',
    'html': '<article class="note">Hello</article>',
    'css': 'article { color: #ff0000; }',
    'js': 'const count = 42; console.log(count);',
    'python': 'def main():\n    print("offline")',
    'dart': 'void main() { final count = 42; print(count); }',
    'sql': 'SELECT name FROM notes WHERE id = 42;',
    'json': '{"offline": true, "count": 42}',
    'markdown': '# Note\n\n**Offline**',
    'arkts': 'const count: number = 42;',
  };

  bool hasColor(InlineSpan span) =>
      span.style?.color != null ||
      (span is TextSpan && (span.children?.any(hasColor) ?? false));

  for (final example in examples.entries) {
    test(
      '${example.key} code fence preserves source and emits token colors',
      () {
        final span = CodeHighlighter.span(
          example.value,
          example.key,
          const TextStyle(),
          Brightness.light,
        );
        expect(span.toPlainText(), example.value);
        expect(CodeHighlighter.resolve(example.key), isNotNull);
        expect(
          hasColor(span),
          isTrue,
          reason: 'A silent plain-text fallback is not highlighting.',
        );
      },
    );
  }
}
