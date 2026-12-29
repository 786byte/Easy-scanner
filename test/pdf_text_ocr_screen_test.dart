import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scankit/core/ocr/ocr_engine.dart';
import 'package:scankit/core/ocr/ocr_job.dart';
import 'package:scankit/core/ocr/ocr_models.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/pdf_text/output_target.dart';
import 'package:scankit/features/pdf_text/pdf_text_controller.dart';
import 'package:scankit/features/pdf_text/pdf_text_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const fx = 'test/fixtures/pdf';

class FakeEngine implements OcrEngine {
  FakeEngine(this.conf, {this.onPage});
  final Map<int, int> conf;
  final void Function(int index)? onPage;
  final read = <int>[];

  @override
  Future<int> open(String pdfPath) async => 3;
  @override
  Future<void> init(String dataPath, {String languages = 'ben+eng'}) async {
    expect(File('$dataPath/tessdata/ben.traineddata').existsSync(), isTrue);
  }

  @override
  Future<OcrPageResult> page(int index, {int dpi = 300}) async {
    read.add(index);
    onPage?.call(index);
    await Future<void>.microtask(() {}); // no timers: fake-async friendly
    return OcrPageResult('পৃষ্ঠা ${index + 1} এর লেখা', conf[index + 1] ?? 93);
  }

  @override
  Future<void> stop() async {}
  @override
  Future<void> close() async {}
}

class OcrPlatform extends PdfTextPlatform {
  OcrPlatform(this.root);
  final Directory root;
  Map<int, int> conf = {2: 48};
  void Function(int index)? onPage;
  FakeEngine? lastEngine;
  Uri Function(OcrModelSet, String)? urlFor;
  List<({String name, Stream<List<int>> data})>? pickResult;

  @override
  Future<LocatedSink> createSink(
    OutputTarget target,
    String name,
    String mime,
  ) {
    final label = switch (target) {
      SharedFolderTarget(:final label) => label,
      LocalFolderTarget(:final label) => label,
      AskFolderTarget() => throw StateError('ask'),
    };
    return LocalTextSink.create(Directory('${root.path}/out/$label'), name);
  }

  @override
  Future<OcrModels> models() async =>
      OcrModels(Directory('${root.path}/ocr'), urlFor: urlFor);
  @override
  Future<Directory> ocrJobsRoot() async => Directory('${root.path}/jobs');
  @override
  OcrEngine ocrEngine() => lastEngine = FakeEngine(conf, onPage: onPage);
  @override
  Future<List<({String name, Stream<List<int>> data})>?>
  pickModelFiles() async => pickResult;
  @override
  Future<Map<String, Object?>?> pickFolder(String? initialUri) async => {
    'kind': 'tree',
    'label': 'Picked',
  };
  @override
  Future<bool> startBackground(
    String a,
    String b,
    String c,
    void Function() d,
  ) async => true;
  @override
  Future<void> updateBackground(String a, String b, int p, int m) async {}
  @override
  Future<void> stopBackground({String? title, String? text}) async {}
  @override
  Future<void> deleteCacheCopy(String path) async {}
}

Uint8List fakeModel(int n) => Uint8List.fromList(List.filled(n, 7));

