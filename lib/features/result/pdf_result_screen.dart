import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import '../files/file_actions.dart';

/// Shown after a PDF is created: open, share or export it.
class PdfResultScreen extends StatelessWidget {
  const PdfResultScreen({
    super.key,
    required this.file,
    required this.pageCount,
  });

  final File file;
  final int pageCount;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    final size = file.existsSync() ? file.lengthSync() : 0;
    return Scaffold(
      appBar: AppBar(title: Text(s.pdfReady)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 12),
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundColor: scheme.primaryContainer,
                child: Icon(
                  Icons.check_rounded,
                  size: 52,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              FileStore.fileName(file.path),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              '${s.pagesLabel(pageCount)} · ${FileStore.formatBytes(size)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 32),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => FileActions.saveToDevice(context, file),
              icon: const Icon(Icons.save_alt),
              label: Text(s.saveToDevice),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => FileActions.share(context, file),
              icon: const Icon(Icons.share),
              label: Text(s.share),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => FileActions.open(context, file),
              icon: const Icon(Icons.open_in_new),
              label: Text(s.open),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(s.backToHome),
            ),
          ],
        ),
      ),
    );
  }
}
