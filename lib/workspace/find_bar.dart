import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../markdown/md_highlight_controller.dart';

/// 查找 / 替换条：支持区分大小写、正则（替换串可用 `$1`、`$&`）。
class FindBar extends StatefulWidget {
  const FindBar({
    super.key,
    required this.controller,
    required this.onClose,
    required this.onReveal,
    this.showReplace = false,
    this.readOnly = false,
  });

  final MarkdownHighlightController controller;
  final VoidCallback onClose;

  /// 把编辑区滚动到指定偏移。
  final ValueChanged<int> onReveal;
  final bool showReplace;
  final bool readOnly;

  @override
  State<FindBar> createState() => FindBarState();
}

class FindBarState extends State<FindBar> {
  static const int _maxMatches = 5000;

  final TextEditingController _query = TextEditingController();
  final TextEditingController _replace = TextEditingController();
  final FocusNode _queryFocus = FocusNode();
  late bool _showReplace = widget.showReplace;
  bool _caseSensitive = false;
  bool _regex = false;
  String? _error;
  List<Match> _matches = const [];
  int _index = -1;
  String _lastText = '';

  @override
  void initState() {
    super.initState();
    final selected = widget.controller.selection;
    if (selected.isValid && !selected.isCollapsed) {
      final text = selected.textInside(widget.controller.text);
      if (!text.contains('\n') && text.length < 200) _query.text = text;
    }
    _lastText = widget.controller.text;
    widget.controller.addListener(_onEditorChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queryFocus.requestFocus();
      _query.selection = TextSelection(baseOffset: 0, extentOffset: _query.text.length);
      _recompute(reveal: true);
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onEditorChanged);
    widget.controller.setSearchMatches(const [], -1);
    _query.dispose();
    _replace.dispose();
    _queryFocus.dispose();
    super.dispose();
  }

  /// 外部再次按 Ctrl+F / Ctrl+H 时调用。
  void focus({bool replace = false}) {
    if (replace && !_showReplace) setState(() => _showReplace = true);
    final selected = widget.controller.selection;
    if (selected.isValid && !selected.isCollapsed) {
      final text = selected.textInside(widget.controller.text);
      if (!text.contains('\n') && text.length < 200) _query.text = text;
    }
    _queryFocus.requestFocus();
    _query.selection = TextSelection(baseOffset: 0, extentOffset: _query.text.length);
    _recompute(reveal: true);
  }

  void _onEditorChanged() {
    final text = widget.controller.text;
    if (text == _lastText) return;
    _lastText = text;
    _recompute();
  }

  RegExp? _pattern() {
    final query = _query.text;
    if (query.isEmpty) return null;
    try {
      _error = null;
      return RegExp(_regex ? query : RegExp.escape(query), caseSensitive: _caseSensitive, multiLine: true);
    } on FormatException catch (e) {
      _error = e.message;
      return null;
    }
  }

  void _recompute({bool reveal = false}) {
    final pattern = _pattern();
    final text = widget.controller.text;
    final matches = <Match>[];
    if (pattern != null) {
      for (final m in pattern.allMatches(text)) {
        if (m.end == m.start) continue;
        matches.add(m);
        if (matches.length >= _maxMatches) break;
      }
    }
    var index = -1;
    if (matches.isNotEmpty) {
      final caret = widget.controller.selection.isValid ? widget.controller.selection.start : 0;
      index = matches.indexWhere((m) => m.start >= caret);
      if (index < 0) index = 0;
      if (!reveal && _index >= 0 && _index < matches.length) index = _index;
    }
    setState(() {
      _matches = matches;
      _index = index;
    });
    widget.controller.setSearchMatches(
      [for (final m in matches) TextRange(start: m.start, end: m.end)],
      index,
    );
    if (reveal && index >= 0) _select(index);
  }

  void _select(int index) {
    if (index < 0 || index >= _matches.length) return;
    final m = _matches[index];
    setState(() => _index = index);
    widget.controller.setSearchMatches(
      [for (final m in _matches) TextRange(start: m.start, end: m.end)],
      index,
    );
    widget.controller.selection = TextSelection(baseOffset: m.start, extentOffset: m.end);
    widget.onReveal(m.start);
  }

  void _next() {
    if (_matches.isEmpty) return;
    _select((_index + 1) % _matches.length);
  }

  void _previous() {
    if (_matches.isEmpty) return;
    _select((_index - 1 + _matches.length) % _matches.length);
  }

