/// Runtime acceptance contracts for the separately built device audit app.
/// This file deliberately imports the production parser, exporter and content
/// repository. It does not implement a second Markdown renderer.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_studio_core/services/app_paths.dart';

import '../content/note_content.dart';
import '../content/note_content_manifest.dart';
import '../content/note_content_repository.dart';
import '../content/note_content_validator.dart';
import '../markdown/md_analysis.dart';
import '../markdown/md_code_highlight.dart';
import '../markdown/md_export.dart';
import '../markdown/md_syntax.dart';
import '../workspace/cheat_sheet.dart';

const noteAuditLogPrefix = 'QFLI_NOTE_AUDIT ';

/// Authored syntax tokens in the actual bundled specimens. A token must have
/// a real syntax color distinct from both production plain-code base colors.
const noteAuditHighlightTokens = <String, List<String>>{
  'fence-dart': ['void'],
  'fence-tilde': ['let'],
  'fence-longer-fence': ['```dart'],
  'fence-python': ['def'],
  'fence-json': ['"name"'],
  'doc-api-reference': ['"id"'],
  'doc-math-and-code': ['final'],
  'doc-unclosed-fence': ['void'],
  'fence-c': ['return'],
  'fence-cpp': ['for'],
  'fence-csharp': ['public'],
  'fence-css': ['color'],
  'fence-diff': ['+'],
  'fence-dockerfile': ['FROM'],
  'fence-go': ['package'],
  'fence-ini': ['theme'],
  'fence-java': ['public'],
  'fence-kotlin': ['fun'],
  'fence-lua': ['local'],
  'fence-makefile': ['build'],
  'fence-objectivec': ['"note"'],
  'fence-php': ['<?php'],
  'fence-powershell': ['Get-ChildItem'],
  'fence-ruby': ['%w[a b c]'],
  'fence-rust': ['fn'],
  'fence-scala': ['case'],
  'fence-sql': ['SELECT'],
  'fence-swift': ['struct'],
  'fence-typescript': ['interface'],
  'fence-xml': ['section'],
  'fence-yaml': ['note'],
};

/// These lesson oracles are authored independently of parser/renderer output.
const noteAuditLessonText = <String, List<String>>{
  'lesson-basics-emphasis': ['加粗', '斜体', '又粗又斜'],
  'lesson-basics-headings': ['一级标题', '二级标题', '三级标题'],
  'lesson-basics-lists': ['外层', '内层', '第一步', '第二步'],
  'lesson-basics-links': ['本地文档', '页内锚点', '小节'],
  'lesson-basics-code': ['code', 'void main() {}'],
  'lesson-basics-tables': ['项目', '金额', '咖啡', '28', '面包', '12'],
  'lesson-docs-front-matter': ['我的笔记', '写作, 教程', '正文'],
  'lesson-docs-toc': ['安装', '依赖', '使用'],
  'lesson-docs-footnotes': ['结论', '补充', '第一条说明。', '第二条说明。'],
  'lesson-docs-alerts': ['警告', '覆盖文件前请备份。'],
  'lesson-docs-tasks': ['补测试', '写文档'],
  'lesson-docs-offline-export': ['本地图', '远程图', '已阻止远程资源', '本地', '远程'],
  'lesson-math-inline': ['面积', 'x²', '(a)/(b)'],
  'lesson-math-display': ['∑ᵢ₌₁ⁿ i = (n(n+1))/(2)'],
  'lesson-math-prettify': ['α ≤ β → γ'],
  'lesson-math-pitfalls': [r'单价 $5 不打公式。', r'记作 $x$2 也不打公式。'],
  'lesson-safety-images': ['矢量', '已阻止远程资源'],
  'lesson-safety-links': ['本地', '锚点', '远程', '危险', '小节'],
  'lesson-safety-html': ['按', 'Ctrl', 'B', '化学式'],
  'lesson-workflow-stats': ['统计', '你好世界 hello world', 'ignored words here'],
  'lesson-workflow-diagnostics': ['代码', 'void main() {}'],
  'lesson-workflow-save-export': ['标题', '一句话。'],
};

class NoteAuditCase {
  const NoteAuditCase({
    required this.id,
    required this.kind,
    required this.origin,
    required this.source,
    required this.expectedText,
    required this.expectedHtml,
    this.forbiddenHtml = const [],
    this.exactHtml,
    this.expectedHeadingLevels,
    this.expectedTaskStates,
    this.expectedTables,
    this.expectedTaskCount,
    this.expectedStyles = const {},
    this.minimumCodeColors,
    this.expectedHighlightTokens = const [],
    this.fenceLanguage,
    this.expectedFenceLanguage,
    this.highlightProbeSource,
  });

