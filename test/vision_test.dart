import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scankit/core/imaging/book_tools.dart';
import 'package:scankit/core/imaging/edge_detect.dart';
import 'package:scankit/core/imaging/finger_removal.dart';
import 'package:scankit/core/imaging/image_ops.dart';

final _rnd = math.Random(7);

/// Textured background (desk) with noise.
img.Image _desk(int w, int h, {int base = 95, int r = 20, int g = 10}) {
  final im = img.Image(width: w, height: h);
  for (final p in im) {
    final grain = (math.sin(p.y / 7.0 + p.x / 40.0) * 12).round();
    final n = _rnd.nextInt(16) - 8;
    final v = base + grain + n;
    p
      ..r = (v + r).clamp(0, 255)
      ..g = (v + g).clamp(0, 255)
      ..b = v.clamp(0, 255);
  }
  return im;
}

void _paper(
  img.Image im,
  List<math.Point<int>> corners, {
  int shade = 238,
  bool text = true,
}) {
  img.fillPolygon(
    im,
    vertices: [for (final c in corners) img.Point(c.x, c.y)],
    color: img.ColorRgb8(shade, shade - 3, shade - 10),
  );
  if (!text) return;
  final minX = corners.map((c) => c.x).reduce(math.min);
  final maxX = corners.map((c) => c.x).reduce(math.max);
  final minY = corners.map((c) => c.y).reduce(math.min);
  final maxY = corners.map((c) => c.y).reduce(math.max);
  final cx = (minX + maxX) ~/ 2, cy = (minY + maxY) ~/ 2;
  final hw = (maxX - minX) ~/ 4, hh = (maxY - minY) ~/ 3;
  for (var y = cy - hh; y < cy + hh; y += 22) {
    img.fillRect(
      im,
      x1: cx - hw,
      y1: y,
      x2: cx + hw,
      y2: y + 6,
      color: img.ColorRgb8(40, 40, 45),
    );
  }
}

void _hand(img.Image im, int cx, int cy, int rx, int ry) {
  img.fillCircle(
    im,
    x: cx,
    y: cy,
    radius: rx,
    color: img.ColorRgb8(205, 150, 120),
  );
  img.fillCircle(
    im,
    x: cx + rx ~/ 2,
    y: cy - ry ~/ 2,
    radius: rx ~/ 2,
    color: img.ColorRgb8(195, 140, 110),
  );
}

double _cornerError(List<double> q, List<math.Point<int>> truth, int w, int h) {
  var worst = 0.0;
  for (var i = 0; i < 4; i++) {
    final dx = q[i * 2] * (w - 1) - truth[i].x;
    final dy = q[i * 2 + 1] * (h - 1) - truth[i].y;
    worst = math.max(worst, math.sqrt(dx * dx + dy * dy));
  }
  return worst / math.max(w, h);
}

Uint8List _jpg(img.Image im) => img.encodeJpg(im, quality: 90);

