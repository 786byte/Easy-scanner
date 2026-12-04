import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/cropper/document_cropper.dart';
import '../../core/l10n/strings.dart';
import '../../core/platform/native_bridge.dart';
import '../../core/settings/settings_controller.dart';
import '../crop/crop_screen.dart';
import '../document/scan_document.dart';
import '../results/results_screen.dart';
import 'capture_session.dart';
import 'widgets/camera_controls.dart';
import 'widgets/captured_strip.dart';

enum _CamState { starting, ready, denied, busy, noCamera }

/// Why the camera was opened.
enum CameraPurpose {
  /// New scan from the home screen. Done opens the results screen.
  fresh,

  /// "Add page" from the results screen. Done returns there.
  addMore,

  /// Retake one page from the results screen: one shot replaces it.
  retake,
}

/// In-app camera.
///
/// * Batch: the shutter returns instantly, pages are queued for background
///   processing; tap Done when finished.
/// * Single: after the shot a short "Processing..." overlay, then the crop
///   screen, then the results screen.
class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.doc,
    this.book = false,
    this.splitBook = true,
    this.purpose = CameraPurpose.fresh,
    this.retakePage,
  });

  final ScanDocument doc;
  final bool book;
  final bool splitBook;
  final CameraPurpose purpose;
  final DocPage? retakePage;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  CameraController? _controller;
  _CamState _state = _CamState.starting;
  bool _initializing = false;
  int _generation = 0;
  List<CameraDescription>? _cameras;

  late final CaptureSession _session;

  /// Single mode: waiting for the shot to be processed before cropping.
  bool _singleBusy = false;
  bool get _batch =>
      widget.purpose != CameraPurpose.retake && context.readSettings.batchMode;

  /// Shutter presses waiting for the camera to take them.
  int _queued = 0;
  bool _capturing = false;

  final _previewKey = GlobalKey();
  final _thumbKey = GlobalKey();

  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final AnimationController _fly = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final AnimationController _focusAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  String? _flyPath;
  Rect? _flyFrom;
  Rect? _flyTo;
  Offset? _focusPoint;
  String? _toast;
  Timer? _toastTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final settings = context.readSettings;
    widget.doc.cropper = settings.autoCrop
        ? CropperKind.edges
        : CropperKind.none;
    _session = CaptureSession(
      widget.doc,
      book: widget.book,
      splitBook: widget.splitBook,
      pageLimit: settings.pageLimit,
    );
    if (widget.retakePage != null) _session.startRetake(widget.retakePage!);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    NativeBridge.keepScreenOn(true);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _controller?.dispose();
    _controller = null;
    _flash.dispose();
    _fly.dispose();
    _focusAnim.dispose();
    _toastTimer?.cancel();
    _session.dispose();
    // A fresh scan that never reached the results screen owns the document.
    if (widget.purpose == CameraPurpose.fresh && !_handedOver) {
      widget.doc.close();
    }
    SystemChrome.setPreferredOrientations(const []);
    NativeBridge.keepScreenOn(false);
    super.dispose();
  }

  // --------------------------------------------------------------------------
  // Camera lifecycle
  // --------------------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // Free the camera for other apps; never while the permission dialog
      // of our own initialization is showing.
      if (_controller != null) _releaseCamera();
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && !_initializing) _initCamera();
    }
  }

  Future<void> _releaseCamera() async {
    _generation++;
    final c = _controller;
    _controller = null;
    _queued = 0;
    if (mounted) setState(() => _state = _CamState.starting);
    await c?.dispose();
  }

  Future<void> _initCamera() async {
    if (_initializing) return;
    _initializing = true;
    final gen = ++_generation;
    if (mounted) setState(() => _state = _CamState.starting);
    CameraController? c;
    try {
      _cameras ??= await availableCameras();
      final cams = _cameras!;
      if (cams.isEmpty) {
        _setState(_CamState.noCamera);
        return;
      }
      final cam = cams.firstWhere(
        (d) => d.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      c = CameraController(
        cam,
        ResolutionPreset.ultraHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await c.initialize();
      if (gen != _generation || !mounted) {
        await c.dispose();
        return;
      }
      await _configure(c);
      if (gen != _generation || !mounted) {
        await c.dispose();
        return;
      }
      _controller = c;
      _setState(_CamState.ready);
    } on CameraException catch (e) {
      await c?.dispose();
      if (gen != _generation) return;
      _setState(
        e.code == 'CameraAccessDenied' ||
                e.code == 'CameraAccessDeniedWithoutPrompt' ||
                e.code == 'CameraAccessRestricted'
            ? _CamState.denied
            : _CamState.busy,
      );
    } catch (_) {
      await c?.dispose();
      if (gen == _generation) _setState(_CamState.busy);
    } finally {
      _initializing = false;
    }
  }

  Future<void> _configure(CameraController c) async {
    Future<void> attempt(Future<void> Function() f) async {
      try {
        await f();
      } catch (_) {
        // Optional features: not every device supports them.
      }
    }

    final flash = _flashFor(context.readSettings.flashMode);
    await attempt(() => c.lockCaptureOrientation(DeviceOrientation.portraitUp));
    await attempt(() => c.setFlashMode(flash));
    await attempt(() => c.setFocusMode(FocusMode.auto));
    await attempt(() => c.setJpegImageQuality(92));
    await attempt(() async {
      if (await c.isZeroShutterLagSupported()) {
        await c.setZeroShutterLagEnabled(true);
      }
    });
  }

  void _setState(_CamState s) {
    if (mounted) setState(() => _state = s);
  }

  static FlashMode _flashFor(String m) => switch (m) {
    'auto' => FlashMode.auto,
    'on' => FlashMode.always,
    _ => FlashMode.off,
  };

  // --------------------------------------------------------------------------
  // Capture
  // --------------------------------------------------------------------------

  /// True once the document was passed on to the results screen.
  bool _handedOver = false;

  void _onShutter() {
    final s = context.s;
    if (_singleBusy) return;
    // Single mode and retake: one shot at a time.
    if (!_batch && (_queued > 0 || _capturing)) return;
    if (!_session.canCapture(_queued)) {
      _showToast(s.pageLimitReached(_session.pageLimit));
      return;
    }
    // Don't let a huge backlog build up on slow devices.
    if (_queued >= 3) return;
    final settings = context.readSettings;
    if (settings.haptics) HapticFeedback.lightImpact();
    if (settings.shutterSound) NativeBridge.shutterSound();
    _flash.forward(from: 0);
    setState(() => _queued++);
    _pump();
  }

  /// Takes queued pictures one after another (the camera allows only one
  /// capture at a time). The shutter stays usable meanwhile.
  Future<void> _pump() async {
    if (_capturing) return;
    _capturing = true;
    try {
      while (_queued > 0 && mounted) {
        final c = _controller;
        if (c == null || !c.value.isInitialized) {
          _queued = 0;
          break;
        }
        try {
          final file = await c.takePicture();
          if (!mounted) return;
          final pages = _session.addPhoto(file.path, priority: !_batch);
          if (widget.purpose == CameraPurpose.retake) {
            _queued = 0;
            Navigator.pop(context, true);
            return;
          }
          if (_batch) {
            _startFly(pages.first.capture.rawPath);
          } else {
            _queued = 0;
            unawaited(_afterSingleShot(pages));
            break;
          }
        } on CameraException {
          if (mounted) _showToast(context.s.cameraBusy);
          _queued = 0;
          break;
        }
        if (mounted) setState(() => _queued = _queued > 0 ? _queued - 1 : 0);
      }
    } finally {
      _capturing = false;
      if (mounted) setState(() {});
    }
  }

  /// Single mode: wait for processing, then crop, then results.
  Future<void> _afterSingleShot(List<DocPage> pages) async {
    setState(() => _singleBusy = true);
    final page = pages.first;
    while (mounted && page.busy && !page.removed) {
      await Future<void>.delayed(const Duration(milliseconds: 60));
    }
    if (!mounted) return;
    setState(() => _singleBusy = false);
    if (page.status == PageStatus.failed) {
      _showToast(context.s.shotFailed);
      _session.remove(page);
      return;
    }
    if (pages.length > 1) {
      _finish(); // book spread: both pages go straight to the results
      return;
    }
    final outcome = await CropScreen.open(
      context,
      widget.doc,
      page,
      singleShot: true,
    );
    if (!mounted) return;
    if (outcome == CropOutcome.confirmed) {
      _finish();
    } else {
      _session.remove(page); // retake (or back): drop it, stay in camera
    }
  }

  /// Leaves the camera with the captured pages.
  void _finish() {
    if (widget.purpose == CameraPurpose.fresh) {
      _handedOver = true;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ResultsScreen(doc: widget.doc, book: widget.book),
        ),
      );
    } else {
      Navigator.pop(context, true);
    }
  }

  void _startFly(String path) {
    final previewBox =
        _previewKey.currentContext?.findRenderObject() as RenderBox?;
    final thumbBox = _thumbKey.currentContext?.findRenderObject() as RenderBox?;
    final stackBox = context.findRenderObject() as RenderBox?;
    if (previewBox == null || thumbBox == null || stackBox == null) return;
    Rect rectOf(RenderBox b) {
      final topLeft = stackBox.globalToLocal(b.localToGlobal(Offset.zero));
      return topLeft & b.size;
    }

    var from = rectOf(previewBox);
    if (from.width < 120 || from.height < 120) {
      // Preview not laid out (e.g. camera restarting): fly from the centre.
      from = Rect.fromCenter(
        center: stackBox.size.center(Offset.zero),
        width: stackBox.size.width * 0.7,
        height: stackBox.size.height * 0.5,
      );
    } else {
      from = from.deflate(24);
    }
    setState(() {
      _flyPath = path;
      _flyFrom = from;
      _flyTo = rectOf(thumbBox);
    });
    _fly.forward(from: 0).whenComplete(() {
      if (mounted) setState(() => _flyPath = null);
    });
  }

  Future<void> _onTapPreview(TapUpDetails d) async {
    final c = _controller;
    final box = _previewKey.currentContext?.findRenderObject() as RenderBox?;
    if (c == null || box == null) return;
    final p = d.localPosition;
    final point = Offset(
      (p.dx / box.size.width).clamp(0.0, 1.0),
      (p.dy / box.size.height).clamp(0.0, 1.0),
    );
    setState(() => _focusPoint = p);
    _focusAnim.forward(from: 0);
    try {
      await c.setFocusPoint(point);
      await c.setExposurePoint(point);
    } catch (_) {}
  }

  Future<void> _cycleFlash() async {
    final settings = context.readSettings;
    final next = switch (settings.flashMode) {
      'off' => 'auto',
      'auto' => 'on',
      _ => 'off',
    };
    await settings.setFlashMode(next);
    try {
      await _controller?.setFlashMode(_flashFor(next));
    } catch (_) {}
  }

  Future<void> _toggleAutoCrop() async {
    final settings = context.readSettings;
    final on = !settings.autoCrop;
    await settings.setAutoCrop(on);
    widget.doc.cropper = on ? CropperKind.edges : CropperKind.none;
    if (mounted) {
      _showToast(on ? context.s.autoCropOn : context.s.autoCropOff);
    }
  }

  Future<void> _importFromGallery() async {
    final s = context.s;
    try {
      final files = await ImagePicker().pickMultiImage(
        maxWidth: 3200,
        maxHeight: 3200,
        imageQuality: 95,
      );
      for (final f in files) {
        if (!_session.canCapture()) {
          _showToast(s.pageLimitReached(_session.pageLimit));
          break;
        }
        _session.addPhoto(f.path);
      }
    } on PlatformException catch (e) {
      _showToast('${s.somethingWrong}: ${e.message ?? e.code}');
    }
  }

  void _showToast(String text) {
    _toastTimer?.cancel();
    setState(() => _toast = text);
    _toastTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  // --------------------------------------------------------------------------
  // Leaving
  // --------------------------------------------------------------------------

  /// Batch Done: go to the results right away; unfinished pages show
  /// "Cropping Image..." there and update live.
  void _done() {
    if (_session.isEmpty) return;
    _finish();
  }

  Future<void> _close() async {
    if (_session.isEmpty && _queued == 0) {
      Navigator.pop(context);
      return;
    }
    final s = context.s;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.discardShotsTitle),
        content: Text(s.discardShotsMsg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.keepScanning),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.discard),
          ),
        ],
      ),
    );
    if (discard != true || !mounted) return;
    _queued = 0;
    _session.discard(); // the document cleans files of in-flight pages
    if (mounted) Navigator.pop(context);
  }

  // --------------------------------------------------------------------------
  // UI
  // --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return ChangeNotifierProvider.value(
      value: _session,
      child: Consumer<CaptureSession>(
        builder: (context, session, _) => PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _close();
          },
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(
              backgroundColor: Colors.black,
              body: Stack(
                children: [
                  Positioned.fill(child: _body(s)),
                  _topBar(s, session),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _bottomBar(s, session),
                  ),
                  if (_flyPath != null) _flyingPhoto(),
                  if (_singleBusy) _processingOverlay(s),
                  if (_toast != null) _toastView(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AppStrings s) {
    switch (_state) {
      case _CamState.starting:
        return const Center(
          child: CircularProgressIndicator(color: Colors.white),
        );
      case _CamState.denied:
        return CameraMessage(
          icon: Icons.no_photography_outlined,
          text: s.cameraDenied,
          actions: [
            FilledButton.icon(
              onPressed: NativeBridge.openAppSettings,
              icon: const Icon(Icons.settings),
              label: Text(s.openSettings),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
              onPressed: _initCamera,
              child: Text(s.tryAgain),
            ),
          ],
        );
      case _CamState.busy:
        return CameraMessage(
          icon: Icons.videocam_off_outlined,
          text: s.cameraBusy,
          actions: [
            FilledButton(onPressed: _initCamera, child: Text(s.tryAgain)),
          ],
        );
      case _CamState.noCamera:
        return CameraMessage(
          icon: Icons.no_photography_outlined,
          text: s.noCamera,
        );
      case _CamState.ready:
        return _preview();
    }
  }

  Widget _preview() {
    final c = _controller!;
    final grid = context.settings.grid;
    return Center(
      child: GestureDetector(
        onTapUp: _onTapPreview,
        child: CameraPreview(
          c,
          key: _previewKey,
          child: Stack(
            children: [
              if (grid) const Positioned.fill(child: GridOverlay()),
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _flash,
                    builder: (_, _) => ColoredBox(
                      color: Colors.white.withValues(
                        alpha: _flash.isAnimating
                            ? (1 - _flash.value) * 0.7
                            : 0,
                      ),
                    ),
                  ),
                ),
              ),
              if (_focusPoint != null)
                Positioned(
                  left: _focusPoint!.dx - 36,
                  top: _focusPoint!.dy - 36,
                  child: FocusRing(animation: _focusAnim),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(AppStrings s, CaptureSession session) {
    final settings = context.settings;
    final flash = settings.flashMode;
    final ready = _state == _CamState.ready;
    final retake = session.retakeTarget;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(
                children: [
                  CamIconButton(
                    icon: Icons.close,
                    tooltip: s.close,
                    onPressed: _close,
                  ),
                  const Spacer(),
                  CamIconButton(
                    icon: switch (flash) {
                      'auto' => Icons.flash_auto,
                      'on' => Icons.flash_on,
                      _ => Icons.flash_off,
                    },
                    tooltip: switch (flash) {
                      'auto' => s.flashAuto,
                      'on' => s.flashOn,
                      _ => s.flashOff,
                    },
                    onPressed: ready ? _cycleFlash : null,
                  ),
                  const SizedBox(width: 8),
                  CamIconButton(
                    icon: Icons.grid_on,
                    tooltip: s.grid,
                    active: settings.grid,
                    onPressed: () => settings.setGrid(!settings.grid),
                  ),
                  const SizedBox(width: 8),
                  CamIconButton(
                    icon: Icons.crop_free,
                    tooltip: settings.autoCrop ? s.autoCropOn : s.autoCropOff,
                    active: settings.autoCrop,
                    onPressed: _toggleAutoCrop,
                  ),
                ],
              ),
            ),
            if (retake != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                decoration: BoxDecoration(
                  color: Colors.amber.shade700,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.retakeBanner(widget.doc.pages.indexOf(retake) + 1),
                        style: const TextStyle(color: Colors.black),
                      ),
                    ),
                    IconButton(
                      tooltip: s.cancel,
                      onPressed: _session.cancelRetake,
                      icon: const Icon(Icons.close, color: Colors.black),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// "Single | Batch" switch above the shutter.
  Widget _modeSwitch(AppStrings s) {
    final batch = context.settings.batchMode;
    Widget option(String label, bool value) {
      final selected = batch == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _singleBusy
            ? null
            : () => context.readSettings.setBatchMode(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.amberAccent : Colors.white70,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 14,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          option(s.captureSingle, false),
          option(s.captureBatch, true),
        ],
      ),
    );
  }

  Widget _processingOverlay(AppStrings s) => Positioned.fill(
    child: ColoredBox(
      color: Colors.black54,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: Colors.white),
            const SizedBox(height: 16),
            Text(
              s.processingOverlay,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _bottomBar(AppStrings s, CaptureSession session) {
    final count = session.pageCount + _queued * session.perShot;
    final last = session.last;
    final canDone = session.pageCount > 0 && _queued == 0;
    final ready = _state == _CamState.ready;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xCC000000)],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.purpose != CameraPurpose.retake) _modeSwitch(s),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        CamIconButton(
                          icon: Icons.photo_library_outlined,
                          tooltip: s.gallery,
                          onPressed: _importFromGallery,
                        ),
                        const SizedBox(width: 12),
                        LastShotThumb(
                          key: _thumbKey,
                          shot: last,
                          count: count,
                          pending: _queued > 0 || session.processingCount > 0,
                          onTap: session.isEmpty
                              ? null
                              : () => showCapturedStrip(context, _session),
                        ),
                      ],
                    ),
                  ),
                  ShutterButton(
                    onPressed: ready ? _onShutter : null,
                    busy: _queued > 0,
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: canDone ? _done : null,
                        style: FilledButton.styleFrom(
                          disabledBackgroundColor: Colors.white24,
                          disabledForegroundColor: Colors.white54,
                          minimumSize: const Size(72, 44),
                        ),
                        child: Text(s.done),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _flyingPhoto() {
    return AnimatedBuilder(
      animation: _fly,
      builder: (_, _) {
        final t = Curves.easeInOutCubic.transform(_fly.value);
        final r = Rect.lerp(_flyFrom, _flyTo, t)!;
        return Positioned.fromRect(
          rect: r,
          child: IgnorePointer(
            child: Opacity(
              opacity: _fly.value < 0.85 ? 1 : (1 - _fly.value) / 0.15,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(4 + 6 * t),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.file(
                  File(_flyPath!),
                  fit: BoxFit.cover,
                  cacheWidth: 360,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _toastView() {
    return Positioned(
      left: 24,
      right: 24,
      top: MediaQuery.paddingOf(context).top + 72,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black87,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _toast!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
