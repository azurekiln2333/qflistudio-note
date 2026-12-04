import 'dart:async';

import 'note_backend_client.dart';
import 'note_preview_snapshot.dart';

/// A generation-owned result. Revocation denies subsequent reads through this
/// object; it cannot erase bytes a cooperating caller has already copied.
final class NotePreviewDocument {
  NotePreviewDocument._(
    this.generation,
    NoteBackendReply reply,
    NotePreviewSnapshot snapshot,
  ) : title = reply.title,
      entry = reply.entry,
      _htmlUtf8 = reply.htmlUtf8,
      _assets = Map<String, List<int>>.unmodifiable({
        for (final asset in reply.assets)
          asset.url: snapshot.admittedAssets[asset.path]!,
      });

  final int generation;
  final String title;
  final String entry;
  List<int>? _htmlUtf8;
  Map<String, List<int>>? _assets;

  bool get isActive => _htmlUtf8 != null;
  List<int>? get htmlUtf8 => _htmlUtf8;

  /// Exact generated relative URL only. No decoding, basename or path fallback.
  List<int>? assetBytesFor(String exactRelativeUrl) =>
      _assets?[exactRelativeUrl];

  void _revoke() {
    _htmlUtf8 = null;
    _assets = null;
  }
}

final class NotePreviewTicket {
  NotePreviewTicket._(this.generation) {
    _observeError(_result.future);
  }

  final int generation;
  final _result = Completer<NotePreviewDocument?>();

  /// Null means superseded/cancelled, not successful execution or cleanup.
  /// An error reports a real backend, validation, deadline or cleanup failure.
  Future<NotePreviewDocument?> get result => _result.future;
}

/// Detached Note-private snapshot/backend ownership. No UI, files or launcher.
///
/// There is at most one active run and one latest pending snapshot. Publication
/// and replacement launch require actual cleanup acknowledgement, not merely a
/// result or cancellation request. A failed/timed-out cleanup permanently blocks
/// this coordinator, while late settlement remains observed for safe release.
final class NotePreviewCoordinator {
  NotePreviewCoordinator({
    required NoteBackendTransport transport,
    this.renderTimeout = const Duration(seconds: 45),
    this.cleanupTimeout = const Duration(seconds: 3),
  }) : _transport = transport {
    if (renderTimeout <= Duration.zero || cleanupTimeout <= Duration.zero) {
      throw ArgumentError('Preview deadlines must be positive.');
    }
  }

  final NoteBackendTransport _transport;
  final Duration renderTimeout;
  final Duration cleanupTimeout;
  int _generation = 0;
  bool _disposed = false;
  bool _cleanupBlocked = false;
  bool _starting = false;
  _ActiveRun? _active;
  _PendingSnapshot? _pending;
  NotePreviewDocument? _current;
  Future<void>? _disposeFuture;

  NotePreviewDocument? get current => _current;
  bool get cleanupBlocked => _cleanupBlocked;

  NotePreviewTicket replace(NotePreviewSnapshot snapshot) {
    if (_disposed) throw StateError('Preview coordinator is disposed.');
    if (_cleanupBlocked) {
      throw StateError('Backend cleanup is unconfirmed; no new run may start.');
    }
    final ticket = NotePreviewTicket._(++_generation);
    _revokeCurrent();
    _discardPending();
    _pending = _PendingSnapshot(snapshot, ticket);
    final active = _active;
    if (active != null) _stop(active);
    _startNext();
    return ticket;
  }

  Future<void> cancel() {
    ++_generation;
    _revokeCurrent();
    _discardPending();
    final active = _active;
    if (active == null) return Future<void>.value();
    _stop(active);
    return active.released.future;
  }

  Future<void> dispose() {
    final previous = _disposeFuture;
    if (previous != null) return previous;
    _disposed = true;
    return _disposeFuture = cancel();
  }

  void _revokeCurrent() {
    _current?._revoke();
    _current = null;
  }

  void _discardPending() {
    final pending = _pending;
    _pending = null;
    pending?.ticket._result.complete(null);
  }

  void _startNext() {
    if (_disposed || _cleanupBlocked || _active != null || _starting) return;
    final pending = _pending;
    if (pending == null) return;
    _pending = null;
    final active = _ActiveRun(pending.snapshot, pending.ticket);
    _active = active;
    // Timer is armed before transport startup and includes pending spawn, input,
    // response and normal cleanup. Cancellation gets its own cleanup bound.
    active.deadline = Timer(renderTimeout, () {
      _stop(active, TimeoutException('Preview render deadline expired.'));
    });
    NoteBackendRun run;
    try {
      final request = NoteBackendFrames.encodeRequest(pending.snapshot);
      _starting = true;
      run = _transport.start(request);
      active.run = run;
    } on Object catch (error, stack) {
      // The transport contract permits a synchronous throw only before a child
      // or retained request exists. No asynchronous startup is abandoned here.
      active.failure = error;
      active.failureStack = stack;
      active.captureSettled = true;
      active.cleanupConfirmed = true;
      _finish(active);
      return;
    } finally {
      _starting = false;
      _startNext();
    }
    run.completed.then<void>(
      (capture) {
        if (active.finished) return;
        active.captureSettled = true;
        if (active.stopped) {
          _finish(active);
          return;
        }
        active.capture = capture;
        if (capture.exitCode != 0 || capture.stderrBytes.isNotEmpty ||
            capture.inputError != null) {
          _stop(active, const FormatException('Backend execution failed.'));
        } else {
          _awaitCleanup(active);
          _finish(active);
        }
      },
      onError: (Object error, StackTrace stack) {
        if (active.finished) return;
        active.captureSettled = true;
        if (active.stopped) {
          _finish(active);
        } else {
          _stop(active, error, stack);
        }
      },
    );
    run.cleanedUp.then<void>(
      (_) {
        active.cleanupConfirmed = true;
        active.cleanupDeadline?.cancel();
        _finish(active);
      },
      onError: (Object error, StackTrace stack) {
        if (active.finished) return;
        _blockCleanup(active, error, stack);
      },
    );
    // A transport can synchronously re-enter its owner before returning a run.
    // Apply an already requested cancellation to that newly available handle.
    if (active.stopped) _requestCancellation(active);
  }