  final String id;
  final String kind;
  final String origin;
  final String source;
  final List<String> expectedText;
  final List<String> expectedHtml;
  final List<String> forbiddenHtml;
  final String? exactHtml;
  final List<int>? expectedHeadingLevels;
  final List<bool>? expectedTaskStates;
  final List<List<int>>? expectedTables;
  final int? expectedTaskCount;
  final Map<String, String> expectedStyles;
  final int? minimumCodeColors;
  final List<String> expectedHighlightTokens;
  final String? fenceLanguage;
  final String? expectedFenceLanguage;
  final String? highlightProbeSource;

  Map<String, Object?> identity() => {
    'id': id,
    'kind': kind,
    'origin': origin,
    // Keep the exact input, rather than a sample prefix or a non-cryptographic
    // digest that could conceal a source change.
    'source': source,
    if (highlightProbeSource != null)
      'highlightProbeSource': highlightProbeSource,
  };
}

/// Run these pre-existing product documents before loading new library items.
final noteAuditBaseline = <NoteAuditCase>[
  const NoteAuditCase(
    id: 'baseline-markdownCheatSheet',
    kind: 'baseline',
    origin: 'lib/workspace/cheat_sheet.dart#markdownCheatSheet',
    source: markdownCheatSheet,
    expectedText: [
      'Markdown 语法速查',
      '目录',
      '加粗',
      '斜体',
      '删除线',
      '高亮',
      '行内代码',
      'Ctrl',
      'B',
      '任务列表：在预览里直接勾选',
      '勾选结果会写回源码',
      '普通引用',
      '可以嵌套',
      'GitHub 风格的提示块',
      'Ctrl+Shift+T',
      '外部链接',
      'E = mc²',
      '∑ᵢ₌₁ⁿ i = (n(n+1))/(2)',
      '2004 年发布，后来有了 CommonMark 与 GFM 规范。',
      'Ctrl+Shift+D',
    ],
    expectedHtml: [
      '<h1 id="markdown-语法速查">Markdown 语法速查</h1>',
      '<nav class="toc">',
      '<strong>加粗</strong>',
      '<em>斜体</em>',
      '<del>删除线</del>',
      '<mark>高亮</mark>',
      '<code>行内代码</code>',
      'type="checkbox" disabled',
      'checked="true"',
      '<pre><code class="language-dart">void main() {',
      '<h2 id="表格">表格</h2>',
      '<section class="footnotes">',
      '<img src="data:image/png;base64,',
    ],
    forbiddenHtml: ['<img src="https://', '<script'],
    expectedHeadingLevels: [1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2],
    expectedTaskStates: [true, false],
    expectedTables: [
      [2, 2],
      [3, 3],
      [9, 2],
    ],
    expectedStyles: {
      '加粗': 'bold',
      '斜体': 'italic',
      '删除线': 'strikethrough',
      '高亮': 'highlight',
      '行内代码': 'code',
    },
    minimumCodeColors: 2,
    expectedHighlightTokens: ['void'],
  ),
  const NoteAuditCase(
    id: 'baseline-newNoteTemplate',
    kind: 'baseline',
    origin: 'lib/workspace/cheat_sheet.dart#newNoteTemplate',
    source: newNoteTemplate,
    expectedText: ['未命名笔记'],
    expectedHtml: ['<h1 id="未命名笔记">未命名笔记</h1>'],
    expectedHeadingLevels: [1],
    expectedTaskStates: [],
    expectedTables: [],
    expectedStyles: {'未命名笔记': 'bold'},
  ),
];

Set<String> get noteAuditExpectedIds => {
  for (final item in noteAuditBaseline) item.id,
  for (final ids in noteAuthoredExampleIdsByFile.values) ...ids,
  for (final ids in noteAuthoredLessonIdsByTutorial.values) ...ids,
};

