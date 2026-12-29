import 'package:unorm_dart/unorm_dart.dart' as unorm;

/// How Bangla is stored in a particular PDF. Some producers write glyphs in
/// visual order without /ActualText: pre-base vowel signs (ি ে ৈ) come
/// BEFORE their consonant, and reph (র্) AFTER the cluster it sits on.
class BanglaOrderProfile {
  const BanglaOrderProfile({
    this.preBaseVisual = false,
    this.rephVisual = false,
  });

  final bool preBaseVisual;
  final bool rephVisual;

  static const logical = BanglaOrderProfile();

  bool get isLogical => !preBaseVisual && !rephVisual;

  Map<String, Object> toMap() => {'pre': preBaseVisual, 'reph': rephVisual};

  static BanglaOrderProfile fromMap(Map<Object?, Object?> m) =>
      BanglaOrderProfile(
        preBaseVisual: m['pre'] == true,
        rephVisual: m['reph'] == true,
      );

  /// Looks for evidence of visual order. In correct (logical) Bangla a
  /// pre-base vowel sign always follows a consonant and reph is always
  /// followed by a consonant, so these patterns never occur in clean text.
  static BanglaOrderProfile detect(String text) {
    var preTotal = 0, preMisplaced = 0;
    var rephTotal = 0, rephDangling = 0;
    final cu = text.runes.toList();
    for (var i = 0; i < cu.length; i++) {
      final c = cu[i];
      if (_isPreBase(c)) {
        preTotal++;
        final prev = i > 0 ? cu[i - 1] : 0x20;
        if (!_isConsonant(prev) && prev != _nukta) preMisplaced++;
      } else if (c == _ra && i + 1 < cu.length && cu[i + 1] == _virama) {
        rephTotal++;
        final next = i + 2 < cu.length ? cu[i + 2] : 0x20;
        if (!_isConsonant(next) && next != _zwj && next != _zwnj) {
          rephDangling++;
        }
      }
    }
    return BanglaOrderProfile(
      preBaseVisual: preTotal >= 8 && preMisplaced / preTotal > 0.15,
      rephVisual: rephTotal >= 4 && rephDangling / rephTotal > 0.3,
    );
  }
}

const _virama = 0x09CD;
const _nukta = 0x09BC;
const _ra = 0x09B0;
const _zwj = 0x200D;
const _zwnj = 0x200C;

bool _isConsonant(int c) =>
    (c >= 0x0995 && c <= 0x09B9) ||
    c == 0x09CE ||
    c == 0x09DC ||
    c == 0x09DD ||
    c == 0x09DF;

bool _isPreBase(int c) => c == 0x09BF || c == 0x09C7 || c == 0x09C8;

/// Signs that attach to the preceding letter: a space before them is
/// always an extraction artefact. (Pre-base signs are excluded: in visual
/// order they legitimately follow a space.)
bool _isPostMark(int c) =>
    (c >= 0x0981 && c <= 0x0983) ||
    c == _nukta ||
    c == 0x09BE ||
    (c >= 0x09C0 && c <= 0x09C4) ||
    c == 0x09CB ||
    c == 0x09CC ||
    c == _virama ||
    c == 0x09D7 ||
    c == 0x09E2 ||
    c == 0x09E3;

