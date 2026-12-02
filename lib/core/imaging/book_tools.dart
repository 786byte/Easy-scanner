import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'cv_utils.dart';

/// Finds the book spine (gutter) in a cropped two-page spread.
/// Returns its x position as a fraction of the width (0.5 if unclear).
double findSpine(img.Image spread) {
  final w0 = spread.width;
  final small = w0 > 600
      ? img.copyResize(
          spread,
          width: 600,
          interpolation: img.Interpolation.average,
        )
      : spread;
  final w = small.width, h = small.height;
  final gray = rgbToGray(small.getBytes(order: img.ChannelOrder.rgb));
  final y0 = (h * 0.1).round(), y1 = (h * 0.9).round();
  final profile = Float64List(w);
  for (var x = 0; x < w; x++) {
    var s = 0;
    for (var y = y0; y < y1; y++) {
      s += gray[y * w + x];
    }
    profile[x] = s / (y1 - y0);
  }
  // Smooth.
  final r = math.max(2, w ~/ 60);
  final smooth = Float64List(w);
  for (var x = 0; x < w; x++) {
    var s = 0.0;
    var c = 0;
    for (var k = x - r; k <= x + r; k++) {
      if (k < 0 || k >= w) continue;
      s += profile[k];
      c++;
    }
    smooth[x] = s / c;
  }
  final from = (w * 0.35).round(), to = (w * 0.65).round();
  var minX = w ~/ 2;
  for (var x = from; x <= to; x++) {
    if (smooth[x] < smooth[minX]) minX = x;
  }
  final band = smooth.sublist((w * 0.2).round(), (w * 0.8).round()).toList()
    ..sort();
  final median = band[band.length ~/ 2];
  // Needs a visible shadow valley; otherwise split in the middle.
  if (median - smooth[minX] < 6) return 0.5;
  return minX / (w - 1);
}

/// Flattens the curved top/bottom edges of a book page: each column is
/// stretched vertically so the detected page boundary becomes straight.
/// Returns the input unchanged if the page already looks flat or the
/// boundaries cannot be found reliably.
img.Image flattenPage(img.Image page) {
  final w = page.width, h = page.height;
  if (w < 32 || h < 32) return page;
  final sw = math.min(w, 400);
  final sh = math.max(16, (h * sw / w).round());
  final small = img.copyResize(
    page,
    width: sw,
    height: sh,
    interpolation: img.Interpolation.average,
  );
  final gray = boxBlur(
    rgbToGray(small.getBytes(order: img.ChannelOrder.rgb)),
    sw,
    sh,
    1,
  );
  final t = otsu(gray);
  bool paper(int x, int y) => gray[y * sw + x] > t;

  final top = Float64List(sw)..fillRange(0, sw, double.nan);
  final bottom = Float64List(sw)..fillRange(0, sw, double.nan);
  final band = (sh * 0.3).round();
  for (var x = 0; x < sw; x++) {
    for (var y = 0; y < band; y++) {
      if (paper(x, y) && paper(x, y + 1) && paper(x, y + 2)) {
        top[x] = y.toDouble();
        break;
      }
    }
    for (var y = sh - 1; y > sh - band; y--) {
      if (paper(x, y) && paper(x, y - 1) && paper(x, y - 2)) {
        bottom[x] = y.toDouble();
        break;
      }
    }
  }
  final topCurve = _cleanCurve(top, sw, sh);
  final botCurve = _cleanCurve(bottom, sw, sh);
  if (topCurve == null && botCurve == null) return page;

  double dev(Float64List? c) {
    if (c == null) return 0;
    var mn = double.infinity, mx = -double.infinity;
    for (final v in c) {
      mn = math.min(mn, v);
      mx = math.max(mx, v);
    }
    return (mx - mn) / sh;
  }

  final dTop = dev(topCurve), dBot = dev(botCurve);
  final useTop = topCurve != null && dTop >= 0.01 && dTop <= 0.3;
  final useBot = botCurve != null && dBot >= 0.01 && dBot <= 0.3;
  if (!useTop && !useBot) return page;

  final src = page.getBytes(order: img.ChannelOrder.rgb);
  final out = Uint8List(w * h * 3);
  final sy = h / sh;
  for (var x = 0; x < w; x++) {
    final fx = (x * (sw - 1) / math.max(1, w - 1));
    final x0 = fx.floor(), x1 = math.min(sw - 1, x0 + 1);
    final f = fx - x0;
    final tY = useTop ? (topCurve[x0] * (1 - f) + topCurve[x1] * f) * sy : 0.0;
    final bY = useBot
        ? (botCurve[x0] * (1 - f) + botCurve[x1] * f) * sy
        : (h - 1).toDouble();
    final span = bY - tY;
    if (span < h * 0.4) {
      // Something is off for this column: copy it unchanged.
      for (var y = 0; y < h; y++) {
        final j = (y * w + x) * 3;
        out[j] = src[j];
        out[j + 1] = src[j + 1];
        out[j + 2] = src[j + 2];
      }
      continue;
    }
    for (var y = 0; y < h; y++) {
      final syf = (tY + span * y / (h - 1)).clamp(0.0, h - 1.0);
      final ya = syf.floor(), yb = math.min(h - 1, ya + 1);
      final fy = syf - ya;
      final ja = (ya * w + x) * 3, jb = (yb * w + x) * 3;
      final o = (y * w + x) * 3;
      for (var c = 0; c < 3; c++) {
        out[o + c] = (src[ja + c] + (src[jb + c] - src[ja + c]) * fy).round();
      }
    }
  }
  return img.Image.fromBytes(
    width: w,
    height: h,
    bytes: out.buffer,
    numChannels: 3,
  );
}

/// Fills gaps and smooths a boundary curve. Null if too little was found.
Float64List? _cleanCurve(Float64List raw, int w, int h) {
  var valid = 0;
  for (final v in raw) {
    if (!v.isNaN) valid++;
  }
  if (valid < w * 0.6) return null;
  final c = Float64List.fromList(raw);
  // Linear interpolation over gaps; extend at ends.
  var last = -1;
  for (var x = 0; x < w; x++) {
    if (c[x].isNaN) continue;
    if (last < 0) {
      for (var k = 0; k < x; k++) {
        c[k] = c[x];
      }
    } else if (x - last > 1) {
      for (var k = last + 1; k < x; k++) {
        c[k] = c[last] + (c[x] - c[last]) * (k - last) / (x - last);
      }
    }
    last = x;
  }
  for (var k = last + 1; k < w; k++) {
    c[k] = c[last];
  }
  // Median filter to drop spikes (text touching the edge), then average.
  final rm = math.max(3, w ~/ 40);
  final med = Float64List(w);
  final win = <double>[];
  for (var x = 0; x < w; x++) {
    win.clear();
    for (var k = x - rm; k <= x + rm; k++) {
      win.add(c[k.clamp(0, w - 1)]);
    }
    win.sort();
    med[x] = win[win.length ~/ 2];
  }
  final ra = math.max(3, w ~/ 25);
  final avg = Float64List(w);
  for (var x = 0; x < w; x++) {
    var s = 0.0;
    for (var k = x - ra; k <= x + ra; k++) {
      s += med[k.clamp(0, w - 1)];
    }
    avg[x] = s / (2 * ra + 1);
  }
  return avg;
}
