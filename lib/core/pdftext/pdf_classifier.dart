import 'bangla_text_fixer.dart';

/// What kind of text layer a PDF has.
enum PdfTextKind {
  /// Real, selectable Unicode text (Bangla and/or English).
  goodUnicode,

  /// Text exists but is garbled: old Bijoy/ANSI fonts, private-use glyphs,
  /// replacement characters.
  brokenEncoding,

  /// No text layer: the pages are images.
  scanned,
}

/// Why a PDF got its [PdfTextKind] (shown to the user in plain words).
enum PdfCheckReason {
  cleanBangla,
  cleanEnglish,
  cleanMixed,
  legacyBanglaFont,
  privateUseGlyphs,
  replacementChars,
  noTextLayer,
  mostlyImages,
}

class PdfCheckResult {
  const PdfCheckResult({
    required this.kind,
    required this.reason,
    required this.pagesChecked,
    required this.pagesWithText,
    required this.banglaChars,
    required this.latinLetters,
    required this.suspiciousChars,
    required this.profile,
    required this.sample,
  });

  final PdfTextKind kind;
  final PdfCheckReason reason;
  final int pagesChecked;
  final int pagesWithText;
  final int banglaChars;
  final int latinLetters;
  final int suspiciousChars;

  /// Bangla glyph order detected in the sample (applied during conversion).
  final BanglaOrderProfile profile;

  /// A few cleaned lines from the sample, to show the user.
  final String sample;

  bool get needsOcr => kind != PdfTextKind.goodUnicode;

  double get banglaShare {
    final letters = banglaChars + latinLetters;
    return letters == 0 ? 0 : banglaChars / letters;
  }

  Map<String, Object> toMap() => {
    'kind': kind.index,
    'reason': reason.index,
    'checked': pagesChecked,
    'withText': pagesWithText,
    'bn': banglaChars,
    'latin': latinLetters,
    'sus': suspiciousChars,
    'profile': profile.toMap(),
    'sample': sample,
  };

  static PdfCheckResult fromMap(Map<Object?, Object?> m) => PdfCheckResult(
    kind: PdfTextKind.values[m['kind']! as int],
    reason: PdfCheckReason.values[m['reason']! as int],
    pagesChecked: m['checked']! as int,
    pagesWithText: m['withText']! as int,
    banglaChars: m['bn']! as int,
    latinLetters: m['latin']! as int,
    suspiciousChars: m['sus']! as int,
    profile: BanglaOrderProfile.fromMap(m['profile']! as Map),
    sample: m['sample']! as String,
  );
}

/// A page counts as having text when it has at least this many visible
/// characters (page numbers or a header alone do not count).
const kMinPageChars = 25;

/// Classifies a PDF from the raw text of its first pages.
PdfCheckResult classifyPdfSample(List<String> pageTexts) {
  var bangla = 0, latin = 0, pua = 0, fffd = 0, legacySymbols = 0;
  var latinV = 0, visible = 0, withText = 0;
  final words = <String>[];
  final all = StringBuffer();

  for (final page in pageTexts) {
    var pageVisible = 0;
    for (final r in page.runes) {
      if (r <= 0x20 || r == 0xA0) continue;
      pageVisible++;
      if (r >= 0x0980 && r <= 0x09FF) {
        bangla++;
      } else if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
        latin++;
        if (r == 0x76) latinV++; // 'v' = া in Bijoy
      } else if ((r >= 0xE000 && r <= 0xF8FF) || r >= 0xF0000) {
        pua++;
      } else if (r == 0xFFFD) {
        fffd++;
      } else if (_legacySymbols.contains(r)) {
        legacySymbols++;
      }
    }
    visible += pageVisible;
    if (pageVisible >= kMinPageChars) {
      withText++;
      all.writeln(page);
      words.addAll(
        page.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty),
      );
    }
  }

  final checked = pageTexts.length;
  final text = all.toString();
  final profile = BanglaOrderProfile.detect(text);
  String sample() => _sample(cleanPageText(text, profile: profile));

  PdfCheckResult result(PdfTextKind kind, PdfCheckReason reason) =>
      PdfCheckResult(
        kind: kind,
        reason: reason,
        pagesChecked: checked,
        pagesWithText: withText,
        banglaChars: bangla,
        latinLetters: latin,
        suspiciousChars: pua + fffd,
        profile: profile,
        sample: kind == PdfTextKind.scanned ? '' : sample(),
      );

  // No (or almost no) text: scanned.
  if (withText == 0) {
    return result(PdfTextKind.scanned, PdfCheckReason.noTextLayer);
  }
  if (withText * 2 < checked) {
    return result(PdfTextKind.scanned, PdfCheckReason.mostlyImages);
  }

  // Garbage characters.
  if (pua > visible * 0.05) {
    return result(PdfTextKind.brokenEncoding, PdfCheckReason.privateUseGlyphs);
  }
  if (fffd > visible * 0.02) {
    return result(PdfTextKind.brokenEncoding, PdfCheckReason.replacementChars);
  }

  final letters = bangla + latin;
  final banglaShare = letters == 0 ? 0.0 : bangla / letters;
  if (banglaShare >= 0.3) {
    return result(
      PdfTextKind.goodUnicode,
      banglaShare > 0.9
          ? PdfCheckReason.cleanBangla
          : PdfCheckReason.cleanMixed,
    );
  }

  // Mostly Latin letters: real English, or Bangla in a legacy (Bijoy/ANSI)
  // font that only looks like Latin. Bijoy text has almost no English
  // words, lots of 'v' (= া) and many typographic symbols.
  final stop = words.where(_englishStopwords.contains).length;
  final stopShare = words.isEmpty ? 0.0 : stop / words.length;
  final vShare = latin == 0 ? 0.0 : latinV / latin;
  final symbolShare = visible == 0 ? 0.0 : legacySymbols / visible;
  final looksLegacy =
      stopShare < 0.08 && (vShare > 0.06 || symbolShare > 0.02) && latin > 40;
  if (looksLegacy) {
    return result(PdfTextKind.brokenEncoding, PdfCheckReason.legacyBanglaFont);
  }
  return result(
    PdfTextKind.goodUnicode,
    bangla > 0 ? PdfCheckReason.cleanMixed : PdfCheckReason.cleanEnglish,
  );
}

