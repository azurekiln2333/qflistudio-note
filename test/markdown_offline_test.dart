import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:qfli_note/markdown/md_export.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/markdown/md_resource_policy.dart';
import 'package:qfli_note/workspace/cheat_sheet.dart';

/// 1x1 透明 PNG，用来做「本地图片真的能加载」的正向用例。
final List<int> _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=',
);
final String _pngDataUri = 'data:image/png;base64,${base64Encode(_pngBytes)}';

final String _base = p.separator == '\\' ? r'C:\notes' : '/notes';

Widget _host(Widget child) => MediaQuery(
  data: const MediaQueryData(size: Size(1000, 2000)),
  child: MaterialApp(home: Scaffold(body: child)),
);

/// 渲染预览并返回树里出现的所有图片 provider（用来断言「没有任何网络图片」）。
Future<List<ImageProvider>> _pumpPreview(
  WidgetTester tester,
  String source, {
  String? baseDirectory,
}) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _host(MarkdownPreview(source: source, baseDirectory: baseDirectory)),
  );
  await tester.pump();
  expect(tester.takeException(), isNull);
  return tester
      .widgetList<Image>(find.byType(Image))
      .map((w) => w.image)
      .toList();
}

void main() {
  group('资源策略分类', () {
    test('本地路径（相对/绝对/盘符/本机 file URI）可自动加载', () {
      for (final src in [
        'images/a.png',
        './images/a.png',
        '../a.png',
        '/home/u/a.png',
        r'C:\docs\a.png',
        'C:/docs/a.png',
        'file:///C:/docs/a.png',
        'file://localhost/C:/docs/a.png',
      ]) {
        expect(
          MarkdownResourcePolicy.classify(src),
          MarkdownResourceKind.localFile,
          reason: src,
        );
        expect(MarkdownResourcePolicy.canLoadImage(src), isTrue, reason: src);
        expect(
          MarkdownResourcePolicy.isRemoteReference(src),
          isFalse,
          reason: src,
        );
      }
    });

    test('栅格 data URI 放行，其它 data 与自定义 scheme 阻止', () {
      expect(
        MarkdownResourcePolicy.classify(_pngDataUri),
        MarkdownResourceKind.dataImage,
      );
      expect(MarkdownResourcePolicy.canLoadImage(_pngDataUri), isTrue);
      for (final src in [
        'data:image/svg+xml;base64,PHN2Zy8+',
        'data:text/html;base64,PHNjcmlwdD4=',
        'data:application/javascript,alert(1)',
        'javascript:alert(1)',
        'vbscript:msgbox(1)',
        'obsidian://open?vault=v',
        'ftp://example.com/a.png',
      ]) {
        expect(
          MarkdownResourcePolicy.classify(src),
          MarkdownResourceKind.unsupportedScheme,
          reason: src,
        );
        expect(MarkdownResourcePolicy.canLoadImage(src), isFalse, reason: src);
        expect(
          MarkdownResourcePolicy.isRemoteReference(src),
          isTrue,
          reason: src,
        );
      }
    });

    test('远程、协议相对与网络文件系统全部阻止', () {
      for (final src in [
        'http://example.com/a.png',
        'HTTPS://Example.com/a.png',
        'https://cdn.example.com/katex/katex.min.css',
        '//cdn.example.com/a.png',
        // 网络文件系统：UNC 共享与 file:// 远程主机
        r'\\server\share\a.png',
        r'file:\\host\share\a.png',
        'file://remote-host/share/a.png',
        'file://server',
        'FILE://nas.local/docs/a.png',
      ]) {
        expect(MarkdownResourcePolicy.canLoadImage(src), isFalse, reason: src);
        expect(
          MarkdownResourcePolicy.isRemoteReference(src),
          isTrue,
          reason: src,
        );
        expect(
          MarkdownResourcePolicy.resolveLocalPath(src, _base),
          isNull,
          reason: src,
        );
        expect(
          MarkdownResourcePolicy.exportImageSource(src, _base),
          isNull,
          reason: src,
        );
      }
      expect(
        MarkdownResourcePolicy.classify('http://example.com/a.png'),
        MarkdownResourceKind.remoteHttp,
      );
      expect(
        MarkdownResourcePolicy.classify('//cdn.example.com/a.png'),
        MarkdownResourceKind.protocolRelative,
      );
      expect(
        MarkdownResourcePolicy.classify('file://remote-host/share/a.png'),
        MarkdownResourceKind.protocolRelative,
      );
    });

    test('空引用既不可加载也不算远程', () {
      for (final src in ['', '   ']) {
        expect(
          MarkdownResourcePolicy.classify(src),
          MarkdownResourceKind.empty,
        );
        expect(MarkdownResourcePolicy.canLoadImage(src), isFalse);
        expect(MarkdownResourcePolicy.isRemoteReference(src), isFalse);
      }
    });

    test('混合斜杠、控制字符与 file URI 隐藏共享不能绕过策略', () {
      for (final src in [
        r'/\remote.invalid/share/a.png',
        r'\/remote.invalid/share/a.png',
        '/%5Cremote.invalid/share/a.png',
        'h\tttps://remote.invalid/a.png',
        'https%3A%0A//remote.invalid/a.png',
        'file:////remote.invalid/share/a.png',
        r'file:///\\remote.invalid/share/a.png',
        'file:///%5C%5Cremote.invalid/share/a.png',
        'file://127.0.0.1/share/a.png',
        'file://[::1]/share/a.png',
      ]) {
        expect(MarkdownResourcePolicy.canLoadImage(src), isFalse, reason: src);
        expect(
          MarkdownResourcePolicy.resolveLocalPath(src, _base),
          isNull,
          reason: src,
        );
        expect(
          MarkdownResourcePolicy.exportImageSource(src, null),
          isNull,
          reason: src,
        );
        expect(
          MarkdownResourcePolicy.isExportableHref(src),
          isFalse,
          reason: src,
        );
      }
    });
  });

  group('本地路径解析', () {
    test('相对路径按文档目录解析成绝对路径', () {
      expect(
        MarkdownResourcePolicy.resolveLocalPath('images/a.png', _base),
        p.join(_base, 'images', 'a.png'),
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath('images/../a.png', _base),
        p.join(_base, 'a.png'),
      );
    });

    test('没有基准目录或远程引用时返回 null', () {
      expect(
        MarkdownResourcePolicy.resolveLocalPath('images/a.png', null),
        isNull,
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath('https://x/a.png', _base),
        isNull,
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath('//x/a.png', _base),
        isNull,
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath('javascript:1', _base),
        isNull,
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath(
          'images/a.png',
          r'\\server\share',
        ),
        isNull,
      );
    });

    test('file URI、百分号编码、查询串与锚点', () {
      final fileUri = Uri.file(p.join(_base, '图 1.png')).toString();
      expect(
        MarkdownResourcePolicy.resolveLocalPath(fileUri, null),
        p.join(_base, '图 1.png'),
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath(
          'images/%E5%9B%BE%201.png',
          _base,
        ),
        p.join(_base, 'images', '图 1.png'),
      );
      expect(
        MarkdownResourcePolicy.resolveLocalPath('images/a.png?v=2#top', _base),
        p.join(_base, 'images', 'a.png'),
      );
      // 回环主机的 file URI 不会把主机名带进 Windows 路径。
      expect(
        MarkdownResourcePolicy.resolveLocalPath(
          'file://localhost/C:/docs/a.png',
          null,
        ),
        r'C:\docs\a.png',
      );
    });

    test('单反斜杠开头（被 CommonMark 压扁的 UNC）按网络引用处理', () {
      for (final src in [r'\nas\share\a.png', r'\host\a.png']) {
        expect(
          MarkdownResourcePolicy.classify(src),
          MarkdownResourceKind.protocolRelative,
          reason: src,
        );
        expect(MarkdownResourcePolicy.canLoadImage(src), isFalse, reason: src);
        expect(
          MarkdownResourcePolicy.resolveLocalPath(src, _base),
          isNull,
          reason: src,
        );
        expect(
          MarkdownResourcePolicy.exportImageSource(src, _base),
          isNull,
          reason: src,
        );
      }
      // 有盘符的绝对路径不受影响。
      expect(
        MarkdownResourcePolicy.classify(r'C:\docs\a.png'),
        MarkdownResourceKind.localFile,
      );
    });

    test('百分号解码后重新判定：编码过的 UNC/远程地址仍然被拒', () {
      for (final encoded in [
        '%5C%5Chost/share/a.png', // \\host/share/a.png
        '%2F%2Fcdn.example.com/a.png', // //cdn.example.com/a.png
        '%68ttp://example.com/a.png', // http://example.com/a.png
        'file:///%5C%5Chost/share/a.png',
      ]) {
        expect(
          MarkdownResourcePolicy.resolveLocalPath(encoded, _base),
          isNull,
          reason: encoded,
        );
        expect(
          MarkdownResourcePolicy.resolveLocalPath(encoded, null),
          isNull,
          reason: encoded,
        );
      }
    });
  });

  group('导出图片地址', () {
    test('远程/协议相对/网络文件系统/自定义 scheme 被拒绝', () {
      for (final src in [
        'https://cdn.example.com/a.png',
        '//cdn.example.com/a.png',
        r'\\server\share\a.png',
        'file://remote-host/share/a.png',
        'obsidian://open?vault=v',
        'javascript:alert(1)',
        'data:text/html,<b>x</b>',
      ]) {
        expect(
          MarkdownResourcePolicy.exportImageSource(src, _base),
          isNull,
          reason: src,
        );
      }
    });

    test('本地图片解析成绝对 file URI，data 图片原样保留', () {
      expect(
        MarkdownResourcePolicy.exportImageSource('images/a.png', _base),
        Uri.file(p.join(_base, 'images', 'a.png')).toString(),
      );
      // 没有基准目录时保留相对路径：仍然是本地引用，不发请求。
      expect(
        MarkdownResourcePolicy.exportImageSource('images/a.png', null),
        'images/a.png',
      );
      expect(
        MarkdownResourcePolicy.exportImageSource(_pngDataUri, null),
        _pngDataUri,
      );
    });

    test('file URI 解析失败不会回退为未经验证的原始地址', () {
      expect(
        MarkdownResourcePolicy.exportImageSource(
          'file:///%5C%5Chost/a.png',
          null,
        ),
        isNull,
      );
      expect(
        MarkdownResourcePolicy.exportImageSource(
          'file:///C:/%5C%5Chost/a.png',
          null,
        ),
        isNull,
      );
    });
  });

  group('链接与导航策略', () {
    test('只有本地目标可以生成可点击链接', () {
      for (final href in [
        '#章节',
        'notes/a.md',
        './a.md',
        '../x.md',
        'file:///C:/notes/a.md',
      ]) {
        expect(
          MarkdownResourcePolicy.isExportableHref(href),
          isTrue,
          reason: href,
        );
      }
      for (final href in [
        '',
        'https://example.com/x',
        'mailto:a@b.c',
        'tel:10086',
        'javascript:alert(1)',
        'JavaScript:alert(1)',
        'data:text/html;base64,PHNjcmlwdD4=',
        '//cdn.example.com/x',
        'obsidian://open?vault=v',
        'file://remote-host/share/a.md',
      ]) {
        expect(
          MarkdownResourcePolicy.isExportableHref(href),
          isFalse,
          reason: href,
        );
      }
    });

    test('导航分类：锚点 / 本地 / 远程 / 阻止', () {
      expect(
        MarkdownResourcePolicy.classifyNavigation('#标题'),
        MarkdownNavigationKind.anchor,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('notes/a.md'),
        MarkdownNavigationKind.localPath,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('file:///C:/a.md'),
        MarkdownNavigationKind.localPath,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('https://example.com'),
        MarkdownNavigationKind.remoteHttp,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('//example.com'),
        MarkdownNavigationKind.blocked,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('file://nas/share/a.md'),
        MarkdownNavigationKind.blocked,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation('javascript:alert(1)'),
        MarkdownNavigationKind.blocked,
      );
      expect(
        MarkdownResourcePolicy.classifyNavigation(''),
        MarkdownNavigationKind.blocked,
      );
    });

    test('转义不破坏已有实体', () {
      expect(
        MarkdownResourcePolicy.escapeText('a < b & c &amp; d'),
        'a &lt; b &amp; c &amp; d',
      );
      expect(MarkdownResourcePolicy.escapeAttribute('a"b'), 'a&quot;b');
      expect(
        MarkdownResourcePolicy.escapeText('&#38; &#x26; &copy;'),
        '&#38; &#x26; &copy;',
      );
    });
  });

  group('预览图片渲染', () {
    late Directory temp;
    setUp(
      () => temp = Directory.systemTemp.createTempSync('qfli_note_offline'),
    );
    tearDown(() {
      if (temp.existsSync()) temp.deleteSync(recursive: true);
    });

    testWidgets('本地图片正常渲染成 FileImage', (tester) async {
      File(p.join(temp.path, 'pic.png')).writeAsBytesSync(_pngBytes);
      final providers = (await tester.runAsync(
        () =>
            _pumpPreview(tester, '![本地图片](pic.png)', baseDirectory: temp.path),
      ))!;
      expect(providers, hasLength(1));
      final image = providers.single;
      expect(image, isA<FileImage>());
      expect(
        p.equals((image as FileImage).file.path, p.join(temp.path, 'pic.png')),
        isTrue,
      );
      expect(find.textContaining('已阻止'), findsNothing);
      // 真实图片流必须完成解码，单有 FileImage provider 不能证明显示成功。
      final info = await tester.runAsync(() async {
        final decoded = Completer<ImageInfo>();
        final stream = image.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener(
          (info, _) => decoded.complete(info),
          onError: (Object error, StackTrace? trace) =>
              decoded.completeError(error, trace),
        );
        stream.addListener(listener);
        try {
          return await decoded.future.timeout(const Duration(seconds: 5));
        } finally {
          stream.removeListener(listener);
        }
      });
      expect(info!.image.width, 1);
      expect(info.image.height, 1);
    });

    testWidgets('data 图片正常渲染成 MemoryImage', (tester) async {
      final providers = await _pumpPreview(tester, '![内联]($_pngDataUri)');
      expect(providers, hasLength(1));
      expect(providers.single, isA<MemoryImage>());
    });

    testWidgets('内置语法速查图片离线解码', (tester) async {
      final providers = await _pumpPreview(tester, markdownCheatSheet);
      expect(providers, hasLength(1));
      final image = providers.single;
      expect(image, isA<MemoryImage>());
      expect(find.textContaining('已阻止远程资源'), findsNothing);

      final info = await tester.runAsync(() async {
        final decoded = Completer<ImageInfo>();
        final stream = image.resolve(ImageConfiguration.empty);
        final listener = ImageStreamListener(
          (info, _) => decoded.complete(info),
          onError: (Object error, StackTrace? trace) =>
              decoded.completeError(error, trace),
        );
        stream.addListener(listener);
        try {
          return await decoded.future.timeout(const Duration(seconds: 5));
        } finally {
          stream.removeListener(listener);
        }
      });
      expect(info!.image.width, 1);
      expect(info.image.height, 1);
      info.dispose();
    });

    testWidgets('远程/协议相对/自定义 scheme 图片不构造网络 provider', (tester) async {
      final providers = await _pumpPreview(
        tester,
        '![远程图](https://cdn.example.com/a.png)\n\n'
        '![协议相对](//cdn.example.com/b.png)\n\n'
        '![自定义](obsidian://open?vault=v)\n\n'
        '![注入](data:text/html;base64,PHNjcmlwdD4=)\n',
      );
      expect(providers, isEmpty);
      expect(
        find.textContaining('已阻止远程资源：https://cdn.example.com/a.png'),
        findsOneWidget,
      );
      expect(
        find.textContaining('已阻止远程资源：//cdn.example.com/b.png'),
        findsOneWidget,
      );
      expect(
        find.textContaining('已阻止远程资源：obsidian://open?vault=v'),
        findsOneWidget,
      );
      expect(find.textContaining('已阻止远程资源：data:text/html'), findsOneWidget);
    });

    testWidgets('网络文件系统（UNC / file:// 远程主机）同样被阻止', (tester) async {
      final providers = await _pumpPreview(tester, r"""
![共享](\\nas\share\a.png)

<img src="\\nas\share\b.png" alt="原始共享">

![远程主机](file://nas.local/share/c.png)
""");
      expect(providers, isEmpty);
      expect(find.textContaining('已阻止远程资源'), findsNWidgets(3));
    });

    testWidgets('源码里的原始 HTML 远程图片同样被阻止', (tester) async {
      final providers = await _pumpPreview(
        tester,
        '<img src="https://cdn.example.com/x.png" alt="注入" onerror="alert(1)">',
      );
      expect(providers, isEmpty);
      expect(find.textContaining('已阻止远程资源'), findsOneWidget);
      expect(find.textContaining('注入'), findsOneWidget);
    });

    testWidgets('原始 HTML 的实体地址被解码后再判断，并保留本地文件名', (tester) async {
      File(p.join(temp.path, 'a&b.png')).writeAsBytesSync(_pngBytes);
      final providers = await _pumpPreview(
        tester,
        '<img src="&#x68;ttps://remote.invalid/a.png" alt="远程">\n\n'
        '<img src="a&amp;b.png" alt="本地">',
        baseDirectory: temp.path,
      );
      expect(providers, hasLength(1));
      expect(providers.single, isA<FileImage>());
      expect(
        (providers.single as FileImage).file.path,
        p.join(temp.path, 'a&b.png'),
      );
      expect(
        find.textContaining('已阻止远程资源：https://remote.invalid/a.png'),
        findsOneWidget,
      );
    });

    testWidgets('本地文件缺失时是「找不到」而不是「被阻止」', (tester) async {
      final providers = await _pumpPreview(
        tester,
        '![缺失](missing.png)',
        baseDirectory: temp.path,
      );
      expect(providers, isEmpty);
      expect(find.textContaining('已阻止'), findsNothing);
      expect(find.text('缺失'), findsOneWidget);
    });

    testWidgets('实体转义出来的远程图片同样不会构造 provider', (tester) async {
      // 解析器会把 `&lt;` 解成 `<`，预览可能把它当原始 HTML 再扫一次；不管最终
      // 渲染成文字还是占位，都不能出现任何 ImageProvider。
      final providers = await _pumpPreview(
        tester,
        '&lt;img src="https://cdn.example.com/a.png"&gt;\n\n'
        '&#60;img src="https://cdn.example.com/b.png"&#62;\n\n'
        '&amp;lt;img src="//cdn.example.com/c.png"&amp;gt;\n',
      );
      expect(providers, isEmpty);
    });

    testWidgets('公式与 Mermaid 在预览里保留可读源码', (tester) async {
      await _pumpPreview(tester, r'''
行内 $x^2$

```mermaid
graph TD
```
''');
      expect(find.textContaining('x²', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('graph TD', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Mermaid 图表（离线保留源码）'), findsOneWidget);
    });

    testWidgets('行内代码保留字面实体与 HTML 源码', (tester) async {
      final providers = await _pumpPreview(
        tester,
        '`&amp; <img src="pic.png">`',
      );
      expect(providers, isEmpty);
      expect(
        find.text('&amp; <img src="pic.png">', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('转义 HTML 只显示文字，原始 HTML 本地图片与格式仍可用', (tester) async {
      File(p.join(temp.path, 'pic.png')).writeAsBytesSync(_pngBytes);
      final providers = await _pumpPreview(
        tester,
        '&lt;img src="pic.png"&gt;\n\n'
        '&#60;img src="pic.png"&#62;\n\n'
        r'\<img src="pic.png">'
        '\n\n'
        '&amp;lt;img src="pic.png"&amp;gt;\n\n'
        '&lt;b&gt;转义粗体&lt;/b&gt;\n\n'
        '<b>原始粗体</b>\n\n'
        '<img src="pic.png" alt="原始图片">',
        baseDirectory: temp.path,
      );
      expect(providers, hasLength(1));
      expect(providers.single, isA<FileImage>());
      expect(
        find.text('<img src="pic.png">', findRichText: true),
        findsNWidgets(3),
      );
      expect(
        find.text('&lt;img src="pic.png"&gt;', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('<b>转义粗体</b>', findRichText: true), findsOneWidget);
      expect(find.text('原始粗体', findRichText: true), findsOneWidget);
    });

    testWidgets('代码与公式只在显示边界解码一次，不把内容再当 HTML', (tester) async {
      const code = 'if (a < b && c > d) print("&amp; `&copy;`");';
      final providers = await _pumpPreview(
        tester,
        '`` `&amp; <img src="pic.png"> ``\n\n'
        '```dart\n$code\n```\n\n'
        r'$a < b & c > d$'
        '\n\n'
        r'$$'
        '\n'
        r'\text{<img src="pic.png">} & x'
        '\n'
        r'$$',
        baseDirectory: temp.path,
      );
      expect(providers, isEmpty);
      expect(
        find.text('`&amp; <img src="pic.png">', findRichText: true),
        findsOneWidget,
      );
      expect(find.text(code, findRichText: true), findsOneWidget);
      expect(find.text('a < b & c > d', findRichText: true), findsOneWidget);
      expect(
        find.text('<img src="pic.png"> & x', findRichText: true),
        findsOneWidget,
      );
    });
  });

  group('导出 HTML 离线契约', () {
    const remoteImageDoc =
        '![远程图](https://cdn.example.com/a.png)\n\n'
        '![协议相对](//cdn.example.com/b.png)\n\n'
        '![网络共享](file://nas.local/share/c.png)\n\n'
        '![自定义](obsidian://open?vault=v)\n';

    /// 断言没有任何会自动加载或可点击跳转到远程的引用。
    void expectOfflineReferences(String html) {
      expect(offlineReason(html), isNull, reason: '导出件里出现了非本地引用');
    }

    /// 断言没有活动标记：无 script/style/iframe…，真实标签里无事件处理器。
    /// （用户写的原始 HTML 会以转义文字出现，可以检索到关键字，但不是标签。）
    void expectInertMarkup(String html) {
      for (final tag in [
        'script',
        'style',
        'iframe',
        'object',
        'embed',
        'link',
        'base',
        'form',
      ]) {
        expect(html, isNot(contains('<$tag')), reason: '<$tag> 不应出现在导出件里');
      }
      final handler = RegExp(
        r'<[a-zA-Z][^>]*\s(on[a-zA-Z]+)\s*=',
      ).firstMatch(html);
      expect(
        handler,
        isNull,
        reason: '导出件里出现了事件处理器：${handler?.group(0) ?? ''}',
      );
      final scriptUrl = RegExp(
        r'href="\s*(javascript|vbscript|data:text)',
      ).firstMatch(html);
      expect(
        scriptUrl,
        isNull,
        reason: '导出件里出现了活动 URL：${scriptUrl?.group(0) ?? ''}',
      );
    }

    test('不产生任何远程依赖（无 CDN、脚本、外链样式/字体/CSP）', () {
      const source = r'''
# 标题

公式 $x^2$

```mermaid
graph TD
  A-->B
```

![远程](https://cdn.example.com/a.png)
''';
      final html = MarkdownHtmlExporter.renderDocument(source, title: 't');
      for (final forbidden in [
        '<script',
        '<link ',
        '<iframe',
        'cdn.jsdelivr',
        'katex',
        'mermaid.esm',
        '@import',
        'url(',
        'http-equiv="refresh"',
        'prefetch',
        // 不做「一刀切」CSP，否则本地与 data 图片也会被浏览器拦掉。
        'Content-Security-Policy',
      ]) {
        expect(html.contains(forbidden), isFalse, reason: forbidden);
      }
      expect(offlineReason(html), isNull);
      // 远程图片只剩可见文字，没有任何自动请求地址。
      expect(html, isNot(contains('<img')));
      // 仍然保留内联样式（本地可用性）。
      expect(html, contains('<style>'));
      expect(html, contains('<meta name="referrer" content="no-referrer">'));
    });

    test('远程图片换成可读占位文字，本地图片保留 file URI', () {
      final temp = Directory.systemTemp.createTempSync('qfli_note_export');
      addTearDown(() => temp.deleteSync(recursive: true));
      File(p.join(temp.path, 'pic.png')).writeAsBytesSync(_pngBytes);
      final body = MarkdownHtmlExporter.renderBody(
        '$remoteImageDoc\n![本地](pic.png)\n\n![内联]($_pngDataUri)\n',
        baseDirectory: temp.path,
      );
      expect(body, isNot(contains('<img src="https://')));
      expect(body, isNot(contains('<img src="//')));
      expect(body, isNot(contains('<img src="file://nas')));
      expect(body, isNot(contains('<img src="obsidian:')));
      expectOfflineReferences(body);
      expect(body, contains('已阻止远程资源：https://cdn.example.com/a.png'));
      expect(body, contains('已阻止远程资源：//cdn.example.com/b.png'));
      expect(body, contains('已阻止远程资源：file://nas.local/share/c.png'));
      expect(body, contains('已阻止远程资源：obsidian://open?vault=v'));
      expect(
        body,
        contains('<img src="${Uri.file(p.join(temp.path, 'pic.png'))}"'),
      );
      expect(body, contains('<img src="data:image/png;base64,'));
    });

    test('源码里的原始 HTML 变成惰性文字，不产出活动标记', () {
      const source =
          '<script>alert(1)</script>\n\n'
          '<img src="https://cdn.example.com/x.png" onerror="alert(1)">\n\n'
          '<style>body{background:url(https://cdn.example.com/bg.png)}</style>\n\n'
          '<iframe src="https://example.com"></iframe>\n\n'
          '<div onclick="alert(1)">可点</div>\n\n'
          '正文 <b>粗体</b> 与 <br> 换行\n';
      final body = MarkdownHtmlExporter.renderBody(source);
      expectInertMarkup(body);
      expect(body, isNot(contains('<div')));
      // 带事件处理器的未知标签只作为文字保留，不生成元素。
      expect(body, contains('&lt;div onclick="alert(1)"&gt;可点&lt;/div&gt;'));
      expectOfflineReferences(body);
      // 可读性保留：原始标记与内容以文字形式可见。
      expect(body, contains('&lt;script&gt;alert(1)&lt;/script&gt;'));
      expect(
        body,
        contains(
          '&lt;style&gt;body{background:url(https://cdn.example.com/bg.png)}&lt;/style&gt;',
        ),
      );
      expect(body, contains('已阻止远程资源：https://cdn.example.com/x.png'));
      // 无害行内格式继续生效。
      expect(body, contains('<strong>粗体</strong>'));
      expect(body, contains('<br />'));
    });

    test('实体、控制字符和混合斜杠地址不能生成活动图片', () {
      for (final src in [
        '&#x68;ttps://remote.invalid/a.png',
        'https&colon;//remote.invalid/a.png',
        'h&Tab;ttps://remote.invalid/a.png',
        '&#47;&#92;remote.invalid/a.png',
        'file:////remote.invalid/share/a.png',
        r'file:///\\remote.invalid/share/a.png',
        'file:///%5C%5Cremote.invalid/share/a.png',
      ]) {
        final body = MarkdownHtmlExporter.renderBody(
          '<img src="$src" alt="图片">',
        );
        expect(body, isNot(contains('<img')), reason: src);
        expect(body, contains('已阻止远程资源'), reason: src);
      }
    });

    test('本地文件名中的实体文本与转义内容保留原意', () {
      final html = MarkdownHtmlExporter.renderBody(
        '<img src="a&amp;b.png">\n\n![literal](a&amp;amp;b.png)\n\n'
        '[literal](a&amp;amp;b.md)\n\n'
        '&lt;img src="https://remote.invalid/x.png"&gt;\n\n'
        '`<img src="https://remote.invalid/x.png">`',
      );
      expect(html, contains('src="a&amp;b.png"'));
      expect(html, contains('src="a&amp;amp;b.png"'));
      expect(html, contains('href="a&amp;amp;b.md"'));
      expect(
        html,
        contains('&lt;img src=&quot;https://remote.invalid/x.png&quot;&gt;'),
      );
      expect(
        html,
        contains(
          '<code>&lt;img src=&quot;https://remote.invalid/x.png&quot;&gt;</code>',
        ),
      );
      expectOfflineReferences(html);
    });

    test('远程链接降级为可复制纯文字，本地锚点与本地文档仍可点击', () {
      const source =
          '[远程](https://example.com/x) [邮件](mailto:a@b.c) [危险](javascript:alert(1)) '
          '[本地](notes/a.md) [锚](#章节)\n';
      final body = MarkdownHtmlExporter.renderBody(source);
      // 远程/自定义 scheme：没有 <a href>，但地址仍以文字保留，方便复制。
      expect(body, isNot(contains('href="https://')));
      expect(body, isNot(contains('href="mailto:')));
      expect(body, isNot(contains('href="javascript:')));
      expect(body, isNot(contains('<a href="#%E5%A4%96')));
      expect(body, contains('远程 (https://example.com/x)'));
      expect(body, contains('邮件 (mailto:a@b.c)'));
      expect(body, contains('危险 (javascript:alert(1))'));
      // 本地目标保持可用。
      expect(body, contains('<a href="notes/a.md">本地</a>'));
      expect(body, contains('href="#%E7%AB%A0%E8%8A%82"'));
      expectInertMarkup(body);
      expectOfflineReferences(body);
    });

    test('公式与 Mermaid 保留为可读源码', () {
      const source = r'''
行内 $x^2$

$$
\sum x
$$

```mermaid
graph TD
  A-->B
```
''';
      final body = MarkdownHtmlExporter.renderBody(source);
      expect(body, contains('<span class="math math-inline">x^2</span>'));
      expect(body, contains('<div class="math math-display">'));
      expect(body, contains(r'\sum x'));
      expect(body, contains('<pre class="mermaid">graph TD'));
      expect(body, isNot(contains('<script')));
      expect(body, isNot(contains('katex')));
    });

    test('目录锚点、任务复选框与标题 id 在离线件里仍然可用', () {
      const source = '[TOC]\n\n# 第一章\n\n- [x] 完成\n- [ ] 未完成\n';
      final html = MarkdownHtmlExporter.renderDocument(source, title: '目录');
      expect(html, contains('<nav class="toc">'));
      expect(html, contains('href="#%E7%AC%AC%E4%B8%80%E7%AB%A0"'));
      expect(html, contains('<h1 id="第一章">'));
      expect(html, contains('<input type="checkbox" disabled'));
      expect(html, contains('checked="true"'));
      expectOfflineReferences(html);
    });
  });
}

/// 返回导出件里第一个「非本地」引用，没有则返回 null（便于给出可读的失败原因）。
String? offlineReason(String html) {
  for (final tag in RegExp(r'<[a-zA-Z][^>]*>').allMatches(html)) {
    for (final m in RegExp(
      r'(?:src|href|srcset|poster|data)\s*=\s*"([^"]*)"',
    ).allMatches(tag.group(0)!)) {
      final ref = MarkdownResourcePolicy.decodeHtmlAttribute(m.group(1)!);
      final kind = MarkdownResourcePolicy.classify(ref);
      final local =
          ref.startsWith('#') ||
          kind == MarkdownResourceKind.localFile ||
          kind == MarkdownResourceKind.dataImage;
      if (!local) return ref;
    }
  }
  return null;
}
