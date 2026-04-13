/// Lightroom-style adjustment parameters.
///
/// All values are stored in shader-ready format.
/// UI conversion (±100 range) is handled by FilterConstants.
class AdjustmentParams {
  // === Basic Light Adjustments ===
  final double temperature;   // -0.5 to 0.5
  final double tint;          // -0.5 to 0.5
  final double exposure;      // -2.0 to 2.0 (stops)
  final double contrast;      // 0.5 to 1.5
  final double highlights;    // -0.5 to 0.5
  final double shadows;       // -0.5 to 0.5
  final double whites;        // -0.5 to 0.5
  final double blacks;        // -0.5 to 0.5
  final double texture;       // -0.5 to 0.5
  final double clarity;       // -0.5 to 0.5
  final double dehaze;        // -0.5 to 0.5
  final double vibrance;      // -0.5 to 0.5
  final double saturation;    // 0.5 to 1.5

  // === Per-Color HSL (8 colors × 3) ===
  final double hslRedHue, hslRedSat, hslRedLum;
  final double hslOrangeHue, hslOrangeSat, hslOrangeLum;
  final double hslYellowHue, hslYellowSat, hslYellowLum;
  final double hslGreenHue, hslGreenSat, hslGreenLum;
  final double hslAquaHue, hslAquaSat, hslAquaLum;
  final double hslBlueHue, hslBlueSat, hslBlueLum;
  final double hslPurpleHue, hslPurpleSat, hslPurpleLum;
  final double hslMagentaHue, hslMagentaSat, hslMagentaLum;

  // === Color Grading ===
  final double cgShadowHue;     // 0.0 to 1.0
  final double cgShadowSat;     // 0.0 to 1.0
  final double cgShadowLum;     // -0.5 to 0.5
  final double cgMidtoneHue;    // 0.0 to 1.0
  final double cgMidtoneSat;    // 0.0 to 1.0
  final double cgMidtoneLum;    // -0.5 to 0.5
  final double cgHighlightHue;  // 0.0 to 1.0
  final double cgHighlightSat;  // 0.0 to 1.0
  final double cgHighlightLum;  // -0.5 to 0.5
  final double cgBalance;       // -0.5 to 0.5
  final double cgBlending;      // 0.0 to 1.0

  // === Effects ===
  final double softFocus;       // 0.0 to 0.5 (soft glow / dreamy blur)
  final double filmBlur;        // 0.0 to 0.5 (pure film-like texture softness)

  const AdjustmentParams({
    this.temperature = 0.0,
    this.tint = 0.0,
    this.exposure = 0.0,
    this.contrast = 1.0,
    this.highlights = 0.0,
    this.shadows = 0.0,
    this.whites = 0.0,
    this.blacks = 0.0,
    this.texture = 0.0,
    this.clarity = 0.0,
    this.dehaze = 0.0,
    this.vibrance = 0.0,
    this.saturation = 1.0,
    this.hslRedHue = 0.0, this.hslRedSat = 0.0, this.hslRedLum = 0.0,
    this.hslOrangeHue = 0.0, this.hslOrangeSat = 0.0, this.hslOrangeLum = 0.0,
    this.hslYellowHue = 0.0, this.hslYellowSat = 0.0, this.hslYellowLum = 0.0,
    this.hslGreenHue = 0.0, this.hslGreenSat = 0.0, this.hslGreenLum = 0.0,
    this.hslAquaHue = 0.0, this.hslAquaSat = 0.0, this.hslAquaLum = 0.0,
    this.hslBlueHue = 0.0, this.hslBlueSat = 0.0, this.hslBlueLum = 0.0,
    this.hslPurpleHue = 0.0, this.hslPurpleSat = 0.0, this.hslPurpleLum = 0.0,
    this.hslMagentaHue = 0.0, this.hslMagentaSat = 0.0, this.hslMagentaLum = 0.0,
    this.cgShadowHue = 0.0, this.cgShadowSat = 0.0, this.cgShadowLum = 0.0,
    this.cgMidtoneHue = 0.0, this.cgMidtoneSat = 0.0, this.cgMidtoneLum = 0.0,
    this.cgHighlightHue = 0.0, this.cgHighlightSat = 0.0, this.cgHighlightLum = 0.0,
    this.cgBalance = 0.0,
    this.cgBlending = 0.5,
    this.softFocus = 0.0,
    this.filmBlur = 0.0,
  });

