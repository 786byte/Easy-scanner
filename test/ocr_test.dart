import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scankit/core/ocr/ocr_engine.dart';
import 'package:scankit/core/ocr/ocr_job.dart';
import 'package:scankit/core/ocr/ocr_models.dart';
import 'package:scankit/core/pdftext/text_conversion.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// Fake OCR: page i returns "পৃষ্ঠা i" with a chosen confidence.
class FakeEngine implements OcrEngine {
  FakeEngine({this.pages = 10, this.conf = const {}, this.onPage});
  final int pages;
  final Map<int, int> conf;
  final void Function(int index)? onPage;
  final read = <int>[];
  int stops = 0;

  @override
  Future<int> open(String pdfPath) async => pages;
  @override
  Future<void> init(String dataPath, {String languages = 'ben+eng'}) async {}
  @override
  Future<OcrPageResult> page(int index, {int dpi = 300}) async {
    read.add(index);
    onPage?.call(index);
    await Future<void>.delayed(Duration.zero);
    final p = index + 1;
    // Tesseract-like output: decomposed vowel + stray space before a sign.
    return OcrPageResult(
      p == 7 ? '' : 'পৃষ্ঠা $p\nক\u09C7\u09BE ন া',
      conf[p] ?? 91,
    );
  }

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> close() async {}
}

/// Local HTTP server that serves fake model files and honours Range.
class ModelServer {
  ModelServer(this.files);
  final Map<String, Uint8List> files;
  late HttpServer server;
  int requests = 0;
  int failAfterBytes = -1; // cut the connection after this many bytes once
  final ranges = <String?>[];

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests++;
      final name = req.uri.pathSegments.last;
      final data = files[name];
      if (data == null) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final range = req.headers.value(HttpHeaders.rangeHeader);
      ranges.add(range);
      var start = 0;
      if (range != null) {
        start = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
        req.response.statusCode = 206;
      }
      var body = data.sublist(start);
      if (failAfterBytes >= 0) {
        // Simulate a dropped connection: promise more bytes than we send.
        body = body.sublist(0, failAfterBytes);
        failAfterBytes = -1;
        req.response.contentLength = data.length - start;
        req.response.add(body);
        try {
          await req.response.close();
        } catch (_) {}
        return;
      }
      req.response.contentLength = body.length;
      req.response.add(body);
      await req.response.close();
    });
  }

  Uri url(OcrModelSet set, String lang) => Uri.parse(
    'http://127.0.0.1:${server.port}/${set.name}/$lang.traineddata',
  );
}

