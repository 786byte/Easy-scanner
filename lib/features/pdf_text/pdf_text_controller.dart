import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/l10n/strings.dart';
import '../../core/pdftext/pdf_classifier.dart';
import '../../core/pdftext/pdf_text_worker.dart';
import '../../core/pdftext/pdfium_text_reader.dart';
import '../../core/pdftext/text_conversion.dart';
import '../../core/platform/native_bridge.dart';
import 'output_target.dart';

enum PdfTextStage { pick, checking, checked, running, finished, error }

/// The PDF being converted.
class PdfTextSource {
  const PdfTextSource({
    required this.path,
    required this.name,
    required this.size,
    this.uri,
    this.defaultFolder,
    this.fromApp = false,
    this.isCacheCopy = false,
  });

  /// Readable local path (a cache copy for PDFs picked from the phone).
  final String path;

  /// File name shown to the user, e.g. "book.pdf".
  final String name;
  final int size;

  /// Original content:// URI (opens the folder picker at its folder).
  final String? uri;
  final Map<String, Object?>? defaultFolder;
  final bool fromApp;
  final bool isCacheCopy;

  /// "book" for "book.pdf".
  String get baseName {
    final dot = name.toLowerCase().lastIndexOf('.pdf');
    final base = dot > 0 ? name.substring(0, dot) : name;
    return base.trim().isEmpty ? 'document' : base.trim();
  }
}

/// Hooks to the platform, replaceable in tests.
class PdfTextPlatform {
  const PdfTextPlatform();

  Future<PageTextSource> openWorker(String path) => PdfTextWorker.open(path);

  Future<LocatedSink> createSink(
    OutputTarget target,
    String name,
    String mime,
  ) async {
    switch (target) {
      case SharedFolderTarget(:final spec):
        return NativeTextSink.create(spec, name, mime);
      case LocalFolderTarget(:final dir):
        return LocalTextSink.create(dir, name);
      case AskFolderTarget():
        throw StateError('folder not chosen');
    }
  }

  Future<Map<String, Object?>?> pickFolder(String? initialUri) =>
      NativeFiles.pickFolder(initialUri: initialUri);

  Future<Directory> localFallbackDir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}/text');
  }

  Future<bool> startBackground(
    String title,
    String text,
    String cancel,
    void Function() onCancel,
  ) => NativeFiles.startExport(
    title: title,
    text: text,
    cancelLabel: cancel,
    onCancel: onCancel,
  );

  Future<void> updateBackground(String title, String text, int p, int max) =>
      NativeFiles.updateExport(title, text, p, max);

  Future<void> stopBackground({String? title, String? text}) =>
      NativeFiles.stopExport(doneTitle: title, doneText: text);

  Future<void> deleteCacheCopy(String path) => NativeFiles.deleteCache(path);
}

/// State of the PDF to Text screen: pick → pre-check → convert → done.
class PdfTextController extends ChangeNotifier {
  PdfTextController({this.platform = const PdfTextPlatform()});

  final PdfTextPlatform platform;

  PdfTextStage stage = PdfTextStage.pick;
  PdfTextSource? source;
  PdfCheckResult? check;
  int pageCount = 0;

  /// Set when the PDF could not be opened.
  PdfOpenError? openError;

  bool allPages = true;
  int from = 1;
  int to = 1;
  OutputTarget? target;

  ConversionProgress? progress;
  ConversionResult? result;
  LocatedSink? mdSink;
  LocatedSink? txtSink;
  Object? runError;

  PageTextSource? _worker;
  PdfToTextJob? _job;
  bool _disposed = false;
  int _loadSeq = 0;

  bool get canConvert =>
      stage == PdfTextStage.checked &&
      check?.kind == PdfTextKind.goodUnicode &&
      rangeError == null;

  /// Null when the page range is valid.
  String? get rangeError {
    if (allPages) return null;
    if (from < 1 || to > pageCount || from > to) return 'range';
    return null;
  }

  int get firstPage => allPages ? 1 : from;
  int get lastPage => allPages ? pageCount : to;

  /// Opens [src] and runs the pre-check on its first 5 pages.
  Future<void> load(PdfTextSource src) async {
    final seq = ++_loadSeq;
    await _closeSource();
    source = src;
    stage = PdfTextStage.checking;
    check = null;
    openError = null;
    result = null;
    progress = null;
    runError = null;
    _notify();
    try {
      final w = await platform.openWorker(src.path);
      if (seq != _loadSeq || _disposed) {
        await w.close();
        return;
      }
      _worker = w;
      pageCount = w.pageCount;
      if (pageCount < 1) throw PdfTextOpenError(PdfOpenError.format);
      check = w is PdfTextWorker
          ? await w.check()
          : classifyPdfSample(await _sampleTexts(w));
      if (seq != _loadSeq || _disposed) return;
      allPages = true;
      from = 1;
      to = pageCount;
      target = _defaultTarget(src);
      stage = PdfTextStage.checked;
    } on PdfTextOpenError catch (e) {
      openError = e.error;
      stage = PdfTextStage.error;
    } catch (_) {
      openError = PdfOpenError.unknown;
      stage = PdfTextStage.error;
    }
    _notify();
  }

