/// 应用自有 Markdown 内容库：示例、教程与整库校验共用的纯 Dart 模型。
///
/// 内容以 `assets/content/note_examples_*.json` 与
/// `assets/content/note_tutorials.json` 为准，一个条目同时承载：
///
/// - 内核内容仓库需要的字段（`id` / `language` / `type` / `locale` / `level` /
///   `title` / `summary` / `concepts` / `source` / `license` / `updatedAt` /
///   `code` / `expectedOutput`），因此可以直接转成 `ContentCatalog`；
/// - 本站点校验需要的具体预期（`expectedHtml` / `forbiddenHtml` /
///   `expectedOutline` / `expectedTaskCount` / `expectedFrontMatter` /
///   `expectedStats` / `fenceLanguage`）；
/// - 教程需要的讲解（`explain` / `objective` / `pitfalls` / `exercises`）。
///
/// 这个文件不依赖 Flutter，`tool/verify_note_content.dart` 可以在纯 Dart
/// 环境里跑完整枚举校验；Widget 级校验在 `test/note_content_test.dart`。
library;

import 'dart:convert';

import 'package:qfli_studio_core/content/content_repository.dart';

/// 示例分片资源（按分类拆分，便于审阅与 diff）。
const String noteInlineExamplesAsset =
    'assets/content/note_examples_inline.json';
const String noteBlocksExamplesAsset =
    'assets/content/note_examples_blocks.json';
const String noteTablesExamplesAsset =
    'assets/content/note_examples_tables.json';
const String noteLinksExamplesAsset = 'assets/content/note_examples_links.json';
const String noteMathExamplesAsset = 'assets/content/note_examples_math.json';
const String noteGfmExamplesAsset = 'assets/content/note_examples_gfm.json';
const String noteDocumentsExamplesAsset =
    'assets/content/note_examples_documents.json';
const String noteLanguagesExamplesAsset =
    'assets/content/note_examples_languages.json';

/// 教程资源。
const String noteTutorialsAsset = 'assets/content/note_tutorials.json';

/// 本产品内容库的完整资源清单（root 按这份清单登记 pubspec）。
const List<String> noteContentAssetKeys = [
  noteInlineExamplesAsset,
  noteBlocksExamplesAsset,
  noteTablesExamplesAsset,
  noteLinksExamplesAsset,
  noteMathExamplesAsset,
  noteGfmExamplesAsset,
  noteDocumentsExamplesAsset,
  noteLanguagesExamplesAsset,
  noteTutorialsAsset,
];

/// 仅示例分片（不含教程）。
const List<String> noteExampleAssetKeys = [
  noteInlineExamplesAsset,
  noteBlocksExamplesAsset,
  noteTablesExamplesAsset,
  noteLinksExamplesAsset,
  noteMathExamplesAsset,
  noteGfmExamplesAsset,
  noteDocumentsExamplesAsset,
  noteLanguagesExamplesAsset,
];

/// 内容分类。分类集合由内容库自身定义，校验时要求每一类都非空。
abstract final class NoteContentCategories {
  static const inline = 'inline';
  static const blocks = 'blocks';
  static const tables = 'tables';
  static const links = 'links';
  static const math = 'math';
  static const gfm = 'gfm';
  static const documents = 'documents';

  static const all = <String>{
    inline,
    blocks,
    tables,
    links,
    math,
    gfm,
    documents,
  };
}

/// 难度分级。
abstract final class NoteContentLevels {
  static const beginner = 'beginner';
  static const intermediate = 'intermediate';
  static const advanced = 'advanced';

  static const all = <String>{beginner, intermediate, advanced};
}

/// 内容库允许声明的围栏语言（规范名）。
///
/// 这里只描述「内容声称哪种高亮」，真正的解析能力由
/// `CodeHighlighter.resolve` 决定；Widget 测试会逐个断言两者一致，
/// 所以任何一边改名都会立刻失败。
const Set<String> noteCanonicalFenceLanguages = {
  'bash',
  'c',
  'cpp',
  'csharp',
  'css',
  'dart',
  'diff',
  'dockerfile',
  'go',
  'ini',
  'java',
  'javascript',
  'json',
  'kotlin',
  'lua',
  'makefile',
  'markdown',
  'objectivec',
  'php',
  'powershell',
  'python',
  'ruby',
  'rust',
  'scala',
  'sql',
  'swift',
  'typescript',
  'xml',
  'yaml',
};