String _sample(String text) {
  final lines = text
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.length > 3)
      .take(4)
      .toList();
  var s = lines.join('\n');
  if (s.length > 320) s = '${s.substring(0, 320)}…';
  return s;
}

/// Symbols that Bijoy/SutonnyMJ-style fonts use for Bangla letters.
const _legacySymbols = <int>{
  0x2020, 0x2021, 0x2026, 0x201C, 0x201D, 0x2018, 0x2019, 0x2122, //
  0x0152, 0x0153, 0x0160, 0x0161, 0x0178, 0x017D, 0x017E, 0x0192,
  0x02C6, 0x02DC, 0x2030, 0x2039, 0x203A, 0x00A1, 0x00A2, 0x00A3,
  0x00A4, 0x00A5, 0x00A6, 0x00A7, 0x00A8, 0x00AA, 0x00AB, 0x00AF,
  0x00B0, 0x00B1, 0x00B2, 0x00B3, 0x00B4, 0x00B5, 0x00B6, 0x00B7,
  0x00B8, 0x00B9, 0x00BA, 0x00BB, 0x00BC, 0x00BD, 0x00BE, 0x00BF,
  0x00C0, 0x00C3, 0x00C4, 0x00C5, 0x00C6, 0x00C7, 0x00CC, 0x00CD,
  0x00CE, 0x00CF, 0x00D0, 0x00D1, 0x00D2, 0x00D3, 0x00D4, 0x00D5,
  0x00D6, 0x00D7, 0x00D8, 0x00D9, 0x00DA, 0x00DB, 0x00DC, 0x00DD,
  0x00DE, 0x00DF, 0x00ED, 0x00EE, 0x00F0, 0x00F7, 0x00F8, 0x0060,
  0x007C, 0x00AC, 0x2022, 0x2013, 0x2014,
};

const _englishStopwords = <String>{
  'the', 'of', 'and', 'to', 'in', 'is', 'a', 'that', 'for', 'it', //
  'as', 'was', 'with', 'be', 'by', 'on', 'not', 'he', 'this', 'are',
  'or', 'his', 'from', 'at', 'which', 'but', 'have', 'an', 'they',
  'you', 'were', 'her', 'she', 'there', 'been', 'their', 'we', 'one',
  'all', 'would', 'will', 'can', 'if', 'has', 'more', 'when', 'so',
  'what', 'no', 'up', 'out', 'into', 'than', 'them', 'only', 'other',
  'its', 'also', 'these', 'two', 'may', 'then', 'do', 'any', 'like',
  'our', 'over', 'such', 'how', 'should', 'each', 'i', 'my',
  'your', 'who', 'about', 'after', 'first', 'new', 'some', 'time',
};
