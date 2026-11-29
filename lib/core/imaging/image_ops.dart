import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Pure-Dart image processing for scanned pages (no OpenCV).
/// Every public entry point runs in a background isolate so the UI never
/// freezes.

enum PageFilter { original, grayscale, bw, enhance }

/// Longest side of the stored working image. ~190 dpi on an A4 page:
/// sharp text, small files, modest memory use on low-end phones.
const int kMaxSide = 2200;

/// Longest side of the image shown in the editor and used for previews.
const int kPreviewSide = 1100;

/// Longest side of list thumbnails.
const int kThumbSide = 360;

class NormalizedImage {
  NormalizedImage(this.src, this.preview, this.width, this.height);

  /// JPEG, orientation applied, at most [kMaxSide] px.
  final Uint8List src;

  /// JPEG, at most [kPreviewSide] px.
  final Uint8List preview;
  final int width;
  final int height;
}

class ProcessedImage {
  ProcessedImage(this.jpg, this.thumb, this.width, this.height);
  final Uint8List jpg;
  final Uint8List? thumb;
  final int width;
  final int height;
}

/// Decodes any supported image, applies EXIF orientation, flattens
/// transparency onto white and limits its size.
Future<NormalizedImage> normalizeImage(Uint8List bytes) {
  return Isolate.run(() => normalizeImageSync(bytes));
}

NormalizedImage normalizeImageSync(Uint8List bytes) {
  var image = img.decodeImage(bytes);
  if (image == null) {
    throw const FormatException('Unsupported or corrupt image');
  }
  image = img.bakeOrientation(image);
  image = _toRgb8(image);
  image = _limit(image, kMaxSide);
  final src = img.encodeJpg(image, quality: 92);
  final preview = img.encodeJpg(_limit(image, kPreviewSide), quality: 85);
  return NormalizedImage(src, preview, image.width, image.height);
}

/// Applies rotation, perspective crop and filter to a stored JPEG.
///
/// [rotation] is clockwise degrees (0/90/180/270). [quad] holds 8 values,
/// the normalized x,y of the corners TL, TR, BR, BL in the *rotated* image,
/// or null for the full image.
Future<ProcessedImage> processImage({
  required Uint8List srcJpg,
  required int rotation,
  required List<double>? quad,
  required PageFilter filter,
  int quality = 88,
  bool withThumb = true,
}) {
  return Isolate.run(
    () => processImageSync(
      srcJpg: srcJpg,
      rotation: rotation,
      quad: quad,
      filter: filter,
      quality: quality,
      withThumb: withThumb,
    ),
  );
}

ProcessedImage processImageSync({
  required Uint8List srcJpg,
  required int rotation,
  required List<double>? quad,
  required PageFilter filter,
  int quality = 88,
  bool withThumb = true,
}) {
  var image = img.decodeJpg(srcJpg);
  if (image == null) throw const FormatException('Corrupt image');
  image = _toRgb8(image);
  final r = ((rotation % 360) + 360) % 360;
  if (r != 0) image = img.copyRotate(image, angle: r);
  if (quad != null && !isFullQuad(quad)) {
    image = warpPerspective(image, quad);
  }
  applyFilter(image, filter);
  final jpg = img.encodeJpg(image, quality: quality);
  Uint8List? thumb;
  if (withThumb) {
    thumb = img.encodeJpg(_limit(image, kThumbSide), quality: 80);
  }
  return ProcessedImage(jpg, thumb, image.width, image.height);
}

bool isFullQuad(List<double> q) {
  const full = [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0];
  for (var i = 0; i < 8; i++) {
    if ((q[i] - full[i]).abs() > 0.002) return false;
  }
  return true;
}

