import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/scan/page_editor_screen.dart';
import 'package:scankit/features/scan/scan_session_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Camera that returns [shots] photos, then "back" (null).
class FakePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  FakePicker(this.files);
  final List<String> files;
  int calls = 0;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    calls++;
    if (calls > files.length) return null;
    return XFile(files[calls - 1]);
  }
}

class FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  FakePaths(this.root);
  final String root;

  @override
  Future<String?> getTemporaryPath() async => '$root/tmp';

  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/docs';
}

void main() {
  late Directory root;
  late List<String> photos;

  setUp(() {
    root = Directory.systemTemp.createTempSync('scankit_batch');
    PathProviderPlatform.instance = FakePaths(root.path);
    photos = [];
    for (var i = 0; i < 3; i++) {
      final im = img.Image(width: 800, height: 600);
      img.fill(im, color: img.ColorRgb8(60, 50, 45));
      img.fillRect(im, x1: 60, y1: 60, x2: 740, y2: 540,
          color: img.ColorRgb8(235, 232, 222));
      img.fillRect(im, x1: 390, y1: 60, x2: 410, y2: 540,
          color: img.ColorRgb8(130, 125, 120));
      final f = File('${root.path}/photo$i.jpg')
        ..writeAsBytesSync(img.encodeJpg(im));
      photos.add(f.path);
    }
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<void> pump(WidgetTester tester, Widget screen, {bool batch = true}) async {
    SharedPreferences.setMockInitialValues({'batch_capture': batch});
    final settings = await tester.runAsync(SettingsController.load);
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(home: screen),
      ),
    );
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 150 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  testWidgets('batch scan: camera reopens until back, all pages added',
      (tester) async {
    final picker = FakePicker(photos);
    ImagePickerPlatform.instance = picker;
    await pump(tester, const ScanSessionScreen(start: ScanStart.camera));
    await waitFor(tester, () => find.text('3 pages · Long-press or drag the handle to reorder').evaluate().isNotEmpty);
    expect(picker.calls, 4); // 3 photos + back
    expect(find.text('Page 3'), findsOneWidget);
    expect(find.byType(PageEditorScreen), findsNothing);
    expect(find.text('Batch'), findsOneWidget); // app bar toggle
    expect(tester.takeException(), isNull);
  });

  testWidgets('batch book scan: every spread becomes two pages',
      (tester) async {
    ImagePickerPlatform.instance = FakePicker(photos.take(2).toList());
    await pump(
      tester,
      const ScanSessionScreen(start: ScanStart.camera, book: true),
    );
    await waitFor(tester, () => find.text('Page 4').evaluate().isNotEmpty ||
        find.textContaining('4 pages').evaluate().isNotEmpty);
    await waitFor(tester, () => find.textContaining('Processing').evaluate().isEmpty);
    expect(find.textContaining('4 pages'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('single mode: one photo, then the editor opens', (tester) async {
    final picker = FakePicker(photos);
    ImagePickerPlatform.instance = picker;
    await pump(
      tester,
      const ScanSessionScreen(start: ScanStart.camera),
      batch: false,
    );
    await waitFor(tester, () => find.byType(PageEditorScreen).evaluate().isNotEmpty);
    expect(picker.calls, 1);
  });

  testWidgets('mode switch in the empty state is remembered', (tester) async {
    ImagePickerPlatform.instance = FakePicker(const []);
    await pump(tester, const ScanSessionScreen(), batch: false);
    await waitFor(tester, () => find.text('Batch').evaluate().isNotEmpty);
    await tester.tap(find.text('Batch').last);
    await tester.pump();
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getBool('batch_capture'), isTrue);
    expect(find.textContaining('camera reopens'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
