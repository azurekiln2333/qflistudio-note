import 'dart:convert';

final class CorpusCase {
  const CorpusCase(this.id, this.source, this.entry, this.admittedAssets);
  final String id;
  final String source;
  final String entry;
  final List<String> admittedAssets;
}

// Exact source strings from the reviewed p4 backend corpus, without filesystem IO.
const corpus = <CorpusCase>[
  CorpusCase('C01', '', 'diary/2026-12-03.md', []),
  CorpusCase(
    'C02',
    '---\ntitle: "a < b & c"\n---\n\n# 结论\n\n未保存的一段。\n',
    'drafts/unsaved.md',
    [],
  ),
  CorpusCase('C03', '---\ntitle: "  "\n---\n\n正文\n', 'notes/草稿.markdown', []),
  CorpusCase(
    'BOM01',
    '\uFEFF---\ntitle: "BOM 标题"\n---\n\n# BOM 正文\n',
    'bom.md',
    [],
  ),
  CorpusCase(
    'C04',
    '![图](<../shared/图 一.png>)\n\n'
        '![再](<../shared/图 一.png>)\n\n![缺](missing.png)\n',
    'notes/daily/a.md',
    ['notes/shared/unused.png', 'notes/shared/图 一.png'],
  ),
  CorpusCase(
    'C05',
    '<img src="img/ok.png" alt="本地" onerror="alert(1)">\n\n'
        '<img src="/data/user/0/private/raw.png" alt="原始">\n\n'
        '<img src="https://cdn.example.com/raw.png" alt="远程">\n\n'
        '<script>alert(1)</script>\n\n正文 <b>粗体</b> 与 <br> 换行\n',
    'raw.md',
    ['img/ok.png'],
  ),
  CorpusCase(
    'C06',
    r'''行内 $x^2$

$$
\sum x
$$

```mermaid
graph TD
  A-->B
```

`$x$`
''',
    'math.md',
    [],
  ),
  CorpusCase(
    'C07',
    '[TOC]\n\n# A\n\n# A\n\n# A-1\n\n# A-1-1\n\n# A\n',
    'anchors.md',
    [],
  ),
  CorpusCase(
    'C08',
    '[文档](../private/notes/a.md)\n\n[外部](https://example.com/x)\n\n'
        '[锚](#top)\n\n![图](https://cdn.example.com/a.png)\n\n'
        '![图](//cdn.example.com/b.png)\n\n![图](obsidian://open?vault=v)\n\n'
        '![图](data:text/html;base64,PHNjcmlwdD4=)\n',
    'blocked.md',
    [],
  ),
];

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

/// Literal assertions apply independently to direct and subprocess results.
void checkCorpus(
  CorpusCase fixture,
  Map<String, dynamic> metadata,
  List<int> htmlBytes,
) {
  final html = utf8.decode(htmlBytes);
  void has(String text) => require(html.contains(text), '${fixture.id}: missing $text');
  void lacks(String text) => require(!html.contains(text), '${fixture.id}: unexpected $text');
  void title(String text) => require(metadata['title'] == text, '${fixture.id}: title');
  void assets(List<Map<String, String>> expected) => require(
    jsonEncode(metadata['assets']) == jsonEncode(expected),
    '${fixture.id}: asset inventory',
  );
  void images(int count) => require(
    RegExp(r'<img\b').allMatches(html).length == count,
    '${fixture.id}: image count',
  );

  require(html.startsWith('<!DOCTYPE html>'), '${fixture.id}: document shell');
  require(metadata['schema'] == 1, '${fixture.id}: response schema');
  require(metadata['entry'] == fixture.entry, '${fixture.id}: returned entry');
  has('<article class="markdown-body">');
  lacks('color-scheme:dark');
  lacks('<script');
  switch (fixture.id) {
    case 'C01':
      title('2026-12-03');
      has('<title>2026-12-03</title>');
      lacks('<h1');
      has('<article class="markdown-body">\n\n</article>');
      images(0);
      assets([]);
      break;
    case 'C02':
      title('a < b & c');
      has('<title>a &lt; b &amp; c</title>');
      has('<h1 id="结论">结论</h1>');
      has('未保存的一段。');
      lacks('<title>a < b');
      lacks('a &amp;lt; b');
      lacks('title:');
      assets([]);
      break;
    case 'C03':
      title('草稿');
      has('<title>草稿</title>');
      has('正文');
      lacks('title:');
      assets([]);
      break;
    case 'BOM01':
      title('BOM 标题');
      has('<title>BOM 标题</title>');
      has('<h1 id="bom-正文">BOM 正文</h1>');
      lacks('title:');
      assets([]);
      break;
    case 'C04':
      title('a');
      const url = 'assets/notes/shared/%E5%9B%BE%20%E4%B8%80.png';
      require('src="$url"'.allMatches(html).length == 2, 'C04: image URLs');
      has('缺（快照中没有这个文件）');
      lacks('%2520');
      images(2);
      assets([{'path': 'notes/shared/图 一.png', 'url': url}]);
      break;
    case 'C05':
      title('raw');
      images(1);
      has('src="assets/img/ok.png"');
      has('alt="本地"');
      has('原始（快照外地址已忽略）');
      has('远程（已忽略远程或不支持的资源）');
      has('&lt;script&gt;alert(1)&lt;/script&gt;');
      has('<strong>粗体</strong>');
      has('<br />');
      lacks('onerror');
      lacks('/data/user/0');
      lacks('cdn.example.com');
      assets([{'path': 'img/ok.png', 'url': 'assets/img/ok.png'}]);
      break;
    case 'C06':
      title('math');
      const inline = '<span class="math math-inline">x^2</span>';
      const display = r'<div class="math math-display">\sum x</div>';
      require(inline.allMatches(html).length == 1, 'C06: inline math');
      require(display.allMatches(html).length == 1, 'C06: display math');
      has('<pre class="mermaid">graph TD');
      has('A--&gt;B');
      has(r'<code>$x$</code>');
      lacks('language-mermaid');
      lacks('katex');
      lacks('cdn.jsdelivr');
      assets([]);
      break;
    case 'C07':
      title('anchors');
      const ids = ['a', 'a-1', 'a-1-1', 'a-1-1-1', 'a-2'];
      final emitted = RegExp(r'<h1 id="([^"]+)">').allMatches(html)
          .map((match) => match.group(1)).toList(growable: false);
      final targets = RegExp(r'href="#([^"]+)"').allMatches(html)
          .map((match) => match.group(1)).toList(growable: false);
      require(jsonEncode(emitted) == jsonEncode(ids), 'C07: heading IDs');
      require(jsonEncode(targets) == jsonEncode(ids), 'C07: TOC targets');
      has('<nav class="toc">');
      has('<h1 id="a-1-1">A-1</h1>');
      has('<h1 id="a-1-1-1">A-1-1</h1>');
      assets([]);
      break;
    case 'C08':
      title('blocked');
      images(0);
      require(
        '图（已忽略远程或不支持的资源）'.allMatches(html).length == 4,
        'C08: blocked images',
      );
      has('文档');
      has('外部');
      has('<a href="#top">锚</a>');
      lacks('../private/notes/a.md');
      lacks('example.com');
      lacks('obsidian://');
      lacks('data:text/html');
      assets([]);
      break;
    default:
      throw StateError('unknown corpus case ${fixture.id}');
  }
}
