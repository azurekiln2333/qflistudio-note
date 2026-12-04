import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_preview.dart';
import 'package:qfli_note/preview/ohos_receiver_preview.dart';

const _entry = 'docs/readme.md';
const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAAC0lEQVR4nGNgAAIAAAUAAXpeqz8AAAAASUVORK5CYII=';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('renders copied Unicode source and only its admitted images', (
    tester,
  ) async {
    final local = File('assets/app_icon.png');
    expect(local.existsSync(), isTrue);
    final source = '''
# 草稿

- [ ] 保留

![shared](../images/%E5%9B%BE%20a.png)

<img src="../images/图%20a.png" alt="HTML">

![inline](data:image/png;base64,$_pixel)

![unlisted](../images/missing.png)
![outside](../../images/图.png)
![escaped](%2e%2e/images/%E5%9B%BE%20a.png)
![outside file](${local.absolute.uri})
![remote](https://example.org/图.png)
<img src="//server/share/a.png" alt="UNC">
<img src="custom:resource" alt="custom">
''';
    final sourceBytes = utf8.encode(source);
    final imageBytes = base64Decode(_pixel);
    final files = {_entry: sourceBytes, 'images/图 a.png': imageBytes};
    final view = OhosReceiverPreview(entry: _entry, files: files);
    files.clear();
    sourceBytes.fillRange(0, sourceBytes.length, 0);
    imageBytes.fillRange(0, imageBytes.length, 0);

    await tester.pumpWidget(_host(view));
    final preview = tester.widget<MarkdownPreview>(find.byType(MarkdownPreview));
    expect(preview.source, source);
    expect(preview.onLink, isNull);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images.map((image) => image.semanticLabel), [
      'shared',
      'HTML',
      'inline',
    ]);
    for (final image in images) {
      expect(image.image, isA<MemoryImage>());
      expect((image.image as MemoryImage).bytes, base64Decode(_pixel));
    }
    for (final alt in [
      'unlisted',
      'outside',
      'escaped',
      'outside file',
      'remote',
      'UNC',
      'custom',
    ]) {
      expect(find.text(alt), findsOneWidget, reason: alt);
    }

    // A second session with the same entry name cannot reuse the first image.
    final old = images.first.image;
    await tester.pumpWidget(
      _host(
        OhosReceiverPreview(
          entry: _entry,
          files: {_entry: utf8.encode('![second](../images/%E5%9B%BE%20a.png)')},
        ),
      ),
    );
    expect(find.byType(Image), findsNothing);
    expect(find.text('second'), findsOneWidget);
    expect(
      PaintingBinding.instance.imageCache.statusForKey(old).untracked,
      isTrue,
    );
  });

  testWidgets('empty entry stays empty and never opens an editor', (tester) async {
    await tester.pumpWidget(
      _host(OhosReceiverPreview(entry: _entry, files: {_entry: Uint8List(0)})),
    );
    expect(find.text('空白文档'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  test('requires a staged UTF-8 entry within the OHOS transfer budget', () {
    OhosReceiverPreview from(Map<String, Uint8List> files) =>
        OhosReceiverPreview(entry: _entry, files: files);
    expect(() => from({}), throwsFormatException);
    expect(
      () => from({_entry: Uint8List.fromList([0xff])}),
      throwsFormatException,
    );
    expect(() => from({_entry: Uint8List(262145)}), throwsFormatException);
    expect(
      () => from({
        _entry: Uint8List(0),
        for (var i = 0; i < 64; i++) 'asset$i': Uint8List(0),
      }),
      throwsFormatException,
    );
    expect(
      from({
        _entry: Uint8List(0),
        for (var i = 1; i < 63; i++) 'asset$i': Uint8List(0),
        'image': Uint8List(262144),
      }).source,
      isEmpty,
    );
  });
}
