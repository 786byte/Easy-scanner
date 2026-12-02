import 'dart:math' as math;
import 'dart:typed_data';

/// Small, dependency-free computer-vision helpers used by auto-crop,
/// finger removal and book flattening. Masks are Uint8List of 0/1.

class Pt {
  const Pt(this.x, this.y);
  final double x;
  final double y;

  Pt operator -(Pt o) => Pt(x - o.x, y - o.y);
  Pt operator +(Pt o) => Pt(x + o.x, y + o.y);
  Pt scale(double s) => Pt(x * s, y * s);
  double get length => math.sqrt(x * x + y * y);

  @override
  String toString() => 'Pt(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

Uint8List rgbToGray(Uint8List rgb) {
  final n = rgb.length ~/ 3;
  final g = Uint8List(n);
  for (var i = 0, j = 0; i < n; i++, j += 3) {
    g[i] = (rgb[j] * 77 + rgb[j + 1] * 150 + rgb[j + 2] * 29) >> 8;
  }
  return g;
}

/// Separable box blur with radius [r] (window 2r+1), edges clamped.
Uint8List boxBlur(Uint8List src, int w, int h, int r) {
  if (r <= 0) return Uint8List.fromList(src);
  final tmp = Uint8List(w * h);
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    final row = y * w;
    var sum = 0;
    for (var k = -r; k <= r; k++) {
      sum += src[row + k.clamp(0, w - 1)];
    }
    for (var x = 0; x < w; x++) {
      tmp[row + x] = sum ~/ (2 * r + 1);
      final add = (x + r + 1).clamp(0, w - 1);
      final sub = (x - r).clamp(0, w - 1);
      sum += src[row + add] - src[row + sub];
    }
  }
  for (var x = 0; x < w; x++) {
    var sum = 0;
    for (var k = -r; k <= r; k++) {
      sum += tmp[k.clamp(0, h - 1) * w + x];
    }
    for (var y = 0; y < h; y++) {
      out[y * w + x] = sum ~/ (2 * r + 1);
      final add = (y + r + 1).clamp(0, h - 1);
      final sub = (y - r).clamp(0, h - 1);
      sum += tmp[add * w + x] - tmp[sub * w + x];
    }
  }
  return out;
}

/// Otsu's threshold over values (optionally only where [mask] == 1).
int otsu(Uint8List data, {Uint8List? mask}) {
  final hist = List<int>.filled(256, 0);
  var total = 0;
  for (var i = 0; i < data.length; i++) {
    if (mask != null && mask[i] == 0) continue;
    hist[data[i]]++;
    total++;
  }
  if (total == 0) return 128;
  var sumAll = 0.0;
  for (var i = 0; i < 256; i++) {
    sumAll += i * hist[i];
  }
  var sumB = 0.0, wB = 0, best = 0.0, threshold = 128;
  for (var t = 0; t < 256; t++) {
    wB += hist[t];
    if (wB == 0) continue;
    final wF = total - wB;
    if (wF == 0) break;
    sumB += t * hist[t];
    final mB = sumB / wB;
    final mF = (sumAll - sumB) / wF;
    final between = wB * wF * (mB - mF) * (mB - mF);
    if (between > best) {
      best = between;
      threshold = t;
    }
  }
  return threshold;
}

/// Value below which [fraction] of [data] lies.
int percentile(Uint8List data, double fraction) {
  final hist = List<int>.filled(256, 0);
  for (final v in data) {
    hist[v]++;
  }
  final target = (data.length * fraction).round();
  var acc = 0;
  for (var i = 0; i < 256; i++) {
    acc += hist[i];
    if (acc >= target) return i;
  }
  return 255;
}

/// Sobel gradient magnitude, scaled into 0..255.
Uint8List sobel(Uint8List g, int w, int h) {
  final out = Uint8List(w * h);
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final gx =
          -g[i - w - 1] -
          2 * g[i - 1] -
          g[i + w - 1] +
          g[i - w + 1] +
          2 * g[i + 1] +
          g[i + w + 1];
      final gy =
          -g[i - w - 1] -
          2 * g[i - w] -
          g[i - w + 1] +
          g[i + w - 1] +
          2 * g[i + w] +
          g[i + w + 1];
      final m = (gx.abs() + gy.abs()) >> 2;
      out[i] = m > 255 ? 255 : m;
    }
  }
  return out;
}

