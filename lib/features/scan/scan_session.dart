import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/imaging/edge_detect.dart';
import '../../core/imaging/image_ops.dart';
import '../../core/pdf/pdf_builder.dart';
import '../../core/storage/file_store.dart';
import '../camera/capture_worker.dart';
import 'models/scan_page.dart';

/// State of one scan / book / image-to-PDF session: the list of pages and
/// the operations on them. Files are kept in a temp folder that is deleted
/// when the session is disposed.
class ScanSession extends ChangeNotifier {
  ScanSession._(this.dir);

  final Directory dir;
  final List<ScanPage> pages = [];
  int _counter = 0;
  bool _disposed = false;

  /// Look applied to newly added pages: the last one the user picked.
  PageFilter defaultFilter = PageFilter.original;
  int defaultBrightness = 0;
  int defaultContrast = 0;

  static Future<ScanSession> create() async =>
      ScanSession._(await FileStore.newSessionDir());

  @visibleForTesting
  factory ScanSession.inDir(Directory dir) => ScanSession._(dir);

  bool get isEmpty => pages.isEmpty;

  String _path(String name) => '${dir.path}/$name';

  Future<({String src, String preview, int w, int h, Uint8List previewBytes})>
  _store(Uint8List bytes, String id) async {
    final norm = await normalizeImage(bytes);
    final src = _path('${id}_src.jpg');
    final preview = _path('${id}_preview.jpg');
    await File(src).writeAsBytes(norm.src, flush: true);
    await File(preview).writeAsBytes(norm.preview, flush: true);
    return (
      src: src,
      preview: preview,
      w: norm.width,
      h: norm.height,
      previewBytes: norm.preview,
    );
  }

  /// Adds an image as a new page. With [autoCrop] the page edges are
  /// detected automatically.
  Future<ScanPage> addImage(Uint8List bytes, {bool autoCrop = false}) async {
    final id = 'p${_counter++}';
    final s = await _store(bytes, id);
    List<double>? quad;
    if (autoCrop) {
      try {
        quad = await detectDocument(s.previewBytes);
      } catch (_) {}
    }
    final page = ScanPage(
      id: id,
      srcPath: s.src,
      previewPath: s.preview,
      width: s.w,
      height: s.h,
      outPath: '',
      thumbPath: '',
      quad: quad,
      filter: defaultFilter,
      brightness: defaultBrightness,
      contrast: defaultContrast,
    );
    await _render(page);
    pages.add(page);
    _notify();
    return page;
  }

  /// Adds pages that the camera worker already processed (no re-render).
  void adoptCaptured(List<CapturedPage> captured) {
    for (final c in captured) {
      pages.add(
        ScanPage(
          id: c.id,
          srcPath: c.srcPath,
          previewPath: c.previewPath,
          width: c.width,
          height: c.height,
          outPath: c.outPath,
          thumbPath: c.thumbPath,
          quad: c.quad,
          filter: c.filter,
          removeHands: c.removeHands,
          flatten: c.flatten,
        )..version = 1,
      );
    }
    _notify();
  }

  /// Adds a photo of an open book. When [split] is true the two pages are
  /// detected, split at the spine and added as separate pages.
  Future<List<ScanPage>> addBookSpread(
    Uint8List bytes, {
    bool split = true,
  }) async {
    final base = 'p${_counter++}';
    final s = await _store(bytes, base);
    SpreadAnalysis? a;
    try {
      a = await analyzeSpread(s.previewBytes);
    } catch (_) {}
    final quads = split
        ? [
            a?.left ?? [0, 0, 0.5, 0, 0.5, 1, 0, 1],
            a?.right ?? [0.5, 0, 1, 0, 1, 1, 0.5, 1],
          ]
        : [a?.quad ?? kFullQuad];
    final added = <ScanPage>[];
    for (var i = 0; i < quads.length; i++) {
      final page = ScanPage(
        id: '${base}_$i',
        srcPath: s.src,
        previewPath: s.preview,
        width: s.w,
        height: s.h,
        outPath: '',
        thumbPath: '',
        quad: quads[i],
        filter: defaultFilter == PageFilter.original
            ? PageFilter.enhance
            : defaultFilter,
        brightness: defaultBrightness,
        contrast: defaultContrast,
        removeHands: true,
        flatten: true,
      );
      await _render(page);
      pages.add(page);
      added.add(page);
    }
    _notify();
    return added;
  }