List<NoteAuditCase> noteAuditCandidateCases(NoteContentInventory inventory) => [
  for (final item in inventory.examples)
    NoteAuditCase(
      id: item.id,
      kind: 'example',
      origin: 'assets/content/${item.file}#${item.index}',
      source: item.code,
      expectedText: item.expectedText,
      expectedHtml: item.expectedHtml,
      forbiddenHtml: item.forbiddenHtml,
      exactHtml: item.exactHtml,
      expectedHeadingLevels: item.outline?.map((h) => h.level).toList(),
      expectedTaskCount: item.taskCount,
      expectedHighlightTokens: noteAuditHighlightTokens[item.id] ?? const [],
      fenceLanguage: item.fenceLanguage,
      expectedFenceLanguage: item.expectedFenceLanguage,
      // The real README's `flutter run` has no Bash keyword. Keep that source
      // intact and run an explicit additional Bash widget probe for its syntax.
      highlightProbeSource: item.id == 'doc-readme'
          ? '```bash\necho "offline"\n```'
          : null,
    ),
  for (final item in inventory.lessons)
    NoteAuditCase(
      id: item.id,
      kind: 'lesson',
      origin: 'assets/content/${item.file}#${item.id}',
      source: item.code,
      expectedText: noteAuditLessonText[item.id] ?? const [],
      expectedHtml: item.expectedHtml,
      forbiddenHtml: item.forbiddenHtml,
    ),
];

Iterable<md.Element> noteAuditElements(Iterable<md.Node> nodes) sync* {
  for (final node in nodes) {
    if (node is! md.Element) continue;
    yield node;
    yield* noteAuditElements(node.children ?? const []);
  }
}

/// A snapshot of actual laid out production preview descendants. No expected
/// output is used when collecting these observations.
class NoteAuditObservation {
  const NoteAuditObservation({
    required this.text,
    required this.headingLevels,
    required this.headingIds,
    required this.taskStates,
    required this.tables,
    required this.memoryImageCount,
    required this.decodedImageCount,
    required this.paintedImageCount,
    required this.networkImageCount,
    required this.frames,
    required this.visitedScrollOffsets,
    this.unclippedText,
    this.visibleText,
    this.styledRuns = const [],
    this.codeGlyphCount = 0,
    this.paintedCodeGlyphCount = 0,
    this.codeParagraphCount = 0,
    this.monospacedCodeParagraphCount = 0,
    this.syntaxProbe,
    this.errors = const [],
  });

  final List<String> text;
  final List<String>? unclippedText;
  final List<String>? visibleText;
  final List<Map<String, Object?>> styledRuns;
  final int codeGlyphCount;
  final int paintedCodeGlyphCount;
  final int codeParagraphCount;
  final int monospacedCodeParagraphCount;
  final Map<String, Object?>? syntaxProbe;
  final List<int> headingLevels;
  final Set<String> headingIds;
  final List<bool?> taskStates;
  final List<List<int>> tables;
  final int memoryImageCount;
  final int decodedImageCount;
  final int paintedImageCount;
  final int networkImageCount;
  final int frames;
  final List<double> visitedScrollOffsets;
  final List<String> errors;

  Map<String, Object?> metrics() => {
    'paragraphsLaidOut': text.length,
    'headingLevels': headingLevels,
    'taskStates': taskStates,
    'tables': tables,
    'memoryImages': memoryImageCount,
    'codecFramesDecoded': decodedImageCount,
    'rawImagesWithDecodedFrames': paintedImageCount,
    'networkImages': networkImageCount,
    'frames': frames,
    'visitedScrollOffsets': visitedScrollOffsets,
    'codeGlyphsExpected': codeGlyphCount,
    'codeGlyphsPainted': paintedCodeGlyphCount,
    'codeParagraphs': codeParagraphCount,
    'monospacedCodeParagraphs': monospacedCodeParagraphCount,
    'styleEvidence': styledRuns,
    'visibleExpectedText': visibleText,
    if (syntaxProbe != null) 'syntaxProbe': syntaxProbe,
  };

  NoteAuditObservation withSyntaxProbe(Map<String, Object?> probe) =>
      NoteAuditObservation(
        text: text,
        unclippedText: unclippedText,
        visibleText: visibleText,
        styledRuns: styledRuns,
        headingLevels: headingLevels,
        headingIds: headingIds,
        taskStates: taskStates,
        tables: tables,
        memoryImageCount: memoryImageCount,
        decodedImageCount: decodedImageCount,
        paintedImageCount: paintedImageCount,
        networkImageCount: networkImageCount,
        frames: frames,
        visitedScrollOffsets: visitedScrollOffsets,
        errors: errors,
        codeGlyphCount: codeGlyphCount,
        paintedCodeGlyphCount: paintedCodeGlyphCount,
        codeParagraphCount: codeParagraphCount,
        monospacedCodeParagraphCount: monospacedCodeParagraphCount,
        syntaxProbe: probe,
      );
}