img.Image _toRgb8(img.Image image) {
  if (image.format == img.Format.uint8 &&
      image.numChannels == 3 &&
      !image.hasPalette) {
    return image;
  }
  if (image.hasAlpha) {
    // Flatten transparent PNG/WebP onto white paper.
    final bg = img.Image(width: image.width, height: image.height);
    img.fill(bg, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(bg, image.convert(format: img.Format.uint8));
    return bg;
  }
  return image.convert(format: img.Format.uint8, numChannels: 3);
}

img.Image _limit(img.Image image, int maxSide) {
  final longest = math.max(image.width, image.height);
  if (longest <= maxSide) return image;
  return image.width >= image.height
      ? img.copyResize(image, width: maxSide,
          interpolation: img.Interpolation.average)
      : img.copyResize(image, height: maxSide,
          interpolation: img.Interpolation.average);
}

// ---------------------------------------------------------------------------
// Perspective warp
// ---------------------------------------------------------------------------

/// Maps the quadrilateral [q] (normalized TL, TR, BR, BL) onto a flat
/// rectangle using a homography and bilinear sampling.
img.Image warpPerspective(img.Image src, List<double> q) {
  final w = src.width, h = src.height;
  final px = List<double>.generate(4, (i) => q[i * 2] * (w - 1));
  final py = List<double>.generate(4, (i) => q[i * 2 + 1] * (h - 1));

  double dist(int a, int b) =>
      math.sqrt(math.pow(px[a] - px[b], 2) + math.pow(py[a] - py[b], 2));

  final outW = math.max(dist(0, 1), dist(3, 2)).round().clamp(1, 3200);
  final outH = math.max(dist(0, 3), dist(1, 2)).round().clamp(1, 3200);

  final hm = _homography(
    [0, (outW - 1).toDouble(), (outW - 1).toDouble(), 0],
    [0, 0, (outH - 1).toDouble(), (outH - 1).toDouble()],
    px,
    py,
  );

  final s = src.getBytes(order: img.ChannelOrder.rgb);
  final out = Uint8List(outW * outH * 3);
  final maxX = w - 1, maxY = h - 1;
  final rowStride = w * 3;
  var o = 0;
  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final den = hm[6] * x + hm[7] * y + 1.0;
      var sx = (hm[0] * x + hm[1] * y + hm[2]) / den;
      var sy = (hm[3] * x + hm[4] * y + hm[5]) / den;
      if (sx < 0) sx = 0;
      if (sy < 0) sy = 0;
      if (sx > maxX) sx = maxX.toDouble();
      if (sy > maxY) sy = maxY.toDouble();
      final x0 = sx.floor(), y0 = sy.floor();
      final x1 = x0 < maxX ? x0 + 1 : x0;
      final y1 = y0 < maxY ? y0 + 1 : y0;
      final fx = sx - x0, fy = sy - y0;
      final i00 = y0 * rowStride + x0 * 3;
      final i10 = y0 * rowStride + x1 * 3;
      final i01 = y1 * rowStride + x0 * 3;
      final i11 = y1 * rowStride + x1 * 3;
      for (var c = 0; c < 3; c++) {
        final top = s[i00 + c] + (s[i10 + c] - s[i00 + c]) * fx;
        final bot = s[i01 + c] + (s[i11 + c] - s[i01 + c]) * fx;
        out[o++] = (top + (bot - top) * fy).round();
      }
    }
  }
  return img.Image.fromBytes(
    width: outW,
    height: outH,
    bytes: out.buffer,
    numChannels: 3,
  );
}

