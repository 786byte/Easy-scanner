import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show Point;

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/camera/camera_screen.dart';
import 'package:scankit/features/camera/capture_worker.dart';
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
  late FakeCamera camera;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scankit_cam');
  });
  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  /// Pumps a host page with a button that opens the camera; returns a
  /// holder for the popped result.
  Future<List<List<CapturedPage>?>> open(
    WidgetTester tester, {
    bool deny = false,
    int limit = 100,
    int existing = 0,
  }) async {
    camera = FakeCamera(dir, denyPermission: deny);
    CameraPlatform.instance = camera;
    SharedPreferences.setMockInitialValues({
      'camera_haptics': false,
      'camera_sound': false,
      'page_limit': limit,
    });
    final settings = await tester.runAsync(SettingsController.load);
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final results = <List<CapturedPage>?>[];
    await tester.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () async {
                    results.add(
                      await Navigator.push<List<CapturedPage>>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CameraScreen(
                            outDir: dir.path,
                            existingPages: existing,
                            processor: (job) =>
                                Isolate.run(() => processShot(job)),
                          ),
                        ),
                      ),
                    );
                  },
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
    return results;
  }

  Future<void> waitFor(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  /// Like pumpAndSettle, but tolerates the endless "processing" spinner.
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

  testWidgets('rapid shots: no navigation, queue, badge, then Done', (
    tester,
  ) async {
    final results = await open(tester);
    await waitFor(
      tester,
      () =>
          find.byType(ShutterButton).evaluate().isNotEmpty &&
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
              null,
    );
    expect(doneEnabled(tester), isFalse);

    // Three quick taps.
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(ShutterButton));
      await tester.pump(const Duration(milliseconds: 30));
    }
    // Badge counts queued shots immediately.
    expect(find.text('3'), findsOneWidget);
    await waitFor(tester, () => camera.shots == 3);
    expect(camera.overlapped, isFalse, reason: 'captures must not overlap');
    expect(find.byType(CameraScreen), findsOneWidget);

    await waitFor(tester, () => doneEnabled(tester));
    await tester.tap(doneButton());
    await waitFor(tester, () => results.isNotEmpty);
    await settle(tester);
    expect(results.single, hasLength(3));
    expect(results.single!.every((p) => File(p.outPath).existsSync()), isTrue);
    expect(find.byType(CameraScreen), findsNothing);
  });

  testWidgets('closing with photos asks before discarding and cleans up', (
    tester,
  ) async {
    final results = await open(tester);
    await waitFor(
      tester,
      () =>
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
          null,
    );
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    expect(results.single, isNull);
    final left = dir.listSync().whereType<File>().toList();
    expect(left, isEmpty, reason: left.map((f) => f.path).join('\n'));
  });

  testWidgets('thumbnail strip: delete and retake a page', (tester) async {
    await open(tester);
    await waitFor(
      tester,
      () =>
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
          null,
    );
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
    // Still one page: the retake replaced it.
    await waitFor(tester, () => doneEnabled(tester));
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('page limit stops the shutter with a message', (tester) async {
    // 48 pages already in the scan, limit 50: two more fit.
    await open(tester, limit: 50, existing: 48);
    await waitFor(
      tester,
      () =>
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
          null,
    );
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
    expect(tester.takeException(), isNull);
  });

  testWidgets('app pause releases the camera, resume re-opens it', (
    tester,
  ) async {
    await open(tester);
    await waitFor(
      tester,
      () =>
          camera.created == 1 &&
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
              null,
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await waitFor(tester, () => camera.disposed == 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await waitFor(
      tester,
      () =>
          camera.created == 2 &&
          tester.widget<ShutterButton>(find.byType(ShutterButton)).onPressed !=
              null,
    );
  });
}
