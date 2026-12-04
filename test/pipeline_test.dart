import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scankit/core/cropper/document_cropper.dart';
import 'package:scankit/core/imaging/image_ops.dart';
import 'package:scankit/core/pdf/pdf_builder.dart';
import 'package:scankit/core/pipeline/page_jobs.dart';
import 'package:scankit/core/pipeline/worker_pool.dart';
import 'package:scankit/features/document/scan_document.dart';

late Directory dir;
var _n = 0;

/// Paper on a dark desk. [orientation] writes an EXIF orientation tag.
String photo({int w = 900, int h = 1200, int? orientation}) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(60, 50, 45));
  img.fillRect(
    im,
    x1: w ~/ 6,
    y1: h ~/ 7,
    x2: w * 5 ~/ 6,
    y2: h * 6 ~/ 7,
    color: img.ColorRgb8(240, 238, 230),
  );
  if (orientation != null) im.exif.imageIfd.orientation = orientation;
  final f = File('${dir.path}/in${_n++}.jpg')
    ..writeAsBytesSync(img.encodeJpg(im));
  return f.path;
}

Future<void> idle(ScanDocument doc) =>
    doc.waitIdle().timeout(const Duration(seconds: 30));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => dir = Directory.systemTemp.createTempSync('scankit_pipe'));
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('jobs', () {
    test('prepare fixes EXIF rotation, makes preview, crops, renders', () {
      final raw = photo(w: 1200, h: 900, orientation: 6); // rotate 90° CW
      final r = runPrepare(
        PrepareJob(
          jobId: 1,
          rawPath: raw,
          previewPath: '${dir.path}/p.jpg',
          cropper: CropperKind.edges,
          specs: const [RenderSpec(filter: PageFilter.enhance)],
          outPaths: ['${dir.path}/o.jpg'],
          thumbPaths: ['${dir.path}/t.jpg'],
        ),
      );
      expect(r.ok, isTrue, reason: r.error);
      expect(r.width, 900); // swapped by EXIF
      expect(r.height, 1200);
      final preview = img.decodeJpg(
        File('${dir.path}/p.jpg').readAsBytesSync(),
      )!;
      expect(preview.height, lessThanOrEqualTo(kPreviewSide));
      expect(preview.height, greaterThan(preview.width));
      expect(isFullQuad(r.quads.single), isFalse);
      expect(File('${dir.path}/o.jpg').existsSync(), isTrue);
      expect(File(raw).existsSync(), isTrue, reason: 'original is kept');
    });

    test('export render uses the original at high resolution', () {
      final raw = photo(w: 3000, h: 4000);
      final r = runRender(
        RenderJob(
          jobId: 1,
          srcPath: raw,
          spec: const RenderSpec(quad: [0, 0, 1, 0, 1, 1, 0, 1]),
          outPath: '${dir.path}/e.jpg',
          fromOriginal: true,
          maxSide: 3500,
        ),
      );
      expect(r.ok, isTrue, reason: r.error);
      expect(r.height, 3500);
    });
  });

  group('WorkerPool', () {
    test('runs at most 2 jobs at once, FIFO, priority first', () async {
      var running = 0, maxRunning = 0;
      final order = <int>[];
      final gates = <int, Completer<void>>{};
      final pool = WorkerPool(
        runner: (job) async {
          running++;
          maxRunning = running > maxRunning ? running : maxRunning;
          order.add(job.jobId);
          await (gates[job.jobId] = Completer<void>()).future;
          running--;
          return RenderResult(jobId: job.jobId);
        },
      );
      RenderJob j(int id) => RenderJob(
        jobId: id,
        srcPath: '',
        spec: const RenderSpec(),
        outPath: '',
      );
      final futures = [for (var i = 0; i < 4; i++) pool.submit(j(i))];
      futures.add(pool.submit(j(9), priority: true));
      await Future<void>.delayed(Duration.zero);
      expect(order, [0, 1]);
      expect(pool.queued, 3);
      gates[0]!.complete();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(order, [0, 1, 9]); // priority jumped the queue
      for (final id in [1, 9, 2, 3]) {
        await Future<void>.delayed(Duration.zero);
        gates[id]?.complete();
        await Future<void>.delayed(Duration.zero);
      }
      await Future.wait(futures);
      expect(maxRunning, 2);
      expect(order, [0, 1, 9, 2, 3]);
    });

    test('skips stale jobs and honours pause/resume', () async {
      final ran = <int>[];
      final pool = WorkerPool(
        runner: (job) async {
          ran.add(job.jobId);
          return RenderResult(jobId: job.jobId);
        },
      );
      pool.pause();
      RenderJob j(int id) => RenderJob(
        jobId: id,
        srcPath: '',
        spec: const RenderSpec(),
        outPath: '',
      );
      final a = pool.submit(j(1));
      final b = pool.submit(j(2), isStale: () => true);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(ran, isEmpty);
      pool.resume();
      expect(await b, isNull);
      expect(await a, isA<RenderResult>());
      expect(ran, [1]);
    });

    test('real isolates process jobs', () async {
      final pool = WorkerPool();
      addTearDown(pool.close);
      final raw = photo();
      final results = await Future.wait([
        for (var i = 0; i < 3; i++)
          pool.submit(
            RenderJob(
              jobId: i,
              srcPath: raw,
              spec: const RenderSpec(filter: PageFilter.bw),
              outPath: '${dir.path}/r$i.jpg',
              fromOriginal: true,
            ),
          ),
      ]);
      expect(results.every((r) => r is RenderResult && r.ok), isTrue);
    });
  });

  group('ScanDocument', () {
    test(
      'pages go queued -> done with auto-crop and the default filter',
      () async {
        final doc = ScanDocument.inDir(dir);
        addTearDown(doc.close);
        final pages = [for (var i = 0; i < 3; i++) ...doc.addCapture(photo())];
        expect(pages.every((p) => p.busy), isTrue);
        await idle(doc);
        for (final p in pages) {
          expect(p.status, PageStatus.done);
          expect(p.spec.filter, PageFilter.enhance);
          expect(isFullQuad(p.spec.quad!), isFalse);
          expect(File(p.resultPath!).existsSync(), isTrue);
          expect(File(p.capture.rawPath).existsSync(), isTrue);
        }
      },
    );

    test('filter changes coalesce and apply-to-all re-queues pages', () async {
      final doc = ScanDocument.inDir(dir);
      addTearDown(doc.close);
      final pages = [for (var i = 0; i < 3; i++) ...doc.addCapture(photo())];
      // Change while still preparing: the newest setting must win.
      doc.setFilter(pages[0], PageFilter.bw);
      doc.setFilter(pages[0], PageFilter.grayscale);
      await idle(doc);
      expect(pages[0].spec.filter, PageFilter.grayscale);
      final out = img.decodeJpg(File(pages[0].resultPath!).readAsBytesSync())!;
      final px = out.getPixel(out.width ~/ 2, out.height ~/ 2);
      expect(px.r, px.g); // grey
      doc.applyFilterToAll(PageFilter.brighten, current: pages[1]);
      expect(pages.where((p) => p.busy), isNotEmpty);
      await idle(doc);
      expect(pages.every((p) => p.spec.filter == PageFilter.brighten), isTrue);
      expect(doc.defaultFilter, PageFilter.brighten);
      final added = doc.addCapture(photo()).single;
      expect(added.spec.filter, PageFilter.brighten);
      await idle(doc);
    });

    test('rotate, remove, reorder, retake keeps position', () async {
      final doc = ScanDocument.inDir(dir);
      addTearDown(doc.close);
      final pages = [for (var i = 0; i < 3; i++) ...doc.addCapture(photo())];
      await idle(doc);
      doc.rotateLeft(pages[0]);
      await idle(doc);
      expect(pages[0].spec.rotation, 270);
      final o = img.decodeJpg(File(pages[0].resultPath!).readAsBytesSync())!;
      expect(o.width, greaterThan(o.height));

      final removedFiles = [
        pages[2].resultPath!,
        pages[2].capture.rawPath,
        pages[2].capture.previewPath,
      ];
      doc.removePage(pages[2]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final f in removedFiles) {
        expect(File(f).existsSync(), isFalse, reason: f);
      }

      doc.movePage(1, 0);
      expect(doc.pages, [pages[1], pages[0]]);

      doc.setFilter(pages[0], PageFilter.bw);
      await idle(doc);
      final fresh = doc.replaceCapture(pages[0], photo()).single;
      expect(doc.pages, [pages[1], fresh]);
      expect(fresh.spec.filter, PageFilter.bw); // look kept
      expect(fresh.busy, isTrue);
      await idle(doc);
      expect(fresh.status, PageStatus.done);
    });

    test('deleting a page while it is processing leaves no files', () async {
      final doc = ScanDocument.inDir(dir);
      addTearDown(doc.close);
      final p = doc.addCapture(photo()).single;
      doc.removePage(p);
      await doc.pool.submit(
        RenderJob(
          jobId: 99,
          srcPath: 'x',
          spec: const RenderSpec(),
          outPath: '${dir.path}/zz.jpg',
        ),
      ); // flush queue
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final left = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('k0'))
          .toList();
      expect(left, isEmpty, reason: left.join('\n'));
    });

    test('book photo gives left + right pages sharing the original', () async {
      final doc = ScanDocument.inDir(dir);
      addTearDown(doc.close);
      final im = img.Image(width: 1400, height: 1000);
      img.fill(im, color: img.ColorRgb8(60, 50, 45));
      img.fillRect(
        im,
        x1: 100,
        y1: 120,
        x2: 1300,
        y2: 900,
        color: img.ColorRgb8(235, 232, 222),
      );
      img.fillRect(
        im,
        x1: 680,
        y1: 120,
        x2: 720,
        y2: 900,
        color: img.ColorRgb8(120, 115, 110),
      );
      final f = File('${dir.path}/book.jpg')
        ..writeAsBytesSync(img.encodeJpg(im));
      final pages = doc.addCapture(f.path, book: true);
      expect(pages, hasLength(2));
      await idle(doc);
      expect(pages[0].spec.quad![2], closeTo(0.5, 0.05));
      expect(pages[1].spec.quad![0], closeTo(0.5, 0.05));
    });

    test('export renders from the full-resolution original', () async {
      final doc = ScanDocument.inDir(dir);
      addTearDown(doc.close);
      doc.addCapture(photo(w: 2400, h: 3200));
      doc.addCapture(photo());
      final progress = <int>[];
      final pdf = await doc.buildPdf(
        size: PdfPageSize.auto,
        title: 't',
        onProgress: (d, t) => progress.add(d),
      );
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
      expect(progress.last, 2);
      // The embedded image of page 1 is much larger than the preview.
      final widths = RegExp(r'/Width\s+(\d+)')
          .allMatches(String.fromCharCodes(pdf))
          .map((m) => int.parse(m[1]!))
          .toList();
      expect(widths.reduce((a, b) => a > b ? a : b), greaterThan(1500));
      expect(dir.listSync().where((e) => e.path.contains('export_')), isEmpty);
    });

    test('a crashing worker marks pages failed; retry recovers', () async {
      var crash = true;
      final doc = ScanDocument.inDir(
        dir,
        pool: WorkerPool(
          runner: (job) async {
            if (crash) throw StateError('isolate died');
            return runPipelineJob(job);
          },
        ),
      );
      addTearDown(doc.close);
      final p = doc.addCapture(photo()).single;
      await idle(doc);
      expect(p.status, PageStatus.failed);
      expect(doc.failedCount, 1);
      crash = false;
      doc.retry(p);
      await idle(doc);
      expect(p.status, PageStatus.done);
    });

    test('close deletes the scan folder', () async {
      final doc = ScanDocument.inDir(dir);
      doc.addCapture(photo());
      await idle(doc);
      doc.close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(dir.existsSync(), isFalse);
    });
  });
}
