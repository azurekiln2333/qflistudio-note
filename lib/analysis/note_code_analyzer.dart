import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/services/code_analysis.dart';

import '../markdown/md_diagnostics.dart';

/// Shared-editor adapter over the same checks used by the Markdown workspace.
class NoteCodeAnalyzer implements CodeAnalyzer {
  const NoteCodeAnalyzer();

  @override
  Future<CodeAnalysisResult> analyze(CodeAnalysisRequest request) async {
    final extension = p.extension(request.activeFilePath).toLowerCase();
    if (extension != '.md' && extension != '.markdown') {
      return const CodeAnalysisResult(
        unavailableReason: '此检查器仅支持 Markdown 文档。',
      );
    }
    CodeDocumentSnapshot? active;
    for (final document in request.documents) {
      if (p.equals(document.path, request.activeFilePath)) {
        active = document;
        break;
      }
    }
    if (active == null || active.revision != request.revision) {
      return const CodeAnalysisResult(unavailableReason: '缺少当前未保存文档的源码快照。');
    }
    return CodeAnalysisResult(
      diagnostics: List.unmodifiable([
        for (final diagnostic in MarkdownDiagnostics.analyze(active.text))
          CodeDiagnostic(
            filePath: active.path,
            startOffset: diagnostic.start,
            endOffset: diagnostic.end,
            message: diagnostic.message,
            severity: switch (diagnostic.severity) {
              MdDiagnosticSeverity.error => CodeDiagnosticSeverity.error,
              MdDiagnosticSeverity.warning => CodeDiagnosticSeverity.warning,
              MdDiagnosticSeverity.info => CodeDiagnosticSeverity.information,
            },
            source: 'Markdown',
            code: diagnostic.code,
          ),
      ]),
    );
  }
}
