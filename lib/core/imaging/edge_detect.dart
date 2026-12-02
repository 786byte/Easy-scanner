import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'cv_utils.dart';

/// Automatic document boundary detection (auto-crop), pure Dart.
///
/// Several candidate regions are built (bright paper vs. background,
/// colour difference from the background, closed edge contours). Each
/// region's convex hull is reduced to 4 corners and scored by how strongly
/// image edges support its sides. Skin-coloured pixels are excluded so a
/// hand holding the page does not get included in the crop.
///
/// Returns 8 normalized values (TL, TR, BR, BL) or null if nothing
/// convincing was found.
///
/// With [book] true, the two pages of an open book (often separated by a
/// dark gutter) are also tried as one region.
Future<List<double>?> detectDocument(Uint8List jpg, {bool book = false}) =>
    Isolate.run(() => detectDocumentSync(jpg, book: book));

List<double>? detectDocumentSync(Uint8List encoded, {bool book = false}) {
  final decoded = img.decodeImage(encoded);
  if (decoded == null) return null;
  return detectDocumentInImage(decoded, book: book);
}

const int _kWork = 420;

List<double>? detectDocumentInImage(img.Image image, {bool book = false}) {
  var small = image;
  final longest = math.max(image.width, image.height);
  if (longest > _kWork) {
    small = image.width >= image.height
        ? img.copyResize(
            image,
            width: _kWork,
            interpolation: img.Interpolation.average,
          )
        : img.copyResize(
            image,
            height: _kWork,
            interpolation: img.Interpolation.average,
          );
  }
  if (small.numChannels != 3 || small.format != img.Format.uint8) {
    small = small.convert(format: img.Format.uint8, numChannels: 3);
  }
  final w = small.width, h = small.height;
  if (w < 16 || h < 16) return null;
  final rgb = small.getBytes(order: img.ChannelOrder.rgb);
  final gray = rgbToGray(rgb);
  final blur = boxBlur(boxBlur(gray, w, h, 2), w, h, 1);
  final mag = sobel(blur, w, h);
  final skin = dilate(openMask(skinMask(rgb), w, h, 1), w, h, 2);
  final n = w * h;

  final masks = <Uint8List>[];

  // 1. Bright paper on a darker background.
  final t = otsu(blur);
  final bright = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (blur[i] > t && skin[i] == 0) bright[i] = 1;
  }
  masks.add(bright);

  // 2. Different colour from the background (sampled along the border).
  final bg = _borderColor(rgb, w, h);
  final dist = Uint8List(n);
  for (var i = 0, j = 0; i < n; i++, j += 3) {
    final d =
        ((rgb[j] - bg[0]).abs() +
            (rgb[j + 1] - bg[1]).abs() +
            (rgb[j + 2] - bg[2]).abs()) ~/
        3;
    dist[i] = d > 255 ? 255 : d;
  }
  final distBlur = boxBlur(dist, w, h, 2);
  final t2 = math.max(18, otsu(distBlur));
  final differs = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (distBlur[i] > t2 && skin[i] == 0) differs[i] = 1;
  }
  masks.add(differs);

  // 3. Regions enclosed by strong edges.
  final et = math.max(20, percentile(mag, 0.90));
  final edges = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (mag[i] > et) edges[i] = 1;
  }
  final barrier = dilate(edges, w, h, 1);
  final outside = floodFromBorder(barrier, w, h);
  final enclosed = Uint8List(n);
  for (var i = 0; i < n; i++) {
    if (outside[i] == 0 && skin[i] == 0) enclosed[i] = 1;
  }
  masks.add(enclosed);

  // Median gradient: robust to dense text, unlike the mean.
  final baseMag = percentile(mag, 0.5) + 4.0;
  final labels = Int32List(n);
  final found = <({List<Pt> quad, double area, double support})>[];

  void consider(List<Pt>? quad, int pixelArea) {
    if (quad == null) return;
    final qa = polygonArea(quad) / n;
    if (qa < 0.08 || qa > 0.985) return;
    // The region should fill its quad (rejects L-shapes and blobs).
    if (pixelArea / (qa * n) < 0.75) return;
    final raw = _edgeSupport(quad, mag, w, h);
    final support = raw / baseMag;
    if (support < 1.5 || raw < 10) return;
    found.add((quad: quad, area: qa, support: support));
  }

  for (final raw in masks) {
    final mask = openMask(closeMask(raw, w, h, 3), w, h, 2);
    final comps = components(mask, w, h, labels);
    if (comps.isEmpty) continue;
    comps.sort((a, b) => b.area.compareTo(a.area));
    final top = comps.take(2).where((c) {
      final f = c.area / n;
      return f >= 0.04 && f <= 0.985;
    }).toList();
    for (final c in top) {
      consider(_quadOf(labels, [c], w, h), c.area);
    }
    if (book && top.length == 2) {
      consider(_quadOf(labels, top, w, h), top[0].area + top[1].area);
    }
  }
  if (found.isEmpty) return null;
  // A document contains its content (text blocks, photos, page halves), so
  // prefer the largest quad that still has reasonable edge support.
  List<Pt>? best;
  var bestArea = 0.0;
  for (final f in found) {
    if (f.area > bestArea) {
      bestArea = f.area;
      best = f.quad;
    }
  }
  if (best == null) return null;
  return [
    for (final p in best) ...[
      (p.x / (w - 1)).clamp(0.0, 1.0),
      (p.y / (h - 1)).clamp(0.0, 1.0),
    ],
  ];
}

