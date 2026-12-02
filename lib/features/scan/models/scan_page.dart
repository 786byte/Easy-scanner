import 'dart:ui' show Offset;

import '../../../core/imaging/image_ops.dart';

const List<double> kFullQuad = [0, 0, 1, 0, 1, 1, 0, 1];

/// One page of a scan session and its edit settings.
/// Files live in the session's temporary folder.
class ScanPage {
  ScanPage({
    required this.id,
    required this.srcPath,
    required this.previewPath,
    required this.width,
    required this.height,
    required this.outPath,
    required this.thumbPath,
    this.rotation = 0,
    List<double>? quad,
    this.filter = PageFilter.original,
    this.brightness = 0,
    this.contrast = 0,
    this.removeHands = false,
    this.flatten = false,
  }) : quad = List.of(quad ?? kFullQuad);

  final String id;

  /// Normalized source image (orientation applied) and its preview.
  final String srcPath;
  final String previewPath;

  /// Size of the source image, before rotation.
  final int width;
  final int height;

  /// Clockwise degrees: 0, 90, 180, 270.
  int rotation;

  /// Crop corners TL, TR, BR, BL as normalized x,y in the rotated image.
  List<double> quad;
  PageFilter filter;

  /// -100..100
  int brightness;
  int contrast;

  /// Paint out fingers at the page edges.
  bool removeHands;

  /// Straighten curved book pages.
  bool flatten;

  /// Processed result (rotated + cropped + filtered) and its thumbnail.
  String outPath;
  String thumbPath;

  int version = 0;
  bool busy = false;

  int get rotatedWidth => rotation % 180 == 0 ? width : height;
  int get rotatedHeight => rotation % 180 == 0 ? height : width;
}

/// Rotates a crop quad together with its image.
List<double> rotateQuad(List<double> q, {required bool clockwise}) {
  Offset p(int i) => Offset(q[i * 2], q[i * 2 + 1]);
  final tl = p(0), tr = p(1), br = p(2), bl = p(3);
  Offset r(Offset o) =>
      clockwise ? Offset(1 - o.dy, o.dx) : Offset(o.dy, 1 - o.dx);
  final ordered = clockwise
      ? [r(bl), r(tl), r(tr), r(br)]
      : [r(tr), r(br), r(bl), r(tl)];
  return [
    for (final o in ordered) ...[o.dx, o.dy],
  ];
}

/// True when the four points form a convex, non-degenerate quadrilateral
/// in clockwise order (TL, TR, BR, BL in screen coordinates).
bool isValidQuad(List<Offset> pts, {double minArea = 0.002}) {
  double cross(Offset o, Offset a, Offset b) =>
      (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
  for (var i = 0; i < 4; i++) {
    final c = cross(pts[i], pts[(i + 1) % 4], pts[(i + 2) % 4]);
    if (c <= 0) return false;
  }
  var area = 0.0;
  for (var i = 0; i < 4; i++) {
    final a = pts[i], b = pts[(i + 1) % 4];
    area += a.dx * b.dy - b.dx * a.dy;
  }
  return area.abs() / 2 >= minArea;
}
