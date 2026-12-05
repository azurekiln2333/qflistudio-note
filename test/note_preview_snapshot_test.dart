import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/preview/note_preview_snapshot.dart';

void main() {
  group('NotePreviewSnapshot capture', () {
    test('deeply freezes caller bytes and preserves inventory order', () {
      final source = utf8.encode('# unsaved\r\n');
      final first = <int>[1, 2, 3];
      final second = <int>[4, 5];
      final assets = <String, List<int>>{
        'z/a.png': first,
        'a/a.png': second,
      };
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'notes/draft.md',
        sourceUtf8: source,
        admittedAssets: assets,
      );
      source[0] = 0;
      first[0] = 9;
      assets.clear();
      expect(snapshot.sourceUtf8, utf8.encode('# unsaved\r\n'));
      expect(snapshot.admittedAssets.keys, ['z/a.png', 'a/a.png']);
      expect(snapshot.admittedAssets['z/a.png'], [1, 2, 3]);
      expect(snapshot.totalBytes, utf8.encode('# unsaved\r\n').length + 5);
      expect(() => snapshot.sourceUtf8[0] = 0, throwsUnsupportedError);
      expect(
        () => snapshot.admittedAssets['z/a.png']![0] = 0,
        throwsUnsupportedError,
      );
      expect(snapshot.admittedAssets.clear, throwsUnsupportedError);
    });

    test('empty source has the logical entry fallback title', () {
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'notes/empty.markdown',
        sourceUtf8: const [],
      );
      expect(snapshot.expectedTitle, 'empty');
      expect(snapshot.sourceUtf8, isEmpty);
      expect(snapshot.totalBytes, 0);
    });

    test('frontmatter title uses the existing rule without rewriting source', () {
      const source = '---\r\ntitle: "A < B & C"\r\n---\r\n\r\nunsaved\r\n';
      final bytes = utf8.encode(source);
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'draft.md',
        sourceUtf8: bytes,
      );
      expect(snapshot.expectedTitle, 'A < B & C');
      expect(snapshot.sourceUtf8, bytes);
      final blankTitle = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'notes/fallback.md',
        sourceUtf8: utf8.encode('---\ntitle: "  "\n---\n'),
      );
      expect(blankTitle.expectedTitle, 'fallback');
    });

    test('leading and repeated source BOMs are retained exactly', () {
      for (final bom in ['\uFEFF', '\uFEFF\uFEFF']) {
        final bytes = utf8.encode('$bom---\ntitle: BOM\n---\n\r\nbody\r\n');
        final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'bom.md',
          sourceUtf8: bytes,
        );
        expect(snapshot.sourceUtf8, bytes);
        // The shared parser removes one BOM only. A repeated BOM therefore keeps
        // its existing fallback-title behavior instead of becoming frontmatter.
        expect(snapshot.expectedTitle, bom.length == 1 ? 'BOM' : 'bom');
      }
    });

    test('invalid UTF-8 or byte values reject synchronously', () {
      for (final bytes in <List<int>>[
        [0xff], [0xc0, 0x80], [0xed, 0xa0, 0x80], [0xe4, 0xb8], [-1], [256],
      ]) {
        expect(
          () => NotePreviewSnapshot.fromAdmittedBytes(
            entry: 'draft.md', sourceUtf8: bytes,
          ),
          throwsFormatException,
        );
      }
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'draft.md', sourceUtf8: const [],
          admittedAssets: const {'a.png': [256]},
        ),
        throwsFormatException,
      );
    });

    test('reuses canonical entry and admitted-path validation', () {
      for (final entry in [
        '../a.md', '/a.md', r'C:\a.md', 'a:b.md', 'a//b.md',
        'a/./b.md', 'a\u0000.md', 'a\ud800.md', 'a.txt',
      ]) {
        expect(
          () => NotePreviewSnapshot.fromAdmittedBytes(
            entry: entry, sourceUtf8: const [],
          ),
          throwsArgumentError,
          reason: entry,
        );
      }
      for (final path in ['../a.png', '/a.png', r'img\a.png', 'img/./a.png']) {
        expect(
          () => NotePreviewSnapshot.fromAdmittedBytes(
            entry: 'a.md', sourceUtf8: const [],
            admittedAssets: {path: const []},
          ),
          throwsArgumentError,
        );
      }
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: const [],
          admittedAssets: const {'a.md': []},
        ),
        throwsFormatException,
      );
    });

    test('path byte and component boundaries are inclusive', () {
      final exactBytes = '${'a' * 237}.md';
      final exactComponents = '${List.filled(63, 'a').join('/')}/a.md';
      for (final entry in [exactBytes, exactComponents]) {
        expect(
          NotePreviewSnapshot.fromAdmittedBytes(
            entry: entry, sourceUtf8: const [],
          ).entry,
          entry,
        );
      }
      for (final entry in [
        '${'a' * 238}.md', '${'界' * 80}.md',
        '${List.filled(64, 'a').join('/')}/a.md',
      ]) {
        expect(
          () => NotePreviewSnapshot.fromAdmittedBytes(
            entry: entry, sourceUtf8: const [],
          ),
          throwsA(anyOf(isA<FormatException>(), isA<ArgumentError>())),
        );
      }
    });

    test('total byte budget includes source and every admitted asset', () {
      final source = utf8.encode('a');
      final asset = Uint8List(NotePreviewSnapshot.maxTotalBytes - source.length);
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'a.md', sourceUtf8: source,
        admittedAssets: {'a.png': asset},
      );
      expect(snapshot.totalBytes, NotePreviewSnapshot.maxTotalBytes);
      expect(snapshot.admittedAssets['a.png']!.length, asset.length);
      // An impossible aggregate must reject before reading any input bytes.
      final unread = _UnreadBytes(NotePreviewSnapshot.maxTotalBytes);
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: source,
          admittedAssets: {'a.png': unread},
        ),
        throwsFormatException,
      );
      expect(unread.reads, 0);
      final oversized = _UnreadBytes(NotePreviewSnapshot.maxTotalBytes + 1);
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: oversized,
        ),
        throwsFormatException,
      );
      expect(oversized.reads, 0);
    });

    test('file count includes the source even when it is empty', () {
      final assets = <String, List<int>>{
        for (var i = 0; i < NotePreviewSnapshot.maxFiles - 1; i++)
          'img/$i.png': const [],
      };
      final snapshot = NotePreviewSnapshot.fromAdmittedBytes(
        entry: 'a.md', sourceUtf8: const [], admittedAssets: assets,
      );
      expect(snapshot.admittedAssets, hasLength(4095));
      assets['extra.png'] = const [];
      final unread = _UnreadBytes(1);
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: unread, admittedAssets: assets,
        ),
        throwsFormatException,
      );
      expect(unread.reads, 0);
    });

    test('all asset lengths are checked before reading source or asset bytes', () {
      final source = _UnreadBytes(1);
      final first = _UnreadBytes(1);
      final last = _UnreadBytes(NotePreviewSnapshot.maxTotalBytes);
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: source,
          admittedAssets: {'first.png': first, 'last.png': last},
        ),
        throwsFormatException,
      );
      expect([source.reads, first.reads, last.reads], [0, 0, 0]);
    });

    test('an input whose size changes during capture is rejected', () {
      expect(
        () => NotePreviewSnapshot.fromAdmittedBytes(
          entry: 'a.md', sourceUtf8: _ChangingBytes(),
        ),
        throwsFormatException,
      );
    });
  });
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
    throw StateError('Byte reads must not precede budget checks.');
  }
  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('immutable fixture');
}

final class _ChangingBytes extends ListBase<int> {
  int _length = 2;

  @override
  int get length => _length;
  @override
  set length(int value) => throw UnsupportedError('immutable fixture');
  @override
  int operator [](int index) {
    _length = 1;
    return 0x61;
  }
  @override
  void operator []=(int index, int value) =>
      throw UnsupportedError('immutable fixture');
}
