import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/content/note_content.dart';
import 'package:qfli_note/markdown/md_code_highlight.dart';

/// 基础样式不带颜色，所以 span 上出现颜色只能来自语法标记。
/// 这样断言就能区分「真的高亮了」和「静默退回纯文本」。
bool _hasColor(InlineSpan span) =>
    span.style?.color != null ||
    (span is TextSpan && (span.children?.any(_hasColor) ?? false));

void main() {
  // 别名与短标签：围栏里常见的写法，解析后落到规范语言。
  const aliasExamples = {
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

  // 29 种规范语言各一份样例。
  // 每份都含字符串、注释或关键字等至少一种真正的语法标记。
  // 确保断言是在验证取色而不仅是名字解析。
  const canonicalExamples = {
    'bash': 'if [ -f note.md ]; then echo "local"; fi',
    'c': '#include <stdio.h>\nint main(void) { printf("local"); return 0; }',
    'cpp': '#include <vector>\nint main() { std::cout << "local"; return 0; }',
    'csharp': 'public static int Add(int a, int b) => a + b;',
    'css': 'article { color: #ff0000; }',
    'dart': 'void main() { final name = "offline"; print(name); }',
    'diff': '- 旧标题\n+ 新标题\n 未改动',
    'dockerfile': 'FROM alpine\nRUN echo "local"',
    'go': 'package main\nfunc main() { println("local") }',
    'ini': '[note]\ntheme = "light"\nautosave = true',
    'java': 'public class Main { public static void main(String[] a) { } }',
    'javascript': 'const name = "offline"; console.log(name);',
    'json': '{"offline": true, "count": 42}',
    'kotlin': r'fun greet(name: String) = "local $name"',
    'lua': 'local count = 42\nprint("local")',
    'makefile': 'build:\n\techo "local"',
    'markdown': '# Note\n\n**Offline**',
    'objectivec': 'NSString *name = @"local";',
    'php': '<?php echo "local"; ?>',
    'powershell': 'Write-Output "local" # 统计',
    'python': 'def main():\n    print("local")',
    'ruby': 'puts "local" # note',
    'rust': 'fn main() { let name = "local"; }',
    'scala': 'val msg = "local" // note',
    'sql': 'SELECT name FROM notes WHERE id = 42;',
    'swift': 'struct Note { let name: String = "local" }',
    'typescript': 'interface Note { id: number }',
    'xml': '<article class="note">Hello</article>',
    'yaml': 'note:\n  theme: "light"\n  count: 42',
  };

  group('别名样例保留取色', () {
    for (final example in aliasExamples.entries) {
      test('${example.key} 保留原文并取到语法颜色', () {
        final span = CodeHighlighter.span(
          example.value,
          example.key,
          const TextStyle(),
          Brightness.light,
        );
        expect(span.toPlainText(), example.value);
        expect(CodeHighlighter.resolve(example.key), isNotNull);
        expect(
          _hasColor(span),
          isTrue,
          reason: '静默退回纯文本不算高亮。',
        );
      });
    }
  });

  group('29 种规范语言逐个验证', () {
    test('规范语言集合与样例表一致', () {
      expect(
        canonicalExamples.keys.toSet(),
        noteCanonicalFenceLanguages,
        reason: '新增规范语言必须同时补样例。',
      );
    });

    for (final example in canonicalExamples.entries) {
      test('${example.key} 保留原文并取到语法颜色', () {
        final span = CodeHighlighter.span(
          example.value,
          example.key,
          const TextStyle(),
          Brightness.light,
        );
        // 原文保真：高亮不得增删字符。
        expect(span.toPlainText(), example.value);
        // 名字解析命中规范语言本身。
        expect(CodeHighlighter.resolve(example.key), example.key);
        // 真的取到颜色，排除 try/catch 静默退回。
        expect(
          _hasColor(span),
          isTrue,
          reason: '${example.key} 没有取到任何语法颜色。',
        );
      });
    }

    test('深色主题同样取到颜色', () {
      for (final example in canonicalExamples.entries) {
        final span = CodeHighlighter.span(
          example.value,
          example.key,
          const TextStyle(),
          Brightness.dark,
        );
        expect(span.toPlainText(), example.value);
        expect(
          _hasColor(span),
          isTrue,
          reason: '${example.key} 在深色主题下没有取到颜色。',
        );
      }
    });
  });

  group('退回纯文本', () {
    test('未知语言按纯文本显示', () {
      const source = 'let name = "offline";';
      final span = CodeHighlighter.span(
        source,
        'not-a-language',
        const TextStyle(),
        Brightness.light,
      );
      expect(CodeHighlighter.resolve('not-a-language'), isNull);
      expect(span.toPlainText(), source);
      expect(_hasColor(span), isFalse);
    });

    test('空语言名按纯文本显示', () {
      const source = 'plain text';
      for (final language in <String?>[null, '', '   ']) {
        final span = CodeHighlighter.span(
          source,
          language,
          const TextStyle(),
          Brightness.light,
        );
        expect(CodeHighlighter.resolve(language), isNull);
        expect(span.toPlainText(), source);
        expect(_hasColor(span), isFalse);
      }
    });

    test('超长源码按纯文本显示且不丢字', () {
      final filler = List.filled(60001, 'x').join();
      final source = 'void main() {}\n$filler';
      final span = CodeHighlighter.span(
        source,
        'dart',
        const TextStyle(),
        Brightness.light,
      );
      expect(CodeHighlighter.resolve('dart'), isNotNull);
      expect(span.toPlainText(), source);
      expect(_hasColor(span), isFalse);
    });
  });
}
