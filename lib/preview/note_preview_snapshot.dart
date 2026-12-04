import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../markdown/md_snapshot_renderer.dart';

/// An in-memory copy of source and resource bytes already admitted by its owner.
///
/// This is not a filesystem collector or an authorization check. The caller owns
/// MIME admission, no-follow access and capture completeness. No original path,
/// provider URI, renderer option or runtime selection belongs in this value.
final class NotePreviewSnapshot {
  factory NotePreviewSnapshot.fromAdmittedBytes({
    required String entry,
    required List<int> sourceUtf8,
    Map<String, List<int>> admittedAssets = const {},
  }) {
    // Check every size before copying bytes or decoding source. Count the entry
    // once, independently of the backend's path-only inventory limit.
    final sourceLength = sourceUtf8.length;
    if (sourceLength < 0 || sourceLength > maxTotalBytes) {
      throw const FormatException('Preview source exceeds the byte budget.');
    }
    if (admittedAssets.length >= maxFiles) {
      throw const FormatException('Preview snapshot exceeds the file budget.');
    }
    _validateEntry(entry);
    final pending = <({String path, List<int> bytes, int length})>[];
    var totalBytes = sourceLength;
    for (final asset in admittedAssets.entries) {
      if (pending.length >= maxFiles - 1) {
        throw const FormatException('Preview snapshot exceeds the file budget.');
      }
      _validateAssetPath(asset.key);
      if (asset.key == entry) {
        throw const FormatException('A preview asset cannot replace the entry.');
      }
      final length = asset.value.length;
      if (length < 0 || length > maxTotalBytes - totalBytes) {
        throw const FormatException('Preview snapshot exceeds the byte budget.');
      }
      totalBytes += length;
      pending.add((path: asset.key, bytes: asset.value, length: length));
    }
    if (pending.length != admittedAssets.length) {
      throw const FormatException('Preview inventory changed during capture.');
    }
    _checkBytes(sourceUtf8, sourceLength);
    for (final asset in pending) {
      _checkBytes(asset.bytes, asset.length);
    }

    final frozenSource = _copyBytes(sourceUtf8, sourceLength);
    // Dart consumes one initial UTF-8 BOM. Restore that scalar for the shared
    // title rule, without ever changing the stored source or its framed bytes.
    final hasBom = frozenSource.length >= 3 &&
        frozenSource[0] == 0xef &&
        frozenSource[1] == 0xbb &&
        frozenSource[2] == 0xbf;
    final decoded = utf8.decode(frozenSource);
    final source = hasBom ? '\uFEFF$decoded' : decoded;
    final title = MarkdownSnapshotRenderer.titleFor(source: source, entry: entry);
    final frozenAssets = <String, List<int>>{};
    for (final asset in pending) {
      frozenAssets[asset.path] = _copyBytes(asset.bytes, asset.length);
    }
    return NotePreviewSnapshot._(
      entry: entry,
      sourceUtf8: frozenSource,
      admittedAssets: Map<String, List<int>>.unmodifiable(frozenAssets),
      totalBytes: totalBytes,
      expectedTitle: title,
    );
  }

  const NotePreviewSnapshot._({
    required this.entry,
    required this.sourceUtf8,
    required this.admittedAssets,
    required this.totalBytes,
    required this.expectedTitle,
  });

  static const int maxTotalBytes = 32 * 1024 * 1024;
  static const int maxFiles = 4096;

  final String entry;
  final List<int> sourceUtf8;
  final Map<String, List<int>> admittedAssets;
  final int totalBytes;
  final String expectedTitle;

  static void _validateEntry(String entry) {
    if (entry.length > MarkdownSnapshotRenderer.maxPathBytes) {
      throw const FormatException('Preview entry exceeds the path budget.');
    }
    MarkdownSnapshotRenderer.validateEntry(entry);
  }

  static void _validateAssetPath(String path) {
    if (path.length > MarkdownSnapshotRenderer.maxPathBytes) {
      throw const FormatException('Preview asset exceeds the path budget.');
    }
    MarkdownSnapshotRenderer.validatePath(path, what: 'Preview asset');
  }

  static void _checkBytes(List<int> bytes, int length) {
    if (bytes.length != length) {
      throw const FormatException('Preview bytes changed during capture.');
    }
    for (var i = 0; i < length; i++) {
      final byte = bytes[i];
      if (byte < 0 || byte > 255) {
        throw const FormatException('Preview bytes must be in 0..255.');
      }
    }
    if (bytes.length != length) {
      throw const FormatException('Preview bytes changed during capture.');
    }
  }

  static List<int> _copyBytes(List<int> bytes, int length) {
    if (bytes.length != length) {
      throw const FormatException('Preview bytes changed during capture.');
    }
    final copy = Uint8List(length);
    for (var i = 0; i < length; i++) {
      final byte = bytes[i];
      if (byte < 0 || byte > 255) {
        throw const FormatException('Preview bytes must be in 0..255.');
      }
      copy[i] = byte;
    }
    if (bytes.length != length) {
      throw const FormatException('Preview bytes changed during capture.');
    }
    return UnmodifiableListView<int>(copy);
  }
}
