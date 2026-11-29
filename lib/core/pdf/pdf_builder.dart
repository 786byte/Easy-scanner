import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

enum PdfPageSize { a4, letter, fit }

/// Builds PDFs from JPEG pages. JPEG data is embedded as-is (no
/// re-encoding), so quality is preserved and it is fast.
class PdfBuilder {
  PdfBuilder._();

  static Future<Uint8List> fromJpegs(
    List<Uint8List> jpegs, {
    PdfPageSize size = PdfPageSize.a4,
    String title = 'ScanKit document',
  }) {
    return Isolate.run(() => fromJpegsSync(jpegs, size: size, title: title));
  }

  static Future<Uint8List> fromJpegsSync(
    List<Uint8List> jpegs, {
    PdfPageSize size = PdfPageSize.a4,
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
      switch (size) {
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
            child: pw.Image(image, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    return doc.save();
  }
}