class NoteAuditCheck {
  const NoteAuditCheck(this.name, this.passed, this.detail);
  final String name;
  final bool passed;
  final String detail;
  Map<String, Object?> toJson() => {
    'name': name,
    'passed': passed,
    'detail': detail,
  };
}

/// Checks authored expectations and complete source structure against the
/// production export and actual widget/engine observations.
List<NoteAuditCheck> noteAuditChecks(
  NoteAuditCase item,
  NoteAuditObservation observation,
) {
  final checks = <NoteAuditCheck>[];
  void check(String name, bool passed, String detail) =>
      checks.add(NoteAuditCheck(name, passed, detail));
  final html = MarkdownHtmlExporter.renderBody(item.source);
  check(
    'authored-oracle',
    item.expectedHtml.isNotEmpty || item.exactHtml != null,
    'At least one independent authored HTML expectation is required.',
  );
  for (final fragment in item.expectedHtml) {
    check(
      'expected-html',
      fragment.isNotEmpty && html.contains(fragment),
      fragment,
    );
  }
  for (final fragment in item.forbiddenHtml) {
    check(
      'forbidden-html',
      fragment.isNotEmpty && !html.contains(fragment),
      fragment,
    );
  }
  if (item.exactHtml != null) {
    check('exact-html', html == item.exactHtml, item.exactHtml!);
  }
  for (final text in item.expectedText) {
    check(
      'visible-text',
      text.isNotEmpty &&
          (observation.visibleText ?? observation.text).any(
            (t) => t.contains(text),
          ),
      text,
    );
  }
  for (final entry in item.expectedStyles.entries) {
    check(
      'authored-widget-style',
      observation.styledRuns.any(
        (run) =>
            (run['text']! as String).contains(entry.key) &&
            run[entry.value] == true,
      ),
      '${entry.key}: ${entry.value}',
    );
  }
  if (item.minimumCodeColors != null) {
    final colors = observation.styledRuns
        .where((run) => run['code'] == true)
        .map((run) => run['color'])
        .whereType<int>()
        .toSet();
    check(
      'syntax-highlight-colors',
      colors.length >= item.minimumCodeColors!,
      '${item.minimumCodeColors} distinct code colors required; ${colors.length} observed',
    );
  }
  for (final token in item.expectedHighlightTokens) {
    check(
      'authored-syntax-token',
      observation.styledRuns.any(
        (run) =>
            run['code'] == true &&
            (run['text']! as String).contains(token) &&
            run['color'] is int &&
            run['color'] != 0xff24292e &&
            run['color'] != 0xffabb2bf,
      ),
      '$token must have a syntax color beyond the plain-code base style',
    );
  }
  if (item.fenceLanguage != null) {
    check(
      'fence-language-resolution',
      CodeHighlighter.resolve(item.fenceLanguage) == item.expectedFenceLanguage,
      '${item.fenceLanguage} → ${item.expectedFenceLanguage}',
    );
  }
  if (item.highlightProbeSource != null) {
    check(
      'supplementary-syntax-probe',
      observation.syntaxProbe?['passed'] == true,
      'The additional Bash specimen must render its authored syntax token.',
    );
  }
  if (item.kind == 'lesson') {
    check(
      'lesson-visible-oracle',
      item.expectedText.isNotEmpty,
      'Every lesson requires an independent visible-text oracle.',
    );
  }
  check(
    'real-frames',
    observation.frames >= 2 &&
        observation.visitedScrollOffsets.isNotEmpty &&
        (observation.text.isNotEmpty || item.exactHtml == ''),
    '${observation.frames} frames; ${observation.text.length} laid out paragraphs',
  );
  check(
    'runtime-errors',
    observation.errors.isEmpty,
    observation.errors.join('\n'),
  );
  check(
    'no-network-image',
    observation.networkImageCount == 0,
    '${observation.networkImageCount} network providers',
  );
  final document = MarkdownHtmlExporter.renderDocument(
    item.source,
    title: item.id,
  );
  check(
    'offline-export',
    !RegExp(
          r'''(?:src|href)=["'](?:https?:|//|javascript:|mailto:)''',
        ).hasMatch(document) &&
        !document.contains('<script') &&
        document.contains('<style>'),
    'Export must contain inline CSS and no active remote resources.',
  );

  final nodes = noteAuditElements(
    MarkdownParser.parse(MarkdownAnalysis.body(item.source)),
  ).toList();
  for (final block in nodes.where((n) => n.tag == 'pre')) {
    final fullCode = block.textContent.trimRight();
    check(
      'full-code-fence',
      (observation.unclippedText ?? observation.text).any(
        (t) => t.contains(fullCode),
      ),
      fullCode,
    );
  }
  // Also compare literal source slices, independently of the production AST.
  // Otherwise a parser that accidentally loses a middle line could make both
  // its export and its widget agree on the same truncated code block.
  for (final fullCode in noteAuditLiteralFences(item.source)) {
    check(
      'source-fence-fidelity',
      (observation.unclippedText ?? observation.text).any(
        (t) => t.contains(fullCode),
      ),
      fullCode,
    );
  }
  if (noteAuditCodePayloads(item.source).any((code) => code.isNotEmpty)) {
    final parsedBlocks = nodes.where((node) => node.tag == 'pre').length;
    final literalBlocks = noteAuditLiteralFences(item.source).length;
    final expectedBlocks = parsedBlocks > literalBlocks
        ? parsedBlocks
        : literalBlocks;
    check(
      'code-block-count',
      observation.codeParagraphCount == expectedBlocks,
      '$expectedBlocks code blocks expected; ${observation.codeParagraphCount} observed',
    );
    check(
      'full-code-painted',
      observation.codeGlyphCount > 0 &&
          observation.codeGlyphCount == observation.paintedCodeGlyphCount,
      '${observation.paintedCodeGlyphCount}/${observation.codeGlyphCount} code glyphs reached an unclipped viewport',
    );
    check(
      'code-font',
      observation.codeParagraphCount > 0 &&
          observation.monospacedCodeParagraphCount ==
              observation.codeParagraphCount,
      '${observation.monospacedCodeParagraphCount}/${observation.codeParagraphCount} code paragraphs use the product code font',
    );
  }
  if (item.expectedHeadingLevels != null) {
    check(
      'heading-levels',
      listEquals(observation.headingLevels, item.expectedHeadingLevels),
      'Expected ${item.expectedHeadingLevels}; observed ${observation.headingLevels}',
    );
  }
  for (final fragment in item.expectedHtml) {
    for (final match in RegExp(r'<h[1-6] id="([^"]*)"').allMatches(fragment)) {
      check(
        'heading-anchor',
        observation.headingIds.contains(match.group(1)),
        match.group(1)!,
      );
    }
  }
  final inputs = nodes.where(
    (n) => n.tag == 'input' && n.attributes['type'] == 'checkbox',
  );
  final expectedTasks =
      item.expectedTaskStates ??
      [for (final input in inputs) input.attributes.containsKey('checked')];
  check(
    'task-states',
    listEquals(observation.taskStates, expectedTasks),
    'Expected $expectedTasks; observed ${observation.taskStates}',
  );
  if (item.expectedTaskCount != null) {
    check(
      'authored-task-count',
      observation.taskStates.length == item.expectedTaskCount,
      '${item.expectedTaskCount} expected; ${observation.taskStates.length} observed',
    );
  }
  final expectedTables =
      item.expectedTables ?? _sourceTables(item.source, nodes);
  check(
    'table-shape',
    _sameTables(observation.tables, expectedTables),
    'Expected $expectedTables; observed ${observation.tables}',
  );
  final pngCount = nodes
      .where(
        (n) =>
            n.tag == 'img' &&
            (n.attributes['src'] ?? '').toLowerCase().startsWith(
              'data:image/png;',
            ),
      )
      .length;
  check(
    'png-codec-and-widget',
    observation.memoryImageCount == pngCount &&
        observation.decodedImageCount == pngCount &&
        observation.paintedImageCount == pngCount,
    '$pngCount PNGs expected; ${observation.memoryImageCount} providers, '
        '${observation.decodedImageCount} codec frames, ${observation.paintedImageCount} RawImage frames',
  );
  return checks;
}

