import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// auto: pages shaped roughly like paper are snapped to A4 (or Legal) and
/// filled edge to edge; receipts, cards etc. keep their own shape.
enum PdfPageSize { auto, a4, letter, fit }

/// Builds PDFs from JPEG pages. JPEG data is embedded as-is (no
/// re-encoding), so quality is preserved and it is fast.
class PdfBuilder {
  PdfBuilder._();

  static Future<Uint8List> fromJpegs(
    List<Uint8List> jpegs, {
    PdfPageSize size = PdfPageSize.auto,
    String title = 'ScanKit document',
  }) {
    return Isolate.run(() => fromJpegsSync(jpegs, size: size, title: title));
  }

  static Future<Uint8List> fromJpegsSync(
    List<Uint8List> jpegs, {
    PdfPageSize size = PdfPageSize.auto,
    String title = 'ScanKit document',
  }) async {
    final doc = pw.Document(
      title: title,
      creator: 'ScanKit',
      producer: 'ScanKit',
      compress: true,
    );
    for (final bytes in jpegs) {
      final image = pw.MemoryImage(bytes);
      final iw = (image.width ?? 1).toDouble();
      final ih = (image.height ?? 1).toDouble();
      final landscape = iw > ih;

      PdfPageFormat format;
      var fill = false;
      switch (size) {
        case PdfPageSize.auto:
          final ratio = landscape ? iw / ih : ih / iw;
          if (ratio >= 1.2 && ratio <= 1.75) {
            final base =
                ratio > 1.55 ? PdfPageFormat.legal : PdfPageFormat.a4;
            format = landscape ? base.landscape : base;
            fill = true; // stretch slightly so the page fills the sheet
          } else {
            final longest = PdfPageFormat.a4.height;
            final scale = longest / (landscape ? iw : ih);
            format = PdfPageFormat(iw * scale, ih * scale);
          }
        case PdfPageSize.a4:
          format = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
        case PdfPageSize.letter:
          format = landscape
              ? PdfPageFormat.letter.landscape
              : PdfPageFormat.letter;
        case PdfPageSize.fit:
          // Page exactly the image's shape; longest side as long as A4's.
          final longest = PdfPageFormat.a4.height;
          final scale = longest / (landscape ? iw : ih);
          format = PdfPageFormat(iw * scale, ih * scale);
      }

      doc.addPage(
        pw.Page(
          pageFormat: format.copyWith(
            marginLeft: 0,
            marginRight: 0,
            marginTop: 0,
            marginBottom: 0,
          ),
          build: (_) => pw.Center(
            child: pw.Image(
              image,
              fit: fill ? pw.BoxFit.fill : pw.BoxFit.contain,
              width: fill ? format.width : null,
              height: fill ? format.height : null,
            ),
          ),
        ),
      );
    }
    return doc.save();
  }
}
