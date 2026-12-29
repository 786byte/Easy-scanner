import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:pdfium_flutter/pdfium_flutter.dart';

import 'pdf_string.dart';

/// Raw text of one page plus a few facts used by the classifier.
class RawPageText {
  const RawPageText({
    required this.text,
    required this.textObjects,
    required this.imageObjects,
    required this.realSpaces,
    required this.actualTextSpans,
  });

  final String text;
  final int textObjects;
  final int imageObjects;

  /// Space characters that exist in the PDF itself (not guessed).
  final int realSpaces;

  /// Marked-content spans with /ActualText (exact logical text, common in
  /// PDFs made by browsers and modern layout tools for complex scripts).
  final int actualTextSpans;
}

enum PdfOpenError { notFound, password, format, unknown }

class PdfOpenException implements Exception {
  PdfOpenException(this.error);
  final PdfOpenError error;
  @override
  String toString() => 'PdfOpenException($error)';
}

/// Reads page text with PDFium by walking the page objects in content order.
///
/// Why not PDFium's built-in text layer (FPDFText_GetText)? For Bangla it
/// inserts spaces between syllables, drops the PDF's real space glyphs and
/// duplicates clusters that use /ActualText (e.g. reph: "কর্ম, র্ম"). Here:
/// * each /ActualText span is emitted exactly once (its logical text);
/// * other text uses the font's ToUnicode map (FPDFTextObj_GetText);
/// * real space glyphs are kept; gaps become spaces only on pages that
///   contain no space characters at all;
/// * a new line starts when the baseline moves.
///
/// Not thread safe: use from a single isolate (see PdfTextWorker).
class PdfiumTextReader {
  PdfiumTextReader._(this._p, this._doc, this.pageCount);

  static PDFium? _pdfium;

  final PDFium _p;
  final FPDF_DOCUMENT _doc;
  final int pageCount;
  bool _closed = false;

  static PdfiumTextReader open(String path, {String? modulePath}) {
    final p = _pdfium ??= () {
      final lib = getPdfium(modulePath: modulePath);
      lib.FPDF_InitLibrary(); // no-op if already initialized
      return lib;
    }();
    final cPath = path.toNativeUtf8();
    try {
      final doc = p.FPDF_LoadDocument(cPath.cast(), nullptr);
      if (doc == nullptr) {
        throw PdfOpenException(switch (p.FPDF_GetLastError()) {
          2 => PdfOpenError.notFound,
          3 => PdfOpenError.format,
          FPDF_ERR_PASSWORD => PdfOpenError.password,
          _ => PdfOpenError.unknown,
        });
      }
      return PdfiumTextReader._(p, doc, p.FPDF_GetPageCount(doc));
    } finally {
      calloc.free(cPath);
    }
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _p.FPDF_CloseDocument(_doc);
  }

  /// [index] is zero-based.
  RawPageText readPage(int index) {
    if (_closed) throw StateError('closed');
    final page = _p.FPDF_LoadPage(_doc, index);
    if (page == nullptr) {
      return const RawPageText(
        text: '',
        textObjects: 0,
        imageObjects: 0,
        realSpaces: 0,
        actualTextSpans: 0,
      );
    }
    final textPage = _p.FPDFText_LoadPage(page);
    final arena = Arena();
    try {
      final c = _Collector(_p, textPage, arena);
      final n = _p.FPDFPage_CountObjects(page);
      for (var i = 0; i < n; i++) {
        c.visit(_p.FPDFPage_GetObject(page, i), const _Mat.identity());
      }
      return RawPageText(
        text: c.assemble(),
        textObjects: c.textObjects,
        imageObjects: c.imageObjects,
        realSpaces: c.realSpaces,
        actualTextSpans: c.spans.length,
      );
    } finally {
      arena.releaseAll();
      if (textPage != nullptr) _p.FPDFText_ClosePage(textPage);
      _p.FPDF_ClosePage(page);
    }
  }
}

/// A piece of text on the page, in content order.
class _Run {
  _Run(
    this.text,
    this.left,
    this.right,
    this.baseline,
    this.size, {
    this.blank = false,
  });
  final String text;

  /// A glyph without Unicode (treated as a word space).
  final bool blank;
  final double left;
  final double right;
  final double baseline;
  final double size;
}

class _Mat {
  const _Mat(this.a, this.b, this.c, this.d, this.e, this.f);
  const _Mat.identity() : this(1, 0, 0, 1, 0, 0);
  final double a, b, c, d, e, f;

  _Mat times(_Mat m) => _Mat(
    a * m.a + b * m.c,
    a * m.b + b * m.d,
    c * m.a + d * m.c,
    c * m.b + d * m.d,
    e * m.a + f * m.c + m.e,
    e * m.b + f * m.d + m.f,
  );

  double x(double px, double py) => a * px + c * py + e;
  double y(double px, double py) => b * px + d * py + f;
  bool get isIdentity =>
      a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0;
}

class _Collector {
  _Collector(this.p, this.textPage, this.arena)
    : _buf = arena<Uint16>(_bufLen),
      _outLen = arena<UnsignedLong>(),
      _size = arena<Float>(),
      _l = arena<Float>(),
      _b = arena<Float>(),
      _r = arena<Float>(),
      _t = arena<Float>(),
      _m = arena<FS_MATRIX>(),
      _key = 'ActualText'.toNativeUtf8(allocator: arena);