void main() {
  group('auto crop', () {
    test('finds a tilted page on a textured desk', () {
      final im = _desk(900, 1200);
      final truth = const [
        math.Point(170, 140),
        math.Point(760, 210),
        math.Point(720, 1080),
        math.Point(110, 1010),
      ];
      _paper(im, truth);
      final q = detectDocumentSync(_jpg(im));
      expect(q, isNotNull);
      expect(_cornerError(q!, truth, 900, 1200), lessThan(0.025));
    });

    test('ignores a hand holding the page', () {
      final im = _desk(900, 1200);
      final truth = const [
        math.Point(150, 150),
        math.Point(750, 150),
        math.Point(750, 1000),
        math.Point(150, 1000),
      ];
      _paper(im, truth);
      _hand(im, 820, 600, 110, 160); // thumb over the right edge
      final q = detectDocumentSync(_jpg(im));
      expect(q, isNotNull);
      // Right side must not jump out to include the hand.
      expect(q![2] * 899, lessThan(790));
      expect(q[4] * 899, lessThan(790));
      expect(_cornerError(q, truth, 900, 1200), lessThan(0.04));
    });

    test('white paper on a light table (low contrast)', () {
      final im = _desk(800, 1000, base: 185, r: 6, g: 3);
      final truth = const [
        math.Point(120, 100),
        math.Point(680, 130),
        math.Point(660, 900),
        math.Point(100, 880),
      ];
      _paper(im, truth, shade: 250);
      final q = detectDocumentSync(_jpg(im));
      expect(q, isNotNull);
      expect(_cornerError(q!, truth, 800, 1000), lessThan(0.03));
    });

    test('returns null or full frame for a photo without a page', () {
      final im = _desk(600, 800);
      final q = detectDocumentSync(_jpg(im));
      expect(q == null || isFullQuad(q), isTrue);
    });
  });

  group('book', () {
    img.Image spread() {
      final im = _desk(1400, 1000);
      _paper(im, const [
        math.Point(100, 150),
        math.Point(1300, 150),
        math.Point(1300, 880),
        math.Point(100, 880),
      ]);
      // Gutter shadow at x=660 (fraction ~0.467 of the book width).
      for (var x = 600; x < 720; x++) {
        final d = 1 - ((x - 660).abs() / 60);
        for (var y = 150; y < 880; y++) {
          final p = im.getPixel(x, y);
          final k = 1 - 0.55 * d;
          p
            ..r = (p.r * k).round()
            ..g = (p.g * k).round()
            ..b = (p.b * k).round();
        }
      }
      return im;
    }

    test('finds the spine shadow', () {
      final im = spread();
      final crop = img.copyCrop(im, x: 100, y: 150, width: 1200, height: 730);
      expect(findSpine(crop), closeTo(560 / 1199, 0.02));
    });

    test('splits a detected spread into left and right pages', () {
      final a = analyzeSpreadSync(_jpg(spread()));
      expect(a.detected, isTrue);
      final spineX = 660 / 1399;
      expect(a.left[2], closeTo(spineX, 0.03)); // left page TR.x
      expect(a.right[0], closeTo(spineX, 0.03)); // right page TL.x
      expect(a.left[0], closeTo(100 / 1399, 0.03));
      expect(a.right[2], closeTo(1300 / 1399, 0.03));
    });

    test('flattens a curved top edge', () {
      const w = 600, h = 800;
      final im = img.Image(width: w, height: h);
      for (final p in im) {
        // Page edge sags in the middle (like near a book spine).
        final edge = 20 + 60 * math.sin(math.pi * p.x / (w - 1));
        final v = p.y < edge ? 60 : 235;
        p
          ..r = v
          ..g = v
          ..b = v;
      }
      final flat = flattenPage(im);
      expect(identical(flat, im), isFalse);
      for (final x in [10, 150, 300, 450, 590]) {
        expect(flat.getPixel(x, 6).r, greaterThan(200), reason: 'x=$x');
      }
    });

    test('leaves flat pages untouched', () {
      final im = img.Image(width: 400, height: 500);
      img.fill(im, color: img.ColorRgb8(240, 240, 240));
      expect(identical(flattenPage(im), im), isTrue);
    });
  });

  group('finger removal', () {
    test('paints out a finger at the page edge, keeps text', () {
      const w = 700, h = 900;
      final page = img.Image(width: w, height: h);
      img.fill(page, color: img.ColorRgb8(236, 233, 226));
      for (var y = 100; y < 800; y += 40) {
        img.fillRect(
          page,
          x1: 150,
          y1: y,
          x2: 600,
          y2: y + 8,
          color: img.ColorRgb8(30, 30, 30),
        );
      }
      // Finger coming in from the left edge.
      img.fillRect(
        page,
        x1: 0,
        y1: 420,
        x2: 110,
        y2: 480,
        color: img.ColorRgb8(200, 140, 110),
      );
      img.fillCircle(
        page,
        x: 110,
        y: 450,
        radius: 30,
        color: img.ColorRgb8(200, 140, 110),
      );
      final removed = removeFingers(page);
      expect(removed, isTrue);
      final p = page.getPixel(60, 450);
      expect(p.r, greaterThan(220));
      expect(p.g, greaterThan(215));
      // Text far from the finger is unchanged.
      expect(page.getPixel(400, 104).r, lessThan(60));
    });

    test('does nothing on a clean yellowish page', () {
      final page = img.Image(width: 500, height: 700);
      img.fill(page, color: img.ColorRgb8(230, 215, 170));
      expect(removeFingers(page), isFalse);
    });
  });

  group('look', () {
    Uint8List shadowed() {
      final im = img.Image(width: 400, height: 500);
      for (final p in im) {
        final v = 120 + (p.x * 100 ~/ 400);
        p
          ..r = v
          ..g = v
          ..b = v - 5;
      }
      return _jpg(im);
    }

    test('brighten whitens shadowed paper', () {
      final r = processImageSync(
        srcJpg: shadowed(),
        rotation: 0,
        quad: null,
        filter: PageFilter.brighten,
      );
      final out = img.decodeJpg(r.jpg)!;
      expect(out.getPixel(20, 250).r, greaterThan(230));
      expect(out.getPixel(380, 250).r, greaterThan(230));
    });

    test('brightness and contrast change the image', () {
      final base = processImageSync(
        srcJpg: shadowed(),
        rotation: 0,
        quad: null,
        filter: PageFilter.original,
      );
      final bright = processImageSync(
        srcJpg: shadowed(),
        rotation: 0,
        quad: null,
        filter: PageFilter.original,
        brightness: 50,
      );
      final dark = processImageSync(
        srcJpg: shadowed(),
        rotation: 0,
        quad: null,
        filter: PageFilter.original,
        brightness: -50,
        contrast: 40,
      );
      int at(Uint8List j) => img.decodeJpg(j)!.getPixel(100, 100).r.toInt();
      expect(at(bright.jpg), greaterThan(at(base.jpg) + 30));
      expect(at(dark.jpg), lessThan(at(base.jpg) - 30));
    });
  });
}