  AdjustmentParams copyWith({
    double? temperature, double? tint, double? exposure, double? contrast,
    double? highlights, double? shadows, double? whites, double? blacks,
    double? texture, double? clarity, double? dehaze, double? vibrance,
    double? saturation,
    double? hslRedHue, double? hslRedSat, double? hslRedLum,
    double? hslOrangeHue, double? hslOrangeSat, double? hslOrangeLum,
    double? hslYellowHue, double? hslYellowSat, double? hslYellowLum,
    double? hslGreenHue, double? hslGreenSat, double? hslGreenLum,
    double? hslAquaHue, double? hslAquaSat, double? hslAquaLum,
    double? hslBlueHue, double? hslBlueSat, double? hslBlueLum,
    double? hslPurpleHue, double? hslPurpleSat, double? hslPurpleLum,
    double? hslMagentaHue, double? hslMagentaSat, double? hslMagentaLum,
    double? cgShadowHue, double? cgShadowSat, double? cgShadowLum,
    double? cgMidtoneHue, double? cgMidtoneSat, double? cgMidtoneLum,
    double? cgHighlightHue, double? cgHighlightSat, double? cgHighlightLum,
    double? cgBalance, double? cgBlending,
    double? softFocus,
    double? filmBlur,
  }) {
    return AdjustmentParams(
      temperature: temperature ?? this.temperature,
      tint: tint ?? this.tint,
      exposure: exposure ?? this.exposure,
      contrast: contrast ?? this.contrast,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      whites: whites ?? this.whites,
      blacks: blacks ?? this.blacks,
      texture: texture ?? this.texture,
      clarity: clarity ?? this.clarity,
      dehaze: dehaze ?? this.dehaze,
      vibrance: vibrance ?? this.vibrance,
      saturation: saturation ?? this.saturation,
      hslRedHue: hslRedHue ?? this.hslRedHue,
      hslRedSat: hslRedSat ?? this.hslRedSat,
      hslRedLum: hslRedLum ?? this.hslRedLum,
      hslOrangeHue: hslOrangeHue ?? this.hslOrangeHue,
      hslOrangeSat: hslOrangeSat ?? this.hslOrangeSat,
      hslOrangeLum: hslOrangeLum ?? this.hslOrangeLum,
      hslYellowHue: hslYellowHue ?? this.hslYellowHue,
      hslYellowSat: hslYellowSat ?? this.hslYellowSat,
      hslYellowLum: hslYellowLum ?? this.hslYellowLum,
      hslGreenHue: hslGreenHue ?? this.hslGreenHue,
      hslGreenSat: hslGreenSat ?? this.hslGreenSat,
      hslGreenLum: hslGreenLum ?? this.hslGreenLum,
      hslAquaHue: hslAquaHue ?? this.hslAquaHue,
      hslAquaSat: hslAquaSat ?? this.hslAquaSat,
      hslAquaLum: hslAquaLum ?? this.hslAquaLum,
      hslBlueHue: hslBlueHue ?? this.hslBlueHue,
      hslBlueSat: hslBlueSat ?? this.hslBlueSat,
      hslBlueLum: hslBlueLum ?? this.hslBlueLum,
      hslPurpleHue: hslPurpleHue ?? this.hslPurpleHue,
      hslPurpleSat: hslPurpleSat ?? this.hslPurpleSat,
      hslPurpleLum: hslPurpleLum ?? this.hslPurpleLum,
      hslMagentaHue: hslMagentaHue ?? this.hslMagentaHue,
      hslMagentaSat: hslMagentaSat ?? this.hslMagentaSat,
      hslMagentaLum: hslMagentaLum ?? this.hslMagentaLum,
      cgShadowHue: cgShadowHue ?? this.cgShadowHue,
      cgShadowSat: cgShadowSat ?? this.cgShadowSat,
      cgShadowLum: cgShadowLum ?? this.cgShadowLum,
      cgMidtoneHue: cgMidtoneHue ?? this.cgMidtoneHue,
      cgMidtoneSat: cgMidtoneSat ?? this.cgMidtoneSat,
      cgMidtoneLum: cgMidtoneLum ?? this.cgMidtoneLum,
      cgHighlightHue: cgHighlightHue ?? this.cgHighlightHue,
      cgHighlightSat: cgHighlightSat ?? this.cgHighlightSat,
      cgHighlightLum: cgHighlightLum ?? this.cgHighlightLum,
      cgBalance: cgBalance ?? this.cgBalance,
      cgBlending: cgBlending ?? this.cgBlending,
      softFocus: softFocus ?? this.softFocus,
      filmBlur: filmBlur ?? this.filmBlur,
    );
  }

