import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../../lib/markdown/md_snapshot_renderer.dart';
import '../src/backend_protocol.dart';
import 'corpus.dart';
import 'process_runner.dart';

Future<void> main() async {
  require(
    Platform.environment['GITHUB_ACTIONS'] == 'true' &&
        Platform.environment['RUNNER_ENVIRONMENT'] == 'github-hosted',
    'Run backend process checks only on a GitHub-hosted runner.',
  );
  final directory = File.fromUri(Platform.script).parent.parent.path;
  await Directory('$directory/build/renderer').create(recursive: true);
  final kernel = '$directory/build/renderer/backend.dill';
  final compilation = await runDartChild(
    ['compile', 'kernel', 'bin/render_snapshot.dart', '-o', kernel],
    Uint8List(0),
    directory: directory,
    deadline: const Duration(minutes: 2),
    outputLimit: 1024 * 1024,
  );
  require(!compilation.timedOut && compilation.code == 0, 'Kernel compile failed: '
      '${utf8.decode(compilation.error)}${utf8.decode(compilation.output)}');

  for (final fixture in corpus) {
    final direct = MarkdownSnapshotRenderer.render(
      source: fixture.source,
      entry: fixture.entry,
      admittedAssets: fixture.admittedAssets,
    );
    final expectedMetadata = <String, Object>{
      'schema': 1,
      'title': direct.title,
      'entry': direct.entry,
      'assets': direct.assets.map((asset) => <String, String>{
        'path': asset.path,
        'url': asset.url,
      }).toList(growable: false),
    };
    final child = await runDartChild(
      [kernel],
      request(fixture.source, fixture.entry, fixture.admittedAssets),
      directory: directory,
    );
    require(!child.timedOut && child.code == 0 &&
        child.error.isEmpty && child.inputError == null,
        '${fixture.id}: backend process failed');
    require(sameBytes(child.output, frame(
      utf8.encode(jsonEncode(expectedMetadata)), direct.bytes,
    )), '${fixture.id}: exact framed response differs');
    final (actualMetadata, actualHtml) = decodeResponse(child.output);
    require(jsonEncode(actualMetadata) == jsonEncode(expectedMetadata),
        '${fixture.id}: exact metadata mismatch');
    require(sameBytes(actualHtml, direct.bytes), '${fixture.id}: HTML bytes differ');
    checkCorpus(fixture, Map<String, dynamic>.from(expectedMetadata), direct.bytes);
    checkCorpus(fixture, actualMetadata, actualHtml);
  }
  await checkInvalidFrames(kernel, directory);
  await checkTocExpansionBudget(kernel, directory);
  await checkLimits(kernel, directory);
  stdout.writeln('Host Kernel subprocess parity: C01-C08 and framing checks passed.');
}

Uint8List request(String source, String entry, List<String> assets) => frame(
  utf8.encode(jsonEncode(<String, Object>{
    'schema': 1, 'entry': entry, 'admittedAssets': assets,
  })),
  utf8.encode(source),
);

Uint8List frame(List<int> metadata, List<int> source) => Uint8List.fromList([
  ...uint32(metadata.length), ...metadata, ...uint32(source.length), ...source,
]);

List<int> uint32(int value) => [
  (value >> 24) & 255, (value >> 16) & 255, (value >> 8) & 255, value & 255,
];

(Map<String, dynamic>, Uint8List) decodeResponse(Uint8List bytes) {
  require(bytes.length >= 8, 'truncated response');
  final data = ByteData.sublistView(bytes);
  final metadataLength = data.getUint32(0, Endian.big);
  require(4 + metadataLength + 4 <= bytes.length, 'truncated response metadata');
  final htmlLength = data.getUint32(4 + metadataLength, Endian.big);
  require(bytes.length == 8 + metadataLength + htmlLength, 'response framing');
  require(bytes.length <= maxOutputBytes, 'response exceeds total output cap');
  final decoded = jsonDecode(utf8.decode(bytes.sublist(4, 4 + metadataLength)));
  require(decoded is Map<String, dynamic>, 'response metadata is not an object');
  return (
    decoded as Map<String, dynamic>,
    Uint8List.sublistView(bytes, 8 + metadataLength),
  );
}

