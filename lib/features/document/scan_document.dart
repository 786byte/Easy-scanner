import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../core/cropper/document_cropper.dart';
import '../../core/imaging/image_ops.dart';
import '../../core/imaging/quad.dart';
import '../../core/pdf/pdf_builder.dart';
import '../../core/pipeline/page_jobs.dart';
import '../../core/pipeline/worker_pool.dart';
import '../../core/storage/file_store.dart';

enum PageStatus { queued, processing, done, failed }

/// One photo. A book spread gives two pages that share the photo.
class Capture {
  Capture(this.id, this.rawPath, this.previewPath, {this.book = false});

  final String id;

  /// Full-resolution original (never modified).
  final String rawPath;

  /// ~1100 px copy with EXIF rotation applied, made by the prepare step.
  final String previewPath;
  final bool book;
  bool prepared = false;
  int width = 0;
  int height = 0;
}

class DocPage {
  DocPage(this.id, this.capture, this.side, this.spec);

  final String id;
  final Capture capture;

  /// 0, or 0/1 = left/right page of a book spread.
  final int side;
  RenderSpec spec;
  PageStatus status = PageStatus.queued;

  /// Rendered preview of the page (null until the first render is done).
  String? resultPath;
  String? thumbPath;
  String? error;
  int specVersion = 0;
  bool removed = false;
  int _seq = 0;

  bool get prepared => capture.prepared && spec.quad != null;
  bool get busy =>
      status == PageStatus.queued || status == PageStatus.processing;
}

/// A scan in progress: pages, their processing state and all temp files.
///
/// Heavy work runs in a [WorkerPool] (2 isolates). The UI only ever shows
/// ~1100 px previews; the full-resolution original is rendered once, at
/// export. Provide it with `ChangeNotifierProvider.value`.
class ScanDocument extends ChangeNotifier with WidgetsBindingObserver {
  ScanDocument._(this.dir, this.pool) {
    WidgetsBinding.instance.addObserver(this);
  }

  static Future<ScanDocument> create({WorkerPool? pool}) async =>
      ScanDocument._(await FileStore.newSessionDir(), pool ?? WorkerPool());

  @visibleForTesting
  factory ScanDocument.inDir(Directory dir, {WorkerPool? pool}) =>
      ScanDocument._(dir, pool ?? WorkerPool());

  final Directory dir;
  final WorkerPool pool;
  final List<DocPage> pages = [];

  /// Look used for new pages; changes with "Apply to all".
  PageFilter defaultFilter = PageFilter.enhance;
  bool removeHands = false;
  CropperKind cropper = CropperKind.edges;

  int _seq = 0;
  int _jobSeq = 0;
  bool _closed = false;

  bool get isEmpty => pages.isEmpty;
  bool get closed => _closed;
  int get busyCount => pages.where((p) => p.busy).length;
  int get failedCount =>
      pages.where((p) => p.status == PageStatus.failed).length;
  bool get allDone => pages.every((p) => p.status == PageStatus.done);

  String _path(String name) => '${dir.path}/$name';

  // ------------------------------------------------------------------------
  // Adding pages
  // ------------------------------------------------------------------------

  /// Adds a photo (camera or gallery) and queues its processing.
  /// A book photo with [split] gives two pages (left, right).
  List<DocPage> addCapture(
    String rawPath, {
    bool book = false,
    bool split = true,
    bool priority = false,
    int? insertAt,
  }) {
    final capture = _newCapture(rawPath, book: book);
    final count = book && split ? 2 : 1;
    final created = [
      for (var i = 0; i < count; i++)
        DocPage(
          count == 1 ? capture.id : '${capture.id}_$i',
          capture,
          i,
          RenderSpec(
            filter: defaultFilter,
            removeHands: removeHands || book,
            flatten: book,
          ),
        ),
    ];
    if (insertAt != null) {
      pages.insertAll(insertAt.clamp(0, pages.length), created);
    } else {
      pages.addAll(created);
    }
    notifyListeners();
    _prepare(capture, created, priority: priority);
    return created;
  }

  Capture _newCapture(String rawPath, {required bool book}) {
    final id = 'k${_seq++}';
    final ext = rawPath.contains('.')
        ? rawPath.substring(rawPath.lastIndexOf('.'))
        : '.jpg';
    final dest = _path('${id}_raw$ext');
    _moveInto(rawPath, dest);
    return Capture(id, dest, _path('${id}_preview.jpg'), book: book);
  }

  /// Moves the camera/gallery file into the scan folder (copy as fallback).
  void _moveInto(String from, String to) {
    try {
      File(from).renameSync(to);
    } catch (_) {
      File(from).copySync(to);
      try {
        File(from).deleteSync();
      } catch (_) {}
    }
  }