  /// Get HSL hue value for a color index (0=Red..7=Magenta)
  double getHslHue(int colorIndex) {
    switch (colorIndex) {
      case 0: return hslRedHue;
      case 1: return hslOrangeHue;
      case 2: return hslYellowHue;
      case 3: return hslGreenHue;
      case 4: return hslAquaHue;
      case 5: return hslBlueHue;
      case 6: return hslPurpleHue;
      case 7: return hslMagentaHue;
      default: return 0.0;
    }
  }

  /// Get HSL saturation value for a color index
  double getHslSat(int colorIndex) {
    switch (colorIndex) {
      case 0: return hslRedSat;
      case 1: return hslOrangeSat;
      case 2: return hslYellowSat;
      case 3: return hslGreenSat;
      case 4: return hslAquaSat;
      case 5: return hslBlueSat;
      case 6: return hslPurpleSat;
      case 7: return hslMagentaSat;
      default: return 0.0;
    }
  }

  /// Get HSL luminance value for a color index
  double getHslLum(int colorIndex) {
    switch (colorIndex) {
      case 0: return hslRedLum;
      case 1: return hslOrangeLum;
      case 2: return hslYellowLum;
      case 3: return hslGreenLum;
      case 4: return hslAquaLum;
      case 5: return hslBlueLum;
      case 6: return hslPurpleLum;
      case 7: return hslMagentaLum;
      default: return 0.0;
    }
  }

  /// Set HSL hue for a color index, returns new AdjustmentParams
  AdjustmentParams withHslHue(int colorIndex, double value) {
    switch (colorIndex) {
      case 0: return copyWith(hslRedHue: value);
      case 1: return copyWith(hslOrangeHue: value);
      case 2: return copyWith(hslYellowHue: value);
      case 3: return copyWith(hslGreenHue: value);
      case 4: return copyWith(hslAquaHue: value);
      case 5: return copyWith(hslBlueHue: value);
      case 6: return copyWith(hslPurpleHue: value);
      case 7: return copyWith(hslMagentaHue: value);
      default: return this;
    }
  }

  /// Set HSL saturation for a color index
  AdjustmentParams withHslSat(int colorIndex, double value) {
    switch (colorIndex) {
      case 0: return copyWith(hslRedSat: value);
      case 1: return copyWith(hslOrangeSat: value);
      case 2: return copyWith(hslYellowSat: value);
      case 3: return copyWith(hslGreenSat: value);
      case 4: return copyWith(hslAquaSat: value);
      case 5: return copyWith(hslBlueSat: value);
      case 6: return copyWith(hslPurpleSat: value);
      case 7: return copyWith(hslMagentaSat: value);
      default: return this;
    }
  }

