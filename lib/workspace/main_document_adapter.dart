import 'package:flutter/services.dart';
import 'package:re_editor/re_editor.dart';

enum MainDocumentEdit { applied, unchanged, composing, readOnly, unavailable }

/// Translate document commands into the existing main editor buffer.
class MainDocumentAdapter {
  MainDocumentAdapter({
    required this.controller,
    bool readOnly = false,
    bool Function()? isReadOnly,
    bool Function()? isAvailable,
  }) : _isAvailable = isAvailable ?? _alwaysAvailable,
       _isReadOnly = isReadOnly ?? (() => readOnly);

  final CodeLineEditingController controller;
  final bool Function() _isReadOnly;
  bool get readOnly => _isReadOnly();
  final bool Function() _isAvailable;

  static bool _alwaysAvailable() => true;

  /// Markdown commands use LF offsets; the controller retains its line breaks.
  TextEditingValue get value {
    final text = _normalize(controller.text);
    final lines = text.split('\n');
    final selection = controller.unfoldLineSelection;
    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: _offset(lines, selection.baseIndex, selection.baseOffset),
        extentOffset: _offset(
          lines,
          selection.extentIndex,
          selection.extentOffset,
        ),
        affinity: selection.extentAffinity,
      ),
    );
  }

  MainDocumentEdit apply(TextEditingValue? Function(TextEditingValue) command) {
    if (!_isAvailable()) return MainDocumentEdit.unavailable;
    if (readOnly) return MainDocumentEdit.readOnly;
    if (controller.composing.isValid) return MainDocumentEdit.composing;
    final before = value;
    final next = command(before);
    if (next == null) return MainDocumentEdit.unchanged;
    final nextText = _normalize(next.text);
    if (nextText == before.text) {
      _select(nextText, next.selection);
      return MainDocumentEdit.unchanged;
    }

    var prefix = 0;
    while (prefix < before.text.length &&
        prefix < nextText.length &&
        before.text.codeUnitAt(prefix) == nextText.codeUnitAt(prefix)) {
      prefix++;
    }
    var oldEnd = before.text.length;
    var newEnd = nextText.length;
    while (oldEnd > prefix &&
        newEnd > prefix &&
        before.text.codeUnitAt(oldEnd - 1) == nextText.codeUnitAt(newEnd - 1)) {
      oldEnd--;
      newEnd--;
    }

    final start = _position(before.text, prefix);
    final end = _position(before.text, oldEnd);
    // A replacement that starts on a folded parent may create new lines.
    // Expand that parent's children before the controller rebuilds the range.
    _unfold(start.line, expandParent: true);
    _unfold(end.line, expandParent: true);
    final startIndex = controller.lineIndex2Index(start.line).index;
    final endIndex = controller.lineIndex2Index(end.line).index;
    controller.replaceSelection(
      nextText
          .substring(prefix, newEnd)
          .replaceAll('\n', controller.options.lineBreak.value),
      CodeLineSelection(
        baseIndex: startIndex,
        baseOffset: start.column,
        extentIndex: endIndex,
        extentOffset: end.column,
      ),
    );
    // replaceSelection owns the undo boundary. Updating its final selection
    // updates the same history record instead of resetting the document.
    _select(nextText, next.selection);
    return MainDocumentEdit.applied;
  }

  /// Select a UTF-16 range in the actual source, including CRLF offsets.
  bool selectSourceRange(int start, [int? end]) {
    if (!_isAvailable() || controller.composing.isValid) return false;
    final source = controller.text;
    int logical(int offset) =>
        _normalize(source.substring(0, offset.clamp(0, source.length))).length;
    _select(
      _normalize(source),
      TextSelection(
        baseOffset: logical(start),
        extentOffset: logical(end ?? start),
      ),
    );
    controller.makeCursorCenterIfInvisible();
    return true;
  }

  void _select(String text, TextSelection selection) {
    final next = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final base = _position(text, next.baseOffset);
    final extent = _position(text, next.extentOffset);
    _unfold(base.line);
    _unfold(extent.line);
    controller.selection = CodeLineSelection(
      baseIndex: controller.lineIndex2Index(base.line).index,
      baseOffset: base.column,
      extentIndex: controller.lineIndex2Index(extent.line).index,
      extentOffset: extent.column,
      baseAffinity: next.affinity,
      extentAffinity: next.affinity,
    );
  }

  void _unfold(int line, {bool expandParent = false}) {
    var position = controller.lineIndex2Index(line);
    while (position.chunkIndex >= 0) {
      controller.expandChunk(position.index);
      position = controller.lineIndex2Index(line);
    }
    if (expandParent && controller.codeLines[position.index].chunkParent) {
      controller.expandChunk(position.index);
    }
  }

  static String _normalize(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  static int _offset(List<String> lines, int line, int column) {
    final index = line.clamp(0, lines.length - 1);
    var result = column.clamp(0, lines[index].length);
    for (var i = 0; i < index; i++) {
      result += lines[i].length + 1;
    }
    return result;
  }

  static ({int line, int column}) _position(String text, int offset) {
    var remaining = offset.clamp(0, text.length);
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (remaining <= lines[i].length || i == lines.length - 1) {
        return (line: i, column: remaining.clamp(0, lines[i].length));
      }
      remaining -= lines[i].length + 1;
    }
    return (line: 0, column: 0);
  }
}
