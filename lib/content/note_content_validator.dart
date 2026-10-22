/// 整库校验：枚举全部示例与教程，逐条对照真实 Markdown 解析/导出结果。
///
/// 这里刻意**不使用**「只数数量」的检查：每条示例都必须至少有一条机器可验证
/// 的断言（预期 HTML、禁止出现的片段、大纲、任务数、Front Matter 或字数），
/// 并且断言必须对着 `MarkdownHtmlExporter.renderBody` 的真实输出成立。
///
/// 重复检测分三层：
/// 1. id 唯一；
/// 2. 标题（去空白/大小写）唯一；
/// 3. 归一化源码唯一，且任意两条的字符 4-gram Jaccard 相似度低于阈值
///    —— 专门用来抓「改个数字就是新条目」的模板化内容。
library;

import 'package:qfli_note/markdown/md_analysis.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_resource_policy.dart';

import 'note_content.dart';
import 'note_content_manifest.dart';

/// 相似度阈值：任意两条示例的字符 4-gram Jaccard 不得超过该值。
const double noteMaxSourceSimilarity = 0.85;

/// 讲解正文最短长度（字符），避免占位式一句话讲解。
const int noteMinimumExplainLength = 60;

/// 人读预期输出最短长度。
const int noteMinimumExpectedOutputLength = 10;

enum NoteContentIssueKind {
  /// 数量/结构问题（缺条目、分类为空、声明数量不符）。
  structure,

  /// 重复或模板化内容。
  duplicate,

  /// 字段缺失或过短。
  content,

  /// 预期与实际渲染不符。
  rendering,

  /// 离线策略违规（远程资源、脚本）。
  offline,

  /// 教程交叉引用问题。
  reference,
}

class NoteContentIssue {
  const NoteContentIssue(this.path, this.message, this.kind);

  final String path;
  final String message;
  final NoteContentIssueKind kind;

  @override
  String toString() => '[${kind.name}] $path: $message';
}

/// 整库统计，便于报告与回归对比。
class NoteContentStatistics {
  const NoteContentStatistics({
    required this.exampleCount,
    required this.lessonCount,
    required this.tutorialCount,
    required this.byCategory,
    required this.byLevel,
    required this.fenceLanguages,
    required this.assertionCoverage,
  });

  final int exampleCount;
  final int lessonCount;
  final int tutorialCount;
  final Map<String, int> byCategory;
  final Map<String, int> byLevel;
  final Map<String, int> fenceLanguages;

  /// 至少有一条 HTML 断言的示例数量。
  final int assertionCoverage;
}

class NoteContentReport {
  const NoteContentReport(this.issues, this.statistics);

  final List<NoteContentIssue> issues;
  final NoteContentStatistics statistics;

  bool get isValid => issues.isEmpty;

  List<NoteContentIssue> issuesOf(NoteContentIssueKind kind) => [
    for (final issue in issues)
      if (issue.kind == kind) issue,
  ];

  String summary() {
    final buffer = StringBuffer()
      ..writeln(
        '示例：${statistics.exampleCount} 条'
        '（断言覆盖 ${statistics.assertionCoverage} 条）',
      )
      ..writeln(
        '教程：${statistics.tutorialCount} 篇 / ${statistics.lessonCount} 节课',
      )
      ..writeln('分类：${statistics.byCategory}')
      ..writeln('难度：${statistics.byLevel}')
      ..writeln('围栏语言：${statistics.fenceLanguages}');
    if (issues.isEmpty) {
      buffer.writeln('结论：通过');
    } else {
      buffer.writeln('问题 ${issues.length} 个：');
      for (final issue in issues) {
        buffer.writeln('  $issue');
      }
    }
    return buffer.toString();
  }
}