  /// Set HSL luminance for a color index
  AdjustmentParams withHslLum(int colorIndex, double value) {
    switch (colorIndex) {
      case 0: return copyWith(hslRedLum: value);
      case 1: return copyWith(hslOrangeLum: value);
      case 2: return copyWith(hslYellowLum: value);
      case 3: return copyWith(hslGreenLum: value);
      case 4: return copyWith(hslAquaLum: value);
      case 5: return copyWith(hslBlueLum: value);
      case 6: return copyWith(hslPurpleLum: value);
      case 7: return copyWith(hslMagentaLum: value);
      default: return this;
    }
  }

  bool get isDefault =>
      temperature == 0.0 && tint == 0.0 && exposure == 0.0 &&
      contrast == 1.0 && highlights == 0.0 && shadows == 0.0 &&
      whites == 0.0 && blacks == 0.0 && texture == 0.0 &&
      clarity == 0.0 && dehaze == 0.0 && vibrance == 0.0 &&
      saturation == 1.0 &&
      hslRedHue == 0.0 && hslRedSat == 0.0 && hslRedLum == 0.0 &&
      hslOrangeHue == 0.0 && hslOrangeSat == 0.0 && hslOrangeLum == 0.0 &&
      hslYellowHue == 0.0 && hslYellowSat == 0.0 && hslYellowLum == 0.0 &&
      hslGreenHue == 0.0 && hslGreenSat == 0.0 && hslGreenLum == 0.0 &&
      hslAquaHue == 0.0 && hslAquaSat == 0.0 && hslAquaLum == 0.0 &&
      hslBlueHue == 0.0 && hslBlueSat == 0.0 && hslBlueLum == 0.0 &&
      hslPurpleHue == 0.0 && hslPurpleSat == 0.0 && hslPurpleLum == 0.0 &&
      hslMagentaHue == 0.0 && hslMagentaSat == 0.0 && hslMagentaLum == 0.0 &&
      cgShadowHue == 0.0 && cgShadowSat == 0.0 && cgShadowLum == 0.0 &&
      cgMidtoneHue == 0.0 && cgMidtoneSat == 0.0 && cgMidtoneLum == 0.0 &&
      cgHighlightHue == 0.0 && cgHighlightSat == 0.0 && cgHighlightLum == 0.0 &&
      cgBalance == 0.0 && cgBlending == 0.5 &&
      softFocus == 0.0 && filmBlur == 0.0;

  bool get isHslDefault =>
      hslRedHue == 0.0 && hslRedSat == 0.0 && hslRedLum == 0.0 &&
      hslOrangeHue == 0.0 && hslOrangeSat == 0.0 && hslOrangeLum == 0.0 &&
      hslYellowHue == 0.0 && hslYellowSat == 0.0 && hslYellowLum == 0.0 &&
      hslGreenHue == 0.0 && hslGreenSat == 0.0 && hslGreenLum == 0.0 &&
      hslAquaHue == 0.0 && hslAquaSat == 0.0 && hslAquaLum == 0.0 &&
      hslBlueHue == 0.0 && hslBlueSat == 0.0 && hslBlueLum == 0.0 &&
      hslPurpleHue == 0.0 && hslPurpleSat == 0.0 && hslPurpleLum == 0.0 &&
      hslMagentaHue == 0.0 && hslMagentaSat == 0.0 && hslMagentaLum == 0.0;

