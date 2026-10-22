import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import 'note_document.dart';

/// 「用本 App 打开」的入口汇总。
///
/// - Windows / Linux：文件路径作为命令行参数传给 `main(args)`；
/// - macOS / iOS / Android / 鸿蒙：原生层经 `qfli_note/documents` 通道上报。
///   冷启动时原生层先把文档暂存，Dart 就绪后用 `takePending` 取走；
///   运行中再打开文件则原生层直接调 `open`。
class ExternalOpenService {
  ExternalOpenService._();

  static final ExternalOpenService instance = ExternalOpenService._();

  static const MethodChannel channel = MethodChannel('qfli_note/documents');

  final List<DocumentLocation> _pending = [];
  ValueChanged<DocumentLocation>? _handler;
  bool _installed = false;

  /// 从命令行参数里挑出存在的文件（忽略 `--flag` 形式的参数）。
  static List<DocumentLocation> parseArguments(List<String> args) {
    final result = <DocumentLocation>[];
    for (final arg in args) {
      if (arg.isEmpty || arg.startsWith('--')) continue;
      var path = arg;
      if (path.startsWith('file://')) {
        try {
          path = Uri.parse(path).toFilePath();
        } catch (_) {
          continue;
        }
      }
      try {
        if (File(path).existsSync()) result.add(DocumentLocation.path(p.normalize(p.absolute(path))));
      } catch (_) {}
    }
    return result;
  }

  /// 在 `runApp` 之前调用：登记命令行参数并挂上原生回调。
  void install(List<String> args) {
    _pending.addAll(parseArguments(args));
    if (_installed) return;
    _installed = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        final location = DocumentLocation.fromPlatform(call.arguments);
        if (location != null) _dispatch(location);
      }
      return null;
    });
  }

  void _dispatch(DocumentLocation location) {
    final handler = _handler;
    if (handler == null) {
      _pending.add(location);
    } else {
      handler(location);
    }
  }

  /// UI 就绪后调用：先把冷启动积压的文档交出去，之后的打开请求实时转发。
  Future<void> attach(ValueChanged<DocumentLocation> handler) async {
    // takePending marks Dart ready in native code. An open message can arrive
    // while its reply is in flight; hold it until the older native queue drains.
    _handler = null;
    final queued = List.of(_pending);
    _pending.clear();
    try {
      final raw = await channel.invokeMethod<Object?>('takePending');
      final list = raw is List ? raw : (raw == null ? const [] : [raw]);
      for (final item in list) {
        final location = DocumentLocation.fromPlatform(item);
        if (location != null) queued.add(location);
      }
    } on MissingPluginException {
      // 桌面端没有原生通道，文档只来自命令行参数。
    } on PlatformException {
      // 原生层异常不影响正常启动。
    }
    queued.addAll(_pending);
    _pending.clear();
    _handler = handler;
    for (final location in queued) {
      handler(location);
    }
  }

  @visibleForTesting
  void resetForTest() {
    _pending.clear();
    _handler = null;
  }
}