/// Literal fenced-code payloads for the authored content, including tilde,
/// longer and unclosed fences and the two-space list continuation used here.
/// This is an audit source-identity oracle; it does not render Markdown.
List<String> noteAuditLiteralFences(String source) {
  final result = <String>[];
  String? marker;
  var width = 0;
  var indentation = 0;
  var body = <String>[];
  for (final line in source.replaceAll('\r\n', '\n').split('\n')) {
    if (marker == null) {
      final opening = RegExp(r'^( {0,3})(`{3,}|~{3,})(.*)$').firstMatch(line);
      if (opening == null) continue;
      marker = opening.group(2)![0];
      width = opening.group(2)!.length;
      indentation = opening.group(1)!.length;
      body = [];
      continue;
    }
    final trimmed = line.trim();
    if (trimmed.length >= width &&
        trimmed.split('').every((c) => c == marker)) {
      result.add(body.join('\n').trimRight());
      marker = null;
      continue;
    }
    var removed = 0;
    while (removed < indentation &&
        removed < line.length &&
        line[removed] == ' ') {
      removed++;
    }
    body.add(line.substring(removed));
  }
  if (marker != null) result.add(body.join('\n').trimRight());
  return result;
}

Set<String> noteAuditCodePayloads(String source) => {
  ...noteAuditLiteralFences(source),
  for (final block in noteAuditElements(
    MarkdownParser.parse(MarkdownAnalysis.body(source)),
  ).where((node) => node.tag == 'pre'))
    block.textContent.trimRight(),
};

