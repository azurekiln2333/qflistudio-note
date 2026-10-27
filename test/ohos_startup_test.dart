import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qfli_note/ohos_startup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('qflistudio/platform');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<Object?> finish(WidgetTester tester, Future<void> future) async {
    var done = false;
    Object? error;
    unawaited(
      future.then(
        (_) => done = true,
        onError: (Object value) {
          error = value;
          done = true;
        },
      ),
    );
    for (var frame = 0; frame < 20 && !done; frame++) {
      await tester.pump();
    }
    expect(done, isTrue, reason: 'startup must complete without a timer delay');
    return error;
  }

  OhosStartup hold(WidgetTester tester) {
    tester.binding.resetFirstFrameSent();
    final startup = OhosStartup(binding: tester.binding);
    startup.holdFirstFrame();
    return startup;
  }

  testWidgets('native splash stays until the ready page has laid out', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final startup = hold(tester);
    final loading = Completer<void>();
    final ready = ValueNotifier(false);
    var readyLaidOutWhileHeld = false;
    final completion = startup.complete((progress) async {
      progress(1 / 3);
      await loading.future;
      progress(1);
      ready.value = true;
    });

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder<bool>(
          valueListenable: ready,
          builder: (_, value, _) => LayoutBuilder(
            builder: (_, _) {
              if (value) {
                readyLaidOutWhileHeld = !tester.binding.sendFramesToEngine;
              }
              return Text(value ? 'Ready document list' : 'Loading');
            },
          ),
        ),
      ),
    );
    expect(tester.binding.sendFramesToEngine, isFalse);
    expect(find.text('Ready document list'), findsNothing);
    expect(calls.map((call) => call.method), everyElement('startupProgress'));
    expect(calls.map((call) => (call.arguments as Map)['progress']), [
      0.0,
      1 / 3,
    ]);

    loading.complete();
    expect(await finish(tester, completion), isNull);
    expect(readyLaidOutWhileHeld, isTrue);
    expect(find.text('Ready document list'), findsOneWidget);
    expect(tester.binding.sendFramesToEngine, isTrue);
    expect(calls.last.arguments, {'progress': 1.0});
    await tester.pumpWidget(const SizedBox.shrink());
    ready.dispose();
  });

  testWidgets('bootstrap failure releases the deferred frame', (tester) async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    final startup = hold(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    final error = await finish(
      tester,
      startup.complete((_) async => throw StateError('load failed')),
    );
    expect(error, isStateError);
    expect(tester.binding.sendFramesToEngine, isTrue);
  });

  for (final missing in [true, false]) {
    testWidgets(
      missing
          ? 'missing native channel does not block startup'
          : 'native progress error does not block startup',
      (tester) async {
        if (!missing) {
          messenger.setMockMethodCallHandler(channel, (_) async {
            throw PlatformException(code: 'unavailable');
          });
        }
        final startup = hold(tester);
        var loaded = false;
        expect(
          await finish(
            tester,
            startup.complete((progress) async {
              progress(1);
              loaded = true;
            }),
          ),
          isNull,
        );
        expect(loaded, isTrue);
        expect(tester.binding.sendFramesToEngine, isTrue);
      },
    );
  }

  testWidgets('a pending progress reply cannot hold the ready frame', (
    tester,
  ) async {
    final reply = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (_) => reply.future);
    final startup = hold(tester);
    expect(
      await finish(tester, startup.complete((progress) async => progress(1))),
      isNull,
    );
    expect(tester.binding.sendFramesToEngine, isTrue);
    reply.complete();
    await tester.pump();
  });

  testWidgets('nonfinite progress is dropped and finite progress is bounded', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    final startup = hold(tester);
    expect(
      await finish(
        tester,
        startup.complete((progress) async {
          progress(double.nan);
          progress(double.infinity);
          progress(double.negativeInfinity);
          progress(-0.5);
          progress(1.5);
        }),
      ),
      isNull,
    );
    expect(calls.map((call) => (call.arguments as Map)['progress']), [
      0.0,
      0.0,
      1.0,
    ]);
  });
}
