/// 离线资源策略：预览自动加载、导出 HTML 与链接跳转共用的唯一判定入口。
///
/// 产品要求「严格离线」：任何远程地址（`http`/`https`）、协议相对地址
/// （`//cdn.example.com/a.png`、UNC `\\\\server\\share`）和自定义 scheme
/// （`obsidian://`、`javascript:`、`data:text/html` …）都不得触发自动请求；
/// 本地文件、`file:` URI 与 `data:image/*`（栅格）仍然正常显示。
///
/// 这里保持**纯 Dart**（依赖 `path` 与现有 Markdown 实体解码器，不依赖 Flutter），因此
/// 预览（`md_preview_widgets.dart`）、HTML 导出（`md_export.dart`）、
/// 工作台链接动作（`workspace_actions.dart`，由 root 接入）和测试
/// 可以共用同一套判定，不会出现「预览拦了、导出没拦」这类漂移。
library;

import 'dart:convert';

import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;

/// 资源引用的类别。
enum MarkdownResourceKind {
  /// 空引用，例如 `![]()`。
  empty,

  /// 内联栅格图片，例如 `data:image/png;base64,…`。
  dataImage,

  /// 本地文件路径（相对或绝对，含 `file:` URI）。
  localFile,

  /// `http:` / `https:` 远程地址。
  remoteHttp,

  /// 协议相对地址（`//host/a.png`，含 UNC `\\\\host\share`）。
  protocolRelative,

  /// 其它 scheme（`javascript:`、`vbscript:`、`obsidian://`、`data:text/html` …）。
  unsupportedScheme,
}

/// 预览里点击链接后的去向，供工作台决定是否交给系统打开。
enum MarkdownNavigationKind {
  /// 页内锚点（`#标题`），只在预览里滚动，不发请求。
  anchor,

  /// 本地路径（相对/绝对/`file:`），可以打开本地文档。
  localPath,

  /// `http`/`https` 远程地址：离线产品不自动打开。
  remoteHttp,

  /// 被策略阻止（协议相对、`javascript:`、自定义 scheme、空引用）。
  blocked,
}

/// 离线资源判定的唯一入口。
abstract final class MarkdownResourcePolicy {
  /// Flutter 能直接解码的栅格类型；`data:image/svg+xml` 之类一律当作不支持。
  static const Set<String> _rasterDataTypes = {
    'image/png',
    'image/jpeg',
    'image/jpg',
    'image/pjpeg',
    'image/gif',
    'image/webp',
    'image/bmp',
    'image/x-ms-bmp',
    'image/x-icon',
    'image/vnd.microsoft.icon',
    'image/avif',
  };