abstract final class NoteContentValidator {
  /// 校验整库。所有检查都是纯函数，可重复运行。
  static NoteContentReport validate(NoteContentInventory inventory) {
    final issues = <NoteContentIssue>[];
    void report(String path, String message, NoteContentIssueKind kind) =>
        issues.add(NoteContentIssue(path, message, kind));

    _validateCounts(inventory, report);
    _validateExamples(inventory, report);
    _validateDuplicates(inventory, report);
    _validateTutorials(inventory, report);

    final byCategory = <String, int>{};
    final byLevel = <String, int>{};
    final fences = <String, int>{};
    var assertionCoverage = 0;
    for (final example in inventory.examples) {
      byCategory.update(example.category, (v) => v + 1, ifAbsent: () => 1);
      byLevel.update(example.level, (v) => v + 1, ifAbsent: () => 1);
      for (final language in _fenceLanguages(example.code)) {
        fences.update(language, (v) => v + 1, ifAbsent: () => 1);
      }
      if (example.expectedHtml.isNotEmpty ||
          example.forbiddenHtml.isNotEmpty ||
          example.exactHtml != null) {
        assertionCoverage++;
      }
    }

    return NoteContentReport(
      List.unmodifiable(issues),
      NoteContentStatistics(
        exampleCount: inventory.examples.length,
        lessonCount: inventory.lessons.length,
        tutorialCount: inventory.tutorials.length,
        byCategory: Map.unmodifiable(byCategory),
        byLevel: Map.unmodifiable(byLevel),
        fenceLanguages: Map.unmodifiable(fences),
        assertionCoverage: assertionCoverage,
      ),
    );
  }

  // ------------------------------------------------------------- structure

  static void _validateCounts(
    NoteContentInventory inventory,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    // count 与 entries 同属被测 JSON，二者一起删减时仍会相等；固定清单
    // 才能发现条目改名、整片遗漏或同步修改 count 后的截断。
    final actualFiles = inventory.exampleFiles.keys.toSet();
    _validateIds(
      'inventory.files',
      noteAuthoredExampleIdsByFile.keys.toSet(),
      actualFiles,
      report,
    );
    for (final entry in noteAuthoredExampleIdsByFile.entries) {
      final actual = inventory.examples
          .where((e) => e.file == entry.key)
          .toList();
      _validateIds(entry.key, entry.value, {
        for (final e in actual) e.id,
      }, report);
      if (inventory.exampleFiles[entry.key] != actual.length) {
        report(entry.key, '文件条目数与已加载示例不符', NoteContentIssueKind.structure);
      }
    }
    _validateIds(
      'inventory.tutorials',
      noteAuthoredLessonIdsByTutorial.keys.toSet(),
      {for (final t in inventory.tutorials) t.id},
      report,
    );
    for (final tutorial in inventory.tutorials) {
      final expected = noteAuthoredLessonIdsByTutorial[tutorial.id];
      if (expected != null) {
        _validateIds(tutorial.id, expected, {
          for (final l in tutorial.lessons) l.id,
        }, report);
      }
    }
    if (inventory.examples.length < noteMinimumExampleCount) {
      report(
        'inventory',
        '示例数量 ${inventory.examples.length} 少于下限 $noteMinimumExampleCount',
        NoteContentIssueKind.structure,
      );
    }
    if (inventory.tutorials.isEmpty) {
      report('inventory', '没有任何教程', NoteContentIssueKind.structure);
    }
    for (final entry in inventory.exampleFiles.entries) {
      final declared = inventory.declaredExampleCounts[entry.key];
      if (declared == null) {
        report(entry.key, '缺少 count 声明', NoteContentIssueKind.structure);
      } else if (declared != entry.value) {
        report(
          entry.key,
          '声明 count=$declared 与实际条目 ${entry.value} 不符（内容被截断或漏写）',
          NoteContentIssueKind.structure,
        );
      }
      if (entry.value == 0) {
        report(entry.key, '文件里没有任何条目', NoteContentIssueKind.structure);
      }
    }
    if (inventory.exampleFiles.isEmpty) {
      report('inventory', '没有加载到任何示例文件', NoteContentIssueKind.structure);
    }
    for (final category in NoteContentCategories.all) {
      final count = inventory.examples
          .where((e) => e.category == category)
          .length;
      if (count == 0) {
        report('category:$category', '分类为空', NoteContentIssueKind.structure);
      }
    }
    for (final example in inventory.examples) {
      if (!NoteContentCategories.all.contains(example.category)) {
        report(
          example.id,
          '未知分类 ${example.category}',
          NoteContentIssueKind.structure,
        );
      }
      if (!NoteContentLevels.all.contains(example.level)) {
        report(
          example.id,
          '未知难度 ${example.level}',
          NoteContentIssueKind.structure,
        );
      }
    }
    for (final level in NoteContentLevels.all) {
      if (!inventory.examples.any((e) => e.level == level)) {
        report('level:$level', '难度分级为空', NoteContentIssueKind.structure);
      }
    }
  }

