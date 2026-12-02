import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scankit/core/cropper/document_cropper.dart';
import 'package:scankit/core/imaging/image_ops.dart';
import 'package:scankit/features/camera/capture_session.dart';
import 'package:scankit/features/camera/capture_worker.dart';

late Directory dir;

String writePhoto(String name, {bool book = false}) {
  final im = img.Image(width: book ? 1400 : 900, height: book ? 1000 : 1200);
  img.fill(im, color: img.ColorRgb8(60, 50, 45));
  if (book) {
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
  } else {
    img.fillRect(
      im,
      x1: 150,
      y1: 180,
      x2: 760,
      y2: 1040,
      color: img.ColorRgb8(240, 238, 230),
    );
  }
  final f = File('${dir.path}/$name')..writeAsBytesSync(img.encodeJpg(im));
  return f.path;
}

ShotJob job(int id, String raw, {bool book = false, CropperKind? cropper}) =>
    ShotJob(
      id: id,
      rawPath: raw,
      outDir: dir.path,
      idPrefix: 'x$id',
      cropper: cropper ?? CropperKind.edges,
      filter: PageFilter.original,
      book: book,
    );

/// Processor whose results the test releases manually.
class ManualProcessor {
  final jobs = <ShotJob>[];
  final _completers = <int, Completer<ShotResult>>{};

  Future<ShotResult> call(ShotJob j) {
    jobs.add(j);
    return (_completers[j.id] = Completer<ShotResult>()).future;
  }

  /// Finishes job [id] by actually processing it.
  void finish(int id) {
    final j = jobs.firstWhere((e) => e.id == id);
    _completers[id]!.complete(processShot(j));
  }

  void fail(int id) =>
      _completers[id]!.complete(ShotResult(id, const [], 'boom'));
}