bool sameBytes(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

Future<void> checkInvalidFrames(String kernel, String directory) async {
  final metadata = utf8.encode(
    '{"schema":1,"entry":"doc.md","admittedAssets":[]}',
  );
  final valid = frame(metadata, utf8.encode('# valid\n'));
  final cases = <String, List<int>>{
    'missing metadata prefix': [],
    'truncated metadata prefix': [0, 0, 0],
    'empty metadata': frame([], []),
    'truncated metadata': [...uint32(metadata.length), ...metadata.take(3)],
    'missing source prefix': [...uint32(metadata.length), ...metadata],
    'truncated source prefix': [...uint32(metadata.length), ...metadata, 0, 0],
    'truncated source': valid.sublist(0, valid.length - 1),
    'trailing bytes': [...valid, 0],
    'oversize metadata': uint32(maxMetadataBytes + 1),
    'maximum unsigned metadata length': uint32(0xffffffff),
    'oversize source': [
      ...uint32(metadata.length), ...metadata, ...uint32(maxSourceBytes + 1),
    ],
    'invalid metadata UTF-8': frame([0xff], []),
    'overlong source UTF-8': frame(metadata, [0xc0, 0x80]),
    'surrogate source UTF-8': frame(metadata, [0xed, 0xa0, 0x80]),
    'truncated source UTF-8': frame(metadata, [0xe4, 0xb8]),
    'entry traversal': request('', '../doc.md', []),
    'absolute entry': request('', '/doc.md', []),
    'NUL entry': request('', 'doc\u0000.md', []),
    'surrogate entry': frame(utf8.encode(
      r'{"schema":1,"entry":"doc\ud800.md","admittedAssets":[]}',
    ), []),
    'invalid extension': request('', 'doc.txt', []),
    'inventory traversal': request('', 'doc.md', ['../x.png']),
    'inventory backslash': request('', 'doc.md', [r'img\x.png']),
    'inventory NUL': request('', 'doc.md', ['img/\u0000.png']),
    'too many assets': request('', 'doc.md', List.filled(4097, 'a.png')),
  };
  for (final raw in <String>[
    '{"schema":1,"schema":1,"entry":"doc.md","admittedAssets":[]}',
    '\uFEFF${utf8.decode(metadata)}',
    r'{"schema":1,"\u0073chema":1,"entry":"doc.md","admittedAssets":[]}',
    '{"schema":1,"entry":"bad.md","entry":"doc.md","admittedAssets":[]}',
    '{ "schema":1,"entry":"doc.md","admittedAssets":[]}',
    '{"entry":"doc.md","schema":1,"admittedAssets":[]}',
    '{"schema":1.0,"entry":"doc.md","admittedAssets":[]}',
    '{"schema":1e0,"entry":"doc.md","admittedAssets":[]}',
    '{"schema":true,"entry":"doc.md","admittedAssets":[]}',
    '{"schema":1,"entry":"doc.md","admittedAssets":[],"extra":null}',
    '{"schema":1,"entry":"doc.md"}',
    '{"schema":1,"entry":1,"admittedAssets":[]}',
    '{"schema":1,"entry":"doc.md","admittedAssets":[1]}',
    '{"schema":1,"entry":"doc.md","admittedAssets":{}}',
    '{"schema":1,"entry":"doc.md","admittedAssets":[}',
    '[]',
  ]) {
    cases['metadata $raw'] = frame(utf8.encode(raw), []);
  }
  for (final item in cases.entries) {
    final child = await runDartChild(
      [kernel], Uint8List.fromList(item.value), directory: directory,
    );
    require(!child.timedOut && child.code != 0,
        '${item.key}: expected prompt failure');
    require(child.output.isEmpty, '${item.key}: stdout must be empty');
    require(utf8.decode(child.error) == backendErrorLine,
        '${item.key}: expected fixed single-line stderr');
  }
}

Future<void> checkTocExpansionBudget(String kernel, String directory) async {
  // Small source, quadratic generated TOC size: reject before allocating TOC nodes.
  final source = <String>[
    ...List<String>.filled(2048, '[TOC]'),
    ...List<String>.generate(2048, (index) => '# Heading $index'),
  ].join('\n\n');
  final child = await runDartChild(
    [kernel], request(source, 'toc-budget.md', const []), directory: directory,
  );
  require(!child.timedOut && child.code != 0,
      '2048x2048 TOC expansion must fail promptly');
  require(child.output.isEmpty,
      'over-budget TOC expansion must produce zero stdout');
  require(utf8.decode(child.error) == backendErrorLine,
      'over-budget TOC expansion must emit the fixed diagnostic');
}

Future<void> checkLimits(String kernel, String directory) async {
  // Test parser boundaries without rendering huge Markdown or HTML documents.
  final empty = request('', '', []);
  final exactEntry = 'a' * (maxMetadataBytes - (empty.length - 8));
  final parsedMetadata = await readBackendRequest(Stream<List<int>>.value(
    request('', exactEntry, []),
  ));
  require(parsedMetadata.entry == exactEntry, 'exact metadata cap rejected');
  final source = Uint8List(maxSourceBytes)..fillRange(0, maxSourceBytes, 0x61);
  final metadata = utf8.encode(
    '{"schema":1,"entry":"doc.md","admittedAssets":[]}',
  );
  final parsedSource = await readBackendRequest(Stream<List<int>>.fromIterable([
    uint32(metadata.length), metadata, uint32(source.length), source,
  ]));
  require(parsedSource.source.length == maxSourceBytes, 'exact source cap rejected');
  final assets = List<String>.filled(maxInventoryPaths, 'img/a.png');
  final parsedAssets = await readBackendRequest(Stream<List<int>>.value(
    request('', 'doc.md', assets),
  ));
  require(parsedAssets.admittedAssets.length == maxInventoryPaths,
      'exact inventory cap rejected');
  const bomSource = '\uFEFF---\ntitle: "BOM 标题"\n---\n\n# BOM 正文\n';
  final parsedBom = await readBackendRequest(Stream<List<int>>.value(
    request(bomSource, 'bom.md', []),
  ));
  require(parsedBom.source == bomSource, 'leading source BOM was consumed');
  const doubledBom = '\uFEFF\uFEFF正文';
  final parsedDoubledBom = await readBackendRequest(Stream<List<int>>.value(
    request(doubledBom, 'bom.md', []),
  ));
  require(parsedDoubledBom.source == doubledBom, 'repeated source BOM changed');
  final byteFrames = request('# chunks\n', 'chunks.md', []);
  final withEmptyChunks = await readBackendRequest(Stream<List<int>>.fromIterable([
    const <int>[],
    ...byteFrames.map((byte) => [byte]),
    const <int>[],
  ]));
  require(withEmptyChunks.source == '# chunks\n', 'empty stream chunks rejected');
  require(checkedOutputLength(0, maxOutputBytes - 8) == maxOutputBytes,
      'exact output cap must include both prefixes');
  var rejected = false;
  try {
    checkedOutputLength(0, maxOutputBytes - 7);
  } on FormatException {
    rejected = true;
  }
  require(rejected, 'output one byte above cap was accepted');

  // A full request without EOF must wait, with no response or diagnostic.
  final waiting = await runDartChild(
    [kernel], request('', 'doc.md', []), directory: directory,
    closeInput: false, deadline: const Duration(seconds: 5),
  );
  require(waiting.timedOut, 'request without EOF did not wait for caller');
  require(waiting.output.isEmpty && waiting.error.isEmpty,
      'request without EOF emitted output before validation completed');
}