  static final RegExp _dataUri = RegExp(
    r'^data:([^;,]*)((?:;[^,]*)*),(.*)$',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _scheme = RegExp(r'^([A-Za-z][A-Za-z0-9+.\-]*):');
  static final RegExp _windowsDrive = RegExp(r'^[A-Za-z]:[\\/]');
  static final RegExp _beforeQueryOrFragment = RegExp(r'[?#]');
  static final RegExp _control = RegExp(r'[\x00-\x1f\x7f]');
  static final RegExp _bareAmp = RegExp(
    r'&(?!(?:#[0-9]+|#x[0-9A-Fa-f]+|[A-Za-z][A-Za-z0-9]*);)',
  );

  /// 判定任意资源引用（图片 `src`、链接 `href`）的类别。
  ///
  /// 判定基于**百分号解码后**的形态：Markdown 会把目的地址重新编码
  /// （`\\nas\share\a.png` → `%5Cnas%5Cshare%5Ca.png`），不解码就看不出它是 UNC 共享。
  static MarkdownResourceKind classify(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return MarkdownResourceKind.empty;
    final lower = value.toLowerCase();
    if (lower.startsWith('data:')) {
      final match = _dataUri.firstMatch(value);
      if (match == null) return MarkdownResourceKind.unsupportedScheme;
      final media = match.group(1)!.trim().toLowerCase();
      // 只放行栅格图片；data:text/html、data:image/svg+xml 等保持阻止。
      return _rasterDataTypes.contains(media)
          ? MarkdownResourceKind.dataImage
          : MarkdownResourceKind.unsupportedScheme;
    }
    final probe = _decodePercent(value);
    // 浏览器会忽略 URL 中的制表符/换行；不能把拆开的 scheme 误当本地文件。
    if (_control.hasMatch(probe)) return MarkdownResourceKind.unsupportedScheme;
    final probeLower = probe.toLowerCase();
    // `//host/x` 与 UNC `\\host\share` 都是别人的机器，离线产品一律不碰。
    if (probe.replaceAll(r'\', '/').startsWith('//')) {
      return MarkdownResourceKind.protocolRelative;
    }
    // CommonMark 会把 `\\host\share` 的转义对压成一个反斜杠，此时剩下的
    // `\host\share` 既可能是无盘符本地根路径、也可能是被压扁的 UNC 共享，
    // 无法可靠区分：失败关闭（不自动加载、不导出为 file: 引用）。
    if (probe.startsWith(r'\')) return MarkdownResourceKind.protocolRelative;
    if (probeLower.startsWith('http://') || probeLower.startsWith('https://')) {
      return MarkdownResourceKind.remoteHttp;
    }
    // `C:\a\b.png` / `C:/a/b.png` 是 Windows 盘符，不是 scheme。
    if (_windowsDrive.hasMatch(probe)) return MarkdownResourceKind.localFile;
    final scheme = _scheme.firstMatch(probe);
    if (scheme != null) {
      if (scheme.group(1)!.toLowerCase() != 'file') {
        return MarkdownResourceKind.unsupportedScheme;
      }
      // `file://remote-host/share/x.png` 走网络文件系统，等同于远程引用。
      return _fileUriHostsNetwork(probe)
          ? MarkdownResourceKind.protocolRelative
          : MarkdownResourceKind.localFile;
    }
    return MarkdownResourceKind.localFile;
  }

  /// 尽力做一次百分号解码；不是合法编码时原样返回。
  static String _decodePercent(String value) {
    if (!value.contains('%')) return value;
    try {
      return Uri.decodeFull(value);
    } catch (_) {
      return value;
    }
  }

  /// `file://localhost/` 是本机别名；其它主机（含回环 IP 的 SMB）都不是本地文件 URI。
  static bool _fileUriHostsNetwork(String value) {
    final uri = Uri.tryParse(value.replaceAll(r'\', '/'));
    if (uri == null) return true;
    if (uri.host.isNotEmpty && uri.host.toLowerCase() != 'localhost') {
      return true;
    }
    if (uri.userInfo.isNotEmpty || uri.hasPort) return true;
    // file:////host/share 和 file:///%5C%5Chost/share 把 UNC 藏在 path 而非 host。
    return _decodePercent(uri.path).replaceAll(r'\', '/').startsWith('//');
  }

  /// 预览可以自动读取并解码的类别（本地文件、栅格 data 图片）。
  static bool isAutoLoadable(MarkdownResourceKind kind) =>
      kind == MarkdownResourceKind.dataImage ||
      kind == MarkdownResourceKind.localFile;

  /// 必须阻止自动加载的类别（远程、协议相对、自定义 scheme）。
  ///
  /// [MarkdownResourceKind.empty] 既不是可加载资源也不是远程引用。
  static bool isBlocked(MarkdownResourceKind kind) =>
      kind == MarkdownResourceKind.remoteHttp ||
      kind == MarkdownResourceKind.protocolRelative ||
      kind == MarkdownResourceKind.unsupportedScheme;

  /// 该地址能否安全地自动加载为图片。
  static bool canLoadImage(String src) => isAutoLoadable(classify(src));

  /// 该引用是否是远程/协议相对/自定义 scheme（需要阻止或至少不自动请求）。
  static bool isRemoteReference(String reference) =>
      isBlocked(classify(reference));

  /// 把本地图片地址解析成绝对路径；不可加载（远程/自定义 scheme/缺基准目录）时返回 null。
  ///
  /// 只做路径计算，不检查文件是否存在——是否存在由预览决定，保持本函数可纯测。
  static String? resolveLocalPath(String raw, String? baseDirectory) {
    if (classify(raw) != MarkdownResourceKind.localFile) return null;
    var value = raw.trim();
    // 先按原始字符串切掉查询串/锚点，避免把编码过的 `%23` 当锚点。
    final cut = value.indexOf(_beforeQueryOrFragment);
    if (cut >= 0) value = value.substring(0, cut);
    if (value.isEmpty) return null;
    if (value.toLowerCase().startsWith('file:')) {
      try {
        final uri = Uri.parse(value);
        // `file://localhost/C:/x` 的 host 会污染 Windows 路径（`\\localhost\C:\x`），
        // 先去掉回环主机再转路径。
        final normalized = uri.host.isEmpty ? uri : uri.replace(host: '');
        final isWindowsPath =
            normalized.path.startsWith('/') &&
            _windowsDrive.hasMatch(normalized.path.substring(1));
        value = isWindowsPath
            ? normalized.toFilePath(windows: true)
            : normalized.toFilePath();
      } catch (_) {
        return null;
      }
    } else {
      try {
        value = Uri.decodeFull(value);
      } catch (_) {
        // 不是合法的百分号编码：按原样当路径用。
      }
    }
    // 解码后必须重新判定：编码过的 UNC（%5C%5Chost）也是网络文件系统。
    if (classify(value) != MarkdownResourceKind.localFile) return null;
    if (value.isEmpty) return null;
    if (!_windowsDrive.hasMatch(value) && !p.isAbsolute(value)) {
      if (baseDirectory == null || baseDirectory.isEmpty) return null;
      if (classify(baseDirectory) != MarkdownResourceKind.localFile) {
        return null;
      }
      value = p.normalize(p.join(baseDirectory, value));
    }
    return classify(value) == MarkdownResourceKind.localFile ? value : null;
  }

  /// `data:image/*`（栅格）原样返回，供预览解码；其它返回 null。
  static String? dataImageUrl(String raw) =>
      classify(raw) == MarkdownResourceKind.dataImage ? raw.trim() : null;

  /// 导出 HTML 里允许保留的 `img src`。
  ///
  /// - `data:image/*` 原样保留（自包含，无网络）；
  /// - 本地文件解析成绝对 `file:` URI，导出件换目录也能显示；
  /// - 没有基准目录的相对路径保留原样（仍是本地引用，不发请求）；
  /// - 远程/协议相对/自定义 scheme 返回 null，由调用方换成可读占位文字。
  static String? exportImageSource(String raw, String? baseDirectory) {
    final kind = classify(raw);
    if (kind == MarkdownResourceKind.dataImage) return raw.trim();
    if (kind != MarkdownResourceKind.localFile) return null;
    final path = resolveLocalPath(raw, baseDirectory);
    if (path == null) {
      // 只有缺少基准目录的普通相对路径可以保留；失败的 file URI 不得重新发出。
      final value = _decodePercent(raw.trim());
      return (baseDirectory == null || baseDirectory.isEmpty) &&
              !_scheme.hasMatch(value) &&
              !p.isAbsolute(value)
          ? raw.trim()
          : null;
    }
    try {
      final uri = _windowsDrive.hasMatch(path)
          ? Uri.file(path, windows: true)
          : Uri.file(path);
      return uri.toString();
    } catch (_) {
      return null;
    }
  }

  /// 被阻止图片的可读占位文案（预览与导出共用，测试据此断言）。
  static String blockedImageLabel(String raw, {String? alt}) {
    final label = (alt ?? '').trim();
    final name = label.isEmpty ? '图片' : label;
    final source = raw.trim();
    if (source.isEmpty) return '$name（地址为空，已忽略）';
    return '$name（已阻止远程资源：$source）';
  }

  /// 导出 HTML 里是否保留这个链接（真正可点击的）。
  ///
  /// 严格离线：只有**本地**目标保留为可点击链接——页内锚点、相对/绝对本地路径、
  /// 本机 `file:` URI。远程 `http(s)`、协议相对、UNC/网络文件系统、`mailto:`/`tel:`
  /// 与其它自定义 scheme 都不生成 `<a href>`，由导出器降级成可复制的纯文字。
  static bool isExportableHref(String href) {
    final value = href.trim();
    if (value.isEmpty) return false;
    return classify(value) == MarkdownResourceKind.localFile;
  }

  /// 预览链接点击的去向；工作台据此决定是否交给系统浏览器。
  static MarkdownNavigationKind classifyNavigation(String href) {
    final value = href.trim();
    if (value.isEmpty) return MarkdownNavigationKind.blocked;
    if (value.startsWith('#')) return MarkdownNavigationKind.anchor;
    return switch (classify(value)) {
      MarkdownResourceKind.localFile => MarkdownNavigationKind.localPath,
      MarkdownResourceKind.remoteHttp => MarkdownNavigationKind.remoteHttp,
      _ => MarkdownNavigationKind.blocked,
    };
  }

  /// 转义 HTML 文本内容（`<`、`>`、裸 `&`）；已经编码过的实体不会被二次转义。
  static String escapeText(String value) => value
      .replaceAllMapped(_bareAmp, (_) => '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  /// 解码原始 HTML 属性一次。不要用于已经由 Markdown 规范化的 URL。
  static String decodeHtmlAttribute(String value) {
    if (!value.contains('&')) return value;
    return md.Document(
      encodeHtml: false,
      withDefaultInlineSyntaxes: false,
      inlineSyntaxes: [_HtmlEntitySyntax()],
    ).parseInline(value).map((node) => node.textContent).join();
  }

  /// 转义实际属性值，包括字面量 `&amp;`，防止浏览器再把文件名当实体解码。
  static String escapeAttribute(String value) =>
      const HtmlEscape(HtmlEscapeMode.attribute).convert(value);
}

/// 复用 Markdown 的实体表与单次解码，仅移除它在反引号后跳过实体的 Markdown 规则。
/// 这里处理的是 HTML 文本/属性，反引号是普通字符，不是代码分隔符。
final class _HtmlEntitySyntax extends md.InlineSyntax {
  _HtmlEntitySyntax()
    : super(
        md.DecodeHtmlSyntax().pattern.pattern,
        caseSensitive: false,
        startCharacter: 0x26,
      );

  final md.DecodeHtmlSyntax _decoder = md.DecodeHtmlSyntax();

  @override
  bool onMatch(md.InlineParser parser, Match match) =>
      _decoder.onMatch(parser, match);
}
