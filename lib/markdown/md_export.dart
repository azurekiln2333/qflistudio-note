import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

import 'md_analysis.dart';
import 'md_resource_policy.dart';
import 'md_syntax.dart';

/// 图片在导出件里的最终形态：可用的地址，或替换用的可读文字。
final class MarkdownExportImage {
  /// 保留这张图片，[src] 是写进 HTML 的地址。
  const MarkdownExportImage.allowed(String this.src) : placeholder = null;

  /// 不显示这张图片，[placeholder] 是替换的可读文字。
  const MarkdownExportImage.blocked(String this.placeholder) : src = null;

  final String? src;
  final String? placeholder;

  bool get isAllowed => src != null;

  /// 可用于 HTML 的地址；只有 [isAllowed] 为真时才非空。
  String get source => src ?? '';

  /// 替换文字；只有 [isAllowed] 为假时才非空。
  String get label => placeholder ?? '';
}

/// 导出会话级资源解析器。
///
/// 普通导出不传这个接口，`renderBody` / `renderDocument` 保持既有离线策略：
/// 图片走 [MarkdownResourcePolicy.exportImageSource]，链接走
/// [MarkdownResourcePolicy.isExportableHref]。
/// 跨进程预览（`md_snapshot_renderer.dart`）传入只看快照的实现。
/// 实现方不得发请求，只做纯字符串与路径判定。
abstract interface class MarkdownExportResourceResolver {
  /// 图片：返回保留的地址或占位文字。
  MarkdownExportImage resolveImage(String src, String alt);

  /// 链接：返回要写进 `href` 的地址，null 或空串降级为纯文字。
  String? resolveLinkHref(String href);

  /// 链接降级为纯文字时附加的地址文字，null 表示不附加。
  ///
  /// 普通导出不传解析器，由 `_sanitize` 直接使用原地址，方便复制。
  /// 跨进程预览必须返回 null，否则会把调用方的私有绝对路径带进产物。
  String? linkFallbackText(String href);
}

/// 预览与导出共用的标题信息。
class HeadingAnchor {
  const HeadingAnchor({
    required this.level,
    required this.title,
    required this.id,
  });

  final int level;
  final String title;
  final String id;
}

/// 给顶层标题分配唯一锚点（保留中文等非 ASCII 字符）。
///
/// `package:markdown` 自带的 id 会把中文全部剥掉，所以这里统一改写成
/// [MarkdownAnalysis.slugify] 的结果，预览跳转、导出 HTML、文内 `#锚点` 三处一致。
List<HeadingAnchor> assignHeadingIds(
  List<md.Node> nodes, {
  bool encodedHtml = false,
}) {
  final used = <String>{};
  final nextSuffix = <String, int>{};
  final result = <HeadingAnchor>[];
  for (final node in nodes) {
    if (node is! md.Element) continue;
    final match = RegExp(r'^h([1-6])$').firstMatch(node.tag);
    if (match == null) continue;
    final title = (encodedHtml
            ? MarkdownResourcePolicy.decodeHtmlAttribute(node.textContent)
            : node.textContent)
        .trim();
    final slug = MarkdownAnalysis.slugify(title);
    final base = slug.isEmpty ? 'section' : slug;
    var suffix = nextSuffix[base] ?? 0;
    var id = suffix == 0 ? base : '$base-$suffix';
    while (!used.add(id)) {
      suffix++;
      id = '$base-$suffix';
    }
    nextSuffix[base] = suffix + 1;
    node.generatedId = null;
    node.attributes['id'] = id;
    result.add(
      HeadingAnchor(level: int.parse(match.group(1)!), title: title, id: id),
    );
  }
  return result;
}

/// `[TOC]` / `[toc]` 独占一段时展开成目录（Typora 语法）。
bool isTocParagraph(md.Node node) =>
    node is md.Element &&
    node.tag == 'p' &&
    RegExp(r'^\[(toc|TOC)\]$').hasMatch(node.textContent.trim());

