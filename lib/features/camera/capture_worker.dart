import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:image/image.dart' as img;

import '../../core/cropper/document_cropper.dart';
import '../../core/imaging/image_ops.dart';

/// One captured photo to process.
class ShotJob {
  const ShotJob({
    required this.id,
    required this.rawPath,
    required this.outDir,
    required this.idPrefix,
    required this.cropper,
    required this.filter,
    this.book = false,
    this.splitBook = true,
    this.deleteRaw = true,
  });

  final int id;

  /// Full-resolution photo from the camera (or gallery).
  final String rawPath;

  /// Folder that receives the processed files (the scan session folder).
  final String outDir;

  /// Unique prefix for file names and page ids.
  final String idPrefix;
  final CropperKind cropper;
  final PageFilter filter;

  /// Book mode: detect the open book, split at the spine, flatten, remove
  /// fingers.
  final bool book;
  final bool splitBook;

  /// Delete the raw camera file once processed (frees cache space).
  final bool deleteRaw;
}

/// A finished page, ready to be adopted by a scan session.
class CapturedPage {
  const CapturedPage({
    required this.id,
    required this.srcPath,
    required this.previewPath,
    required this.width,
    required this.height,
    required this.quad,
    required this.filter,
    required this.removeHands,
    required this.flatten,
    required this.outPath,
    required this.thumbPath,
  });

  final String id;
  final String srcPath;
  final String previewPath;
  final int width;
  final int height;
  final List<double> quad;
  final PageFilter filter;
  final bool removeHands;
  final bool flatten;

  /// Rendered page (version 1) and its thumbnail.
  final String outPath;
  final String thumbPath;

  List<String> get files => [srcPath, previewPath, outPath, thumbPath];
}

class ShotResult {
  const ShotResult(this.id, this.pages, [this.error]);
  final int id;
  final List<CapturedPage> pages;
  final String? error;
  bool get ok => error == null;
}

/// Does all heavy work for one shot. Runs inside the worker isolate, but is
/// a plain function so it can be tested directly.
ShotResult processShot(ShotJob job) {
  try {
    final bytes = File(job.rawPath).readAsBytesSync();
    final norm = normalizeImageSync(bytes);
    final dir = job.outDir;
    final p = job.idPrefix;
    final srcPath = '$dir/${p}_src.jpg';
    final previewPath = '$dir/${p}_preview.jpg';
    File(srcPath).writeAsBytesSync(norm.src, flush: true);
    File(previewPath).writeAsBytesSync(norm.preview, flush: true);

    final List<List<double>> quads;
    var filter = job.filter;
    var hands = false, flatten = false;
    if (job.book) {
      final a = analyzeSpreadSync(norm.preview);
      quads = job.splitBook ? [a.left, a.right] : [a.quad];
      hands = true;
      flatten = true;
      if (filter == PageFilter.original) filter = PageFilter.enhance;
    } else {
      List<double>? q;
      if (job.cropper != CropperKind.none) {
        final preview = img.decodeJpg(norm.preview);
        if (preview != null) {
          q = DocumentCropper.of(job.cropper).detect(preview);
        }
      }
      quads = [
        q ?? const [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0],
      ];
    }

    final pages = <CapturedPage>[];
    for (var i = 0; i < quads.length; i++) {
      final id = quads.length == 1 ? p : '${p}_$i';
      final r = processImageSync(
        srcJpg: norm.src,
        rotation: 0,
        quad: quads[i],
        filter: filter,
        removeHands: hands,
        flatten: flatten,
      );
      final outPath = '$dir/${id}_out_1.jpg';
      final thumbPath = '$dir/${id}_thumb_1.jpg';
      File(outPath).writeAsBytesSync(r.jpg, flush: true);
      File(thumbPath).writeAsBytesSync(r.thumb!, flush: true);
      pages.add(
        CapturedPage(
          id: id,
          srcPath: srcPath,
          previewPath: previewPath,
          width: norm.width,
          height: norm.height,
          quad: List.of(quads[i]),
          filter: filter,
          removeHands: hands,
          flatten: flatten,
          outPath: outPath,
          thumbPath: thumbPath,
        ),
      );
    }
    if (job.deleteRaw) {
      try {
        File(job.rawPath).deleteSync();
      } catch (_) {}
    }
    return ShotResult(job.id, pages);
  } catch (e) {
    return ShotResult(job.id, const [], e.toString());
  }
}

/// A long-lived background isolate that processes shots one after another,
/// so the UI thread never does image work and rapid shots simply queue up.
class CaptureWorker {
  CaptureWorker._(this._isolate, this._port, this._send);

  final Isolate _isolate;
  final ReceivePort _port;
  final SendPort _send;
  final _pending = <int, Completer<ShotResult>>{};
  bool _disposed = false;

  static Future<CaptureWorker> spawn() async {
    final port = ReceivePort();
    final isolate = await Isolate.spawn(_main, port.sendPort);
    final ready = Completer<SendPort>();
    late final CaptureWorker worker;
    port.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
      } else if (msg is ShotResult) {
        worker._pending.remove(msg.id)?.complete(msg);
      }
    });
    worker = CaptureWorker._(isolate, port, await ready.future);
    return worker;
  }

  int get queued => _pending.length;

  Future<ShotResult> process(ShotJob job) {
    if (_disposed) {
      return Future.value(ShotResult(job.id, const [], 'disposed'));
    }
    final c = Completer<ShotResult>();
    _pending[job.id] = c;
    _send.send(job);
    return c.future;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _isolate.kill(priority: Isolate.immediate);
    _port.close();
    for (final e in _pending.entries) {
      e.value.complete(ShotResult(e.key, const [], 'disposed'));
    }
    _pending.clear();
  }

  static void _main(SendPort main) {
    final inbox = ReceivePort();
    main.send(inbox.sendPort);
    // Messages are handled one at a time: a natural FIFO queue.
    inbox.listen((msg) {
      if (msg is ShotJob) main.send(processShot(msg));
    });
  }
}
