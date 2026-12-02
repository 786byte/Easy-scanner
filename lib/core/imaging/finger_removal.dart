import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'cv_utils.dart';

/// Paints out fingers/hands that hold the page at its edges, like
/// CamScanner's finger removal. Works on an already cropped RGB8 page.
///
/// Skin-coloured blobs that touch the page border (and differ from the
/// paper colour) are filled with the paper colour, with a soft edge.
/// Returns true when something was removed.
bool removeFingers(img.Image page) {
  final w = page.width, h = page.height;
  final scale = math.min(1.0, 480 / math.max(w, h));
  final sw = math.max(8, (w * scale).round());
  final sh = math.max(8, (h * scale).round());
  final small = (sw == w && sh == h)
      ? page
      : img.copyResize(
          page,
          width: sw,
          height: sh,
          interpolation: img.Interpolation.average,
        );
  final rgb = small.getBytes(order: img.ChannelOrder.rgb);
  final n = sw * sh;

  var skin = skinMask(rgb);
  // Paper colour from the central area, ignoring skin.
  final paper = medianColor(rgb, sw, sh, exclude: skin);
  for (var i = 0, j = 0; i < n; i++, j += 3) {
    if (skin[i] == 0) continue;
    final d =
        (rgb[j] - paper[0]).abs() +
        (rgb[j + 1] - paper[1]).abs() +
        (rgb[j + 2] - paper[2]).abs();
    if (d < 60) skin[i] = 0; // too close to the paper itself
  }
  skin = openMask(skin, sw, sh, 1);
  skin = closeMask(skin, sw, sh, 2);

  final labels = Int32List(n);
  final comps = components(skin, sw, sh, labels);
  final keep = Uint8List(n);
  var any = false;
  final margin = math.max(2, (math.min(sw, sh) * 0.02).round());
  for (final c in comps) {
    final frac = c.area / n;
    if (frac < 0.0008 || frac > 0.18) continue;
    if (!c.touchesBorder(sw, sh, margin: margin)) continue;
    any = true;
    for (var y = c.minY; y <= c.maxY; y++) {
      for (var x = c.minX; x <= c.maxX; x++) {
        final i = y * sw + x;
        if (labels[i] == c.label) keep[i] = 1;
      }
    }
  }
  if (!any) return false;

  // Grow to cover the finger's shadow and edge, then feather.
  final grown = dilate(keep, sw, sh, math.max(2, (sw * 0.008).round()));
  final alphaSrc = Uint8List(n);
  for (var i = 0; i < n; i++) {
    alphaSrc[i] = grown[i] * 255;
  }
  final alpha = boxBlur(alphaSrc, sw, sh, 2);

  final out = page.getBytes(order: img.ChannelOrder.rgb);
  final pr = paper[0], pg = paper[1], pb = paper[2];
  for (var y = 0; y < h; y++) {
    final sy = math.min(sh - 1, (y * scale).floor());
    for (var x = 0; x < w; x++) {
      final sx = math.min(sw - 1, (x * scale).floor());
      final si = sy * sw + sx;
      var a = alpha[si];
      if (a == 0) continue;
      if (grown[si] != 0) a = math.min(255, a * 2);
      final j = (y * w + x) * 3;
      out[j] = out[j] + ((pr - out[j]) * a ~/ 255);
      out[j + 1] = out[j + 1] + ((pg - out[j + 1]) * a ~/ 255);
      out[j + 2] = out[j + 2] + ((pb - out[j + 2]) * a ~/ 255);
    }
  }
  _writeBack(page, out);
  return true;
}

void _writeBack(img.Image image, Uint8List rgb) {
  final dst = image.getBytes(order: img.ChannelOrder.rgb);
  if (identical(dst, rgb)) return;
  var i = 0;
  for (final p in image) {
    p
      ..r = rgb[i]
      ..g = rgb[i + 1]
      ..b = rgb[i + 2];
    i += 3;
  }
}
