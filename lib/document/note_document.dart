import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_studio_core/services/app_paths.dart';
import 'package:qfli_studio_core/services/file_encoding.dart';

import '../markdown/md_resource_policy.dart';

/// 文档来源：本地路径（桌面、项目内文件）或系统 URI（Android content://、鸿蒙 file://docs/...）。
@immutable
class DocumentLocation {
  const DocumentLocation.path(String this.path, {this.name})
      : uri = null,
        sharedText = null;

  const DocumentLocation.uri(String this.uri, {this.name})
      : path = null,
        sharedText = null;

  /// 别的 App「分享」过来的纯文本，没有对应文件。
  const DocumentLocation.shared(String this.sharedText, {this.name})
      : path = null,
        uri = null;

  final String? path;
  final String? uri;
  final String? sharedText;
  final String? name;

  bool get isPath => path != null;
  bool get isUri => uri != null;
  bool get isShared => sharedText != null;

  /// 用于最近文件去重。
  String get key => path != null ? 'path:${p.normalize(path!)}' : uri != null ? 'uri:$uri' : 'shared';

  String get displayName {
    if (name != null && name!.isNotEmpty) return name!;
    if (path != null) {
      final value = path!;
      if (p.windows.isAbsolute(value) && !p.posix.isAbsolute(value)) {
        return p.windows.basename(value);
      }
      return p.basename(value);
    }
    if (uri != null) {
      final decoded = _tryDecode(uri!);
      final slash = decoded.lastIndexOf('/');
      return slash >= 0 ? decoded.substring(slash + 1) : decoded;
    }
    return '分享的文本.md';
  }

  /// 相对图片和链接的解析基准；只有本地路径才有。
  String? get directory => path == null ? null : p.dirname(path!);

  static String _tryDecode(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  Map<String, Object?> toJson() => {
        if (path != null) 'path': path,
        if (uri != null) 'uri': uri,
        if (name != null) 'name': name,
      };

  static DocumentLocation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name'] as String?;
    final path = raw['path'] as String?;
    if (path != null && path.isNotEmpty) return DocumentLocation.path(path, name: name);
    final uri = raw['uri'] as String?;
    if (uri != null && uri.isNotEmpty) return DocumentLocation.uri(uri, name: name);
    final text = raw['text'] as String?;
    if (text != null) return DocumentLocation.shared(text, name: name);
    return null;
  }

  /// 原生层上报的文档（`{path|uri, name}` 或 `{text, name}`）。
  static DocumentLocation? fromPlatform(Object? raw) {
    if (raw is String && raw.isNotEmpty) {
      return raw.contains('://') ? DocumentLocation.uri(raw) : DocumentLocation.path(raw);
    }
    if (raw is! Map) return null;
    final path = raw['path'] as String?;
    final uri = raw['uri'] as String?;
    // file:// 在桌面端直接转成路径，这样相对图片也能解析。
    if ((path == null || path.isEmpty) && uri != null && uri.startsWith('file://') && AppPaths.isDesktop) {
      // 远程主机的 file:// 不转成路径，避免后续变成 UNC 访问。
      final local = NoteDocumentIO.fileUriToLocalPath(uri);
      if (local == null) return null;
      return DocumentLocation.path(local, name: raw['name'] as String?);
    }
    return fromJson(raw);
  }

  @override
  bool operator ==(Object other) => other is DocumentLocation && other.key == key && other.sharedText == sharedText;

  @override
  int get hashCode => Object.hash(key, sharedText);
}

/// 打开的文档内容。
class LoadedDocument {
  const LoadedDocument({required this.location, required this.text, required this.encoding});

  final DocumentLocation location;
  final String text;
  final String encoding;
}

/// 文档读写：桌面走 dart:io，移动端 / 鸿蒙的 URI 走原生通道。
abstract final class NoteDocumentIO {
  static const MethodChannel _channel = MethodChannel('qflistudio/platform');

  /// Markdown 常见扩展名。
  static const List<String> markdownExtensions = ['md', 'markdown', 'mdown', 'mkd', 'mkdn', 'mdx', 'txt'];

  static bool isMarkdownPath(String path) =>
      markdownExtensions.contains(p.extension(path).replaceFirst('.', '').toLowerCase());

  static String _decode(List<int> bytes) {
    final encoding = TextCodec.detect(bytes);
    var text = TextCodec.byName(encoding).decode(bytes);
    if (text.startsWith('﻿')) text = text.substring(1);
    return text;
  }

  /// 本机文件路径。URI 形式不算，远程主机与 UNC 不算。
  ///
  /// 判定复用中央资源策略。`file://docs` 与 `content://` 是提供方地址。
  static bool isLocalFilePath(String path) {
    final value = path.trim();
    if (value.isEmpty) return false;
    // 任何 URI 都不当路径，提供方地址只能走原生通道。
    if (_hasUriScheme(value)) return false;
    return MarkdownResourcePolicy.classify(value) == MarkdownResourceKind.localFile;
  }

