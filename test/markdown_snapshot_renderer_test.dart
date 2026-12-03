import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_resource_policy.dart';
import 'package:qfli_note/markdown/md_snapshot_renderer.dart';

/// 1x1 PNG，只用于断言地址保留，不需要解码。
const String pngDataUri =
    'data:image/png;base64,'
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmM'
    'IQAAAABJRU5ErkJggg==';

/// 测试专用的显式解析器：证明 Markdown 与原始 HTML 走同一个回调。
final class _CountingResolver implements MarkdownExportResourceResolver {
  final List<String> images = [];
  final List<String> links = [];

  @override
  MarkdownExportImage resolveImage(String src, String alt) {
    images.add(src);
    return const MarkdownExportImage.blocked('（占位）');
  }

  @override
  String? resolveLinkHref(String href) {
    links.add(href);
    return null;
  }

  @override
  String? linkFallbackText(String href) => null;
}

void main() {
  group('快照渲染：输入与标题', () {
    test('空文档渲染完整外壳，标题回落到入口文件名', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '',
        entry: 'diary/2026-12-03.md',
      );
      expect(result.title, '2026-12-03');
      expect(result.html, startsWith('<!DOCTYPE html>'));
      expect(result.html, contains('<title>2026-12-03</title>'));
      expect(result.html, contains('<article class="markdown-body">'));
      expect(result.entry, 'diary/2026-12-03.md');
      expect(result.assets, isEmpty);
      expect(result.bytes, utf8.encode(result.html));
    });

    test('未保存文本按原样渲染，frontmatter title 优先', () {
      const source = '---\ntitle: "会议纪要"\n---\n\n# 结论\n\n未保存的一段。\n';
      final result = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'draft.md',
      );
      expect(result.title, '会议纪要');
      expect(result.html, contains('<title>会议纪要</title>'));
      expect(result.html, contains('<h1 id="结论">结论</h1>'));
      expect(result.html, contains('未保存的一段。'));
    });

    test('空 frontmatter title 继续回落到入口文件名', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '---\ntitle: "  "\n---\n\n正文\n',
        entry: 'notes/草稿.markdown',
      );
      expect(result.title, '草稿');
      expect(result.html, contains('<title>草稿</title>'));
    });

    test('标题被转义，不能注入标记', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '---\ntitle: "a < b & c"\n---\n\n正文\n',
        entry: 'x.md',
      );
      expect(result.html, contains('<title>a &lt; b &amp; c</title>'));
      expect(result.html, isNot(contains('<title>a < b')));
    });

    test('契约固定浅色主题', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '# 标题\n',
        entry: 'x.md',
      );
      expect(MarkdownSnapshotRenderer.dark, isFalse);
      expect(result.html, isNot(contains('color-scheme:dark')));
      expect(result.html, contains('--fg:#1f2328'));
    });

    test('同一输入两次渲染得到相同字节', () {
      const source = '---\ntitle: t\n---\n\n# 一\n\n![图](img/a.png)\n';
      final first = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'note.md',
        admittedAssets: const ['img/a.png'],
      );
      final second = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'note.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(first.html, second.html);
      expect(first.bytes, second.bytes);
    });
  });

  group('快照渲染：入口与清单校验', () {
    test('接受 .md 与 .markdown，拒绝其它后缀', () {
      expect(MarkdownSnapshotRenderer.validateEntry('a.md'), 'a.md');
      expect(
        MarkdownSnapshotRenderer.validateEntry('dir/b.markdown'),
        'dir/b.markdown',
      );
      for (final entry in const ['a.txt', 'a.md.bak', 'a', 'a.MD', '.md']) {
        expect(
          () => MarkdownSnapshotRenderer.validateEntry(entry),
          throwsArgumentError,
          reason: entry,
        );
      }
    });

    test('拒绝绝对、盘符、冒号、反斜杠、控制字符与特殊段', () {
      for (final entry in const [
        '/abs/a.md',
        'C:/a.md',
        r'C:\a.md',
        r'dir\a.md',
        'a:b.md',
        'a\u0000.md',
        'a\u001f.md',
        'a\u007f.md',
        './a.md',
        'dir/./a.md',
        '../a.md',
        'dir//a.md',
        'dir/',
        '',
      ]) {
        expect(
          () => MarkdownSnapshotRenderer.validateEntry(entry),
          throwsArgumentError,
          reason: entry,
        );
      }
    });

    test('240 个 UTF-8 字节是上限', () {
      final ok = '${'a' * 237}.md';
      expect(utf8.encode(ok).length, 240);
      expect(MarkdownSnapshotRenderer.validateEntry(ok), ok);
      final tooLong = '${'a' * 238}.md';
      expect(utf8.encode(tooLong).length, 241);
      expect(
        () => MarkdownSnapshotRenderer.validateEntry(tooLong),
        throwsArgumentError,
      );
      // 多字节字符按字节计，不按字符计。
      final cjk = '${'笔' * 79}.md';
      expect(utf8.encode(cjk).length, 240);
      expect(MarkdownSnapshotRenderer.validateEntry(cjk), cjk);
    });

    test('64 个路径段是上限', () {
      final sixtyThree = List.filled(63, 'd').join('/');
      final ok = '$sixtyThree/x.md';
      expect(ok.split('/').length, 64);
      expect(MarkdownSnapshotRenderer.validateEntry(ok), ok);
      final tooDeep = 'd/$sixtyThree/x.md';
      expect(tooDeep.split('/').length, 65);
      expect(
        () => MarkdownSnapshotRenderer.validateEntry(tooDeep),
        throwsArgumentError,
      );
    });

    test('登记清单同样拒绝非规范路径', () {
      final okResult = MarkdownSnapshotRenderer.render(
        source: '正文',
        entry: 'a.md',
        admittedAssets: const ['img/图.png'],
      );
      expect(okResult.assets, isEmpty);
      for (final bad in const [
        '../x.png',
        '/x.png',
        r'a\b.png',
        'C:x.png',
        'img/./a.png',
        'img/../a.png',
        'img//a.png',
        'a\u0007.png',
      ]) {
        expect(
          () => MarkdownSnapshotRenderer.render(
            source: '正文',
            entry: 'a.md',
            admittedAssets: [bad],
          ),
          throwsArgumentError,
          reason: bad,
        );
      }
    });

    test('孤立 UTF-16 代理项在计字节前被拒绝', () {
      // 孤立高位、孤立低位与后接非低位的代理项都不能静默变成 U+FFFD。
      for (final bad in const [
        'a\uD800.md',
        'a\uDC00.md',
        '\uD800\uD800.md',
        '\uDC00\uD800.md',
        'dir/\uD800.md',
      ]) {
        expect(
          () => MarkdownSnapshotRenderer.validateEntry(bad),
          throwsArgumentError,
          reason: bad.codeUnits.toString(),
        );
      }
      // 资源清单同样拒绝。
      expect(
        () => MarkdownSnapshotRenderer.validatePath(
          'img/\uDC00.png',
          what: '资源',
        ),
        throwsArgumentError,
      );
    });

    test('合法的补充平面字符能通过并正确计字节', () {
      // U+1F600 占 4 个 UTF-8 字节、2 个 UTF-16 码元。
      const emoji = '\u{1F600}';
      expect(emoji.length, 2);
      expect(utf8.encode(emoji).length, 4);
      final entry = '${'a' * 233}$emoji.md';
      expect(utf8.encode(entry).length, 240);
      expect(MarkdownSnapshotRenderer.validateEntry(entry), entry);
      // 234 个 ASCII + 4 字节 emoji + .md = 241 > 240.
      expect(
        () => MarkdownSnapshotRenderer.validateEntry('${'a' * 234}$emoji.md'),
        throwsArgumentError,
      );
    });

    test('字面量百分号文件名可命中登记项，不被二次解码', () {
      // 快照里真实存在名为 `%00` 的字面量文件。
      final literal = MarkdownSnapshotRenderer.render(
        source: '![图](img/%2500.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/%00.png'],
      );
      expect(literal.assets.single.path, 'img/%00.png');
      expect(
        literal.html,
        contains('<img src="${MarkdownSnapshotRenderer.assetUrlFor('img/%00.png')}"'),
      );
      // 一次解码后的地址不能带控制字符，所以不是 `assets/img/%00.png` 原样。
      expect(
        MarkdownSnapshotRenderer.assetUrlFor('img/%00.png'),
        'assets/img/%2500.png',
      );

      final plain = MarkdownSnapshotRenderer.render(
        source: '![图](img/a%20b.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a b.png'],
      );
      expect(plain.assets.single.path, 'img/a b.png');
    });

    test('编码后的禁忌字符仍被拒绝', () {
      for (final src in const [
        'img/%00x.png', // 编码的 NUL
        'img/%0Ax.png', // 编码的换行
        'img/%7Fx.png', // 编码的 DEL
        'img/%0Dx.png', // 编码的回车
      ]) {
        final result = MarkdownSnapshotRenderer.render(
          source: '![图]($src)\n',
          entry: 'doc.md',
          admittedAssets: const ['img/x.png'],
        );
        expect(result.html, isNot(contains('<img')), reason: src);
        expect(result.assets, isEmpty, reason: src);
      }
    });
  });

  group('快照渲染：资源映射', () {
    test('保留字符的文件名按段解码一次，输出规范编码段', () {
      // 快照里真实存在的文件名包含 `?` `#` `&` `+` `%`。
      // `Uri.decodeFull` 与 `Uri.decodeComponent` 都会解码百分号转义。
      // 先按 `/` 分段可保留结构边界，再解码各段中的保留字符文件名。
      final cases = <(String ref, String admitted, String url)>[
        ('img/a%3Fb.png', 'img/a?b.png', 'assets/img/a%3Fb.png'),
        ('img/a%23b.png', 'img/a#b.png', 'assets/img/a%23b.png'),
        ('img/a%26b.png', 'img/a&b.png', 'assets/img/a%26b.png'),
        ('img/a%2Bb.png', 'img/a+b.png', 'assets/img/a%2Bb.png'),
        ('img/a%2525b.png', 'img/a%25b.png', 'assets/img/a%2525b.png'),
      ];
      for (final (ref, admitted, url) in cases) {
        final result = MarkdownSnapshotRenderer.render(
          source: '![图]($ref)\n',
          entry: 'doc.md',
          admittedAssets: [admitted],
        );
        expect(result.assets.single.path, admitted, reason: ref);
        expect(result.assets.single.url, url, reason: ref);
        expect(result.html, contains('<img src="$url"'), reason: ref);
      }
    });

    test('原始 HTML 的保留字符文件名同样只解码一次', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '<img src="img/a%3Fb.png" alt="原始">\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a?b.png'],
      );
      expect(result.assets.single.path, 'img/a?b.png');
      expect(result.html, contains('<img src="assets/img/a%3Fb.png"'));
    });

    test('原始 HTML 混合 Unicode 与百分号转义的文件名可映射', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '<img src="img/图%20一.png" alt="混合路径">\n',
        entry: 'doc.md',
        admittedAssets: const ['img/图 一.png'],
      );
      expect(result.assets.single.path, 'img/图 一.png');
      expect(
        result.html,
        contains('<img src="assets/img/%E5%9B%BE%20%E4%B8%80.png"'),
      );
    });

    test('原始 HTML 中非法转义与非法 UTF-8 都按不支持资源拒绝', () {
      for (final src in const [
        'img/a%.png', // 缺少十六进制数字
        'img/a%2.png', // 截断转义
        'img/%FF.png', // 非法 UTF-8 单字节
        'img/%C3%28.png', // 非法 UTF-8 序列
      ]) {
        final result = MarkdownSnapshotRenderer.render(
          source: '<img src="$src" alt="坏路径">\n',
          entry: 'doc.md',
          admittedAssets: const ['img/a.png'],
        );
        expect(result.html, isNot(contains('<img')), reason: src);
        expect(result.assets, isEmpty, reason: src);
        expect(
          result.html,
          contains(MarkdownSnapshotRenderer.outsideLabel(alt: '坏路径')),
          reason: src,
        );
      }
    });

    test('逐段解码不把编码分隔符与点段解析成结构', () {
      for (final src in const [
        'img/a%2Fb.png',
        'img/%2E%2E/a.png',
        'img/a%2F..%2Fb.png',
      ]) {
        final result = MarkdownSnapshotRenderer.render(
          source: '![图]($src)\n',
          entry: 'doc.md',
          admittedAssets: const ['img/a/b.png', 'img/a.png', 'a.png'],
        );
        expect(result.html, isNot(contains('<img')), reason: src);
        expect(result.assets, isEmpty, reason: src);
        expect(
          result.html,
          contains(MarkdownSnapshotRenderer.outsideLabel(alt: '图')),
          reason: src,
        );
      }
    });

    test('相对图片相对入口父目录解析成 assets/ 地址', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](pic.png)\n',
        entry: 'notes/a.md',
        admittedAssets: const ['notes/pic.png'],
      );
      expect(result.html, contains('<img src="assets/notes/pic.png"'));
      expect(result.assets.single.path, 'notes/pic.png');
      expect(result.assets.single.url, 'assets/notes/pic.png');
    });

    test('嵌套入口里的父目录引用仍可落在快照根内', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](../shared/pic.png)\n',
        entry: 'notes/daily/a.md',
        admittedAssets: const ['notes/shared/pic.png'],
      );
      expect(result.html, contains('<img src="assets/notes/shared/pic.png"'));
      expect(result.assets.single.path, 'notes/shared/pic.png');
    });

    test('字面量 ./ 与 a/./b 引用归一后命中登记项', () {
      final cases = <(String entry, String ref, String admitted)>[
        // 根目录入口：./pic.png 归一为 pic.png。
        ('doc.md', './pic.png', 'pic.png'),
        // 嵌套入口：./pic.png 相对入口父目录。
        ('notes/a.md', './pic.png', 'notes/pic.png'),
        // 引用中间的 . 段。
        ('doc.md', 'images/./pic.png', 'images/pic.png'),
        ('notes/a.md', 'images/./sub/pic.png', 'notes/images/sub/pic.png'),
        // 父目录回溯与 . 混用。
        ('notes/daily/a.md', '.././shared/pic.png', 'notes/shared/pic.png'),
      ];
      for (final (entry, ref, admitted) in cases) {
        final result = MarkdownSnapshotRenderer.render(
          source: '![图]($ref)\n',
          entry: entry,
          admittedAssets: [admitted],
        );
        expect(
          result.html,
          contains('<img src="${MarkdownSnapshotRenderer.assetUrlFor(admitted)}"'),
          reason: '$entry + $ref',
        );
        expect(result.assets.single.path, admitted, reason: '$entry + $ref');
      }
    });

    test('原始 HTML 的 ./ 与父目录引用也命中登记项', () {
      final rootResult = MarkdownSnapshotRenderer.render(
        source: '<img src="./pic.png" alt="根">\n',
        entry: 'doc.md',
        admittedAssets: const ['pic.png'],
      );
      expect(rootResult.html, contains('<img src="assets/pic.png"'));
      expect(rootResult.assets.single.path, 'pic.png');

      final nestedResult = MarkdownSnapshotRenderer.render(
        source: '<img src="images/./pic.png" alt="嵌">\n',
        entry: 'notes/a.md',
        admittedAssets: const ['notes/images/pic.png'],
      );
      expect(
        nestedResult.html,
        contains('<img src="assets/notes/images/pic.png"'),
      );
      expect(nestedResult.assets.single.path, 'notes/images/pic.png');

      final parentResult = MarkdownSnapshotRenderer.render(
        source: '<img src="../shared/./pic.png" alt="父">\n',
        entry: 'notes/a.md',
        admittedAssets: const ['shared/pic.png'],
      );
      expect(parentResult.html, contains('<img src="assets/shared/pic.png"'));
      expect(parentResult.assets.single.path, 'shared/pic.png');
    });

    test('字面量 . 归一后仍不能逃出快照根', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](./../secret.png)\n',
        entry: 'doc.md',
      );
      expect(result.html, isNot(contains('<img')));
      expect(result.assets, isEmpty);
      expect(
        result.html,
        contains(MarkdownSnapshotRenderer.outsideLabel(alt: '图')),
      );
    });

    test('根目录入口不做多余解析，回溯越界被拒绝', () {
      final inside = MarkdownSnapshotRenderer.render(
        source: '![图](img/a.png)\n',
        entry: 'a.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(inside.html, contains('<img src="assets/img/a.png"'));

      final outside = MarkdownSnapshotRenderer.render(
        source: '![图](../secret.png)\n',
        entry: 'a.md',
      );
      expect(outside.html, isNot(contains('<img')));
      expect(outside.assets, isEmpty);
      expect(outside.html, contains(MarkdownSnapshotRenderer.outsideLabel(alt: '图')));
    });

    test('Unicode 与空格按路径段单独编码，斜杠保持分隔', () {
      final expected = MarkdownSnapshotRenderer.assetUrlFor('img/图 一.png');
      expect(expected, 'assets/img/${Uri.encodeComponent('图 一.png')}');
      expect(expected.split('/').length, 3);
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](<img/图 一.png>)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/图 一.png'],
      );
      expect(result.html, contains('<img src="$expected"'));
      expect(result.assets.single.url, expected);
    });

    test('百分号编码的引用解码一次命中登记项', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](img/%E5%9B%BE.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/图.png'],
      );
      expect(
        result.html,
        contains('<img src="${MarkdownSnapshotRenderer.assetUrlFor('img/图.png')}"'),
      );
      expect(result.assets.single.path, 'img/图.png');
    });

    test('编码出来的点段、分隔符与越界一律拒绝', () {
      for (final src in const [
        'img/%2E%2E/x.png',
        '%2E%2E/x.png',
        '%2E/x.png',
        'img/%2E/x.png',
        'img%2F..%2F..%2Foutside.png',
        'img%5C..%5Cx.png',
        'img/%00x.png',
      ]) {
        final result = MarkdownSnapshotRenderer.render(
          source: '![图]($src)\n',
          entry: 'doc.md',
          admittedAssets: const ['img/x.png'],
        );
        expect(result.html, isNot(contains('<img')), reason: src);
        expect(result.assets, isEmpty, reason: src);
      }
    });

    test('查询串与锚点不参与路径解析', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](img/a.png?v=2#top)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(result.html, contains('<img src="assets/img/a.png"'));
    });

    test('同一资源重复引用只登记一次', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![一](img/a.png)\n\n![二](img/a.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(result.assets.length, 1);
      expect('assets/img/a.png'.allMatches(result.html).length, 2);
    });

    test('未登记的图片给缺失占位，登记录入的不给', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![甲](img/a.png)\n\n![乙](img/b.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(result.html, contains('<img src="assets/img/a.png"'));
      expect(result.html, contains(MarkdownSnapshotRenderer.missingLabel(alt: '乙')));
      expect(result.assets.single.path, 'img/a.png');
    });

    test('资源清单与产物字节不可修改', () {
      final result = MarkdownSnapshotRenderer.render(
        source: '![图](img/a.png)\n',
        entry: 'doc.md',
        admittedAssets: const ['img/a.png'],
      );
      expect(
        () => result.assets.add(
          const MarkdownSnapshotAssetUse(path: 'x', url: 'y'),
        ),
        throwsUnsupportedError,
      );
      expect(() => result.bytes.add(0), throwsUnsupportedError);
    });
  });

  group('快照渲染：引用拒绝与不泄露', () {
    test('远程、协议相对与自定义 scheme 换成占位文字', () {
      const source =
          '![图](https://cdn.example.com/a.png)\n\n'
          '![图](//cdn.example.com/b.png)\n\n'
          '![图](obsidian://open?vault=v)\n\n'
          '![图](data:text/html;base64,PHNjcmlwdD4=)\n';
      final result = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'doc.md',
      );
      expect(result.html, isNot(contains('<img src="https://')));
      expect(result.html, isNot(contains('<img src="//')));
      expect(result.html, isNot(contains('<img src="obsidian:')));
      expect(result.html, isNot(contains('<img src="data:text')));
      expect(
        MarkdownSnapshotRenderer.remoteLabel(
          alt: '图',
        ).allMatches(result.html).length,
        4,
      );
      // 占位不附带原始地址。
      expect(result.html, isNot(contains('cdn.example.com')));
      expect(result.html, isNot(contains('obsidian://open')));
    });

    test('绝对路径、file: 与盘符引用都不进入产物', () {
      const source =
          '![甲](/data/user/0/private/secret.png)\n\n'
          '![乙](file:///data/user/0/private/secret.png)\n\n'
          '![丙](C:/Users/me/secret.png)\n\n'
          '![丁](file://nas.local/share/secret.png)\n';
      final result = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'doc.md',
      );
      expect(result.html, isNot(contains('<img')));
      expect(result.html, isNot(contains('secret.png')));
      expect(result.html, isNot(contains('/data/user/0')));
      expect(result.html, isNot(contains('C:/Users/me')));
      expect(result.html, isNot(contains('nas.local')));
      expect(result.html, contains(MarkdownSnapshotRenderer.outsideLabel(alt: '甲')));
    });

    test('原始 HTML 图片走同一策略，不产生第二套清洗', () {
      const source =
          '<img src="/data/user/0/private/raw.png" alt="原始">\n\n'
          '<img src="https://cdn.example.com/raw.png" alt="远程">\n\n'
          '<img src="img/ok.png" alt="本地">\n\n'
          '<script>alert(1)</script>\n';
      final result = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'doc.md',
        admittedAssets: const ['img/ok.png'],
      );
      expect(result.html, isNot(contains('/data/user/0')));
      expect(result.html, isNot(contains('cdn.example.com')));
      expect(result.html, isNot(contains('<script')));
      expect(result.html, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(result.html, contains('<img src="assets/img/ok.png" alt="本地"'));
      expect(result.html, contains(MarkdownSnapshotRenderer.outsideLabel(alt: '原始')));
      expect(result.html, contains(MarkdownSnapshotRenderer.remoteLabel(alt: '远程')));
      expect(result.assets.single.path, 'img/ok.png');
    });

    test('原始 HTML 的 img 与 Markdown 图片共用一次解析回调', () {
      final resolver = _CountingResolver();
      MarkdownHtmlExporter.renderBody(
        '![一](a.png)\n\n<img src="b.png" alt="二">\n\n[链接](c.md)\n',
        resources: resolver,
      );
      expect(resolver.images, ['a.png', 'b.png']);
      expect(resolver.links, ['c.md']);
    });

    test('本地文档链接被阻断且不附加原始地址', () {
      const source =
          '[文档](../private/notes/a.md)\n\n'
          '[锚](#章节)\n\n'
          '[远程](https://example.com/x)\n';
      final result = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'doc.md',
      );
      expect(result.html, isNot(contains('../private/notes/a.md')));
      expect(result.html, isNot(contains('href="../private')));
      expect(result.html, isNot(contains('href="https://')));
      expect(result.html, isNot(contains('example.com')));
      // 安全的页内锚点保留；Markdown 会把非 ASCII 目标百分号编码。
      expect(
        result.html.contains('href="#%E7%AB%A0%E8%8A%82"') ||
            result.html.contains('href="#章节"'),
        isTrue,
      );
      expect(result.html, contains('文档'));
      expect(result.html, contains('锚'));
    });

    test('超长锚点被拒绝，普通锚点保留', () {
      final long = '#${'a' * (MarkdownSnapshotRenderer.maxFragmentLength + 2)}';
      final result = MarkdownSnapshotRenderer.render(
        source: '[长]($long)\n\n[短](#top)\n',
        entry: 'doc.md',
      );
      expect(result.html, isNot(contains('href="#aaaa')));
      expect(result.html, contains('href="#top"'));
      // 被拒的链接保留可读文字，不保留原始地址。
      expect(result.html, contains('长'));
      expect(result.html, contains('短'));
    });

    test('有界内联栅格图片保留，超限换成占位', () {
      final small = MarkdownSnapshotRenderer.render(
        source: '![小]($pngDataUri)\n',
        entry: 'doc.md',
      );
      expect(small.html, contains('<img src="$pngDataUri"'));
      expect(small.assets, isEmpty);

      final oversized = MarkdownSnapshotRenderer.render(
        source:
            '![大](data:image/png;base64,'
            '${'A' * MarkdownSnapshotRenderer.maxDataImageLength})\n',
        entry: 'doc.md',
      );
      expect(oversized.html, isNot(contains('<img')));
      expect(
        oversized.html,
        contains(MarkdownSnapshotRenderer.oversizedLabel(alt: '大')),
      );
    });
  });

  group('快照 TOC 扩展预算', () {
    test('128 项边界保持与普通导出逐字节一致', () {
      final source = <String>[
        ...List<String>.filled(8, '[TOC]'),
        ...List<String>.generate(16, (index) => '# Heading $index'),
      ].join('\n\n');
      final ordinary = MarkdownHtmlExporter.renderBody(source);
      final bounded = MarkdownHtmlExporter.renderBody(
        source,
        maxGeneratedTocEntries: 128,
      );
      final snapshot = MarkdownSnapshotRenderer.render(
        source: source,
        entry: 'toc.md',
        maxGeneratedTocEntries: 128,
      );
      expect(bounded, ordinary);
      expect(utf8.encode(bounded), utf8.encode(ordinary));
      final ordinaryDocument = MarkdownHtmlExporter.renderDocument(
        source,
        title: 'toc',
      );
      expect(snapshot.html, ordinaryDocument);
      expect(snapshot.bytes, utf8.encode(ordinaryDocument));
      expect(ordinary, contains('href="#heading-15"'));
    });

    test('超过 128 项时整份渲染在目录分配前拒绝', () {
      final source = <String>[
        ...List<String>.filled(8, '[TOC]'),
        ...List<String>.generate(17, (index) => '# Heading $index'),
      ].join('\n\n');
      expect(
        () => MarkdownHtmlExporter.renderBody(
          source,
          maxGeneratedTocEntries: 128,
        ),
        throwsArgumentError,
      );
      expect(
        () => MarkdownSnapshotRenderer.render(
          source: source,
          entry: 'toc.md',
          maxGeneratedTocEntries: 128,
        ),
        throwsArgumentError,
      );
    });

    test('普通导出默认不设生成项预算', () {
      final source = <String>[
        ...List<String>.filled(8, '[TOC]'),
        ...List<String>.generate(17, (index) => '# Heading $index'),
      ].join('\n\n');
      final body = MarkdownHtmlExporter.renderBody(source);
      expect('href="#heading-16"'.allMatches(body), hasLength(8));
    });
  });

  group('普通导出的行为不变', () {
    test('不传解析器时远程占位文案保持原样', () {
      final body = MarkdownHtmlExporter.renderBody(
        '![远程](https://cdn.example.com/a.png)\n\n'
        '![内联]($pngDataUri)\n',
      );
      expect(body, isNot(contains('<img src="https://')));
      expect(
        body,
        contains(
          MarkdownResourcePolicy.blockedImageLabel(
            'https://cdn.example.com/a.png',
            alt: '远程',
          ),
        ),
      );
      expect(body, contains('已阻止远程资源：https://cdn.example.com/a.png'));
      expect(body, contains('<img src="data:image/png;base64,'));
    });

    test('不传解析器时本地相对图片与链接保持既有行为', () {
      final body = MarkdownHtmlExporter.renderBody(
        '[本地](notes/a.md)\n\n![图](pic.png)\n',
      );
      expect(body, contains('<a href="notes/a.md">本地</a>'));
      expect(body, contains('<img src="pic.png"'));
    });

    test('不传解析器时远程链接仍附可复制的原地址', () {
      final body = MarkdownHtmlExporter.renderBody(
        '[远程](https://example.com/x)\n',
      );
      expect(body, isNot(contains('href="https://')));
      expect(body, contains('远程 (https://example.com/x)'));
    });

    test('renderDocument 的标题、样式与外壳不变', () {
      final html = MarkdownHtmlExporter.renderDocument(
        '---\ntitle: 导出标题\n---\n\n# 一\n',
        title: '传入标题',
      );
      expect(html, contains('<title>导出标题</title>'));
      expect(html, contains('<meta name="referrer" content="no-referrer">'));
      expect(html, contains('<h1 id="一">'));
      expect(html, isNot(contains('color-scheme:dark')));
    });

    test('默认导出仍拒绝源码里的活动 HTML', () {
      const source =
          '<script>alert(1)</script>\n\n'
          '<div onclick="alert(1)">可点</div>\n\n'
          '<iframe src="https://example.com"></iframe>\n';
      final body = MarkdownHtmlExporter.renderBody(source);
      expect(body, isNot(contains('<script')));
      expect(body, isNot(contains('<iframe')));
      expect(body, isNot(contains('<div')));
      expect(body, contains('&lt;div onclick="alert(1)"&gt;可点&lt;/div&gt;'));
    });
  });
}
