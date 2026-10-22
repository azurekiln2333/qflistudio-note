import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:qfli_note/content/note_content.dart';
import 'package:qfli_note/content/note_content_manifest.dart';
import 'package:qfli_note/content/note_content_repository.dart';
import 'package:qfli_note/content/note_content_validator.dart';
import 'package:qfli_note/markdown/md_code_highlight.dart';
import 'package:qfli_note/markdown/md_analysis.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/markdown/md_syntax.dart';
import 'package:qfli_studio_core/content/content_repository.dart';
import 'package:qfli_studio_core/content/content_validator.dart';
import 'package:qfli_studio_core/content/local_content_adapter.dart';

/// 内容库的整库验收：
///
/// 1. 从磁盘读取真实内容文件，枚举**全部**条目（不截断、不抽样）；
/// 2. 用 `NoteContentValidator` 对真实 Markdown 导出管线校验每条预期；
/// 3. 对校验器本身做反向用例（重复 id、错预期、截断、模板化变体、坏引用），
///    证明它不是「只数数量」的假通过；
/// 4. 仓库适配层符合内核 `ContentRepository` 契约；
/// 5. 每条示例都在真实 `MarkdownPreview` 里渲染一遍，断言可见文字与结构。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final root = Directory.current;
  final directoryLoader = noteContentLoaderFromDirectory(root);
  late NoteContentInventory inventory;
  late NoteContentReport report;

  setUpAll(() async {
    final documents = <String, String>{};
    for (final key in noteContentAssetKeys) {
      documents[key.split('/').last] = await directoryLoader(key);
    }
    inventory = NoteContentInventory.fromDocuments(documents);
    report = NoteContentValidator.validate(inventory);
  });

  Widget host(Widget child) => MediaQuery(
    data: const MediaQueryData(size: Size(1200, 4000)),
    child: MaterialApp(home: Scaffold(body: child)),
  );

  group('内容库整库校验', () {
    test('全部条目通过校验（无结构/重复/渲染/离线问题）', () {
      expect(report.issues, isEmpty, reason: report.summary());
      expect(report.isValid, isTrue);
    });

    test('数量与分类绑定到已审阅的独立清单', () {
      expect(report.statistics.exampleCount, inventory.examples.length);
      expect(
        inventory.examples.length,
        greaterThanOrEqualTo(noteMinimumExampleCount),
      );
      expect(report.statistics.tutorialCount, inventory.tutorials.length);
      expect(report.statistics.lessonCount, inventory.lessons.length);
      // 每个分片声明的 count 与实际条目数一致：少写或多写都会失败。
      for (final entry in inventory.exampleFiles.entries) {
        expect(
          inventory.declaredExampleCounts[entry.key],
          entry.value,
          reason: '${entry.key} 的 count 声明与条目数不符',
        );
      }
      expect(inventory.exampleFiles.length, noteExampleAssetKeys.length);
      expect(inventory.exampleIds, {
        for (final ids in noteAuthoredExampleIdsByFile.values) ...ids,
      });
      // 七个分类都必须有内容，难度三档都必须出现。
      expect(
        report.statistics.byCategory.keys.toSet(),
        NoteContentCategories.all,
      );
      expect(report.statistics.byLevel.keys.toSet(), NoteContentLevels.all);
      // 每条示例都有机器断言，统计覆盖数必须等于示例总数。
      expect(report.statistics.assertionCoverage, inventory.examples.length);
    });

    test('id、标题、源码在整库内唯一', () {
      final ids = [for (final e in inventory.examples) e.id];
      expect(ids.toSet().length, ids.length);
      final titles = [
        for (final e in inventory.examples) e.title.replaceAll(' ', ''),
      ];
      expect(titles.toSet().length, titles.length);
      final codes = [for (final e in inventory.examples) e.normalizedCode];
      expect(codes.toSet().length, codes.length);
    });

    test('每条示例的预期 HTML 都在真实导出结果里成立', () {
      for (final example in inventory.examples) {
        final html = MarkdownHtmlExporter.renderBody(example.code);
        for (final fragment in example.expectedHtml) {
          expect(
            html,
            contains(fragment),
            reason: '${example.id} 缺少 $fragment',
          );
        }
        for (final fragment in example.forbiddenHtml) {
          expect(
            html,
            isNot(contains(fragment)),
            reason: '${example.id} 出现了 $fragment',
          );
        }
        if (example.exactHtml != null) {
          expect(html, example.exactHtml, reason: '${example.id} 完整正文不符');
        }
      }
    });

    test('整库渲染结果不含任何远程资源或脚本', () {
      final sources = <String, String>{
        for (final example in inventory.examples) example.id: example.code,
        for (final lesson in inventory.lessons) lesson.id: lesson.code,
      };
      for (final entry in sources.entries) {
        final html = MarkdownHtmlExporter.renderDocument(
          entry.value,
          title: entry.key,
        );
        expect(
          html,
          isNot(contains(RegExp(r'<img[^>]+src="(?:https?:)?//'))),
          reason: '${entry.key} 渲染出远程图片',
        );
        expect(html, isNot(contains('<script')), reason: '${entry.key} 渲染出脚本');
        expect(
          html,
          isNot(contains('cdn.jsdelivr')),
          reason: '${entry.key} 引用 CDN',
        );
        expect(
          html,
          isNot(
            contains(
              RegExp(r'''href=["'](?:https?:|//|javascript:|mailto:)'''),
            ),
          ),
          reason: '${entry.key} 导出远程或活动链接',
        );
        expect(html, contains('<style>'), reason: '${entry.key} 缺少内联样式');
      }
    });

    test('教程引用的示例 id 全部存在，讲解足够长', () {
      final ids = inventory.exampleIds;
      expect(inventory.lessons, isNotEmpty);
      for (final lesson in inventory.lessons) {
        expect(lesson.exampleIds, isNotEmpty, reason: '${lesson.id} 没有引用示例');
        for (final reference in lesson.exampleIds) {
          expect(
            ids,
            contains(reference),
            reason: '${lesson.id} 引用了 $reference',
          );
        }
        expect(
          lesson.explain.trim().length,
          greaterThanOrEqualTo(noteMinimumExplainLength),
        );
        expect(lesson.exercises, isNotEmpty);
      }
    });

    test('围栏语言覆盖高亮器的全部规范语言', () {
      final covered = <String>{};
      for (final example in inventory.examples) {
        final expected = example.expectedFenceLanguage;
        if (expected != null) covered.add(expected);
      }
      expect(covered, containsAll(noteCanonicalFenceLanguages));
      for (final language in noteCanonicalFenceLanguages) {
        expect(
          CodeHighlighter.resolve(language),
          language,
          reason: '高亮器不认识规范语言 $language',
        );
      }
    });

    test('每条示例声明的围栏语言解析结果与高亮器一致', () {
      for (final example in inventory.examples) {
        final fence = example.fenceLanguage;
        if (fence == null) continue;
        expect(
          example.hasFenceLanguageExpectation,
          isTrue,
          reason: '${example.id} 声明了围栏语言却没有 expectedFenceLanguage',
        );
        expect(
          CodeHighlighter.resolve(fence),
          example.expectedFenceLanguage,
          reason: '${example.id} 的 $fence 解析结果不符',
        );
      }
    });
  });

  group('校验器反向用例（证明不是假通过）', () {
    NoteContentReport mutate(NoteContentInventory copy) =>
        NoteContentValidator.validate(copy);

    test('重复 id 会被发现', () {
      final first = inventory.examples.first;
      final dup = first.copyWith(title: '完全不同的标题');
      final copy = inventory.copyWith(
        examples: [first, dup, ...inventory.examples.skip(1)],
      );
      final issues = mutate(copy).issuesOf(NoteContentIssueKind.duplicate);
      expect(issues.any((issue) => issue.message.contains('重复的 id')), isTrue);
    });

    test('错误预期 HTML 会被发现', () {
      final first = inventory.examples.first;
      final broken = first.copyWith(expectedHtml: ['<div class="not-there">']);
      final copy = inventory.copyWith(
        examples: [broken, ...inventory.examples.skip(1)],
      );
      final issues = mutate(copy).issuesOf(NoteContentIssueKind.rendering);
      expect(issues.any((issue) => issue.path == first.id), isTrue);
    });

    test('分片 count 声明与实际不符会被发现（截断防护）', () {
      final declared = Map<String, int>.from(inventory.declaredExampleCounts);
      final key = declared.keys.first;
      declared[key] = declared[key]! - 1;
      final issues = mutate(
        inventory.copyWith(declaredExampleCounts: declared),
      ).issuesOf(NoteContentIssueKind.structure);
      expect(issues.any((issue) => issue.path == key), isTrue);
    });

    test('删除真实条目且同步改 count 仍被独立清单发现', () async {
      final documents = <String, String>{};
      for (final key in noteContentAssetKeys) {
        documents[key.split('/').last] = await directoryLoader(key);
      }
      final file = noteTablesExamplesAsset.split('/').last;
      final decoded = jsonDecode(documents[file]!) as Map<String, Object?>;
      final entries = decoded['entries']! as List<Object?>;
      entries.removeWhere(
        (entry) => (entry! as Map<String, Object?>)['id'] == 'table-order-log',
      );
      decoded['count'] = entries.length;
      documents[file] = jsonEncode(decoded);
      final result = mutate(NoteContentInventory.fromDocuments(documents));
      expect(
        result
            .issuesOf(NoteContentIssueKind.structure)
            .any((issue) => issue.message.contains('table-order-log')),
        isTrue,
      );
    });

    test('整片遗漏、示例改名、教程删节都会失败', () {
      final removedShard = NoteContentInventory(
        schemaVersion: inventory.schemaVersion,
        examples: inventory.examples
            .where((e) => e.file != 'note_examples_languages.json')
            .toList(),
        tutorials: inventory.tutorials,
        exampleFiles: Map.of(inventory.exampleFiles)
          ..remove('note_examples_languages.json'),
        declaredExampleCounts: Map.of(inventory.declaredExampleCounts)
          ..remove('note_examples_languages.json'),
      );
      expect(mutate(removedShard).isValid, isFalse);
      final renamed = inventory.examples.first.copyWith(
        id: 'renamed-without-manifest',
      );
      expect(
        mutate(
          inventory.copyWith(
            examples: [renamed, ...inventory.examples.skip(1)],
          ),
        ).issuesOf(NoteContentIssueKind.structure),
        isNotEmpty,
      );
      expect(
        mutate(
          inventory.copyWith(tutorials: inventory.tutorials.skip(1).toList()),
        ).issuesOf(NoteContentIssueKind.structure),
        isNotEmpty,
      );
    });

    test('空字符串断言不能伪装成覆盖', () {
      final broken = inventory.examples.first.copyWith(expectedHtml: ['']);
      final result = mutate(
        inventory.copyWith(examples: [broken, ...inventory.examples.skip(1)]),
      );
      expect(
        result
            .issuesOf(NoteContentIssueKind.rendering)
            .any((issue) => issue.message.contains('空字符串')),
        isTrue,
      );
    });

    test('围栏中的资源和事件源码是可见文字，不是实际网络依赖', () {
      final first = inventory.examples.first;
      final source = first.copyWith(
        code:
            '```html\n<script src="https://example.com/app.js"></script>\n'
            '<a href=\'https://example.com\' onclick="go()">label</a>\n'
            '```\n\n```css\na { background: url(https://example.com/bg.png); }\n```',
        expectedHtml: [
          '&lt;script src=&quot;https://example.com/app.js&quot;&gt;',
        ],
      );
      final result = mutate(
        inventory.copyWith(examples: [source, ...inventory.examples.skip(1)]),
      );
      expect(result.issuesOf(NoteContentIssueKind.offline), isEmpty);
    });

    test('空目录预期不会把任意新增正文误判为通过', () {
      final original = inventory.examples.firstWhere(
        (e) => e.id == 'toc-no-headings',
      );
      final changed = original.copyWith(code: '不应出现的正文');
      final result = mutate(
        inventory.copyWith(
          examples: [
            for (final example in inventory.examples)
              example.id == original.id ? changed : example,
          ],
        ),
      );
      expect(
        result
            .issuesOf(NoteContentIssueKind.rendering)
            .any(
              (issue) =>
                  issue.path == original.id && issue.message.contains('正文不符'),
            ),
        isTrue,
      );
    });

    test('模板化变体（只改一个字符）会被判为过于相似', () {
      final source = inventory.examples.firstWhere(
        (e) => e.id == 'doc-long-document',
      );
      final variant = source.copyWith(
        id: 'doc-long-document-variant',
        code: source.code.replaceFirst('第一段讲背景。', '第一段讲背景！'),
      );
      final copy = inventory.copyWith(
        examples: [...inventory.examples, variant],
      );
      final issues = mutate(copy).issuesOf(NoteContentIssueKind.duplicate);
      expect(
        issues.any(
          (issue) => issue.path == variant.id && issue.message.contains('过于相似'),
        ),
        isTrue,
      );
    });

    test('教程引用不存在的示例会被发现', () {
      final tutorials = [
        for (final tutorial in inventory.tutorials)
          if (tutorial.id == inventory.tutorials.first.id)
            NoteTutorial(
              id: tutorial.id,
              language: tutorial.language,
              type: tutorial.type,
              locale: tutorial.locale,
              level: tutorial.level,
              title: tutorial.title,
              summary: tutorial.summary,
              concepts: tutorial.concepts,
              source: tutorial.source,
              license: tutorial.license,
              updatedAt: tutorial.updatedAt,
              file: tutorial.file,
              lessons: [
                for (var i = 0; i < tutorial.lessons.length; i++)
                  i == 0
                      ? NoteLesson(
                          id: tutorial.lessons[i].id,
                          title: tutorial.lessons[i].title,
                          summary: tutorial.lessons[i].summary,
                          concepts: tutorial.lessons[i].concepts,
                          objective: tutorial.lessons[i].objective,
                          prerequisites: tutorial.lessons[i].prerequisites,
                          pitfalls: tutorial.lessons[i].pitfalls,
                          explain: tutorial.lessons[i].explain,
                          code: tutorial.lessons[i].code,
                          output: tutorial.lessons[i].output,
                          expectedHtml: tutorial.lessons[i].expectedHtml,
                          forbiddenHtml: tutorial.lessons[i].forbiddenHtml,
                          exampleIds: const ['不存在的示例'],
                          exercises: tutorial.lessons[i].exercises,
                          file: tutorial.lessons[i].file,
                        )
                      : tutorial.lessons[i],
              ],
            )
          else
            tutorial,
      ];
      final issues = mutate(
        inventory.copyWith(tutorials: tutorials),
      ).issuesOf(NoteContentIssueKind.reference);
      expect(issues, isNotEmpty);
    });

    test('删除所有示例后不会仍然通过', () {
      final empty = inventory.copyWith(
        examples: [],
        declaredExampleCounts: const {},
      );
      final result = mutate(empty);
      expect(result.isValid, isFalse);
      expect(result.issuesOf(NoteContentIssueKind.structure), isNotEmpty);
    });
  });

  group('仓库适配层', () {
    test('实现内核 ContentRepository，返回整库', () async {
      final repository = NoteContentRepository(loader: directoryLoader);
      final catalog = await repository.load();
      expect(catalog.schemaVersion, inventory.schemaVersion);
      expect(catalog.examples.length, inventory.examples.length);
      expect(catalog.tutorials.length, inventory.tutorials.length);
      for (final example in catalog.examples) {
        expect(example.hasExplicitId, isTrue);
        expect(example.hasExplicitLanguage, isTrue);
        expect(example.hasExplicitType, isTrue);
        expect(example.type, 'markdown');
        expect(example.templateType, isNotEmpty);
      }
      // 同一个实例只解析一次。
      expect(identical(await repository.load(), catalog), isTrue);
    });

    test('按产品与语言过滤，未知产品直接报错', () async {
      final repository = NoteContentRepository(loader: directoryLoader);
      final byProduct = await repository.examples(
        filter: ContentFilter.forProduct('note'),
      );
      expect(byProduct.length, inventory.examples.length);
      final byLanguage = await repository.examples(
        filter: const ContentFilter(language: 'markdown'),
      );
      expect(byLanguage.length, inventory.examples.length);
      final none = await repository.examples(
        filter: const ContentFilter(language: 'rust'),
      );
      expect(none, isEmpty);
      final tutorials = await repository.tutorials(
        filter: ContentFilter.forProduct('note'),
      );
      expect(tutorials.length, inventory.tutorials.length);
      expect(
        () => ContentFilter.forProduct('note-unknown'),
        throwsArgumentError,
      );
    });

    test('内核内容校验器接受该目录（结构字段完整）', () async {
      final repository = NoteContentRepository(loader: directoryLoader);
      final catalog = await repository.load();
      final result = ContentCatalogValidator.validate(catalog);
      expect(result.issues, isEmpty, reason: '${result.issues}');
    });

    test('内核旧页面适配层能读出全部示例与课程', () async {
      final repository = NoteContentRepository(loader: directoryLoader);
      final examples = await LocalContentAdapter.loadExamples(
        repository: repository,
        language: 'markdown',
        productKey: 'note',
      );
      expect(examples.length, inventory.examples.length);
      final first = examples.firstWhere((e) => e.id == 'inline-bold');
      expect(first.code, contains('**'));
      final tutorial = await LocalContentAdapter.loadTutorial(
        repository: repository,
        language: 'markdown',
        displayName: 'Markdown',
        productKey: 'note',
      );
      expect(tutorial, isNotNull);
      final lessons = tutorial!.chapters.expand((c) => c.lessons).length;
      expect(lessons, inventory.lessons.length);
    });

    test('资源清单与磁盘文件一一对应', () {
      for (final key in noteContentAssetKeys) {
        expect(
          File('${root.path}/$key').existsSync(),
          isTrue,
          reason: '缺少 $key',
        );
      }
      expect(
        noteContentAssetKeys.first,
        'assets/content/note_examples_inline.json',
      );
      expect(noteContentAssetKeys.last, 'assets/content/note_tutorials.json');
    });

    test('内核 ContentCatalog.fromJson 能直接解析这些文档', () async {
      final documents = <String, String>{};
      for (final key in noteContentAssetKeys) {
        documents[key] = await directoryLoader(key);
      }
      final examplesDoc = jsonEncode({
        'schemaVersion': 1,
        'entries': [
          for (final key in noteExampleAssetKeys)
            ...(jsonDecode(documents[key]!) as Map<String, Object?>)['entries']!
                as List<Object?>,
        ],
      });
      final catalog = ContentCatalog.fromJson(
        tutorialsSource: documents[noteTutorialsAsset]!,
        examplesSource: examplesDoc,
      );
      expect(catalog.examples.length, inventory.examples.length);
      expect(catalog.tutorials.length, inventory.tutorials.length);
      expect(catalog.examples.first.id, isNotEmpty);
    });
  });

  group('预览渲染逐条验收', () {
    Iterable<md.Element> elements(List<md.Node> nodes) sync* {
      for (final node in nodes) {
        if (node is md.Element) {
          yield node;
          yield* elements(node.children ?? const []);
        }
      }
    }

    Future<void> assertSourceWidgets(
      WidgetTester tester,
      String id,
      String source, {
      int? expectedTaskCount,
    }) async {
      final nodes = elements(
        MarkdownParser.parse(MarkdownAnalysis.body(source)),
      ).toList();
      // Source identities are checked through the actual rendered Text widgets,
      // including nested, unclosed and indented fences, rather than inspecting
      // whether the source being tested was nonempty.
      for (final code in nodes.where((node) => node.tag == 'pre')) {
        final text = code.textContent.trimRight();
        expect(
          find.textContaining(text, findRichText: true),
          findsWidgets,
          reason: '$id 缺少完整代码块 $text',
        );
      }
      final tables = nodes.where((node) => node.tag == 'table').toList();
      final frontMatter = MarkdownAnalysis.frontMatter(source);
      final hasMetadataTable =
          frontMatter != null &&
          frontMatter.entries.isNotEmpty &&
          frontMatter.entries.length ==
              frontMatter.raw
                  .split('\n')
                  .where((l) => l.trim().isNotEmpty)
                  .length;
      expect(
        find.byType(Table),
        findsNWidgets(tables.length + (hasMetadataTable ? 1 : 0)),
        reason: '$id 表格数量不符',
      );
      final renderedTables = tester
          .widgetList<Table>(find.byType(Table))
          .skip(hasMetadataTable ? 1 : 0)
          .toList();
      for (var i = 0; i < tables.length; i++) {
        final rows = elements(
          tables[i].children ?? const [],
        ).where((node) => node.tag == 'tr');
        expect(
          renderedTables[i].children.length,
          rows.length,
          reason: '$id 表格行丢失',
        );
        final columns = rows.first.children!.length;
        expect(
          renderedTables[i].children.every(
            (row) => row.children.length == columns,
          ),
          isTrue,
          reason: '$id 表格列丢失',
        );
      }
      final inputs = nodes
          .where(
            (node) =>
                node.tag == 'input' && node.attributes['type'] == 'checkbox',
          )
          .toList();
      if (expectedTaskCount != null) {
        expect(inputs.length, expectedTaskCount, reason: '$id 任务语义不符');
      }
      final boxes = tester.widgetList<Checkbox>(find.byType(Checkbox)).toList();
      expect(boxes.length, inputs.length, reason: '$id 复选框数量不符');
      expect(
        [for (final box in boxes) box.value],
        [for (final input in inputs) input.attributes.containsKey('checked')],
        reason: '$id 复选框完成状态不符',
      );

      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(
        images.any((image) => image.image is NetworkImage),
        isFalse,
        reason: '$id 构造了网络图片',
      );
      for (final image in images) {
        if (image.image is! MemoryImage) continue;
        // A PNG signature and an Image widget used to pass even when decoding
        // failed into errorBuilder. The Flutter engine must decode a real frame.
        await tester.runAsync(() async {
          final codec = await ui.instantiateImageCodec(
            (image.image as MemoryImage).bytes,
          );
          final frame = await codec.getNextFrame();
          expect(frame.image.width, greaterThan(0), reason: '$id 图片解码失败');
          expect(frame.image.height, greaterThan(0));
          frame.image.dispose();
          codec.dispose();
        });
        await tester.pumpAndSettle();
        expect(
          tester
              .widgetList<RawImage>(find.byType(RawImage))
              .any((image) => image.image != null),
          isTrue,
          reason: '$id 没有渲染已解码图片',
        );
      }
    }

    Future<void> renderAll(
      WidgetTester tester,
      List<NoteExample> examples,
    ) async {
      for (final example in examples) {
        await tester.pumpWidget(host(MarkdownPreview(source: example.code)));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '${example.id} 渲染异常');

        if (example.outline != null) {
          final state = tester.state<MarkdownPreviewState>(
            find.byType(MarkdownPreview),
          );
          // Analysis titles retain source emoji shortcodes, while the UI titles
          // display expanded emoji. Levels and independently authored HTML
          // anchors are the shared navigation contract; visible text is checked
          // separately above/below through expectedText.
          expect(
            [for (final heading in state.headings) heading.level],
            [for (final heading in example.outline!) heading.level],
            reason: '${example.id} 预览大纲级别不符',
          );
          final expectedIds = <String>{
            for (final fragment in example.expectedHtml)
              for (final match in RegExp(
                r'<h[1-6] id="([^"]*)"',
              ).allMatches(fragment))
                match.group(1)!,
          };
          expect(
            {for (final heading in state.headings) heading.id},
            containsAll(expectedIds),
            reason: '${example.id} 预览锚点不符',
          );
        }

        for (final text in example.expectedText) {
          if (text.isEmpty) continue;
          expect(
            find.textContaining(text, findRichText: true),
            findsWidgets,
            reason: '${example.id} 预览里找不到文字“$text”',
          );
        }

        await assertSourceWidgets(
          tester,
          example.id,
          example.code,
          expectedTaskCount: example.taskCount,
        );
      }
    }

    for (final category in NoteContentCategories.all) {
      testWidgets('分类 $category 的全部示例都能在预览里渲染', (tester) async {
        tester.view.physicalSize = const Size(1200, 4000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final examples = inventory.examples
            .where((e) => e.category == category)
            .toList();
        expect(examples, isNotEmpty);
        await renderAll(tester, examples);
      });
    }

    testWidgets('教程每节课的示例代码都能渲染，且题目字段完整', (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      expect(_lessonVisibleText.keys.toSet(), {
        for (final lesson in inventory.lessons) lesson.id,
      });
      for (final lesson in inventory.lessons) {
        await tester.pumpWidget(host(MarkdownPreview(source: lesson.code)));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '${lesson.id} 渲染异常');
        for (final text in _lessonVisibleText[lesson.id]!) {
          expect(
            find.textContaining(text, findRichText: true),
            findsWidgets,
            reason: '${lesson.id} 缺少预期文字 $text',
          );
        }
        await assertSourceWidgets(tester, lesson.id, lesson.code);
        for (final exercise in lesson.exercises) {
          expect(exercise.answer.trim(), isNotEmpty);
        }
      }
    });
  });
}

// Independent, authored UI expectations for all lessons. Adding a lesson also
// requires specifying what a user must see, beyond "some RichText exists".
const _lessonVisibleText = <String, List<String>>{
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
