import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../lib/markdown/md_snapshot_renderer.dart';

const maxMetadataBytes = 2 * 1024 * 1024;
const maxSourceBytes = 32 * 1024 * 1024;
const maxInventoryPaths = 4096;
const maxOutputBytes = 128 * 1024 * 1024;
const backendErrorLine = 'renderer backend: invalid request\n';

final class BackendRequest {
  const BackendRequest({
    required this.entry,
    required this.admittedAssets,
    required this.source,
  });

  final String entry;
  final List<String> admittedAssets;
  final String source;
}

/// Private standalone-backend framing. This is not a Next/Core wire protocol.
/// Metadata bytes must exactly equal UTF-8 jsonEncode of the fixed-order map
/// `schema`, `entry`, `admittedAssets`; this rejects duplicate keys and all
/// noncanonical spellings without defining a second JSON parser.
Future<BackendRequest> readBackendRequest(Stream<List<int>> input) async {
  final reader = _FrameReader(input);
  try {
    final metadataLength = await reader.readUint32();
    if (metadataLength > maxMetadataBytes) throw const FormatException();
    final metadataBytes = await reader.readExact(metadataLength);
    final decoded = jsonDecode(utf8.decode(metadataBytes));
    if (decoded is! Map<String, dynamic> ||
        decoded.length != 3 ||
        !decoded.containsKey('schema') ||
        !decoded.containsKey('entry') ||
        !decoded.containsKey('admittedAssets')) {
      throw const FormatException();
    }
    final schema = decoded['schema'];
    final entry = decoded['entry'];
    final rawAssets = decoded['admittedAssets'];
    if (schema is! int || schema != 1 ||
        entry is! String || rawAssets is! List<dynamic>) {
      throw const FormatException();
    }
    if (rawAssets.length > maxInventoryPaths ||
        rawAssets.any((asset) => asset is! String)) {
      throw const FormatException();
    }
    final assets = rawAssets.cast<String>();
    final canonical = utf8.encode(jsonEncode(<String, Object>{
      'schema': 1,
      'entry': entry,
      'admittedAssets': assets,
    }));
    if (!_sameBytes(metadataBytes, canonical)) throw const FormatException();

    final sourceLength = await reader.readUint32();
    if (sourceLength > maxSourceBytes) throw const FormatException();
    final sourceBytes = await reader.readExact(sourceLength);
    final source = _decodeSourcePreservingBom(sourceBytes);
    await reader.expectEof();
    return BackendRequest(
      entry: entry,
      admittedAssets: List.unmodifiable(assets),
      source: source,
    );
  } finally {
    await reader.cancel();
  }
}

/// Strictly decodes the source without allowing the codec to consume its BOM.
String _decodeSourcePreservingBom(Uint8List bytes) {
  // Dart's UTF-8 decoder consumes an initial BOM. Prefix ASCII so every BOM,
  // including the source's first U+FEFF, is decoded as authored text.
  final guarded = Uint8List(bytes.length + 1)..[0] = 0x20;
  guarded.setRange(1, guarded.length, bytes);
  return utf8.decode(guarded).substring(1);
}

/// Fully prepares and bounds the response before a caller writes stdout.
Uint8List renderBackendResponse(BackendRequest request) {
  final result = MarkdownSnapshotRenderer.render(
    source: request.source,
    entry: request.entry,
    admittedAssets: request.admittedAssets,
  );
  final metadata = utf8.encode(jsonEncode(<String, Object>{
    'schema': 1,
    'title': result.title,
    'entry': result.entry,
    'assets': result.assets
        .map((asset) => <String, String>{'path': asset.path, 'url': asset.url})
        .toList(growable: false),
  }));
  final total = checkedOutputLength(metadata.length, result.bytes.length);
  final output = Uint8List(total);
  _writeUint32(output, 0, metadata.length);
  output.setRange(4, 4 + metadata.length, metadata);
  final sourceLengthOffset = 4 + metadata.length;
  _writeUint32(output, sourceLengthOffset, result.bytes.length);
  output.setRange(sourceLengthOffset + 4, total, result.bytes);
  return output;
}

/// Includes both four-byte prefixes; equality with the cap is allowed.
int checkedOutputLength(int metadataLength, int htmlLength) {
  final total = 8 + metadataLength + htmlLength;
  if (metadataLength < 0 || htmlLength < 0 || total > maxOutputBytes) {
    throw const FormatException();
  }
  return total;
}

void _writeUint32(Uint8List target, int offset, int value) {
  target[offset] = (value >> 24) & 0xff;
  target[offset + 1] = (value >> 16) & 0xff;
  target[offset + 2] = (value >> 8) & 0xff;
  target[offset + 3] = value & 0xff;
}

bool _sameBytes(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

final class _FrameReader {
  _FrameReader(Stream<List<int>> input) : _iterator = StreamIterator(input);

  final StreamIterator<List<int>> _iterator;
  List<int> _chunk = const [];
  int _offset = 0;
  int _totalConsumed = 0;
  static const _maxRequestBytes = 8 + maxMetadataBytes + maxSourceBytes;

  Future<int> readUint32() async {
    final bytes = await readExact(4);
    return (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
  }

  Future<Uint8List> readExact(int length) async {
    final result = Uint8List(length);
    var written = 0;
    while (written < length) {
      if (_offset == _chunk.length) {
        if (!await _iterator.moveNext()) throw const FormatException();
        _chunk = _iterator.current;
        _offset = 0;
        if (_totalConsumed + _chunk.length > _maxRequestBytes) {
          throw const FormatException();
        }
      }
      final count = _chunk.length - _offset < length - written
          ? _chunk.length - _offset
          : length - written;
      result.setRange(written, written + count, _chunk, _offset);
      written += count;
      _offset += count;
      _totalConsumed += count;
    }
    return result;
  }

  Future<void> expectEof() async {
    if (_offset < _chunk.length) throw const FormatException();
    while (await _iterator.moveNext()) {
      if (_iterator.current.isNotEmpty) throw const FormatException();
    }
  }

  Future<void> cancel() => _iterator.cancel();
}
