import 'package:flutter/foundation.dart';

import '../document/scan_document.dart';

/// The pages added since the camera was opened (badge, strip, discard).
/// The pages themselves live in the [ScanDocument] and are processed by its
/// worker pool as soon as they are added.
class CaptureSession extends ChangeNotifier {
  CaptureSession(
    this.doc, {
    this.book = false,
    this.splitBook = true,
    this.pageLimit = 100,
  }) {
    doc.addListener(_onDoc);
  }

  final ScanDocument doc;
  final bool book;
  final bool splitBook;
  final int pageLimit;

  /// Pages captured in this camera session, in order.
  final List<DocPage> pages = [];
  DocPage? _retake;

  int get perShot => book && splitBook ? 2 : 1;
  int get pageCount => pages.length;
  bool get isEmpty => pages.isEmpty;
  int get processingCount => pages.where((p) => p.busy).length;
  DocPage? get last => pages.isEmpty ? null : pages.last;

  /// Page being retaken: the next photo replaces it.
  DocPage? get retakeTarget => _retake;

  /// Whether one more shot (plus [extraShots] queued ones) fits the limit.
  bool canCapture([int extraShots = 0]) {
    if (_retake != null) return true;
    return doc.pages.length + (extraShots + 1) * perShot <= pageLimit;
  }

  /// Adds a photo to the document (queued for processing right away).
  List<DocPage> addPhoto(String rawPath, {bool priority = false}) {
    final target = _retake;
    if (target != null) {
      _retake = null;
      final group = pages.where((p) => p.capture == target.capture).toList();
      final at = pages.indexOf(group.first);
      final created = doc.replaceCapture(target, rawPath);
      pages
        ..removeWhere(group.contains)
        ..insertAll(at, created);
      notifyListeners();
      return created;
    }
    final created = doc.addCapture(
      rawPath,
      book: book,
      split: splitBook,
      priority: priority,
    );
    pages.addAll(created);
    notifyListeners();
    return created;
  }

  /// Removes a page (and its partner page of a book spread).
  void remove(DocPage page) {
    final group = pages.where((p) => p.capture == page.capture).toList();
    for (final p in group) {
      doc.removePage(p);
    }
    pages.removeWhere(group.contains);
    if (_retake != null && group.contains(_retake)) _retake = null;
    notifyListeners();
  }

  void startRetake(DocPage page) {
    _retake = page;
    notifyListeners();
  }

  void cancelRetake() {
    _retake = null;
    notifyListeners();
  }

  /// Deletes every page captured in this session.
  void discard() {
    for (final p in List.of(pages)) {
      if (pages.contains(p)) remove(p);
    }
  }

  void _onDoc() {
    // Pages deleted elsewhere (e.g. results grid) disappear here too.
    pages.removeWhere((p) => p.removed);
    notifyListeners();
  }

  @override
  void dispose() {
    doc.removeListener(_onDoc);
    super.dispose();
  }
}
