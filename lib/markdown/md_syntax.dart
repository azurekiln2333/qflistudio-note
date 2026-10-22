import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

/// 解析入口：GFM（表格、任务列表、删除线、脚注、提示块、Emoji、标题锚点）
/// 加上笔记类编辑器常见的扩展：`$…$` / `$$…$$` 数学、`==高亮==`、`[[双链]]`。
abstract final class MarkdownParser {
  static List<md.Node> parse(String source, {bool forHtml = false}) {
    final document = md.Document(
      extensionSet: md.ExtensionSet.gitHubWeb,
      blockSyntaxes: const [MathBlockSyntax()],
      inlineSyntaxes: [MathInlineSyntax(), HighlightSyntax(), WikiLinkSyntax()],
      encodeHtml: forHtml,
    );
    return document.parse(source.replaceAll('\r\n', '\n'));
  }
}

String _escape(md.Document document, String text) =>
    document.encodeHtml ? const HtmlEscape(HtmlEscapeMode.element).convert(text) : text;

/// `$$` 独占一行（或 `$$ … $$` 写在同一行）的块级公式。
class MathBlockSyntax extends md.BlockSyntax {
  const MathBlockSyntax();

  static final RegExp _start = RegExp(r'^ {0,3}\$\$(.*)$');

  @override
  RegExp get pattern => _start;

  @override
  md.Node? parse(md.BlockParser parser) {
    final first = _start.firstMatch(parser.current.content)!.group(1)!;
    final buffer = <String>[];
    final trimmed = first.trim();
    if (trimmed.length > 2 && trimmed.endsWith(r'$$')) {
      parser.advance();
      return _node(parser, trimmed.substring(0, trimmed.length - 2));
    }
    if (trimmed.isNotEmpty) buffer.add(first);
    parser.advance();
    while (!parser.isDone) {
      final line = parser.current.content;
      final end = line.indexOf(r'$$');
      if (end >= 0) {
        final before = line.substring(0, end);
        if (before.trim().isNotEmpty) buffer.add(before);
        parser.advance();
        break;
      }
      buffer.add(line);
      parser.advance();
    }
    return _node(parser, buffer.join('\n'));
  }

  md.Node _node(md.BlockParser parser, String tex) {
    final element = md.Element('div', [md.Text(_escape(parser.document, tex.trim()))]);
    element.attributes['class'] = 'math math-display';
    return element;
  }
}

/// 行内公式 `$x^2$`。首尾不能是空白、结尾 `$` 后不能紧跟数字，
/// 这样 `$5 和 $10` 这类价格文本不会被误识别（与 Pandoc 规则一致）。
class MathInlineSyntax extends md.InlineSyntax {
  MathInlineSyntax() : super(r'\$(?!\$)((?:\\\$|[^$\n])+?)(?<!\s)\$(?!\d)', startCharacter: 0x24);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final tex = match.group(1)!;
    if (tex.startsWith(' ')) {
      parser.addNode(md.Text(match.group(0)!));
      return true;
    }
    final element = md.Element('span', [md.Text(_escape(parser.document, tex))]);
    element.attributes['class'] = 'math math-inline';
    parser.addNode(element);
    return true;
  }
}

/// `==高亮==`（Typora / Obsidian 语法）→ `<mark>`。
class HighlightSyntax extends md.InlineSyntax {
  HighlightSyntax() : super(r'==(?=\S)([^\n]+?)(?<=\S)==', startCharacter: 0x3D);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element('mark', [md.Text(_escape(parser.document, match.group(1)!))]));
    return true;
  }
}

/// `[[笔记]]` / `[[笔记|显示文字]]` / `[[笔记#标题]]`（Obsidian 双链）→ 相对链接。
class WikiLinkSyntax extends md.InlineSyntax {
  WikiLinkSyntax() : super(r'\[\[([^\[\]\n|#]+)(#[^\[\]\n|]+)?(?:\|([^\[\]\n]+))?\]\]', startCharacter: 0x5B);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final target = match.group(1)!.trim();
    final heading = match.group(2);
    final label = match.group(3)?.trim() ?? target;
    final file = RegExp(r'\.(md|markdown)$', caseSensitive: false).hasMatch(target)
        ? target
        : '$target.md';
    final anchor = heading == null ? '' : '#${heading.substring(1).trim()}';
    final element = md.Element('a', [md.Text(_escape(parser.document, label))]);
    element.attributes['href'] = Uri.encodeFull('$file$anchor');
    element.attributes['class'] = 'wikilink';
    parser.addNode(element);
    return true;
  }
}