  // -------------------------------------------------------------- examples

  static void _validateExamples(
    NoteContentInventory inventory,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    for (final example in inventory.examples) {
      final id = example.id;
      for (final field in <MapEntry<String, String>>[
        MapEntry('id', example.id),
        MapEntry('language', example.language),
        MapEntry('type', example.type),
        MapEntry('locale', example.locale),
        MapEntry('title', example.title),
        MapEntry('summary', example.summary),
        MapEntry('source', example.source),
        MapEntry('license', example.license),
        MapEntry('updatedAt', example.updatedAt),
        MapEntry('expectedOutput', example.expectedOutput),
      ]) {
        if (field.value.isEmpty) {
          report(id, '字段 ${field.key} 为空', NoteContentIssueKind.content);
        }
      }
      if (example.type != 'markdown' || example.language != 'markdown') {
        report(id, 'type/language 必须是 markdown', NoteContentIssueKind.content);
      }
      if (example.concepts.isEmpty) {
        report(id, 'concepts 为空', NoteContentIssueKind.content);
      }
      if (example.code.trim().length < noteMinimumCodeLength) {
        report(id, '源码过短，无法构成有意义的示例', NoteContentIssueKind.content);
      }
      if (example.expectedOutput.length < noteMinimumExpectedOutputLength) {
        report(id, 'expectedOutput 过短，缺少具体预期', NoteContentIssueKind.content);
      }
      if (!example.hasAssertions) {
        report(id, '没有任何机器可验证的断言', NoteContentIssueKind.rendering);
      }
      for (final fragment in [
        ...example.expectedHtml,
        ...example.forbiddenHtml,
      ]) {
        if (fragment.trim().isEmpty) {
          report(id, 'HTML 断言不能为空白或空字符串', NoteContentIssueKind.rendering);
        }
      }
      if (example.hasFenceLanguageExpectation &&
          example.expectedFenceLanguage != null &&
          !noteCanonicalFenceLanguages.contains(
            example.expectedFenceLanguage,
          )) {
        report(
          id,
          'expectedFenceLanguage=${example.expectedFenceLanguage} 不在规范语言集合内',
          NoteContentIssueKind.content,
        );
      }
      _validateRender(example, report);
    }
  }

  static void _validateRender(
    NoteExample example,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    final id = example.id;
    final String html;
    try {
      html = MarkdownHtmlExporter.renderBody(example.code);
    } catch (error) {
      report(id, '渲染抛出异常：$error', NoteContentIssueKind.rendering);
      return;
    }

    for (final fragment in example.expectedHtml) {
      if (!html.contains(fragment)) {
        report(
          id,
          '预期 HTML 片段缺失：${_quote(fragment)}；实际 ${_quote(html)}',
          NoteContentIssueKind.rendering,
        );
      }
    }
    for (final fragment in example.forbiddenHtml) {
      if (html.contains(fragment)) {
        report(
          id,
          '禁止的 HTML 片段出现：${_quote(fragment)}',
          NoteContentIssueKind.rendering,
        );
      }
    }
    if (example.exactHtml != null && html != example.exactHtml) {
      report(
        id,
        '正文不符：期望 ${_quote(example.exactHtml!)}，实际 ${_quote(html)}',
        NoteContentIssueKind.rendering,
      );
    }

    final outline = example.outline;
    if (outline != null) {
      final actual = [
        for (final entry in MarkdownAnalysis.outline(example.code))
          '${entry.level}:${entry.title}',
      ];
      final expected = [
        for (final entry in outline) '${entry.level}:${entry.title}',
      ];
      if (actual.join('|') != expected.join('|')) {
        report(
          id,
          '大纲不符：期望 $expected，实际 $actual',
          NoteContentIssueKind.rendering,
        );
      }
    }

    final taskCount = example.taskCount;
    if (taskCount != null) {
      final actual = MarkdownAnalysis.taskOffsets(example.code).length;
      if (actual != taskCount) {
        report(
          id,
          '任务项数量不符：期望 $taskCount，实际 $actual',
          NoteContentIssueKind.rendering,
        );
      }
    }

    if (example.hasFrontMatterExpectation) {
      final actual = MarkdownAnalysis.frontMatter(example.code);
      final expected = example.frontMatter;
      if (expected == null) {
        if (actual != null) {
          report(
            id,
            '不应有 Front Matter，实际解析出 ${actual.entries}',
            NoteContentIssueKind.rendering,
          );
        }
      } else {
        if (actual == null) {
          report(
            id,
            '期望 Front Matter $expected，实际为 null',
            NoteContentIssueKind.rendering,
          );
        } else if (!_sameMap(actual.entries, expected)) {
          report(
            id,
            'Front Matter 不符：期望 $expected，实际 ${actual.entries}',
            NoteContentIssueKind.rendering,
          );
        }
      }
    }

    final stats = example.stats;
    if (stats != null) {
      final actual = MarkdownAnalysis.stats(example.code);
      if (stats.cjkCharacters != null &&
          stats.cjkCharacters != actual.cjkCharacters) {
        report(
          id,
          '中文字数不符：期望 ${stats.cjkCharacters}，实际 ${actual.cjkCharacters}',
          NoteContentIssueKind.rendering,
        );
      }
      if (stats.latinWords != null && stats.latinWords != actual.latinWords) {
        report(
          id,
          '英文词数不符：期望 ${stats.latinWords}，实际 ${actual.latinWords}',
          NoteContentIssueKind.rendering,
        );
      }
    }

    final fence = example.fenceLanguage;
    if (fence != null) {
      final languages = _fenceLanguages(example.code);
      if (!languages.contains(fence)) {
        report(id, '源码里没有语言为 $fence 的围栏代码块', NoteContentIssueKind.content);
      }
      final expected = example.expectedFenceLanguage;
      if (expected != null && !html.contains('language-$fence')) {
        report(id, '代码块应带 language-$fence 类', NoteContentIssueKind.rendering);
      }
    }

    _validateOffline(
      id,
      MarkdownHtmlExporter.renderDocument(example.code, title: example.title),
      report,
    );
  }

