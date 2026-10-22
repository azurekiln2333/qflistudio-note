part of 'md_preview.dart';

const Set<String> _blockTags = {
  'p',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'ul',
  'ol',
  'li',
  'blockquote',
  'pre',
  'table',
  'hr',
  'div',
  'section',
};

/// 块级节点 → Widget。
class _BlockRenderer {
  _BlockRenderer(this.state, this.context, this.base, {this.depth = 0});

  final MarkdownPreviewState state;
  final BuildContext context;
  final TextStyle base;
  final int depth;

  ThemeData get theme => Theme.of(context);
  ColorScheme get scheme => theme.colorScheme;
  bool get dark => scheme.brightness == Brightness.dark;
  double get gap => base.fontSize! * 0.9;

  _BlockRenderer nested(TextStyle style, {int? depth}) =>
      _BlockRenderer(state, context, style, depth: depth ?? this.depth);

  _InlineRenderer inline(TextStyle style) => _InlineRenderer(this, style);

  Widget _spaced(Widget child, {double? bottom}) => Padding(
    padding: EdgeInsets.only(bottom: bottom ?? gap),
    child: child,
  );

  Widget block(md.Node node, {bool topLevel = false}) {
    if (node is md.Text) {
      final text = node.text.trim();
      if (text.isEmpty) return const SizedBox.shrink();
      // 块级 HTML 在 AST 里是一整段原文。
      return _spaced(_richText(inline(base).html(text)));
    }
    if (node is! md.Element) return const SizedBox.shrink();
    final cls = node.attributes['class'] ?? '';
    switch (node.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        return _heading(node, topLevel: topLevel);
      case 'p':
        if (topLevel && isTocParagraph(node)) {
          return _spaced(_TocBlock(state: state, base: base));
        }
        return _spaced(_richText(inline(base).children(node)));
      case 'ul' || 'ol':
        return _spaced(_list(node));
      case 'blockquote':
        return _spaced(_quote(node));
      case 'pre':
        return _spaced(_code(node));
      case 'table':
        return _spaced(_table(node));
      case 'hr':
        return Padding(
          padding: EdgeInsets.symmetric(vertical: gap * 0.8),
          child: Divider(height: 2, thickness: 2, color: scheme.outlineVariant),
        );
      case 'section' when cls.contains('footnotes'):
        return _footnotes(node);
      case 'div' when cls.contains('markdown-alert'):
        return _spaced(_alert(node, cls));
      case 'div' when cls.contains('math-display'):
        return _spaced(
          _MathBlock(tex: decodeEntities(node.textContent), base: base),
        );
      default:
        return _column(node.children ?? const []);
    }
  }

