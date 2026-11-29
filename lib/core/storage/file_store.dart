import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// All file handling lives here: the app's private PDF library, temporary
/// scan sessions, sharing, opening and exporting through the system
/// "Save as" dialog (Storage Access Framework, so no storage permission).
class FileStore {
  FileStore._();

  static Future<Directory> pdfDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/pdfs');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static Future<Directory> _sessionsRoot() async {
    final tmp = await getTemporaryDirectory();
    return Directory('${tmp.path}/sessions');
  }

  /// Creates a fresh working folder for one scan session.
  static Future<Directory> newSessionDir() async {
    final root = await _sessionsRoot();
    final dir = Directory(
      '${root.path}/s${DateTime.now().microsecondsSinceEpoch}',
    );
    await dir.create(recursive: true);
    return dir;
  }

  /// Deletes session folders older than a day (crash / force-close leftovers).
  static Future<void> cleanStaleSessions() async {
    try {
      final root = await _sessionsRoot();
      if (!await root.exists()) return;
      final cutoff = DateTime.now().subtract(const Duration(days: 1));
      await for (final e in root.list()) {
        final stat = await e.stat();
        if (stat.modified.isBefore(cutoff)) {
          await e.delete(recursive: true);
        }
      }
    } catch (_) {
      // Best effort only.
    }
  }

  static Future<void> deleteDir(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// PDFs in the app library, newest first.
  static Future<List<File>> listPdfs() async {
    final dir = await pdfDir();
    final files = <File>[];
    await for (final e in dir.list()) {
      if (e is File && e.path.toLowerCase().endsWith('.pdf')) files.add(e);
    }
    final mtimes = <String, DateTime>{
      for (final f in files) f.path: f.statSync().modified,
    };
    files.sort((a, b) => mtimes[b.path]!.compareTo(mtimes[a.path]!));
    return files;
  }

  /// Removes characters that are not allowed in file names.
  static String sanitizeName(String name) {
    var n = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_');
    if (n.toLowerCase().endsWith('.pdf')) n = n.substring(0, n.length - 4);
    n = n.trim();
    if (n.length > 80) n = n.substring(0, 80);
    return n.isEmpty ? 'ScanKit' : n;
  }

  /// Returns a path in the library that does not exist yet.
  static Future<String> uniquePdfPath(String baseName) async {
    final dir = await pdfDir();
    final base = sanitizeName(baseName);
    var path = '${dir.path}/$base.pdf';
    var i = 2;
    while (await File(path).exists()) {
      path = '${dir.path}/$base ($i).pdf';
      i++;
    }
    return path;
  }

  static Future<File> writePdf(String baseName, Uint8List bytes) async {
    final path = await uniquePdfPath(baseName);
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  static Future<File?> rename(File file, String newBaseName) async {
    final current = fileName(file.path);
    if (sanitizeName(newBaseName) == current.replaceAll('.pdf', '')) {
      return file;
    }
    final path = await uniquePdfPath(newBaseName);
    return file.rename(path);
  }

  static String fileName(String path) => path.split('/').last;

  static String defaultScanName() {
    final d = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'Scan_${d.year}${two(d.month)}${two(d.day)}_'
        '${two(d.hour)}${two(d.minute)}${two(d.second)}';
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  static String formatDate(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  static Future<void> share(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: fileName(file.path),
      ),
    );
  }

  /// Opens the PDF in an installed viewer. Returns false if none was found.
  static Future<bool> open(File file) async {
    final result = await OpenFilex.open(file.path, type: 'application/pdf');
    return result.type == ResultType.done;
  }

  /// Shows the system "Save as" dialog. Returns true when saved,
  /// false when cancelled. Throws on failure.
  static Future<bool> saveToDevice(File file) async {
    final bytes = await file.readAsBytes();
    final uri = await FilePicker.saveFile(
      fileName: fileName(file.path),
      bytes: bytes,
      mimeType: 'application/pdf',
    );
    return uri != null;
  }
}
