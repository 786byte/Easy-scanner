import 'dart:convert';
import 'dart:io';

import '../pdftext/bangla_text_fixer.dart';
import '../pdftext/pdf_text_worker.dart';
import '../pdftext/text_conversion.dart';
import 'ocr_engine.dart';

/// A resumable OCR conversion, saved in app storage after every page:
///
///     <root>/<id>/job.json      settings + finished pages and confidences
///     <root>/<id>/source.pdf    private copy of the PDF
///     <root>/<id>/pages/12.txt  text of each finished page
///
/// If the app is closed or crashes, the job continues from the first page
/// that is not finished. The .md/.txt files are written from the page files
/// at the end, so a page is never lost or written twice.
class OcrJob {
  OcrJob._(this.dir, this._data);

  final Directory dir;
  final Map<String, Object?> _data;

  String get id => dir.path.split('/').last;
  String get sourceName => _data['sourceName']! as String;
  String get title => _data['title']! as String;
  int get from => _data['from']! as int;
  int get to => _data['to']! as int;
  int get pageCount => _data['pageCount']! as int;

  /// Output folder, as saved by the controller (JSON-safe map).
  Map<String, Object?> get target =>
      (_data['target']! as Map).cast<String, Object?>();
  DateTime get created => DateTime.parse(_data['created']! as String);

  File get pdf => File('${dir.path}/source.pdf');
  File pageFile(int page) => File('${dir.path}/pages/$page.txt');

  /// Finished pages: page number -> confidence.
  Map<int, int> get confidences => {
    for (final e in (_data['done']! as Map).entries)
      int.parse(e.key as String): e.value! as int,
  };

  int get total => to - from + 1;
  int get doneCount => confidences.length;
  bool get complete => doneCount >= total;

  /// First page that still has to be read (null when complete).
  int? get nextPage {
    final done = confidences;
    for (var p = from; p <= to; p++) {
      if (!done.containsKey(p)) return p;
    }
    return null;
  }

  /// Creates a job. The PDF at [pdfPath] is moved in when [move] is true
  /// (a temporary copy), otherwise copied.
  static Future<OcrJob> create({
    required Directory root,
    required String pdfPath,
    required bool move,
    required String sourceName,
    required String title,
    required int pageCount,
    required int from,
    required int to,
    required Map<String, Object?> target,
  }) async {
    final dir = Directory(
      '${root.path}/j${DateTime.now().microsecondsSinceEpoch}',
    );
    await Directory('${dir.path}/pages').create(recursive: true);
    final dest = '${dir.path}/source.pdf';
    if (move) {
      try {
        await File(pdfPath).rename(dest);
      } on FileSystemException {
        await File(pdfPath).copy(dest);
        await File(pdfPath).delete();
      }
    } else {
      await File(pdfPath).copy(dest);
    }
    final job = OcrJob._(dir, {
      'sourceName': sourceName,
      'title': title,
      'pageCount': pageCount,
      'from': from,
      'to': to,
      'target': target,
      'created': DateTime.now().toIso8601String(),
      'done': <String, int>{},
    });
    await job._save();
    return job;
  }

  static Future<OcrJob?> load(Directory dir) async {
    try {
      final data = jsonDecode(
        await File('${dir.path}/job.json').readAsString(),
      ) as Map<String, Object?>;
      final job = OcrJob._(dir, data);
      if (!await job.pdf.exists()) return null;
      return job;
    } catch (_) {
      return null;
    }
  }

  /// Unfinished jobs, newest first.
  static Future<List<OcrJob>> list(Directory root) async {
    if (!await root.exists()) return [];
    final jobs = <OcrJob>[];
    await for (final e in root.list()) {
      if (e is! Directory) continue;
      final j = await load(e);
      if (j != null) {
        jobs.add(j);
      } else {
        // Broken leftovers (e.g. crash while creating): remove.
        try {
          await e.delete(recursive: true);
        } catch (_) {}
      }
    }
    jobs.sort((a, b) => b.created.compareTo(a.created));
    return jobs;
  }

  /// Saves one finished page: the text first, then the record (atomic
  /// rename), so a crash in between only means the page is read again.
  Future<void> savePage(int page, String text, int confidence) async {
    await pageFile(page).writeAsString(text, flush: true);
    final done = _data['done']! as Map;
    done['$page'] = confidence;
    await _save();
  }

  Future<void> _save() async {
    final tmp = File('${dir.path}/job.json.tmp');
    await tmp.writeAsString(jsonEncode(_data), flush: true);
    await tmp.rename('${dir.path}/job.json');
  }

  Future<void> delete() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// Reads the pages of an [OcrJob] that are not finished yet.
class OcrRunner {
  OcrRunner(this.job, this.engine);

  final OcrJob job;
  final OcrEngine engine;
  bool _cancelled = false;

  /// Stops after (or interrupts) the current page. Finished pages stay.
  void cancel() {
    _cancelled = true;
    engine.stop();
  }

  bool get cancelled => _cancelled;

  /// Returns true when every page is done, false when cancelled.
  Future<bool> run({void Function(int page, int confidence)? onPage}) async {
    for (var p = job.from; p <= job.to; p++) {
      if (_cancelled) return false;
      if (job.confidences.containsKey(p)) continue;
      final r = await engine.page(p - 1);
      if (_cancelled) return false; // page may be cut short: read it again
      final text = cleanPageText(r.text);
      final hasText = text.runes.any((c) => c > 0x20);
      final confidence = hasText ? r.confidence.clamp(0, 100) : 100;
      await job.savePage(p, text, confidence);
      onPage?.call(p, confidence);
    }
    return true;
  }
}

/// Writes the finished pages of [job] (in order) to Markdown and plain
/// text. Missing pages (when saving early) are skipped.
Future<ConversionResult> writeOcrOutput(
  OcrJob job,
  TextSink md,
  TextSink txt,
) async {
  final done = job.confidences;
  final empty = <int>[];
  final low = <int, int>{};
  var written = 0;
  var last = job.from - 1;
  Object? error;
  try {
    await md.write(markdownHeader(job.title, job.sourceName, job.from, job.to));
    var first = true;
    for (var p = job.from; p <= job.to; p++) {
      final conf = done[p];
      if (conf == null) continue;
      final text = await job.pageFile(p).readAsString();
      final page = PageTextResult(
        pageNumber: p,
        text: text,
        visibleChars: text.runes.where((r) => r > 0x20).length,
        confidence: conf,
      );
      if (page.isEmpty) empty.add(p);
      if (page.isLowConfidence) low[p] = conf;
      await md.write(markdownPage(page, first: first));
      await txt.write(textPage(page, first: first));
      first = false;
      written++;
      last = p;
    }
  } catch (e) {
    error = e;
  } finally {
    try {
      await md.close();
    } catch (_) {}
    try {
      await txt.close();
    } catch (_) {}
  }
  return ConversionResult(
    firstPage: job.from,
    lastWritten: last,
    pagesWritten: written,
    emptyPages: empty,
    cancelled: written < job.total,
    mdName: md.displayName,
    txtName: txt.displayName,
    error: error,
    lowConfidence: low,
  );
}
