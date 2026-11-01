import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/external_open.dart';
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_note/document/note_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('qfli_note_open'));
  tearDown(() {
    ExternalOpenService.instance.resetForTest();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ExternalOpenService.channel, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('命令行参数：只收存在的文件，忽略 --flag', () {
    final file = File(p.join(temp.path, 'a b.md'))..writeAsStringSync('# x');
    final parsed = ExternalOpenService.parseArguments(['--verbose', file.path, p.join(temp.path, 'missing.md'), '']);
    expect(parsed, hasLength(1));
    expect(parsed.single.path, p.normalize(file.path));
    expect(parsed.single.displayName, 'a b.md');
  });

  test('file:// 参数转成本地路径', () {
    final file = File(p.join(temp.path, 'doc.md'))..writeAsStringSync('# x');
    final parsed = ExternalOpenService.parseArguments([Uri.file(file.path).toString()]);
    expect(parsed.single.path, p.normalize(file.path));
  });

  test('命令行参数：远程主机与 UNC 一律不收，不做探测', () {
    final remote = <String>[
      'file://server/share/a.md',
      'file:////server/share/a.md',
      'file://%5C%5Cserver/share/a.md',
      '//server/share/a.md',
      r'\\server\share\a.md',
      'http://server/a.md',
    ];
    for (final arg in remote) {
      expect(ExternalOpenService.parseArguments([arg]), isEmpty, reason: arg);
    }
  });

  test('命令行参数：文档提供方 URI 不当成本机文件', () {
    expect(
      ExternalOpenService.parseArguments([
        'file://docs/storage/Users/currentUser/Documents/a.md',
      ]),
      isEmpty,
    );
  });

  test('原生层上报的三种形态', () {
    final uri = DocumentLocation.fromPlatform({'uri': 'content://x/%E7%AC%94%E8%AE%B0.md'})!;
    expect(uri.isUri, isTrue);
    expect(uri.displayName, '笔记.md');
    expect(uri.directory, isNull);

    final path = DocumentLocation.fromPlatform({'path': '/tmp/a.md', 'name': 'a.md'})!;
    expect(path.isPath, isTrue);

    final shared = DocumentLocation.fromPlatform({'text': '# 分享', 'name': 's.md'})!;
    expect(shared.isShared, isTrue);
    expect(DocumentLocation.fromPlatform(null), isNull);
  });

  test('冷启动积压的文档在 attach 时按顺序交出，之后实时转发', () async {
    final file = File(p.join(temp.path, 'argv.md'))..writeAsStringSync('# x');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      ExternalOpenService.channel,
      (call) async => call.method == 'takePending'
          ? [
              {'uri': 'content://pending/one.md', 'name': 'one.md'},
            ]
          : null,
    );
    final service = ExternalOpenService.instance;
    service.install([file.path]);
    final opened = <DocumentLocation>[];
    await service.attach(opened.add);
    expect(opened.map((d) => d.displayName), ['argv.md', 'one.md']);

    // 运行中原生层推送 open。
    final codec = const StandardMethodCodec();
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      ExternalOpenService.channel.name,
      codec.encodeMethodCall(const MethodCall('open', {'uri': 'content://later/two.md'})),
      (_) {},
    );
    expect(opened.last.displayName, 'two.md');
  });

  test('握手回复途中到达的文档在原生积压之后按序交付一次', () async {
    final handshakeStarted = Completer<void>();
    final nativePending = Completer<Object?>();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(ExternalOpenService.channel, (call) {
      if (call.method != 'takePending') return Future<Object?>.value();
      handshakeStarted.complete();
      return nativePending.future;
    });
    final service = ExternalOpenService.instance;
    service.install([]);
    final opened = <String>[];
    final attached = service.attach((location) => opened.add(location.displayName));
    await handshakeStarted.future;

    Future<void> sendOpen(String name) async {
      await messenger.handlePlatformMessage(
        ExternalOpenService.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('open', {'uri': 'content://documents/$name'}),
        ),
        (_) {},
      );
    }

    await sendOpen('c.md');
    expect(opened, isEmpty);
    nativePending.complete([
      {'uri': 'content://documents/a.md'},
      {'uri': 'content://documents/b.md'},
    ]);
    await attached;
    expect(opened, ['a.md', 'b.md', 'c.md']);
    await sendOpen('d.md');
    expect(opened, ['a.md', 'b.md', 'c.md', 'd.md']);
  });

  test('文档读写：GBK 文件按原编码写回，UTF-8 BOM 被去掉', () async {
    final gbk = File(p.join(temp.path, 'gbk.md'))..writeAsBytesSync([0xC4, 0xE3, 0xBA, 0xC3]); // 你好
    final doc = await NoteDocumentIO.read(DocumentLocation.path(gbk.path));
    expect(doc.text, '你好');
    expect(doc.encoding, 'GBK');
    await NoteDocumentIO.write(DocumentLocation.path(gbk.path), '你好!', encoding: doc.encoding);
    expect(gbk.readAsBytesSync(), [0xC4, 0xE3, 0xBA, 0xC3, 0x21]);

    final bom = File(p.join(temp.path, 'bom.md'))..writeAsBytesSync([0xEF, 0xBB, 0xBF, 0x23]);
    expect((await NoteDocumentIO.read(DocumentLocation.path(bom.path))).text, '#');
  });

  test('最近文件：去重、置顶、持久化', () async {
    final storePath = p.join(temp.path, 'store.json');
    final store = NoteStore(storagePathOverride: storePath);
    await store.touch(const DocumentLocation.path('/a.md'));
    await store.touch(const DocumentLocation.path('/b.md'));
    await store.touch(const DocumentLocation.path('/a.md'));
    await store.touch(const DocumentLocation.shared('x'));
    expect(store.recent.map((r) => r.location.path), ['/a.md', '/b.md']);
    await store.updatePreferences((prefs) => prefs.editorFontSize = 20);

    final reloaded = NoteStore(storagePathOverride: storePath);
    await reloaded.load();
    expect(reloaded.recent.map((r) => r.location.path), ['/a.md', '/b.md']);
    expect(reloaded.preferences.editorFontSize, 20);
  });
}
