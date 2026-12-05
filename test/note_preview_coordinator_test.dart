import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/markdown/md_snapshot_renderer.dart';
import 'package:qfli_note/preview/note_backend_client.dart';
import 'package:qfli_note/preview/note_preview_coordinator.dart';
import 'package:qfli_note/preview/note_preview_snapshot.dart';

void main() {
  test('deadlines must be positive', () {
    for (final duration in [Duration.zero, const Duration(seconds: -1)]) {
      expect(
        () => NotePreviewCoordinator(
          transport: _FakeTransport(), renderTimeout: duration,
        ),
        throwsArgumentError,
      );
      expect(
        () => NotePreviewCoordinator(
          transport: _FakeTransport(), cleanupTimeout: duration,
        ),
        throwsArgumentError,
      );
    }
  });

  testWidgets('publishes only after capture and actual cleanup', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final run = transport.runs.single;
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(coordinator.current, isNull);
    var settled = false;
    ticket.result.then((_) => settled = true);
    await tester.pump();
    expect(settled, isFalse);
    run.cleanup.complete();
    await tester.pump();
    final document = (await ticket.result)!;
    expect(document, same(coordinator.current));
    expect(document.generation, ticket.generation);
    expect(document.title, 'a');
    expect(document.entry, 'a.md');
    expect(document.htmlUtf8, utf8.encode('<!DOCTYPE html>\r\n<p>exact bytes</p>'));
    expect(document.isActive, isTrue);
    await coordinator.dispose();
    expect(document.isActive, isFalse);
    expect(document.htmlUtf8, isNull);
    expect(coordinator.current, isNull);
  });

  testWidgets('cleanup before output still cannot publish', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final run = transport.runs.single;
    run.cleanup.complete();
    await tester.pump();
    expect(coordinator.current, isNull);
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(await ticket.result, same(coordinator.current));
    await coordinator.dispose();
  });

  testWidgets('replacement revokes bytes synchronously', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final snapshot = _snapshot('a.md', assets: const {'img/a.png': [1, 2]});
    final first = coordinator.replace(snapshot);
    transport.runs[0].output.complete(_capture(snapshot, used: ['img/a.png']));
    transport.runs[0].cleanup.complete();
    await tester.pump();
    final old = (await first.result)!;
    expect(old.assetBytesFor('assets/img/a.png'), [1, 2]);
    final second = coordinator.replace(_snapshot('b.md'));
    expect(old.isActive, isFalse);
    expect(old.htmlUtf8, isNull);
    expect(old.assetBytesFor('assets/img/a.png'), isNull);
    expect(coordinator.current, isNull);
    final cancelled = coordinator.cancel();
    transport.runs[1].cleanup.complete();
    await tester.pump();
    await cancelled;
    expect(await second.result, isNull);
    // A late result remains observed after cleanup and cannot restore the page.
    transport.runs[1].output.complete(_capture(_snapshot('b.md')));
    await tester.pump();
    expect(coordinator.current, isNull);
    await coordinator.dispose();
  });

  testWidgets('coalesces pending replacements and waits for old cleanup', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final a = _snapshot('a.md');
    final c = _snapshot('c.md');
    final first = coordinator.replace(a);
    final oldRun = transport.runs.single;
    final second = coordinator.replace(_snapshot('b.md'));
    final third = coordinator.replace(c);
    expect(oldRun.cancelRequests, 1);
    expect(transport.runs, hasLength(1));
    expect(await second.result, isNull);
    oldRun.output.complete(_capture(a));
    await tester.pump();
    expect(coordinator.current, isNull);
    expect(transport.runs, hasLength(1));
    oldRun.cleanup.complete();
    await tester.pump();
    expect(await first.result, isNull);
    expect(transport.runs, hasLength(2));
    final requestChunks = await transport.requests[1].toList();
    expect(utf8.decode(requestChunks[1]), contains('"entry":"c.md"'));
    final latest = transport.runs.last;
    latest.output.complete(_capture(c));
    latest.cleanup.complete();
    await tester.pump();
    expect((await third.result)!.entry, 'c.md');
    await coordinator.dispose();
  });

  testWidgets('cancel before delayed startup completion owns the same handle', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final run = transport.runs.single;
    var cancelled = false;
    final cancellation = coordinator.cancel().then((_) => cancelled = true);
    expect(run.cancelRequests, 1);
    await tester.pump();
    expect(cancelled, isFalse);
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(cancelled, isFalse);
    expect(coordinator.current, isNull);
    run.cleanup.complete();
    await tester.pump();
    await cancellation;
    expect(await ticket.result, isNull);
    expect(coordinator.cleanupBlocked, isFalse);
    await coordinator.dispose();
  });

  testWidgets('repeated cancellation and disposal are idempotent', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    final run = transport.runs.single;
    final cancelOne = coordinator.cancel();
    final cancelTwo = coordinator.cancel();
    final disposeOne = coordinator.dispose();
    final disposeTwo = coordinator.dispose();
    expect(disposeOne, same(disposeTwo));
    expect(run.cancelRequests, 1);
    expect(() => coordinator.replace(_snapshot('b.md')), throwsStateError);
    run.cleanup.complete();
    await tester.pump();
    await Future.wait([cancelOne, cancelTwo, disposeOne, disposeTwo]);
    expect(await ticket.result, isNull);
    run.output.completeError(StateError('late spawn/output failure'));
    await tester.pump();
    expect(coordinator.current, isNull);
    expect(transport.runs, hasLength(1));
  });

  testWidgets('nonzero output waits for cleanup before reporting failure', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    final failed = expectLater(ticket.result, throwsFormatException);
    final run = transport.runs.single;
    run.output.complete(NoteBackendCapture(exitCode: 2, stdoutBytes: const []));
    await tester.pump();
    expect(run.cancelRequests, 1);
    expect(coordinator.current, isNull);
    run.cleanup.complete();
    await tester.pump();
    await failed;
    await coordinator.dispose();
  });

  testWidgets('transport completion errors also require actual cleanup', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    final failure = StateError('capture');
    final failed = expectLater(ticket.result, throwsA(same(failure)));
    final run = transport.runs.single;
    run.output.completeError(failure);
    await tester.pump();
    expect(run.cancelRequests, 1);
    run.cleanup.complete();
    await tester.pump();
    await failed;
    await coordinator.dispose();
  });

  testWidgets('malformed response never becomes a published document', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    final failed = expectLater(ticket.result, throwsFormatException);
    transport.runs.single.output.complete(
      NoteBackendCapture(exitCode: 0, stdoutBytes: const [0, 0, 0, 0]),
    );
    transport.runs.single.cleanup.complete();
    await tester.pump();
    await failed;
    expect(coordinator.current, isNull);
    expect(coordinator.cleanupBlocked, isFalse);
    await coordinator.dispose();
  });

  testWidgets('render timeout uses fake time and waits for cleanup', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(
      transport: transport,
      renderTimeout: const Duration(seconds: 5),
      cleanupTimeout: const Duration(seconds: 2),
    );
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final failed = expectLater(ticket.result, throwsA(isA<TimeoutException>()));
    final run = transport.runs.single;
    await tester.pump(const Duration(seconds: 4));
    expect(run.cancelRequests, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(run.cancelRequests, 1);
    expect(coordinator.current, isNull);
    run.cleanup.complete();
    await tester.pump();
    await failed;
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(coordinator.current, isNull);
    await coordinator.dispose();
  });

  testWidgets('render deadline covers cleanup before delayed capture too', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(
      transport: transport, renderTimeout: const Duration(seconds: 1),
    );
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final failed = expectLater(ticket.result, throwsA(isA<TimeoutException>()));
    final run = transport.runs.single;
    run.cleanup.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await failed;
    expect(run.cancelRequests, 0);
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(coordinator.current, isNull);
    await coordinator.dispose();
  });

  testWidgets('cleanup timeout blocks all future launches, observing late cleanup', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(
      transport: transport, cleanupTimeout: const Duration(seconds: 2),
    );
    final snapshot = _snapshot('a.md');
    final first = coordinator.replace(snapshot);
    final second = coordinator.replace(_snapshot('b.md'));
    final firstFailed = expectLater(first.result, throwsA(isA<TimeoutException>()));
    final secondFailed = expectLater(second.result, throwsA(isA<TimeoutException>()));
    final run = transport.runs.single;
    await tester.pump(const Duration(seconds: 2));
    await firstFailed;
    await secondFailed;
    expect(coordinator.cleanupBlocked, isTrue);
    expect(transport.runs, hasLength(1));
    expect(() => coordinator.replace(_snapshot('c.md')), throwsStateError);
    await expectLater(coordinator.cancel(), throwsA(isA<TimeoutException>()));
    // The old run and its immutable request remain leased, not discarded merely
    // because a deadline elapsed. A real transport can still finish its input.
    final chunks = await transport.requests.single.toList();
    expect(chunks.last, snapshot.sourceUtf8);
    run.output.complete(_capture(snapshot));
    run.cleanup.complete();
    await tester.pump();
    expect(coordinator.cleanupBlocked, isTrue);
    expect(coordinator.current, isNull);
    expect(transport.runs, hasLength(1));
    await coordinator.dispose();
  });

  testWidgets('successful capture without cleanup also times out closed', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(
      transport: transport, cleanupTimeout: const Duration(seconds: 1),
    );
    final snapshot = _snapshot('a.md');
    final ticket = coordinator.replace(snapshot);
    final failed = expectLater(ticket.result, throwsA(isA<TimeoutException>()));
    final run = transport.runs.single;
    run.output.complete(_capture(snapshot));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await failed;
    expect(coordinator.cleanupBlocked, isTrue);
    expect(run.cancelRequests, 1);
    expect(coordinator.current, isNull);
    run.cleanup.complete();
    await tester.pump();
    await coordinator.dispose();
  });

  testWidgets('cleanup rejection retains quarantine and rejects pending work', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final snapshot = _snapshot('a.md');
    final first = coordinator.replace(snapshot);
    final second = coordinator.replace(_snapshot('b.md'));
    final error = StateError('pipes still open');
    final firstFailed = expectLater(first.result, throwsA(same(error)));
    final secondFailed = expectLater(second.result, throwsA(same(error)));
    final run = transport.runs.single;
    run.cleanup.completeError(error);
    await tester.pump();
    await firstFailed;
    await secondFailed;
    expect(coordinator.cleanupBlocked, isTrue);
    expect(() => coordinator.replace(_snapshot('c.md')), throwsStateError);
    run.output.complete(_capture(snapshot));
    await tester.pump();
    expect(coordinator.current, isNull);
    expect(transport.runs, hasLength(1));
    await expectLater(coordinator.dispose(), throwsA(same(error)));
  });

  testWidgets('cancellation errors do not manufacture a released lease', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    final run = transport.runs.single;
    final error = StateError('cancel transport failed');
    run.cancelError = error;
    final failed = expectLater(ticket.result, throwsA(same(error)));
    await expectLater(coordinator.cancel(), throwsA(same(error)));
    await failed;
    expect(coordinator.cleanupBlocked, isTrue);
    expect(run.cancelRequests, 1);
    run.cleanup.complete();
    await tester.pump();
    expect(coordinator.current, isNull);
    await coordinator.dispose();
  });

  testWidgets('synchronous start failure cannot leave a timer or fake cleanup', (tester) async {
    final transport = _FakeTransport()..startError = StateError('no child');
    final coordinator = NotePreviewCoordinator(transport: transport);
    final ticket = coordinator.replace(_snapshot('a.md'));
    await expectLater(ticket.result, throwsA(same(transport.startError)));
    expect(coordinator.current, isNull);
    expect(coordinator.cleanupBlocked, isFalse);
    expect(transport.runs, isEmpty);
    await coordinator.dispose();
    await tester.pump(const Duration(minutes: 1));
  });

  testWidgets('cancel during synchronous start is applied once handle returns', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    Future<void>? cancellation;
    transport.onStart = () => cancellation = coordinator.cancel();
    final ticket = coordinator.replace(_snapshot('a.md'));
    final run = transport.runs.single;
    expect(run.cancelRequests, 1);
    run.cleanup.complete();
    await tester.pump();
    await cancellation!;
    expect(await ticket.result, isNull);
    expect(coordinator.current, isNull);
    await coordinator.dispose();
  });

  testWidgets('reentrant replacement waits until the old start returns', (tester) async {
    final transport = _FakeTransport();
    final coordinator = NotePreviewCoordinator(transport: transport);
    NotePreviewTicket? replacement;
    transport.onStart = () {
      transport.onStart = null;
      replacement = coordinator.replace(_snapshot('b.md'));
      throw StateError('startup failed without a child');
    };
    final original = coordinator.replace(_snapshot('a.md'));
    final failed = expectLater(original.result, throwsStateError);
    await tester.pump();
    await failed;
    expect(transport.runs, hasLength(1));
    final latest = transport.runs.single;
    latest.output.complete(_capture(_snapshot('b.md')));
    latest.cleanup.complete();
    await tester.pump();
    expect((await replacement!.result)!.entry, 'b.md');
    await coordinator.dispose();
  });

  testWidgets('documents expose only exact used assets and isolate owners', (tester) async {
    final firstTransport = _FakeTransport();
    final secondTransport = _FakeTransport();
    final firstCoordinator = NotePreviewCoordinator(transport: firstTransport);
    final secondCoordinator = NotePreviewCoordinator(transport: secondTransport);
    final snapshot = _snapshot('a.md', assets: const {
      'one/a.png': [1], 'two/a.png': [2], 'img/%00.png': [3], 'unused.png': [4],
    });
    final first = firstCoordinator.replace(snapshot);
    final otherSnapshot = _snapshot('b.md', assets: const {'other.png': [9]});
    final second = secondCoordinator.replace(otherSnapshot);
    firstTransport.runs.single.output.complete(_capture(snapshot, used: [
      'one/a.png', 'two/a.png', 'img/%00.png',
    ]));
    firstTransport.runs.single.cleanup.complete();
    secondTransport.runs.single.output.complete(_capture(otherSnapshot, used: ['other.png']));
    secondTransport.runs.single.cleanup.complete();
    await tester.pump();
    final a = (await first.result)!;
    final b = (await second.result)!;
    expect(a.assetBytesFor('assets/one/a.png'), [1]);
    expect(a.assetBytesFor('assets/two/a.png'), [2]);
    expect(a.assetBytesFor('assets/img/%2500.png'), [3]);
    expect(a.assetBytesFor('assets/img/%00.png'), isNull);
    expect(a.assetBytesFor('a.png'), isNull);
    expect(a.assetBytesFor('assets/unused.png'), isNull);
    expect(a.assetBytesFor('assets/other.png'), isNull);
    expect(b.assetBytesFor('assets/one/a.png'), isNull);
    expect(() => a.assetBytesFor('assets/one/a.png')![0] = 8, throwsUnsupportedError);
    await firstCoordinator.cancel();
    expect(a.isActive, isFalse);
    expect(b.isActive, isTrue);
    await firstCoordinator.dispose();
    await secondCoordinator.dispose();
  });
}

