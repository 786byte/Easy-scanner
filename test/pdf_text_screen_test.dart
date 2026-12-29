import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scankit/core/settings/settings_controller.dart';
import 'package:scankit/features/pdf_text/output_target.dart';
import 'package:scankit/features/pdf_text/pdf_text_controller.dart';
import 'package:scankit/features/pdf_text/pdf_text_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:unorm_dart/unorm_dart.dart' as unorm;

const fx = 'test/fixtures/pdf';

/// Fake platform: folders are local directories, background calls logged.
class FakePlatform extends PdfTextPlatform {
  FakePlatform(this.root);
  final Directory root;
  final calls = <String>[];
  Map<String, Object?>? folderToPick = {'kind': 'tree', 'label': 'Picked'};
  String? lastInitialUri;
  void Function()? onCancel;

  @override
  Future<LocatedSink> createSink(
    OutputTarget target,
    String name,
    String mime,
  ) {
    final label = switch (target) {
      SharedFolderTarget(:final label) => label,
      LocalFolderTarget(:final label) => label,
      AskFolderTarget() => throw StateError('ask'),
    };
    return LocalTextSink.create(Directory('${root.path}/$label'), name);
  }

  @override
  Future<Map<String, Object?>?> pickFolder(String? initialUri) async {
    lastInitialUri = initialUri;
    calls.add('pickFolder');
    return folderToPick;
  }

  @override
  Future<bool> startBackground(
    String title,
    String text,
    String cancel,
    void Function() onCancel,
  ) async {
    calls.add('start');
    this.onCancel = onCancel;
    return true;
  }

  @override
  Future<void> updateBackground(
    String title,
    String text,
    int p,
    int max,
  ) async {
    calls.add('update $p/$max');
  }

  @override
  Future<void> stopBackground({String? title, String? text}) async {
    calls.add('stop ${title ?? ''}');
  }

  @override
  Future<void> deleteCacheCopy(String path) async => calls.add('delete');
}

