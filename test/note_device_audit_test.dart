import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:qfli_note/audit/note_device_audit.dart';
import 'package:qfli_note/audit/note_device_audit_app.dart';
import 'package:qfli_note/content/note_content.dart';
import 'package:qfli_note/content/note_content_repository.dart';

// Keep the production driver while advancing both test time and engine work.
// The driver's image retry can await a timer between its frame requests.
class _PumpedAuditDriver {
  _PumpedAuditDriver(
    this.tester,
    GlobalKey<NoteAuditPreviewSurfaceState> surface,
  ) {
    _driver = NoteAuditWidgetDriver(
      surface: surface,
      frame: () {
        final frame = Completer<void>();
        _frames.add(frame);
        return frame.future;
      },
      decode: (bytes) {
        final result = Completer<void>();
        _decodes.add((bytes: bytes, result: result));
        return result.future;
      },
    );
  }

  final WidgetTester tester;
  late final NoteAuditWidgetDriver _driver;
  final _frames = <Completer<void>>[];
  final _decodes = <({List<int> bytes, Completer<void> result})>[];

  Future<NoteAuditObservation> render(NoteAuditCase item) async {
    var complete = false;
    final pending = _driver.render(item);
    pending.then<void>(
      (_) {
        complete = true;
      },
      onError: (Object error, StackTrace stack) {
        complete = true;
      },
    );
    while (!complete) {
      // Complete a frame request only after the requested tree was laid out.
      final frames = List<Completer<void>>.of(_frames);
      _frames.clear();
      await tester.pump(const Duration(milliseconds: 10));
      for (final frame in frames) {
        frame.complete();
      }
      await tester.pump();
      while (_decodes.isNotEmpty) {
        final decode = _decodes.removeAt(0);
        try {
          await tester.runAsync(() => noteAuditEngineDecode(decode.bytes));
          decode.result.complete();
        } catch (error, stack) {
          decode.result.completeError(error, stack);
        }
      }
      // Let the preview Image's own codec complete independently of the oracle.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
    }
    return await pending;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late NoteContentInventory inventory;
  setUpAll(() async {
    inventory = await NoteContentRepository(
      loader: noteContentLoaderFromDirectory(Directory.current),
    ).inventory();
  });

  const ordinary = NoteAuditCase(
    id: 'independent-oracle',
    kind: 'example',
    origin: 'authored-test',
    source: '# Actual title\n\nActual paragraph.',
    expectedText: ['Actual title', 'Actual paragraph.'],
    expectedHtml: ['<h1 id="actual-title">Actual title</h1>'],
  );
  const ordinaryObservation = NoteAuditObservation(
    text: ['Actual title', 'Actual paragraph.'],
    headingLevels: [1],
    headingIds: {'actual-title'},
    taskStates: [],
    tables: [],
    memoryImageCount: 0,
    decodedImageCount: 0,
    paintedImageCount: 0,
    networkImageCount: 0,
    frames: 3,
    visitedScrollOffsets: [0],
  );

  test('independent manifest fixes all 244 IDs and all 22 lesson oracles', () {
    final cases = [...noteAuditBaseline, ...noteAuditCandidateCases(inventory)];
    expect(cases.map((c) => c.id).toSet(), noteAuditExpectedIds);
    expect(cases.length, 244);
    expect(
      noteAuditLessonText.keys.toSet(),
      inventory.lessons.map((l) => l.id).toSet(),
    );
    expect(cases.every((c) => c.source.isNotEmpty), isTrue);
    final highlightedLanguages = {
      for (final example in inventory.examples)
        if (noteAuditHighlightTokens.containsKey(example.id) ||
            example.id == 'doc-readme')
          example.expectedFenceLanguage,
    };
    expect(highlightedLanguages, noteCanonicalFenceLanguages);
  });

  test('acceptance requires all five concrete build identity values', () {
    const complete = <String, Object?>{
      'buildRevision': 'source-revision',
      'coreRevision': 'core-revision',
      'manifestSha256': 'manifest-digest',
      'flutterVersion': 'flutter-toolchain',
      'engineRevision': 'engine-revision',
    };
    expect(noteAuditHasBuildIdentity(complete), isTrue);
    for (final key in complete.keys) {
      for (final missing in <Object?>[
        null,
        '',
        '   ',
        'unspecified',
        ' UNKNOWN ',
        'placeholder',
      ]) {
        expect(
          noteAuditHasBuildIdentity({...complete, key: missing}),
          isFalse,
          reason: '$key=$missing',
        );
      }
    }
  });

  test(
    'wrong authored HTML and missing visible content fail real assertions',
    () {
      expect(
        noteAuditChecks(ordinary, ordinaryObservation).every((c) => c.passed),
        isTrue,
      );
      const wrong = NoteAuditCase(
        id: 'wrong',
        kind: 'example',
        origin: 'authored-test',
        source: '# Actual title',
        expectedText: ['Missing title'],
        expectedHtml: ['<h1 id="invented">Invented</h1>'],
      );
      final failures = noteAuditChecks(
        wrong,
        ordinaryObservation,
      ).where((c) => !c.passed);
      expect(
        failures.map((c) => c.name),
        containsAll(['expected-html', 'visible-text', 'heading-anchor']),
      );
    },
  );

  test(
    'plain widget text cannot substitute for authored formatting or syntax colors',
    () {
      const styled = NoteAuditCase(
        id: 'styled',
        kind: 'example',
        origin: 'authored-test',
        source: '**Bold**\n\n```dart\nvoid main() {}\n```',
        expectedText: ['Bold', 'void main() {}'],
        expectedHtml: ['<strong>Bold</strong>'],
        expectedStyles: {'Bold': 'bold'},
        expectedHighlightTokens: ['void'],
      );
      const unstyled = NoteAuditObservation(
        text: ['Bold', 'void main() {}'],
        headingLevels: [],
        headingIds: {},
        taskStates: [],
        tables: [],
        memoryImageCount: 0,
        decodedImageCount: 0,
        paintedImageCount: 0,
        networkImageCount: 0,
        frames: 3,
        visitedScrollOffsets: [0],
        styledRuns: [
          {'text': 'Bold', 'bold': false, 'code': false, 'color': 0xff24292e},
          {
            'text': 'void main() {}',
            'bold': false,
            'code': true,
            'color': 0xff24292e,
          },
        ],
      );
      expect(
        noteAuditChecks(
          styled,
          unstyled,
        ).where((check) => !check.passed).map((c) => c.name),
        containsAll(['authored-widget-style', 'authored-syntax-token']),
      );
    },
  );

  test(
    'an Image provider and successful codec cannot pass an error fallback',
    () {
      const imageCase = NoteAuditCase(
        id: 'png',
        kind: 'example',
        origin: 'authored-test',
        source: '![pixel](data:image/png;base64,AA==)',
        expectedText: [],
        expectedHtml: ['<img src="data:image/png;base64,AA==" alt="pixel" />'],
      );
      const fallback = NoteAuditObservation(
        text: ['pixel'],
        headingLevels: [],
        headingIds: {},
        taskStates: [],
        tables: [],
        memoryImageCount: 1,
        decodedImageCount: 1,
        paintedImageCount: 0,
        networkImageCount: 0,
        frames: 3,
        visitedScrollOffsets: [0],
      );
      expect(
        noteAuditChecks(
          imageCase,
          fallback,
        ).singleWhere((c) => c.name == 'png-codec-and-widget').passed,
        isFalse,
      );
    },
  );

  test('a truncated fence cannot pass by matching a sample prefix', () {
    const fence = NoteAuditCase(
      id: 'fence',
      kind: 'example',
      origin: 'authored-test',
      source: '```dart\nfirst();\nlast();\n```',
      expectedText: ['first();'],
      expectedHtml: ['last();'],
    );
    const truncated = NoteAuditObservation(
      text: ['first();'],
      headingLevels: [],
      headingIds: {},
      taskStates: [],
      tables: [],
      memoryImageCount: 0,
      decodedImageCount: 0,
      paintedImageCount: 0,
      networkImageCount: 0,
      frames: 3,
      visitedScrollOffsets: [0],
    );
    expect(
      noteAuditChecks(
        fence,
        truncated,
      ).singleWhere((c) => c.name == 'full-code-fence').passed,
      isFalse,
    );
    const clipped = NoteAuditObservation(
      text: ['first();\nlast();'],
      unclippedText: ['first();'],
      headingLevels: [],
      headingIds: {},
      taskStates: [],
      tables: [],
      memoryImageCount: 0,
      decodedImageCount: 0,
      paintedImageCount: 0,
      networkImageCount: 0,
      frames: 3,
      visitedScrollOffsets: [0],
    );
    expect(
      noteAuditChecks(
        fence,
        clipped,
      ).singleWhere((c) => c.name == 'full-code-fence').passed,
      isFalse,
    );
  });

  test(
    'literal fence oracle keeps full raw source independently of the AST',
    () {
      expect(noteAuditLiteralFences('````md\n```dart\nwhole();\n```\n````'), [
        '```dart\nwhole();\n```',
      ]);
      expect(
        noteAuditLiteralFences(
          '- item\n\n  ~~~dart\n  first();\n  last();\n  ~~~',
        ),
        ['first();\nlast();'],
      );
      expect(noteAuditLiteralFences('```dart\nfirst();\nlast();'), [
        'first();\nlast();',
      ]);
    },
  );

  test('wrong task states and missing table rows fail structural assertions', () {
    const source = NoteAuditCase(
      id: 'structure',
      kind: 'example',
      origin: 'authored-test',
      source:
          '- [x] Complete\n- [ ] Pending\n\n| A | B |\n| --- | --- |\n| C | D |',
      expectedText: ['Complete', 'Pending', 'A', 'B', 'C', 'D'],
      expectedHtml: ['<table>'],
      expectedTaskCount: 2,
    );
    const broken = NoteAuditObservation(
      text: ['Complete', 'Pending', 'A', 'B', 'C', 'D'],
      headingLevels: [],
      headingIds: {},
      taskStates: [false, true],
      tables: [
        [1, 2],
      ],
      memoryImageCount: 0,
      decodedImageCount: 0,
      paintedImageCount: 0,
      networkImageCount: 0,
      frames: 3,
      visitedScrollOffsets: [0],
    );
    final failed = noteAuditChecks(
      source,
      broken,
    ).where((c) => !c.passed).map((c) => c.name);
    expect(failed, containsAll(['task-states', 'table-shape']));
  });

  test(
    'load failure retains every expected item after executing both baselines',
    () async {
      final order = <String>[];
      final report = await NoteDeviceAuditRunner(
        render: (item) async {
          order.add(item.id);
          return ordinaryObservation;
        },
        checkpoint: (_, _) async {},
        identity: {'operatingSystem': 'ohos'},
        loadInventory: () async => throw StateError('asset missing'),
      ).run();
      expect(order, noteAuditBaseline.map((c) => c.id).toList());
      expect(report['accepted'], isFalse);
      expect(report['expectedCount'], 244);
      final items = report['items']! as List;
      expect(items.length, 244);
      expect(items.where((i) => i['status'] == 'missing').length, 242);
      expect(report['baselinePassed'], isFalse);
    },
  );

  test(
    'deleting content and changing count retains the missing independent ID',
    () async {
      final removed = inventory.examples.first;
      final declared = Map<String, int>.of(inventory.declaredExampleCounts);
      declared[removed.file] = declared[removed.file]! - 1;
      final changed = inventory.copyWith(
        examples: inventory.examples.skip(1).toList(),
        declaredExampleCounts: declared,
      );
      final report = await NoteDeviceAuditRunner(
        render: (_) async => ordinaryObservation,
        checkpoint: (_, _) async {},
        identity: {'operatingSystem': 'ohos'},
        loadInventory: () async => changed,
      ).run();
      expect(report['expectedCount'], 244);
      expect(
        (report['items']! as List).singleWhere(
          (i) => i['id'] == removed.id,
        )['status'],
        'missing',
      );
      expect(report['inventoryIssues']! as List, isNotEmpty);
      expect(report['accepted'], isFalse);
    },
  );

  test(
    'a timed-out baseline stays in denominator and cannot accept candidates',
    () async {
      final report = await NoteDeviceAuditRunner(
        render: (item) => item.kind == 'baseline'
            ? Completer<NoteAuditObservation>().future
            : Future.value(ordinaryObservation),
        checkpoint: (_, _) async {},
        identity: {'operatingSystem': 'ohos'},
        loadInventory: () async => inventory,
        caseTimeout: const Duration(milliseconds: 5),
      ).run();
      final items = report['items']! as List;
      expect(items.length, 244);
      expect(items.where((i) => i['status'] == 'timeout').length, 2);
      expect(report['executionOrder']! as List, hasLength(244));
      expect(report['baselinePassed'], isFalse);
      expect(report['accepted'], isFalse);
    },
  );

  test(
    'durable per-item JSON and chunked stdout preserve complete source',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'qfli-audit-test-',
      );
      try {
        final lines = <String>[];
        final journal = NoteAuditJournal(directory: directory, log: lines.add);
        final source = List.filled(500, '完整源码😀\n').join();
        final item = {'id': 'durable', 'status': 'passed', 'source': source};
        final report = <String, Object?>{
          'runId': 'fixture',
          'complete': true,
          'accepted': false,
          'items': [item],
          'expectedCount': 244,
        };
        await journal.checkpoint(report, item);
        final saved =
            jsonDecode(
                  await File(
                    '${directory.path}/fixture/items/durable.json',
                  ).readAsString(),
                )
                as Map;
        expect(saved['source'], source);
        final chunks = lines
            .map(
              (line) =>
                  jsonDecode(line.substring(noteAuditLogPrefix.length)) as Map,
            )
            .where((chunk) => chunk['record'] == 'report')
            .toList();
        expect(chunks.length, greaterThan(1));
        expect(
          chunks.map((c) => c['index']),
          List.generate(chunks.length, (i) => i),
        );
        final decoded =
            jsonDecode(
                  utf8.decode(
                    base64Decode(chunks.map((c) => c['data']).join()),
                  ),
                )
                as Map;
        expect((decoded['items'] as List).single['source'], source);
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  testWidgets(
    'actual production preview passes both authored pre-existing baselines',
    (tester) async {
      final surface = GlobalKey<NoteAuditPreviewSurfaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NoteAuditPreviewSurface(key: surface)),
        ),
      );
      final driver = _PumpedAuditDriver(tester, surface);
      for (final item in noteAuditBaseline) {
        final observation = await driver.render(item);
        final failures = noteAuditChecks(
          item,
          observation,
        ).where((c) => !c.passed).toList();
        expect(
          failures.map((c) => '${c.name}: ${c.detail}'),
          isEmpty,
          reason: item.id,
        );
      }
    },
  );

  testWidgets(
    'code retained behind an ancestor clip cannot pass full visibility',
    (tester) async {
      final surface = GlobalKey<NoteAuditPreviewSurfaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteAuditPreviewSurface(
              key: surface,
              previewWrapper: (preview) => Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  height: 80,
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minHeight: 600,
                      maxHeight: 600,
                      child: preview,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      const item = NoteAuditCase(
        id: 'clipped',
        kind: 'example',
        origin: 'authored-test',
        source: '```dart\nfirst();\nsecond();\nlast();\n```',
        expectedText: ['first();'],
        expectedHtml: ['last();'],
      );
      final observation = await _PumpedAuditDriver(
        tester,
        surface,
      ).render(item);
      expect(
        observation.text.any(
          (text) => text.contains('first();\nsecond();\nlast();'),
        ),
        isTrue,
      );
      expect(
        observation.paintedCodeGlyphCount,
        lessThan(observation.codeGlyphCount),
      );
      expect(
        noteAuditChecks(
          item,
          observation,
        ).where((check) => !check.passed).map((c) => c.name),
        containsAll([
          'full-code-fence',
          'source-fence-fidelity',
          'full-code-painted',
        ]),
      );
    },
  );

  testWidgets(
    'an invisible heading cannot satisfy baseline text and style expectations',
    (tester) async {
      final surface = GlobalKey<NoteAuditPreviewSurfaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteAuditPreviewSurface(
              key: surface,
              previewWrapper: (preview) => Opacity(opacity: 0, child: preview),
            ),
          ),
        ),
      );
      final item = noteAuditBaseline.last;
      final observation = await _PumpedAuditDriver(
        tester,
        surface,
      ).render(item);
      expect(observation.text, contains('未命名笔记'));
      expect(observation.visibleText, isEmpty);
      expect(
        noteAuditChecks(
          item,
          observation,
        ).where((check) => !check.passed).map((c) => c.name),
        containsAll(['visible-text', 'authored-widget-style']),
      );
    },
  );

  testWidgets(
    'actual device driver checks every 220 example and 22 lesson without sampling',
    (tester) async {
      final surface = GlobalKey<NoteAuditPreviewSurfaceState>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: NoteAuditPreviewSurface(key: surface)),
        ),
      );
      final driver = _PumpedAuditDriver(tester, surface);
      Map<String, Object?>? start;
      final records = <String, Map<String, Object?>>{};
      final report = await NoteDeviceAuditRunner(
        render: driver.render,
        identity: noteAuditRuntimeIdentity(),
        loadInventory: () async {
          final loaded = await tester.runAsync(
            () => NoteContentRepository().inventory(),
          );
          if (loaded == null) {
            throw StateError('Packaged rootBundle inventory was not loaded');
          }
          return loaded;
        },
        checkpoint: (current, item) async {
          start ??= {
            'event': 'start',
            'runId': current['runId'],
            'expectedCount': current['expectedCount'],
            'identity': current['identity'],
          };
          if (item != null && item['status'] != 'running') {
            records['item:${item['id']}'] = Map<String, Object?>.of(item);
          }
        },
      ).run();
      final configured = Platform.environment['NOTE_AUDIT_HOST_REPORT'];
      if (configured != null && configured.isNotEmpty) {
        final outputPath = path.normalize(path.absolute(configured));
        if (!path.isWithin(path.absolute('build'), outputPath)) {
          throw StateError('NOTE_AUDIT_HOST_REPORT must be beneath build/');
        }
        final output = File(outputPath);
        await tester.runAsync(() async {
          await output.parent.create(recursive: true);
          await output.writeAsString(
            '${const JsonEncoder.withIndent('  ').convert({
              'start': start,
              'records': {'report': report, ...records},
            })}\n',
            flush: true,
          );
        });
      }
      final items = report['items']! as List;
      expect(
        (report['executionOrder']! as List).take(2),
        noteAuditBaseline.map((c) => c.id),
      );
      expect(items.map((item) => item['id']).toSet(), noteAuditExpectedIds);
      expect(records, hasLength(244));
      expect(report['complete'], isTrue);
      expect(report['baselinePassed'], isTrue);
      expect(report['inventoryIssues'], isEmpty);
      expect(report['journalIssues'], isEmpty);
      expect([
        for (final item in items)
          for (final failure in item['failures'] as List)
            '${item['id']}: $failure',
      ], isEmpty);
      expect(report['passedCount'], 244);
      expect(report['failedCount'], 0);
    },
  );
}
