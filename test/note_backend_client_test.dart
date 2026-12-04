import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_snapshot_renderer.dart';
import 'package:qfli_note/preview/note_backend_client.dart';
import 'package:qfli_note/preview/note_preview_snapshot.dart';

import '../tool/renderer/src/backend_protocol.dart' as backend;
import '../tool/renderer/test/corpus.dart' as fixtures;

void main() {
  group('Note private backend frames', () {
    test('encodes exact fixed-order request frames and EOF', () async {
      final source = utf8.encode('\uFEFF# unsaved\r\n');
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'notes/a.md', sourceUtf8: source,
        admittedAssets: const {'z/a.png': [1], 'a/a.png': [2]},
      );
      final chunks = await NoteBackendFrames.encodeRequest(snapshot).toList();
      expect(chunks, hasLength(4));
      final metadata = utf8.encode(
        '{"schema":1,"entry":"notes/a.md",'
        '"admittedAssets":["z/a.png","a/a.png"]}',
      );
      expect(chunks[0], _prefix(metadata.length));
      expect(chunks[1], metadata);
      expect(chunks[2], _prefix(source.length));
      expect(chunks[3], source);
      expect(() => chunks[1][0] = 0, throwsUnsupportedError);
      final request = await backend.readBackendRequest(
        Stream<List<int>>.fromIterable(chunks),
      );
      expect(request.source, '\uFEFF# unsaved\r\n');
      expect(request.admittedAssets, ['z/a.png', 'a/a.png']);
    });

    test('matches the actual backend for every existing corpus fixture', () async {
      for (final fixture in fixtures.corpus) {
        final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
          entry: fixture.entry,
          sourceUtf8: utf8.encode(fixture.source),
          admittedAssets: {
            for (final path in fixture.admittedAssets) path: const [1, 2, 3],
          },
        );
        final request = await backend.readBackendRequest(
          NoteBackendFrames.encodeRequest(snapshot),
        );
        expect(request.source, fixture.source, reason: fixture.id);
        final output = backend.renderBackendResponse(request);
        final reply = NoteBackendFrames.decodeResponse(
          NoteBackendCapture(exitCode: 0, stdoutBytes: output), snapshot,
        );
        final direct = MarkdownSnapshotRenderer.render(
          source: fixture.source,
          entry: fixture.entry,
          admittedAssets: fixture.admittedAssets,
        );
        expect(reply.htmlUtf8, direct.bytes, reason: fixture.id);
        expect(reply.title, direct.title, reason: fixture.id);
        expect(reply.entry, fixture.entry, reason: fixture.id);
        expect(
          reply.assets.map((asset) => '${asset.path}|${asset.url}'),
          direct.assets.map((asset) => '${asset.path}|${asset.url}'),
          reason: fixture.id,
        );
        final metadata = <String, dynamic>{
          'schema': 1,
          'title': reply.title,
          'entry': reply.entry,
          'assets': reply.assets.map((asset) => {
            'path': asset.path, 'url': asset.url,
          }).toList(),
        };
        fixtures.checkCorpus(fixture, metadata, reply.htmlUtf8);
        expect(utf8.decode(reply.htmlUtf8), isNot(contains('color-scheme:dark')));
        expect(() => reply.htmlUtf8[0] = 0, throwsUnsupportedError);
        expect(reply.assets.clear, throwsUnsupportedError);
      }
    });

    test('preserves captured response bytes and freezes caller buffers', () {
      final snapshot = _snapshot();
      final output = _response(snapshot);
      final stderr = <int>[];
      final capture = NoteBackendCapture(
        exitCode: 0, stdoutBytes: output, stderrBytes: stderr,
      );
      output[0] = 255;
      stderr.add(1);
      final reply = NoteBackendFrames.decodeResponse(capture, snapshot);
      expect(reply.htmlUtf8, utf8.encode('<!DOCTYPE html>\r\n<body>unchanged</body>'));
      expect(() => capture.stdoutBytes[0] = 0, throwsUnsupportedError);
      expect(() => capture.stderrBytes.add(1), throwsUnsupportedError);
    });

    test('rejects nonzero exit, stderr and input failure independently', () {
      final snapshot = _snapshot();
      for (final capture in [
        NoteBackendCapture(exitCode: 2, stdoutBytes: _response(snapshot)),
        NoteBackendCapture(
          exitCode: 0, stdoutBytes: _response(snapshot), stderrBytes: const [10],
        ),
        NoteBackendCapture(
          exitCode: 0, stdoutBytes: _response(snapshot), inputError: StateError('input'),
        ),
      ]) {
        expect(
          () => NoteBackendFrames.decodeResponse(capture, snapshot),
          throwsFormatException,
        );
      }
    });

    test('rejects every truncation and any trailing bytes', () {
      final snapshot = _snapshot();
      final bytes = _response(snapshot);
      for (var end = 0; end < bytes.length; end++) {
        _reject(snapshot, bytes.sublist(0, end));
      }
      _reject(snapshot, [...bytes, 0]);
      _reject(snapshot, [255, 255, 255, 255, 0, 0, 0, 0]);
      _reject(snapshot, [..._prefix(0), ..._prefix(0xffffffff)]);
    });

    test('rejects malformed, duplicate and noncanonical metadata', () {
      final snapshot = _snapshot();
      for (final metadata in [
        '[]', '{}', '{',
        '{"schema":true,"title":"a","entry":"a.md","assets":[]}',
        '{"schema":1.0,"title":"a","entry":"a.md","assets":[]}',
        '{"schema":1e0,"title":"a","entry":"a.md","assets":[]}',
        '{"schema":1,"title":"wrong","entry":"a.md","assets":[]}',
        '{"schema":1,"title":"a","entry":"other.md","assets":[]}',
        '{"schema":1,"title":1,"entry":"a.md","assets":[]}',
        '{"schema":1,"title":"a","entry":"a.md","assets":{}}',
        '{"schema":1,"title":"a","entry":"a.md","assets":[],"extra":null}',
        '{"schema":1,"title":"a","entry":"a.md","assets":[],"schema":1}',
        r'{"schema":1,"\u0073chema":1,"title":"a","entry":"a.md","assets":[]}',
        r'{"schema":1,"title":"\u0061","entry":"a.md","assets":[]}',
        '{ "schema":1,"title":"a","entry":"a.md","assets":[]}',
        '{"entry":"a.md","schema":1,"title":"a","assets":[]}',
        '\uFEFF{"schema":1,"title":"a","entry":"a.md","assets":[]}',
      ]) {
        _reject(snapshot, _frames(utf8.encode(metadata), const []));
      }
      _reject(snapshot, _frames(const [0xff], const []));
      _reject(snapshot, _frames(utf8.encode(_metadata(snapshot)), const [0xff]));
    });

    test('requires exact admitted path and generated URL without redecoding', () {
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'a.md', sourceUtf8: const [],
        admittedAssets: const {'img/a.png': [1], 'img/%00.png': [2]},
      );
      for (final assets in <Object>[
        [<String, Object>{'path': 'missing.png', 'url': 'assets/missing.png'}],
        [<String, Object>{'path': '../a.png', 'url': 'assets/a.png'}],
        [<String, Object>{'path': 'img/a.png', 'url': 'assets/a.png'}],
        [<String, Object>{'path': 'img/a.png', 'url': 'assets/img/a.png?x'}],
        [<String, Object>{'path': 'img/a.png', 'url': 'file:///img/a.png'}],
        [<String, Object>{'path': 'img/a.png', 'url': 1}],
        [<String, Object>{'path': 'img/a.png', 'url': 'assets/img/a.png', 'extra': 1}],
        [
          {'path': 'img/a.png', 'url': 'assets/img/a.png'},
          {'path': 'img/a.png', 'url': 'assets/img/a.png'},
        ],
        [
          {'path': 'img/a.png', 'url': 'assets/img/a.png'},
          {'path': 'img/%00.png', 'url': 'assets/img/a.png'},
        ],
        [<String, Object>{'path': 'img/%00.png', 'url': 'assets/img/%00.png'}],
      ]) {
        _reject(snapshot, _response(snapshot, assets: assets));
      }
      final reply = NoteBackendFrames.decodeResponse(
        NoteBackendCapture(
          exitCode: 0,
          stdoutBytes: _response(snapshot, assets: [
            {'path': 'img/%00.png', 'url': 'assets/img/%2500.png'},
          ]),
        ),
        snapshot,
      );
      expect(reply.assets.single.path, 'img/%00.png');
      expect(reply.assets.single.url, 'assets/img/%2500.png');
    });

    test('rejects nested duplicate keys and changed asset key order', () {
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'a.md', sourceUtf8: const [],
        admittedAssets: const {'img/a.png': [1]},
      );
      for (final asset in [
        '{"path":"missing.png","path":"img/a.png","url":"assets/img/a.png"}',
        r'{"path":"img/a.png","\u0070ath":"img/a.png","url":"assets/img/a.png"}',
        '{"url":"assets/img/a.png","path":"img/a.png"}',
      ]) {
        _reject(snapshot, _frames(utf8.encode(
          '{"schema":1,"title":"a","entry":"a.md","assets":[$asset]}',
        ), const []));
      }
    });

    test('maximum stderr capture is inclusive and immutable', () {
      final error = Uint8List(NoteBackendCapture.maxErrorBytes);
      final capture = NoteBackendCapture(
        exitCode: 2, stdoutBytes: const [], stderrBytes: error,
      );
      expect(capture.stderrBytes, hasLength(NoteBackendCapture.maxErrorBytes));
      expect(() => capture.stderrBytes.buffer.asUint8List()[0] = 1,
        throwsUnsupportedError);
    });

    test('capture limits reject before reading or copying oversized data', () {
      final output = _UnreadBytes(NoteBackendFrames.maxOutputBytes + 1);
      expect(
        () => NoteBackendCapture(exitCode: 0, stdoutBytes: output),
        throwsFormatException,
      );
      expect(output.reads, 0);
      final error = _UnreadBytes(NoteBackendCapture.maxErrorBytes + 1);
      expect(
        () => NoteBackendCapture(exitCode: 0, stdoutBytes: const [], stderrBytes: error),
        throwsFormatException,
      );
      expect(error.reads, 0);
      expect(
        () => NoteBackendCapture(exitCode: 0, stdoutBytes: const [256]),
        throwsFormatException,
      );
    });
  });
}

