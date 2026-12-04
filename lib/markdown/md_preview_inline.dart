part of 'md_preview.dart';

final RegExp _htmlTag = RegExp(
  r'<!--[\s\S]*?-->|<(/?)([A-Za-z][A-Za-z0-9-]*)((?:\s+[^<>]*?)?)\s*(/?)>',
);
final RegExp _htmlAttr = RegExp(
  r'''([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
);

/// AST 和原始 HTML 的文本只在成为 TextSpan 时解码一次，之后绝不重新解析标签。
String decodeEntities(String text) =>
    MarkdownResourcePolicy.decodeHtmlAttribute(text);

/// 行内节点 → InlineSpan。
class _InlineRenderer {
  _InlineRenderer(this.blocks, this.style);

  final _BlockRenderer blocks;
  final TextStyle style;

  MarkdownPreviewState get state => blocks.state;
  ColorScheme get scheme => blocks.scheme;

  _InlineRenderer _with(TextStyle next) => _InlineRenderer(blocks, next);

  List<InlineSpan> children(md.Element element) =>
      nodes(element.children ?? const []);

  List<InlineSpan> nodes(List<md.Node> nodes, {GestureRecognizer? link}) {
    final out = <InlineSpan>[];
    for (final node in nodes) {
      out.addAll(this.node(node, link: link));
    }
    return out;
  }

  TextStyle get codeStyle => style.copyWith(
    fontFamily: EditorFonts.bundledFamily,
    fontSize: style.fontSize! * 0.88,
    color: blocks.dark ? const Color(0xFFE5A36B) : const Color(0xFFB4361B),
    backgroundColor: scheme.surfaceContainerHighest.withValues(
      alpha: blocks.dark ? 0.7 : 0.8,
    ),
  );

  List<InlineSpan> node(md.Node node, {GestureRecognizer? link}) {
    if (node is md.Text) {
      var text = node.text;
      if (state.widget.strictLineBreaks) {
        text = text.replaceAll(RegExp(r'[ \t]*\n[ \t]*'), ' ');
      }
      return html(text, link: link);
    }
    if (node is! md.Element) return const [];
    switch (node.tag) {
      case 'strong':
        return _with(
          style.copyWith(fontWeight: FontWeight.w700),
        ).nodes(node.children ?? const [], link: link);
      case 'em':
        return _with(
          style.copyWith(fontStyle: FontStyle.italic),
        ).nodes(node.children ?? const [], link: link);
      case 'del':
        return _with(
          style.copyWith(
            decoration: TextDecoration.lineThrough,
            decorationColor: style.color,
          ),
        ).nodes(node.children ?? const [], link: link);
      case 'mark':
        return _with(
          style.copyWith(
            backgroundColor: blocks.dark
                ? const Color(0x66B58900)
                : const Color(0xFFFFF2A8),
          ),
        ).nodes(node.children ?? const [], link: link);
      case 'code':
        return [
          TextSpan(
            text: decodeEntities(node.textContent),
            style: codeStyle,
            recognizer: link,
          ),
        ];
      case 'a':
        final cls = node.attributes['class'] ?? '';
        if (cls.contains('footnote-backref')) return const [];
        final href = node.attributes['href'] ?? '';
        final recognizer = state._recognizer(href);
        final linkStyle = style.copyWith(
          color: scheme.primary,
          decoration: cls.contains('wikilink')
              ? TextDecoration.none
              : TextDecoration.underline,
          decorationColor: scheme.primary.withValues(alpha: 0.5),
        );
        return _with(
          linkStyle,
        ).nodes(node.children ?? const [], link: recognizer);
      case 'sup' when (node.attributes['class'] ?? '').contains('footnote-ref'):
        final anchor = node.children?.whereType<md.Element>().firstOrNull;
        final href = anchor?.attributes['href'] ?? '';
        return [
          TextSpan(
            text: '[${decodeEntities(node.textContent)}]',
            style: style.copyWith(
              color: scheme.primary,
              fontSize: style.fontSize! * 0.78,
            ),
            recognizer: state._recognizer(href),
          ),
        ];
      case 'img':
        return [
          image(
            node.attributes['src'] ?? '',
            decodeEntities(node.attributes['alt'] ?? ''),
            link: link,
          ),
        ];
      case 'br':
        return [const TextSpan(text: '\n')];
      case 'input':
        return [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _TaskCheckbox(
              state: state,
              index: state._taskIndex++,
              checked: node.attributes['checked'] == 'true',
              size: style.fontSize!,
            ),
          ),
        ];
      case 'span' when (node.attributes['class'] ?? '').contains('math-inline'):
        return [
          TextSpan(
            text: TexPrettifier.prettify(decodeEntities(node.textContent)),
            style: style.copyWith(
              fontStyle: FontStyle.italic,
              fontFamilyFallback: const [
                'Cambria Math',
                'STIX Two Math',
                'serif',
              ],
              color: blocks.dark
                  ? const Color(0xFFD7B8F3)
                  : const Color(0xFF6F42C1),
            ),
          ),
        ];
      default:
        return nodes(node.children ?? const [], link: link);
    }
  }

  /// 普通文本；其中夹带的原始 HTML 做最小化处理：
  /// `<br>` 换行、`<img>` 出图、`<b>/<i>/<u>/<s>/<code>/<mark>/<kbd>` 在同一段内生效，其余标签丢弃。
  List<InlineSpan> html(String raw, {GestureRecognizer? link}) {
    if (!raw.contains('<') && !raw.contains('&')) {
      return [TextSpan(text: raw, style: style, recognizer: link)];
    }
    final out = <InlineSpan>[];
    final stack = <String>[];
    TextStyle current() {
      var s = style;
      for (final tag in stack) {
        s = switch (tag) {
          'b' || 'strong' => s.copyWith(fontWeight: FontWeight.w700),
          'i' || 'em' => s.copyWith(fontStyle: FontStyle.italic),
          'u' || 'ins' => s.copyWith(decoration: TextDecoration.underline),
          's' ||
          'del' ||
          'strike' => s.copyWith(decoration: TextDecoration.lineThrough),
          'code' || 'kbd' || 'samp' => _with(s).codeStyle,
          'mark' => s.copyWith(
            backgroundColor: blocks.dark
                ? const Color(0x66B58900)
                : const Color(0xFFFFF2A8),
          ),
          'small' || 'sub' || 'sup' => s.copyWith(fontSize: s.fontSize! * 0.8),
          'h1' || 'h2' || 'h3' => s.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: s.fontSize! * 1.3,
          ),
          _ => s,
        };
      }
      return s;
    }

    void text(String value) {
      if (value.isEmpty) return;
      out.add(
        TextSpan(
          text: decodeEntities(value),
          style: current(),
          recognizer: link,
        ),
      );
    }

    var cursor = 0;
    for (final m in _htmlTag.allMatches(raw)) {
      text(raw.substring(cursor, m.start));
      cursor = m.end;
      final name = m.group(2)?.toLowerCase();
      if (name == null) continue; // 注释
      final closing = m.group(1) == '/';
      if (name == 'br') {
        out.add(const TextSpan(text: '\n'));
      } else if (name == 'img' && !closing) {
        final attrs = _attrs(m.group(3) ?? '');
        final widthAttr = double.tryParse(
          (attrs['width'] ?? '').replaceAll('px', ''),
        );
        out.add(
          image(
            attrs['src'] ?? '',
            attrs['alt'] ?? '',
            link: link,
            width: widthAttr,
          ),
        );
      } else if (name == 'hr') {
        out.add(const TextSpan(text: '\n────────\n'));
      } else if ((name == 'p' ||
              name == 'div' ||
              name == 'li' ||
              name == 'tr') &&
          closing) {
        out.add(const TextSpan(text: '\n'));
      } else if (closing) {
        final at = stack.lastIndexOf(name);
        if (at >= 0) stack.removeRange(at, stack.length);
      } else if (m.group(4) != '/') {
        stack.add(name);
      }
    }
    text(raw.substring(cursor));
    return out;
  }

  static Map<String, String> _attrs(String source) => {
    for (final m in _htmlAttr.allMatches(source))
      m.group(1)!.toLowerCase(): MarkdownResourcePolicy.decodeHtmlAttribute(
        m.group(2) ?? m.group(3) ?? m.group(4) ?? '',
      ),
  };

  InlineSpan image(
    String src,
    String alt, {
    GestureRecognizer? link,
    double? width,
  }) {
    final onTap = link is TapGestureRecognizer ? link.onTap : null;
    return WidgetSpan(
      alignment: PlaceholderAlignment.bottom,
      child:
          state.widget.imageBuilder?.call(src, alt, width, onTap) ??
          _PreviewImage(
            src: src,
            alt: alt,
            baseDirectory: state.widget.baseDirectory,
            width: width,
            fallbackStyle: style,
            onTap: onTap,
          ),
    );
  }
}
