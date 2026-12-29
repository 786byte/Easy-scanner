import 'dart:async';
import 'dart:isolate';

import 'bangla_text_fixer.dart';
import 'pdf_classifier.dart';
import 'pdfium_text_reader.dart';

/// One page of text, ready to be written.
class PageTextResult {
  const PageTextResult({
    required this.pageNumber,
    required this.text,
    required this.visibleChars,
    this.confidence,
  });

  /// 1-based.
  final int pageNumber;

  /// Cleaned text (NFC, spacing and order fixed).
  final String text;
  final int visibleChars;

  /// OCR mean confidence 0-100 (null for text read directly from the PDF).
  final int? confidence;

  bool get isEmpty => visibleChars == 0;

  bool get isLowConfidence =>
      confidence != null && !isEmpty && confidence! < kLowConfidence;
}

/// OCR pages below this mean confidence are listed for proofreading.
const kLowConfidence = 70;

/// Where page text comes from. Step 1 has the direct PDF text layer;
/// Step 2 adds OCR behind the same interface.
abstract class PageTextSource {
  int get pageCount;

  /// [pageNumber] is 1-based.
  Future<PageTextResult> read(int pageNumber);
  Future<void> close();
}

enum ConversionMethod { direct, ocr }

/// OCR is built in Step 2; this placeholder keeps the structure in place.
class OcrPageTextSource implements PageTextSource {
  @override
  int get pageCount => throw UnimplementedError('OCR comes in Step 2');

  @override
  Future<PageTextResult> read(int pageNumber) =>
      throw UnimplementedError('OCR comes in Step 2');

  @override
  Future<void> close() async {}
}

/// Thrown when the worker could not open the PDF.
class PdfTextOpenError implements Exception {
  PdfTextOpenError(this.error);
  final PdfOpenError error;
  @override
  String toString() => 'PdfTextOpenError($error)';
}

/// Runs PDFium in its own long-lived isolate (PDFium is not thread safe and
/// must never block the UI). One request at a time, so memory stays flat
/// even for 1000-page books.
class PdfTextWorker implements PageTextSource {
  PdfTextWorker._(this._isolate, this._port, this._send, this.pageCount);

  final Isolate _isolate;
  final ReceivePort _port;
  final SendPort _send;
  @override
  final int pageCount;
  final _pending = <int, Completer<Object?>>{};
  int _seq = 0;
  bool _closed = false;

  /// Order profile applied to every page read (set after the pre-check).
  BanglaOrderProfile profile = BanglaOrderProfile.logical;

  /// Opens [path]. Throws [PdfTextOpenError].
  static Future<PdfTextWorker> open(String path, {String? modulePath}) async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(_main, [
      port.sendPort,
      path,
      modulePath,
    ], errorsAreFatal: false);
    final ready = Completer<Object?>();
    late PdfTextWorker worker;
    port.listen((msg) {
      if (!ready.isCompleted) {
        ready.complete(msg);
        return;
      }
      final m = msg as List<Object?>;
      worker._pending.remove(m[0] as int)?.complete(m[1]);
    });
    final first = await ready.future;
    if (first is int) {
      isolate.kill(priority: Isolate.immediate);
      port.close();
      throw PdfTextOpenError(PdfOpenError.values[first]);
    }
    final hello = first! as List<Object?>;
    worker = PdfTextWorker._(
      isolate,
      port,
      hello[0]! as SendPort,
      hello[1]! as int,
    );
    return worker;
  }

  Future<Object?> _request(List<Object?> body) {
    if (_closed) return Future.error(StateError('closed'));
    final id = _seq++;
    final c = Completer<Object?>();
    _pending[id] = c;
    _send.send([id, ...body]);
    return c.future;
  }

  /// Reads the first [pages] pages and classifies the PDF.
  Future<PdfCheckResult> check({int pages = 5}) async {
    final r = await _request(['check', pages]);
    if (r is String) throw StateError(r);
    final result = PdfCheckResult.fromMap(r! as Map);
    profile = result.profile;
    return result;
  }

  @override
  Future<PageTextResult> read(int pageNumber) async {
    final r = await _request(['page', pageNumber - 1, profile.toMap()]);
    if (r is String) throw StateError(r);
    final m = r! as List<Object?>;
    return PageTextResult(
      pageNumber: pageNumber,
      text: m[0]! as String,
      visibleChars: m[1]! as int,
    );
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    try {
      await _request(['close']).timeout(const Duration(seconds: 2));
    } catch (_) {}
    _closed = true;
    _isolate.kill(priority: Isolate.immediate);
    _port.close();
    for (final c in _pending.values) {
      if (!c.isCompleted) c.completeError(StateError('closed'));
    }
    _pending.clear();
  }

  // ---------------------------------------------------------------------
  // Isolate side
  // ---------------------------------------------------------------------

  static void _main(List<Object?> args) {
    final main = args[0]! as SendPort;
    final PdfiumTextReader reader;
    try {
      reader = PdfiumTextReader.open(
        args[1]! as String,
        modulePath: args[2] as String?,
      );
    } on PdfOpenException catch (e) {
      main.send(e.error.index);
      return;
    } catch (_) {
      main.send(PdfOpenError.unknown.index);
      return;
    }
    final inbox = ReceivePort();
    main.send([inbox.sendPort, reader.pageCount]);
    inbox.listen((msg) {
      final m = msg as List<Object?>;
      final id = m[0]! as int;
      try {
        switch (m[1]) {
          case 'check':
            final n = (m[2]! as int).clamp(1, reader.pageCount);
            final texts = [for (var i = 0; i < n; i++) reader.readPage(i).text];
            main.send([id, classifyPdfSample(texts).toMap()]);
          case 'page':
            final raw = reader.readPage(m[2]! as int);
            final profile = BanglaOrderProfile.fromMap(m[3]! as Map);
            final text = cleanPageText(raw.text, profile: profile);
            final visible = text.runes.where((r) => r > 0x20).length;
            main.send([
              id,
              [text, visible],
            ]);
          case 'close':
            reader.close();
            main.send([id, null]);
            inbox.close();
        }
      } catch (e) {
        main.send([id, 'error: $e']);
      }
    });
  }
}
