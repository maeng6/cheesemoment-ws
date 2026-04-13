import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';
import 'package:cheesemoment_wedding/engine/processing/cpu_filter_processor.dart';

/// Handles exporting the edited image to the device gallery.
class ExportController {
  ExportController._();

  /// Exports the edited image to the device gallery.
  ///
  /// Returns the processed image bytes (with all filters/adjustments applied)
  /// so callers can use them for thumbnails or other purposes.
  /// When [rawPixelData], [pixelWidth], [pixelHeight] are provided,
  /// the CPU processor uses these raw RGBA pixels (from ui.Image) directly
  /// instead of re-decoding [imageBytes]. This eliminates color differences
  /// between the GPU preview and CPU export caused by JPEG decoder variation.
  static Future<Uint8List> exportImage({
    required BuildContext context,
    required Uint8List imageBytes,
    FilterModel? selectedFilter,
    List<List<double>>? lutData,
    int lutSize = 0,
    double intensity = 1.0,
    double? grainAmount,
    double? grainSize,
    double? grainFrequency,
    AdjustmentParams adjustments = const AdjustmentParams(),
    int jpegQuality = 95,
    int originalWidth = 0,
    Uint8List? rawPixelData,
    int pixelWidth = 0,
    int pixelHeight = 0,
    void Function(double progress)? onProgress,
  }) async {
    final effectiveGrainAmount = grainAmount ?? selectedFilter?.grainAmount ?? 0.0;
    final effectiveGrainSize = grainSize ?? selectedFilter?.grainSize ?? 25.0;
    final effectiveGrainFreq = grainFrequency ?? selectedFilter?.grainFrequency ?? 50.0;

    Uint8List resultBytes;

    // CPU processing gets 0-90% progress, saving gets 90-100%
    void cpuProgress(double p) => onProgress?.call(p * 0.9);

    if (selectedFilter != null && intensity > 0.0 && lutData != null) {
      resultBytes = await CpuFilterProcessor.process(
        imageBytes: imageBytes,
        lutData: lutData,
        lutSize: lutSize,
        strength: intensity,
        grainAmount: effectiveGrainAmount,
        grainSize: effectiveGrainSize,
        grainFrequency: effectiveGrainFreq,
        originalWidth: originalWidth,
        adjustments: adjustments,
        jpegQuality: jpegQuality,
        rawPixelData: rawPixelData,
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight,
        onProgress: cpuProgress,
      );
    } else if (!adjustments.isDefault || effectiveGrainAmount > 0.5) {
      resultBytes = await CpuFilterProcessor.processAdjustmentsOnly(
        imageBytes: imageBytes,
        adjustments: adjustments,
        grainAmount: effectiveGrainAmount,
        grainSize: effectiveGrainSize,
        grainFrequency: effectiveGrainFreq,
        jpegQuality: jpegQuality,
        rawPixelData: rawPixelData,
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight,
        onProgress: cpuProgress,
      );
    } else {
      resultBytes = imageBytes;
    }

    onProgress?.call(0.9);

    // Request photo library permission first
    final hasAccess = await Gal.hasAccess(toAlbum: true);
    if (!hasAccess) {
      final granted = await Gal.requestAccess(toAlbum: true);
      if (!granted) {
        throw Exception('사진 앨범 접근 권한이 필요합니다. 설정에서 허용해주세요.');
      }
    }

    final fileName = 'WeddingSnap_${DateTime.now().millisecondsSinceEpoch}';

    await Gal.putImageBytes(resultBytes, name: fileName);
    onProgress?.call(1.0);

    return resultBytes;
  }
}