  void _stop(_ActiveRun active, [Object? error, StackTrace? stack]) {
    if (active.finished) return;
    active.stopped = true;
    active.deadline?.cancel();
    if (error != null && active.failure == null) {
      active.failure = error;
      active.failureStack = stack ?? StackTrace.current;
    }
    _requestCancellation(active);
    _awaitCleanup(active);
    _finish(active);
  }

  void _requestCancellation(_ActiveRun active) {
    final run = active.run;
    if (run == null || active.cancelSent || active.cleanupConfirmed) return;
    active.cancelSent = true;
    try {
      run.requestCancel();
    } on Object catch (error, stack) {
      _blockCleanup(active, error, stack);
    }
  }

  void _awaitCleanup(_ActiveRun active) {
    if (active.finished || active.cleanupConfirmed || _cleanupBlocked ||
        active.cleanupDeadline != null) {
      return;
    }
    active.cleanupDeadline = Timer(cleanupTimeout, () {
      _blockCleanup(
        active,
        TimeoutException('Backend cleanup was not confirmed.'),
        StackTrace.current,
      );
    });
  }

  void _blockCleanup(_ActiveRun active, Object error, StackTrace stack) {
    if (active.finished) return;
    _cleanupBlocked = true;
    active.stopped = true;
    active.deadline?.cancel();
    active.cleanupDeadline?.cancel();
    _revokeCurrent();
    if (!active.ticket._result.isCompleted) {
      active.ticket._result.completeError(error, stack);
    }
    if (!active.released.isCompleted) {
      active.released.completeError(error, stack);
    }
    final pending = _pending;
    _pending = null;
    pending?.ticket._result.completeError(error, stack);
    // Record quarantine before invoking a transport that can synchronously
    // settle cleanup or throw during cancellation.
    _requestCancellation(active);
    // Keep active.snapshot/run until the original cleanup future succeeds.
    // A timeout is not an acknowledgement, and a late result cannot unblock us.
  }

  void _finish(_ActiveRun active) {
    if (active.finished || !active.cleanupConfirmed ||
        (!active.stopped && !active.captureSettled)) {
      return;
    }
    active.finished = true;
    active.deadline?.cancel();
    active.cleanupDeadline?.cancel();
    NotePreviewDocument? document;
    var failure = active.failure;
    var failureStack = active.failureStack;
    if (!active.stopped && !_disposed && !_cleanupBlocked &&
        active.ticket.generation == _generation && failure == null) {
      try {
        final snapshot = active.snapshot!;
        final reply = NoteBackendFrames.decodeResponse(active.capture!, snapshot);
        final candidate = NotePreviewDocument._(
          active.ticket.generation,
          reply,
          snapshot,
        );
        if (active.clock.elapsed >= renderTimeout) {
          candidate._revoke();
          throw TimeoutException('Preview response validation exceeded its deadline.');
        }
        document = candidate;
        _current = candidate;
      } on Object catch (error, stack) {
        failure = error;
        failureStack = stack;
      }
    }
    // Only confirmed cleanup allows releasing captured source/assets/run state.
    active.clock.stop();
    active.snapshot = null;
    active.capture = null;
    active.run = null;
    if (identical(_active, active)) _active = null;
    if (!active.ticket._result.isCompleted) {
      if (failure == null) {
        active.ticket._result.complete(document);
      } else {
        active.ticket._result.completeError(failure, failureStack);
      }
    }
    if (!active.released.isCompleted) active.released.complete();
    _startNext();
  }
}

final class _PendingSnapshot {
  const _PendingSnapshot(this.snapshot, this.ticket);

  final NotePreviewSnapshot snapshot;
  final NotePreviewTicket ticket;
}

final class _ActiveRun {
  _ActiveRun(this.snapshot, this.ticket) {
    _observeError(released.future);
  }

  NotePreviewSnapshot? snapshot;
  final NotePreviewTicket ticket;
  NoteBackendRun? run;
  NoteBackendCapture? capture;
  Object? failure;
  StackTrace? failureStack;
  Timer? deadline;
  Timer? cleanupDeadline;
  bool captureSettled = false;
  bool cleanupConfirmed = false;
  bool stopped = false;
  bool cancelSent = false;
  bool finished = false;
  final released = Completer<void>();
  final clock = Stopwatch()..start();
}

void _observeError<T>(Future<T> future) {
  // A superseded owner may not await its ticket immediately. Still preserve the
  // original future/error for callers while observing every completion now.
  unawaited(future.then<void>(
    (_) {},
    onError: (Object error, StackTrace stack) {},
  ));
}
