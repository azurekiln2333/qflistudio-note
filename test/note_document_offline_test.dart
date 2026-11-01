import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/document/external_open.dart';
import 'package:qfli_note/document/note_document.dart';
import 'package:qfli_studio_core/services/app_paths.dart';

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

  setUp(() => temp = Directory.systemTemp.createTempSync('qfli_note_doc'));
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platformChannel, null);
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  /// 在 probe 计数区内跑 [body]，断言零探测、零通道调用。
  Future<void> expectNoProbeNoChannel(Future<void> Function() body) async {
    final probe = _FileProbeCounter(trap: true);
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platformChannel, (call) async {
      calls.add(call);
      return null;
    });
    await IOOverrides.runZoned(
      body,
      createFile: probe.createFile,
      createDirectory: probe.createDirectory,
    );
    expect(probe.probes, isEmpty, reason: '拒绝的引用不得触发文件探测');
    expect(calls, isEmpty, reason: '拒绝的引用不得进入原生通道');
  }

  const remoteFileUris = <String>[
    'file://server/share/a.md',
    'file:////server/share/a.md',
    'file://%5C%5Cserver/share/a.md',
    'file://server:8080/share/a.md',
  ];
  const networkSchemes = <String>['http://server/a.md', 'https://server/a.md', 'ftp://server/a.md'];
  const providerUris = <String>[
    'content://docs/a.md',
    'file://docs/storage/Users/currentUser/Documents/a.md',
  ];

  group('路径判定：只认本机路径', () {
    test('接受本机绝对路径、相对路径与盘符路径', () {
      final local = p.join(temp.path, 'a.md');
      for (final value in <String>[local, '/tmp/a.md', r'C:\notes\a.md', 'notes/a.md']) {
        expect(NoteDocumentIO.isLocalFilePath(value), isTrue, reason: value);
      }
    });

    test('拒绝 UNC、远程主机与一切 URI 形式', () {
      final cases = <String>[
        r'\\server\share\a.md',
        '//server/share/a.md',
        'file:///tmp/a.md',
        ...remoteFileUris,
        ...networkSchemes,
        ...providerUris,
      ];
      for (final value in cases) {
        expect(NoteDocumentIO.isLocalFilePath(value), isFalse, reason: value);
      }
    });

    test('提供方地址永远进不了路径读写', () {
      for (final value in providerUris) {
        expect(NoteDocumentIO.isLocalFilePath(value), isFalse, reason: value);
        expect(NoteDocumentIO.fileUriToLocalPath(value), isNull, reason: value);
      }
    });
  });

  group('URI 判定：只放行本机与授权提供方', () {
    test('放行 content:// 与鸿蒙 file://docs，以及本机 file URI', () {
      for (final value in <String>[
        ...providerUris,
        'file:///tmp/a.md',
        'file://localhost/tmp/a.md',
      ]) {
        expect(NoteDocumentIO.isAllowedDocumentUri(value), isTrue, reason: value);
      }
    });

    test('拒绝远程主机、UNC 与其它网络 scheme', () {
      for (final value in <String>[
        ...remoteFileUris,
        ...networkSchemes,
        '//server/share/a.md',
        r'\\server\share\a.md',
        '/tmp/a.md',
      ]) {
        expect(NoteDocumentIO.isAllowedDocumentUri(value), isFalse, reason: value);
      }
    });

    test('本机 file URI 仍能转成路径', () {
      final file = File(p.join(temp.path, 'a b.md'))..writeAsStringSync('# x');
      final path = NoteDocumentIO.fileUriToLocalPath(Uri.file(file.path).toString());
      expect(path, isNotNull);
      expect(p.normalize(path!), p.normalize(file.path));
    });

    test('回环主机转成本机路径，不拼 UNC', () {
      final file = File(p.join(temp.path, 'loop a.md'))..writeAsStringSync('# 回环');
      final localhostUri = Uri.file(file.path).replace(host: 'localhost').toString();
      expect(localhostUri, startsWith('file://localhost/'));
      final path = NoteDocumentIO.fileUriToLocalPath(localhostUri);
      expect(path, isNotNull, reason: localhostUri);
      expect(p.normalize(path!), p.normalize(file.path));
      // Windows 上不先去掉回环主机会拼出 `\\localhost\...`。
      expect(path, isNot(startsWith(r'\\')), reason: '不得转成 UNC 形式');
      expect(path.toLowerCase(), isNot(contains('localhost')), reason: '不得残留主机名');
    });

    test('回环主机带端口或用户信息仍然拒绝', () {
      for (final value in <String>[
        'file://localhost:445/C:/a.md',
        'file://me@localhost/C:/a.md',
      ]) {
        expect(NoteDocumentIO.fileUriToLocalPath(value), isNull, reason: value);
      }
    });

    test('回环主机 file URI 能真实读到内容', () async {
      if (!AppPaths.isDesktop) return;
      final file = File(p.join(temp.path, 'loop.md'))..writeAsStringSync('# 回环读取');
      final localhostUri = Uri.file(file.path).replace(host: 'localhost').toString();
      final probe = _FileProbeCounter();
      LoadedDocument? loaded;
      await IOOverrides.runZoned(() async {
        loaded = await NoteDocumentIO.read(DocumentLocation.uri(localhostUri));
      }, createFile: probe.createFile, createDirectory: probe.createDirectory);
      expect(loaded?.text, '# 回环读取');
      expect(probe.probes, isNotEmpty, reason: '本机回环 URI 应当真的读文件');
      expect(probe.probes.where((path) => path.startsWith(r'\\')), isEmpty, reason: '探测路径不得是 UNC');
      expect(probe.probes.where((path) => path.toLowerCase().contains('localhost')), isEmpty);
    });
  });

  group('命令行参数：拒绝时零探测', () {
    test('远程主机、UNC、网络 scheme 与提供方都不收', () async {
      final rejected = <String>[
        ...remoteFileUris,
        ...networkSchemes,
        '//server/share/a.md',
        r'\\server\share\a.md',
        ...providerUris,
      ];
      await expectNoProbeNoChannel(() async {
        for (final arg in rejected) {
          expect(ExternalOpenService.parseArguments([arg]), isEmpty, reason: arg);
        }
      });
    });

    test('本机文件仍然接受，并且确实探测过', () async {
      final file = File(p.join(temp.path, 'doc.md'))..writeAsStringSync('# x');
      final probe = _FileProbeCounter();
      await IOOverrides.runZoned(() async {
        final parsed = ExternalOpenService.parseArguments([file.path]);
        expect(parsed.single.path, p.normalize(file.path));
      }, createFile: probe.createFile, createDirectory: probe.createDirectory);
      // 反向证明：计数区确实能看见真实探测。
      expect(probe.probes, isNotEmpty);
    });

    test('回环主机的本机 file URI 参数收成本机路径', () async {
      final file = File(p.join(temp.path, 'argv.md'))..writeAsStringSync('# x');
      final localhostUri = Uri.file(file.path).replace(host: 'localhost').toString();
      final probe = _FileProbeCounter();
      late List<DocumentLocation> parsed;
      await IOOverrides.runZoned(() async {
        parsed = ExternalOpenService.parseArguments([localhostUri]);
      }, createFile: probe.createFile, createDirectory: probe.createDirectory);
      expect(parsed.single.path, p.normalize(file.path));
      expect(parsed.single.path, isNot(startsWith(r'\\')), reason: '不得收下 UNC 形式');
      expect(probe.probes, isNotEmpty);
    });
  });

  group('读取：拒绝时零探测、零通道', () {
    test('UNC 路径与提供方路径都不进文件系统', () async {
      await expectNoProbeNoChannel(() async {
        for (final location in <DocumentLocation>[
          const DocumentLocation.path(r'\\server\share\a.md'),
          const DocumentLocation.path('//server/share/a.md'),
          const DocumentLocation.path('file://docs/storage/Users/a.md'),
        ]) {
          await expectLater(
            NoteDocumentIO.read(location),
            throwsA(isA<FileSystemException>()),
            reason: location.key,
          );
        }
      });
    });

    test('远程与网络 URI 都不进原生通道', () async {
      await expectNoProbeNoChannel(() async {
        for (final uri in <String>[...remoteFileUris, ...networkSchemes]) {
          await expectLater(
            NoteDocumentIO.read(DocumentLocation.uri(uri)),
            throwsA(isA<FileSystemException>()),
            reason: uri,
          );
        }
      });
    });
  });

  group('写入：拒绝时零探测、零通道', () {
    test('UNC 路径与远程 URI 都不写', () async {
      await expectNoProbeNoChannel(() async {
        for (final location in <DocumentLocation>[
          const DocumentLocation.path(r'\\server\share\a.md'),
          const DocumentLocation.path('file://docs/storage/Users/a.md'),
          for (final uri in <String>[...remoteFileUris, ...networkSchemes])
            DocumentLocation.uri(uri),
        ]) {
          await expectLater(
            NoteDocumentIO.write(location, '# x'),
            throwsA(isA<FileSystemException>()),
            reason: location.key,
          );
        }
      });
    });
  });

  group('授权提供方仍走原生通道', () {
    test('content:// 读取原样交给通道', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(platformChannel, (call) async {
        calls.add(call);
        if (call.method == 'readUri') return Uint8List.fromList(utf8.encode('# 手机'));
        return null;
      });
      const uri = 'content://docs/%E7%AC%94%E8%AE%B0.md';
      final loaded = await NoteDocumentIO.read(const DocumentLocation.uri(uri));
      expect(loaded.text, '# 手机');
      expect(calls.single.method, 'readUri');
      expect((calls.single.arguments as Map)['uri'], uri);
    });

    test('content:// 写入原样交给通道', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(platformChannel, (call) async {
        calls.add(call);
        return null;
      });
      const uri = 'content://docs/a.md';
      await NoteDocumentIO.write(const DocumentLocation.uri(uri), '# x');
      expect(calls.single.method, 'writeUri');
      expect((calls.single.arguments as Map)['uri'], uri);
    });
  });

  group('本机路径仍然真实读写', () {
    test('写入后读回同样内容，且探测发生过', () async {
      final file = File(p.join(temp.path, 'ok.md'));
      final probe = _FileProbeCounter();
      await IOOverrides.runZoned(() async {
        await NoteDocumentIO.write(DocumentLocation.path(file.path), '# 标题');
        expect(file.readAsStringSync(), '# 标题');
        final loaded = await NoteDocumentIO.read(DocumentLocation.path(file.path));
        expect(loaded.text, '# 标题');
      }, createFile: probe.createFile, createDirectory: probe.createDirectory);
      expect(probe.probes, isNotEmpty);
    });
  });

  group('原生上报形态', () {
    test('桌面把远程主机 file:// 判成无效文档', () {
      final location = DocumentLocation.fromPlatform({
        'uri': 'file://server/share/a.md',
        'name': 'a.md',
      });
      // 桌面转路径返回 null。绝不拼出 UNC 路径。
      if (AppPaths.isDesktop) {
        expect(location, isNull);
      } else {
        // 非桌面保留 URI，读取阶段由通道判定拒绝。
        expect(location?.isUri, isTrue);
        expect(NoteDocumentIO.isAllowedDocumentUri(location!.uri!), isFalse);
      }
    });

    test('提供方 URI 保留在 URI 路由', () {
      for (final uri in providerUris) {
        final location = DocumentLocation.fromPlatform({'uri': uri, 'name': 'a.md'});
        // 桌面把 file:// 交给 fileUriToLocalPath：转不出本机路径就不收。
        if (AppPaths.isDesktop && uri.startsWith('file://')) {
          expect(location, isNull, reason: uri);
          continue;
        }
        expect(location?.isUri, isTrue, reason: uri);
        expect(location?.path, isNull, reason: uri);
      }
      for (final uri in providerUris) {
        expect(NoteDocumentIO.isLocalFilePath(uri), isFalse, reason: uri);
      }
    });

    test('直接构造的远程路径在读写前就拒绝', () {
      final direct = DocumentLocation.fromJson({'path': r'\\server\share\a.md'});
      expect(direct, isNotNull);
      expect(NoteDocumentIO.isLocalFilePath(direct!.path!), isFalse);
    });
  });
}
