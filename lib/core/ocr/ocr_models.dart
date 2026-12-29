import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Which Tesseract models to use.
enum OcrModelSet {
  /// tessdata_best: most accurate (default).
  best,

  /// tessdata_fast: much smaller, a little less accurate.
  fast,

  /// Files the user imported from the phone.
  imported,
}

/// Languages needed for Bangla + English books.
const kOcrLanguages = ['ben', 'eng'];

/// Exact file sizes in the official repositories (checked Dec 2026).
const kModelBytes = <OcrModelSet, Map<String, int>>{
  OcrModelSet.best: {'ben': 11045427, 'eng': 15400601},
  OcrModelSet.fast: {'ben': 855841, 'eng': 4113088},
};

int downloadSize(OcrModelSet set) =>
    kModelBytes[set]!.values.fold(0, (a, b) => a + b);

/// Thrown when downloading or importing models fails.
class OcrModelException implements Exception {
  OcrModelException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Simple cancellation flag for downloads.
class DownloadCancel {
  bool cancelled = false;
  void cancel() => cancelled = true;
}

/// Manages the Tesseract language models in app storage:
/// `<root>/tessdata/ben.traineddata` and `eng.traineddata`. Download once
/// (resumable), or import from the phone; OCR is offline afterwards.
class OcrModels {
  OcrModels(this.root, {Uri Function(OcrModelSet, String)? urlFor})
    : _urlFor = urlFor ?? _github;

  /// Tesseract's "datapath" (the folder that contains `tessdata/`).
  final Directory root;
  final Uri Function(OcrModelSet, String) _urlFor;

  static Uri _github(OcrModelSet set, String lang) => Uri.parse(
    'https://github.com/tesseract-ocr/tessdata_${set.name}'
    '/raw/main/$lang.traineddata',
  );

  Directory get tessdata => Directory('${root.path}/tessdata');
  File file(String lang) => File('${tessdata.path}/$lang.traineddata');
  File get _info => File('${tessdata.path}/models.json');

  /// Smallest size a real model can have (rejects HTML error pages etc.).
  static const _minBytes = 200 * 1024;

  /// True when every language file is present.
  bool get ready => kOcrLanguages.every((l) {
    final f = file(l);
    return f.existsSync() && f.lengthSync() >= _minBytes;
  });

  /// Which set is installed (null if not ready).
  OcrModelSet? get installed {
    if (!ready) return null;
    try {
      final m = jsonDecode(_info.readAsStringSync()) as Map;
      return OcrModelSet.values.byName(m['set'] as String);
    } catch (_) {
      return OcrModelSet.imported;
    }
  }

  Future<void> _writeInfo(OcrModelSet set) async {
    await _info.writeAsString(jsonEncode({'set': set.name}), flush: true);
  }

  /// Downloads [set] ("best" or "fast"). Already complete files are kept and
  /// a partly downloaded file continues where it stopped.
  /// [onProgress] gets bytes received and total bytes for all files.
  Future<void> download(
    OcrModelSet set, {
    void Function(int received, int total)? onProgress,
    DownloadCancel? cancel,
    HttpClient? client,
  }) async {
    final sizes =
        kModelBytes[set] ??
        (throw ArgumentError('Only best or fast can be downloaded'));
    final total = downloadSize(set);
    await tessdata.create(recursive: true);
    final http = client ?? HttpClient();
    http.connectionTimeout = const Duration(seconds: 20);
    var done = 0;
    try {
      for (final lang in kOcrLanguages) {
        final expected = sizes[lang]!;
        final target = file(lang);
        // Keep a file that is already the right one.
        if (target.existsSync() && target.lengthSync() == expected) {
          done += expected;
          onProgress?.call(done, total);
          continue;
        }
        final part = File('${target.path}.$set.part');
        var have = part.existsSync() ? part.lengthSync() : 0;
        if (have > expected) {
          await part.delete();
          have = 0;
        }
        if (have < expected) {
          final req = await http.getUrl(_urlFor(set, lang));
          if (have > 0) {
            req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
          }
          final res = await req.close();
          if (res.statusCode == 200 && have > 0) {
            have = 0; // server ignored the range: start over
          } else if (res.statusCode != 200 && res.statusCode != 206) {
            await res.drain<void>();
            throw OcrModelException('Download failed (HTTP ${res.statusCode})');
          }
          final sink = part.openWrite(
            mode: have > 0 ? FileMode.append : FileMode.write,
          );
          try {
            await for (final chunk in res) {
              if (cancel?.cancelled ?? false) {
                throw OcrModelException('cancelled');
              }
              sink.add(chunk);
              have += chunk.length;
              onProgress?.call(done + have, total);
            }
          } finally {
            await sink.flush();
            await sink.close();
          }
        }
        if (part.lengthSync() != expected) {
          await part.delete();
          throw OcrModelException('Downloaded file is incomplete. Try again.');
        }
        if (target.existsSync()) await target.delete();
        await part.rename(target.path);
        done += expected;
        onProgress?.call(done, total);
      }
      await _writeInfo(set);
    } on SocketException {
      throw OcrModelException('No internet connection');
    } on HttpException catch (e) {
      throw OcrModelException('Download failed: ${e.message}');
    } finally {
      if (client == null) http.close(force: true);
    }
  }

  /// Imports model files picked by the user. A file is accepted when its
  /// name is `ben…traineddata` or `eng…traineddata`. Returns the languages
  /// that were imported.
  Future<List<String>> import(
    List<({String name, Stream<List<int>> data})> files,
  ) async {
    await tessdata.create(recursive: true);
    final imported = <String>[];
    for (final f in files) {
      final name = f.name.toLowerCase();
      if (!name.endsWith('.traineddata')) continue;
      final lang = kOcrLanguages.where(name.startsWith).firstOrNull;
      if (lang == null) continue;
      final part = File('${file(lang).path}.import.part');
      final sink = part.openWrite();
      try {
        await sink.addStream(f.data);
      } finally {
        await sink.close();
      }
      final head = await part
          .openRead(0, 512)
          .fold<List<int>>([], (a, b) => a..addAll(b));
      final looksHtml = utf8
          .decode(head, allowMalformed: true)
          .toLowerCase()
          .contains('<html');
      if (part.lengthSync() < _minBytes || looksHtml) {
        await part.delete();
        throw OcrModelException('${f.name} is not a valid model file');
      }
      if (file(lang).existsSync()) await file(lang).delete();
      await part.rename(file(lang).path);
      imported.add(lang);
    }
    if (ready) await _writeInfo(OcrModelSet.imported);
    return imported;
  }

  Future<void> deleteAll() async {
    if (await tessdata.exists()) await tessdata.delete(recursive: true);
  }
}
