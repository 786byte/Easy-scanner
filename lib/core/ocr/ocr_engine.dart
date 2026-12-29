import 'package:flutter/services.dart';

/// Text and mean confidence (0-100) of one OCR'd page.
class OcrPageResult {
  const OcrPageResult(this.text, this.confidence);
  final String text;
  final int confidence;
}

/// Renders PDF pages and reads them with OCR. Native on Android
/// ([NativeOcrEngine]); replaceable in tests.
abstract class OcrEngine {
  /// Opens a PDF and returns its page count.
  Future<int> open(String pdfPath);

  /// Loads the models from [dataPath] (the folder that contains `tessdata/`).
  Future<void> init(String dataPath, {String languages = 'ben+eng'});

  /// [index] is zero-based.
  Future<OcrPageResult> page(int index, {int dpi = 300});

  /// Interrupts the page being read (for Cancel).
  Future<void> stop();
  Future<void> close();
}

/// Tesseract 5 through OcrEngine.kt (render at ~300 DPI, grayscale, deskew,
/// contrast normalisation, LSTM OCR).
class NativeOcrEngine implements OcrEngine {
  static const _channel = MethodChannel('scankit/ocr');

  @override
  Future<int> open(String pdfPath) async =>
      (await _channel.invokeMethod<int>('open', {'path': pdfPath}))!;

  @override
  Future<void> init(String dataPath, {String languages = 'ben+eng'}) =>
      _channel.invokeMethod('init', {'dataPath': dataPath, 'langs': languages});

  @override
  Future<OcrPageResult> page(int index, {int dpi = 300}) async {
    final r = (await _channel.invokeMapMethod<String, Object?>('page', {
      'index': index,
      'dpi': dpi,
    }))!;
    return OcrPageResult(
      r['text'] as String? ?? '',
      (r['confidence'] as int?) ?? 0,
    );
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    try {
      await _channel.invokeMethod('close');
    } catch (_) {}
  }
}
