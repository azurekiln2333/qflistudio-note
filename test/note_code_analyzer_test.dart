import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/analysis/note_code_analyzer.dart';
import 'package:qfli_studio_core/services/code_analysis.dart';

void main() {
  test(
    'shared editor checks the unsaved snapshot rather than the saved file',
    () async {
      final directory = Directory.systemTemp.createTempSync(
        'note-code-analysis-',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final path = p.join(directory.path, 'README.md');
      File(path).writeAsStringSync('# Saved\n');
      const text = '# 笔记\r\n\r\n[跳转](#missing)\r\n';
      final result = await const NoteCodeAnalyzer().analyze(
        CodeAnalysisRequest(
          projectPath: directory.path,
          activeFilePath: path,
          language: 'markdown',
          revision: 7,
          documents: [
            CodeDocumentSnapshot(path: path, text: text, revision: 7),
          ],
        ),
      );
      expect(result.unavailableReason, isNull);
      final issue = result.diagnostics.singleWhere(
        (d) => d.code == 'broken-anchor',
      );
      expect(issue.filePath, path);
      expect(
        text.substring(issue.startOffset, issue.endOffset),
        contains('missing'),
      );
      expect(File(path).readAsStringSync(), '# Saved\n');
    },
  );

  test(
    'missing or stale active buffers are unavailable rather than clean',
    () async {
      for (final documents in <List<CodeDocumentSnapshot>>[
        [],
        [
          const CodeDocumentSnapshot(
            path: '/project/README.md',
            text: '# Draft',
            revision: 1,
          ),
        ],
        [
          const CodeDocumentSnapshot(
            path: '/project/other.md',
            text: '# Other',
            revision: 2,
          ),
        ],
      ]) {
        final result = await const NoteCodeAnalyzer().analyze(
          CodeAnalysisRequest(
            projectPath: '/project',
            activeFilePath: '/project/README.md',
            language: 'markdown',
            revision: 2,
            documents: documents,
          ),
        );
        expect(result.unavailableReason, isNotEmpty);
        expect(result.diagnostics, isEmpty);
      }
    },
  );
}