Uint8List _morph(Uint8List m, int w, int h, int r, bool dilate) {
  if (r <= 0) return Uint8List.fromList(m);
  final tmp = Uint8List(w * h);
  final out = Uint8List(w * h);
  // Horizontal pass using running counts over a clipped window.
  for (var y = 0; y < h; y++) {
    final row = y * w;
    var count = 0;
    for (var k = 0; k <= r && k < w; k++) {
      count += m[row + k];
    }
    for (var x = 0; x < w; x++) {
      final x0 = math.max(0, x - r), x1 = math.min(w - 1, x + r);
      final size = x1 - x0 + 1;
      tmp[row + x] = dilate ? (count > 0 ? 1 : 0) : (count == size ? 1 : 0);
      if (x + r + 1 < w) count += m[row + x + r + 1];
      if (x - r >= 0) count -= m[row + x - r];
    }
  }
  for (var x = 0; x < w; x++) {
    var count = 0;
    for (var k = 0; k <= r && k < h; k++) {
      count += tmp[k * w + x];
    }
    for (var y = 0; y < h; y++) {
      final y0 = math.max(0, y - r), y1 = math.min(h - 1, y + r);
      final size = y1 - y0 + 1;
      out[y * w + x] = dilate ? (count > 0 ? 1 : 0) : (count == size ? 1 : 0);
      if (y + r + 1 < h) count += tmp[(y + r + 1) * w + x];
      if (y - r >= 0) count -= tmp[(y - r) * w + x];
    }
  }
  return out;
}

Uint8List dilate(Uint8List m, int w, int h, int r) => _morph(m, w, h, r, true);
Uint8List erode(Uint8List m, int w, int h, int r) => _morph(m, w, h, r, false);
Uint8List closeMask(Uint8List m, int w, int h, int r) =>
    erode(dilate(m, w, h, r), w, h, r);
Uint8List openMask(Uint8List m, int w, int h, int r) =>
    dilate(erode(m, w, h, r), w, h, r);

class Component {
  Component(this.label);
  final int label;
  int area = 0;
  int minX = 1 << 30, minY = 1 << 30, maxX = -1, maxY = -1;

  bool touchesBorder(int w, int h, {int margin = 0}) =>
      minX <= margin ||
      minY <= margin ||
      maxX >= w - 1 - margin ||
      maxY >= h - 1 - margin;
}

/// 4-connected components of a 0/1 mask. [labels] gets 1-based labels.
List<Component> components(Uint8List mask, int w, int h, Int32List labels) {
  labels.fillRange(0, labels.length, 0);
  final comps = <Component>[];
  final stack = Int32List(w * h);
  for (var start = 0; start < mask.length; start++) {
    if (mask[start] == 0 || labels[start] != 0) continue;
    final c = Component(comps.length + 1);
    comps.add(c);
    var sp = 0;
    stack[sp++] = start;
    labels[start] = c.label;
    while (sp > 0) {
      final i = stack[--sp];
      final x = i % w, y = i ~/ w;
      c.area++;
      if (x < c.minX) c.minX = x;
      if (x > c.maxX) c.maxX = x;
      if (y < c.minY) c.minY = y;
      if (y > c.maxY) c.maxY = y;
      if (x > 0 && mask[i - 1] != 0 && labels[i - 1] == 0) {
        labels[i - 1] = c.label;
        stack[sp++] = i - 1;
      }
      if (x < w - 1 && mask[i + 1] != 0 && labels[i + 1] == 0) {
        labels[i + 1] = c.label;
        stack[sp++] = i + 1;
      }
      if (y > 0 && mask[i - w] != 0 && labels[i - w] == 0) {
        labels[i - w] = c.label;
        stack[sp++] = i - w;
      }
      if (y < h - 1 && mask[i + w] != 0 && labels[i + w] == 0) {
        labels[i + w] = c.label;
        stack[sp++] = i + w;
      }
    }
  }
  return comps;
}