/// Cleans text extracted from one PDF page:
/// * removes control characters, U+FFFD, private-use glyphs, soft hyphens
///   and zero-width spaces (ZWJ/ZWNJ are kept: they matter in Bangla);
/// * removes spaces wrongly placed before Bangla vowel signs and marks,
///   before দাঁড়ি (। ॥) and inside split conjuncts ("স্ ব");
/// * restores logical order for visual-order PDFs ([profile]);
/// * normalizes to Unicode NFC (e.g. ে + া → ো);
/// * tidies spaces and blank lines.
String cleanPageText(
  String input, {
  BanglaOrderProfile profile = BanglaOrderProfile.logical,
}) {
  // 1. Characters.
  final sb = StringBuffer();
  final normalizedBreaks = input
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  for (final r in normalizedBreaks.runes) {
    if (r == 0x09 || r == 0xA0 || r == 0x2007 || r == 0x202F) {
      sb.writeCharCode(0x20);
    } else if (r < 0x20 && r != 0x0A) {
      continue;
    } else if (r == 0xFFFD ||
        r == 0x00AD ||
        r == 0x200B ||
        r == 0xFEFF ||
        (r >= 0x7F && r <= 0x9F) ||
        (r >= 0xE000 && r <= 0xF8FF) ||
        r >= 0xF0000) {
      continue;
    } else {
      sb.writeCharCode(r);
    }
  }
  var cps = sb.toString().runes.toList();

  // 2. Visual -> logical order (first: a dangling visual reph before a
  //    space must not be mistaken for a split conjunct).
  if (profile.preBaseVisual) cps = _reorderPreBase(cps);
  if (profile.rephVisual) cps = _reorderReph(cps);

  // 3. Spaces before attached marks, danda, and inside split conjuncts.
  cps = _dropSpacesBeforeMarks(cps);

  // 4. NFC.
  var text = unorm.nfc(String.fromCharCodes(cps));

  // 5. Tidy whitespace.
  text = text
      .split('\n')
      .map((l) => l.replaceAll(RegExp(r' {2,}'), ' ').trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  return text;
}

List<int> _dropSpacesBeforeMarks(List<int> cps) {
  final out = <int>[];
  for (var i = 0; i < cps.length; i++) {
    final c = cps[i];
    if (c == 0x20) {
      var j = i;
      while (j < cps.length && cps[j] == 0x20) {
        j++;
      }
      final next = j < cps.length ? cps[j] : 0;
      final beforeMark = _isPostMark(next) || next == 0x0964 || next == 0x0965;
      // "স্ ব" -> "স্ব": a split conjunct (a word-final hasanta is written
      // with ZWNJ in modern Bangla, which is kept).
      final splitConjunct =
          out.isNotEmpty &&
          out.last == _virama &&
          out.length >= 2 &&
          _isConsonant(out[out.length - 2]) &&
          _isConsonant(next);
      if (j < cps.length &&
          out.isNotEmpty &&
          out.last != 0x0A &&
          (beforeMark || splitConjunct) &&
          _isBanglaLetterOrMark(out.last)) {
        i = j - 1; // skip the spaces
        continue;
      }
    }
    out.add(c);
  }
  return out;
}

bool _isBanglaLetterOrMark(int c) => c >= 0x0980 && c <= 0x09FF;

/// Length of the consonant cluster starting at [i] (0 if none):
/// C (nukta)? ((ZWJ|ZWNJ)? virama (ZWJ)? C (nukta)?)*
int _clusterLength(List<int> cps, int i) {
  if (i >= cps.length || !_isConsonant(cps[i])) return 0;
  var j = i + 1;
  if (j < cps.length && cps[j] == _nukta) j++;
  while (true) {
    var k = j;
    if (k < cps.length && (cps[k] == _zwj || cps[k] == _zwnj)) k++;
    if (k < cps.length && cps[k] == _virama) {
      k++;
      if (k < cps.length && cps[k] == _zwj) k++;
      if (k < cps.length && _isConsonant(cps[k])) {
        k++;
        if (k < cps.length && cps[k] == _nukta) k++;
        j = k;
        continue;
      }
    }
    break;
  }
  return j - i;
}

/// "ি" + cluster  ->  cluster + "ি"   (and ে … া -> ো, ে … ৗ -> ৌ via NFC)
List<int> _reorderPreBase(List<int> cps) {
  final out = <int>[];
  var i = 0;
  while (i < cps.length) {
    final c = cps[i];
    if (_isPreBase(c)) {
      final len = _clusterLength(cps, i + 1);
      if (len > 0) {
        out.addAll(cps.sublist(i + 1, i + 1 + len));
        out.add(c);
        i += 1 + len;
        continue;
      }
    }
    out.add(c);
    i++;
  }
  return out;
}

/// Visual-order documents only:
/// cluster (+ vowel signs) + "র্"  ->  "র্" + cluster (+ vowel signs)
List<int> _reorderReph(List<int> cps) {
  final out = <int>[];
  var i = 0;
  while (i < cps.length) {
    // Find a cluster followed by dependent signs and then a dangling র্.
    final len = _clusterLength(cps, i);
    if (len > 0) {
      var j = i + len;
      while (j < cps.length &&
          (_isPostMark(cps[j]) || _isPreBase(cps[j])) &&
          cps[j] != _virama) {
        j++;
      }
      // In a visual-order document every র্ that follows a cluster is the
      // reph drawn on it (even when the next consonant follows directly).
      final hasReph =
          j + 1 < cps.length &&
          cps[j] == _ra &&
          cps[j + 1] == _virama &&
          (j + 2 >= cps.length || cps[j + 2] != _zwj);
      if (hasReph) {
        out
          ..add(_ra)
          ..add(_virama)
          ..addAll(cps.sublist(i, j));
        i = j + 2;
        continue;
      }
      out.addAll(cps.sublist(i, i + len));
      i += len;
      continue;
    }
    out.add(cps[i]);
    i++;
  }
  return out;
}
