import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';

/// Manages loading and configuring the LUT-based fragment shader.
class LutShaderManager {
  ui.FragmentProgram? _program;
  ui.FragmentShader? _shader;

  bool get isLoaded => _program != null;
  ui.FragmentShader? get shader => _shader;

  Future<void> load() async {
    if (_program != null) return;
    _program = await ui.FragmentProgram.fromAsset('shaders/lut_filter.frag');
    _shader = _program!.fragmentShader();
  }

  /// Configures the shader with all 60 uniforms + 2 samplers.
  void configure({
    required Size size,
    required double strength,
    required ui.Image inputImage,
    ui.Image? lutTexture,
    int lutSize = 0,
    double grainAmount = 0.0,
    double grainSize = 25.0,
    double grainFrequency = 50.0,
    double originalWidth = 0.0,
    AdjustmentParams adjustments = const AdjustmentParams(),
  }) {
    final shader = _shader;
    if (shader == null) {
      throw StateError('LutShaderManager.load() must be called before configure().');
    }

    // uPack0: Size.x, Size.y, Strength, LutSize
    shader.setFloat(0, size.width);
    shader.setFloat(1, size.height);
    shader.setFloat(2, strength);
    shader.setFloat(3, lutSize.toDouble());

    // uPack1: Temperature, Tint, Exposure, Contrast
    shader.setFloat(4, adjustments.temperature);
    shader.setFloat(5, adjustments.tint);
    shader.setFloat(6, adjustments.exposure);
    shader.setFloat(7, adjustments.contrast);

    // uPack2: Highlights, Shadows, Whites, Blacks
    shader.setFloat(8, adjustments.highlights);
    shader.setFloat(9, adjustments.shadows);
    shader.setFloat(10, adjustments.whites);
    shader.setFloat(11, adjustments.blacks);

    // uPack3: Texture, Clarity, Dehaze, Vibrance
    shader.setFloat(12, adjustments.texture);
    shader.setFloat(13, adjustments.clarity);
    shader.setFloat(14, adjustments.dehaze);
    shader.setFloat(15, adjustments.vibrance);

    // uPack4: Saturation, GrainAmount, GrainSize, GrainFreq
    shader.setFloat(16, adjustments.saturation);
    shader.setFloat(17, grainAmount);
    shader.setFloat(18, grainSize);
    shader.setFloat(19, grainFrequency);

    // uPack5: OriginalWidth, HslRedHue, HslRedSat, HslRedLum
    shader.setFloat(20, originalWidth);
    shader.setFloat(21, adjustments.hslRedHue);
    shader.setFloat(22, adjustments.hslRedSat);
    shader.setFloat(23, adjustments.hslRedLum);

    // uPack6: HslOrangeHue, HslOrangeSat, HslOrangeLum, HslYellowHue
    shader.setFloat(24, adjustments.hslOrangeHue);
    shader.setFloat(25, adjustments.hslOrangeSat);
    shader.setFloat(26, adjustments.hslOrangeLum);
    shader.setFloat(27, adjustments.hslYellowHue);

    // uPack7: HslYellowSat, HslYellowLum, HslGreenHue, HslGreenSat
    shader.setFloat(28, adjustments.hslYellowSat);
    shader.setFloat(29, adjustments.hslYellowLum);
    shader.setFloat(30, adjustments.hslGreenHue);
    shader.setFloat(31, adjustments.hslGreenSat);

    // uPack8: HslGreenLum, HslAquaHue, HslAquaSat, HslAquaLum
    shader.setFloat(32, adjustments.hslGreenLum);
    shader.setFloat(33, adjustments.hslAquaHue);
    shader.setFloat(34, adjustments.hslAquaSat);
    shader.setFloat(35, adjustments.hslAquaLum);

    // uPack9: HslBlueHue, HslBlueSat, HslBlueLum, HslPurpleHue
    shader.setFloat(36, adjustments.hslBlueHue);
    shader.setFloat(37, adjustments.hslBlueSat);
    shader.setFloat(38, adjustments.hslBlueLum);
    shader.setFloat(39, adjustments.hslPurpleHue);

    // uPack10: HslPurpleSat, HslPurpleLum, HslMagentaHue, HslMagentaSat
    shader.setFloat(40, adjustments.hslPurpleSat);
    shader.setFloat(41, adjustments.hslPurpleLum);
    shader.setFloat(42, adjustments.hslMagentaHue);
    shader.setFloat(43, adjustments.hslMagentaSat);

    // uPack11: HslMagentaLum, CgShadowHue, CgShadowSat, CgShadowLum
    shader.setFloat(44, adjustments.hslMagentaLum);
    shader.setFloat(45, adjustments.cgShadowHue);
    shader.setFloat(46, adjustments.cgShadowSat);
    shader.setFloat(47, adjustments.cgShadowLum);

    // uPack12: CgMidtoneHue, CgMidtoneSat, CgMidtoneLum, CgHighlightHue
    shader.setFloat(48, adjustments.cgMidtoneHue);
    shader.setFloat(49, adjustments.cgMidtoneSat);
    shader.setFloat(50, adjustments.cgMidtoneLum);
    shader.setFloat(51, adjustments.cgHighlightHue);

    // uPack13: CgHighlightSat, CgHighlightLum, CgBalance, CgBlending
    shader.setFloat(52, adjustments.cgHighlightSat);
    shader.setFloat(53, adjustments.cgHighlightLum);
    shader.setFloat(54, adjustments.cgBalance);
    shader.setFloat(55, adjustments.cgBlending);

    // uPack14: SoftFocus, FilmBlur, (reserved), (reserved)
    shader.setFloat(56, adjustments.softFocus);
    shader.setFloat(57, adjustments.filmBlur);
    shader.setFloat(58, 0.0);
    shader.setFloat(59, 0.0);

    // Samplers
    shader.setImageSampler(0, inputImage);
    shader.setImageSampler(1, lutTexture ?? inputImage);
  }

  void dispose() {
    _shader?.dispose();
    _shader = null;
    _program = null;
  }
}