Uint8List fakeModel(int size, int seed) =>
    Uint8List.fromList(List.generate(size, (i) => (i * 31 + seed) & 0xFF));

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ocr'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  test('best models are the default and their size is known', () {
    expect(downloadSize(OcrModelSet.best), 11045427 + 15400601);
    expect(
      (downloadSize(OcrModelSet.best) / 1048576).toStringAsFixed(1),
      '25.2',
    );
    expect(
      (downloadSize(OcrModelSet.fast) / 1048576).toStringAsFixed(1),
      '4.7',
    );
  });

  group('model download', () {
    late ModelServer srv;
    late Map<String, int> sizes;

    setUp(() async {
      sizes = kModelBytes[OcrModelSet.fast]!;
      srv = ModelServer({
        'ben.traineddata': fakeModel(sizes['ben']!, 1),
        'eng.traineddata': fakeModel(sizes['eng']!, 2),
      });
      await srv.start();
    });
    tearDown(() => srv.server.close(force: true));

    test('downloads with progress, then works offline', () async {
      final m = OcrModels(tmp, urlFor: srv.url);
      expect(m.ready, isFalse);
      final progress = <int>[];
      await m.download(OcrModelSet.fast, onProgress: (r, t) => progress.add(r));
      expect(m.ready, isTrue);
      expect(m.installed, OcrModelSet.fast);
      expect(progress.last, downloadSize(OcrModelSet.fast));
      expect(m.file('ben').readAsBytesSync(), fakeModel(sizes['ben']!, 1));
      // Second call downloads nothing.
      final before = srv.requests;
      await m.download(OcrModelSet.fast);
      expect(srv.requests, before);
    });

    test('an interrupted download resumes where it stopped', () async {
      final m = OcrModels(tmp, urlFor: srv.url);
      srv.failAfterBytes = 300000;
      await expectLater(m.download(OcrModelSet.fast), throwsA(anything));
      expect(m.ready, isFalse);
      await m.download(OcrModelSet.fast);
      expect(m.ready, isTrue);
      expect(srv.ranges, contains('bytes=300000-'));
      expect(m.file('ben').readAsBytesSync(), fakeModel(sizes['ben']!, 1));
    });

    test('cancel stops the download, wrong size is rejected', () async {
      final m = OcrModels(tmp, urlFor: srv.url);
      final cancel = DownloadCancel();
      await expectLater(
        m.download(
          OcrModelSet.fast,
          cancel: cancel,
          onProgress: (r, t) => cancel.cancel(),
        ),
        throwsA(isA<OcrModelException>()),
      );
      expect(m.ready, isFalse);
      // Server returns a truncated file: rejected, not installed.
      srv.files['ben.traineddata'] = fakeModel(1000, 1);
      final m2 = OcrModels(Directory('${tmp.path}/b'), urlFor: srv.url);
      await expectLater(m2.download(OcrModelSet.fast), throwsA(anything));
      expect(m2.file('ben').existsSync(), isFalse);
    });

    test('no internet gives a clear message', () async {
      final m = OcrModels(
        tmp,
        urlFor: (s, l) => Uri.parse('http://127.0.0.1:1/$l.traineddata'),
      );
      await expectLater(
        m.download(OcrModelSet.fast),
        throwsA(isA<OcrModelException>()),
      );
    });
  });

  test('import model files from the phone', () async {
    final m = OcrModels(tmp);
    Stream<List<int>> data(int n) => Stream.value(fakeModel(n, 3));
    final langs = await m.import([
      (name: 'ben.traineddata', data: data(300000)),
      (name: 'notes.txt', data: data(10)),
    ]);
    expect(langs, ['ben']);
    expect(m.ready, isFalse);
    await m.import([(name: 'eng (1).traineddata', data: data(400000))]);
    expect(m.ready, isTrue);
    expect(m.installed, OcrModelSet.imported);
    await expectLater(
      m.import([(name: 'eng.traineddata', data: data(100))]),
      throwsA(isA<OcrModelException>()),
    );
    expect(m.ready, isTrue, reason: 'a bad import keeps the good file');
  });

  group('resumable OCR job', () {
    Future<OcrJob> newJob({int from = 1, int to = 10}) async {
      final pdf = File('${tmp.path}/in.pdf')..writeAsStringSync('%PDF fake');
      return OcrJob.create(
        root: Directory('${tmp.path}/jobs'),
        pdfPath: pdf.path,
        move: true,
        sourceName: 'book.pdf',
        title: 'book',
        pageCount: 10,
        from: from,
        to: to,
        target: {'kind': 'local', 'path': tmp.path, 'label': 'x'},
      );
    }

    test('crash after page 4: a new run continues from page 5', () async {
      final job = await newJob();
      expect(File('${tmp.path}/in.pdf').existsSync(), isFalse); // moved
      // First run "crashes" while reading page 5.
      final crash = FakeEngine(
        onPage: (i) {
          if (i == 4) throw StateError('app killed');
        },
      );
      await expectLater(OcrRunner(job, crash).run(), throwsStateError);
      expect(job.doneCount, 4);

      // App restarts: the job is found on disk and resumed.
      final jobs = await OcrJob.list(Directory('${tmp.path}/jobs'));
      expect(jobs, hasLength(1));
      final again = jobs.single;
      expect(again.nextPage, 5);
      final engine = FakeEngine(conf: {3: 40, 8: 55});
      final ok = await OcrRunner(again, engine).run();
      expect(ok, isTrue);
      expect(engine.read, [4, 5, 6, 7, 8, 9]); // pages 5..10 only
      expect(again.complete, isTrue);
    });

    test('cancel keeps finished pages and stops the engine', () async {
      final job = await newJob();
      late OcrRunner runner;
      final engine = FakeEngine(
        onPage: (i) {
          if (i == 2) runner.cancel();
        },
      );
      runner = OcrRunner(job, engine);
      expect(await runner.run(), isFalse);
      expect(engine.stops, 1);
      expect(job.doneCount, 2); // page 3 was interrupted: read again later
      expect(job.nextPage, 3);
    });

    test('output: page order, NFC, low-confidence list, empty pages', () async {
      final job = await newJob(from: 3, to: 9);
      await OcrRunner(job, FakeEngine(conf: {4: 52, 8: 69, 9: 70})).run();
      final md = await FileTextSink.create(tmp, 'book.md');
      final txt = await FileTextSink.create(tmp, 'book.txt');
      final r = await writeOcrOutput(job, md, txt);
      expect(r.ok, isTrue);
      expect(r.pagesWritten, 7);
      expect(r.lowConfidence, {4: 52, 8: 69});
      expect(r.emptyPages, [7]);
      final mdText = File('${tmp.path}/book.md').readAsStringSync();
      expect(mdText, contains('## Page 3'));
      expect(mdText, contains('OCR confidence 52%: please proofread'));
      expect(mdText, isNot(contains('confidence 91%')));
      expect(
        mdText.indexOf('## Page 4'),
        lessThan(mdText.indexOf('## Page 5')),
      );
      final txtText = File('${tmp.path}/book.txt').readAsStringSync();
      expect(txtText, contains('কো না'));
      expect(txtText, unorm.nfc(txtText));
      expect(txtText, isNot(contains('confidence')));
    });

    test('saving early writes only the finished pages', () async {
      final job = await newJob();
      await job.savePage(1, 'এক', 95);
      await job.savePage(2, 'দুই', 95);
      final res = await writeOcrOutput(
        job,
        await FileTextSink.create(tmp, 'p.md'),
        await FileTextSink.create(tmp, 'p.txt'),
      );
      expect(res.pagesWritten, 2);
      expect(res.cancelled, isTrue);
      expect(File('${tmp.path}/p.txt').readAsStringSync(), 'এক\n\nদুই\n');
    });
  });
}
