import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:scankit/core/imaging/image_ops.dart';
import 'package:scankit/core/pdf/pdf_builder.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/scan/models/scan_page.dart';
import 'package:scankit/features/scan/page_editor_screen.dart';
import 'package:scankit/features/scan/scan_session.dart';
import 'package:scankit/features/scan/widgets/crop_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A fake "photo": grey desk with a white sheet of paper and text lines.
Uint8List _photo({int w = 900, int h = 1200}) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(90, 90, 100));
  img.fillRect(im, x1: 120, y1: 150, x2: 780, y2: 1050,
      color: img.ColorRgb8(235, 232, 225));
  for (var y = 250; y < 1000; y += 60) {
    img.fillRect(im, x1: 180, y1: y, x2: 700, y2: y + 12,
        color: img.ColorRgb8(30, 30, 30));
  }
  return img.encodeJpg(im, quality: 92);
}

/// Lets real async work (file IO, isolates) progress until [done].
Future<void> _waitFor(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 60 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(done(), isTrue, reason: 'timed out waiting');
}

void main() {
  late Directory dir;
  late ScanSession session;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scankit_test');
    session = ScanSession.inDir(dir);
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  testWidgets('editor: drag corner, rotate, filter, done applies edits',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await tester.runAsync(SettingsController.load);
    late ScanPage page;
    await tester.runAsync(() async {
      page = await session.addImage(_photo());
    });
    expect(page.width, 900);
    expect(page.height, 1200);
    expect(File(page.outPath).existsSync(), isTrue);

    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PageEditorScreen(session: session, page: page),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(CropEditor), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Locate the top-left corner handle the same way the widget does.
    final box = tester.getRect(find.byType(CropEditor));
    const pad = 28.0;
    final scale = [
      (box.width - pad * 2) / 900,
      (box.height - pad * 2) / 1200,
    ].reduce((a, b) => a < b ? a : b);
    final imgRect = Rect.fromCenter(
      center: box.center,
      width: 900 * scale,
      height: 1200 * scale,
    );
    // Drag top-left corner onto the paper's top-left (120,150).
    final target = imgRect.topLeft + Offset(120 * scale, 150 * scale);
    final gesture = await tester.startGesture(imgRect.topLeft);
    await tester.pump(const Duration(milliseconds: 50));
    await gesture.moveTo(imgRect.topLeft + const Offset(10, 10));
    await tester.pump();
    // Magnifier shows while dragging.
    expect(find.byType(RawMagnifier), findsOneWidget);
    await gesture.moveTo(target);
    await tester.pump();
    await gesture.up();
    await tester.pump();
    expect(find.byType(RawMagnifier), findsNothing);

    // Rotate right, then switch to the filter tab and pick B&W.
    await tester.tap(find.text('Rotate right'));
    await tester.pump();
    await tester.tap(find.text('Filter'));
    await tester.pump();
    await _waitFor(tester, () => find.byType(Image).evaluate().isNotEmpty);
    await tester.ensureVisible(find.text('B&W'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('B&W'));
    await tester.pump();
    await _waitFor(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    expect(find.byType(Image), findsWidgets);
    expect(find.text('Something went wrong'), findsNothing);
    expect(tester.takeException(), isNull);

    // Done -> applies the edit in the background.
    await tester.tap(find.text('Done'));
    await tester.pump();
    await _waitFor(tester, () => page.version == 1);
    await _waitFor(
      tester,
      () => find.byType(PageEditorScreen).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();

    expect(page.version, 1);
    expect(page.rotation, 90);
    expect(page.filter, PageFilter.bw);
    expect(isFullQuad(page.quad), isFalse);
    expect(File(page.outPath).existsSync(), isTrue);
    expect(find.byType(PageEditorScreen), findsNothing);

    // After rotation the image is landscape-shaped crop of the paper.
    final out = img.decodeJpg(File(page.outPath).readAsBytesSync())!;
    expect(out.width, greaterThan(out.height));
    // New pages inherit the last used filter.
    expect(session.defaultFilter, PageFilter.bw);
  });

  test('session: add, reorder, rotate, delete and build PDF', () async {
    final a = await session.addImage(_photo());
    final b = await session.addImage(_photo(w: 1200, h: 800));
    final c = await session.addImage(_photo(w: 600, h: 600));
    expect(session.pages, [a, b, c]);

    session.reorder(0, 2); // move first to last
    expect(session.pages, [b, c, a]);
    session.reorder(2, 0);
    expect(session.pages, [a, b, c]);

    await session.rotate(b);
    expect(b.rotation, 90);
    final rotated = img.decodeJpg(File(b.outPath).readAsBytesSync())!;
    expect(rotated.height, greaterThan(rotated.width));

    session.remove(c);
    expect(session.pages, [a, b]);

    for (final size in PdfPageSize.values) {
      final pdf = await session.buildPdf(size, 'test');
      expect(String.fromCharCodes(pdf.sublist(0, 5)), '%PDF-');
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(String.fromCharCodes(pdf)).length,
        2,
      );
    }
  });
}