void main() {
  late Directory root;
  late FakePlatform platform;
  late PdfTextController c;

  setUp(() {
    root = Directory.systemTemp.createTempSync('pdftext_ui');
    platform = FakePlatform(root);
    c = PdfTextController(platform: platform);
  });
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Future<void> wait(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump(const Duration(milliseconds: 30));
    }
    expect(done(), isTrue, reason: 'timed out');
  }

  Future<void> pump(WidgetTester t, PdfTextSource src) async {
    SharedPreferences.setMockInitialValues({});
    final settings = await t.runAsync(SettingsController.load);
    t.view.physicalSize = const Size(420, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      SettingsScope(
        controller: settings!,
        child: MaterialApp(home: PdfTextScreen(controller: c)),
      ),
    );
    await t.runAsync(() => c.load(src));
    await t.pump();
  }

  PdfTextSource src(String name, {Map<String, Object?>? folder, String? uri}) =>
      PdfTextSource(
        path: '$fx/$name.pdf',
        name: '$name.pdf',
        size: File('$fx/$name.pdf').lengthSync(),
        uri: uri,
        defaultFolder: folder,
      );

  testWidgets('clean PDF: converts all pages into .md and .txt', (t) async {
    await pump(
      t,
      src(
        'bangla_unicode',
        folder: {'kind': 'mediastore', 'label': 'Download/Books'},
      ),
    );
    expect(find.text('Text is clean. Converting directly.'), findsOneWidget);
    expect(find.textContaining('আমি বাংলায় গান গাই।'), findsOneWidget);
    expect(find.text('Same folder as the PDF'), findsOneWidget);
    expect(find.text('Download/Books'), findsOneWidget);
    expect(find.text('All (7)'), findsOneWidget);

    await t.tap(find.text('Convert'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    await t.pump();
    expect(find.text('Saved 7 pages'), findsOneWidget);
    expect(find.text('Open .md'), findsOneWidget);

    final md = File('${root.path}/Download/Books/bangla_unicode.md')
        .readAsStringSync();
    expect('## Page '.allMatches(md).length, 7);
    final txt = File('${root.path}/Download/Books/bangla_unicode.txt')
        .readAsStringSync();
    expect(txt, contains('আমি বাংলায় গান গাই।'));
    expect(txt, unorm.nfc(txt));
    expect(platform.calls.first, 'start');
    expect(platform.calls.where((x) => x.startsWith('update')), isNotEmpty);
    expect(platform.calls.last, 'stop Done');
  });

  testWidgets('page range: validation and partial conversion', (t) async {
    await pump(
      t,
      src('bangla_unicode', folder: {'kind': 'mediastore', 'label': 'Out'}),
    );
    await t.tap(find.text('From – to'));
    await t.pump();
    await t.enterText(find.widgetWithText(TextField, 'From'), '5');
    await t.enterText(find.widgetWithText(TextField, 'To'), '2');
    await t.pump();
    expect(find.text('Enter pages from 1 to 7'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Convert'))
          .onPressed,
      isNull,
    );
    await t.enterText(find.widgetWithText(TextField, 'From'), '2');
    await t.enterText(find.widgetWithText(TextField, 'To'), '3');
    await t.pump();
    expect(find.text('Enter pages from 1 to 7'), findsNothing);
    await t.tap(find.text('Convert'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    await t.pump();
    expect(find.text('Saved 2 pages'), findsOneWidget);
    final md = File('${root.path}/Out/bangla_unicode.md').readAsStringSync();
    expect(md, contains('## Page 2'));
    expect(md, contains('## Page 3'));
    expect(md, isNot(contains('## Page 4')));
  });

  testWidgets('Bijoy PDF: needs OCR, no convert button', (t) async {
    await pump(t, src('bijoy_legacy'));
    expect(find.text('This PDF needs OCR'), findsOneWidget);
    expect(find.textContaining('old Bangla font'), findsOneWidget);
    expect(find.text('Convert'), findsNothing);
    // Step 2: OCR setup opens, offering the one-time model download.
    await t.tap(find.text('Continue with OCR'));
    await wait(t, () => c.stage == PdfTextStage.ocrSetup);
    await t.pump();
    expect(find.text('OCR models (one-time download)'), findsOneWidget);
    expect(find.text('Download 25.2 MB'), findsOneWidget);
  });

  testWidgets('scanned PDF: needs OCR', (t) async {
    await pump(t, src('scanned'));
    expect(find.text('This PDF needs OCR'), findsOneWidget);
    expect(find.textContaining('pictures (scanned)'), findsOneWidget);
  });

  testWidgets('damaged file shows a clear message', (t) async {
    final bad = File('${root.path}/bad.pdf')..writeAsStringSync('nope');
    await pump(t, PdfTextSource(path: bad.path, name: 'bad.pdf', size: 4));
    expect(
      find.text('This file is not a valid PDF or is damaged.'),
      findsOneWidget,
    );
  });

  testWidgets('PDF folder without access: asks once at its location', (
    t,
  ) async {
    await pump(t, src('english', uri: 'content://x/english.pdf'));
    expect(
      find.text('Android will ask you once to allow this folder.'),
      findsOneWidget,
    );
    // User cancels the system folder prompt: nothing is converted.
    platform.folderToPick = null;
    await t.tap(find.text('Convert'));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
    expect(platform.lastInitialUri, 'content://x/english.pdf');
    expect(c.stage, PdfTextStage.checked);
    // Allowed the second time.
    platform.folderToPick = {'kind': 'tree', 'label': 'Docs'};
    await t.tap(find.text('Convert'));
    await wait(t, () => c.stage == PdfTextStage.finished);
    expect(File('${root.path}/Docs/english.txt').existsSync(), isTrue);
  });

  testWidgets('cancel from the notification keeps finished pages', (t) async {
    await pump(
      t,
      src('bangla_unicode', folder: {'kind': 'mediastore', 'label': 'C'}),
    );
    await t.tap(find.text('Convert'));
    await wait(t, () => (c.progress?.done ?? 0) >= 1);
    platform.onCancel!();
    await wait(t, () => c.stage == PdfTextStage.finished);
    await t.pump();
    expect(find.textContaining('Stopped. Pages 1–'), findsOneWidget);
    expect(c.result!.pagesWritten, lessThan(7));
  });

  testWidgets('choosing another PDF closes the old one', (t) async {
    await pump(
      t,
      PdfTextSource(
        path: '$fx/english.pdf',
        name: 'english.pdf',
        size: 1,
        isCacheCopy: true,
      ),
    );
    await t.tap(find.text('Change').first);
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
    expect(c.stage, PdfTextStage.pick);
    expect(platform.calls, contains('delete'));
    expect(find.text('Choose PDF from phone'), findsOneWidget);
  });
}
