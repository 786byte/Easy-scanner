import 'dart:ui' show Offset;

/// Crop quads: 8 normalized values, corners TL, TR, BR, BL.
const List<double> kFullQuad = [0, 0, 1, 0, 1, 1, 0, 1];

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
