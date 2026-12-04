import 'dart:async';
import 'dart:io';
import 'dart:math' show Point;

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/camera/camera_screen.dart';
import 'package:scankit/features/crop/crop_screen.dart';
import 'package:scankit/features/document/scan_document.dart';
import 'package:scankit/features/results/results_screen.dart';
import 'package:scankit/features/camera/widgets/camera_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Minimal fake camera: one back camera, writes a synthetic photo per shot.
class FakeCamera extends CameraPlatform with MockPlatformInterfaceMixin {
  FakeCamera(this.dir, {this.denyPermission = false});

  final Directory dir;
  final bool denyPermission;
  int shots = 0;
  int _names = 0;
  int created = 0;
  int disposed = 0;
  bool takingPicture = false;
  bool overlapped = false;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
    CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    ),
  ];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings? mediaSettings,
  ) async {
    if (denyPermission) {
      throw CameraException('CameraAccessDenied', 'denied');
    }
    return ++created;
  }

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          1600,
          1200,
          ExposureMode.auto,
          true,
          FocusMode.auto,
          true,
        ),
      );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      StreamController<CameraErrorEvent>().stream; // never emits

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Widget buildPreview(int cameraId) =>
      const ColoredBox(color: Color(0xFF445566));

  @override
  Future<XFile> takePicture(int cameraId) async {
    if (takingPicture) overlapped = true;
    takingPicture = true;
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
    final f = File('${dir.path}/shot${_names++}.jpg');
    await f.writeAsBytes(img.encodeJpg(im));
    takingPicture = false;
    shots++;
    return XFile(f.path);
  }

  @override
  Future<void> lockCaptureOrientation(
    int cameraId,
    DeviceOrientation orientation,
  ) async {}

  @override
  Future<void> setFlashMode(int cameraId, FlashMode mode) async {}

  @override
  Future<void> setFocusMode(int cameraId, FocusMode mode) async {}

  @override
  Future<void> setFocusPoint(int cameraId, Point<double>? point) async {}

  @override
  Future<void> setExposurePoint(int cameraId, Point<double>? point) async {}

  @override
  Future<void> setJpegImageQuality(int cameraId, int quality) async {}

  @override
  Future<void> dispose(int cameraId) async => disposed++;
}