/// 内容库最低条目数。新增内容只能让实际数量上升。
const int noteMinimumExampleCount = 180;

/// 每条示例的代码归一化后至少要有这么多「有效字符」。
///
/// 允许 `#`、`$x$` 这类极短但断言明确的边界示例；真正的「有意义」由
/// `expectedOutput` 长度 + 至少一条机器断言共同保证。
const int noteMinimumCodeLength = 1;

/// 一条示例的完整定义。
class NoteExample {
  const NoteExample({
    required this.id,
    required this.language,
    required this.type,
    required this.locale,
    required this.level,
    required this.category,
    required this.title,
    required this.summary,
    required this.concepts,
    required this.source,
    required this.license,
    required this.updatedAt,
    required this.code,
    required this.expectedOutput,
    required this.expectedHtml,
    required this.forbiddenHtml,
    required this.expectedText,
    required this.outline,
    required this.taskCount,
    required this.hasFrontMatterExpectation,
    required this.frontMatter,
    required this.stats,
    required this.fenceLanguage,
    required this.hasFenceLanguageExpectation,
    required this.expectedFenceLanguage,
    required this.file,
    required this.index,
    this.exactHtml,
  });

  final String id;
  final String language;
  final String type;
  final String locale;
  final String level;
  final String category;
  final String title;
  final String summary;
  final List<String> concepts;
  final String source;
  final String license;
  final String updatedAt;

  /// Markdown 源码（渲染输入）。
  final String code;

  /// 人读的预期输出说明。
  final String expectedOutput;

  /// 必须出现在导出 HTML 片段里的子串。
  final List<String> expectedHtml;

  /// 必须不出现在导出 HTML 片段里的子串。
  final List<String> forbiddenHtml;

  /// 完整正文预期，允许空字符串来验证「不应渲染任何正文」。
  final String? exactHtml;

  /// 预览里必须能看到的文字（富文本按拼接后的纯文本匹配）。
  final List<String> expectedText;

  /// 期望大纲（级别 + 标题），为 null 表示不校验。
  final List<NoteOutlineExpectation>? outline;

  /// 期望任务项数量，为 null 表示不校验。
  final int? taskCount;

  /// 是否声明了 Front Matter 预期（`null` 表示「应当没有 Front Matter」）。
  final bool hasFrontMatterExpectation;
  final Map<String, String>? frontMatter;

  /// 期望字数统计（只比对给出的键）。
  final NoteStatsExpectation? stats;

  /// 源码里出现的围栏语言（原样，例如 `js`）。
  final String? fenceLanguage;

  /// 是否声明了高亮语言预期（`null` 表示「应当解析不出高亮语言」）。
  final bool hasFenceLanguageExpectation;
  final String? expectedFenceLanguage;

  /// 来源文件名与文件内序号，用于报错定位与整库去重。
  final String file;
  final int index;

  /// 是否至少有一条机器可验证的断言。
  bool get hasAssertions =>
      expectedHtml.isNotEmpty ||
      forbiddenHtml.isNotEmpty ||
      exactHtml != null ||
      outline != null ||
      taskCount != null ||
      hasFrontMatterExpectation ||
      stats != null;

  /// 归一化源码：去掉多余空白，用于重复检测。
  String get normalizedCode =>
      code.replaceAll('\r\n', '\n').replaceAll(RegExp(r'[ \t]+'), ' ').trim();

  @override
  String toString() => 'NoteExample($id)';

  /// 仅用于校验器自测与工具场景的轻量拷贝。
  NoteExample copyWith({
    String? id,
    String? title,
    String? category,
    String? level,
    String? code,
    List<String>? expectedHtml,
    List<String>? forbiddenHtml,
  }) {
    return NoteExample(
      id: id ?? this.id,
      language: language,
      type: type,
      locale: locale,
      level: level ?? this.level,
      category: category ?? this.category,
      title: title ?? this.title,
      summary: summary,
      concepts: concepts,
      source: source,
      license: license,
      updatedAt: updatedAt,
      code: code ?? this.code,
      expectedOutput: expectedOutput,
      expectedHtml: expectedHtml ?? this.expectedHtml,
      forbiddenHtml: forbiddenHtml ?? this.forbiddenHtml,
      expectedText: expectedText,
      outline: outline,
      taskCount: taskCount,
      hasFrontMatterExpectation: hasFrontMatterExpectation,
      frontMatter: frontMatter,
      stats: stats,
      fenceLanguage: fenceLanguage,
      hasFenceLanguageExpectation: hasFenceLanguageExpectation,
      expectedFenceLanguage: expectedFenceLanguage,
      exactHtml: exactHtml,
      file: file,
      index: index,
    );
  }
}

