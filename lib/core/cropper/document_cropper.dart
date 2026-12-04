import 'dart:io';
import 'dart:isolate';

import 'package:image/image.dart' as img;

import '../imaging/edge_detect.dart';

/// Pluggable page-boundary detector.
///
/// Implementations must be pure Dart (they run inside the capture worker
/// isolate). To add a better detector later (e.g. a TFLite model), create a
/// new [DocumentCropper], add a [CropperKind] value and return it from
/// [DocumentCropper.of]. Nothing else in the app needs to change.
abstract class DocumentCropper {
  const DocumentCropper();

  /// Returns the page corners TL, TR, BR, BL as 8 normalized values, or
  /// null when no page was found (the caller then keeps the full frame).
  List<double>? detect(img.Image image);

  static DocumentCropper of(CropperKind kind) => switch (kind) {
    CropperKind.none => const NoCropper(),
    CropperKind.edges => const EdgeCropper(),
  };
}

/// Which detector to use. Sent to the worker isolate by index.
enum CropperKind { none, edges }

/// Keeps the full frame.
class NoCropper extends DocumentCropper {
  const NoCropper();

  @override
  List<double>? detect(img.Image image) => null;
}

/// Classic computer vision: brightness / colour / edge-contour candidates,
/// convex hull reduced to 4 corners, hands excluded. See edge_detect.dart.
class EdgeCropper extends DocumentCropper {
  const EdgeCropper();

  @override
  List<double>? detect(img.Image image) => detectDocumentInImage(image);
}

/// Runs [kind] on an image file in a background isolate.
Future<List<double>?> detectInFile(String path, CropperKind kind) {
  return Isolate.run(() {
    final image = img.decodeImage(File(path).readAsBytesSync());
    if (image == null) return null;
    return DocumentCropper.of(kind).detect(image);
  });
}