List<List<int>> _sourceTables(String source, List<md.Element> nodes) {
  final front = MarkdownAnalysis.frontMatter(source);
  final simpleMetadata =
      front != null &&
      front.entries.isNotEmpty &&
      front.entries.length ==
          front.raw.split('\n').where((l) => l.trim().isNotEmpty).length;
  return [
    if (simpleMetadata) [front.entries.length, 2],
    for (final table in nodes.where((n) => n.tag == 'table'))
      _tableShape(table),
  ];
}

List<int> _tableShape(md.Element table) {
  final rows = noteAuditElements(
    table.children ?? const [],
  ).where((n) => n.tag == 'tr').toList();
  return [rows.length, rows.isEmpty ? 0 : rows.first.children?.length ?? 0];
}

bool _sameTables(List<List<int>> observed, List<List<int>> expected) {
  if (observed.length != expected.length) return false;
  return List.generate(
    observed.length,
    (i) => listEquals(observed[i], expected[i]),
  ).every((v) => v);
}

Map<String, Object?> noteAuditRuntimeIdentity() => {
  'operatingSystem': Platform.operatingSystem,
  'operatingSystemVersion': Platform.operatingSystemVersion,
  'dartVersion': Platform.version,
  'targetPlatform': defaultTargetPlatform.name,
  'locale': Platform.localeName,
  'processors': Platform.numberOfProcessors,
  'buildRevision': const String.fromEnvironment(
    'NOTE_AUDIT_BUILD_REVISION',
    defaultValue: 'unspecified',
  ),
  'coreRevision': const String.fromEnvironment(
    'NOTE_AUDIT_CORE_REVISION',
    defaultValue: 'unspecified',
  ),
  'manifestSha256': const String.fromEnvironment(
    'NOTE_AUDIT_MANIFEST_SHA256',
    defaultValue: 'unspecified',
  ),
  'flutterVersion': const String.fromEnvironment(
    'NOTE_AUDIT_FLUTTER_VERSION',
    defaultValue: 'unspecified',
  ),
  'engineRevision': const String.fromEnvironment(
    'NOTE_AUDIT_ENGINE_REVISION',
    defaultValue: 'unspecified',
  ),
  'contentLoader': 'NoteContentRepository(rootBundle)',
  'views': [
    for (final view in ui.PlatformDispatcher.instance.views)
      {
        'viewId': view.viewId,
        'physicalWidth': view.physicalSize.width,
        'physicalHeight': view.physicalSize.height,
        'devicePixelRatio': view.devicePixelRatio,
      },
  ],
};

bool noteAuditHasBuildIdentity(Map<String, Object?> identity) =>
    [
      'buildRevision',
      'coreRevision',
      'manifestSha256',
      'flutterVersion',
      'engineRevision',
    ].every((key) {
      final value = identity[key];
      return value is String &&
          value.trim().isNotEmpty &&
          !const {
            'unspecified',
            'unknown',
            'unset',
            'placeholder',
            'null',
            'none',
          }.contains(value.trim().toLowerCase());
    });

