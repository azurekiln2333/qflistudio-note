/// 跨进程预览的纯 Dart 渲染器：只读一份已登记的快照，不做任何 IO。
///
/// 契约来源是 Next revision 1 amendment 2（`9e74ae678acf87573700161c38bc83e4aa09334f`），
/// 即 §6.1 入口规则、§6.1.1 私有项目快照租约、§10 `Note Markdown preview`：
/// - 输入是 Next 捕获的编辑器快照文本，未保存与空文档都要能渲染；
/// - 入口是规范相对路径，只接受 `.md` / `.markdown`；
/// - 资源清单由调用方登记，渲染器只做路径判定，不读文件；
/// - 登记录入的栅格映射成相对 `index.html` 的 `assets/<逐段编码路径>`；
/// - 缺失、越界、绝对、`file:`、网络引用一律换成不含原始地址的占位文字；
/// - 标题取非空 frontmatter title，否则取入口文件名；`dark` 固定 false。
///
/// 解析、清洗与锚点仍然走 [MarkdownHtmlExporter]，不复制第二份策略：
/// Markdown 图片与源码里的原始 `<img>` 都经同一个
/// [MarkdownExportResourceResolver] 回调，没有第二个正则后处理。
///
/// 占位文字不携带原始引用。快照里的绝对路径、`file:` URI 与网络地址
/// 都不能出现在产物里，否则就把调用方的私有路径带过了进程边界。
library;

import 'dart:convert';

import 'package:path/path.dart' as p;

import 'md_analysis.dart';
import 'md_export.dart';
import 'md_resource_policy.dart';

final RegExp _control = RegExp(r'[\x00-\x1f\x7f]');
final RegExp _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.\-]*:');
final RegExp _windowsDrive = RegExp(r'^[A-Za-z]:[\\/]');
final RegExp _queryOrFragment = RegExp(r'[?#]');

/// 一次渲染里实际用到的快照资源。
final class MarkdownSnapshotAssetUse {
  const MarkdownSnapshotAssetUse({required this.path, required this.url});

  /// 快照内规范相对路径，`/` 分隔，不含 `.` / `..` 段。
  final String path;

  /// 相对 `index.html` 的地址，形如 `assets/<逐段编码路径>`。
  final String url;

  @override
  String toString() => 'MarkdownSnapshotAssetUse($path -> $url)';
}

/// 渲染结果。HTML 是 UTF-8 文本，直接写 `preview/index.html`。
///
/// [assets] 与 [bytes] 在构造时就固定，调用方不能事后改动。
final class MarkdownSnapshotRender {
  MarkdownSnapshotRender({
    required this.html,
    required this.title,
    required this.entry,
    required List<MarkdownSnapshotAssetUse> assets,
    required List<int> bytes,
  }) : assets = List.unmodifiable(assets),
       bytes = List.unmodifiable(bytes);

  /// 完整 HTML 文档，与普通导出同一套内联样式和清洗规则。
  final String html;

  /// 实际使用的标题，与导出件 `<title>` 文本一致。
  final String title;

  /// 渲染使用的规范入口路径。
  final String entry;

  /// 已映射的资源，按首次出现顺序去重，不可修改。
  final List<MarkdownSnapshotAssetUse> assets;

  /// 产物字节：调用方据此填写 artifact 的 size 与 sha256，不可修改。
  final List<int> bytes;
}

/// 快照渲染入口。所有失败都在渲染前抛出 [ArgumentError]，不产出半成品。
abstract final class MarkdownSnapshotRenderer {
  /// 入口与资源路径上限：240 个 UTF-8 字节。
  static const int maxPathBytes = 240;

  /// 路径段上限（含文件名）。
  static const int maxPathComponents = 64;

  /// 单张内联栅格图片的上限：2 MiB 字符。
  ///
  /// Android 快照输入上限是 32 MiB 解码字节（§6.1.1）。这里取更低的值，
  /// 让一张内联图片不能吃光整个快照预算。这是渲染器自设的局部上限。
  static const int maxDataImageLength = 2 * 1024 * 1024;