/// Marks zero-pixels reachable from the image border (flood fill).
Uint8List floodFromBorder(Uint8List barrier, int w, int h) {
  final out = Uint8List(w * h);
  final stack = Int32List(w * h);
  var sp = 0;
  void push(int i) {
    if (barrier[i] == 0 && out[i] == 0) {
      out[i] = 1;
      stack[sp++] = i;
    }
  }

  for (var x = 0; x < w; x++) {
    push(x);
    push((h - 1) * w + x);
  }
  for (var y = 0; y < h; y++) {
    push(y * w);
    push(y * w + w - 1);
  }
  while (sp > 0) {
    final i = stack[--sp];
    final x = i % w, y = i ~/ w;
    if (x > 0) push(i - 1);
    if (x < w - 1) push(i + 1);
    if (y > 0) push(i - w);
    if (y < h - 1) push(i + w);
  }
  return out;
}

/// Convex hull (Andrew's monotone chain).
List<Pt> convexHull(List<Pt> points) {
  if (points.length < 3) return List.of(points);
  final pts = List.of(points)
    ..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
  double cross(Pt o, Pt a, Pt b) =>
      (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
  final lower = <Pt>[];
  for (final p in pts) {
    while (lower.length >= 2 &&
        cross(lower[lower.length - 2], lower.last, p) <= 0) {
      lower.removeLast();
    }
    lower.add(p);
  }
  final upper = <Pt>[];
  for (final p in pts.reversed) {
    while (upper.length >= 2 &&
        cross(upper[upper.length - 2], upper.last, p) <= 0) {
      upper.removeLast();
    }
    upper.add(p);
  }
  lower.removeLast();
  upper.removeLast();
  return [...lower, ...upper];
}

/// Reduces a convex polygon to 4 corners by repeatedly dropping the vertex
/// that contributes the least area (Visvalingam).
List<Pt>? simplifyToQuad(List<Pt> hull) {
  if (hull.length < 4) return null;
  final poly = List.of(hull);
  double tri(Pt a, Pt b, Pt c) =>
      ((b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)).abs() / 2;
  while (poly.length > 4) {
    var minI = 0;
    var minA = double.infinity;
    for (var i = 0; i < poly.length; i++) {
      final a = tri(
        poly[(i - 1 + poly.length) % poly.length],
        poly[i],
        poly[(i + 1) % poly.length],
      );
      if (a < minA) {
        minA = a;
        minI = i;
      }
    }
    poly.removeAt(minI);
  }
  return poly;
}

/// Orders 4 points as TL, TR, BR, BL (clockwise on screen).
List<Pt> orderQuad(List<Pt> q) {
  final cx = q.fold(0.0, (s, p) => s + p.x) / 4;
  final cy = q.fold(0.0, (s, p) => s + p.y) / 4;
  final sorted = List.of(q)
    ..sort(
      (a, b) => math
          .atan2(a.y - cy, a.x - cx)
          .compareTo(math.atan2(b.y - cy, b.x - cx)),
    );
  var start = 0;
  for (var i = 1; i < 4; i++) {
    if (sorted[i].x + sorted[i].y < sorted[start].x + sorted[start].y) {
      start = i;
    }
  }
  return [for (var i = 0; i < 4; i++) sorted[(start + i) % 4]];
}

double polygonArea(List<Pt> p) {
  var a = 0.0;
  for (var i = 0; i < p.length; i++) {
    final j = (i + 1) % p.length;
    a += p[i].x * p[j].y - p[j].x * p[i].y;
  }
  return a.abs() / 2;
}

bool isConvexClockwise(List<Pt> q) {
  for (var i = 0; i < 4; i++) {
    final o = q[i], a = q[(i + 1) % 4], b = q[(i + 2) % 4];
    final c = (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);
    if (c <= 0) return false;
  }
  return true;
}

/// Skin-tone pixels (YCbCr rule), strict enough to skip most yellowish
/// paper. Covers light to dark skin tones.
Uint8List skinMask(Uint8List rgb) {
  final n = rgb.length ~/ 3;
  final out = Uint8List(n);
  for (var i = 0, j = 0; i < n; i++, j += 3) {
    final r = rgb[j], g = rgb[j + 1], b = rgb[j + 2];
    final y = 0.299 * r + 0.587 * g + 0.114 * b;
    final cb = 128 - 0.168736 * r - 0.331264 * g + 0.5 * b;
    final cr = 128 + 0.5 * r - 0.418688 * g - 0.081312 * b;
    if (y > 45 &&
        cr >= 140 &&
        cr <= 180 &&
        cb >= 77 &&
        cb <= 127 &&
        cr - cb >= 25 &&
        r > g &&
        r > b) {
      out[i] = 1;
    }
  }
  return out;
}

/// Median of each channel inside a rectangle (fractions of the image).
List<int> medianColor(
  Uint8List rgb,
  int w,
  int h, {
  double x0 = 0.25,
  double y0 = 0.25,
  double x1 = 0.75,
  double y1 = 0.75,
  Uint8List? exclude,
}) {
  final hist = List.generate(3, (_) => List<int>.filled(256, 0));
  var n = 0;
  final ys = (h * y0).floor(), ye = (h * y1).ceil().clamp(0, h);
  final xs = (w * x0).floor(), xe = (w * x1).ceil().clamp(0, w);
  for (var y = ys; y < ye; y++) {
    for (var x = xs; x < xe; x++) {
      final i = y * w + x;
      if (exclude != null && exclude[i] != 0) continue;
      final j = i * 3;
      hist[0][rgb[j]]++;
      hist[1][rgb[j + 1]]++;
      hist[2][rgb[j + 2]]++;
      n++;
    }
  }
  if (n == 0) return [255, 255, 255];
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

/// Solves the 8 homography coefficients mapping (x,y) -> (u,v) from four
/// point pairs. Returns null when degenerate.
List<double>? solveHomography(
  List<double> xs,
  List<double> ys,
  List<double> us,
  List<double> vs,
) {
  final a = List.generate(8, (_) => List<double>.filled(9, 0));
  for (var i = 0; i < 4; i++) {
    final x = xs[i], y = ys[i], u = us[i], v = vs[i];
    a[i * 2]
      ..[0] = x
      ..[1] = y
      ..[2] = 1
      ..[6] = -u * x
      ..[7] = -u * y
      ..[8] = u;
    a[i * 2 + 1]
      ..[3] = x
      ..[4] = y
      ..[5] = 1
      ..[6] = -v * x
      ..[7] = -v * y
      ..[8] = v;
  }
  for (var col = 0; col < 8; col++) {
    var pivot = col;
    for (var r = col + 1; r < 8; r++) {
      if (a[r][col].abs() > a[pivot][col].abs()) pivot = r;
    }
    final tmp = a[col];
    a[col] = a[pivot];
    a[pivot] = tmp;
    final p = a[col][col];
    if (p.abs() < 1e-12) return null;
    for (var k = col; k < 9; k++) {
      a[col][k] /= p;
    }
    for (var r = 0; r < 8; r++) {
      if (r == col) continue;
      final f = a[r][col];
      if (f == 0) continue;
      for (var k = col; k < 9; k++) {
        a[r][k] -= f * a[col][k];
      }
    }
  }
  return List<double>.generate(8, (i) => a[i][8]);
}

/// Maps (u,v) in the unit square onto the quad [q] (8 values TL,TR,BR,BL).
Pt mapUnitToQuad(List<double> q, double u, double v) {
  final hm = solveHomography(
    const [0, 1, 1, 0],
    const [0, 0, 1, 1],
    [q[0], q[2], q[4], q[6]],
    [q[1], q[3], q[5], q[7]],
  );
  if (hm == null) {
    // Bilinear fallback.
    final top = Pt(q[0] + (q[2] - q[0]) * u, q[1] + (q[3] - q[1]) * u);
    final bot = Pt(q[6] + (q[4] - q[6]) * u, q[7] + (q[5] - q[7]) * u);
    return Pt(top.x + (bot.x - top.x) * v, top.y + (bot.y - top.y) * v);
  }
  final den = hm[6] * u + hm[7] * v + 1;
  return Pt(
    (hm[0] * u + hm[1] * v + hm[2]) / den,
    (hm[3] * u + hm[4] * v + hm[5]) / den,
  );
}
