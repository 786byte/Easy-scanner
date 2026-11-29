import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/imaging/image_ops.dart';
import '../../core/l10n/strings.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/widgets/busy.dart';
import 'models/scan_page.dart';
import 'scan_session.dart';
import 'widgets/crop_editor.dart';

enum _Mode { crop, filter }

/// Crop (4 draggable corners), rotate and filter a single page.
class PageEditorScreen extends StatefulWidget {
  const PageEditorScreen({super.key, required this.session, required this.page});

  final ScanSession session;
  final ScanPage page;

  @override
  State<PageEditorScreen> createState() => _PageEditorScreenState();
}

class _PageEditorScreenState extends State<PageEditorScreen> {
  late int _rotation = widget.page.rotation;
  late List<Offset> _corners = _toOffsets(widget.page.quad);
  late PageFilter _filter = widget.page.filter;
  _Mode _mode = _Mode.crop;

  Uint8List? _previewSrc;
  Uint8List? _filtered;
  bool _filtering = false;
  int _request = 0;
  String? _filteredKey;

  static List<Offset> _toOffsets(List<double> q) =>
      [for (var i = 0; i < 4; i++) Offset(q[i * 2], q[i * 2 + 1])];

  List<double> get _quad => [for (final o in _corners) ...[o.dx, o.dy]];

  Size get _rotatedSize => _rotation % 180 == 0
      ? Size(widget.page.width.toDouble(), widget.page.height.toDouble())
      : Size(widget.page.height.toDouble(), widget.page.width.toDouble());

  void _rotate(bool clockwise) {
    setState(() {
      _rotation = (_rotation + (clockwise ? 90 : 270)) % 360;
      _corners = _toOffsets(rotateQuad(_quad, clockwise: clockwise));
    });
    if (_mode == _Mode.filter) _refreshPreview();
  }

  void _resetCrop() => setState(() => _corners = _toOffsets(kFullQuad));

  Future<void> _refreshPreview() async {
    final key = '$_rotation|$_quad|$_filter';
    if (key == _filteredKey) return;
    final req = ++_request;
    setState(() => _filtering = true);
    try {
      _previewSrc ??= await File(widget.page.previewPath).readAsBytes();
      final result = await processImage(
        srcJpg: _previewSrc!,
        rotation: _rotation,
        quad: _quad,
        filter: _filter,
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
    if (m == _Mode.filter && !isValidQuad(_corners)) {
      showSnack(context, context.s.invalidCrop);
      return;
    }
    setState(() => _mode = m);
    if (m == _Mode.filter) _refreshPreview();
  }

  void _setFilter(PageFilter f) {
    setState(() => _filter = f);
    _refreshPreview();
  }

  Future<void> _done() async {
    final s = context.s;
    if (!isValidQuad(_corners)) {
      showSnack(context, s.invalidCrop);
      return;
    }
    final p = widget.page;
    final unchanged = _rotation == p.rotation &&
        _filter == p.filter &&
        _quad.join(',') == p.quad.join(',');
    if (unchanged) {
      Navigator.pop(context);
      return;
    }
    try {
      await runBusy(context, s.processing, (_) {
        return widget.session.applyEdit(
          p,
          rotation: _rotation,
          quad: _quad,
          filter: _filter,
        );
      });
      if (mounted) Navigator.pop(context);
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
              onPressed: _done,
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
              child: _mode == _Mode.crop ? _buildCrop() : _buildFilterPreview(),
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
          SizedBox(
            height: 64,
            child: _mode == _Mode.crop ? _cropTools(s) : _filterTools(s),
          ),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Mode>(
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

  Widget _buildFilterPreview() {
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
    final items = <(PageFilter, String, IconData)>[
      (PageFilter.original, s.filterOriginal, Icons.image_outlined),
      (PageFilter.grayscale, s.filterGray, Icons.gradient),
      (PageFilter.bw, s.filterBw, Icons.contrast),
      (PageFilter.enhance, s.filterEnhance, Icons.auto_awesome),
    ];
    return ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      children: [
        for (final (f, label, icon) in items)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ChoiceChip(
              avatar: Icon(icon, size: 18),
              label: Text(label),
              selected: _filter == f,
              onSelected: (_) => _setFilter(f),
            ),
          ),
      ],
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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
            Icon(icon),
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
