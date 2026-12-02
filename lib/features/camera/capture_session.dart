import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../core/cropper/document_cropper.dart';
import '../../core/imaging/image_ops.dart';
import 'capture_worker.dart';

typedef ShotProcessor = Future<ShotResult> Function(ShotJob job);

enum ShotStatus { processing, ready, failed }

/// One shutter press (or gallery image). A book shot becomes two pages.
class CapturedShot {
  CapturedShot(this.id, this.rawPath, this.expectedPages);

  final int id;

  /// Full-resolution file from the camera, used for the instant placeholder
  /// thumbnail until the processed page is ready.
  final String rawPath;
  final int expectedPages;
  ShotStatus status = ShotStatus.processing;
  List<CapturedPage> pages = const [];

  int get pageCount => switch (status) {
    ShotStatus.ready => pages.length,
    ShotStatus.processing => expectedPages,
    ShotStatus.failed => 0,
  };

  String? get thumbPath => pages.isEmpty ? null : pages.first.thumbPath;
}

/// The batch being captured in the camera screen (provided with Provider).
///
/// Photos are handed to the background [ShotProcessor] immediately, so the
/// shutter is free again right away. Pages only join the scan when the user
/// taps Done; discarding deletes every file.
class CaptureSession extends ChangeNotifier {
  CaptureSession({
    required this.outDir,
    required ShotProcessor processor,
    required this.cropper,
    this.book = false,
    this.splitBook = true,
    this.filter = PageFilter.original,
    this.pageLimit = 100,
    this.existingPages = 0,
  }) : _process = processor;

  final String outDir;
  final ShotProcessor _process;
  final bool book;
  final bool splitBook;
  final PageFilter filter;
  final int pageLimit;

  /// Pages already in the scan (they count toward the limit).
  final int existingPages;

  /// Can change during the session (quick toggle in the camera).
  CropperKind cropper;

  final List<CapturedShot> shots = [];
  final Map<int, Future<void>> _running = {};
  final String _prefix = 'c${DateTime.now().microsecondsSinceEpoch}';
  int _seq = 0;
  int? _retakeId;
  bool _disposed = false;

  int get perShot => book && splitBook ? 2 : 1;
  int get pageCount => shots.fold(0, (s, x) => s + x.pageCount);
  int get processingCount =>
      shots.where((s) => s.status == ShotStatus.processing).length;
  bool get isEmpty => shots.isEmpty;
  bool get hasReadyPages => shots.any((s) => s.status == ShotStatus.ready);

  /// Shot being retaken (the next photo replaces it), if any.
  CapturedShot? get retakeTarget {
    final id = _retakeId;
    if (id == null) return null;
    for (final s in shots) {
      if (s.id == id) return s;
    }
    return null;
  }

  int indexOf(CapturedShot shot) => shots.indexOf(shot);

  /// File-name / page-id prefix of shot number [shotId].
  String idPrefixFor(int shotId) => '${_prefix}_$shotId';

  /// Whether [extraShots] more queued shots plus one more still fit.
  bool canCapture([int extraShots = 0]) {
    if (retakeTarget != null) return true;
    return existingPages + pageCount + (extraShots + 1) * perShot <= pageLimit;
  }

  /// Adds a photo and starts processing it in the background.
  CapturedShot addPhoto(String rawPath, {bool deleteRaw = true}) {
    final shot = CapturedShot(_seq++, rawPath, perShot);
    final target = retakeTarget;
    if (target != null) {
      final i = shots.indexOf(target);
      shots[i] = shot;
      _deleteShot(target);
      _retakeId = null;
    } else {
      shots.add(shot);
    }
    _notify();
    final job = ShotJob(
      id: shot.id,
      rawPath: rawPath,
      outDir: outDir,
      idPrefix: idPrefixFor(shot.id),
      cropper: cropper,
      filter: filter,
      book: book,
      splitBook: splitBook,
      deleteRaw: deleteRaw,
    );
    _running[shot.id] = _process(job).then((r) {
      _running.remove(shot.id);
      if (_disposed || !shots.contains(shot)) {
        // Deleted (or session closed) while processing: clean up.
        for (final p in r.pages) {
          _deleteFiles(p.files);
        }
        return;
      }
      shot
        ..pages = r.pages
        ..status = r.ok && r.pages.isNotEmpty
            ? ShotStatus.ready
            : ShotStatus.failed;
      _notify();
    });
    return shot;
  }

  void remove(CapturedShot shot) {
    if (!shots.remove(shot)) return;
    if (_retakeId == shot.id) _retakeId = null;
    _deleteShot(shot);
    _notify();
  }

  void startRetake(CapturedShot shot) {
    _retakeId = shot.id;
    _notify();
  }

  void cancelRetake() {
    _retakeId = null;
    _notify();
  }

  /// Completes when every queued photo has been processed.
  Future<void> waitIdle() async {
    while (_running.isNotEmpty) {
      await Future.wait(_running.values.toList());
    }
  }

  /// Hands the finished pages over (in order) and forgets them, so their
  /// files are NOT deleted when this session is disposed.
  List<CapturedPage> takePages() {
    final pages = [
      for (final s in shots)
        if (s.status == ShotStatus.ready) ...s.pages,
    ];
    for (final s in shots) {
      if (s.status != ShotStatus.ready) _deleteShot(s);
    }
    shots.clear();
    _notify();
    return pages;
  }

  /// Deletes every captured file.
  void discard() {
    for (final s in shots) {
      _deleteShot(s);
    }
    shots.clear();
    _retakeId = null;
    _notify();
  }

  void _deleteShot(CapturedShot s) {
    _deleteFiles([s.rawPath]);
    for (final p in s.pages) {
      _deleteFiles(p.files);
    }
  }

  void _deleteFiles(Iterable<String> paths) {
    for (final p in paths.toSet()) {
      File(p).delete().ignore();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
