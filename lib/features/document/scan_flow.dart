import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cropper/document_cropper.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/widgets/busy.dart';
import '../camera/camera_screen.dart';
import '../results/results_screen.dart';
import 'scan_document.dart';

/// Entry points that start a new scan.
class ScanFlow {
  ScanFlow._();

  static Future<ScanDocument> _newDocument(BuildContext context) async {
    final autoCrop = context.readSettings.autoCrop;
    final doc = await ScanDocument.create();
    doc.cropper = autoCrop ? CropperKind.edges : CropperKind.none;
    return doc;
  }

  /// Opens the camera for a new scan (or book scan).
  static Future<void> camera(BuildContext context, {bool book = false}) async {
    final doc = await _newDocument(context);
    if (!context.mounted) {
      doc.close();
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => CameraScreen(doc: doc, book: book),
      ),
    );
  }

  /// Image to PDF: pick photos from the gallery (or use [paths]) and open
  /// the results screen while they are processed.
  static Future<void> images(
    BuildContext context, {
    List<String>? paths,
  }) async {
    final s = context.s;
    var files = paths;
    if (files == null) {
      try {
        final picked = await ImagePicker().pickMultiImage(
          maxWidth: 4000,
          maxHeight: 4000,
          imageQuality: 95,
        );
        files = [for (final f in picked) f.path];
      } on PlatformException catch (e) {
        if (context.mounted) {
          showSnack(context, '${s.somethingWrong}: ${e.message ?? e.code}');
        }
        return;
      }
    }
    if (files.isEmpty || !context.mounted) return;
    final doc = await _newDocument(context);
    if (!context.mounted) {
      doc.close();
      return;
    }
    final limit = context.readSettings.pageLimit;
    for (final f in files.take(limit)) {
      doc.addCapture(f);
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => ResultsScreen(doc: doc)),
    );
  }
}
