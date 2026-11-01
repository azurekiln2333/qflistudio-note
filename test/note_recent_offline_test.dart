import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_note/document/note_store.dart';
import 'package:qfli_note/workspace/markdown_workspace.dart';
import 'package:qfli_note/workspace/note_hub_page.dart';

/// 记录每一次文件系统探测。trap 为真时直接把探测变成硬错误。
base class _FileProbeCounter extends IOOverrides {
  _FileProbeCounter({this.trap = false});

  final bool trap;
  final List<String> probes = <String>[];

  @override
  File createFile(String path) {
    probes.add(path);
    if (trap) throw StateError('不应探测文件系统：$path');
    return super.createFile(path);
  }

  @override
  Directory createDirectory(String path) {
    probes.add('dir:$path');
    if (trap) throw StateError('不应创建目录：$path');
    return super.createDirectory(path);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const platformChannel = MethodChannel('qflistudio/platform');

  late Directory temp;
  late File storeFile;
  late List<MethodCall> calls;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('qfli_note_recent');
    storeFile = File(p.join(temp.path, 'qfli_note.json'));
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platformChannel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platformChannel, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  /// 把最近列表直接写成产品自己的存储格式，让 [NoteStore] 真实读回来。
  void seed(List<DocumentLocation> locations) {
    storeFile.writeAsStringSync(
      jsonEncode({
        'version': 1,
        'preferences': <String, Object?>{},
        'recent': [
          for (final location in locations)
            {
              'location': location.toJson(),
              'openedAt': DateTime(2026, 10, 26).toIso8601String(),
            },
        ],
      }),
    );
  }

  void sizeView(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Widget host(Widget child) => MaterialApp(home: child);

  /// 真实文件 IO 要在 runAsync 里推进，假时钟不会驱动它。
  Future<void> settleIo(WidgetTester tester, {int rounds = 5}) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(Duration.zero);
    }
  }

  Future<void> Function() cleanupView(WidgetTester tester, NoteStore store) {
    var disposed = false;
    return () async {
      if (disposed) return;
      disposed = true;
      await tester.pumpWidget(const SizedBox());
      // Process.start schedules a zero-duration timer for the association query.
      await tester.pump(Duration.zero);
      await settleIo(tester, rounds: 2);
      var cleared = false;
      final pending = store.clearRecent();
      pending.then((_) => cleared = true);
      for (var attempt = 0; attempt < 100 && !cleared; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump(Duration.zero);
      }
      expect(cleared, isTrue, reason: 'Recent-file writes did not drain.');
      await pending;
      store.dispose();
      await tester.pump(Duration.zero);
    };
  }

  testWidgets('最近条目指向 UNC：不探测、不进通道、自动移除', (tester) async {
    sizeView(tester, const Size(1200, 900));
    const unc = r'\\server\share\远程.md';
    final local = File(p.join(temp.path, '本机.md'))..writeAsStringSync('# 本机\n');
    seed([const DocumentLocation.path(unc), DocumentLocation.path(local.path)]);

    final store = NoteStore(storagePathOverride: storeFile.path);
    final cleanup = cleanupView(tester, store);
    addTearDown(cleanup);
    try {
      await tester.runAsync(store.load);
      expect(store.recent, hasLength(2), reason: '前置条件：两条最近条目都要读回来');

      await tester.pumpWidget(host(NoteHubPage(store: store)));
      await settleIo(tester);
      expect(find.text('远程.md'), findsOneWidget);

      final probe = _FileProbeCounter(trap: true);
      await tester.ensureVisible(find.text('远程.md'));
      await IOOverrides.runZoned(
        () async {
          // 探针自检：计数区在工作，拦截也在工作。
          expect(
            () => File(p.join(temp.path, 'control.md')),
            throwsA(isA<StateError>()),
            reason: '拦截必须挡住探测',
          );
          await tester.tap(find.text('远程.md'));
          await tester.pump();
        },
        createFile: probe.createFile,
        createDirectory: probe.createDirectory,
      );
      // 拦截区结束后再走一帧，确保列表与提示都已渲染。
      await tester.pump();

      expect(probe.probes, isNotEmpty, reason: '探针自检必须记录到探测');
      // 关键断言：没有任何探测落在网络位置上。
      expect(
        probe.probes.where((path) => path.toLowerCase().contains('server')),
        isEmpty,
        reason: '网络位置不得触发文件探测',
      );
      expect(
        probe.probes.where((path) => path.contains('远程')),
        isEmpty,
        reason: '网络位置的条目打不开',
      );
      expect(
        calls.where(
          (call) => call.method == 'readUri' || call.method == 'writeUri',
        ),
        isEmpty,
        reason: '网络位置不得进入原生通道',
      );
      expect(
        store.recent.map((recent) => recent.location.key),
        isNot(contains(const DocumentLocation.path(unc).key)),
        reason: '打不开的网络条目要从列表移除',
      );
      expect(find.text('远程.md'), findsNothing);
      expect(find.text('已移除网络位置的条目'), findsOneWidget);
      expect(
        find.byType(MarkdownWorkspace),
        findsNothing,
        reason: '网络条目不得打开工作台',
      );
    } finally {
      await cleanup();
    }
  });

  testWidgets('最近条目指向本机文件：仍然打开工作台', (tester) async {
    sizeView(tester, const Size(1200, 900));
    final local = File(p.join(temp.path, '本机.md'))..writeAsStringSync('# 本机\n');
    seed([DocumentLocation.path(local.path)]);

    final store = NoteStore(storagePathOverride: storeFile.path);
    final cleanup = cleanupView(tester, store);
    addTearDown(cleanup);
    try {
      await tester.runAsync(store.load);
      expect(store.recent, hasLength(1));

      await tester.pumpWidget(host(NoteHubPage(store: store)));
      await settleIo(tester);

      await tester.ensureVisible(find.text('本机.md'));
      await tester.tap(find.text('本机.md'));
      await tester.pump();

      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (find.byType(MarkdownWorkspace).evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        find.byType(MarkdownWorkspace),
        findsOneWidget,
        reason: '本机条目要能打开',
      );

      final workspace = tester.state<MarkdownWorkspaceState>(
        find.byType(MarkdownWorkspace),
      );
      final loadDeadline = DateTime.now().add(const Duration(seconds: 5));
      while (workspace.loading && DateTime.now().isBefore(loadDeadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(workspace.loading, isFalse, reason: '等待真实文件读取完成');
      expect(workspace.loadError, isNull);
      expect(workspace.controller.text, '# 本机\n');
      expect(
        store.recent.single.location.path,
        local.path,
        reason: '本机条目要留在列表里',
      );
    } finally {
      await cleanup();
    }
  });
}
