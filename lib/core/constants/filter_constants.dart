/// Default values and ranges for filter adjustments.
class FilterConstants {
  FilterConstants._();

  // LUT settings
  static const int lutSize = 64;
  static const int tilesPerRow = 8;
  static const int textureSize = 512;

  // Filter intensity
  static const double defaultIntensity = 1.0;
  static const double minIntensity = 0.0;
  static const double maxIntensity = 1.0;

  // ===========================================================================
  // Slider sensitivity scales
  // ===========================================================================

  static const double temperatureScale = 0.5;
  static const double tintScale = 0.5;
  static const double exposureScale = 2.0;  // ±2 stops
  static const double contrastScale = 0.5;
  static const double highlightsScale = 0.5;
  static const double shadowsScale = 0.5;
  static const double whitesScale = 0.5;
  static const double blacksScale = 0.5;
  static const double textureScale = 0.5;
  static const double clarityScale = 0.5;
  static const double dehazeScale = 0.5;
  static const double vibranceScale = 0.5;
  static const double saturationScale = 0.5;
  static const double hslHueScale = 30.0 / 360.0; // ±30°
  static const double hslSatScale = 0.5;
  static const double hslLumScale = 0.5;
  static const double cgLumScale = 0.5;
  static const double cgBalanceScale = 0.5;

  // ===========================================================================
  // UI → Shader conversion
  // ===========================================================================

  static double temperatureToShader(double v) => v / 100.0 * temperatureScale;
  static double tintToShader(double v) => v / 100.0 * tintScale;
  static double exposureToShader(double v) => v / 100.0 * exposureScale;
  static double contrastToShader(double v) => 1.0 + v / 100.0 * contrastScale;
  static double highlightsToShader(double v) => v / 100.0 * highlightsScale;
  static double shadowsToShader(double v) => v / 100.0 * shadowsScale;
  static double whitesToShader(double v) => v / 100.0 * whitesScale;
  static double blacksToShader(double v) => v / 100.0 * blacksScale;
  static double textureToShader(double v) => v / 100.0 * textureScale;
  static double clarityToShader(double v) => v / 100.0 * clarityScale;
  static double dehazeToShader(double v) => v / 100.0 * dehazeScale;
  static double vibranceToShader(double v) => v / 100.0 * vibranceScale;
  static double saturationToShader(double v) => 1.0 + v / 100.0 * saturationScale;
  static double hslHueToShader(double v) => v / 100.0 * hslHueScale;
  static double hslSatToShader(double v) => v / 100.0 * hslSatScale;
  static double hslLumToShader(double v) => v / 100.0 * hslLumScale;
  static double cgHueToShader(double v) => v / 360.0; // 0-360 → 0-1
  static double cgSatToShader(double v) => v / 100.0; // 0-100 → 0-1
  static double cgLumToShader(double v) => v / 100.0 * cgLumScale;
  static double cgBalanceToShader(double v) => v / 100.0 * cgBalanceScale;
  static double cgBlendingToShader(double v) => v / 100.0;

  // Soft Focus: UI 0-100 → shader 0.0-0.5
  static const double softFocusScale = 0.5;
  static double softFocusToShader(double v) => v / 100.0 * softFocusScale;

  // Film Blur: UI 0-100 → shader 0.0-0.5
  static const double filmBlurScale = 0.5;
  static double filmBlurToShader(double v) => v / 100.0 * filmBlurScale;

  // ===========================================================================
  // Shader → UI reverse conversion
  // ===========================================================================

  static double temperatureToUI(double v) => v / temperatureScale * 100.0;
  static double tintToUI(double v) => v / tintScale * 100.0;
  static double exposureToUI(double v) => v / exposureScale * 100.0;
  static double contrastToUI(double v) => (v - 1.0) / contrastScale * 100.0;
  static double highlightsToUI(double v) => v / highlightsScale * 100.0;
  static double shadowsToUI(double v) => v / shadowsScale * 100.0;
  static double whitesToUI(double v) => v / whitesScale * 100.0;
  static double blacksToUI(double v) => v / blacksScale * 100.0;
  static double textureToUI(double v) => v / textureScale * 100.0;
  static double clarityToUI(double v) => v / clarityScale * 100.0;
  static double dehazeToUI(double v) => v / dehazeScale * 100.0;
  static double vibranceToUI(double v) => v / vibranceScale * 100.0;
  static double saturationToUI(double v) => (v - 1.0) / saturationScale * 100.0;
  static double hslHueToUI(double v) => v / hslHueScale * 100.0;
  static double hslSatToUI(double v) => v / hslSatScale * 100.0;
  static double hslLumToUI(double v) => v / hslLumScale * 100.0;
  static double cgHueToUI(double v) => v * 360.0;
  static double cgSatToUI(double v) => v * 100.0;
  static double cgLumToUI(double v) => v / cgLumScale * 100.0;
  static double cgBalanceToUI(double v) => v / cgBalanceScale * 100.0;
  static double cgBlendingToUI(double v) => v * 100.0;
  static double softFocusToUI(double v) => v / softFocusScale * 100.0;
  static double filmBlurToUI(double v) => v / filmBlurScale * 100.0;
}
