import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Keeps the native OHOS splash visible through the ready page's first layout.
class OhosStartup {
  OhosStartup({required WidgetsBinding binding, MethodChannel? channel})
    : _binding = binding,
      _channel = channel ?? const MethodChannel('qflistudio/platform');

  final WidgetsBinding _binding;
  final MethodChannel _channel;
  bool _holdingFirstFrame = false;

  void holdFirstFrame() {
    if (_holdingFirstFrame) return;
    _holdingFirstFrame = true;
    _binding.deferFirstFrame();
  }

  /// Reports real load progress without delaying initialization for animation.
  Future<void> complete(
    Future<void> Function(ValueChanged<double> onProgress) load,
  ) async {
    try {
      unawaited(_reportProgress(0));
      await load((progress) => unawaited(_reportProgress(progress)));
      // Bootstrap changes the ready notifier before returning. Build and lay
      // out that page before FlutterPage removes the native splash.
      await _binding.endOfFrame;
    } finally {
      if (_holdingFirstFrame) {
        _holdingFirstFrame = false;
        _binding.allowFirstFrame();
      }
    }
  }

  Future<void> _reportProgress(double progress) async {
    if (!progress.isFinite) return;
    try {
      await _channel.invokeMethod<void>('startupProgress', {
        'progress': progress.clamp(0.0, 1.0),
      });
    } on MissingPluginException {
      // A missing progress handler must not prevent the ready Flutter frame.
    } on PlatformException catch (error) {
      debugPrint('Startup progress unavailable: ${error.code}');
    }
  }
}