  /// Renders the page with its current settings into new versioned files.
  Future<void> _render(ScanPage page) async {
    final src = await File(page.srcPath).readAsBytes();
    final result = await processImage(
      srcJpg: src,
      rotation: page.rotation,
      quad: page.quad,
      filter: page.filter,
      brightness: page.brightness,
      contrast: page.contrast,
      removeHands: page.removeHands,
      flatten: page.flatten,
    );
    final v = page.version + 1;
    final outPath = _path('${page.id}_out_$v.jpg');
    final thumbPath = _path('${page.id}_thumb_$v.jpg');
    await File(outPath).writeAsBytes(result.jpg, flush: true);
    await File(thumbPath).writeAsBytes(result.thumb!, flush: true);
    final oldOut = page.outPath, oldThumb = page.thumbPath;
    page
      ..outPath = outPath
      ..thumbPath = thumbPath
      ..version = v;
    if (oldOut.isNotEmpty) _tryDelete(oldOut);
    if (oldThumb.isNotEmpty) _tryDelete(oldThumb);
  }

  /// Re-renders [page] with new settings.
  Future<void> applyEdit(
    ScanPage page, {
    required int rotation,
    required List<double> quad,
    required PageFilter filter,
    int? brightness,
    int? contrast,
    bool? removeHands,
    bool? flatten,
  }) async {
    final backup = (
      page.rotation,
      page.quad,
      page.filter,
      page.brightness,
      page.contrast,
      page.removeHands,
      page.flatten,
    );
    page
      ..busy = true
      ..rotation = rotation
      ..quad = List.of(quad)
      ..filter = filter
      ..brightness = brightness ?? page.brightness
      ..contrast = contrast ?? page.contrast
      ..removeHands = removeHands ?? page.removeHands
      ..flatten = flatten ?? page.flatten;
    _notify();
    try {
      await _render(page);
      defaultFilter = page.filter;
      defaultBrightness = page.brightness;
      defaultContrast = page.contrast;
    } catch (_) {
      page
        ..rotation = backup.$1
        ..quad = backup.$2
        ..filter = backup.$3
        ..brightness = backup.$4
        ..contrast = backup.$5
        ..removeHands = backup.$6
        ..flatten = backup.$7;
      rethrow;
    } finally {
      page.busy = false;
      _notify();
    }
  }

  /// Copies filter, brightness and contrast of [from] to every page.
  Future<void> applyLookToAll(
    ScanPage from, {
    void Function(int done, int total)? onProgress,
  }) async {
    final others = pages.where((p) => p != from).toList();
    for (var i = 0; i < others.length; i++) {
      onProgress?.call(i + 1, others.length);
      final p = others[i];
      await applyEdit(
        p,
        rotation: p.rotation,
        quad: p.quad,
        filter: from.filter,
        brightness: from.brightness,
        contrast: from.contrast,
      );
    }
  }

  Future<void> rotate(ScanPage page, {bool clockwise = true}) {
    final r = (page.rotation + (clockwise ? 90 : 270)) % 360;
    return applyEdit(
      page,
      rotation: r,
      quad: rotateQuad(page.quad, clockwise: clockwise),
      filter: page.filter,
    );
  }

  void remove(ScanPage page) {
    pages.remove(page);
    // Book pages share their source photo.
    final shared = pages.any((p) => p.srcPath == page.srcPath);
    if (!shared) {
      _tryDelete(page.srcPath);
      _tryDelete(page.previewPath);
    }
    _tryDelete(page.outPath);
    _tryDelete(page.thumbPath);
    _notify();
  }

  /// [newIndex] is the final position (already adjusted for the removal).
  void reorder(int oldIndex, int newIndex) {
    final p = pages.removeAt(oldIndex);
    pages.insert(newIndex, p);
    _notify();
  }

  Future<Uint8List> buildPdf(PdfPageSize size, String title) async {
    final jpegs = <Uint8List>[];
    for (final p in pages) {
      jpegs.add(await File(p.outPath).readAsBytes());
    }
    return PdfBuilder.fromJpegs(jpegs, size: size, title: title);
  }

  void _tryDelete(String path) {
    File(path).delete().ignore();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    FileStore.deleteDir(dir);
    super.dispose();
  }
}
