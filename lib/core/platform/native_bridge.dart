import 'package:flutter/services.dart';

/// Tiny native helpers implemented in MainActivity.kt (no extra plugins).
class NativeBridge {
  NativeBridge._();

  static const _channel = MethodChannel('scankit/native');

  static Future<void> keepScreenOn(bool on) async {
    try {
      await _channel.invokeMethod<void>('keepScreenOn', on);
    } catch (_) {}
  }

  static Future<void> shutterSound() async {
    try {
      await _channel.invokeMethod<void>('shutterSound');
    } catch (_) {}
  }

  static Future<bool> openAppSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
    } catch (_) {
      return false;
    }
  }
}