/// 独立 HTML 导出。
///
/// 离线契约（见 `.trellis/spec/frontend/offline-note-contract.md`）：
/// - 只有内联 `<style>`，没有 CDN、`<script>`、外链样式、字体或图片；
/// - 公式与 Mermaid 保留为**可读源码**，不引入 KaTeX / mermaid.js；
/// - 源码里的原始 HTML 只保留无害行内格式，其余变成可见文字（绝不产出活动标记）；
/// - 图片只保留本地文件与栅格 `data:`，远程/协议相对/自定义 scheme 换成占位文字；
/// - 只有本地目标（锚点/本地文档）生成 `<a href>`，远程链接降级为可复制的纯文字。
abstract final class MarkdownHtmlExporter {
  /// 渲染正文片段（不含 `<html>` 外壳）。
  ///
  /// [baseDirectory] 是文档所在目录：相对本地图片会被解析成绝对 `file:` URI，
  /// 导出的 HTML 换目录打开也不会丢图；为 null 时保留相对路径（仍是本地引用）。
  ///
  /// [resources] 是可选显式资源解析器。传入后图片地址与链接目标只由它决定，
  /// 普通导出不传，行为与此前完全一致。
  /// [maxGeneratedTocEntries] 限制顶层目录生成的总链接数。
  /// null 表示不限。
  /// 超限时在创建目录节点前抛出 [ArgumentError]，不截断目录。
  static String renderBody(
    String source, {
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
    int? maxGeneratedTocEntries,
  }) {
    if (maxGeneratedTocEntries != null && maxGeneratedTocEntries < 0) {
      throw ArgumentError.value(
        maxGeneratedTocEntries,
        'maxGeneratedTocEntries',
        'TOC 项上限不能小于零',
      );
    }
    final body = MarkdownAnalysis.body(source);
    final nodes = MarkdownParser.parse(body, forHtml: true);
    final headings = assignHeadingIds(nodes, encodedHtml: true);
    if (maxGeneratedTocEntries != null && headings.isNotEmpty) {
      final tocMarkers = nodes.where(isTocParagraph).length;
      if (tocMarkers > maxGeneratedTocEntries ~/ headings.length) {
        throw ArgumentError.value(
          maxGeneratedTocEntries,
          'maxGeneratedTocEntries',
          '生成的 TOC 项超过上限',
        );
      }
    }
    final out = <md.Node>[];
    for (final node in nodes) {
      if (isTocParagraph(node)) {
        out.addAll(_tocNodes(headings));
      } else {
        out.add(node);
      }
    }
    var html = md.HtmlRenderer().render(
      _sanitize(out, baseDirectory, resources),
    );
    // ```mermaid 代码块保留源码，仅换个容器类名；没有脚本，浏览器里就是可读文本。
    html = html.replaceAllMapped(
      RegExp(r'<pre><code class="language-mermaid">([\s\S]*?)</code></pre>'),
      (m) => '<pre class="mermaid">${m.group(1)}</pre>',
    );
    // 任务列表复选框在导出件里只读。
    html = html.replaceAll(
      '<input type="checkbox"',
      '<input type="checkbox" disabled',
    );
    return html;
  }

  static List<md.Node> _tocNodes(List<HeadingAnchor> headings) {
    if (headings.isEmpty) return const [];
    final list = md.Element('ul', []);
    final nav = md.Element('nav', [list])..attributes['class'] = 'toc';
    for (final h in headings) {
      final link = md.Element('a', [
        md.Text(const HtmlEscape(HtmlEscapeMode.element).convert(h.title)),
      ])..attributes['href'] = '#${Uri.encodeComponent(h.id)}';
      list.children!.add(
        md.Element('li', [link])..attributes['class'] = 'toc-h${h.level}',
      );
    }
    return [nav];
  }

  /// 完整的独立 HTML 文档：内联样式，可直接用浏览器打开或打印成 PDF。
  static String renderDocument(
    String source, {
    required String title,
    bool dark = false,
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
    int? maxGeneratedTocEntries,
  }) {
    final fm = MarkdownAnalysis.frontMatter(source);
    final docTitle = fm?.entries['title']?.trim().isNotEmpty == true
        ? fm!.entries['title']!
        : title;
    final body = renderBody(
      source,
      baseDirectory: baseDirectory,
      resources: resources,
      maxGeneratedTocEntries: maxGeneratedTocEntries,
    );
    final escapedTitle = const HtmlEscape().convert(docTitle);
    final buffer = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="zh-CN">')
      ..writeln('<head>')
      ..writeln('<meta charset="utf-8">')
      ..writeln(
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
      )
      // 离线件不向任何来源泄露 referrer，也不做 DNS 预取。
      ..writeln('<meta name="referrer" content="no-referrer">')
      ..writeln('<meta name="generator" content="QFLINote">')
      ..writeln('<title>$escapedTitle</title>')
      ..writeln('<style>${dark ? _darkCss : ''}$_css</style>')
      ..writeln('</head>')
      ..writeln('<body>')
      ..writeln('<article class="markdown-body">')
      ..writeln(body)
      ..writeln('</article>')
      ..writeln('</body>')
      ..writeln('</html>');
    return buffer.toString();
  }

