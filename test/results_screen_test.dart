import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scankit/core/imaging/image_ops.dart';
import 'package:scankit/core/pipeline/page_jobs.dart';
import 'package:scankit/core/pipeline/worker_pool.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/document/scan_document.dart';
import 'package:scankit/features/result/pdf_result_screen.dart';
import 'package:scankit/features/results/results_screen.dart';
import 'package:scankit/features/results/widgets/page_grid_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  FakePaths(this.root);
  final String root;
  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

/// Runs real jobs in an isolate, but prepare jobs wait until released.
class GatedRunner {
  final _gates = <Completer<void>>[];
  bool holdPrepare = true;

  Future<Object> call(PipelineJob job) async {
    if (job is PrepareJob && holdPrepare) {
      final g = Completer<void>();
      _gates.add(g);
      await g.future;
    }
    return Isolate.run(() => runPipelineJob(job));
  }

  int get waiting => _gates.where((g) => !g.isCompleted).length;
  void releaseOne() => _gates.firstWhere((g) => !g.isCompleted).complete();
  void releaseAll() {
    holdPrepare = false;
    for (final g in _gates) {
      if (!g.isCompleted) g.complete();
    }
  }
}

void main() {
  late Directory root;
  late ScanDocument doc;
  late GatedRunner runner;

  setUp(() {
    root = Directory.systemTemp.createTempSync('scankit_res');
    PathProviderPlatform.instance = FakePaths(root.path);
  });
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  String photo(int i) {
    final im = img.Image(width: 600, height: 800);
    img.fill(im, color: img.ColorRgb8(60, 50, 45));
    img.fillRect(
      im,
      x1: 80,
      y1: 100,
      x2: 520,
      y2: 700,
      color: img.ColorRgb8(240, 238, 230),
    );
    img.fillRect(
      im,
      x1: 150,
      y1: 300,
      x2: 450,
      y2: 330,
      color: img.ColorRgb8(30, 30, 30),
    );
    return (File(
      '${root.path}/p$i.jpg',
    )..writeAsBytesSync(img.encodeJpg(im))).path;
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> pump(WidgetTester tester, int pages) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await tester.runAsync(SettingsController.load);
    runner = GatedRunner();
    final docDir = Directory('${root.path}/doc')..createSync();
    doc = ScanDocument.inDir(docDir, pool: WorkerPool(runner: runner.call));
    for (var i = 0; i < pages; i++) {
      doc.addCapture(photo(i));
    }
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(builder: (_) => ResultsScreen(doc: doc)),
                ),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);
  }

  testWidgets('unfinished pages show "Cropping Image..." and update live; '
      'finished pages can be edited meanwhile', (tester) async {
    await pump(tester, 3);
    expect(find.text('1/3'), findsOneWidget);
    expect(find.text('Cropping Image...'), findsOneWidget);
    // Crop/rotate need the page to be prepared first.
    final rotate = find.widgetWithText(InkWell, 'Rotate left');
    expect(tester.widget<InkWell>(rotate).onTap, isNull);

    await waitFor(tester, () => runner.waiting == 2); // 2 workers busy
    runner.releaseOne();
    await waitFor(tester, () => doc.pages[0].status == PageStatus.done);
    await settle(tester);
    expect(find.text('Cropping Image...'), findsNothing);
    expect(tester.widget<InkWell>(rotate).onTap, isNotNull);

    // Edit page 1 while pages 2 and 3 are still processing. Both workers
    // are busy, so the edit runs as soon as one is free (priority).
    await tester.tap(rotate);
    await tester.pump();
    expect(doc.pages[0].spec.rotation, 270);
    runner.releaseOne(); // page 2 finishes -> page 1's edit runs next
    await waitFor(tester, () => doc.pages[0].status == PageStatus.done);
    expect(doc.pages[2].busy, isTrue);

    // Swipe to page 3: still processing.
    for (var i = 0; i < 2; i++) {
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await settle(tester);
    }
    expect(find.text('3/3'), findsOneWidget);
    expect(find.text('Cropping Image...'), findsOneWidget);
    runner.releaseAll();
    await waitFor(tester, () => doc.allDone);
    await settle(tester);
    expect(find.text('Cropping Image...'), findsNothing);
    await tester.runAsync(() async => doc.close());
  });

  testWidgets('filter strip, apply to all, compare', (tester) async {
    await pump(tester, 2);
    runner.releaseAll();
    await waitFor(tester, () => doc.allDone);
    await settle(tester);

    await tester.tap(find.widgetWithText(InkWell, 'Filter'));
    await settle(tester);
    // Chips live in a lazily built horizontal list.
    final strip = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .last;
    Future<Finder> chip(String label) async {
      final f = find.widgetWithText(ChoiceChip, label);
      await tester.scrollUntilVisible(f, 80, scrollable: strip);
      await tester.pump();
      return f;
    }

    for (final f in [
      'Original',
      'Magic Color',
      'Enhance',
      'No Shadow',
      'B&W',
    ]) {
      expect(await chip(f), findsOneWidget, reason: f);
    }
    await tester.tap(await chip('B&W'));
    await waitFor(tester, () => doc.allDone);
    expect(doc.pages[0].spec.filter, PageFilter.bw);
    expect(doc.pages[1].spec.filter, isNot(PageFilter.bw));

    // Apply to all re-queues the other pages with the current filter.
    await tester.tap(find.text('Apply to all pages'));
    await tester.pump();
    expect(doc.pages[1].spec.filter, PageFilter.bw);
    await waitFor(tester, () => doc.allDone);
    await tester.tap(await chip('No Shadow'));
    await tester.pump();
    expect(
      doc.pages.every((p) => p.spec.filter == PageFilter.brighten),
      isTrue,
    );
    await waitFor(tester, () => doc.allDone);
    await settle(tester);

    // Compare: hold shows the original, release shows the result.
    final g = await tester.startGesture(tester.getCenter(find.text('Compare')));
    await tester.pump();
    expect(find.text('Original'), findsWidgets);
    expect(find.widgetWithText(Chip, 'Original'), findsOneWidget);
    await g.up();
    await tester.pump();
    expect(find.widgetWithText(Chip, 'Original'), findsNothing);
    await tester.runAsync(() async => doc.close());
  });

  testWidgets('grid: reorder, delete, jump', (tester) async {
    await pump(tester, 3);
    runner.releaseAll();
    await waitFor(tester, () => doc.allDone);
    final ids = [for (final p in doc.pages) p.id];
    await tester.tap(find.byTooltip('All pages'));
    await settle(tester);
    expect(find.byType(PageGridScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Delete').first);
    await settle(tester);
    expect(doc.pages.map((p) => p.id), ids.sublist(1));
    // Long-press drag page 2 onto page 1.
    final from = tester.getCenter(find.text('2'));
    final to = tester.getCenter(find.text('1'));
    final g = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 600));
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(doc.pages.map((p) => p.id), [ids[2], ids[1]]);
    await tester.tap(find.text('2'));
    await settle(tester);
    expect(find.byType(PageGridScreen), findsNothing);
    expect(find.text('2/2'), findsOneWidget);
    await tester.runAsync(() async => doc.close());
  });

  testWidgets('leaving asks to discard and deletes temp files', (tester) async {
    await pump(tester, 1);
    runner.releaseAll();
    await waitFor(tester, () => doc.allDone);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(find.text('Discard scan?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    await tester.tap(find.text('Discard'));
    await settle(tester);
    expect(find.byType(ResultsScreen), findsNothing);
    expect(doc.closed, isTrue);
    await waitFor(tester, () => !doc.dir.existsSync());
  });

  testWidgets('save exports a PDF and frees temp files', (tester) async {
    await pump(tester, 2);
    runner.releaseAll();
    await waitFor(tester, () => doc.allDone);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await settle(tester);
    // Save sheet: name + page size, then Save.
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await waitFor(
      tester,
      () => find.byType(PdfResultScreen).evaluate().isNotEmpty,
    );
    await settle(tester);
    expect(find.textContaining('2 pages'), findsWidgets);
    final pdfs = Directory('${root.path}/docs/pdfs').listSync();
    expect(pdfs, hasLength(1));
    final bytes = File(pdfs.single.path).readAsBytesSync();
    expect(String.fromCharCodes(bytes.sublist(0, 5)), '%PDF-');
    await waitFor(tester, () => !doc.dir.existsSync());
  });
}