  /// 一组子节点：连续的行内节点合并成一段文字，块级节点各自渲染。
  Widget _column(List<md.Node> nodes, {TextStyle? style}) {
    final textStyle = style ?? base;
    final children = <Widget>[];
    final pending = <md.Node>[];
    void flush() {
      if (pending.isEmpty) return;
      final spans = inline(textStyle).nodes(List.of(pending));
      pending.clear();
      if (spans.isEmpty) return;
      children.add(_richText(spans, style: textStyle));
    }

    for (final node in nodes) {
      if (node is md.Element && _blockTags.contains(node.tag)) {
        flush();
        children.add(nested(textStyle).block(node));
      } else {
        pending.add(node);
      }
    }
    flush();
    if (children.isEmpty) return const SizedBox.shrink();
    if (children.length == 1) return children.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _richText(List<InlineSpan> spans, {TextStyle? style}) {
    if (spans.isEmpty) return const SizedBox.shrink();
    return Text.rich(TextSpan(style: style ?? base, children: spans));
  }

  Widget _heading(md.Element node, {required bool topLevel}) {
    final level = int.parse(node.tag.substring(1));
    final size =
        base.fontSize! * const [2.0, 1.6, 1.3, 1.12, 1.0, 0.92][level - 1];
    final style = base.copyWith(
      fontSize: size,
      height: 1.35,
      fontWeight: level <= 2 ? FontWeight.w700 : FontWeight.w600,
      color: level == 6 ? scheme.onSurfaceVariant : scheme.onSurface,
    );
    final id = node.attributes['id'];
    final index = topLevel && id != null ? state._headingIndex[id] : null;
    Widget child = Text.rich(
      TextSpan(style: style, children: inline(style).children(node)),
    );
    if (level <= 2) {
      child = Container(
        padding: EdgeInsets.only(bottom: size * 0.25),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: child,
      );
    }
    return Padding(
      key: index == null ? null : state._headingKeys[index],
      padding: EdgeInsets.only(top: size * 0.7, bottom: size * 0.45),
      child: child,
    );
  }

  Widget _list(md.Element node) {
    final ordered = node.tag == 'ol';
    var number = int.tryParse(node.attributes['start'] ?? '') ?? 1;
    final bullets = const ['•', '◦', '▪'];
    final items = <Widget>[];
    for (final child in node.children ?? const <md.Node>[]) {
      if (child is! md.Element || child.tag != 'li') continue;
      // 解析结果会被缓存复用，这里只做拷贝，绝不改动 AST。
      var nodes = List<md.Node>.of(child.children ?? const []);
      Widget marker;
      var checked = false;
      md.Element? input;
      final first = nodes.firstOrNull;
      if (first is md.Element && first.tag == 'input') {
        input = first;
        nodes = nodes.sublist(1);
      } else if (first is md.Element && first.tag == 'p') {
        final inner = first.children?.firstOrNull;
        if (inner is md.Element && inner.tag == 'input') {
          // 松散列表：复选框包在段落里。
          input = inner;
          final copy = md.Element(first.tag, first.children!.sublist(1))
            ..attributes.addAll(first.attributes);
          nodes = [copy, ...nodes.sublist(1)];
        }
      }
      if (input != null) {
        checked = input.attributes['checked'] == 'true';
        marker = _TaskCheckbox(
          state: state,
          index: state._taskIndex++,
          checked: checked,
          size: base.fontSize!,
        );
      } else {
        final label = ordered ? '$number.' : bullets[depth % bullets.length];
        marker = Text(
          label,
          style: base.copyWith(
            color: ordered ? scheme.onSurfaceVariant : scheme.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
      }
      number++;
      final style = checked
          ? base.copyWith(
              color: scheme.onSurfaceVariant,
              decoration: TextDecoration.lineThrough,
              decorationColor: scheme.onSurfaceVariant,
            )
          : base;
      final content = nested(
        style,
        depth: depth + 1,
      )._column(nodes, style: style);
      items.add(
        Padding(
          padding: EdgeInsets.only(bottom: base.fontSize! * 0.2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: ordered ? base.fontSize! * 2.0 : base.fontSize! * 1.5,
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: EdgeInsets.only(right: base.fontSize! * 0.4),
                    child: marker,
                  ),
                ),
              ),
              Expanded(child: content),
            ],
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: items,
    );
  }

  Widget _quote(md.Element node) {
    final style = base.copyWith(color: scheme.onSurfaceVariant);
    return Container(
      padding: EdgeInsets.fromLTRB(base.fontSize!, 2, 4, 2),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(color: scheme.outlineVariant, width: 4),
        ),
      ),
      child: nested(style)._column(node.children ?? const [], style: style),
    );
  }