/// 大纲预期项。
class NoteOutlineExpectation {
  const NoteOutlineExpectation({required this.level, required this.title});

  final int level;
  final String title;

  @override
  String toString() => '$level:$title';
}

/// 字数预期（只比对非空字段）。
class NoteStatsExpectation {
  const NoteStatsExpectation({this.cjkCharacters, this.latinWords});

  final int? cjkCharacters;
  final int? latinWords;

  @override
  String toString() => 'cjk=$cjkCharacters latin=$latinWords';
}

/// 教程练习。
class NoteExercise {
  const NoteExercise({
    required this.prompt,
    required this.hint,
    required this.answer,
  });

  final String prompt;
  final String hint;
  final String answer;

  ContentExercise toCore() =>
      ContentExercise(prompt: prompt, hint: hint, answer: answer);
}

/// 教程里的一节课。
class NoteLesson {
  const NoteLesson({
    required this.id,
    required this.title,
    required this.summary,
    required this.concepts,
    required this.objective,
    required this.prerequisites,
    required this.pitfalls,
    required this.explain,
    required this.code,
    required this.output,
    required this.expectedHtml,
    required this.forbiddenHtml,
    required this.exampleIds,
    required this.exercises,
    required this.file,
  });

  final String id;
  final String title;
  final String summary;
  final List<String> concepts;
  final String objective;
  final List<String> prerequisites;
  final List<String> pitfalls;

  /// 讲解正文（课程主体）。
  final String explain;

  /// 示例源码，必须是可直接渲染的 Markdown。
  final String code;

  /// 人读的预期输出说明。
  final String output;

  final List<String> expectedHtml;
  final List<String> forbiddenHtml;

  /// 本节课引用的示例 id，必须都能在示例库里找到。
  final List<String> exampleIds;

  final List<NoteExercise> exercises;
  final String file;

  TutorialLessonContent toCore(String fallbackType) => TutorialLessonContent(
    id: id,
    title: title,
    summary: summary,
    concepts: concepts,
    explain: explain,
    code: code,
    output: output,
    objective: objective,
    prerequisites: prerequisites,
    pitfalls: pitfalls,
    exercises: [for (final exercise in exercises) exercise.toCore()],
  );
}

/// 一篇教程（章节集合）。
class NoteTutorial {
  const NoteTutorial({
    required this.id,
    required this.language,
    required this.type,
    required this.locale,
    required this.level,
    required this.title,
    required this.summary,
    required this.concepts,
    required this.source,
    required this.license,
    required this.updatedAt,
    required this.lessons,
    required this.file,
  });

  final String id;
  final String language;
  final String type;
  final String locale;
  final String level;
  final String title;
  final String summary;
  final List<String> concepts;
  final String source;
  final String license;
  final String updatedAt;
  final List<NoteLesson> lessons;
  final String file;

  TutorialContent toCore() => TutorialContent(
    id: id,
    language: language,
    type: type,
    locale: locale,
    level: level,
    title: title,
    summary: summary,
    concepts: concepts,
    source: source,
    license: license,
    updatedAt: updatedAt,
    lessons: [for (final lesson in lessons) lesson.toCore(type)],
  );
}

/// 整库：所有示例与教程，附带来源文件声明。
class NoteContentInventory {
  const NoteContentInventory({
    required this.schemaVersion,
    required this.examples,
    required this.tutorials,
    required this.exampleFiles,
    required this.declaredExampleCounts,
  });

  final int schemaVersion;
  final List<NoteExample> examples;
  final List<NoteTutorial> tutorials;

  /// 示例文件 → 实际条目数。
  final Map<String, int> exampleFiles;

  /// 示例文件 → JSON 里声明的数量（用于发现截断/漏写）。
  final Map<String, int> declaredExampleCounts;

  List<NoteLesson> get lessons => [for (final t in tutorials) ...t.lessons];