  /// 页内锚点上限，防止超长属性。
  static const int maxFragmentLength = 2048;

  /// 契约固定浅色主题。
  static const bool dark = false;

  /// 允许的入口后缀，与能力文档 `acceptedExtensions` 一致。
  static const Set<String> acceptedExtensions = {'.md', '.markdown'};

  /// 校验并返回规范入口路径。不合法时抛出 [ArgumentError]。
  static String validateEntry(String entry) {
    validatePath(entry, what: '入口');
    final extension = p.posix.extension(entry);
    if (!acceptedExtensions.contains(extension)) {
      throw ArgumentError.value(entry, 'entry', '入口必须是 .md 或 .markdown 文件');
    }
    return entry;
  }

  /// 校验快照内规范路径：240 字节、64 段、禁止绝对路径与特殊段。
  ///
  /// 登记清单只收规范形式，`a/./b`、`a/../b`、`a//b` 都不合法。
  /// 来源引用比清单宽松：字面量 `.` 与 `..` 允许出现（见 `_localImage`），
  /// 归一后必须是清单里的规范路径。
  static String validatePath(String value, {required String what}) {
    if (value.isEmpty) {
      throw ArgumentError.value(value, what, '$what不能为空');
    }
    // utf8.encode 会把孤立代理项换成 U+FFFD，先拒绝再计字节。
    if (_hasUnpairedSurrogate(value)) {
      throw ArgumentError.value(value, what, '$what含孤立 UTF-16 代理项');
    }
    if (utf8.encode(value).length > maxPathBytes) {
      throw ArgumentError.value(
        value,
        what,
        '$what超过 $maxPathBytes 个 UTF-8 字节',
      );
    }
    if (value.contains('\\')) {
      throw ArgumentError.value(value, what, '$what不能含反斜杠');
    }
    if (value.contains(':')) {
      throw ArgumentError.value(value, what, '$what不能含冒号');
    }
    if (_control.hasMatch(value)) {
      throw ArgumentError.value(value, what, '$what不能含控制字符');
    }
    if (p.posix.isAbsolute(value) || value.startsWith('/')) {
      throw ArgumentError.value(value, what, '$what必须是相对路径');
    }
    final segments = value.split('/');
    if (segments.length > maxPathComponents) {
      throw ArgumentError.value(value, what, '$what超过 $maxPathComponents 个路径段');
    }
    for (final segment in segments) {
      if (segment.isEmpty) {
        throw ArgumentError.value(value, what, '$what不能含空路径段');
      }
      if (segment == '.' || segment == '..') {
        throw ArgumentError.value(value, what, '$what不能含 . 或 .. 路径段');
      }
    }
    if (p.posix.normalize(value) != value) {
      throw ArgumentError.value(value, what, '$what不是规范形式');
    }
    return value;
  }

