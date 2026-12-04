import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/cropper/document_cropper.dart';
import '../../core/imaging/quad.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/widgets/busy.dart';
import '../document/scan_document.dart';
import 'widgets/crop_editor.dart';

enum CropOutcome { confirmed, retake, cancelled }

/// Adjust the 4 corners of one page. Used right after a Single-mode shot
/// ([singleShot]: shows Retake) and from the results carousel.
class CropScreen extends StatefulWidget {
  const CropScreen({
    super.key,
    required this.doc,
    required this.page,
    this.singleShot = false,
  });

  final ScanDocument doc;
  final DocPage page;
  final bool singleShot;

  static Future<CropOutcome> open(
    BuildContext context,
    ScanDocument doc,
    DocPage page, {
    bool singleShot = false,
  }) async {
    final r = await Navigator.push<CropOutcome>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            CropScreen(doc: doc, page: page, singleShot: singleShot),
      ),
    );
    return r ?? CropOutcome.cancelled;
  }

  @override
  State<CropScreen> createState() => _CropScreenState();
}

class _CropScreenState extends State<CropScreen> {
  late List<Offset> _corners = _offsets(widget.page.spec.quad ?? kFullQuad);
  bool _detecting = false;

  static List<Offset> _offsets(List<double> q) => [
    for (var i = 0; i < 4; i++) Offset(q[i * 2], q[i * 2 + 1]),
  ];

  List<double> get _quad => [
    for (final o in _corners) ...[o.dx, o.dy],
  ];

  int get _rotation => widget.page.spec.rotation;

  Size get _size {
    final c = widget.page.capture;
    final w = c.width.toDouble(), h = c.height.toDouble();
    return _rotation % 180 == 0 ? Size(w, h) : Size(h, w);
  }

  Future<void> _auto() async {
    final s = context.s;
    setState(() => _detecting = true);
    try {
      var q = await detectInFile(
        widget.page.capture.previewPath,
        widget.doc.cropper == CropperKind.none
            ? CropperKind.edges
            : widget.doc.cropper,
      );
      if (!mounted) return;
      if (q == null) {
        showSnack(context, s.noDocFound);
        return;
      }
      for (var i = 0; i < _rotation ~/ 90; i++) {
        q = rotateQuad(q!, clockwise: true);
      }
      setState(() => _corners = _offsets(q!));
    } catch (_) {
      if (mounted) showSnack(context, s.somethingWrong);
    } finally {
      if (mounted) setState(() => _detecting = false);
    }
  }

  void _confirm() {
    if (!isValidQuad(_corners)) {
      showSnack(context, context.s.invalidCrop);
      return;
    }
    final p = widget.page;
    if (_quad.join(',') != p.spec.quad?.join(',')) {
      widget.doc.updatePage(p, p.spec.copyWith(quad: _quad));
    }
    Navigator.pop(context, CropOutcome.confirmed);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(s.crop),
      ),
      body: Column(
        children: [
          Expanded(
            child: CropEditor(
              image: FileImage(File(widget.page.capture.previewPath)),
              quarterTurns: _rotation ~/ 90,
              imageSize: _size,
              corners: _corners,
              onChanged: (c) => setState(() => _corners = c),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              s.cropHint,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              child: Row(
                children: [
                  if (widget.singleShot)
                    _Tool(
                      icon: Icons.replay,
                      label: s.retake,
                      onTap: () => Navigator.pop(context, CropOutcome.retake),
                    ),
                  _Tool(
                    icon: Icons.auto_awesome,
                    label: s.autoDetect,
                    busy: _detecting,
                    onTap: _detecting ? null : _auto,
                  ),
                  _Tool(
                    icon: Icons.fullscreen,
                    label: s.resetCrop,
                    onTap: () => setState(() => _corners = _offsets(kFullQuad)),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _confirm,
                    icon: const Icon(Icons.check),
                    label: Text(s.done),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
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
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              busy
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Icon(icon, color: Colors.white),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