  static void _validateOffline(
    String id,
    String html,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    // 检查完整独立文档，避免正文安全却从外壳加载 CDN。仅可读的远程地址
    // 不算依赖；实际资源属性、活动标签与 CSS 请求才是失败证据。
    final active = RegExp(
      r'<(?:script|iframe|object|embed|link|base|form|svg|video|audio)\b',
      caseSensitive: false,
    );
    if (active.hasMatch(html)) {
      report(id, '导出文档包含活动内容或外部资源依赖', NoteContentIssueKind.offline);
    }
    final references = RegExp(
      r'''\b(src|href|srcset)\s*=\s*["']([^"']*)["']''',
      caseSensitive: false,
    );
    for (final tag in RegExp(r'<[^>]+>').allMatches(html)) {
      final markup = tag.group(0)!;
      if (RegExp(r'\son[a-z]+\s*=', caseSensitive: false).hasMatch(markup)) {
        report(id, '导出标签包含活动事件属性', NoteContentIssueKind.offline);
      }
      for (final match in references.allMatches(markup)) {
        final attribute = match.group(1)!.toLowerCase();
        final reference = match.group(2)!;
        final allowed = attribute == 'href'
            ? MarkdownResourcePolicy.isExportableHref(reference)
            : attribute == 'src' &&
                  MarkdownResourcePolicy.canLoadImage(reference);
        if (!allowed) {
          report(
            id,
            '导出文档包含被阻止资源 $attribute=$reference',
            NoteContentIssueKind.offline,
          );
        }
      }
    }
    for (final style in RegExp(
      r'<style\b[^>]*>([\s\S]*?)</style>',
      caseSensitive: false,
    ).allMatches(html)) {
      if (RegExp(
        r'@import\b|url\s*\(',
        caseSensitive: false,
      ).hasMatch(style.group(1)!)) {
        report(id, '导出样式包含外部资源请求', NoteContentIssueKind.offline);
      }
    }
    if (html.contains('<!--')) {
      report(id, 'HTML 注释未被清洗', NoteContentIssueKind.offline);
    }
  }

  // ------------------------------------------------------------ duplicates

