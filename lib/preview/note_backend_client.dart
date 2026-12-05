import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import '../markdown/md_snapshot_renderer.dart';
import 'note_preview_snapshot.dart';

/// A Note-private process seam. There is intentionally no production launcher.
///
/// [start] must return a handle synchronously, including while spawn is pending.
/// A synchronous throw must guarantee that no child or retained request exists.
/// Implementations own bounded stream capture and must not substitute Flutter's
/// embedded VM for the separately verified product/extension backend.
abstract interface class NoteBackendTransport {
  NoteBackendRun start(Stream<List<int>> request);
}

abstract interface class NoteBackendRun {
  /// Both getters must return stable futures without throwing synchronously.
  Future<NoteBackendCapture> get completed;

  /// Idempotently requests termination, including a child that spawns late.
  void requestCancel();

  /// Succeeds only after spawn settles, the child is reaped, stdin is closed and
  /// stdout/stderr cleanup is confirmed. Exit or cancellation alone is not proof.
  /// A failure must not release run-owned input or runtime leases.
  Future<void> get cleanedUp;
}

/// Frozen, bounded bytes captured by a transport, not an acceptance receipt.
final class NoteBackendCapture {
  factory NoteBackendCapture({
    required int exitCode,
    required List<int> stdoutBytes,
    List<int> stderrBytes = const [],
    Object? inputError,
  }) {
    final outputLength = stdoutBytes.length;
    final errorLength = stderrBytes.length;
    if (outputLength < 0 || outputLength > NoteBackendFrames.maxOutputBytes ||
        errorLength < 0 || errorLength > maxErrorBytes) {
      throw const FormatException('Backend capture exceeds its byte budget.');
    }
    _checkBytes(stdoutBytes, outputLength);
    _checkBytes(stderrBytes, errorLength);
    return NoteBackendCapture._(
      exitCode,
      _copyBytes(stdoutBytes, outputLength),
      _copyBytes(stderrBytes, errorLength),
      inputError,
    );
  }

  const NoteBackendCapture._(
    this.exitCode,
    this.stdoutBytes,
    this.stderrBytes,
    this.inputError,
  );

  static const int maxErrorBytes = 64 * 1024;

  final int exitCode;
  final Uint8List stdoutBytes;
  final Uint8List stderrBytes;
  final Object? inputError;
}

final class NoteBackendReply {
  const NoteBackendReply._({
    required this.title,
    required this.entry,
    required this.assets,
    required this.htmlUtf8,
  });

  final String title;
  final String entry;
  final List<MarkdownSnapshotAssetUse> assets;
  final List<int> htmlUtf8;
}

/// Codec for tool/renderer's private two-frame format, not the Next wire schema.
///
/// Production code must not import the tool package. Compatibility tests exercise
/// this codec against its existing producer/consumer without changing that code.
abstract final class NoteBackendFrames {
  static const int maxMetadataBytes = 2 * 1024 * 1024;
  static const int maxOutputBytes = 128 * 1024 * 1024;

  /// Validates metadata synchronously; listening emits two frames and then EOF.
  /// The transport must close its child's stdin once this stream completes.
  static Stream<List<int>> encodeRequest(NotePreviewSnapshot snapshot) {
    final metadataObject = <String, Object>{
      'schema': 1,
      'entry': snapshot.entry,
      'admittedAssets': snapshot.admittedAssets.keys.toList(growable: false),
    };
    final json = jsonEncode(metadataObject);
    // JSON is limited to canonical paths and at most 4095 assets. Reject the
    // cheap lower bound before encoding; then enforce the actual UTF-8 budget.
    if (json.length > maxMetadataBytes) {
      throw const FormatException('Backend metadata exceeds its byte budget.');
    }
    final metadata = utf8.encode(json);
    if (metadata.length > maxMetadataBytes) {
      throw const FormatException('Backend metadata exceeds its byte budget.');
    }
    return Stream<List<int>>.fromIterable([
      _prefix(metadata.length),
      UnmodifiableListView<int>(metadata),
      _prefix(snapshot.sourceUtf8.length),
      snapshot.sourceUtf8,
    ]);
  }