NotePreviewSnapshot _snapshot(String entry, {Map<String, List<int>> assets = const {}}) =>
    NotePreviewSnapshot.fromAdmittedBytes(
      entry: entry,
      sourceUtf8: utf8.encode('# captured unsaved\r\n'),
      admittedAssets: assets,
    );

NoteBackendCapture _capture(NotePreviewSnapshot snapshot, {List<String> used = const []}) {
  final metadata = utf8.encode(jsonEncode(<String, Object>{
    'schema': 1,
    'title': snapshot.expectedTitle,
    'entry': snapshot.entry,
    'assets': used.map((path) => <String, String>{
      'path': path, 'url': MarkdownSnapshotRenderer.assetUrlFor(path),
    }).toList(),
  }));
  final html = utf8.encode('<!DOCTYPE html>\r\n<p>exact bytes</p>');
  List<int> prefix(int length) => [
    (length >> 24) & 255, (length >> 16) & 255,
    (length >> 8) & 255, length & 255,
  ];
  return NoteBackendCapture(exitCode: 0, stdoutBytes: Uint8List.fromList([
    ...prefix(metadata.length), ...metadata, ...prefix(html.length), ...html,
  ]));
}

final class _FakeTransport implements NoteBackendTransport {
  final runs = <_FakeRun>[];
  final requests = <Stream<List<int>>>[];
  Object? startError;
  void Function()? onStart;

  @override
  NoteBackendRun start(Stream<List<int>> request) {
    final error = startError;
    if (error != null) throw error;
    onStart?.call();
    final run = _FakeRun();
    runs.add(run);
    requests.add(request);
    return run;
  }
}

final class _FakeRun implements NoteBackendRun {
  final output = Completer<NoteBackendCapture>();
  final cleanup = Completer<void>();
  int cancelRequests = 0;
  Object? cancelError;

  @override
  Future<NoteBackendCapture> get completed => output.future;
  @override
  Future<void> get cleanedUp => cleanup.future;
  @override
  void requestCancel() {
    cancelRequests++;
    final error = cancelError;
    if (error != null) throw error;
  }
}