  bool get isColorGradingDefault =>
      cgShadowHue == 0.0 && cgShadowSat == 0.0 && cgShadowLum == 0.0 &&
      cgMidtoneHue == 0.0 && cgMidtoneSat == 0.0 && cgMidtoneLum == 0.0 &&
      cgHighlightHue == 0.0 && cgHighlightSat == 0.0 && cgHighlightLum == 0.0 &&
      cgBalance == 0.0 && cgBlending == 0.5;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AdjustmentParams &&
          runtimeType == other.runtimeType &&
          temperature == other.temperature && tint == other.tint &&
          exposure == other.exposure && contrast == other.contrast &&
          highlights == other.highlights && shadows == other.shadows &&
          whites == other.whites && blacks == other.blacks &&
          texture == other.texture && clarity == other.clarity &&
          dehaze == other.dehaze && vibrance == other.vibrance &&
          saturation == other.saturation &&
          hslRedHue == other.hslRedHue && hslRedSat == other.hslRedSat &&
          hslRedLum == other.hslRedLum &&
          hslOrangeHue == other.hslOrangeHue && hslOrangeSat == other.hslOrangeSat &&
          hslOrangeLum == other.hslOrangeLum &&
          hslYellowHue == other.hslYellowHue && hslYellowSat == other.hslYellowSat &&
          hslYellowLum == other.hslYellowLum &&
          hslGreenHue == other.hslGreenHue && hslGreenSat == other.hslGreenSat &&
          hslGreenLum == other.hslGreenLum &&
          hslAquaHue == other.hslAquaHue && hslAquaSat == other.hslAquaSat &&
          hslAquaLum == other.hslAquaLum &&
          hslBlueHue == other.hslBlueHue && hslBlueSat == other.hslBlueSat &&
          hslBlueLum == other.hslBlueLum &&
          hslPurpleHue == other.hslPurpleHue && hslPurpleSat == other.hslPurpleSat &&
          hslPurpleLum == other.hslPurpleLum &&
          hslMagentaHue == other.hslMagentaHue && hslMagentaSat == other.hslMagentaSat &&
          hslMagentaLum == other.hslMagentaLum &&
          cgShadowHue == other.cgShadowHue && cgShadowSat == other.cgShadowSat &&
          cgShadowLum == other.cgShadowLum &&
          cgMidtoneHue == other.cgMidtoneHue && cgMidtoneSat == other.cgMidtoneSat &&
          cgMidtoneLum == other.cgMidtoneLum &&
          cgHighlightHue == other.cgHighlightHue && cgHighlightSat == other.cgHighlightSat &&
          cgHighlightLum == other.cgHighlightLum &&
          cgBalance == other.cgBalance && cgBlending == other.cgBlending &&
          softFocus == other.softFocus && filmBlur == other.filmBlur;

  Map<String, double> toMap() {
    final map = <String, double>{
      'temperature': temperature, 'tint': tint, 'exposure': exposure,
      'contrast': contrast, 'highlights': highlights, 'shadows': shadows,
      'whites': whites, 'blacks': blacks, 'texture': texture,
      'clarity': clarity, 'dehaze': dehaze, 'vibrance': vibrance,
      'saturation': saturation,
      'hslRedHue': hslRedHue, 'hslRedSat': hslRedSat, 'hslRedLum': hslRedLum,
      'hslOrangeHue': hslOrangeHue, 'hslOrangeSat': hslOrangeSat, 'hslOrangeLum': hslOrangeLum,
      'hslYellowHue': hslYellowHue, 'hslYellowSat': hslYellowSat, 'hslYellowLum': hslYellowLum,
      'hslGreenHue': hslGreenHue, 'hslGreenSat': hslGreenSat, 'hslGreenLum': hslGreenLum,
      'hslAquaHue': hslAquaHue, 'hslAquaSat': hslAquaSat, 'hslAquaLum': hslAquaLum,
      'hslBlueHue': hslBlueHue, 'hslBlueSat': hslBlueSat, 'hslBlueLum': hslBlueLum,
      'hslPurpleHue': hslPurpleHue, 'hslPurpleSat': hslPurpleSat, 'hslPurpleLum': hslPurpleLum,
      'hslMagentaHue': hslMagentaHue, 'hslMagentaSat': hslMagentaSat, 'hslMagentaLum': hslMagentaLum,
      'cgShadowHue': cgShadowHue, 'cgShadowSat': cgShadowSat, 'cgShadowLum': cgShadowLum,
      'cgMidtoneHue': cgMidtoneHue, 'cgMidtoneSat': cgMidtoneSat, 'cgMidtoneLum': cgMidtoneLum,
      'cgHighlightHue': cgHighlightHue, 'cgHighlightSat': cgHighlightSat, 'cgHighlightLum': cgHighlightLum,
      'cgBalance': cgBalance, 'cgBlending': cgBlending,
      'softFocus': softFocus,
      'filmBlur': filmBlur,
    };
    // Remove default values to keep JSON small
    const defaults = AdjustmentParams();
    map.removeWhere((key, value) {
      switch (key) {
        case 'contrast': return value == defaults.contrast;
        case 'saturation': return value == defaults.saturation;
        case 'cgBlending': return value == defaults.cgBlending;
        default: return value == 0.0;
      }
    });
    return map;
  }