  static String _expand(Match m, String template) => template.replaceAllMapped(
        RegExp(r'\$(\d+|&)'),
        (t) {
          final g = t.group(1)!;
          if (g == '&') return m.group(0) ?? '';
          final n = int.parse(g);
          return n <= m.groupCount ? (m.group(n) ?? '') : t.group(0)!;
        },
      );

  void _replaceOne() {
    if (widget.readOnly || _index < 0 || _index >= _matches.length) return;
    final m = _matches[_index];
    final replacement = _regex ? _expand(m, _replace.text) : _replace.text;
    final text = widget.controller.text.replaceRange(m.start, m.end, replacement);
    final keep = _index;
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: m.start + replacement.length),
    );
    _lastText = text;
    _recompute();
    if (_matches.isNotEmpty) {
      final nextIndex = _matches.indexWhere((x) => x.start >= m.start + replacement.length);
      _select(nextIndex >= 0 ? nextIndex : (keep % _matches.length));
    }
  }

  void _replaceAll() {
    if (widget.readOnly) return;
    final pattern = _pattern();
    if (pattern == null || _matches.isEmpty) return;
    final count = _matches.length;
    final text = widget.controller.text.replaceAllMapped(
      pattern,
      (m) => m.end == m.start ? m.group(0)! : (_regex ? _expand(m, _replace.text) : _replace.text),
    );
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: widget.controller.selection.start.clamp(0, text.length)),
    );
    _lastText = text;
    _recompute();
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已替换 $count 处')));
  }
  Widget _toggle(String label, String tooltip, bool value, ValueChanged<bool> onChanged) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => onChanged(!value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: value ? scheme.primaryContainer : null,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: value ? scheme.onPrimaryContainer : scheme.onSurfaceVariant)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final count = _error != null
        ? '正则错误'
        : _query.text.isEmpty
            ? ''
            : _matches.isEmpty
                ? '无结果'
                : '${_index + 1}/${_matches.length}${_matches.length >= _maxMatches ? '+' : ''}';
    InputDecoration decoration(String hint) => InputDecoration(
          hintText: hint,
          isDense: true,
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
        );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onClose,
        const SingleActivator(LogicalKeyboardKey.enter, shift: true): _previous,
        const SingleActivator(LogicalKeyboardKey.f3): _next,
        const SingleActivator(LogicalKeyboardKey.f3, shift: true): _previous,
      },
      child: Material(
        color: scheme.surfaceContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                IconButton(
                  tooltip: _showReplace ? '隐藏替换' : '显示替换',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(_showReplace ? Icons.expand_more : Icons.chevron_right, size: 20),
                  onPressed: widget.readOnly ? null : () => setState(() => _showReplace = !_showReplace),
                ),
                Expanded(
                  child: TextField(
                    controller: _query,
                    focusNode: _queryFocus,
                    style: const TextStyle(fontSize: 14),
                    decoration: decoration('查找'),
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => _recompute(reveal: true),
                    onSubmitted: (_) {
                      _next();
                      _queryFocus.requestFocus();
                    },
                  ),
                ),
                const SizedBox(width: 6),
                _toggle('Aa', '区分大小写', _caseSensitive, (v) {
                  setState(() => _caseSensitive = v);
                  _recompute(reveal: true);
                }),
                _toggle('.*', '正则表达式', _regex, (v) {
                  setState(() => _regex = v);
                  _recompute(reveal: true);
                }),
                SizedBox(
                  width: 64,
                  child: Text(count, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: _error != null ? scheme.error : scheme.onSurfaceVariant)),
                ),
                IconButton(tooltip: '上一个 (Shift+Enter)', visualDensity: VisualDensity.compact, icon: const Icon(Icons.keyboard_arrow_up), onPressed: _matches.isEmpty ? null : _previous),
                IconButton(tooltip: '下一个 (Enter)', visualDensity: VisualDensity.compact, icon: const Icon(Icons.keyboard_arrow_down), onPressed: _matches.isEmpty ? null : _next),
                IconButton(tooltip: '关闭 (Esc)', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close), onPressed: widget.onClose),
              ]),
              if (_showReplace && !widget.readOnly)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 40),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _replace,
                        style: const TextStyle(fontSize: 14),
                        decoration: decoration(_regex ? r'替换为（可用 $1、$&）' : '替换为'),
                        onSubmitted: (_) => _replaceOne(),
                      ),
                    ),
                    const SizedBox(width: 6),
                    TextButton(onPressed: _matches.isEmpty ? null : _replaceOne, child: const Text('替换')),
                    TextButton(onPressed: _matches.isEmpty ? null : _replaceAll, child: const Text('全部替换')),
                  ]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