/// Solves the 8 homography coefficients mapping (x,y) -> (u,v).
List<double> _homography(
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
  // Gaussian elimination with partial pivoting.
  for (var col = 0; col < 8; col++) {
    var pivot = col;
    for (var r = col + 1; r < 8; r++) {
      if (a[r][col].abs() > a[pivot][col].abs()) pivot = r;
    }
    final tmp = a[col];
    a[col] = a[pivot];
    a[pivot] = tmp;
    final p = a[col][col];
    if (p.abs() < 1e-12) {
      throw const FormatException('Degenerate crop');
    }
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

// ---------------------------------------------------------------------------
// Filters (operate in place on an RGB8 image)
// ---------------------------------------------------------------------------

void applyFilter(img.Image image, PageFilter filter) {
  if (filter == PageFilter.original) return;
  final b = image.getBytes(order: img.ChannelOrder.rgb);
  final w = image.width, h = image.height;
  switch (filter) {
    case PageFilter.original:
      return;
    case PageFilter.grayscale:
      _grayscale(b);
    case PageFilter.bw:
      _blackWhite(b, w, h);
    case PageFilter.enhance:
      _enhance(b, w, h);
  }
  // getBytes returns the image's own buffer for RGB8 images, but write
  // back explicitly in case a copy was returned.
  final dst = image.getBytes(order: img.ChannelOrder.rgb);
  if (!identical(dst, b)) {
    var i = 0;
    for (final p in image) {
      p
        ..r = b[i]
        ..g = b[i + 1]
        ..b = b[i + 2];
      i += 3;
    }
  }
}

Uint8List _luminance(Uint8List b) {
  final n = b.length ~/ 3;
  final lum = Uint8List(n);
  for (var i = 0, j = 0; i < n; i++, j += 3) {
    lum[i] = (b[j] * 77 + b[j + 1] * 150 + b[j + 2] * 29) >> 8;
  }
  return lum;
}

void _grayscale(Uint8List b) {
  for (var j = 0; j < b.length; j += 3) {
    final l = (b[j] * 77 + b[j + 1] * 150 + b[j + 2] * 29) >> 8;
    b[j] = l;
    b[j + 1] = l;
    b[j + 2] = l;
  }
}

/// Local mean of [lum] over a (2r+1)^2 window, computed on a 1/f
/// downscaled grid for speed. Returns the grid and its geometry.
({Float32List mean, int sw, int f}) _localMean(
  Uint8List lum,
  int w,
  int h,
  int radiusFull,
) {
  final f = math.min(w, h) >= 400 ? 4 : 1;
  final sw = (w + f - 1) ~/ f;
  final sh = (h + f - 1) ~/ f;
  final sum = Float32List(sw * sh);
  final cnt = Uint16List(sw * sh);
  for (var y = 0; y < h; y++) {
    final row = (y ~/ f) * sw;
    final base = y * w;
    for (var x = 0; x < w; x++) {
      final k = row + x ~/ f;
      sum[k] += lum[base + x];
      cnt[k]++;
    }
  }
  for (var k = 0; k < sum.length; k++) {
    sum[k] /= cnt[k];
  }
  // Integral image on the small grid.
  final iw = sw + 1;
  final integral = Float64List(iw * (sh + 1));
  for (var y = 0; y < sh; y++) {
    var rowSum = 0.0;
    for (var x = 0; x < sw; x++) {
      rowSum += sum[y * sw + x];
      integral[(y + 1) * iw + x + 1] = integral[y * iw + x + 1] + rowSum;
    }
  }
  final r = math.max(2, (radiusFull / f).round());
  final mean = Float32List(sw * sh);
  for (var y = 0; y < sh; y++) {
    final y0 = math.max(0, y - r), y1 = math.min(sh, y + r + 1);
    for (var x = 0; x < sw; x++) {
      final x0 = math.max(0, x - r), x1 = math.min(sw, x + r + 1);
      final total = integral[y1 * iw + x1] -
          integral[y0 * iw + x1] -
          integral[y1 * iw + x0] +
          integral[y0 * iw + x0];
      mean[y * sw + x] = total / ((y1 - y0) * (x1 - x0));
    }
  }
  return (mean: mean, sw: sw, f: f);
}

/// Adaptive (Bradley-style) threshold: crisp black text on white paper,
/// robust to uneven lighting and shadows.
void _blackWhite(Uint8List b, int w, int h) {
  final lum = _luminance(b);
  final lm = _localMean(lum, w, h, math.max(8, math.max(w, h) ~/ 16));
  final mean = lm.mean, sw = lm.sw, f = lm.f;
  for (var y = 0; y < h; y++) {
    final row = (y ~/ f) * sw;
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      final l = lum[i];
      final v = (l < mean[row + x ~/ f] * 0.86 || l < 45) ? 0 : 255;
      final j = i * 3;
      b[j] = v;
      b[j + 1] = v;
      b[j + 2] = v;
    }
  }
}

/// "Magic color": evens out lighting, whitens the paper, boosts contrast
/// and colour while keeping colours.
void _enhance(Uint8List b, int w, int h) {
  final lum = _luminance(b);
  final lm = _localMean(lum, w, h, math.max(12, math.max(w, h) ~/ 10));
  final mean = lm.mean, sw = lm.sw, f = lm.f;
  for (var y = 0; y < h; y++) {
    final row = (y ~/ f) * sw;
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      final m = mean[row + x ~/ f];
      var scale = 238.0 / (m < 1 ? 1 : m);
      if (scale < 0.95) scale = 0.95;
      if (scale > 1.9) scale = 1.9;
      final j = i * 3;
      final r = b[j] * scale, g = b[j + 1] * scale, bl = b[j + 2] * scale;
      final l = (r * 77 + g * 150 + bl * 29) / 256;
      b[j] = _enhanceChannel(r, l);
      b[j + 1] = _enhanceChannel(g, l);
      b[j + 2] = _enhanceChannel(bl, l);
    }
  }
}

int _enhanceChannel(double c, double l) {
  // Saturation boost around luminance, then contrast around mid-grey.
  var v = l + (c - l) * 1.25;
  v = (v - 128) * 1.22 + 128;
  if (v < 0) return 0;
  if (v > 255) return 255;
  return v.round();
}
