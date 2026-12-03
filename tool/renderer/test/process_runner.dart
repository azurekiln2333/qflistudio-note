import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../lib/backend_protocol.dart';

final class ChildResult {
  const ChildResult(this.code, this.output, this.error, this.inputError,
      {this.timedOut = false});

  final int code;
  final Uint8List output;
  final Uint8List error;
  final Object? inputError;
  final bool timedOut;
}

/// One monotonic deadline covers process start, input, pipe drains and exit.
Future<ChildResult> runDartChild(
  List<String> arguments,
  Uint8List input, {
  required String directory,
  Duration deadline = const Duration(seconds: 45),
  bool closeInput = true,
  int outputLimit = maxOutputBytes,
}) async {
  final clock = Stopwatch()..start();
  final spawn = Completer<Process>();
  var spawnExpired = false;
  var lateCleanupConfirmed = false;
  Process? spawned;
  unawaited(Process.start(
    Platform.resolvedExecutable,
    arguments,
    workingDirectory: directory,
  ).then<void>((process) async {
    spawned = process;
    if (spawnExpired) {
      try {
        await _cleanupSpawned(process);
        lateCleanupConfirmed = true;
        spawn.completeError(StateError('Late process was killed and reaped.'));
      } on Object catch (error, stack) {
        spawn.completeError(
          StateError('Late process cleanup was not confirmed: $error'), stack,
        );
      }
    } else {
      spawn.complete(process);
    }
  }, onError: (Object error, StackTrace stack) {
    spawn.completeError(error, stack);
  }));

  Process child;
  try {
    child = await spawn.future.timeout(_remaining(clock, deadline));
  } on TimeoutException {
    spawnExpired = true;
    try {
      // Late success completes only after the child and its pipes are reaped.
      await spawn.future.timeout(_cleanupTimeout);
    } on TimeoutException {
      throw StateError('Late Process.start cleanup was not confirmed within '
          '$_cleanupTimeout.');
    } on Object catch (error) {
      if (spawned != null && !lateCleanupConfirmed) {
        throw StateError('Late process cleanup was not confirmed: $error');
      }
      // A successful late cleanup or a failed Process.start leaves no child.
    }
    throw TimeoutException('Process.start exceeded $deadline.');
  }

  final output = BytesBuilder(copy: false);
  final error = BytesBuilder(copy: false);
  final outReader = StreamIterator<List<int>>(child.stdout);
  final errReader = StreamIterator<List<int>>(child.stderr);
  var outCancelled = false;
  var errCancelled = false;
  var overflow = false;
  var exitConfirmed = false;
  Object? inputError;
  var code = -1;

  Future<void> drain(
    StreamIterator<List<int>> reader,
    BytesBuilder target,
    int limit,
    void Function() markCancelled,
  ) async {
    try {
      while (await reader.moveNext()) {
        final chunk = reader.current;
        final remaining = limit - target.length;
        if (chunk.length <= remaining) {
          target.add(chunk);
        } else {
          if (remaining > 0) target.add(chunk.sublist(0, remaining));
          overflow = true;
          child.kill(ProcessSignal.sigkill);
        }
      }
    } finally {
      await reader.cancel();
      markCancelled();
    }
  }

  Future<void> send() async {
    try {
      child.stdin.add(input);
      await child.stdin.flush();
      if (closeInput) await child.stdin.close();
    } on Object catch (failure) {
      inputError = failure; // An early rejecting child can close stdin first.
    }
  }

  final exit = child.exitCode.then<void>((value) {
    code = value;
    exitConfirmed = true;
  });
  final completed = Future.wait<void>([
    drain(outReader, output, outputLimit, () => outCancelled = true),
    drain(errReader, error, 64 * 1024, () => errCancelled = true),
    send(),
    exit,
  ]);
  try {
    await completed.timeout(_remaining(clock, deadline));
    if (overflow) throw StateError('Child exceeded its captured output limit.');
    return ChildResult(code, output.takeBytes(), error.takeBytes(), inputError);
  } on TimeoutException {
    await _killAndConfirm(child, completed, exit, () => (
      exitConfirmed, outCancelled, errCancelled,
    ));
    return ChildResult(
      code, output.takeBytes(), error.takeBytes(), inputError, timedOut: true,
    );
  } on Object {
    await _killAndConfirm(child, completed, exit, () => (
      exitConfirmed, outCancelled, errCancelled,
    ));
    rethrow;
  } finally {
    clock.stop();
  }
}

Duration _remaining(Stopwatch clock, Duration deadline) {
  final value = deadline - clock.elapsed;
  if (value <= Duration.zero) throw TimeoutException('Child deadline expired.');
  return value;
}

const _cleanupTimeout = Duration(seconds: 3);

Future<void> _cleanupSpawned(Process process) async {
  final out = StreamIterator<List<int>>(process.stdout);
  final err = StreamIterator<List<int>>(process.stderr);
  Future<void> discard(StreamIterator<List<int>> reader) async {
    try {
      while (await reader.moveNext()) {}
    } finally {
      await reader.cancel();
    }
  }

  process.kill(ProcessSignal.sigkill);
  await Future.wait<void>([
    discard(out),
    discard(err),
    _closeInput(process.stdin),
    process.exitCode.then<void>((_) {}),
  ]).timeout(_cleanupTimeout);
}

Future<void> _killAndConfirm(
  Process process,
  Future<void> completed,
  Future<void> exit,
  (bool, bool, bool) Function() state,
) async {
  process.kill(ProcessSignal.sigkill);
  try {
    await Future.wait<void>([
      _settle(completed),
      _closeInput(process.stdin),
      _settle(exit),
    ]).timeout(_cleanupTimeout);
  } on Object catch (error) {
    throw StateError('Child termination or pipe cleanup was not confirmed: $error');
  }
  final (exitConfirmed, outCancelled, errCancelled) = state();
  if (!exitConfirmed || !outCancelled || !errCancelled) {
    throw StateError('Child exit and both pipe-reader cancellations were not confirmed.');
  }
}

Future<void> _settle(Future<void> future) async {
  try {
    await future;
  } on Object {
    // Completion is observed; caller separately verifies exit/readers and status.
  }
}

Future<void> _closeInput(IOSink sink) async {
  try {
    await sink.close();
  } on Object {
    // A broken pipe after child rejection/exit is already closed by the peer.
  }
}