  /// URI 是否允许交给原生文档通道。
  ///
  /// 只放行本机 `file:` URI、Android `content://` 与鸿蒙 `file://docs/…`。
  static bool isAllowedDocumentUri(String uri) {
    final value = uri.trim();
    if (value.isEmpty || !_hasUriScheme(value)) return false;
    if (fileUriToLocalPath(value) != null) return true;
    if (_startsWith(value, 'content://')) return true;
    return _isDocumentProvider(value);
  }

  /// 把本机 `file:` URI 转成路径。远程主机、UNC 与提供方 URI 返回 null。
  static String? fileUriToLocalPath(String uri) {
    final value = uri.trim();
    if (!_probe(value).startsWith('file:')) return null;
    // 这里先判掉远程主机、UNC 与 `file:////host`。
    if (MarkdownResourcePolicy.classify(value) != MarkdownResourceKind.localFile) {
      return null;
    }
    try {
      final parsed = Uri.parse(value);
      if (parsed.scheme.toLowerCase() != 'file') return null;
      // 提供方主机只能经原生通道读写，不能当桌面路径。
      if (parsed.host.isNotEmpty && parsed.host.toLowerCase() != 'localhost') {
        return null;
      }
      // Windows 会把回环主机拼进路径，得到 UNC 形式。
      // 先按中央策略去掉 host。
      // 再转路径。非回环主机已在上面拒绝。
      final normalized = parsed.host.isEmpty ? parsed : parsed.replace(host: '');
      return normalized.toFilePath();
    } catch (_) {
      return null;
    }
  }