void main() {
  late Directory dir;
  late Directory docDir;
  late FakeCamera camera;
  late ScanDocument doc;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scankit_cam');
    docDir = Directory('${dir.path}/doc')..createSync();
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  /// Opens the camera for a fresh scan from a host page.
  Future<void> open(
    WidgetTester tester, {
    bool deny = false,
    bool batch = true,
    int existing = 0,
  }) async {
    camera = FakeCamera(dir, denyPermission: deny);
    CameraPlatform.instance = camera;
    SharedPreferences.setMockInitialValues({
      'camera_haptics': false,
      'camera_sound': false,
      'capture_batch': batch,
      'page_limit': 50,
    });
    final settings = await tester.runAsync(SettingsController.load);
    doc = ScanDocument.inDir(docDir);
    addTearDown(doc.close);
    for (var i = 0; i < existing; i++) {
      final f = File('${dir.path}/e$i.jpg')
        ..writeAsBytesSync(img.encodeJpg(img.Image(width: 40, height: 60)));
      doc.addCapture(f.path);
    }
    tester.view.physicalSize = const Size(420, 900);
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
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => CameraScreen(doc: doc)),
                  ),
                  child: const Text('open camera'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open camera'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  /// Like pumpAndSettle, but tolerates endless progress spinners.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Finder doneButton() => find.widgetWithText(FilledButton, 'Done');
  bool doneEnabled(WidgetTester t) =>
      t.widget<FilledButton>(doneButton()).onPressed != null;
  bool shutterReady(WidgetTester t) =>
      find.byType(ShutterButton).evaluate().isNotEmpty &&
      t.widget<ShutterButton>(find.byType(ShutterButton)).onPressed != null;

  testWidgets('batch: rapid shots, no navigation, Done opens results at once', (
    tester,
  ) async {
    await open(tester);
    await waitFor(tester, () => shutterReady(tester));
    expect(find.text('Batch'), findsOneWidget);
    expect(doneEnabled(tester), isFalse);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(ShutterButton));
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(find.text('3'), findsOneWidget); // badge counts queued shots
    await waitFor(tester, () => camera.shots == 3);
    expect(camera.overlapped, isFalse);
    expect(find.byType(CameraScreen), findsOneWidget);

    await waitFor(tester, () => doneEnabled(tester));
    await tester.tap(doneButton());
    await settle(tester);
    // Results open immediately, even if pages are still processing.
    expect(find.byType(ResultsScreen), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);
    await waitFor(tester, () => doc.allDone);
    await settle(tester);
    expect(find.text('Cropping Image...'), findsNothing);
    expect(doc.pages, hasLength(3));
  });

  testWidgets('single: shot -> Processing... -> crop -> results', (
    tester,
  ) async {
    await open(tester, batch: false);
    await waitFor(tester, () => shutterReady(tester));
    expect(find.text('Single'), findsOneWidget);
    await tester.tap(find.byType(ShutterButton));
    await tester.pump(const Duration(milliseconds: 30));
    await waitFor(
      tester,
      () =>
          find.text('Processing...').evaluate().isNotEmpty ||
          find.byType(CropScreen).evaluate().isNotEmpty,
    );
    await waitFor(tester, () => find.byType(CropScreen).evaluate().isNotEmpty);
    await settle(tester);
    expect(find.text('Retake'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await settle(tester);
    expect(find.byType(ResultsScreen), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets('single: Retake on the crop screen returns to the camera', (
    tester,
  ) async {
    await open(tester, batch: false);
    await waitFor(tester, () => shutterReady(tester));
    await tester.tap(find.byType(ShutterButton));
    await waitFor(tester, () => find.byType(CropScreen).evaluate().isNotEmpty);
    await settle(tester);
    await tester.tap(find.text('Retake'));
    await settle(tester);
    expect(find.byType(CropScreen), findsNothing);
    expect(find.byType(CameraScreen), findsOneWidget);
    expect(doc.pages, isEmpty);
  });

  testWidgets('mode switch in the camera is remembered', (tester) async {
    await open(tester);
    await waitFor(tester, () => shutterReady(tester));
    await tester.tap(find.text('Single'));
    await tester.pump();
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getBool('capture_batch'), isFalse);
  });

  testWidgets('closing with photos asks, then deletes everything', (
    tester,
  ) async {
    await open(tester);
    await waitFor(tester, () => shutterReady(tester));
    await tester.tap(find.byType(ShutterButton));
    await waitFor(tester, () => doneEnabled(tester));
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    expect(
      find.text("Captured pictures can't be restored. Discard?"),
      findsOneWidget,
    );
    await tester.tap(find.text('Keep scanning'));
    await settle(tester);
    expect(find.byType(CameraScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await settle(tester);
    await tester.tap(find.text('Discard'));
    await waitFor(tester, () => find.byType(CameraScreen).evaluate().isEmpty);
    expect(doc.closed, isTrue);
    await waitFor(tester, () => !docDir.existsSync());
  });

  testWidgets('thumbnail strip: delete and retake a page', (tester) async {
    await open(tester);
    await waitFor(tester, () => shutterReady(tester));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(ShutterButton));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await waitFor(tester, () => doneEnabled(tester) && camera.shots == 2);
    await tester.tap(find.byType(LastShotThumb));
    await settle(tester);
    expect(find.text('Captured pages · 2 pages'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete').first);
    await settle(tester);
    expect(find.text('Captured pages · 1 page'), findsOneWidget);
    await tester.tap(find.byTooltip('Retake').first);
    await settle(tester);
    expect(find.textContaining('Retaking page 1'), findsOneWidget);
    await tester.tap(find.byType(ShutterButton));
    await waitFor(tester, () => camera.shots == 3);
    await tester.pump();
    expect(find.textContaining('Retaking page 1'), findsNothing);
    expect(doc.pages, hasLength(1));
  });

  testWidgets('page limit stops the shutter with a message', (tester) async {
    await open(tester, existing: 48);
    await waitFor(tester, () => shutterReady(tester));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(ShutterButton));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await waitFor(tester, () => camera.shots == 2);
    await tester.tap(find.byType(ShutterButton));
    await tester.pump();
    expect(find.text('Page limit reached (50 pages)'), findsOneWidget);
    await settle(tester);
    expect(camera.shots, 2);
  });

  testWidgets('permission denied shows a helpful message', (tester) async {
    await open(tester, deny: true);
    await waitFor(
      tester,
      () => find.textContaining('needs camera access').evaluate().isNotEmpty,
    );
    expect(find.text('Open settings'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('app pause releases the camera, resume re-opens it', (
    tester,
  ) async {
    await open(tester);
    await waitFor(tester, () => camera.created == 1 && shutterReady(tester));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await waitFor(tester, () => camera.disposed == 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitFor(tester, () => camera.created == 2 && shutterReady(tester));
  });
}
