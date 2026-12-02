import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/settings/settings_controller.dart';
import '../../core/storage/file_store.dart';
import 'pdf_file_tile.dart';

/// All PDFs created by ScanKit.
class MyFilesScreen extends StatefulWidget {
  const MyFilesScreen({super.key});

  @override
  State<MyFilesScreen> createState() => _MyFilesScreenState();
}

class _MyFilesScreenState extends State<MyFilesScreen> {
  late Future<List<File>> _files = FileStore.listPdfs();

  void _reload() => setState(() => _files = FileStore.listPdfs());

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      appBar: AppBar(title: Text(s.myFiles)),
      body: FutureBuilder<List<File>>(
        future: _files,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final files = snap.data!;
          if (files.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(s.noFilesYet, textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.separated(
            itemCount: files.length,
            separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
            itemBuilder: (_, i) =>
                PdfFileTile(file: files[i], onChanged: _reload),
          );
        },
      ),
    );
  }
}