  /// 是否存在未配对的 UTF-16 代理项。
  ///
  /// [utf8.encode] 会把孤立代理项静默换成 U+FFFD，字节数也就跟着算错，
  /// 所以长度检查前必须先判定原串本身是否合法。
  static bool _hasUnpairedSurrogate(String value) {
    for (var i = 0; i < value.length; i++) {
      final unit = value.codeUnitAt(i);
      if (unit >= 0xD800 && unit <= 0xDBFF) {
        if (i + 1 >= value.length) return true;
        final next = value.codeUnitAt(i + 1);
        if (next < 0xDC00 || next > 0xDFFF) return true;
        i++; // 配对成功，跳过低位代理项。
      } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
        return true; // 孤立低位代理项。
      }
    }
    return false;
  }

  /// 标题规则与导出件一致：非空 frontmatter title 优先，否则取入口文件名。
  static String titleFor({required String source, required String entry}) {
    final declared = MarkdownAnalysis.frontMatter(source)?.entries['title'];
    if (declared != null && declared.trim().isNotEmpty) return declared;
    return p.posix.basenameWithoutExtension(entry);
  }

  /// 资源地址的唯一生成处：`assets/` 加逐段编码的规范相对路径。
  static String assetUrlFor(String path) =>
      'assets/${path.split('/').map(Uri.encodeComponent).join('/')}';

  /// 渲染快照为完整 HTML。
  ///
  /// [admittedAssets] 是 Next 已登记受理的规范相对路径，例如 `img/图 一.png`。
  /// 受理本身的字节、体积与类型检查在调用方完成，渲染器只按路径映射。
  /// 引用里的 `..` 可以指到入口父目录之外，但必须仍然落在快照根内。
  static MarkdownSnapshotRender render({
    required String source,
    required String entry,
    Iterable<String> admittedAssets = const [],
  }) {
    validateEntry(entry);
    final admitted = <String>{};
    for (final path in admittedAssets) {
      admitted.add(validatePath(path, what: '资源'));
    }
    final title = titleFor(source: source, entry: entry);
    final resolver = _SnapshotResourceResolver(
      entryParent: p.posix.dirname(entry),
      admitted: admitted,
    );
    final html = MarkdownHtmlExporter.renderDocument(
      source,
      title: title,
      dark: dark,
      resources: resolver,
    );
    return MarkdownSnapshotRender(
      html: html,
      title: title,
      entry: entry,
      assets: resolver.used,
      bytes: utf8.encode(html),
    );
  }

  /// 占位文字的唯一生成处，测试据此断言。占位不带原始引用。
  static String remoteLabel({String? alt}) => '${_name(alt)}（已忽略远程或不支持的资源）';

  static String outsideLabel({String? alt}) => '${_name(alt)}（快照外地址已忽略）';

  static String missingLabel({String? alt}) => '${_name(alt)}（快照中没有这个文件）';

  static String oversizedLabel({String? alt}) =>
      '${_name(alt)}（内联图片超过上限，已忽略）';

  static String emptyLabel({String? alt}) => '${_name(alt)}（地址为空，已忽略）';

  static String _name(String? alt) {
    final label = (alt ?? '').trim();
    return label.isEmpty ? '图片' : label;
  }
}

