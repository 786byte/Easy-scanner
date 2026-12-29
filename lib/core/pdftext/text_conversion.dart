import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'pdf_text_worker.dart';

/// Destination for converted text. Each [write] goes to disk right away.
abstract class TextSink {
  /// Where the file ended up, for the user (e.g. "Download/Books/x.md").
  String get displayName;

  Future<void> write(String text);
  Future<void> close();
}

/// Writes to a file through dart:io (app folders, tests).
class FileTextSink implements TextSink {
  FileTextSink._(this.file, this._raf);

  final File file;
  final RandomAccessFile _raf;

  /// Creates [dir]/[name], adding " (2)", " (3)"... if it already exists.
  static Future<FileTextSink> create(Directory dir, String name) async {
    await dir.create(recursive: true);
    final dot = name.lastIndexOf('.');
    final base = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var file = File('${dir.path}/$name');
    var n = 2;
    while (await file.exists()) {
      file = File('${dir.path}/$base ($n)$ext');
      n++;
    }
    final raf = await file.open(mode: FileMode.writeOnly);
    return FileTextSink._(file, raf);
  }

  @override
  String get displayName => file.path.split('/').last;

  @override
  Future<void> write(String text) async {
    await _raf.writeFrom(utf8.encode(text));
    await _raf.flush();
  }

  @override
  Future<void> close() => _raf.close();
}

class ConversionProgress {
  const ConversionProgress({
    required this.done,
    required this.total,
    required this.page,
    required this.elapsed,
    this.doneThisRun,
  });

  final int done;
  final int total;

  /// Last page written (1-based).
  final int page;

  /// Time spent in this run (after a resume: since the resume).
  final Duration elapsed;

  /// Pages finished in this run (null: same as [done]).
  final int? doneThisRun;

  double get fraction => total == 0 ? 0 : done / total;

  Duration? get remaining {
    final n = doneThisRun ?? done;
    if (n == 0) return null;
    final per = elapsed.inMilliseconds / n;
    return Duration(milliseconds: (per * (total - done)).round());
  }
}

class ConversionResult {
  const ConversionResult({
    required this.firstPage,
    required this.lastWritten,
    required this.pagesWritten,
    required this.emptyPages,
    required this.cancelled,
    required this.mdName,
    required this.txtName,
    this.error,
    this.lowConfidence = const {},
  });

  final int firstPage;

  /// Last page written to the files (firstPage - 1 if none).
  final int lastWritten;
  final int pagesWritten;

  /// Pages with no text (images, or blank): candidates for OCR.
  final List<int> emptyPages;
  final bool cancelled;
  final String mdName;
  final String txtName;
  final Object? error;

  /// OCR pages to proofread: page number -> confidence (0-100).
  final Map<int, int> lowConfidence;

  bool get ok => error == null && !cancelled;
}

/// Converts pages [from]..[to] (1-based, inclusive) of a PDF to Markdown
/// and plain text, page by page.
class PdfToTextJob {
  PdfToTextJob({
    required this.source,
    required this.title,
    required this.sourceName,
    required this.from,
    required this.to,
    required this.md,
    required this.txt,
  }) : assert(from >= 1 && to >= from);

  final PageTextSource source;
  final String title;
  final String sourceName;
  final int from;
  final int to;
  final TextSink md;
  final TextSink txt;

  final _progress = StreamController<ConversionProgress>.broadcast();
  bool _cancelled = false;

  Stream<ConversionProgress> get progress => _progress.stream;
  int get total => to - from + 1;

  /// Stops after the page being processed; what was written is kept.
  void cancel() => _cancelled = true;

  Future<ConversionResult> run() async {
    final watch = Stopwatch()..start();
    final empty = <int>[];
    var written = 0;
    var last = from - 1;
    Object? error;
    try {
      await md.write(markdownHeader(title, sourceName, from, to));
      for (var p = from; p <= to; p++) {
        if (_cancelled) break;
        final page = await source.read(p);
        if (_cancelled) break; // don't write a page read after cancel
        if (page.isEmpty) empty.add(p);
        await md.write(markdownPage(page, first: p == from));
        await txt.write(textPage(page, first: p == from));
        written++;
        last = p;
        _progress.add(
          ConversionProgress(
            done: written,
            total: total,
            page: p,
            elapsed: watch.elapsed,
          ),
        );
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
      await _progress.close();
    }
    return ConversionResult(
      firstPage: from,
      lastWritten: last,
      pagesWritten: written,
      emptyPages: empty,
      cancelled: _cancelled && last < to,
      mdName: md.displayName,
      txtName: txt.displayName,
      error: error,
    );
  }
}

String markdownHeader(String title, String source, int from, int to) =>
    '# ${escapeMarkdownLine(title)}\n\n'
    '> Converted from *${source.replaceAll('*', r'\*')}*, '
    '${from == to ? 'page $from' : 'pages $from–$to'}, with ScanKit.\n\n';

String markdownPage(PageTextResult page, {required bool first}) {
  final sb = StringBuffer();
  if (!first) sb.write('---\n\n');
  sb.write('## Page ${page.pageNumber}\n\n');
  if (page.isLowConfidence) {
    sb.write(
      '*[OCR confidence ${page.confidence}%: please proofread this page.]*\n\n',
    );
  }
  if (page.isEmpty) {
    sb.write(
      '*[No text on this page. It may be an image; OCR can read it.]*\n\n',
    );
  } else {
    for (final line in page.text.split('\n')) {
      sb.writeln(escapeMarkdownLine(line));
    }
    sb.writeln();
  }
  return sb.toString();
}

String textPage(PageTextResult page, {required bool first}) {
  if (page.isEmpty) return first ? '' : '\n';
  return '${first ? '' : '\n'}${page.text}\n';
}

/// Keeps book text from being read as Markdown syntax (headings, quotes,
/// rules, HTML).
String escapeMarkdownLine(String line) {
  var l = line;
  if (RegExp(r'^\s*(#|>|\+ |- |\* |=+\s*$|-{3,}\s*$|\*{3,}\s*$|_{3,}\s*$)')
      .hasMatch(l)) {
    final i = l.length - l.trimLeft().length;
    l = '${l.substring(0, i)}\\${l.substring(i)}';
  }
  return l.replaceAll('<', '&lt;');
}