  factory AdjustmentParams.fromMap(Map<String, dynamic> map) {
    double v(String key, [double defaultValue = 0.0]) =>
        (map[key] as num?)?.toDouble() ?? defaultValue;
    return AdjustmentParams(
      temperature: v('temperature'), tint: v('tint'), exposure: v('exposure'),
      contrast: v('contrast', 1.0), highlights: v('highlights'), shadows: v('shadows'),
      whites: v('whites'), blacks: v('blacks'), texture: v('texture'),
      clarity: v('clarity'), dehaze: v('dehaze'), vibrance: v('vibrance'),
      saturation: v('saturation', 1.0),
      hslRedHue: v('hslRedHue'), hslRedSat: v('hslRedSat'), hslRedLum: v('hslRedLum'),
      hslOrangeHue: v('hslOrangeHue'), hslOrangeSat: v('hslOrangeSat'), hslOrangeLum: v('hslOrangeLum'),
      hslYellowHue: v('hslYellowHue'), hslYellowSat: v('hslYellowSat'), hslYellowLum: v('hslYellowLum'),
      hslGreenHue: v('hslGreenHue'), hslGreenSat: v('hslGreenSat'), hslGreenLum: v('hslGreenLum'),
      hslAquaHue: v('hslAquaHue'), hslAquaSat: v('hslAquaSat'), hslAquaLum: v('hslAquaLum'),
      hslBlueHue: v('hslBlueHue'), hslBlueSat: v('hslBlueSat'), hslBlueLum: v('hslBlueLum'),
      hslPurpleHue: v('hslPurpleHue'), hslPurpleSat: v('hslPurpleSat'), hslPurpleLum: v('hslPurpleLum'),
      hslMagentaHue: v('hslMagentaHue'), hslMagentaSat: v('hslMagentaSat'), hslMagentaLum: v('hslMagentaLum'),
      cgShadowHue: v('cgShadowHue'), cgShadowSat: v('cgShadowSat'), cgShadowLum: v('cgShadowLum'),
      cgMidtoneHue: v('cgMidtoneHue'), cgMidtoneSat: v('cgMidtoneSat'), cgMidtoneLum: v('cgMidtoneLum'),
      cgHighlightHue: v('cgHighlightHue'), cgHighlightSat: v('cgHighlightSat'), cgHighlightLum: v('cgHighlightLum'),
      cgBalance: v('cgBalance'), cgBlending: v('cgBlending', 0.5),
      softFocus: v('softFocus'),
      filmBlur: v('filmBlur'),
    );
  }

  @override
  int get hashCode => Object.hash(
        Object.hash(temperature, tint, exposure, contrast,
            highlights, shadows, whites, blacks),
        Object.hash(texture, clarity, dehaze, vibrance, saturation),
        Object.hash(hslRedHue, hslRedSat, hslRedLum,
            hslOrangeHue, hslOrangeSat, hslOrangeLum),
        Object.hash(hslYellowHue, hslYellowSat, hslYellowLum,
            hslGreenHue, hslGreenSat, hslGreenLum),
        Object.hash(hslAquaHue, hslAquaSat, hslAquaLum,
            hslBlueHue, hslBlueSat, hslBlueLum),
        Object.hash(hslPurpleHue, hslPurpleSat, hslPurpleLum,
            hslMagentaHue, hslMagentaSat, hslMagentaLum),
        Object.hash(cgShadowHue, cgShadowSat, cgShadowLum,
            cgMidtoneHue, cgMidtoneSat, cgMidtoneLum),
        Object.hash(cgHighlightHue, cgHighlightSat, cgHighlightLum,
            cgBalance, cgBlending, softFocus, filmBlur),
      );
}