  /// 仅用于校验器自测与工具场景的轻量拷贝。
  NoteContentInventory copyWith({
    List<NoteExample>? examples,
    List<NoteTutorial>? tutorials,
    Map<String, int>? declaredExampleCounts,
  }) {
    return NoteContentInventory(
      schemaVersion: schemaVersion,
      examples: examples ?? this.examples,
      tutorials: tutorials ?? this.tutorials,
      exampleFiles: exampleFiles,
      declaredExampleCounts:
          declaredExampleCounts ?? this.declaredExampleCounts,
    );
  }

  Set<String> get exampleIds => {for (final e in examples) e.id};

  /// 转成内核 `ContentCatalog`，供 `LocalContentAdapter` 直接消费。
  ContentCatalog toContentCatalog() => ContentCatalog(
    schemaVersion: schemaVersion,
    tutorials: [for (final tutorial in tutorials) tutorial.toCore()],
    examples: [
      for (final example in examples)
        ExampleContent(
          id: example.id,
          language: example.language,
          type: example.type,
          locale: example.locale,
          level: example.level,
          title: example.title,
          summary: example.summary,
          concepts: example.concepts,
          source: example.source,
          license: example.license,
          updatedAt: example.updatedAt,
          code: example.code,
          expectedOutput: example.expectedOutput,
          inputFixtures: const {},
          templateType: example.category,
        ),
    ],
  );

  /// 从「文件名 → JSON 文本」构造整库。
  ///
  /// 解析失败抛 [NoteContentFormatException]，不会静默跳过条目。
  factory NoteContentInventory.fromDocuments(Map<String, String> documents) {
    final examples = <NoteExample>[];
    final tutorials = <NoteTutorial>[];
    final exampleFiles = <String, int>{};
    final declared = <String, int>{};
    var schemaVersion = 1;

    // 排序让解析结果与文件系统枚举顺序无关。
    final names = documents.keys.toList()..sort();
    for (final name in names) {
      final source = documents[name]!;
      final Object? decoded;
      try {
        decoded = jsonDecode(source);
      } on FormatException catch (error) {
        throw NoteContentFormatException(name, 'JSON 解析失败：${error.message}');
      }
      if (decoded is! Map<String, Object?>) {
        throw NoteContentFormatException(name, '顶层必须是对象');
      }
      final version = decoded['schemaVersion'];
      if (version is! int || version != 1) {
        throw NoteContentFormatException(name, '不支持的 schemaVersion：$version');
      }
      schemaVersion = version;
      final entries = decoded['entries'];
      if (entries is! List) {
        throw NoteContentFormatException(name, 'entries 必须是数组');
      }
      final count = decoded['count'];
      if (name.contains('_examples_')) {
        exampleFiles[name] = entries.length;
        if (count is int) declared[name] = count;
        for (var i = 0; i < entries.length; i++) {
          examples.add(_parseExample(entries[i], name, i));
        }
      } else if (name.contains('_tutorials')) {
        for (var i = 0; i < entries.length; i++) {
          tutorials.add(_parseTutorial(entries[i], name, i));
        }
      } else {
        throw NoteContentFormatException(name, '无法判断是示例还是教程文件');
      }
    }

    return NoteContentInventory(
      schemaVersion: schemaVersion,
      examples: List.unmodifiable(examples),
      tutorials: List.unmodifiable(tutorials),
      exampleFiles: Map.unmodifiable(exampleFiles),
      declaredExampleCounts: Map.unmodifiable(declared),
    );
  }
}

/// 内容文件格式错误。
class NoteContentFormatException implements Exception {
  const NoteContentFormatException(this.document, this.message);

  final String document;
  final String message;

  @override
  String toString() => '内容文件 $document 无效：$message';
}

Map<String, Object?> _map(Object? value, String path) {
  if (value is Map) return value.cast<String, Object?>();
  throw NoteContentFormatException(path, '条目必须是对象');
}

String _text(Object? value) => value is String ? value.trim() : '';

String _raw(Object? value) => value is String ? value : '';

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

List<String> _strings(Object? value, {bool keepEmpty = false}) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is String && (keepEmpty || item.trim().isNotEmpty)) item,
  ];
}

String? _nullableText(Object? value) {
  if (value == null) return null;
  final text = _text(value);
  return text;
}