  static const _bufLen = 4096;
  final PDFium p;
  final FPDF_TEXTPAGE textPage;
  final Arena arena;
  final Pointer<Uint16> _buf;
  final Pointer<UnsignedLong> _outLen;
  final Pointer<Float> _size, _l, _b, _r, _t;
  final Pointer<FS_MATRIX> _m;
  final Pointer<Utf8> _key;

  final runs = <_Run>[];
  final spans = <int>{};
  int textObjects = 0;
  int imageObjects = 0;
  int realSpaces = 0;

  void visit(FPDF_PAGEOBJECT obj, _Mat parent) {
    switch (p.FPDFPageObj_GetType(obj)) {
      case FPDF_PAGEOBJ_TEXT:
        textObjects++;
        _text(obj, parent);
      case FPDF_PAGEOBJ_IMAGE:
        imageObjects++;
      case FPDF_PAGEOBJ_FORM:
        var m = parent;
        if (p.FPDFPageObj_GetMatrix(obj, _m) == 1) {
          final r = _m.ref;
          m = _Mat(r.a, r.b, r.c, r.d, r.e, r.f).times(parent);
        }
        final n = p.FPDFFormObj_CountObjects(obj);
        for (var i = 0; i < n; i++) {
          visit(p.FPDFFormObj_GetObject(obj, i), m);
        }
    }
  }

  void _text(FPDF_PAGEOBJECT obj, _Mat parent) {
    String? text;
    var spanText = false;
    // Marked content with /ActualText: emit the logical text once per span.
    final marks = p.FPDFPageObj_CountMarks(obj);
    for (var i = 0; i < marks; i++) {
      final mark = p.FPDFPageObj_GetMark(obj, i);
      if (mark == nullptr) continue;
      // Raw bytes: GetParamStringValue would misread the UTF-16 BOM.
      final ok = p.FPDFPageObjMark_GetParamBlobValue(
        mark,
        _key.cast(),
        _buf.cast(),
        _bufLen * 2,
        _outLen,
      );
      if (ok == 1) {
        spanText = true;
        final id = mark.address;
        final len = _outLen.value.clamp(0, _bufLen * 2);
        text = spans.add(id)
            ? decodePdfTextString(
                Uint8List.fromList(_buf.cast<Uint8>().asTypedList(len)),
              )
            : '';
        break;
      }
    }
    if (text == null) {
      final bytes = p.FPDFTextObj_GetText(
        obj,
        textPage,
        _buf.cast(),
        _bufLen * 2,
      );
      text = _utf16(_buf, bytes);
    }
    var blank = false;
    if (text.isEmpty) {
      // Inside an /ActualText span already emitted: nothing to add.
      if (spanText) return;
      // A glyph without Unicode outside any span: in practice the PDF's
      // space glyph (PDFium's text layer sometimes swallows it).
      blank = true;
    }

    var size = 0.0;
    if (p.FPDFTextObj_GetFontSize(obj, _size) == 1) size = _size.value.abs();
    double left = 0, right = 0, baseline = 0;
    if (p.FPDFPageObj_GetBounds(obj, _l, _b, _r, _t) == 1) {
      left = _l.value;
      right = _r.value;
    }
    if (p.FPDFPageObj_GetMatrix(obj, _m) == 1) {
      final r = _m.ref;
      // Effective size: font size scaled by the text matrix.
      size *= math.sqrt(r.c * r.c + r.d * r.d);
      baseline = r.f;
      if (!parent.isIdentity) {
        baseline = parent.y(r.e, r.f);
        final x0 = parent.x(left, 0), x1 = parent.x(right, 0);
        left = math.min(x0, x1);
        right = math.max(x0, x1);
        size *= math.sqrt(parent.c * parent.c + parent.d * parent.d);
      }
    } else {
      baseline = _b.value;
    }
    if (size <= 0) size = 10;
    if (blank) {
      realSpaces++;
      runs.add(_Run(' ', left, right, baseline, size, blank: true));
      return;
    }
    for (final u in text.codeUnits) {
      if (u == 0x20 || u == 0xA0) realSpaces++;
    }
    runs.add(_Run(text, left, right, baseline, size));
  }

  /// Bytes from PDFium are UTF-16LE including a trailing NUL.
  String _utf16(Pointer<Uint16> buf, int byteLen) {
    var units = byteLen ~/ 2;
    if (units > _bufLen) units = _bufLen;
    while (units > 0 && buf[units - 1] == 0) {
      units--;
    }
    if (units <= 0) return '';
    return String.fromCharCodes(buf.asTypedList(units));
  }

  String assemble() {
    if (runs.isEmpty) return '';
    final sb = StringBuffer();
    final inferSpaces = realSpaces == 0;
    _Run? prev;
    var lastChar = 0x0A; // as if at a line start
    void write(String t) {
      if (t.isEmpty) return;
      sb.write(t);
      lastChar = t.codeUnitAt(t.length - 1);
    }

    bool isSpace(int c) => c == 0x20 || c == 0x0A || c == 0x09 || c == 0xA0;
    for (final r in runs) {
      var newLine = false;
      if (prev != null) {
        final tol = math.max(prev.size, r.size) * 0.45;
        newLine =
            (r.baseline - prev.baseline).abs() > tol ||
            r.left < prev.left - math.max(prev.size, r.size) * 2;
        if (newLine) {
          write('\n');
        } else if (inferSpaces &&
            !isSpace(lastChar) &&
            r.left - prev.right > math.max(prev.size, r.size) * 0.22) {
          write(' ');
        }
      }
      if (r.blank) {
        if (!isSpace(lastChar)) write(' ');
      } else {
        write(r.text);
      }
      prev = r;
    }
    return sb.toString();
  }
}
