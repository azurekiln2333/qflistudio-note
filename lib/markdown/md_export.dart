import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

import 'md_analysis.dart';
import 'md_resource_policy.dart';
import 'md_syntax.dart';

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
  static String renderBody(String source, {String? baseDirectory}) {
    final body = MarkdownAnalysis.body(source);
    final nodes = MarkdownParser.parse(body, forHtml: true);
    final headings = assignHeadingIds(nodes, encodedHtml: true);
    final out = <md.Node>[];
    for (final node in nodes) {
      if (isTocParagraph(node)) {
        out.addAll(_tocNodes(headings));
      } else {
        out.add(node);
      }
    }
    var html = md.HtmlRenderer().render(_sanitize(out, baseDirectory));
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
  }) {
    final fm = MarkdownAnalysis.frontMatter(source);
    final docTitle = fm?.entries['title']?.trim().isNotEmpty == true
        ? fm!.entries['title']!
        : title;
    final body = renderBody(source, baseDirectory: baseDirectory);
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
  static List<md.Node> _sanitize(List<md.Node> nodes, String? baseDirectory) {
    final out = <md.Node>[];
    for (final node in nodes) {
      if (node is md.Text) {
        out.addAll(_sanitizeText(node.text, baseDirectory));
        continue;
      }
      if (node is! md.Element) continue;
      final tag = node.tag.toLowerCase();
      if (_droppedTags.contains(tag)) continue;
      if (tag == 'img') {
        final src = node.attributes['src'] ?? '';
        final alt = node.attributes['alt'] ?? '';
        final source = MarkdownResourcePolicy.exportImageSource(
          src,
          baseDirectory,
        );
        if (source == null) {
          out.add(
            md.Text(
              MarkdownResourcePolicy.escapeText(
                MarkdownResourcePolicy.blockedImageLabel(src, alt: alt),
              ),
            ),
          );
          continue;
        }
        out.add(
          _image(source, MarkdownResourcePolicy.decodeHtmlAttribute(alt), {
            ...node.attributes,
            if (node.attributes['title'] case final title?)
              'title': MarkdownResourcePolicy.decodeHtmlAttribute(title),
          }),
        );
        continue;
      }
      if (tag == 'a') {
        final href = node.attributes['href'] ?? '';
        final children = _sanitize(node.children ?? const [], baseDirectory);
        if (!MarkdownResourcePolicy.isExportableHref(href)) {
          // 严格离线：远程/自定义 scheme 不生成可点击链接，只留可复制纯文字。
          out.addAll(children);
          final target = href.trim();
          if (target.isNotEmpty && target != node.textContent.trim()) {
            out.add(md.Text(MarkdownResourcePolicy.escapeText(' ($target)')));
          }
          continue;
        }
        final link = md.Element('a', children);
        link.attributes['href'] = MarkdownResourcePolicy.escapeAttribute(href);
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
      out.add(_element(node, baseDirectory));
    }
    return out;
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
  static md.Element _element(md.Element node, String? baseDirectory) {
    final children = node.children;
    final copy = children == null
        ? md.Element.empty(node.tag)
        : md.Element(node.tag, _sanitize(children, baseDirectory));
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
  static List<md.Node> _sanitizeText(String text, String? baseDirectory) {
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
        final source = MarkdownResourcePolicy.exportImageSource(
          src,
          baseDirectory,
        );
        if (source == null) {
          write(MarkdownResourcePolicy.blockedImageLabel(src, alt: alt));
        } else {
          stack.add(_image(source, alt, attrs));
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