typedef NoteAuditRenderer =
    Future<NoteAuditObservation> Function(NoteAuditCase item);
typedef NoteAuditCheckpoint =
    Future<void> Function(
      Map<String, Object?> report,
      Map<String, Object?>? item,
    );

/// Sequential, baseline-first execution. Pending, missing, failed and timed-out
/// entries always remain in the independent manifest denominator.
class NoteDeviceAuditRunner {
  NoteDeviceAuditRunner({
    required this.render,
    required this.checkpoint,
    Future<NoteContentInventory> Function()? loadInventory,
    Map<String, Object?>? identity,
    this.caseTimeout = const Duration(seconds: 15),
    this.loadTimeout = const Duration(seconds: 30),
  }) : loadInventory = loadInventory ?? NoteContentRepository().inventory,
       identity = identity ?? noteAuditRuntimeIdentity();

  final NoteAuditRenderer render;
  final NoteAuditCheckpoint checkpoint;
  final Future<NoteContentInventory> Function() loadInventory;
  final Map<String, Object?> identity;
  final Duration caseTimeout;
  final Duration loadTimeout;

  Future<Map<String, Object?>> run() async {
    final started = DateTime.now().toUtc();
    final expected = noteAuditExpectedIds.toList();
    final items = <String, Map<String, Object?>>{
      for (final id in expected)
        id: {'id': id, 'status': 'pending', 'source': null},
    };
    final issues = <String>[];
    final journalIssues = <String>[];
    final order = <String>[];
    final report = <String, Object?>{
      'schemaVersion': 1,
      'runId': '${started.microsecondsSinceEpoch}-$pid',
      'startedAt': started.toIso8601String(),
      'identity': identity,
      'expectedIds': expected,
      'expectedCount': expected.length,
      'baselineCount': noteAuditBaseline.length,
      'exampleCount': noteAuthoredExampleIdsByFile.values.fold<int>(
        0,
        (n, ids) => n + ids.length,
      ),
      'lessonCount': noteAuthoredLessonIdsByTutorial.values.fold<int>(
        0,
        (n, ids) => n + ids.length,
      ),
      'executionOrder': order,
      'inventoryIssues': issues,
      'journalIssues': journalIssues,
      'items': items.values.toList(),
      'complete': false,
      'accepted': false,
    };
    Future<void> persist(Map<String, Object?>? item) async {
      report['items'] = items.values.toList();
      try {
        await checkpoint(report, item).timeout(const Duration(seconds: 10));
      } catch (error) {
        journalIssues.add('Checkpoint: $error');
      }
    }

    Future<void> execute(NoteAuditCase item) async {
      order.add(item.id);
      final result = <String, Object?>{...item.identity(), 'status': 'running'};
      items[item.id] = result;
      await persist(result);
      final watch = Stopwatch()..start();
      try {
        final observation = await render(item).timeout(caseTimeout);
        final checks = noteAuditChecks(item, observation);
        result.addAll({
          'status': checks.every((c) => c.passed) ? 'passed' : 'failed',
          'checks': [for (final check in checks) check.toJson()],
          'failures': [
            for (final check in checks)
              if (!check.passed) '${check.name}: ${check.detail}',
          ],
          'metrics': observation.metrics(),
        });
      } on TimeoutException catch (error) {
        result.addAll({
          'status': 'timeout',
          'failures': ['$error'],
        });
      } catch (error, stack) {
        result.addAll({
          'status': 'error',
          'failures': ['$error'],
          'stack': '$stack',
        });
      }
      result['elapsedMs'] = watch.elapsedMilliseconds;
      await persist(result);
    }

    await persist(null);
    for (final item in noteAuditBaseline) {
      await execute(item);
    }
    try {
      final inventory = await loadInventory().timeout(loadTimeout);
      final validated = NoteContentValidator.validate(inventory);
      issues.addAll(validated.issues.map((i) => '$i'));
      final candidates = noteAuditCandidateCases(inventory);
      final seen = <String>{};
      final candidateIds = expected.toSet()
        ..removeAll(noteAuditBaseline.map((i) => i.id));
      for (final item in candidates) {
        if (!candidateIds.contains(item.id) || !seen.add(item.id)) {
          issues.add('Unexpected or duplicate candidate ID: ${item.id}');
          continue;
        }
        await execute(item);
      }
    } catch (error, stack) {
      issues.add('Packaged content load/validation: $error\n$stack');
    }
    for (final item in items.values) {
      if (item['status'] == 'pending') {
        item.addAll({
          'status': 'missing',
          'failures': [
            'No packaged item was executed for this independently expected ID.',
          ],
        });
        await persist(item);
      }
    }
    final baselinePassed = noteAuditBaseline.every(
      (item) => items[item.id]?['status'] == 'passed',
    );
    report.addAll({
      'complete': true,
      'finishedAt': DateTime.now().toUtc().toIso8601String(),
      'baselinePassed': baselinePassed,
      'passedCount': items.values.where((i) => i['status'] == 'passed').length,
      'failedCount': items.values.where((i) => i['status'] != 'passed').length,
      'accepted':
          baselinePassed &&
          issues.isEmpty &&
          journalIssues.isEmpty &&
          items.length == expected.length &&
          expected.every((id) => items[id]?['status'] == 'passed') &&
          identity['operatingSystem'] == 'ohos' &&
          identity['targetPlatform'] == 'ohos' &&
          noteAuditHasBuildIdentity(identity),
    });
    await persist(null);
    // A failure while writing the final report cannot leave an accepted result.
    if (journalIssues.isNotEmpty) {
      report['accepted'] = false;
      await persist(null);
    }
    return report;
  }
}

