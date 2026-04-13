import 'dart:convert';

import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';

/// A persisted record of an exported edit session.
class EditHistoryEntry {
  final String id;
  final DateTime createdAt;
  final String originalImagePath;
  final String thumbnailPath;
  final String? filterLutAssetPath;
  final double filterIntensity;
  final double grainAmount;
  final double grainSize;
  final double grainRoughness;
  final AdjustmentParams adjustments;

  const EditHistoryEntry({
    required this.id,
    required this.createdAt,
    required this.originalImagePath,
    required this.thumbnailPath,
    this.filterLutAssetPath,
    this.filterIntensity = 1.0,
    this.grainAmount = 0.0,
    this.grainSize = 25.0,
    this.grainRoughness = 50.0,
    this.adjustments = const AdjustmentParams(),
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'createdAt': createdAt.toIso8601String(),
      'originalImagePath': originalImagePath,
      'thumbnailPath': thumbnailPath,
      if (filterLutAssetPath != null) 'filterLutAssetPath': filterLutAssetPath,
      'filterIntensity': filterIntensity,
      'grainAmount': grainAmount,
      'grainSize': grainSize,
      'grainRoughness': grainRoughness,
      'adjustments': adjustments.toMap(),
    };
  }

  factory EditHistoryEntry.fromMap(Map<String, dynamic> map) {
    return EditHistoryEntry(
      id: map['id'] as String,
      createdAt: DateTime.parse(map['createdAt'] as String),
      originalImagePath: map['originalImagePath'] as String,
      thumbnailPath: map['thumbnailPath'] as String,
      filterLutAssetPath: map['filterLutAssetPath'] as String?,
      filterIntensity: (map['filterIntensity'] as num?)?.toDouble() ?? 1.0,
      grainAmount: (map['grainAmount'] as num?)?.toDouble() ?? 0.0,
      grainSize: (map['grainSize'] as num?)?.toDouble() ?? 25.0,
      grainRoughness: (map['grainRoughness'] as num?)?.toDouble() ?? 50.0,
      adjustments: map['adjustments'] != null
          ? AdjustmentParams.fromMap(map['adjustments'] as Map<String, dynamic>)
          : const AdjustmentParams(),
    );
  }

  String toJson() => jsonEncode(toMap());
  factory EditHistoryEntry.fromJson(String json) =>
      EditHistoryEntry.fromMap(jsonDecode(json) as Map<String, dynamic>);
}
