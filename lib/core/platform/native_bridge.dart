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

/// A PDF chosen with the system picker, copied to the app cache.
class PickedPdf {
  PickedPdf({
    required this.uri,
    required this.name,
    required this.size,
    required this.cachePath,
    this.defaultFolder,
  });

  final String uri;
  final String name;
  final int size;

  /// Local copy that PDFium reads (deleted when the screen closes).
  final String cachePath;

  /// Where the PDF lives, if we can write there without asking.
  final Map<String, Object?>? defaultFolder;
}

/// Native file helpers for PDF to Text (MainActivity.kt).
class NativeFiles {
  NativeFiles._();

  static const _channel = MethodChannel('scankit/native');

  static Future<PickedPdf?> pickPdf() async {
    final r = await _channel.invokeMapMethod<String, Object?>('pickPdf');
    if (r == null) return null;
    return PickedPdf(
      uri: r['uri']! as String,
      name: r['name']! as String,
      size: (r['size']! as num).toInt(),
      cachePath: r['path']! as String,
      defaultFolder: (r['folder'] as Map?)?.cast<String, Object?>(),
    );
  }

  /// Folder picker (opens at [initialUri] when given). Null if cancelled.
  static Future<Map<String, Object?>?> pickFolder({String? initialUri}) =>
      _channel.invokeMapMethod<String, Object?>('pickFolder', {
        'initialUri': initialUri,
      });

  static Future<Map<String, Object?>> openOutput(
    Map<String, Object?> folder,
    String name,
    String mime,
  ) async => (await _channel.invokeMapMethod<String, Object?>('openOutput', {
    'folder': folder,
    'name': name,
    'mime': mime,
  }))!;

  static Future<void> appendOutput(int handle, String text) =>
      _channel.invokeMethod('appendOutput', {'handle': handle, 'text': text});

  static Future<void> closeOutput(int handle) =>
      _channel.invokeMethod('closeOutput', {'handle': handle});

  static Future<bool> openUri(String uri, String mime) async =>
      await _channel.invokeMethod<bool>('openUri', {
        'uri': uri,
        'mime': mime,
      }) ??
      false;

  static Future<void> deleteCache(String path) async {
    try {
      await _channel.invokeMethod('deleteCache', {'path': path});
    } catch (_) {}
  }

  /// Foreground service with a progress notification. [onCancel] is called
  /// when the notification's Cancel button is tapped.
  static Future<bool> startExport({
    required String title,
    required String text,
    required String cancelLabel,
    required void Function() onCancel,
  }) async {
    _onCancel = onCancel;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'exportCancel') _onCancel?.call();
    });
    try {
      return await _channel.invokeMethod<bool>('startExport', {
            'title': title,
            'text': text,
            'cancel': cancelLabel,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static void Function()? _onCancel;

  static Future<void> updateExport(
    String title,
    String text,
    int progress,
    int max,
  ) async {
    try {
      await _channel.invokeMethod('updateExport', {
        'title': title,
        'text': text,
        'progress': progress,
        'max': max,
      });
    } catch (_) {}
  }

  static Future<void> stopExport({String? doneTitle, String? doneText}) async {
    _onCancel = null;
    try {
      await _channel.invokeMethod('stopExport', {
        'doneTitle': doneTitle,
        'doneText': doneText,
      });
    } catch (_) {}
  }
}
