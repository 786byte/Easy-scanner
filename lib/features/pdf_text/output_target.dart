import 'dart:io';

import '../../core/pdftext/text_conversion.dart';
import '../../core/platform/native_bridge.dart';

/// Where the .md and .txt files are written.
sealed class OutputTarget {
  const OutputTarget();
}

/// A shared folder we can write to now: MediaStore (Download/…,
/// Documents/…) or a folder the user granted (Storage Access Framework).
class SharedFolderTarget extends OutputTarget {
  const SharedFolderTarget(this.spec, {this.sameAsPdf = false});

  /// Native folder description (see MainActivity.openOutput).
  final Map<String, Object?> spec;

  /// True when this is the folder the PDF itself is in.
  final bool sameAsPdf;

  String get label => (spec['label'] as String?) ?? '';
}

/// The PDF's own folder, which Android has to grant once: the system
/// folder picker opens right there when the conversion starts.
class AskFolderTarget extends OutputTarget {
  const AskFolderTarget({this.initialUri});
  final String? initialUri;
}

/// A folder in the app's own storage (tests, old Android versions).
class LocalFolderTarget extends OutputTarget {
  const LocalFolderTarget(this.dir, this.label);
  final Directory dir;
  final String label;
}

/// MediaStore folder used for PDFs made inside ScanKit.
const kAppTextFolder = <String, Object?>{
  'kind': 'mediastore',
  'relativePath': 'Documents/ScanKit/',
  'label': 'Documents/ScanKit',
};

/// A sink that can say where its file is, so it can be opened afterwards.
abstract class LocatedSink implements TextSink {
  /// content:// URI (shared storage) or null.
  String? get uri;

  /// Local file path or null.
  String? get path;
}

/// Streams text into shared storage through MainActivity.
class NativeTextSink implements LocatedSink {
  NativeTextSink._(this._handle, this.displayName, this.uri);

  final int _handle;
  @override
  final String displayName;
  @override
  final String? uri;
  @override
  String? get path => null;
  bool _closed = false;

  static Future<NativeTextSink> create(
    Map<String, Object?> folder,
    String name,
    String mime,
  ) async {
    final r = await NativeFiles.openOutput(folder, name, mime);
    return NativeTextSink._(
      r['handle']! as int,
      r['display']! as String,
      r['uri'] as String?,
    );
  }

  @override
  Future<void> write(String text) => NativeFiles.appendOutput(_handle, text);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await NativeFiles.closeOutput(_handle);
  }
}

/// [FileTextSink] that also reports its path.
class LocalTextSink implements LocatedSink {
  LocalTextSink._(this._inner);
  final FileTextSink _inner;

  static Future<LocalTextSink> create(Directory dir, String name) async =>
      LocalTextSink._(await FileTextSink.create(dir, name));

  @override
  String get displayName => _inner.displayName;
  @override
  String? get uri => null;
  @override
  String? get path => _inner.file.path;
  @override
  Future<void> write(String text) => _inner.write(text);
  @override
  Future<void> close() => _inner.close();
}