  static void _validateDuplicates(
    NoteContentInventory inventory,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    final byId = <String, String>{};
    final byTitle = <String, String>{};
    final byCode = <String, String>{};
    final tokens = <String, Set<String>>{};

    for (final example in inventory.examples) {
      final id = example.id;
      if (id.isEmpty) continue;
      final previousId = byId[id];
      if (previousId != null) {
        report(
          '$id@${example.file}',
          '重复的 id，已出现在 $previousId',
          NoteContentIssueKind.duplicate,
        );
      } else {
        byId[id] = '${example.file}#${example.index}';
      }

      final title = _normalize(example.title);
      if (title.isNotEmpty) {
        final previousTitle = byTitle[title];
        if (previousTitle != null) {
          report(
            id,
            '重复的标题“${example.title}”，与 $previousTitle 相同',
            NoteContentIssueKind.duplicate,
          );
        } else {
          byTitle[title] = id;
        }
      }

      final code = example.normalizedCode;
      final previousCode = byCode[code];
      if (previousCode != null) {
        report(id, '源码与 $previousCode 完全相同', NoteContentIssueKind.duplicate);
      } else {
        byCode[code] = id;
      }
      tokens[id] = _tokenize(code);
    }

    // 近似重复：模板化内容（只改数字/少量词）会在这里被抓出来。
    final ids = tokens.keys.toList();
    for (var i = 0; i < ids.length; i++) {
      for (var j = i + 1; j < ids.length; j++) {
        final a = tokens[ids[i]]!;
        final b = tokens[ids[j]]!;
        if (a.isEmpty || b.isEmpty) continue;
        final similarity = _jaccard(a, b);
        if (similarity >= noteMaxSourceSimilarity) {
          report(
            ids[j],
            '与 ${ids[i]} 过于相似（Jaccard ${similarity.toStringAsFixed(2)}），疑似模板化变体',
            NoteContentIssueKind.duplicate,
          );
        }
      }
    }
  }

  // ------------------------------------------------------------- tutorials

  static void _validateTutorials(
    NoteContentInventory inventory,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    final exampleIds = inventory.exampleIds;
    final lessonIds = <String>{};
    final tutorialIds = <String>{};

    for (final tutorial in inventory.tutorials) {
      if (!tutorialIds.add(tutorial.id)) {
        report(tutorial.id, '重复的教程 id', NoteContentIssueKind.duplicate);
      }
      for (final field in <MapEntry<String, String>>[
        MapEntry('id', tutorial.id),
        MapEntry('title', tutorial.title),
        MapEntry('summary', tutorial.summary),
        MapEntry('source', tutorial.source),
        MapEntry('license', tutorial.license),
        MapEntry('updatedAt', tutorial.updatedAt),
      ]) {
        if (field.value.isEmpty) {
          report(
            tutorial.id,
            '教程字段 ${field.key} 为空',
            NoteContentIssueKind.content,
          );
        }
      }
      if (tutorial.concepts.isEmpty) {
        report(tutorial.id, '教程 concepts 为空', NoteContentIssueKind.content);
      }
      if (!NoteContentLevels.all.contains(tutorial.level)) {
        report(
          tutorial.id,
          '教程难度 ${tutorial.level} 未知',
          NoteContentIssueKind.structure,
        );
      }
    }

    for (final lesson in inventory.lessons) {
      final id = lesson.id;
      if (id.isEmpty || !lessonIds.add(id)) {
        report(
          id.isEmpty ? 'lesson@${lesson.file}' : id,
          '课程 id 为空或重复',
          NoteContentIssueKind.duplicate,
        );
      }
      for (final field in <MapEntry<String, String>>[
        MapEntry('title', lesson.title),
        MapEntry('summary', lesson.summary),
        MapEntry('objective', lesson.objective),
        MapEntry('output', lesson.output),
      ]) {
        if (field.value.isEmpty) {
          report(id, '课程字段 ${field.key} 为空', NoteContentIssueKind.content);
        }
      }
      if (lesson.explain.trim().length < noteMinimumExplainLength) {
        report(
          id,
          '讲解过短（${lesson.explain.trim().length} 字），缺少教学内容',
          NoteContentIssueKind.content,
        );
      }
      if (lesson.concepts.isEmpty) {
        report(id, '课程 concepts 为空', NoteContentIssueKind.content);
      }
      if (lesson.exercises.isEmpty) {
        report(id, '课程没有练习', NoteContentIssueKind.content);
      }
      for (final exercise in lesson.exercises) {
        if (exercise.prompt.isEmpty ||
            exercise.hint.isEmpty ||
            exercise.answer.trim().isEmpty) {
          report(
            id,
            '练习的 prompt/hint/answer 不完整',
            NoteContentIssueKind.content,
          );
        }
      }
      for (final prerequisite in lesson.prerequisites) {
        if (!tutorialIds.contains(prerequisite) &&
            !lessonIds.contains(prerequisite)) {
          // lessonIds 里可能还没读到后续课程，做第二次全量检查。
          final known = inventory.lessons.any(
            (candidate) => candidate.id == prerequisite,
          );
          if (!known) {
            report(
              id,
              '前置知识 $prerequisite 不存在',
              NoteContentIssueKind.reference,
            );
          }
        }
      }
      if (lesson.exampleIds.isEmpty) {
        report(id, '课程没有引用任何示例', NoteContentIssueKind.reference);
      }
      for (final reference in lesson.exampleIds) {
        if (!exampleIds.contains(reference)) {
          report(id, '引用了不存在的示例 $reference', NoteContentIssueKind.reference);
        }
      }

      final String html;
      try {
        html = MarkdownHtmlExporter.renderBody(lesson.code);
      } catch (error) {
        report(id, '课程示例渲染异常：$error', NoteContentIssueKind.rendering);
        continue;
      }
      if (lesson.code.trim().isEmpty) {
        report(id, '课程示例源码为空', NoteContentIssueKind.content);
      }
      if (lesson.expectedHtml.isEmpty) {
        report(id, '课程示例缺少预期 HTML 断言', NoteContentIssueKind.rendering);
      }
      for (final fragment in [
        ...lesson.expectedHtml,
        ...lesson.forbiddenHtml,
      ]) {
        if (fragment.trim().isEmpty) {
          report(id, '课程 HTML 断言不能为空白或空字符串', NoteContentIssueKind.rendering);
        }
      }
      for (final fragment in lesson.expectedHtml) {
        if (!html.contains(fragment)) {
          report(
            id,
            '课程预期片段缺失：${_quote(fragment)}；实际 ${_quote(html)}',
            NoteContentIssueKind.rendering,
          );
        }
      }
      for (final fragment in lesson.forbiddenHtml) {
        if (html.contains(fragment)) {
          report(
            id,
            '课程禁止片段出现：${_quote(fragment)}',
            NoteContentIssueKind.rendering,
          );
        }
      }
      _validateOffline(
        id,
        MarkdownHtmlExporter.renderDocument(lesson.code, title: lesson.title),
        report,
      );
    }
  }