  // ------------------------------------------------------------- sanitizing

  /// 这些标签一旦出现就必须整个丢弃（活动内容或会发起请求）。
  static const Set<String> _droppedTags = {
    'script',
    'style',
    'iframe',
    'object',
    'embed',
    'applet',
    'frame',
    'frameset',
    'form',
    'button',
    'select',
    'textarea',
    'link',
    'meta',
    'base',
    'template',
    'noscript',
    'svg',
    'math',
    'canvas',
    'video',
    'audio',
    'source',
    'track',
    'portal',
    'dialog',
  };

  /// 源码里的原始 HTML 允许保留的无害行内格式标签。
  static const Map<String, String> _inertTags = {
    'b': 'strong',
    'strong': 'strong',
    'i': 'em',
    'em': 'em',
    'u': 'u',
    'ins': 'u',
    's': 'del',
    'del': 'del',
    'strike': 'del',
    'code': 'code',
    'kbd': 'kbd',
    'samp': 'samp',
    'var': 'var',
    'mark': 'mark',
    'small': 'small',
    'sub': 'sub',
    'sup': 'sup',
    'h1': 'strong',
    'h2': 'strong',
    'h3': 'strong',
  };

  static final RegExp _rawTag = RegExp(
    r'<!--[\s\S]*?-->|<(/?)([A-Za-z][A-Za-z0-9-]*)((?:\s+[^<>]*?)?)\s*/?>',
  );
  static final RegExp _htmlAttr = RegExp(
    r'''([A-Za-z_:][-A-Za-z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
  );

  /// 允许保留的内联样式：只允许颜色/尺寸类声明，禁止 `url(`、`expression(`、`@import`。
  static final RegExp _safeStyle = RegExp(r'^[#a-zA-Z0-9%.,;:()\s\-/]*$');

  /// 深度清洗 AST，返回可以安全渲染的新节点列表（不修改入参）。
  static List<md.Node> _sanitize(
    List<md.Node> nodes,
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
  ) {
    final out = <md.Node>[];
    for (final node in nodes) {
      if (node is md.Text) {
        out.addAll(_sanitizeText(node.text, baseDirectory, resources));
        continue;
      }
      if (node is! md.Element) continue;
      final tag = node.tag.toLowerCase();
      if (_droppedTags.contains(tag)) continue;
      if (tag == 'img') {
        final src = node.attributes['src'] ?? '';
        final alt = node.attributes['alt'] ?? '';
        final image = _resolveImage(src, alt, baseDirectory, resources);
        if (!image.isAllowed) {
          out.add(md.Text(MarkdownResourcePolicy.escapeText(image.label)));
          continue;
        }
        out.add(
          _image(
            image.source,
            MarkdownResourcePolicy.decodeHtmlAttribute(alt),
            {
              ...node.attributes,
              if (node.attributes['title'] case final title?)
                'title': MarkdownResourcePolicy.decodeHtmlAttribute(title),
            },
          ),
        );
        continue;
      }
      if (tag == 'a') {
        final href = node.attributes['href'] ?? '';
        final children = _sanitize(
          node.children ?? const [],
          baseDirectory,
          resources,
        );
        final target = resources == null
            ? href
            : resources.resolveLinkHref(href);
        if (target == null ||
            !MarkdownResourcePolicy.isExportableHref(target)) {
          // 严格离线：远程/自定义 scheme 不生成可点击链接，只留可复制纯文字。
          out.addAll(children);
          final fallback = resources == null
              ? href.trim()
              : resources.linkFallbackText(href);
          if (fallback != null &&
              fallback.isNotEmpty &&
              fallback != node.textContent.trim()) {
            out.add(
              md.Text(MarkdownResourcePolicy.escapeText(' ($fallback)')),
            );
          }
          continue;
        }
        final link = md.Element('a', children);
        link.attributes['href'] = MarkdownResourcePolicy.escapeAttribute(target);
        final cls = node.attributes['class'];
        if (cls != null && cls.isNotEmpty) {
          link.attributes['class'] = MarkdownResourcePolicy.escapeAttribute(
            cls,
          );
        }
        final title = node.attributes['title'];
        if (title != null && title.isNotEmpty) {
          link.attributes['title'] = MarkdownResourcePolicy.escapeAttribute(
            MarkdownResourcePolicy.decodeHtmlAttribute(title),
          );
        }
        out.add(link);
        continue;
      }
      out.add(_element(node, baseDirectory, resources));
    }
    return out;
  }

  /// 会话级解析器存在时完全交由它决定；否则回到既有离线策略。
  static MarkdownExportImage _resolveImage(
    String src,
    String alt,
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
  ) {
    if (resources != null) return resources.resolveImage(src, alt);
    final source = MarkdownResourcePolicy.exportImageSource(
      src,
      baseDirectory,
    );
    if (source == null) {
      return MarkdownExportImage.blocked(
        MarkdownResourcePolicy.blockedImageLabel(src, alt: alt),
      );
    }
    return MarkdownExportImage.allowed(source);
  }

  static md.Element _image(String src, String alt, Map<String, String> source) {
    final image = md.Element.empty('img');
    image.attributes['src'] = MarkdownResourcePolicy.escapeAttribute(src);
    if (alt.isNotEmpty) {
      image.attributes['alt'] = MarkdownResourcePolicy.escapeAttribute(alt);
    }
    for (final key in const ['title', 'width', 'height']) {
      final value = source[key];
      if (value != null && value.isNotEmpty) {
        image.attributes[key] = MarkdownResourcePolicy.escapeAttribute(value);
      }
    }
    return image;
  }

  /// 通用元素：只保留非活动属性，属性值统一转义。
  static md.Element _element(
    md.Element node,
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
  ) {
    final children = node.children;
    final copy = children == null
        ? md.Element.empty(node.tag)
        : md.Element(node.tag, _sanitize(children, baseDirectory, resources));
    node.attributes.forEach((key, value) {
      final name = key.toLowerCase();
      if (name.startsWith('on')) return; // 事件处理器
      if (name == 'href' ||
          name == 'src' ||
          name == 'srcset' ||
          name == 'poster' ||
          name == 'background' ||
          name == 'formaction' ||
          name == 'xlink:href') {
        return; // 资源/导航属性只在上面的 img/a 分支里产出
      }
      if (name == 'style' && !_safeStyle.hasMatch(value)) return;
      if (name == 'style' &&
          RegExp(
            r'url\(|expression\(|import',
            caseSensitive: false,
          ).hasMatch(value)) {
        return;
      }
      copy.attributes[name] = MarkdownResourcePolicy.escapeAttribute(value);
    });
    return copy;
  }

  /// 原始 HTML 在 `encodeHtml: true` 下本应被转义，但 `InlineHtmlSyntax` 会原样透传，
  /// 所以这里再按白名单重建：允许的行内格式变成真元素，其余一律变成可见文字。
  static List<md.Node> _sanitizeText(
    String text,
    String? baseDirectory,
    MarkdownExportResourceResolver? resources,
  ) {
    if (!text.contains('<')) return [md.Text(text)];
    final root = <md.Node>[];
    final open = <(String tag, List<md.Node> parent)>[];
    var stack = root;

    void write(String value) {
      if (value.isEmpty) return;
      stack.add(md.Text(MarkdownResourcePolicy.escapeText(value)));
    }

    var cursor = 0;
    for (final match in _rawTag.allMatches(text)) {
      write(text.substring(cursor, match.start));
      cursor = match.end;
      final name = match.group(2)?.toLowerCase();
      if (name == null) continue; // 注释直接丢弃
      final closing = match.group(1) == '/';
      final selfClosing = match.group(0)!.trimRight().endsWith('/>');
      if (closing) {
        final mapped = _inertTags[name];
        if (mapped != null && open.isNotEmpty && open.last.$1 == mapped) {
          stack = open.removeLast().$2;
        } else {
          // 不认识的结束标签也保留为可见文字，避免开/闭标签一半被吃掉的怪样子。
          write(match.group(0)!);
        }
        continue;
      }
      if (name == 'br') {
        stack.add(md.Element.empty('br'));
        continue;
      }
      if (name == 'hr') {
        stack.add(md.Element.empty('hr'));
        continue;
      }
      if (name == 'img') {
        final attrs = _attributes(match.group(3) ?? '');
        final src = attrs['src'] ?? '';
        final alt = attrs['alt'] ?? '';
        final image = _resolveImage(src, alt, baseDirectory, resources);
        if (image.isAllowed) {
          stack.add(_image(image.source, alt, attrs));
        } else {
          write(image.label);
        }
        continue;
      }
      final mapped = _inertTags[name];
      if (mapped != null && !selfClosing) {
        final element = md.Element(mapped, []);
        stack.add(element);
        open.add((mapped, stack));
        stack = element.children!;
        continue;
      }
      // 未识别的标签保留为可见文字（例如 <span onclick=…>），绝不产出活动标记。
      write(match.group(0)!);
    }
    write(text.substring(cursor));
    return root;
  }

  static Map<String, String> _attributes(String source) => {
    for (final m in _htmlAttr.allMatches(source))
      m.group(1)!.toLowerCase(): MarkdownResourcePolicy.decodeHtmlAttribute(
        m.group(2) ?? m.group(3) ?? m.group(4) ?? '',
      ),
  };

  // ------------------------------------------------------------------- style

  static const String _darkCss =
      ':root{color-scheme:dark;--fg:#e6edf3;--muted:#8d96a0;--bg:#0d1117;'
      '--border:#30363d;--code:#161b22;--link:#4493f8;--mark:#bb800926;}';

  static const String _css = '''
:root{--fg:#1f2328;--muted:#59636e;--bg:#fff;--border:#d1d9e0;--code:#f6f8fa;--link:#0969da;--mark:#fff8c5}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.7 -apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei","HarmonyOS Sans SC",sans-serif}
.markdown-body{max-width:860px;margin:0 auto;padding:40px 24px 80px;word-wrap:break-word}
h1,h2,h3,h4,h5,h6{margin:1.5em 0 .6em;line-height:1.3;font-weight:600}
h1,h2{padding-bottom:.3em;border-bottom:1px solid var(--border)}
h1{font-size:2em}h2{font-size:1.5em}h3{font-size:1.25em}h4{font-size:1em}h5{font-size:.875em}h6{font-size:.85em;color:var(--muted)}
p,ul,ol,blockquote,pre,table{margin:0 0 1em}
a{color:var(--link);text-decoration:none}a:hover{text-decoration:underline}
code{font-family:ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace;font-size:.875em;background:var(--code);padding:.2em .4em;border-radius:6px}
pre{background:var(--code);padding:16px;border-radius:8px;overflow:auto;line-height:1.45}
pre code{background:none;padding:0;font-size:.875em}
blockquote{margin-left:0;padding:0 1em;color:var(--muted);border-left:.25em solid var(--border)}
table{border-collapse:collapse;display:block;overflow:auto;max-width:100%}
th,td{border:1px solid var(--border);padding:6px 13px}
th{background:var(--code);font-weight:600}
img{max-width:100%}
hr{height:.25em;border:0;background:var(--border);margin:24px 0}
mark{background:var(--mark);color:inherit;padding:0 .15em;border-radius:3px}
li.task-list-item{list-style:none}
ul.contains-task-list{padding-left:1.2em}
li.task-list-item input{margin:0 .4em 0 -1.2em;vertical-align:middle}
.footnotes{font-size:.875em;color:var(--muted);border-top:1px solid var(--border);margin-top:2em;padding-top:1em}
.math-display{display:block;text-align:center;margin:1em 0;overflow:auto;font-family:"Latin Modern Math","Cambria Math",serif;font-style:italic;color:var(--muted)}
.math{font-family:"Latin Modern Math","Cambria Math",serif;font-style:italic}
/* 公式与 Mermaid 在离线件里保持可读源码，不加载任何外部渲染器 */
pre.mermaid{font-family:ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace;white-space:pre;color:var(--muted)}
.markdown-alert{padding:.5em 1em;margin-bottom:1em;border-left:.25em solid var(--border)}
.markdown-alert-title{font-weight:600;margin-bottom:.25em}
.markdown-alert-note{border-color:#0969da}.markdown-alert-tip{border-color:#1a7f37}
.markdown-alert-important{border-color:#8250df}.markdown-alert-warning{border-color:#9a6700}
.markdown-alert-caution{border-color:#d1242f}
.toc{border:1px solid var(--border);border-radius:8px;padding:12px 20px;margin-bottom:1.5em}
.toc ul{list-style:none;padding:0;margin:0}
.toc-h2{padding-left:1em}.toc-h3{padding-left:2em}.toc-h4{padding-left:3em}.toc-h5,.toc-h6{padding-left:4em}
@media print{.markdown-body{max-width:none;padding:0}a{color:inherit}pre,blockquote,table,img{page-break-inside:avoid}}
''';
}
