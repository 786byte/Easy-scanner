import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/imaging/edge_detect.dart';
import '../../core/imaging/image_ops.dart';
import '../../core/l10n/strings.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/widgets/busy.dart';
import 'models/scan_page.dart';
import 'scan_session.dart';
import 'widgets/crop_editor.dart';

enum _Mode { crop, filter, adjust }

String filterLabel(AppStrings s, PageFilter f) => switch (f) {
  PageFilter.original => s.filterOriginal,
  PageFilter.enhance => s.filterEnhance,
  PageFilter.brighten => s.filterBrighten,
  PageFilter.grayscale => s.filterGray,
  PageFilter.bw => s.filterBw,
};

/// Crop (auto or 4 draggable corners), rotate, filter and adjust one page.
class PageEditorScreen extends StatefulWidget {
  const PageEditorScreen({
    super.key,
    required this.session,
    required this.page,
  });

  final ScanSession session;
  final ScanPage page;

  @override
  State<PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends State<PageEditorScreen> {
  late int _rotation = widget.page.rotation;
  late List<Offset> _corners = _toOffsets(widget.page.quad);
  late PageFilter _filter = widget.page.filter;
  late double _brightness = widget.page.brightness.toDouble();
  late double _contrast = widget.page.contrast.toDouble();
  late bool _removeHands = widget.page.removeHands;
  late bool _flatten = widget.page.flatten;
  _Mode _mode = _Mode.crop;

  Uint8List? _previewSrc;
  Uint8List? _filtered;
  bool _filtering = false;
  bool _detecting = false;
  int _request = 0;
  String? _filteredKey;

  static List<Offset> _toOffsets(List<double> q) => [
    for (var i = 0; i < 4; i++) Offset(q[i * 2], q[i * 2 + 1]),
  ];

  List<double> get _quad => [
    for (final o in _corners) ...[o.dx, o.dy],
  ];

  Size get _rotatedSize => _rotation % 180 == 0
      ? Size(widget.page.width.toDouble(), widget.page.height.toDouble())
      : Size(widget.page.height.toDouble(), widget.page.width.toDouble());

  Future<Uint8List> _preview() async =>
      _previewSrc ??= await File(widget.page.previewPath).readAsBytes();

  void _rotate(bool clockwise) {
    setState(() {
      _rotation = (_rotation + (clockwise ? 90 : 270)) % 360;
      _corners = _toOffsets(rotateQuad(_quad, clockwise: clockwise));
    });
  }

  void _resetCrop() => setState(() => _corners = _toOffsets(kFullQuad));

  Future<void> _autoCrop() async {
    final s = context.s;
    setState(() => _detecting = true);
    try {
      var q = await detectDocument(await _preview());
      if (!mounted) return;
      if (q == null) {
        showSnack(context, s.noDocFound);
        return;
      }
      // Detection ran on the unrotated photo.
      for (var i = 0; i < _rotation ~/ 90; i++) {
        q = rotateQuad(q!, clockwise: true);
      }
      setState(() => _corners = _toOffsets(q!));
    } catch (_) {
      if (mounted) showSnack(context, s.somethingWrong);
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  Future<void> _refreshPreview() async {
    final key =
        '$_rotation|$_quad|$_filter|${_brightness.round()}|'
        '${_contrast.round()}|$_removeHands|$_flatten';
    if (key == _filteredKey) return;
    final req = ++_request;
    setState(() => _filtering = true);
    try {
      final result = await processImage(
        srcJpg: await _preview(),
        rotation: _rotation,
        quad: _quad,
        filter: _filter,
        brightness: _brightness.round(),
        contrast: _contrast.round(),
        removeHands: _removeHands,
        flatten: _flatten,
        quality: 82,
        withThumb: false,
      );
      if (!mounted || req != _request) return;
      setState(() {
        _filtered = result.jpg;
        _filteredKey = key;
      });
    } catch (_) {
      if (mounted && req == _request) {
        showSnack(context, context.s.somethingWrong);
      }
    } finally {
      if (mounted && req == _request) setState(() => _filtering = false);
    }
  }

  void _setMode(_Mode m) {
    if (m != _Mode.crop && !isValidQuad(_corners)) {
      showSnack(context, context.s.invalidCrop);
      return;
    }
    setState(() => _mode = m);
    if (m != _Mode.crop) _refreshPreview();
  }

  void _setFilter(PageFilter f) {
    setState(() => _filter = f);
    _refreshPreview();
  }

  bool get _unchanged {
    final p = widget.page;
    return _rotation == p.rotation &&
        _filter == p.filter &&
        _brightness.round() == p.brightness &&
        _contrast.round() == p.contrast &&
        _removeHands == p.removeHands &&
        _flatten == p.flatten &&
        _quad.join(',') == p.quad.join(',');
  }

  Future<void> _done({bool toAll = false}) async {
    final s = context.s;
    if (!isValidQuad(_corners)) {
      showSnack(context, s.invalidCrop);
      return;
    }
    if (_unchanged && !toAll) {
      Navigator.pop(context);
      return;
    }
    try {
      await runBusy(context, s.processing, (msg) async {
        if (!_unchanged) {
          await widget.session.applyEdit(
            widget.page,
            rotation: _rotation,
            quad: _quad,
            filter: _filter,
            brightness: _brightness.round(),
            contrast: _contrast.round(),
            removeHands: _removeHands,
            flatten: _flatten,
          );
        }
        if (toAll) {
          await widget.session.applyLookToAll(
            widget.page,
            onProgress: (d, t) => msg.value = s.processingOf(d, t),
          );
        }
      });
      if (!mounted) return;
      if (toAll) showSnack(context, s.appliedToAll);
      Navigator.pop(context);
    } catch (_) {
      if (mounted) showSnack(context, s.somethingWrong);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.editPage),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => _done(),
              icon: const Icon(Icons.check),
              label: Text(s.done),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              color: scheme.surfaceContainerHighest,
              width: double.infinity,
              child: _mode == _Mode.crop ? _buildCrop() : _buildPreview(),
            ),
          ),
          if (_mode == _Mode.crop)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                s.cropHint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          switch (_mode) {
            _Mode.crop => SizedBox(height: 64, child: _cropTools(s)),
            _Mode.filter => _filterTools(s),
            _Mode.adjust => _adjustTools(s),
          },
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Mode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _Mode.crop,
                    icon: const Icon(Icons.crop),
                    label: Text(s.crop),
                  ),
                  ButtonSegment(
                    value: _Mode.filter,
                    icon: const Icon(Icons.auto_fix_high),
                    label: Text(s.filter),
                  ),
                  ButtonSegment(
                    value: _Mode.adjust,
                    icon: const Icon(Icons.tune),
                    label: Text(s.adjust),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => _setMode(v.first),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCrop() {
    return CropEditor(
      image: FileImage(File(widget.page.previewPath)),
      quarterTurns: _rotation ~/ 90,
      imageSize: _rotatedSize,
      corners: _corners,
      onChanged: (c) => setState(() => _corners = c),
    );
  }

  Widget _buildPreview() {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (_filtered != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Image.memory(_filtered!, gaplessPlayback: true),
          ),
        if (_filtering) const CircularProgressIndicator(),
      ],
    );
  }