NotePreviewSnapshot _snapshot() => NotePreviewSnapshot.fromAdmittedBytes(
  entry: 'a.md', sourceUtf8: const [],
);

String _metadata(NotePreviewSnapshot snapshot, {Object assets = const []}) =>
    jsonEncode(<String, Object>{
      'schema': 1,
      'title': snapshot.expectedTitle,
      'entry': snapshot.entry,
      'assets': assets,
    });

Uint8List _response(NotePreviewSnapshot snapshot, {Object assets = const []}) =>
    _frames(utf8.encode(_metadata(snapshot, assets: assets)),
      utf8.encode('<!DOCTYPE html>\r\n<body>unchanged</body>'));

Uint8List _frames(List<int> metadata, List<int> html) => Uint8List.fromList([
  ..._prefix(metadata.length), ...metadata, ..._prefix(html.length), ...html,
]);

List<int> _prefix(int length) => [
  (length >> 24) & 255, (length >> 16) & 255,
  (length >> 8) & 255, length & 255,
];

void _reject(NotePreviewSnapshot snapshot, List<int> output) {
  expect(
    () => NoteBackendFrames.decodeResponse(
      NoteBackendCapture(exitCode: 0, stdoutBytes: output), snapshot,
    ),
    throwsFormatException,
  );
}

final class _UnreadBytes extends ListBase<int> {
  _UnreadBytes(this._length);
  final int _length;
  int reads = 0;

  @override
  int get length => _length;
  @override
  set length(int value) => throw UnsupportedError('immutable fixture');
  @override
  int operator [](int index) {
    reads++;
    throw StateError('The byte budget must reject before byte access.');
  }
  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('immutable fixture');
}
