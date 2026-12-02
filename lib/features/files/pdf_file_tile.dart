import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import 'file_actions.dart';

enum _Action { open, share, save, rename, delete }

/// A PDF in the library with open / share / save / rename / delete.
class PdfFileTile extends StatelessWidget {
  const PdfFileTile({super.key, required this.file, required this.onChanged});

  final File file;

  /// Called after rename or delete so the list can refresh.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final scheme = Theme.of(context).colorScheme;
    String subtitle = '';
    try {
      final stat = file.statSync();
      subtitle =
          '${FileStore.formatBytes(stat.size)} · ${FileStore.formatDate(stat.modified)}';
    } catch (_) {}
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: CircleAvatar(
        backgroundColor: scheme.errorContainer,
        child: Icon(Icons.picture_as_pdf, color: scheme.onErrorContainer),
      ),
      title: Text(
        FileStore.fileName(file.path),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(subtitle),
      onTap: () => FileActions.open(context, file),
      trailing: PopupMenuButton<_Action>(
        onSelected: (a) async {
          switch (a) {
            case _Action.open:
              await FileActions.open(context, file);
            case _Action.share:
              await FileActions.share(context, file);
            case _Action.save:
              await FileActions.saveToDevice(context, file);
            case _Action.rename:
              if (await FileActions.rename(context, file) != null) onChanged();
            case _Action.delete:
              if (await FileActions.delete(context, file)) onChanged();
          }
        },
        itemBuilder: (_) => [
          _item(_Action.open, Icons.open_in_new, s.open),
          _item(_Action.share, Icons.share, s.share),
          _item(_Action.save, Icons.save_alt, s.saveToDevice),
          _item(_Action.rename, Icons.edit_outlined, s.rename),
          _item(_Action.delete, Icons.delete_outline, s.delete),
        ],
      ),
    );
  }

  PopupMenuItem<_Action> _item(_Action a, IconData icon, String label) =>
      PopupMenuItem(
        value: a,
        child: Row(
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Text(label),
          ],
        ),
      );
}
