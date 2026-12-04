import 'dart:io';

import 'package:image/image.dart' as img;

import '../cropper/document_cropper.dart';
import '../imaging/image_ops.dart';

/// How a page should look. Plain data so it can be sent to isolates.
class RenderSpec {
  const RenderSpec({
    this.rotation = 0,
    this.quad,
    this.filter = PageFilter.original,
    this.brightness = 0,
    this.contrast = 0,
    this.removeHands = false,
    this.flatten = false,
  });

  /// Clockwise degrees: 0, 90, 180, 270.
  final int rotation;

  /// Crop corners in the rotated image (8 normalized values). Null means
  /// "not decided yet": the prepare step fills it via auto-crop.
  final List<double>? quad;
  final PageFilter filter;
  final int brightness;
  final int contrast;
  final bool removeHands;
  final bool flatten;

  RenderSpec copyWith({
    int? rotation,
    List<double>? quad,
    PageFilter? filter,
    int? brightness,
    int? contrast,
    bool? removeHands,
    bool? flatten,
  }) => RenderSpec(
    rotation: rotation ?? this.rotation,
    quad: quad ?? this.quad,
    filter: filter ?? this.filter,
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    removeHands: removeHands ?? this.removeHands,
    flatten: flatten ?? this.flatten,
  );
}

/// Base class of everything the worker isolates do.
sealed class PipelineJob {
  const PipelineJob(this.jobId);
  final int jobId;
}

/// First processing of a new photo: fix EXIF rotation, make the preview
/// copy, auto-crop and render every page that comes from this photo.
class PrepareJob extends PipelineJob {
  const PrepareJob({
    required int jobId,
    required this.rawPath,
    required this.previewPath,
    required this.cropper,
    required this.specs,
    required this.outPaths,
    required this.thumbPaths,
    this.book = false,
  }) : super(jobId);

  /// Full-resolution original. Never modified: every later render starts
  /// from it (export) or from the preview made here (screen).
  final String rawPath;
  final String previewPath;
  final CropperKind cropper;

  /// One spec per page made from this photo (2 for a book spread).
  final List<RenderSpec> specs;
  final List<String> outPaths;
  final List<String> thumbPaths;

  /// Detect the open book and split it at the spine into specs.length pages.
  final bool book;
}

class PrepareResult {
  const PrepareResult({
    required this.jobId,
    this.error,
    this.width = 0,
    this.height = 0,
    this.quads = const [],
  });

  final int jobId;
  final String? error;

  /// Size of the original after EXIF rotation.
  final int width;
  final int height;

  /// Crop quad chosen for each page.
  final List<List<double>> quads;
  bool get ok => error == null;
}

/// Re-render one page with new settings.
class RenderJob extends PipelineJob {
  const RenderJob({
    required int jobId,
    required this.srcPath,
    required this.spec,
    required this.outPath,
    this.thumbPath,
    this.fromOriginal = false,
    this.maxSide = 3500,
    this.quality = 88,
  }) : super(jobId);

  final String srcPath;
  final RenderSpec spec;
  final String outPath;
  final String? thumbPath;

  /// True for export: decode the original, fix EXIF, cap at [maxSide].
  final bool fromOriginal;
  final int maxSide;
  final int quality;
}

class RenderResult {
  const RenderResult({
    required this.jobId,
    this.error,
    this.width = 0,
    this.height = 0,
  });

  final int jobId;
  final String? error;
  final int width;
  final int height;
  bool get ok => error == null;
}

/// Runs one job. Executed inside a worker isolate; a plain function so it
/// can also be tested directly.
Object runPipelineJob(PipelineJob job) => switch (job) {
  PrepareJob() => runPrepare(job),
  RenderJob() => runRender(job),
};

PrepareResult runPrepare(PrepareJob job) {
  try {
    final original = decodeOriginal(
      File(job.rawPath).readAsBytesSync(),
      maxSide: 1 << 30, // only orientation here; size is limited below
    );
    final preview = limitSize(original, kPreviewSide);
    File(job.previewPath)
        .writeAsBytesSync(img.encodeJpg(preview, quality: 88), flush: true);

    final quads = <List<double>>[];
    if (job.book) {
      final a = analyzeSpreadImage(preview);
      quads.addAll(job.specs.length == 2 ? [a.left, a.right] : [a.quad]);
    } else {
      for (final spec in job.specs) {
        quads.add(
          spec.quad ??
              DocumentCropper.of(job.cropper).detect(preview) ??
              const [0.0, 0.0, 1.0, 0.0, 1.0, 1.0, 0.0, 1.0],
        );
      }
    }

    for (var i = 0; i < job.specs.length; i++) {
      final spec = job.specs[i];
      final r = processDecoded(
        preview,
        rotation: spec.rotation,
        quad: quads[i],
        filter: spec.filter,
        brightness: spec.brightness,
        contrast: spec.contrast,
        removeHands: spec.removeHands,
        flatten: spec.flatten,
        quality: 85,
      );
      File(job.outPaths[i]).writeAsBytesSync(r.jpg, flush: true);
      File(job.thumbPaths[i]).writeAsBytesSync(r.thumb!, flush: true);
    }
    return PrepareResult(
      jobId: job.jobId,
      width: original.width,
      height: original.height,
      quads: quads,
    );
  } catch (e) {
    return PrepareResult(jobId: job.jobId, error: e.toString());
  }
}

RenderResult runRender(RenderJob job) {
  try {
    final bytes = File(job.srcPath).readAsBytesSync();
    final src = job.fromOriginal
        ? decodeOriginal(bytes, maxSide: job.maxSide)
        : (img.decodeJpg(bytes) ??
              (throw const FormatException('Corrupt preview')));
    final spec = job.spec;
    final r = processDecoded(
      src,
      rotation: spec.rotation,
      quad: spec.quad,
      filter: spec.filter,
      brightness: spec.brightness,
      contrast: spec.contrast,
      removeHands: spec.removeHands,
      flatten: spec.flatten,
      quality: job.quality,
      withThumb: job.thumbPath != null,
    );
    File(job.outPath).writeAsBytesSync(r.jpg, flush: true);
    if (job.thumbPath != null) {
      File(job.thumbPath!).writeAsBytesSync(r.thumb!, flush: true);
    }
    return RenderResult(jobId: job.jobId, width: r.width, height: r.height);
  } catch (e) {
    return RenderResult(jobId: job.jobId, error: e.toString());
  }
}