List<int> _borderColor(Uint8List rgb, int w, int h) {
  final b = math.max(2, (math.min(w, h) * 0.04).round());
  final hist = List.generate(3, (_) => List<int>.filled(256, 0));
  var n = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (x >= b && x < w - b && y >= b && y < h - b) continue;
      final j = (y * w + x) * 3;
      hist[0][rgb[j]]++;
      hist[1][rgb[j + 1]]++;
      hist[2][rgb[j + 2]]++;
      n++;
    }
  }
  return [
    for (final hc in hist)
      () {
        var acc = 0;
        for (var v = 0; v < 256; v++) {
          acc += hc[v];
          if (acc * 2 >= n) return v;
        }
        return 255;
      }(),
  ];
}

List<Pt>? _quadOf(Int32List labels, List<Component> cs, int w, int h) {
  final pts = <Pt>[];
  for (final c in cs) {
    for (var y = c.minY; y <= c.maxY; y++) {
      var first = -1, last = -1;
      final row = y * w;
      for (var x = c.minX; x <= c.maxX; x++) {
        if (labels[row + x] == c.label) {
          if (first < 0) first = x;
          last = x;
        }
      }
      if (first >= 0) {
        pts
          ..add(Pt(first.toDouble(), y.toDouble()))
          ..add(Pt(last.toDouble(), y.toDouble()));
      }
    }
  }
  final hull = convexHull(pts);
  final quad = simplifyToQuad(hull);
  if (quad == null) return null;
  final ordered = orderQuad(quad);
  if (!isConvexClockwise(ordered)) return null;
  // Reject very skinny shapes.
  for (var i = 0; i < 4; i++) {
    if ((ordered[i] - ordered[(i + 1) % 4]).length < math.min(w, h) * 0.12) {
      return null;
    }
  }
  return ordered;
}

/// Average strongest gradient near each side of the quad, using the
/// weakest side (a real document has edges on all four sides, unless that
/// side lies on the image border).
double _edgeSupport(List<Pt> q, Uint8List mag, int w, int h) {
  final sides = <double>[];
  for (var s = 0; s < 4; s++) {
    final a = q[s], b = q[(s + 1) % 4];
    final d = b - a;
    final len = d.length;
    if (len < 1) return 0;
    final nx = -d.y / len, ny = d.x / len;
    final onBorder = _onBorder(a, b, w, h);
    var sum = 0.0;
    var count = 0;
    const samples = 40;
    for (var k = 1; k < samples; k++) {
      final t = k / samples;
      final px = a.x + d.x * t, py = a.y + d.y * t;
      var mx = 0;
      for (var o = -3; o <= 3; o++) {
        final x = (px + nx * o).round(), y = (py + ny * o).round();
        if (x < 1 || y < 1 || x >= w - 1 || y >= h - 1) continue;
        final v = mag[y * w + x];
        if (v > mx) mx = v;
      }
      sum += mx;
      count++;
    }
    final avg = count == 0 ? 0.0 : sum / count;
    // Sides lying on the image border have no visible edge: neutral score.
    sides.add(onBorder ? -1 : avg);
  }
  final real = sides.where((v) => v >= 0).toList();
  if (real.length < 2) return 0;
  real.sort();
  // Mostly the weakest side, a little of the average.
  final avg = real.reduce((a, b) => a + b) / real.length;
  return real.first * 0.6 + avg * 0.4;
}

bool _onBorder(Pt a, Pt b, int w, int h) {
  const m = 3.0;
  bool near(double v, double edge) => (v - edge).abs() <= m;
  return (near(a.x, 0) && near(b.x, 0)) ||
      (near(a.y, 0) && near(b.y, 0)) ||
      (near(a.x, w - 1) && near(b.x, w - 1)) ||
      (near(a.y, h - 1) && near(b.y, h - 1));
}