NoteExample _parseExample(Object? raw, String file, int index) {
  final map = _map(raw, '$file.entries[$index]');
  final id = _text(map['id']);
  final path = id.isEmpty ? '$file.entries[$index]' : id;

  final outlineValue = map['expectedOutline'];
  List<NoteOutlineExpectation>? outline;
  if (outlineValue is List) {
    outline = [
      for (final item in outlineValue)
        NoteOutlineExpectation(
          level: _int(_map(item, path)['level']) ?? 0,
          title: _text(_map(item, path)['title']),
        ),
    ];
  }

  NoteStatsExpectation? stats;
  final statsValue = map['expectedStats'];
  if (statsValue is Map) {
    final statsMap = statsValue.cast<String, Object?>();
    stats = NoteStatsExpectation(
      cjkCharacters: _int(statsMap['cjk']),
      latinWords: _int(statsMap['latin']),
    );
  }

  Map<String, String>? frontMatter;
  final frontMatterValue = map['expectedFrontMatter'];
  if (frontMatterValue is Map) {
    frontMatter = {
      for (final entry in frontMatterValue.entries)
        if (entry.key is String) entry.key as String: '${entry.value}',
    };
  }

  return NoteExample(
    id: id,
    language: _text(map['language']),
    type: _text(map['type']),
    locale: _text(map['locale']),
    level: _text(map['level']),
    category: _text(map['category']),
    title: _text(map['title']),
    summary: _text(map['summary']),
    concepts: _strings(map['concepts']),
    source: _text(map['source']),
    license: _text(map['license']),
    updatedAt: _text(map['updatedAt']),
    code: _raw(map['code']),
    expectedOutput: _text(map['expectedOutput']),
    expectedHtml: _strings(map['expectedHtml'], keepEmpty: true),
    forbiddenHtml: _strings(map['forbiddenHtml'], keepEmpty: true),
    exactHtml: map['expectedExactHtml'] is String
        ? map['expectedExactHtml'] as String
        : null,
    expectedText: _strings(map['expectedText'], keepEmpty: true),
    outline: outline,
    taskCount: _int(map['expectedTaskCount']),
    hasFrontMatterExpectation: map.containsKey('expectedFrontMatter'),
    frontMatter: frontMatter,
    stats: stats,
    fenceLanguage: _nullableText(map['fenceLanguage']),
    hasFenceLanguageExpectation: map.containsKey('expectedFenceLanguage'),
    expectedFenceLanguage: _nullableText(map['expectedFenceLanguage']),
    file: file,
    index: index,
  );
}

NoteTutorial _parseTutorial(Object? raw, String file, int index) {
  final map = _map(raw, '$file.entries[$index]');
  final lessonsValue = map['lessons'];
  if (lessonsValue is! List || lessonsValue.isEmpty) {
    throw NoteContentFormatException(file, '教程 ${_text(map['id'])} 没有 lessons');
  }
  return NoteTutorial(
    id: _text(map['id']),
    language: _text(map['language']),
    type: _text(map['type']),
    locale: _text(map['locale']),
    level: _text(map['level']),
    title: _text(map['title']),
    summary: _text(map['summary']),
    concepts: _strings(map['concepts']),
    source: _text(map['source']),
    license: _text(map['license']),
    updatedAt: _text(map['updatedAt']),
    file: file,
    lessons: [
      for (var i = 0; i < lessonsValue.length; i++)
        _parseLesson(lessonsValue[i], file, i),
    ],
  );
}

NoteLesson _parseLesson(Object? raw, String file, int index) {
  final map = _map(raw, '$file.lessons[$index]');
  final exercisesValue = map['exercises'];
  return NoteLesson(
    id: _text(map['id']),
    title: _text(map['title']),
    summary: _text(map['summary']),
    concepts: _strings(map['concepts']),
    objective: _text(map['objective']),
    prerequisites: _strings(map['prerequisites']),
    pitfalls: _strings(map['pitfalls']),
    explain: _raw(map['explain']),
    code: _raw(map['code']),
    output: _text(map['output']),
    expectedHtml: _strings(map['expectedHtml'], keepEmpty: true),
    forbiddenHtml: _strings(map['forbiddenHtml'], keepEmpty: true),
    exampleIds: _strings(map['exampleIds']),
    file: file,
    exercises: [
      if (exercisesValue is List)
        for (final item in exercisesValue)
          NoteExercise(
            prompt: _text(_map(item, '$file.$index.exercise')['prompt']),
            hint: _text(_map(item, '$file.$index.exercise')['hint']),
            answer: _raw(_map(item, '$file.$index.exercise')['answer']),
          ),
    ],
  );
}
