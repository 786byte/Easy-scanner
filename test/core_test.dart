import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:scankit/core/imaging/image_ops.dart';
import 'package:scankit/core/pdf/pdf_builder.dart';
import 'package:scankit/core/storage/file_store.dart';
import 'package:scankit/features/scan/models/scan_page.dart';

/// 200x100 image: left half red, right half blue.
Uint8List _testJpg() {
  final im = img.Image(width: 200, height: 100);
  for (final p in im) {
    if (p.x < 100) {
      p
        ..r = 255
        ..g = 0
        ..b = 0;
    } else {
      p
        ..r = 0
        ..g = 0
        ..b = 255;
    }
  }
  return img.encodeJpg(im, quality: 95);
}

({double red, double blue}) _ratio(Uint8List jpg) {
  final im = img.decodeJpg(jpg)!;
  var red = 0, blue = 0, n = 0;
  for (final p in im) {
    n++;
    if (p.r > 180 && p.b < 80) red++;
    if (p.b > 180 && p.r < 80) blue++;
  }
  return (red: red / n, blue: blue / n);
}

void main() {
  test('normalize keeps size and produces preview', () {
    final n = normalizeImageSync(_testJpg());
    expect(n.width, 200);
    expect(n.height, 100);
    expect(img.decodeJpg(n.preview), isNotNull);
  });

  test('normalize flattens transparent PNG and limits size', () {
    final im = img.Image(width: 3000, height: 1000, numChannels: 4);
    final png = img.encodePng(im);
    final n = normalizeImageSync(png);
    expect(n.width, kMaxSide);
    final decoded = img.decodeJpg(n.src)!;
    final px = decoded.getPixel(10, 10);
    expect(px.r, greaterThan(240)); // transparent -> white
  });

  test('crop to left half gives red only', () {
    final r = processImageSync(
      srcJpg: _testJpg(),
      rotation: 0,
      quad: [0, 0, 0.5, 0, 0.5, 1, 0, 1],
      filter: PageFilter.original,
    );
    final ratio = _ratio(r.jpg);
    expect(ratio.red, greaterThan(0.9));
    expect(r.width, closeTo(100, 2));
    expect(r.height, closeTo(100, 2));
  });

  test('rotation is clockwise and the quad follows the image', () {
    // Rotating 90° clockwise moves the left (red) half to the top.
    final rotated = processImageSync(
      srcJpg: _testJpg(),
      rotation: 90,
      quad: null,
      filter: PageFilter.original,
    );
    expect(rotated.width, 100);
    expect(rotated.height, 200);
    final im = img.decodeJpg(rotated.jpg)!;
    final top = im.getPixel(50, 20);
    final bottom = im.getPixel(50, 180);
    expect(top.r, greaterThan(180), reason: 'red should be on top');
    expect(bottom.b, greaterThan(180), reason: 'blue should be at bottom');

    // Selecting the red half, then rotating both, still selects red.
    for (final cw in [true, false]) {
      final q = rotateQuad([0, 0, 0.5, 0, 0.5, 1, 0, 1], clockwise: cw);
      final r = processImageSync(
        srcJpg: _testJpg(),
        rotation: cw ? 90 : 270,
        quad: q,
        filter: PageFilter.original,
      );
      expect(_ratio(r.jpg).red, greaterThan(0.9), reason: 'cw=$cw');
    }
  });

  test('rotateQuad four times returns the original', () {
    var q = [0.1, 0.2, 0.8, 0.1, 0.9, 0.7, 0.2, 0.9];
    for (var i = 0; i < 4; i++) {
      q = rotateQuad(q, clockwise: true);
    }
    for (var i = 0; i < 8; i++) {
      expect(q[i], closeTo([0.1, 0.2, 0.8, 0.1, 0.9, 0.7, 0.2, 0.9][i], 1e-9));
    }
    final rotated = rotateQuad(q, clockwise: true);
    final pts = [
      for (var i = 0; i < 4; i++) Offset(rotated[i * 2], rotated[i * 2 + 1]),
    ];
    expect(isValidQuad(pts), isTrue);
  });

  test('perspective warp of a skewed quad works', () {
    final r = processImageSync(
      srcJpg: _testJpg(),
      rotation: 0,
      quad: [0.05, 0.1, 0.45, 0.0, 0.48, 0.95, 0.0, 0.85],
      filter: PageFilter.original,
    );
    expect(_ratio(r.jpg).red, greaterThan(0.85));
  });

  test('isValidQuad rejects folded and tiny shapes', () {
    expect(
      isValidQuad(const [
        Offset(0, 0),
        Offset(1, 0),
        Offset(1, 1),
        Offset(0, 1),
      ]),
      isTrue,
    );
    // Crossed (bow-tie)
    expect(
      isValidQuad(const [
        Offset(0, 0),
        Offset(1, 1),
        Offset(1, 0),
        Offset(0, 1),
      ]),
      isFalse,
    );
    // Degenerate
    expect(
      isValidQuad(const [
        Offset(0, 0),
        Offset(0.01, 0),
        Offset(0.01, 0.01),
        Offset(0, 0.01),
      ]),
      isFalse,
    );
  });

  test('all filters run and B&W produces only black/white', () {
    // Gradient "paper" with dark text-like stripes.
    final im = img.Image(width: 600, height: 800);
    for (final p in im) {
      final base = 150 + (p.x * 80 ~/ 600); // uneven lighting
      final text = (p.y % 40 < 6) && (p.x % 100 < 70);
      final v = text ? 30 : base;
      p
        ..r = v
        ..g = v
        ..b = v;
    }
    final jpg = img.encodeJpg(im, quality: 95);
    for (final f in PageFilter.values) {
      final r = processImageSync(
        srcJpg: jpg,
        rotation: 0,
        quad: null,
        filter: f,
      );
      expect(img.decodeJpg(r.jpg), isNotNull, reason: '$f');
      expect(r.thumb, isNotNull);
    }
    final bw = processImageSync(
      srcJpg: jpg,
      rotation: 0,
      quad: null,
      filter: PageFilter.bw,
      quality: 100,
    );
    final out = img.decodeJpg(bw.jpg)!;
    // Paper (even the darker left side) becomes white, text black.
    expect(out.getPixel(20, 20).r, greaterThan(200));
    expect(out.getPixel(20, 2).r, lessThan(60));
    expect(out.getPixel(580, 20).r, greaterThan(200));
  });

  test('PDF builder creates a valid multi-page PDF', () async {
    final jpg = _testJpg();
    for (final size in PdfPageSize.values) {
      final pdf = await PdfBuilder.fromJpegsSync([jpg, jpg, jpg], size: size);
      final head = String.fromCharCodes(pdf.sublist(0, 5));
      expect(head, '%PDF-');
      final text = String.fromCharCodes(pdf);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length, 3);
    }
  });

  test('file name sanitizing', () {
    expect(FileStore.sanitizeName('  a/b:c*?.pdf '), 'a_b_c__');
    expect(FileStore.sanitizeName('   '), 'ScanKit');
    expect(FileStore.sanitizeName('রসিদ ২০২৬'), 'রসিদ ২০২৬');
  });
}