/// Small ASCII records survive hilog line limits. The collector reassembles
/// base64 before decoding UTF-8, so CJK and long code blocks remain exact.
Iterable<String> noteAuditLogChunks(
  String runId,
  String record,
  Object value,
) sync* {
  final encoded = base64Encode(utf8.encode(jsonEncode(value)));
  const size = 1536;
  final total = (encoded.length / size).ceil();
  for (var index = 0; index < total; index++) {
    final end = (index + 1) * size;
    yield '$noteAuditLogPrefix${jsonEncode({'event': 'chunk', 'runId': runId, 'record': record, 'index': index, 'total': total, 'encoding': 'base64-utf8', 'data': encoded.substring(index * size, end < encoded.length ? end : encoded.length)})}';
  }
}

/// Flush every item independently as well as the complete/current report.
class NoteAuditJournal {
  NoteAuditJournal({required this.directory, void Function(String)? log})
    : log = log ?? ((line) => debugPrintSynchronously(line));
  final Directory directory;
  final void Function(String) log;

  static Future<NoteAuditJournal> create() async {
    const configured = String.fromEnvironment('NOTE_AUDIT_OUTPUT_DIRECTORY');
    final fallback = Directory(
      '${Directory.systemTemp.path}/qfli-note-device-audit',
    );
    String? storage;
    try {
      storage = await AppPaths.storageDirectory().timeout(
        const Duration(seconds: 15),
      );
    } catch (_) {
      // Only fall back after the real app-private path lookup failed.
    }
    final preferred = configured.isNotEmpty
        ? Directory(configured)
        : storage == null
        ? fallback
        : Directory('$storage/note-device-audit');
    Directory directory;
    try {
      directory = await preferred.create(recursive: true);
    } on FileSystemException {
      directory = await fallback.create(recursive: true);
    }
    return NoteAuditJournal(directory: directory);
  }

  Future<void> checkpoint(
    Map<String, Object?> report,
    Map<String, Object?>? item,
  ) async {
    await directory.create(recursive: true);
    final runId = report['runId']! as String;
    final runDirectory = await Directory(
      '${directory.path}/$runId',
    ).create(recursive: true);
    report['reportPath'] = '${runDirectory.path}/report.json';
    if (item != null && item['status'] != 'running') {
      final itemDirectory = await Directory(
        '${runDirectory.path}/items',
      ).create(recursive: true);
      await File(
        '${itemDirectory.path}/${item['id']}.json',
      ).writeAsString(jsonEncode(item), flush: true);
      for (final line in noteAuditLogChunks(
        runId,
        'item:${item['id']}',
        item,
      )) {
        log(line);
      }
    }
    await File(
      '${runDirectory.path}/report.json',
    ).writeAsString(jsonEncode(report), flush: true);
    if (report['complete'] == true) {
      for (final line in noteAuditLogChunks(runId, 'report', report)) {
        log(line);
      }
    } else if (item == null) {
      log(
        '$noteAuditLogPrefix${jsonEncode({'event': 'start', 'runId': runId, 'expectedCount': report['expectedCount'], 'identity': report['identity'], 'reportPath': report['reportPath']})}',
      );
    }
  }
}