  Future<List<String>> _sampleTexts(PageTextSource w) async => [
    for (var p = 1; p <= (pageCount < 5 ? pageCount : 5); p++)
      (await w.read(p)).text,
  ];

  OutputTarget _defaultTarget(PdfTextSource src) {
    if (src.fromApp) return const SharedFolderTarget(kAppTextFolder);
    final folder = src.defaultFolder;
    if (folder != null) return SharedFolderTarget(folder, sameAsPdf: true);
    return AskFolderTarget(initialUri: src.uri);
  }

  void setAllPages(bool v) {
    allPages = v;
    _notify();
  }

  void setRange(int f, int t) {
    from = f;
    to = t;
    _notify();
  }

  /// Lets the user pick any folder. Returns false if cancelled.
  Future<bool> chooseFolder() async {
    final spec = await platform.pickFolder(source?.uri);
    if (spec == null) return false;
    target = SharedFolderTarget(spec);
    _notify();
    return true;
  }

  /// Converts the selected pages. Returns false if the user cancelled the
  /// folder permission prompt.
  Future<bool> start(AppStrings s) async {
    final src = source, worker = _worker;
    if (src == null || worker == null || !canConvert) return false;
    if (target is AskFolderTarget) {
      final spec = await platform.pickFolder(
        (target! as AskFolderTarget).initialUri,
      );
      if (spec == null) return false;
      target = SharedFolderTarget(spec, sameAsPdf: true);
    }
    stage = PdfTextStage.running;
    progress = null;
    result = null;
    runError = null;
    _notify();

    final base = src.baseName;
    try {
      try {
        mdSink = await platform.createSink(
          target!,
          '$base.md',
          'text/markdown',
        );
      } catch (_) {
        if (!src.fromApp) rethrow;
        // Old Android without MediaStore folders: keep in app storage.
        target = LocalFolderTarget(
          await platform.localFallbackDir(),
          'ScanKit',
        );
        mdSink = await platform.createSink(
          target!,
          '$base.md',
          'text/markdown',
        );
      }
      txtSink = await platform.createSink(target!, '$base.txt', 'text/plain');
    } catch (e) {
      await mdSink?.close();
      runError = e;
      stage = PdfTextStage.finished;
      _notify();
      return true;
    }

    final job = _job = PdfToTextJob(
      source: worker,
      title: base,
      sourceName: src.name,
      from: firstPage,
      to: lastPage,
      md: mdSink!,
      txt: txtSink!,
    );
    final title = s.notifConverting;
    await platform.startBackground(
      title,
      src.name,
      s.cancel,
      () => job.cancel(),
    );
    var lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);
    final sub = job.progress.listen((p) {
      progress = p;
      _notify();
      final now = DateTime.now();
      if (now.difference(lastUpdate).inMilliseconds > 700 ||
          p.done == p.total) {
        lastUpdate = now;
        platform.updateBackground(
          title,
          '${src.name} · ${s.convertingPage(p.page, lastPage)}',
          p.done,
          p.total,
        );
      }
    });
    final r = await job.run();
    await sub.cancel();
    _job = null;
    result = r;
    runError = r.error;
    stage = PdfTextStage.finished;
    await platform.stopBackground(
      title: r.ok ? s.convertDone : null,
      text: r.ok ? '${src.name} · ${s.savedPages(r.pagesWritten)}' : null,
    );
    _notify();
    return true;
  }

  void cancel() => _job?.cancel();

  bool get isRunning => stage == PdfTextStage.running;

  /// Back to the start (choose another PDF).
  Future<void> reset() async {
    _loadSeq++;
    await _closeSource();
    source = null;
    check = null;
    result = null;
    progress = null;
    openError = null;
    stage = PdfTextStage.pick;
    _notify();
  }

  Future<void> _closeSource() async {
    _job?.cancel();
    final w = _worker;
    _worker = null;
    if (w != null) await w.close();
    final src = source;
    if (src != null && src.isCacheCopy) {
      await platform.deleteCacheCopy(src.path);
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _closeSource();
    super.dispose();
  }
}

/// "3, 7, 12" (up to [max] items, then "…").
String formatPageList(List<int> pages, {int max = 12}) {
  final shown = pages.take(max).join(', ');
  return pages.length > max ? '$shown…' : shown;
}

/// Human file size.
String formatSize(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Short duration like "3 min" or "45 s".
String formatEta(Duration d) {
  if (d.inMinutes >= 1) {
    return '${d.inMinutes + (d.inSeconds % 60 >= 30 ? 1 : 0)} min';
  }
  return '${d.inSeconds < 5 ? 5 : d.inSeconds} s';
}
