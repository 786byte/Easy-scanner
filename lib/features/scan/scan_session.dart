import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/imaging/image_ops.dart';
import '../../core/pdf/pdf_builder.dart';
import '../../core/storage/file_store.dart';
import 'models/scan_page.dart';

/// State of one scan / image-to-PDF session: the list of pages and the
/// operations on them. Files are kept in a temp folder that is deleted
/// when the session is disposed.
class ScanSession extends ChangeNotifier {
  ScanSession._(this.dir);

  final Directory dir;
  final List<ScanPage> pages = [];
  int _counter = 0;
  bool _disposed = false;

  /// Filter applied to newly added pages: the last one the user picked.
  PageFilter defaultFilter = PageFilter.original;

  static Future<ScanSession> create() async =>
      ScanSession._(await FileStore.newSessionDir());

  @visibleForTesting
  factory ScanSession.inDir(Directory dir) => ScanSession._(dir);

  bool get isEmpty => pages.isEmpty;

  String _path(String name) => '${dir.path}/$name';

  /// Normalizes and adds an image as a new page. Returns the page.
  Future<ScanPage> addImage(Uint8List bytes) async {
    final id = 'p${_counter++}';
    final norm = await normalizeImage(bytes);
    final srcPath = _path('${id}_src.jpg');
    final previewPath = _path('${id}_preview.jpg');
    await File(srcPath).writeAsBytes(norm.src, flush: true);
    await File(previewPath).writeAsBytes(norm.preview, flush: true);

    final filter = defaultFilter;
    final result = await processImage(
      srcJpg: norm.src,
      rotation: 0,
      quad: null,
      filter: filter,
    );
    final outPath = _path('${id}_out_0.jpg');
    final thumbPath = _path('${id}_thumb_0.jpg');
    await File(outPath).writeAsBytes(result.jpg, flush: true);
    await File(thumbPath).writeAsBytes(result.thumb!, flush: true);

    final page = ScanPage(
      id: id,
      srcPath: srcPath,
      previewPath: previewPath,
      width: norm.width,
      height: norm.height,
      outPath: outPath,
      thumbPath: thumbPath,
      filter: filter,
    );
    pages.add(page);
    _notify();
    return page;
  }

  /// Re-renders [page] with new settings.
  Future<void> applyEdit(
    ScanPage page, {
    required int rotation,
    required List<double> quad,
    required PageFilter filter,
  }) async {
    page.busy = true;
    _notify();
    try {
      final src = await File(page.srcPath).readAsBytes();
      final result = await processImage(
        srcJpg: src,
        rotation: rotation,
        quad: quad,
        filter: filter,
      );
      final v = page.version + 1;
      final outPath = _path('${page.id}_out_$v.jpg');
      final thumbPath = _path('${page.id}_thumb_$v.jpg');
      await File(outPath).writeAsBytes(result.jpg, flush: true);
      await File(thumbPath).writeAsBytes(result.thumb!, flush: true);
      final oldOut = page.outPath, oldThumb = page.thumbPath;
      page
        ..rotation = rotation
        ..quad = List.of(quad)
        ..filter = filter
        ..outPath = outPath
        ..thumbPath = thumbPath
        ..version = v;
      defaultFilter = filter;
      _tryDelete(oldOut);
      _tryDelete(oldThumb);
    } finally {
      page.busy = false;
      _notify();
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
    _tryDelete(page.srcPath);
    _tryDelete(page.previewPath);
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
