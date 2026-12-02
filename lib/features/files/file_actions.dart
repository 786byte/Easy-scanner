import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../../core/widgets/busy.dart';

/// UI wrappers around [FileStore] that report problems to the user.
class FileActions {
  FileActions._();

  static Future<void> open(BuildContext context, File file) async {
    final s = context.s;
    try {
      final ok = await FileStore.open(file);
      if (!ok && context.mounted) showSnack(context, s.noViewerApp);
    } catch (_) {
      if (context.mounted) showSnack(context, s.noViewerApp);
    }
  }

  static Future<void> share(BuildContext context, File file) async {
    try {
      await FileStore.share(file);
    } catch (_) {
      if (context.mounted) showSnack(context, context.s.somethingWrong);
    }
  }

  static Future<void> saveToDevice(BuildContext context, File file) async {
    final s = context.s;
    try {
      final saved = await FileStore.saveToDevice(file);
      if (saved && context.mounted) showSnack(context, s.savedToDevice);
    } catch (_) {
      if (context.mounted) showSnack(context, s.saveFailed);
    }
  }

  /// Returns the renamed file, or null if cancelled / failed.
  static Future<File?> rename(BuildContext context, File file) async {
    final s = context.s;
    final current = FileStore.fileName(file.path)
        .replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.rename),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: s.fileName,
            suffixText: '.pdf',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text(s.save),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim().isEmpty) return null;
    try {
      return await FileStore.rename(file, name);
    } catch (_) {
      if (context.mounted) showSnack(context, s.somethingWrong);
      return null;
    }
  }

  /// Returns true when the file was deleted.
  static Future<bool> delete(BuildContext context, File file) async {
    final s = context.s;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.deleteFileTitle),
        content: Text(s.deleteFileMsg(FileStore.fileName(file.path))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await file.delete();
      return true;
    } catch (_) {
      if (context.mounted) showSnack(context, s.somethingWrong);
      return false;
    }
  }
}