  Widget _cropTools(AppStrings s) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Expanded(
            child: _ToolButton(
              icon: Icons.auto_awesome,
              label: s.autoDetect,
              busy: _detecting,
              onTap: _detecting ? null : _autoCrop,
            ),
          ),
          Expanded(
            child: _ToolButton(
              icon: Icons.rotate_left,
              label: s.rotateLeft,
              onTap: () => _rotate(false),
            ),
          ),
          Expanded(
            child: _ToolButton(
              icon: Icons.rotate_right,
              label: s.rotateRight,
              onTap: () => _rotate(true),
            ),
          ),
          Expanded(
            child: _ToolButton(
              icon: Icons.fullscreen,
              label: s.resetCrop,
              onTap: _resetCrop,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterTools(AppStrings s) {
    const icons = {
      PageFilter.original: Icons.image_outlined,
      PageFilter.enhance: Icons.auto_awesome,
      PageFilter.brighten: Icons.wb_sunny_outlined,
      PageFilter.grayscale: Icons.gradient,
      PageFilter.bw: Icons.contrast,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 60,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            children: [
              for (final f in PageFilter.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    avatar: Icon(icons[f], size: 18),
                    label: Text(filterLabel(s, f)),
                    selected: _filter == f,
                    onSelected: (_) => _setFilter(f),
                  ),
                ),
            ],
          ),
        ),
        if (widget.session.pages.length > 1) _applyAllButton(s),
      ],
    );
  }

  Widget _applyAllButton(AppStrings s) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: TextButton.icon(
      onPressed: () => _done(toAll: true),
      icon: const Icon(Icons.done_all),
      label: Text(s.applyToAll),
    ),
  );

  Widget _adjustTools(AppStrings s) {
    final small = Theme.of(context).textTheme.bodySmall;
    Widget slider(
      String label,
      IconData icon,
      double value,
      ValueChanged<double> onChanged,
    ) {
      return Row(
        children: [
          const SizedBox(width: 16),
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          SizedBox(
            width: 84,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          Expanded(
            child: Slider(
              value: value,
              min: -100,
              max: 100,
              divisions: 40,
              label: value.round().toString(),
              onChanged: onChanged,
              onChangeEnd: (_) => _refreshPreview(),
            ),
          ),
        ],
      );
    }

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.4,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            slider(
              s.brightness,
              Icons.brightness_6,
              _brightness,
              (v) => setState(() => _brightness = v),
            ),
            slider(
              s.contrast,
              Icons.contrast,
              _contrast,
              (v) => setState(() => _contrast = v),
            ),
            SwitchListTile(
              dense: true,
              title: Text(s.removeHands),
              subtitle: Text(s.removeHandsDesc, style: small),
              secondary: const Icon(Icons.back_hand_outlined),
              value: _removeHands,
              onChanged: (v) {
                setState(() => _removeHands = v);
                _refreshPreview();
              },
            ),
            SwitchListTile(
              dense: true,
              title: Text(s.flattenCurves),
              subtitle: Text(s.flattenDesc, style: small),
              secondary: const Icon(Icons.menu_book_outlined),
              value: _flatten,
              onChanged: (v) {
                setState(() => _flatten = v);
                _refreshPreview();
              },
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _brightness = 0;
                      _contrast = 0;
                    });
                    _refreshPreview();
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: Text(s.reset),
                ),
                if (widget.session.pages.length > 1) _applyAllButton(s),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            busy
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Icon(icon),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
