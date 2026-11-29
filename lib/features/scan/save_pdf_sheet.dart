import 'package:material_ui/material_ui.dart';

import '../../core/pdf/pdf_builder.dart';
import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';

typedef SavePdfOptions = ({String name, PdfPageSize size});

/// Bottom sheet asking for the file name and page size.
Future<SavePdfOptions?> showSavePdfSheet(BuildContext context) {
  return showModalBottomSheet<SavePdfOptions>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _SavePdfSheet(),
  );
}

class _SavePdfSheet extends StatefulWidget {
  const _SavePdfSheet();

  @override
  State<_SavePdfSheet> createState() => _SavePdfSheetState();
}

class _SavePdfSheetState extends State<_SavePdfSheet> {
  final _name = TextEditingController(text: FileStore.defaultScanName());
  PdfPageSize _size = PdfPageSize.auto;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = context.s.nameEmpty);
      return;
    }
    Navigator.pop<SavePdfOptions>(context, (name: name, size: _size));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.savePdf, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            autofocus: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: s.fileName,
              suffixText: '.pdf',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          Text(s.pageSize, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<PdfPageSize>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: PdfPageSize.auto, label: Text(s.sizeAuto)),
              ButtonSegment(value: PdfPageSize.a4, label: Text(s.sizeA4)),
              ButtonSegment(
                value: PdfPageSize.letter,
                label: Text(s.sizeLetter),
              ),
              ButtonSegment(value: PdfPageSize.fit, label: Text(s.sizeFit)),
            ],
            selected: {_size},
            onSelectionChanged: (v) => setState(() => _size = v.first),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _submit,
            icon: const Icon(Icons.picture_as_pdf),
            label: Text(s.save),
          ),
        ],
      ),
    );
  }
}