  Widget _alert(md.Element node, String cls) {
    final kind =
        RegExp(r'markdown-alert-(\w+)').firstMatch(cls)?.group(1) ?? 'note';
    final (Color color, IconData icon, String label) = switch (kind) {
      'tip' => (
        dark ? const Color(0xFF3FB950) : const Color(0xFF1A7F37),
        Icons.lightbulb_outline,
        '提示',
      ),
      'important' => (
        dark ? const Color(0xFFAB7DF8) : const Color(0xFF8250DF),
        Icons.report_outlined,
        '重要',
      ),
      'warning' => (
        dark ? const Color(0xFFD29922) : const Color(0xFF9A6700),
        Icons.warning_amber_outlined,
        '警告',
      ),
      'caution' => (
        dark ? const Color(0xFFF85149) : const Color(0xFFD1242F),
        Icons.dangerous_outlined,
        '注意',
      ),
      _ => (
        dark ? const Color(0xFF4493F8) : const Color(0xFF0969DA),
        Icons.info_outline,
        '说明',
      ),
    };
    final body = (node.children ?? const <md.Node>[])
        .where(
          (n) =>
              !(n is md.Element &&
                  (n.attributes['class'] ?? '').contains(
                    'markdown-alert-title',
                  )),
        )
        .toList();
    return Container(
      padding: EdgeInsets.fromLTRB(base.fontSize!, 8, 8, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.12 : 0.06),
        border: Border(left: BorderSide(color: color, width: 4)),
        borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(icon, size: base.fontSize! * 1.1, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: base.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          _column(body),
        ],
      ),
    );
  }

  Widget _code(md.Element node) {
    final code = node.children?.firstOrNull;
    final encodedLanguage = code is md.Element
        ? RegExp(
            r'language-(\S+)',
          ).firstMatch(code.attributes['class'] ?? '')?.group(1)
        : null;
    final language = encodedLanguage == null
        ? null
        : decodeEntities(encodedLanguage);
    var text = decodeEntities(node.textContent);
    if (text.endsWith('\n')) text = text.substring(0, text.length - 1);
    return _CodeBlock(code: text, language: language, base: base);
  }

  Widget _table(md.Element node) {
    final rows = <({List<md.Element> cells, bool header})>[];
    for (final section in node.children ?? const <md.Node>[]) {
      if (section is! md.Element) continue;
      final header = section.tag == 'thead';
      for (final row in section.children ?? const <md.Node>[]) {
        if (row is! md.Element || row.tag != 'tr') continue;
        rows.add((
          cells: [
            for (final c in row.children ?? const <md.Node>[])
              if (c is md.Element) c,
          ],
          header: header,
        ));
      }
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final columns = rows.fold<int>(0, (m, r) => math.max(m, r.cells.length));
    final border = BorderSide(color: scheme.outlineVariant);
    final stripe = scheme.surfaceContainerHighest.withValues(
      alpha: dark ? 0.35 : 0.5,
    );
    var bodyRow = 0;
    final tableRows = <TableRow>[];
    for (final row in rows) {
      final shaded = row.header || (bodyRow++).isOdd;
      tableRows.add(
        TableRow(
          decoration: BoxDecoration(color: shaded ? stripe : null),
          children: [
            for (var c = 0; c < columns; c++)
              c < row.cells.length
                  ? _cell(row.cells[c], row.header)
                  : const SizedBox.shrink(),
          ],
        ),
      );
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: TableBorder(
            top: border,
            bottom: border,
            left: border,
            right: border,
            horizontalInside: border,
            verticalInside: border,
            borderRadius: BorderRadius.circular(4),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: tableRows,
        ),
      ),
    );
  }

  Widget _cell(md.Element cell, bool header) {
    final align = switch (cell.attributes['align']) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      _ => TextAlign.left,
    };
    final style = header ? base.copyWith(fontWeight: FontWeight.w600) : base;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: base.fontSize! * 0.8,
          vertical: base.fontSize! * 0.35,
        ),
        child: Text.rich(
          TextSpan(style: style, children: inline(style).children(cell)),
          textAlign: align,
        ),
      ),
    );
  }

  Widget _footnotes(md.Element node) {
    final style = base.copyWith(
      fontSize: base.fontSize! * 0.88,
      color: scheme.onSurfaceVariant,
    );
    final list = node.children
        ?.whereType<md.Element>()
        .where((e) => e.tag == 'ol')
        .firstOrNull;
    final items = <Widget>[];
    var number = 1;
    for (final li in list?.children ?? const <md.Node>[]) {
      if (li is! md.Element || li.tag != 'li') continue;
      final id = li.attributes['id'];
      final key = id == null
          ? null
          : state._footnoteKeys.putIfAbsent(id, GlobalKey.new);
      items.add(
        Padding(
          key: key,
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: style.fontSize! * 2,
                child: Text('$number.', style: style),
              ),
              Expanded(
                child: nested(
                  style,
                )._column(li.children ?? const [], style: style),
              ),
            ],
          ),
        ),
      );
      number++;
    }
    return Padding(
      padding: EdgeInsets.only(top: gap, bottom: gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Divider(color: scheme.outlineVariant),
          const SizedBox(height: 6),
          ...items,
        ],
      ),
    );
  }
}