  /// Retake: replaces the photo behind [page] (both pages of a spread),
  /// keeping the page position and look.
  List<DocPage> replaceCapture(DocPage page, String rawPath) {
    final old = page.capture;
    final group = pages.where((p) => p.capture == old).toList();
    final index = pages.indexOf(group.first);
    for (final p in group) {
      _removePage(p, notify: false);
    }
    final created = addCapture(
      rawPath,
      book: old.book,
      split: group.length == 2,
      priority: true,
      insertAt: index,
    );
    for (var i = 0; i < created.length && i < group.length; i++) {
      created[i].spec = created[i].spec.copyWith(filter: group[i].spec.filter);
    }
    return created;
  }

  // ------------------------------------------------------------------------
  // Processing
  // ------------------------------------------------------------------------

  void _prepare(Capture capture, List<DocPage> group, {bool priority = false}) {
    final versions = [for (final p in group) p.specVersion];
    final outs = [for (final p in group) _path('${p.id}_r${p._seq++}.jpg')];
    final thumbs = [for (final p in group) _path('${p.id}_t${p._seq++}.jpg')];
    final job = PrepareJob(
      jobId: _jobSeq++,
      rawPath: capture.rawPath,
      previewPath: capture.previewPath,
      cropper: cropper,
      book: capture.book,
      specs: [for (final p in group) p.spec],
      outPaths: outs,
      thumbPaths: thumbs,
    );
    unawaited(
      pool
          .submit(
            job,
            priority: priority,
            isStale: () => group.every((p) => p.removed),
            onStart: () => _setStatus(group, PageStatus.processing),
          )
          .then((r) {
            if (_closed) return;
            final result = r is PrepareResult ? r : null;
            if (group.every((p) => p.removed)) {
              _deleteAll([...outs, ...thumbs]);
              _deleteCaptureFiles(capture);
              return;
            }
            if (result == null || !result.ok) {
              // Processing error, or the worker itself failed (e.g. killed
              // when memory ran out): show it as failed with a Retry button.
              _deleteAll([...outs, ...thumbs]);
              for (final p in group) {
                if (p.removed) continue;
                p
                  ..status = PageStatus.failed
                  ..error = result?.error ?? 'worker error';
              }
              notifyListeners();
              return;
            }
            capture
              ..prepared = true
              ..width = result.width
              ..height = result.height;
            for (var i = 0; i < group.length; i++) {
              final p = group[i];
              if (p.removed) {
                _deleteAll([outs[i], thumbs[i]]);
                continue;
              }
              if (p.spec.quad == null) {
                p.spec = p.spec.copyWith(quad: result.quads[i]);
              }
              if (p.specVersion == versions[i]) {
                _swapResult(p, outs[i], thumbs[i]);
                p.status = PageStatus.done;
              } else {
                // Changed while it was being prepared (e.g. Apply to all).
                _deleteAll([outs[i], thumbs[i]]);
                _render(p);
              }
            }
            notifyListeners();
          }),
    );
  }

  void _render(DocPage page, {bool priority = false}) {
    if (!page.capture.prepared || _closed) return;
    final v = page.specVersion;
    final out = _path('${page.id}_r${page._seq++}.jpg');
    final thumb = _path('${page.id}_t${page._seq++}.jpg');
    page.status = PageStatus.queued;
    unawaited(
      pool
          .submit(
            RenderJob(
              jobId: _jobSeq++,
              srcPath: page.capture.previewPath,
              spec: page.spec,
              outPath: out,
              thumbPath: thumb,
              quality: 85,
            ),
            priority: priority,
            isStale: () => page.removed || page.specVersion != v,
            onStart: () => _setStatus([page], PageStatus.processing),
          )
          .then((r) {
            final result = r is RenderResult ? r : null;
            if (_closed || page.removed || page.specVersion != v) {
              _deleteAll([out, thumb]);
              return;
            }
            if (result != null && result.ok) {
              _swapResult(page, out, thumb);
              page.status = PageStatus.done;
            } else {
              // Error or crashed worker (stale jobs returned above).
              _deleteAll([out, thumb]);
              page
                ..status = PageStatus.failed
                ..error = result?.error ?? 'worker error';
            }
            notifyListeners();
          }),
    );
  }

  void _setStatus(List<DocPage> group, PageStatus s) {
    if (_closed) return;
    for (final p in group) {
      if (!p.removed && p.busy) p.status = s;
    }
    notifyListeners();
  }

  void _swapResult(DocPage p, String out, String thumb) {
    final oldOut = p.resultPath, oldThumb = p.thumbPath;
    p
      ..resultPath = out
      ..thumbPath = thumb
      ..error = null;
    if (oldOut != null) _deleteAll([oldOut, ?oldThumb]);
  }

  // ------------------------------------------------------------------------
  // Editing
  // ------------------------------------------------------------------------

  /// Changes a page's look and re-renders it in the background.
  void updatePage(DocPage page, RenderSpec spec, {bool priority = true}) {
    page
      ..spec = spec
      ..specVersion += 1;
    if (page.capture.prepared) {
      _render(page, priority: priority);
    }
    notifyListeners();
  }

