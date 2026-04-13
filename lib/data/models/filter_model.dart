/// Represents a photo filter backed by a 3D LUT (.cube file).
class FilterModel {
  const FilterModel({
    required this.id,
    required this.name,
    required this.lutAssetPath,
    this.category = FilterCategory.standard,
    this.icon,
    this.grainAmount = 0.0,
    this.grainSize = 25.0,
    this.grainFrequency = 50.0,
    this.filmBlur = 0.0,
    this.softFocus = 0.0,
    this.defaultIntensity = 0.8,
  });

  final String id;
  final String name;

  /// Path to the .cube LUT file in assets (e.g. 'assets/luts/zara.cube').
  final String lutAssetPath;

  final FilterCategory category;
  final String? icon;

  /// Film grain parameters (LUT cannot capture stochastic effects).
  final double grainAmount;
  final double grainSize;
  final double grainFrequency;

  /// Film blur amount (0-100, spatial effect stored as .cube comment).
  final double filmBlur;

  /// Soft focus amount (0-100, spatial effect stored as .cube comment).
  final double softFocus;

  /// Default intensity when this filter is selected (0.0-1.0).
  /// Parsed from .cube comment: # INTENSITY 80 → 0.8
  final double defaultIntensity;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FilterModel &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

enum FilterCategory {
  standard,
  forest,
  sea,
  sunset,
  cityDay,
  cityNight,
  brightHall,
  darkHall,
}
