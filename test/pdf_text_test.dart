import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:scankit/core/pdftext/bangla_text_fixer.dart';
import 'package:scankit/core/pdftext/pdf_classifier.dart';
import 'package:scankit/core/pdftext/pdf_text_worker.dart';
import 'package:scankit/core/pdftext/pdfium_text_reader.dart';
import 'package:scankit/core/pdftext/text_conversion.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

const fx = 'test/fixtures/pdf';

List<String> sourceBlocks() =>
    File('$fx/bangla_unicode_source.txt')
        .readAsStringSync()
        .trim()
        .split('\n===\n');

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('pdftext'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  group('PDFium reader (real PDFs)', () {
    test('Bangla Unicode PDF: exact text, conjuncts and spaces intact', () {
      final r = PdfiumTextReader.open('$fx/bangla_unicode.pdf');
      addTearDown(r.close);
      expect(r.pageCount, 7);
      final blocks = sourceBlocks();
      for (var i = 0; i < 4; i++) {
        final got = cleanPageText(r.readPage(i).text);
        final want = unorm.nfc(blocks[i % blocks.length].trim());
        expect(got, want, reason: 'page ${i + 1}');
      }
    });

    test('scanned PDF has images and no text', () {
      final r = PdfiumTextReader.open('$fx/scanned.pdf');
      addTearDown(r.close);
      final p = r.readPage(0);
      expect(p.text.trim(), isEmpty);
      expect(p.imageObjects, greaterThan(0));
    });

    test('missing and corrupt files give clear errors', () {
      expect(
        () => PdfiumTextReader.open('${tmp.path}/nope.pdf'),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.error,
            'error',
            PdfOpenError.notFound,
          ),
        ),
      );
      final bad = File('${tmp.path}/bad.pdf')..writeAsStringSync('not a pdf');
      expect(
        () => PdfiumTextReader.open(bad.path),
        throwsA(
          isA<PdfOpenException>().having(
            (e) => e.error,
            'error',
            PdfOpenError.format,
          ),
        ),
      );
    });
  });

  group('classifier', () {
    PdfCheckResult classify(String name) {
      final r = PdfiumTextReader.open('$fx/$name.pdf');
      try {
        final n = r.pageCount < 5 ? r.pageCount : 5;
        return classifyPdfSample([
          for (var i = 0; i < n; i++) r.readPage(i).text,
        ]);
      } finally {
        r.close();
      }
    }

    test('clean Bangla + English', () {
      final c = classify('bangla_unicode');
      expect(c.kind, PdfTextKind.goodUnicode);
      expect(c.pagesChecked, 5);
      expect(c.banglaShare, greaterThan(0.8));
      expect(c.profile.isLogical, isTrue);
      expect(c.sample, startsWith('আমি বাংলায় গান গাই।'));
    });

    test('Bijoy / ANSI legacy font is broken encoding', () {
      final c = classify('bijoy_legacy');
      expect(c.kind, PdfTextKind.brokenEncoding);
      expect(c.reason, PdfCheckReason.legacyBanglaFont);
      expect(c.needsOcr, isTrue);
    });

    test('image-only PDF is scanned', () {
      final c = classify('scanned');
      expect(c.kind, PdfTextKind.scanned);
      expect(c.reason, PdfCheckReason.noTextLayer);
    });

    test('plain English is clean', () {
      final c = classify('english');
      expect(c.kind, PdfTextKind.goodUnicode);
      expect(c.reason, PdfCheckReason.cleanEnglish);
    });

    test('private-use glyphs and U+FFFD mean broken text', () {
      final pua = String.fromCharCodes(List.filled(200, 0xE012));
      expect(classifyPdfSample([pua]).reason, PdfCheckReason.privateUseGlyphs);
      final bad = 'abc \uFFFD\uFFFD\uFFFD ' * 40;
      expect(classifyPdfSample([bad]).reason, PdfCheckReason.replacementChars);
    });

    test('mostly blank pages count as scanned', () {
      final text = 'আমি বাংলায় গান গাই। বাংলাদেশ আমার মাতৃভূমি।';
      final c = classifyPdfSample([text, '12', '', '13', '']);
      expect(c.kind, PdfTextKind.scanned);
      expect(c.reason, PdfCheckReason.mostlyImages);
    });
  });

  group('Bangla fixer', () {
    test('NFC: ো and ৌ composed, য় ড় ঢ় per Unicode NFC', () {
      expect(cleanPageText('ক\u09C7\u09BE'), 'ক\u09CB');
      expect(cleanPageText('ক\u09C7\u09D7'), 'ক\u09CC');
      expect(cleanPageText('\u09DF'), '\u09AF\u09BC');
      expect(cleanPageText('ক্ষ'), 'ক্ষ');
    });

    test('removes spaces before vowel signs, marks and দাঁড়ি', () {
      expect(cleanPageText('বা ং'), 'বাং');
      // A space before a consonant may be a real word gap: kept.
      expect(cleanPageText('বাং লা'), 'বাং লা');
      expect(cleanPageText('ক া ।'), 'কা।');
      expect(cleanPageText('স্ ব া'), 'স্বা');
      expect(cleanPageText('জ্ জ্ ব'), 'জ্জ্ব');
      // A space before a pre-base sign may be a real word gap: kept.
      expect(cleanPageText('আমি বিদ্যা'), 'আমি বিদ্যা');
      // Newlines are never removed.
      expect(cleanPageText('আমি\nা'), 'আমি\nা');
    });

    test('removes junk, keeps ZWJ/ZWNJ', () {
      expect(
        cleanPageText('ab\uFFFD\uE001\u00AD\u200Bc র\u200D্য ক্\u200Cষ'),
        'abc র\u200D্য ক্\u200Cষ',
      );
      expect(cleanPageText('a\r\nb\rc\n\n\n\nd   e '), 'a\nb\nc\n\nd e');
    });

    test('visual-order pre-base vowels are reordered when detected', () {
      const visual = 'িশক্ষা েদশ ৈবশাখ েকা েকৗতূহল িক্ষপ্র';
      final profile = BanglaOrderProfile.detect('$visual ' * 3);
      expect(profile.preBaseVisual, isTrue);
      expect(
        cleanPageText(visual, profile: profile),
        unorm.nfc('শিক্ষা দেশ বৈশাখ কো কৌতূহল ক্ষিপ্র'),
      );
      // Logical text is never touched.
      const logical = 'শিক্ষা দেশ বৈশাখ কৌতূহল';
      expect(BanglaOrderProfile.detect('$logical ' * 5).isLogical, isTrue);
    });

    test('visual-order reph is moved before its cluster when detected', () {
      const visual = 'কমর্ ধমর্ সূযর্ পযর্টন আদ্রর্';
      final profile = BanglaOrderProfile.detect('$visual ' * 2);
      expect(profile.rephVisual, isTrue);
      expect(
        cleanPageText(visual, profile: profile),
        'কর্ম ধর্ম সূর্য পর্যটন আর্দ্র',
      );
      expect(
        BanglaOrderProfile.detect('কর্ম ধর্ম সূর্য ' * 5).rephVisual,
        isFalse,
      );
    });
  });

  group('worker + conversion', () {
    test('worker isolate: open, check, read', () async {
      final w = await PdfTextWorker.open('$fx/bangla_unicode.pdf');
      addTearDown(w.close);
      expect(w.pageCount, 7);
      final c = await w.check();
      expect(c.kind, PdfTextKind.goodUnicode);
      final p = await w.read(1);
      expect(p.text, startsWith('আমি বাংলায়'));
      expect(p.pageNumber, 1);
    });

    test('worker reports password/format errors', () async {
      final bad = File('${tmp.path}/bad.pdf')
        ..writeAsStringSync('%PDF-1.4 junk');
      await expectLater(
        PdfTextWorker.open(bad.path),
        throwsA(isA<PdfTextOpenError>()),
      );
    });

    test('converts a page range to .md and .txt, page by page', () async {
      final w = await PdfTextWorker.open('$fx/bangla_unicode.pdf');
      addTearDown(w.close);
      final md = await FileTextSink.create(tmp, 'book.md');
      final txt = await FileTextSink.create(tmp, 'book.txt');
      final job = PdfToTextJob(
        source: w,
        title: 'book',
        sourceName: 'book.pdf',
        from: 2,
        to: 4,
        md: md,
        txt: txt,
      );
      final seen = <int>[];
      job.progress.listen((p) => seen.add(p.page));
      final r = await job.run();
      expect(r.ok, isTrue);
      expect(r.pagesWritten, 3);
      expect(seen, [2, 3, 4]);
      final mdText = File('${tmp.path}/book.md').readAsStringSync();
      expect(mdText, startsWith('# book\n'));
      expect('## Page '.allMatches(mdText).length, 3);
      expect(mdText, contains('## Page 2'));
      expect(mdText, contains('\n---\n\n## Page 3'));
      expect(mdText, isNot(contains('## Page 1\n')));
      final txtText = File('${tmp.path}/book.txt').readAsStringSync();
      expect(txtText, isNot(contains('Page')));
      expect(txtText, contains(unorm.nfc(sourceBlocks()[1].split('\n').first)));
      expect(txtText, unorm.nfc(txtText));
      // A second run does not overwrite: "book (2).md".
      final md2 = await FileTextSink.create(tmp, 'book.md');
      expect(md2.displayName, 'book (2).md');
      await md2.close();
    });

    test('cancel keeps the pages already written', () async {
      final w = await PdfTextWorker.open('$fx/bangla_unicode.pdf');
      addTearDown(w.close);
      final job = PdfToTextJob(
        source: w,
        title: 't',
        sourceName: 't.pdf',
        from: 1,
        to: 7,
        md: await FileTextSink.create(tmp, 't.md'),
        txt: await FileTextSink.create(tmp, 't.txt'),
      );
      job.progress.listen((p) {
        if (p.done == 2) job.cancel();
      });
      final r = await job.run();
      expect(r.cancelled, isTrue);
      expect(r.pagesWritten, 2);
      expect(r.lastWritten, 2);
      final md = File('${tmp.path}/t.md').readAsStringSync();
      expect('## Page '.allMatches(md).length, 2);
    });

    test('empty pages are reported and marked in Markdown', () async {
      final w = await PdfTextWorker.open('$fx/scanned.pdf');
      addTearDown(w.close);
      final job = PdfToTextJob(
        source: w,
        title: 's',
        sourceName: 's.pdf',
        from: 1,
        to: 3,
        md: await FileTextSink.create(tmp, 's.md'),
        txt: await FileTextSink.create(tmp, 's.txt'),
      );
      final r = await job.run();
      expect(r.emptyPages, [1, 2, 3]);
      expect(
        File('${tmp.path}/s.md').readAsStringSync(),
        contains('No text on this page'),
      );
    });

    test('big book: 350 pages stream through with flat memory', () async {
      final doc = pw.Document();
      for (var i = 1; i <= 350; i++) {
        doc.addPage(
          pw.Page(
            pageFormat: PdfPageFormat.a5,
            build: (_) => pw.Column(
              children: [
                pw.Text('Chapter $i'),
                for (var l = 0; l < 20; l++)
                  pw.Text('Line $l of page $i: the quick brown fox jumps.'),
              ],
            ),
          ),
        );
      }
      final pdf = File('${tmp.path}/big.pdf')
        ..writeAsBytesSync(await doc.save());
      final w = await PdfTextWorker.open(pdf.path);
      addTearDown(w.close);
      expect(w.pageCount, 350);
      final job = PdfToTextJob(
        source: w,
        title: 'big',
        sourceName: 'big.pdf',
        from: 1,
        to: 350,
        md: await FileTextSink.create(tmp, 'big.md'),
        txt: await FileTextSink.create(tmp, 'big.txt'),
      );
      final rss = <int>[];
      job.progress.listen((p) {
        if (p.done % 50 == 0) rss.add(ProcessInfo.currentRss);
      });
      final r = await job.run();
      expect(r.ok, isTrue);
      expect(r.pagesWritten, 350);
      final md = File('${tmp.path}/big.md').readAsStringSync();
      expect('## Page '.allMatches(md).length, 350);
      expect(md, contains('Line 19 of page 350'));
      // Memory does not grow with the number of pages.
      expect(rss.last - rss.first, lessThan(60 * 1024 * 1024));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('Markdown escaping keeps book text literal', () {
      expect(escapeMarkdownLine('# not a heading'), r'\# not a heading');
      expect(escapeMarkdownLine('> quote'), r'\> quote');
      expect(escapeMarkdownLine('---'), r'\---');
      expect(escapeMarkdownLine('a < b'), 'a &lt; b');
      expect(escapeMarkdownLine('সাধারণ লাইন'), 'সাধারণ লাইন');
    });
  });
}