/// 只看快照清单的会话级解析器。没有 IO、没有网络、没有文件探测。
final class _SnapshotResourceResolver
    implements MarkdownExportResourceResolver {
  _SnapshotResourceResolver({
    required this.entryParent,
    required this.admitted,
  });

  final String entryParent;
  final Set<String> admitted;
  final List<MarkdownSnapshotAssetUse> used = [];
  final Map<String, String> _urls = {};

  @override
  MarkdownExportImage resolveImage(String src, String alt) =>
      switch (MarkdownResourcePolicy.classify(src)) {
        MarkdownResourceKind.dataImage => _dataImage(src, alt),
        MarkdownResourceKind.empty => MarkdownExportImage.blocked(
          MarkdownSnapshotRenderer.emptyLabel(alt: alt),
        ),
        MarkdownResourceKind.remoteHttp ||
        MarkdownResourceKind.protocolRelative ||
        MarkdownResourceKind.unsupportedScheme => MarkdownExportImage.blocked(
          MarkdownSnapshotRenderer.remoteLabel(alt: alt),
        ),
        MarkdownResourceKind.localFile => _localImage(src, alt),
      };

  MarkdownExportImage _dataImage(String src, String alt) {
    final value = src.trim();
    if (value.length > MarkdownSnapshotRenderer.maxDataImageLength) {
      return MarkdownExportImage.blocked(
        MarkdownSnapshotRenderer.oversizedLabel(alt: alt),
      );
    }
    return MarkdownExportImage.allowed(value);
  }

  MarkdownExportImage _localImage(String src, String alt) {
    final outside = MarkdownExportImage.blocked(
      MarkdownSnapshotRenderer.outsideLabel(alt: alt),
    );
    final value = src.trim();
    final cut = value.indexOf(_queryOrFragment);
    final withoutFragment = cut < 0 ? value : value.substring(0, cut);
    if (withoutFragment.isEmpty) {
      return MarkdownExportImage.blocked(
        MarkdownSnapshotRenderer.emptyLabel(alt: alt),
      );
    }
    // 绝对路径、`file:`、盘符与任何 scheme 都不是快照内引用。
    if (_scheme.hasMatch(withoutFragment) ||
        _windowsDrive.hasMatch(withoutFragment) ||
        withoutFragment.startsWith(r'\')) {
      return outside;
    }
    // 只解码一次：二次解码会让检查与结果看到不同的路径。
    final decoded = _decodeOnce(withoutFragment);
    if (decoded.contains('\\') ||
        decoded.contains(':') ||
        _control.hasMatch(decoded)) {
      return outside;
    }
    // 绝对路径不是快照内引用，也不能交给路径拼接去改写。
    if (p.posix.isAbsolute(decoded)) return outside;
    // 解码不得改变分隔符数量，否则 `a%2F..%2Fb` 会绕过段检查。
    if (_slashes(decoded) != _slashes(withoutFragment)) return outside;
    // 来源引用允许字面量 `.` / `..`（作者手写的 `./pic.png`）；
    // 编码出来的点段（`%2E%2E`）一律拒绝，否则检查与拼接会看到两个路径。
    final rawSegments = withoutFragment.split('/');
    final decodedSegments = decoded.split('/');
    for (var i = 0; i < decodedSegments.length; i++) {
      final segment = decodedSegments[i];
      if (segment.isEmpty) return outside;
      final raw = rawSegments[i];
      if ((segment == '.' || segment == '..') && raw != segment) {
        return outside;
      }
    }
    // 上述检查已覆盖 classify 的全部非本地分支：空串、控制字符、反斜杠/UNC、
    // 冒号（含任意 scheme 与 `data:`）、以及绝对/协议相对的前导斜杠。
    // 因此这里不再调 `classify`：它自带百分号解码，会造成第二次解码。
    // 归一后必须仍是快照根内的规范相对路径。
    final resolved = p.posix.normalize('$entryParent/$decoded');
    if (p.posix.isAbsolute(resolved) ||
        resolved == '.' ||
        resolved == '..' ||
        resolved.startsWith('../') ||
        resolved.split('/').any((s) => s == '.' || s == '..' || s.isEmpty)) {
      return outside;
    }
    if (!admitted.contains(resolved)) {
      return MarkdownExportImage.blocked(
        MarkdownSnapshotRenderer.missingLabel(alt: alt),
      );
    }
    return MarkdownExportImage.allowed(_assetUrl(resolved));
  }

  /// 只保留页内锚点。快照里没有可导航文档，其它本地目标降级为文字。
  @override
  String? resolveLinkHref(String href) {
    final value = href.trim();
    if (!value.startsWith('#')) return null;
    if (value.length > MarkdownSnapshotRenderer.maxFragmentLength) return null;
    if (_control.hasMatch(value)) return null;
    return value;
  }

  /// 链接降级为纯文字时不附加原始地址：可能是调用方的私有路径。
  @override
  String? linkFallbackText(String href) => null;

  /// 每段单独编码，段间保留 `/`，前缀固定 `assets/`；同一路径只登记一次。
  String _assetUrl(String path) {
    final cached = _urls[path];
    if (cached != null) return cached;
    final url = MarkdownSnapshotRenderer.assetUrlFor(path);
    _urls[path] = url;
    used.add(MarkdownSnapshotAssetUse(path: path, url: url));
    return url;
  }

  static int _slashes(String value) => '/'.allMatches(value).length;

  static String _decodeOnce(String value) {
    if (!value.contains('%')) return value;
    try {
      return Uri.decodeFull(value);
    } catch (_) {
      return value;
    }
  }
}
