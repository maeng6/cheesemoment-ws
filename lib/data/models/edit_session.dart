import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';

/// Represents a complete editing session: original image + filter + adjustments.
class EditSession {
  const EditSession({
    required this.originalImageBytes,
    this.originalUiImage,
    this.selectedFilter,
    this.filterIntensity = 1.0,
    this.adjustments = const AdjustmentParams(),
  });

  /// Original image bytes (for CPU export).
  final Uint8List originalImageBytes;

  /// Decoded ui.Image for shader preview rendering.
  final ui.Image? originalUiImage;

  /// Currently selected filter (null = no filter / Original).
  final FilterModel? selectedFilter;

  /// Filter intensity (0.0 - 1.0).
  final double filterIntensity;

  /// Manual adjustment parameters (shader-ready values).
  final AdjustmentParams adjustments;

  /// Whether any edits have been made.
  bool get hasEdits =>
      selectedFilter != null ||
      filterIntensity != 1.0 ||
      !adjustments.isDefault;

  EditSession copyWith({
    Uint8List? originalImageBytes,
    ui.Image? originalUiImage,
    FilterModel? selectedFilter,
    bool clearFilter = false,
    double? filterIntensity,
    AdjustmentParams? adjustments,
  }) {
    return EditSession(
      originalImageBytes: originalImageBytes ?? this.originalImageBytes,
      originalUiImage: originalUiImage ?? this.originalUiImage,
      selectedFilter:
          clearFilter ? null : (selectedFilter ?? this.selectedFilter),
      filterIntensity: filterIntensity ?? this.filterIntensity,
      adjustments: adjustments ?? this.adjustments,
    );
  }
}
