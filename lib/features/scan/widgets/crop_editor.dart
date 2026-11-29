import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import '../models/scan_page.dart';

/// Shows an image with a 4-corner crop frame. Corners are dragged with a
/// magnifier for precision. Corner positions are normalized (0..1) in the
/// displayed (rotated) image.
class CropEditor extends StatefulWidget {
  const CropEditor({
    super.key,
    required this.image,
    required this.quarterTurns,
    required this.imageSize,
    required this.corners,
    required this.onChanged,
  });

  final ImageProvider image;
  final int quarterTurns;

  /// Size of the image as displayed (after rotation).
  final Size imageSize;
  final List<Offset> corners;
  final ValueChanged<List<Offset>> onChanged;

  @override
  State<CropEditor> createState() => _CropEditorState();
}

class _CropEditorState extends State<CropEditor> {
  static const double _pad = 28;
  static const double _hitRadius = 48;
  static const double _loupeSize = 110;

  int? _active;
  Offset _grabOffset = Offset.zero;
  Rect _rect = Rect.zero;

  Offset _toLocal(Offset n) =>
      Offset(_rect.left + n.dx * _rect.width, _rect.top + n.dy * _rect.height);

  Offset _toNorm(Offset local) => Offset(
        ((local.dx - _rect.left) / _rect.width).clamp(0.0, 1.0),
        ((local.dy - _rect.top) / _rect.height).clamp(0.0, 1.0),
      );

  void _onPanStart(DragStartDetails d) {
    var best = -1;
    var bestDist = _hitRadius;
    for (var i = 0; i < 4; i++) {
      final dist = (_toLocal(widget.corners[i]) - d.localPosition).distance;
      if (dist < bestDist) {
        bestDist = dist;
        best = i;
      }
    }
    if (best < 0) return;
    setState(() {
      _active = best;
      _grabOffset = _toLocal(widget.corners[best]) - d.localPosition;
    });
  }

  void _onPanUpdate(DragUpdateDetails d) {
    final i = _active;
    if (i == null) return;
    final next = List<Offset>.of(widget.corners);
    next[i] = _toNorm(d.localPosition + _grabOffset);
    // Reject moves that would fold the frame over itself.
    if (isValidQuad(next, minArea: 0.001)) widget.onChanged(next);
  }

  void _onPanEnd([_]) {
    if (_active != null) setState(() => _active = null);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        final availW = math.max(1.0, c.maxWidth - _pad * 2);
        final availH = math.max(1.0, c.maxHeight - _pad * 2);
        final iw = math.max(1.0, widget.imageSize.width);
        final ih = math.max(1.0, widget.imageSize.height);
        final scale = math.min(availW / iw, availH / ih);
        final dw = iw * scale, dh = ih * scale;
        _rect = Rect.fromLTWH(
          (c.maxWidth - dw) / 2,
          (c.maxHeight - dh) / 2,
          dw,
          dh,
        );
        final pts = widget.corners.map(_toLocal).toList();

        Widget? loupe;
        if (_active != null) {
          final focus = pts[_active!];
          // Keep the loupe away from the finger: opposite top corner.
          final left = focus.dx < c.maxWidth / 2
              ? c.maxWidth - _loupeSize - 12
              : 12.0;
          const top = 12.0;
          final center = Offset(left + _loupeSize / 2, top + _loupeSize / 2);
          loupe = Positioned(
            left: left,
            top: top,
            child: IgnorePointer(
              child: RawMagnifier(
                size: const Size(_loupeSize, _loupeSize),
                magnificationScale: 2.2,
                focalPointOffset: focus - center,
                decoration: MagnifierDecoration(
                  shape: CircleBorder(
                    side: BorderSide(color: scheme.primary, width: 3),
                  ),
                ),
                child: Center(
                  child: Icon(Icons.add, size: 20, color: scheme.primary),
                ),
              ),
            ),
          );
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: _onPanStart,
          onPanUpdate: _onPanUpdate,
          onPanEnd: _onPanEnd,
          onPanCancel: _onPanEnd,
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: _rect,
                child: RotatedBox(
                  quarterTurns: widget.quarterTurns,
                  child: Image(
                    image: widget.image,
                    fit: BoxFit.fill,
                    gaplessPlayback: true,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _CropPainter(
                    points: pts,
                    imageRect: _rect,
                    active: _active,
                    color: scheme.primary,
                  ),
                ),
              ),
              ?loupe,
            ],
          ),
        );
      },
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter({
    required this.points,
    required this.imageRect,
    required this.active,
    required this.color,
  });

  final List<Offset> points;
  final Rect imageRect;
  final int? active;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addPolygon(points, true);
    canvas.drawPath(shade, Paint()..color = const Color(0x88000000));

    final line = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(points, true), line);

    final fill = Paint()..color = Colors.white;
    final ring = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < points.length; i++) {
      final r = i == active ? 16.0 : 12.0;
      canvas.drawCircle(points[i], r, fill);
      canvas.drawCircle(points[i], r, ring);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.points != points ||
      old.imageRect != imageRect ||
      old.active != active ||
      old.color != color;
}