void main() {
  setUp(() => dir = Directory.systemTemp.createTempSync('scankit_cap'));
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('processShot', () {
    test('page: saves, downsizes, auto-crops, renders; deletes raw', () {
      final raw = writePhoto('a.jpg');
      final r = processShot(job(1, raw));
      expect(r.ok, isTrue, reason: r.error);
      expect(r.pages, hasLength(1));
      final p = r.pages.single;
      for (final f in p.files) {
        expect(File(f).existsSync(), isTrue, reason: f);
      }
      expect(isFullQuad(p.quad), isFalse);
      expect(p.quad[0], closeTo(150 / 899, 0.03));
      expect(File(raw).existsSync(), isFalse);
      final thumb = img.decodeJpg(File(p.thumbPath).readAsBytesSync())!;
      expect(thumb.height, lessThanOrEqualTo(kThumbSide));
    });

    test('auto crop off keeps the full frame', () {
      final r = processShot(
        job(1, writePhoto('a.jpg'), cropper: CropperKind.none),
      );
      expect(isFullQuad(r.pages.single.quad), isTrue);
    });

    test('book: two pages sharing one source photo', () {
      final r = processShot(
        job(2, writePhoto('b.jpg', book: true), book: true),
      );
      expect(r.pages, hasLength(2));
      expect(r.pages[0].srcPath, r.pages[1].srcPath);
      expect(r.pages[0].flatten && r.pages[0].removeHands, isTrue);
      expect(r.pages[0].id, isNot(r.pages[1].id));
    });

    test('broken file gives an error result instead of throwing', () {
      final f = File('${dir.path}/bad.jpg')..writeAsStringSync('nope');
      final r = processShot(job(3, f.path));
      expect(r.ok, isFalse);
      expect(r.pages, isEmpty);
    });

    test('worker isolate processes a queue of shots', () async {
      final worker = await CaptureWorker.spawn();
      addTearDown(worker.dispose);
      final results = await Future.wait([
        for (var i = 0; i < 3; i++)
          worker.process(job(i, writePhoto('w$i.jpg'))),
      ]);
      expect(results.map((r) => r.id), [0, 1, 2]);
      expect(results.every((r) => r.ok), isTrue);
    });
  });

  group('CaptureSession', () {
    CaptureSession make(
      ManualProcessor p, {
      int limit = 100,
      bool book = false,
      int existing = 0,
    }) => CaptureSession(
      outDir: dir.path,
      processor: p.call,
      cropper: CropperKind.edges,
      pageLimit: limit,
      book: book,
      existingPages: existing,
    );

    test('counts processing shots and enforces the page limit', () async {
      final p = ManualProcessor();
      final s = make(p, limit: 3, existing: 1);
      s.addPhoto(writePhoto('1.jpg'));
      expect(s.pageCount, 1);
      expect(s.processingCount, 1);
      expect(s.canCapture(), isTrue);
      s.addPhoto(writePhoto('2.jpg'));
      expect(s.canCapture(), isFalse); // 1 existing + 2 = limit
      p.finish(0);
      p.finish(1);
      await s.waitIdle();
      expect(s.processingCount, 0);
      expect(s.pageCount, 2);
    });

    test('book shots count two pages each', () {
      final s = make(ManualProcessor(), book: true, limit: 4);
      expect(s.perShot, 2);
      s.addPhoto(writePhoto('1.jpg', book: true));
      expect(s.pageCount, 2);
      expect(s.canCapture(), isTrue);
      expect(s.canCapture(1), isFalse);
    });

    test('retake replaces the page in place and deletes the old one', () async {
      final p = ManualProcessor();
      final s = make(p);
      s.addPhoto(writePhoto('1.jpg'));
      s.addPhoto(writePhoto('2.jpg'));
      s.addPhoto(writePhoto('3.jpg'));
      for (var i = 0; i < 3; i++) {
        p.finish(i);
      }
      await s.waitIdle();
      final old = s.shots[1];
      final oldFiles = old.pages.single.files;
      s.startRetake(old);
      expect(s.retakeTarget, old);
      expect(s.canCapture(), isTrue);
      final fresh = s.addPhoto(writePhoto('new.jpg'));
      expect(s.shots, hasLength(3));
      expect(s.shots[1], fresh);
      expect(s.retakeTarget, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final f in oldFiles) {
        expect(File(f).existsSync(), isFalse);
      }
    });

    test(
      'deleting a shot while it is processing cleans up its output',
      () async {
        final p = ManualProcessor();
        final s = make(p);
        final shot = s.addPhoto(writePhoto('1.jpg'));
        s.remove(shot);
        expect(s.isEmpty, isTrue);
        p.finish(0);
        await s.waitIdle();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final left = dir.listSync().whereType<File>().where(
          (f) => f.path.contains('x0') || f.path.contains('_0_'),
        );
        expect(left, isEmpty);
      },
    );

    test('takePages keeps order and skips failed shots', () async {
      final p = ManualProcessor();
      final s = make(p);
      for (var i = 0; i < 3; i++) {
        s.addPhoto(writePhoto('$i.jpg'));
      }
      p.finish(2);
      p.fail(1);
      p.finish(0);
      await s.waitIdle();
      expect(s.shots[1].status, ShotStatus.failed);
      final pages = s.takePages();
      expect(pages.map((e) => e.id), [s.idPrefixFor(0), s.idPrefixFor(2)]);
      expect(s.isEmpty, isTrue);
      expect(pages.every((pg) => File(pg.outPath).existsSync()), isTrue);
    });

    test('discard deletes every captured file', () async {
      final p = ManualProcessor();
      final s = make(p);
      final raws = [writePhoto('1.jpg'), writePhoto('2.jpg')];
      for (final r in raws) {
        s.addPhoto(r);
      }
      p.finish(0);
      p.finish(1);
      await s.waitIdle();
      final files = [for (final sh in s.shots) ...sh.pages.single.files];
      s.discard();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      for (final f in [...files, ...raws]) {
        expect(File(f).existsSync(), isFalse, reason: f);
      }
    });
  });
}