  /// 解码一次。归一化后供前缀判定使用。
  static String _probe(String value) =>
      DocumentLocation._tryDecode(value).replaceAll(r'\', '/').toLowerCase();

  static bool _startsWith(String value, String prefix) => _probe(value).startsWith(prefix);

  /// 鸿蒙「文件」给的是 `file://docs/…`。主机名是本机提供方。
  static bool _isDocumentProvider(String value) {
    final probe = _probe(value);
    return probe == 'file://docs' || probe.startsWith('file://docs/');
  }

  /// 值是否带 URI scheme。Windows 盘符是单字母，不算。
  static bool _hasUriScheme(String value) {
    final probe = _probe(value);
    if (!probe.contains(':')) return false;
    final parsed = Uri.tryParse(probe);
    if (parsed == null || !parsed.hasScheme) return false;
    if (parsed.scheme.length == 1 && parsed.path.isNotEmpty) return false;
    return true;
  }

  static Future<LoadedDocument> read(DocumentLocation location) async {
    if (location.isShared) {
      return LoadedDocument(location: location, text: location.sharedText!, encoding: 'UTF-8');
    }
    final Uint8List bytes;
    if (location.isPath) {
      final path = location.path!;
      // 远程主机、UNC 与 URI 形式在探测前就拒绝。
      if (!isLocalFilePath(path)) {
        throw FileSystemException('拒绝访问网络位置的文件', path);
      }
      bytes = await File(path).readAsBytes();
    } else {
      bytes = await _readUri(location.uri!);
    }
    final encoding = TextCodec.detect(bytes);
    return LoadedDocument(location: location, text: _decode(bytes), encoding: encoding);
  }

  static Future<Uint8List> _readUri(String uri) async {
    // 桌面端先试本机 file URI。
    // 命中就走文件系统。不进通道。
    if (AppPaths.isDesktop && _probe(uri).startsWith('file:')) {
      final path = fileUriToLocalPath(uri);
      // 转不出本机路径说明是远程主机或 UNC，在这里就拒绝。
      if (path == null) {
        throw FileSystemException('拒绝访问网络位置的文件', uri);
      }
      return File(path).readAsBytes();
    }
    // 非桌面同样先判定。远程主机、UNC 与其它网络 scheme 不进通道。
    if (!isAllowedDocumentUri(uri)) {
      throw FileSystemException('拒绝访问网络位置的文件', uri);
    }
    final raw = await _channel.invokeMethod<Object?>('readUri', {'uri': uri});
    if (raw is Uint8List) return raw;
    if (raw is List) return Uint8List.fromList(raw.cast<int>());
    throw const FileSystemException('系统没有返回文件内容');
  }

  /// 保存。GBK 等旧编码的文件按原编码写回，避免别的软件打开乱码。
  static Future<void> write(DocumentLocation location, String text, {String encoding = 'UTF-8'}) async {
    final codec = encoding == 'UTF-8' ? null : TextCodec.byName(encoding);
    final bytes = Uint8List.fromList(codec == null ? utf8.encode(text) : codec.encode(text));
    if (location.isPath) {
      final path = location.path!;
      // 写入前判定，避免对 UNC 共享建目录或建文件。
      if (!isLocalFilePath(path)) {
        throw FileSystemException('拒绝写入网络位置的文件', path);
      }
      final file = File(path);
      await file.parent.create(recursive: true);
      // 先写临时文件再改名，写到一半断电也不会把原文件截断。
      final temp = File('${file.path}.qfli-tmp');
      await temp.writeAsBytes(bytes, flush: true);
      try {
        await temp.rename(file.path);
      } on FileSystemException {
        await file.writeAsBytes(bytes, flush: true);
        if (await temp.exists()) await temp.delete();
      }
      return;
    }
    if (location.isUri) {
      final uri = location.uri!;
      // 通道之前判定：远程主机与其它网络 scheme 不写。
      if (!isAllowedDocumentUri(uri)) {
        throw FileSystemException('拒绝写入网络位置的文件', uri);
      }
      await _channel.invokeMethod<void>('writeUri', {'uri': uri, 'bytes': bytes});
      return;
    }
    throw const FileSystemException('分享的文本没有对应文件，请先另存为');
  }

  static bool get _desktop => AppPaths.isDesktop;

  static const fs.XTypeGroup _markdownGroup = fs.XTypeGroup(
    label: 'Markdown',
    extensions: ['md', 'markdown', 'mdown', 'mkd', 'mkdn', 'mdx'],
    mimeTypes: ['text/markdown', 'text/x-markdown'],
    uniformTypeIdentifiers: ['net.daringfireball.markdown', 'public.plain-text'],
  );
  static const fs.XTypeGroup _textGroup = fs.XTypeGroup(
    label: '纯文本',
    extensions: ['txt'],
    uniformTypeIdentifiers: ['public.plain-text'],
  );

  /// 选择一个要打开的 Markdown 文件。
  static Future<DocumentLocation?> pickOpen() async {
    // iOS 没有原生 picker 通道，file_selector 的 iOS 实现可以打开文件。
    if (_desktop || (!kIsWeb && Platform.isIOS)) {
      final file = await fs.openFile(acceptedTypeGroups: const [_markdownGroup, _textGroup]);
      return file == null ? null : DocumentLocation.path(file.path, name: file.name);
    }
    final raw = await _channel.invokeMethod<Object?>('pickDocument', {
      'folder': false,
      'extensions': const ['md', 'markdown', 'txt'],
    });
    return DocumentLocation.fromPlatform(raw);
  }

  /// 选择保存位置。
  static Future<DocumentLocation?> pickSave(String suggestedName, {String? initialDirectory}) async {
    if (_desktop) {
      final location = await fs.getSaveLocation(
        suggestedName: suggestedName,
        initialDirectory: initialDirectory,
        acceptedTypeGroups: p.extension(suggestedName) == '.html'
            ? const [fs.XTypeGroup(label: 'HTML', extensions: ['html', 'htm'])]
            : const [_markdownGroup],
      );
      if (location == null) return null;
      var path = location.path;
      if (p.extension(path).isEmpty) path = '$path${p.extension(suggestedName)}';
      return DocumentLocation.path(path);
    }
    try {
      final raw = await _channel.invokeMethod<Object?>('saveDocument', {'suggestedName': suggestedName});
      return DocumentLocation.fromPlatform(raw);
    } on MissingPluginException {
      // 没有系统保存面板（iOS）：存到 App 的「文稿」目录，可在「文件」App 里看到。
      final base = await AppPaths.writableDirectory();
      if (base == null) rethrow;
      var path = p.join(base, suggestedName);
      var n = 1;
      while (File(path).existsSync()) {
        path = p.join(base, '${p.basenameWithoutExtension(suggestedName)} $n${p.extension(suggestedName)}');
        n++;
      }
      return DocumentLocation.path(path);
    }
  }

  /// 把字节写到用户选的位置（导出 HTML、插入图片等）。
  static Future<DocumentLocation?> saveBytesAs(String suggestedName, List<int> bytes, {String? initialDirectory}) async {
    final target = await pickSave(suggestedName, initialDirectory: initialDirectory);
    if (target == null) return null;
    if (target.isPath) {
      final path = target.path!;
      if (!isLocalFilePath(path)) {
        throw FileSystemException('拒绝写入网络位置的文件', path);
      }
      await File(path).writeAsBytes(bytes, flush: true);
    } else {
      final uri = target.uri;
      // 通道之前判定：远程主机与其它网络 scheme 不写。
      if (uri == null || !isAllowedDocumentUri(uri)) {
        throw FileSystemException('拒绝写入网络位置的文件', target.key);
      }
      await _channel.invokeMethod<void>('writeUri', {'uri': uri, 'bytes': Uint8List.fromList(bytes)});
    }
    return target;
  }
}