  void rotateLeft(DocPage page) {
    final q = page.spec.quad;
    if (q == null) return;
    updatePage(
      page,
      page.spec.copyWith(
        rotation: (page.spec.rotation + 270) % 360,
        quad: rotateQuad(q, clockwise: false),
      ),
    );
  }

  void setFilter(DocPage page, PageFilter filter) {
    if (page.spec.filter == filter) return;
    updatePage(page, page.spec.copyWith(filter: filter));
  }

  /// Uses [filter] for every page (and future pages); re-queues them all.
  void applyFilterToAll(PageFilter filter, {DocPage? current}) {
    defaultFilter = filter;
    if (current != null) setFilter(current, filter);
    for (final p in pages) {
      if (p == current || p.spec.filter == filter) continue;
      updatePage(p, p.spec.copyWith(filter: filter), priority: false);
    }
  }

  void retry(DocPage page) {
    if (page.capture.prepared) {
      _render(page, priority: true);
    } else {
      final group = pages.where((p) => p.capture == page.capture).toList();
      for (final p in group) {
        p.status = PageStatus.queued;
      }
      _prepare(page.capture, group, priority: true);
    }
    notifyListeners();
  }

  void removePage(DocPage page) => _removePage(page);

  void _removePage(DocPage page, {bool notify = true}) {
    if (!pages.remove(page)) return;
    page.removed = true;
    _deleteAll([
      if (page.resultPath != null) page.resultPath!,
      if (page.thumbPath != null) page.thumbPath!,
    ]);
    final shared = pages.any((p) => p.capture == page.capture);
    // Files of a photo still being prepared are removed when it finishes.
    if (!shared && page.capture.prepared) _deleteCaptureFiles(page.capture);
    if (!shared && !page.capture.prepared && !page.busy) {
      _deleteCaptureFiles(page.capture);
    }
    if (notify) notifyListeners();
  }

  void movePage(int from, int to) {
    if (from == to) return;
    final p = pages.removeAt(from);
    pages.insert(to.clamp(0, pages.length), p);
    notifyListeners();
  }

  /// Completes when no page is waiting for processing.
  Future<void> waitIdle() async {
    while (!_closed && pages.any((p) => p.busy)) {
      final c = Completer<void>();
      void listener() {
        if (!pages.any((p) => p.busy) && !c.isCompleted) c.complete();
      }

      addListener(listener);
      try {
        await c.future.timeout(
          const Duration(milliseconds: 500),
          onTimeout: () {},
        );
      } finally {
        removeListener(listener);
      }
    }
  }

  // ------------------------------------------------------------------------
  // Export
  // ------------------------------------------------------------------------

  /// Renders every page from its full-resolution original (capped at
  /// [maxSide]) and builds the PDF. Pages that failed are skipped.
  Future<Uint8List> buildPdf({
    required PdfPageSize size,
    required String title,
    int maxSide = 3500,
    void Function(int done, int total)? onProgress,
  }) async {
    await waitIdle();
    final ready = pages.where((p) => p.prepared).toList();
    if (ready.isEmpty) throw StateError('No pages to export');
    var done = 0;
    onProgress?.call(0, ready.length);
    final outs = [
      for (var i = 0; i < ready.length; i++) _path('export_$i.jpg'),
    ];
    try {
      final results = await Future.wait([
        for (var i = 0; i < ready.length; i++)
          pool
              .submit(
                RenderJob(
                  jobId: _jobSeq++,
                  srcPath: ready[i].capture.rawPath,
                  spec: ready[i].spec,
                  outPath: outs[i],
                  fromOriginal: true,
                  maxSide: maxSide,
                  quality: 90,
                ),
              )
              .then((r) {
                onProgress?.call(++done, ready.length);
                return r;
              }),
      ]);
      for (final r in results) {
        if (r is! RenderResult || !r.ok) {
          throw StateError('Export failed: ${(r as RenderResult?)?.error}');
        }
      }
      final jpegs = [for (final o in outs) await File(o).readAsBytes()];
      return await PdfBuilder.fromJpegs(jpegs, size: size, title: title);
    } finally {
      _deleteAll(outs);
    }
  }

  // ------------------------------------------------------------------------
  // Files & lifecycle
  // ------------------------------------------------------------------------

  void _deleteCaptureFiles(Capture c) => _deleteAll([c.rawPath, c.previewPath]);

  void _deleteAll(Iterable<String> paths) {
    for (final p in paths) {
      File(p).delete().ignore();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      pool.pause();
    } else if (state == AppLifecycleState.resumed) {
      pool.resume();
    }
  }

  @override
  void didHaveMemoryPressure() {
    pool.concurrency = 1;
    PaintingBinding.instance.imageCache.clear();
  }

  /// Stops the workers and deletes every temp file of this scan.
  void close() {
    if (_closed) return;
    _closed = true;
    WidgetsBinding.instance.removeObserver(this);
    pool.close();
    FileStore.deleteDir(dir);
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    close();
    _disposed = true;
    super.dispose();
  }
}