/// 没有 KaTeX 运行时的平台上，把常见 TeX 命令换成 Unicode，让公式至少可读。
abstract final class TexPrettifier {
  static const Map<String, String> _symbols = {
    'alpha': 'α', 'beta': 'β', 'gamma': 'γ', 'delta': 'δ', 'epsilon': 'ε',
    'varepsilon': 'ε', 'zeta': 'ζ', 'eta': 'η', 'theta': 'θ', 'iota': 'ι',
    'kappa': 'κ', 'lambda': 'λ', 'mu': 'μ', 'nu': 'ν', 'xi': 'ξ', 'pi': 'π',
    'rho': 'ρ', 'sigma': 'σ', 'tau': 'τ', 'upsilon': 'υ', 'phi': 'φ',
    'varphi': 'φ', 'chi': 'χ', 'psi': 'ψ', 'omega': 'ω',
    'Gamma': 'Γ', 'Delta': 'Δ', 'Theta': 'Θ', 'Lambda': 'Λ', 'Xi': 'Ξ',
    'Pi': 'Π', 'Sigma': 'Σ', 'Phi': 'Φ', 'Psi': 'Ψ', 'Omega': 'Ω',
    'times': '×', 'cdot': '·', 'div': '÷', 'pm': '±', 'mp': '∓',
    'le': '≤', 'leq': '≤', 'ge': '≥', 'geq': '≥', 'neq': '≠', 'ne': '≠',
    'approx': '≈', 'equiv': '≡', 'sim': '∼', 'propto': '∝',
    'infty': '∞', 'partial': '∂', 'nabla': '∇', 'sum': '∑', 'prod': '∏',
    'int': '∫', 'iint': '∬', 'oint': '∮', 'to': '→', 'rightarrow': '→',
    'leftarrow': '←', 'Rightarrow': '⇒', 'Leftarrow': '⇐',
    'leftrightarrow': '↔', 'Leftrightarrow': '⇔', 'mapsto': '↦',
    'in': '∈', 'notin': '∉', 'subset': '⊂', 'subseteq': '⊆', 'supset': '⊃',
    'cup': '∪', 'cap': '∩', 'emptyset': '∅', 'forall': '∀', 'exists': '∃',
    'neg': '¬', 'land': '∧', 'lor': '∨', 'angle': '∠', 'degree': '°',
    'circ': '∘', 'ldots': '…', 'cdots': '⋯', 'dots': '…', 'quad': '  ',
    'qquad': '    ', 'lim': 'lim', 'log': 'log', 'ln': 'ln', 'sin': 'sin',
    'cos': 'cos', 'tan': 'tan', 'max': 'max', 'min': 'min',
  };
  static const Map<String, String> _sup = {
    '0': '⁰', '1': '¹', '2': '²', '3': '³', '4': '⁴', '5': '⁵', '6': '⁶',
    '7': '⁷', '8': '⁸', '9': '⁹', '+': '⁺', '-': '⁻', '=': '⁼', '(': '⁽',
    ')': '⁾', 'n': 'ⁿ', 'i': 'ⁱ', 'x': 'ˣ', 'T': 'ᵀ',
  };
  static const Map<String, String> _sub = {
    '0': '₀', '1': '₁', '2': '₂', '3': '₃', '4': '₄', '5': '₅', '6': '₆',
    '7': '₇', '8': '₈', '9': '₉', '+': '₊', '-': '₋', '=': '₌', '(': '₍',
    ')': '₎', 'i': 'ᵢ', 'j': 'ⱼ', 'n': 'ₙ', 'k': 'ₖ', 'x': 'ₓ', 'a': 'ₐ',
    'e': 'ₑ', 'o': 'ₒ', 'm': 'ₘ', 't': 'ₜ',
  };

  static String _script(String body, Map<String, String> table, String fallback) {
    final chars = body.split('');
    if (chars.every(table.containsKey)) return chars.map((c) => table[c]).join();
    return '$fallback($body)';
  }

  static String prettify(String tex) {
    // This fallback does not implement TeX environments. Preserve the complete
    // formula instead of partially rewriting commands, row separators or
    // grouping braces inside matrices/aligned/custom environments. An unmatched
    // begin/end marker should remain readable and editable in exactly the same
    // way, rather than hiding the source error through a lossy conversion.
    if (RegExp(r'\\(?:begin|end)\s*\{').hasMatch(tex)) return tex;
    var out = tex;
    // \frac{a}{b} / \sqrt{x} 可能嵌套，重复替换直到稳定。
    for (var i = 0; i < 4; i++) {
      final before = out;
      out = out.replaceAllMapped(
        RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'),
        (m) => '(${m.group(1)})/(${m.group(2)})',
      );
      out = out.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]*)\}'), (m) => '√(${m.group(1)})');
      out = out.replaceAllMapped(
        RegExp(r'\\(?:text|mathrm|mathbf|mathit|operatorname|boldsymbol)\{([^{}]*)\}'),
        (m) => m.group(1)!,
      );
      if (out == before) break;
    }
    out = out.replaceAllMapped(RegExp(r'\\([A-Za-z]+)'), (m) => _symbols[m.group(1)] ?? m.group(0)!);
    out = out.replaceAllMapped(RegExp(r'\^\{([^{}]*)\}|\^(.)'), (m) {
      return _script(m.group(1) ?? m.group(2)!, _sup, '^');
    });
    out = out.replaceAllMapped(RegExp(r'_\{([^{}]*)\}|_(.)'), (m) {
      return _script(m.group(1) ?? m.group(2)!, _sub, '_');
    });
    out = out
        .replaceAll(r'\left', '')
        .replaceAll(r'\right', '')
        .replaceAll(r'\,', ' ')
        .replaceAll(r'\;', ' ')
        .replaceAll(r'\!', '')
        .replaceAll(r'\\', '\n')
        .replaceAll('{', '')
        .replaceAll('}', '');
    return out;
  }
}