void main() {
  late Directory root;
  late OcrPlatform platform;
  late PdfTextController c;

  setUp(() {
    root = Directory.systemTemp.createTempSync('ocr_ui');
    platform = OcrPlatform(root);
    c = PdfTextController(platform: platform);
  });
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<void> wait(
    WidgetTester t,
    bool Function() done, {
    int max = 300,
  }) async {
    for (var i = 0; i < max && !done(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue, reason: 'timed out (modelError: ${c.modelError})');
  }

  Future<void> pumpScreen(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await t.runAsync(SettingsController.load);
    t.view.physicalSize = const Size(420, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(home: PdfTextScreen(controller: c)),
      ),
    );
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
  }

  /// Copy of the scanned fixture (OCR moves cache copies into the job).
  PdfTextSource scanned() {
    final copy = File('${root.path}/cache.pdf');
    File('$fx/scanned.pdf').copySync(copy.path);
    return PdfTextSource(
      path: copy.path,
      name: 'scanned.pdf',
      size: copy.lengthSync(),
      defaultFolder: {'kind': 'mediastore', 'label': 'Download'},
      isCacheCopy: true,
    );
  }

  Future<void> loadScanned(WidgetTester t) async {
    await pumpScreen(t);
    await t.runAsync(() => c.load(scanned()));
    await t.pump();
    expect(find.text('This PDF needs OCR'), findsOneWidget);
  }

  testWidgets('scanned PDF: import models, OCR, low-confidence list', (
    t,
  ) async {
    await loadScanned(t);
    await t.tap(find.text('Continue with OCR'));
    await wait(t, () => c.stage == PdfTextStage.ocrSetup);
    await t.pump();
    // Download offer shows the exact sizes; best is the default.
    expect(find.text('Download 25.2 MB'), findsOneWidget);
    expect(find.text('Smaller models (4.7 MB, less accurate)'), findsOneWidget);
    expect(find.text('Start OCR'), findsNothing);

    // Import only Bangla first: still needs English.
    platform.pickResult = [
      (name: 'ben.traineddata', data: Stream.value(fakeModel(300000))),
    ];
    await t.tap(find.text('Import model files from phone'));
    await wait(
      t,
      () => find.textContaining('Still needed').evaluate().isNotEmpty,
    );
    expect(find.text('Still needed: eng.traineddata'), findsOneWidget);
    platform.pickResult = [
      (name: 'eng.traineddata', data: Stream.value(fakeModel(300000))),
    ];
    await t.tap(find.text('Import model files from phone'));
    await wait(t, () => c.modelsReady);
    await t.pump();
    expect(find.text('OCR models ready. Works offline.'), findsOneWidget);

    await t.tap(find.text('Start OCR'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    await t.pump();
    expect(find.text('Saved 3 pages'), findsOneWidget);
    expect(find.text('Low-confidence pages: please proofread'), findsOneWidget);
    expect(find.text('Page 2 · 48%'), findsOneWidget);
    final md = File('${root.path}/out/Download/scanned.md').readAsStringSync();
    expect('## Page '.allMatches(md).length, 3);
    expect(md, contains('OCR confidence 48%'));
    // Job finished: nothing left to resume, temp copy removed.
    expect(
      await t.runAsync(() => OcrJob.list(Directory('${root.path}/jobs'))),
      isEmpty,
    );
  });

  testWidgets('download the best models with progress', (t) async {
    // Widget tests mock HttpClient (HTTP 400); use real sockets here.
    final mocked = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = mocked);
    final server = await t.runAsync(() => HttpServer.bind('127.0.0.1', 0));
    addTearDown(() => server!.close(force: true));
    final sizes = kModelBytes[OcrModelSet.best]!;
    server!.listen((req) async {
      final lang = req.uri.pathSegments.last.split('.').first;
      final bytes = fakeModel(sizes[lang]!);
      req.response.contentLength = bytes.length;
      req.response.add(bytes);
      await req.response.close();
    });
    platform.urlFor = (s, l) =>
        Uri.parse('http://127.0.0.1:${server.port}/${s.name}/$l.traineddata');
    await loadScanned(t);
    await t.tap(find.text('Continue with OCR'));
    await wait(t, () => c.stage == PdfTextStage.ocrSetup);
    await t.pump();
    await t.tap(find.text('Download 25.2 MB'));
    await t.pump();
    expect(find.textContaining(' of 25.2 MB'), findsOneWidget);
    await wait(t, () => c.modelsReady || c.modelError != null, max: 3000);
    expect(c.modelError, isNull);
    await t.pump();
    expect(find.text('OCR models ready. Works offline.'), findsOneWidget);
    expect((await t.runAsync(platform.models))!.installed, OcrModelSet.best);
  });

  Future<void> installModels(WidgetTester t) => t.runAsync(() async {
    await (await platform.models()).import([
      (name: 'ben.traineddata', data: Stream.value(fakeModel(300000))),
      (name: 'eng.traineddata', data: Stream.value(fakeModel(300000))),
    ]);
  });

  testWidgets('pause and resume', (t) async {
    await installModels(t);
    platform.onPage = (i) {
      if (i == 1) c.cancel();
    };
    await loadScanned(t);
    await t.tap(find.text('Continue with OCR'));
    await wait(t, () => c.stage == PdfTextStage.ocrSetup);
    await t.pump();
    await t.tap(find.text('Start OCR'));
    await wait(t, () => c.stage == PdfTextStage.paused);
    await t.pump();
    expect(find.text('Paused: 1 of 3 pages done.'), findsOneWidget);
    platform.onPage = null;
    await t.tap(find.text('Resume'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    expect(platform.lastEngine!.read, [1, 2]); // page 1 was not read again
    expect(c.result!.pagesWritten, 3);
  });

  testWidgets('after a crash, the job is offered and resumed on next open', (
    t,
  ) async {
    await installModels(t);
    // A job from a previous run that stopped after page 1.
    final pdf = File('${root.path}/x.pdf');
    File('$fx/scanned.pdf').copySync(pdf.path);
    final job = (await t.runAsync(
      () => OcrJob.create(
        root: Directory('${root.path}/jobs'),
        pdfPath: pdf.path,
        move: true,
        sourceName: 'book.pdf',
        title: 'book',
        pageCount: 3,
        from: 1,
        to: 3,
        target: {
          'kind': 'shared',
          'spec': {'kind': 'mediastore', 'label': 'Documents'},
          'same': true,
        },
      ),
    ))!;
    await t.runAsync(() => job.savePage(1, 'প্রথম পৃষ্ঠা', 88));

    await pumpScreen(t);
    await wait(t, () => c.pendingJobs.isNotEmpty);
    await t.pump();
    expect(
      find.text('Unfinished OCR: book.pdf (1 of 3 pages)'),
      findsOneWidget,
    );
    await t.tap(find.text('Resume'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    await t.pump();
    expect(platform.lastEngine!.read, [1, 2]);
    expect(find.text('Saved 3 pages'), findsOneWidget);
    final txt = File('${root.path}/out/Documents/book.txt').readAsStringSync();
    expect(txt, startsWith('প্রথম পৃষ্ঠা'));
    expect(
      await t.runAsync(() => OcrJob.list(Directory('${root.path}/jobs'))),
      isEmpty,
    );
  });
}
