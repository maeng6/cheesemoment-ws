import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';
import 'package:cheesemoment_wedding/data/models/edit_session.dart';

/// The current editing session.
final editSessionProvider = StateProvider<EditSession?>((ref) => null);

/// The original image bytes for the current session.
final originalImageBytesProvider = StateProvider<Uint8List?>((ref) => null);

/// The decoded ui.Image for shader preview.
final originalUiImageProvider = StateProvider<ui.Image?>((ref) => null);

/// Manual adjustment parameters (shader-ready values).
final adjustmentParamsProvider = StateProvider<AdjustmentParams>((ref) {
  return const AdjustmentParams();
});

/// Whether the export is currently in progress.
final isExportingProvider = StateProvider<bool>((ref) => false);

/// Notifier that manages the editor state.
class EditorNotifier extends StateNotifier<EditSession?> {
  EditorNotifier() : super(null);

  /// Start a new editing session.
  void startSession({
    required Uint8List imageBytes,
    required ui.Image uiImage,
  }) {
    state = EditSession(
      originalImageBytes: imageBytes,
      originalUiImage: uiImage,
    );
  }

  /// Update the selected filter.
  void setFilter(dynamic filter) {
    if (state == null) return;
    if (filter == null) {
      state = state!.copyWith(clearFilter: true);
    } else {
      state = state!.copyWith(selectedFilter: filter);
    }
  }

  /// Update filter intensity.
  void setIntensity(double value) {
    if (state == null) return;
    state = state!.copyWith(filterIntensity: value);
  }

  /// Update adjustment parameters.
  void setAdjustments(AdjustmentParams params) {
    if (state == null) return;
    state = state!.copyWith(adjustments: params);
  }

  /// Reset all adjustments to default.
  void resetAdjustments() {
    if (state == null) return;
    state = state!.copyWith(adjustments: const AdjustmentParams());
  }

  /// Clear the session.
  void clearSession() {
    state = null;
  }
}

final editorNotifierProvider =
    StateNotifierProvider<EditorNotifier, EditSession?>((ref) {
  return EditorNotifier();
});
