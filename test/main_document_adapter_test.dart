import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_commands.dart';
import 'package:qfli_note/workspace/main_document_adapter.dart';
import 'package:re_editor/re_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('multiline commands change the existing buffer with one undo step', () {
    final controller = CodeLineEditingController.fromText(
      'first\nsecond\nlast',
    );
    addTearDown(controller.dispose);
    controller.selection = const CodeLineSelection(
      baseIndex: 0,
      baseOffset: 0,
      extentIndex: 1,
      extentOffset: 6,
    );
    controller.clearHistory();
    final adapter = MainDocumentAdapter(controller: controller);
    expect(
      adapter.apply(
        (value) => MarkdownCommands.toggleLinePrefix(value, LinePrefix.bullet),
      ),
      MainDocumentEdit.applied,
    );
    expect(controller.text, '- first\n- second\nlast');
    controller.undo();
    expect(controller.text, 'first\nsecond\nlast');
    expect(controller.canUndo, isFalse);
    controller.redo();
    expect(controller.text, '- first\n- second\nlast');
  });

  for (final lineBreak in [TextLineBreak.crlf, TextLineBreak.cr]) {
    test('commands retain $lineBreak and physical UTF-16 selection', () {
      final separator = lineBreak.value;
      final controller = CodeLineEditingController.fromText(
        'emoji 😀${separator}second${separator}end',
        CodeLineOptions(lineBreak: lineBreak),
      );
      addTearDown(controller.dispose);
      controller.selection = const CodeLineSelection(
        baseIndex: 1,
        baseOffset: 6,
        extentIndex: 0,
        extentOffset: 0,
      );
      final adapter = MainDocumentAdapter(controller: controller);
      expect(adapter.value.selection.baseOffset, 15);
      expect(adapter.value.selection.extentOffset, 0);
      adapter.apply((value) => MarkdownCommands.setHeading(value, 2));
      expect(controller.text, '## emoji 😀$separator## second${separator}end');
      expect(controller.options.lineBreak, lineBreak);
      controller.undo();
      expect(controller.text, 'emoji 😀${separator}second${separator}end');
    });
  }

  test('folded lines remain in the document when a later line is edited', () {
    final controller = CodeLineEditingController.fromText(
      '# Heading\nhidden\nlast',
    );
    addTearDown(controller.dispose);
    // The end is exclusive. Hide physical line 1 under line 0.
    controller.collapseChunk(0, 2);
    expect(controller.codeLines.length, 2);
    expect(controller.index2lineIndex(1), 2);
    controller.selection = const CodeLineSelection(
      baseIndex: 1,
      baseOffset: 0,
      extentIndex: 1,
      extentOffset: 4,
    );
    final adapter = MainDocumentAdapter(controller: controller);
    expect(adapter.value.selection.start, 17);
    adapter.apply((value) => MarkdownCommands.wrap(value, '**'));
    expect(controller.text, '# Heading\nhidden\n**last**');
    expect(controller.codeLines.first.chunks, isNotEmpty);
    expect(adapter.value.selection.textInside(adapter.value.text), 'last');
  });

  test('source-range navigation unfolds the intended CRLF heading', () {
    final controller = CodeLineEditingController.fromText(
      '# One\r\ninside\r\n## Two',
      const CodeLineOptions(lineBreak: TextLineBreak.crlf),
    );
    addTearDown(controller.dispose);
    // Hide both remaining lines so navigation must expand the destination.
    controller.collapseChunk(0, 3);
    expect(controller.codeLines.length, 1);
    final adapter = MainDocumentAdapter(controller: controller);
    expect(adapter.selectSourceRange(15), isTrue);
    expect(controller.unfoldLineSelection.baseIndex, 2);
    expect(controller.selection.baseOffset, 0);
  });

  test('a multiline insertion on a folded parent retains its children', () {
    final controller = CodeLineEditingController.fromText(
      '# One\nhidden\nlast',
    );
    addTearDown(controller.dispose);
    controller.collapseChunk(0, 2);
    controller.selection = const CodeLineSelection.collapsed(
      index: 0,
      offset: 5,
    );
    controller.clearHistory();
    final adapter = MainDocumentAdapter(controller: controller);
    adapter.apply((value) => MarkdownCommands.insertText(value, '\nnew'));
    expect(controller.text, '# One\nnew\nhidden\nlast');
    controller.undo();
    expect(controller.text, '# One\nhidden\nlast');
    controller.redo();
    expect(controller.text, '# One\nnew\nhidden\nlast');
  });

  test(
    'IME, read-only and unavailable buffers refuse edits without mutation',
    () {
      final controller = CodeLineEditingController.fromText('正在输入');
      addTearDown(controller.dispose);
      controller.composing = const TextRange(start: 0, end: 2);
      final adapter = MainDocumentAdapter(controller: controller);
      expect(
        adapter.apply((v) => MarkdownCommands.wrap(v, '**')),
        MainDocumentEdit.composing,
      );
      expect(controller.text, '正在输入');
      expect(controller.composing, const TextRange(start: 0, end: 2));
      controller.composing = const TextRange.collapsed(2);
      expect(
        adapter.apply(MarkdownCommands.horizontalRule),
        MainDocumentEdit.composing,
      );
      controller.clearComposing();
      expect(
        MainDocumentAdapter(
          controller: controller,
          readOnly: true,
        ).apply((v) => MarkdownCommands.wrap(v, '**')),
        MainDocumentEdit.readOnly,
      );
      expect(
        MainDocumentAdapter(
          controller: controller,
          isAvailable: () => false,
        ).apply((v) => MarkdownCommands.wrap(v, '**')),
        MainDocumentEdit.unavailable,
      );
      expect(controller.text, '正在输入');
    },
  );
}