  // --------------------------------------------------------------- helpers

  static void _validateIds(
    String path,
    Set<String> expected,
    Set<String> actual,
    void Function(String, String, NoteContentIssueKind) report,
  ) {
    final missing = expected.difference(actual);
    final unexpected = actual.difference(expected);
    if (missing.isNotEmpty || unexpected.isNotEmpty) {
      report(
        path,
        '与已审阅清单不符：缺少 $missing；未登记 $unexpected',
        NoteContentIssueKind.structure,
      );
    }
  }

  static bool _sameMap(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  /// 提取源码里围栏代码块的语言名（原样，含别名）。
  static List<String> _fenceLanguages(String source) {
    final pattern = RegExp(
      r'^\s{0,3}(?:`{3,}|~{3,})\s*([A-Za-z0-9+#._-]+)?\s*$',
      multiLine: true,
    );
    return [
      for (final match in pattern.allMatches(source))
        if (match.group(1) != null) match.group(1)!,
    ];
  }

  static String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'\s+'), '').trim();

  static Set<String> _tokenize(String code) {
    // 用字符 4-gram 做指纹：保留标点与结构符号，避免 `- a` 与 `> - a`
    // 因为词集相同而被误判成重复；过短的源码指纹不足，直接跳过比较。
    final normalized = code.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized.length < 8) return const {};
    return {
      for (var i = 0; i + 4 <= normalized.length; i++)
        normalized.substring(i, i + 4),
    };
  }

  static double _jaccard(Set<String> a, Set<String> b) {
    final intersection = a.intersection(b).length;
    final union = a.union(b).length;
    return union == 0 ? 0 : intersection / union;
  }

  static String _quote(String value) {
    const maxLength = 160;
    final single = value.replaceAll('\n', r'\n');
    return single.length <= maxLength
        ? single
        : '${single.substring(0, maxLength)}…';
  }
}