  /// Checks a successful capture without rendering or rewriting the HTML.
  static NoteBackendReply decodeResponse(
    NoteBackendCapture capture,
    NotePreviewSnapshot snapshot,
  ) {
    if (capture.exitCode != 0 || capture.stderrBytes.isNotEmpty ||
        capture.inputError != null) {
      throw const FormatException('Backend did not complete successfully.');
    }
    final bytes = capture.stdoutBytes;
    if (bytes.length < 8 || bytes.length > maxOutputBytes) {
      throw const FormatException('Invalid backend response size.');
    }
    final metadataLength = _lengthAt(bytes, 0);
    if (metadataLength > bytes.length - 8) {
      throw const FormatException('Truncated backend metadata.');
    }
    final htmlPrefix = 4 + metadataLength;
    final htmlLength = _lengthAt(bytes, htmlPrefix);
    if (htmlLength != bytes.length - htmlPrefix - 4) {
      throw const FormatException('Truncated or trailing backend HTML.');
    }
    final metadataBytes = Uint8List.sublistView(bytes, 4, htmlPrefix);
    final decoded = jsonDecode(utf8.decode(metadataBytes));
    if (decoded is! Map<String, dynamic> || decoded.length != 4 ||
        decoded['schema'] is! int || decoded['schema'] != 1 ||
        decoded['title'] is! String || decoded['entry'] is! String ||
        decoded['assets'] is! List<dynamic> ||
        decoded['title'] != snapshot.expectedTitle ||
        decoded['entry'] != snapshot.entry) {
      throw const FormatException('Invalid backend response metadata.');
    }
    final rawAssets = decoded['assets'] as List<dynamic>;
    if (rawAssets.length > snapshot.admittedAssets.length) {
      throw const FormatException('Backend returned too many assets.');
    }
    final paths = <String>{};
    final urls = <String>{};
    final assets = <MarkdownSnapshotAssetUse>[];
    for (final rawAsset in rawAssets) {
      if (rawAsset is! Map<String, dynamic> || rawAsset.length != 2 ||
          rawAsset['path'] is! String || rawAsset['url'] is! String) {
        throw const FormatException('Invalid backend asset metadata.');
      }
      final path = rawAsset['path'] as String;
      final url = rawAsset['url'] as String;
      if (!snapshot.admittedAssets.containsKey(path) || !paths.add(path) ||
          !urls.add(url) || url != MarkdownSnapshotRenderer.assetUrlFor(path)) {
        throw const FormatException('Backend asset is not in this snapshot.');
      }
      assets.add(MarkdownSnapshotAssetUse(path: path, url: url));
    }
    final canonical = utf8.encode(jsonEncode(<String, Object>{
      'schema': 1,
      'title': snapshot.expectedTitle,
      'entry': snapshot.entry,
      'assets': assets.map((asset) => <String, String>{
        'path': asset.path,
        'url': asset.url,
      }).toList(growable: false),
    }));
    if (!_sameBytes(metadataBytes, canonical)) {
      throw const FormatException('Noncanonical backend response metadata.');
    }
    final html = Uint8List.sublistView(bytes, htmlPrefix + 4);
    // Strict UTF-8 validation is not a second sanitizer or renderer. A typed
    // view avoids expanding up to 128 MiB of bytes into a boxed integer list.
    utf8.decode(html);
    return NoteBackendReply._(
      title: snapshot.expectedTitle,
      entry: snapshot.entry,
      assets: List.unmodifiable(assets),
      htmlUtf8: UnmodifiableListView<int>(Uint8List.fromList(html)),
    );
  }

  static List<int> _prefix(int length) => List<int>.unmodifiable([
    (length >> 24) & 255,
    (length >> 16) & 255,
    (length >> 8) & 255,
    length & 255,
  ]);

  static int _lengthAt(List<int> bytes, int offset) =>
      (bytes[offset] << 24) | (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) | bytes[offset + 3];

  static bool _sameBytes(List<int> left, List<int> right) {
    if (left.length != right.length) return false;
    for (var i = 0; i < left.length; i++) {
      if (left[i] != right[i]) return false;
    }
    return true;
  }
}

void _checkBytes(List<int> bytes, int length) {
  if (bytes.length != length) {
    throw const FormatException('Backend capture changed while freezing.');
  }
  for (var i = 0; i < length; i++) {
    final byte = bytes[i];
    if (byte < 0 || byte > 255) {
      throw const FormatException('Backend capture must contain bytes 0..255.');
    }
  }
  if (bytes.length != length) {
    throw const FormatException('Backend capture changed while freezing.');
  }
}

Uint8List _copyBytes(List<int> bytes, int length) {
  if (bytes.length != length) {
    throw const FormatException('Backend capture changed while freezing.');
  }
  final copy = Uint8List(length);
  for (var i = 0; i < length; i++) {
    final byte = bytes[i];
    if (byte < 0 || byte > 255) {
      throw const FormatException('Backend capture must contain bytes 0..255.');
    }
    copy[i] = byte;
  }
  if (bytes.length != length) {
    throw const FormatException('Backend capture changed while freezing.');
  }
  return copy.asUnmodifiableView();
}
