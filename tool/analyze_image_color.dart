// ignore_for_file: avoid_print
import 'dart:io';
import 'dart:math' as math;
import 'package:image/image.dart' as img;

/// Analyzes an image's color characteristics and outputs
/// recommended AdjustmentParams values.
void main(List<String> args) {
  if (args.isEmpty) {
    print('Usage: dart run tool/analyze_image_color.dart <image_path>');
    exit(1);
  }

  final file = File(args[0]);
  if (!file.existsSync()) {
    print('File not found: ${args[0]}');
    exit(1);
  }

  print('Loading image...');
  final bytes = file.readAsBytesSync();
  final image = img.decodeImage(bytes);
  if (image == null) {
    print('Failed to decode image');
    exit(1);
  }

  print('Image: ${image.width}x${image.height}');
  print('');

  // Sample pixels (every Nth pixel for speed)
  final step = math.max(1, (image.width * image.height) ~/ 500000);

  double totalR = 0, totalG = 0, totalB = 0;
  double totalH = 0, totalS = 0, totalL = 0;
  int count = 0;

  // Histogram bins
  final histR = List<int>.filled(256, 0);
  final histG = List<int>.filled(256, 0);
  final histB = List<int>.filled(256, 0);
  final histLum = List<int>.filled(256, 0);

  // Shadow/Midtone/Highlight accumulators
  double shadowR = 0, shadowG = 0, shadowB = 0;
  int shadowCount = 0;
  double midR = 0, midG = 0, midB = 0;
  int midCount = 0;
  double highR = 0, highG = 0, highB = 0;
  int highCount = 0;

  // HSL per-channel accumulators for specific hue ranges
  // Red, Orange, Yellow, Green, Aqua, Blue, Purple, Magenta
  final hslSatAcc = List<double>.filled(8, 0);
  final hslLumAcc = List<double>.filled(8, 0);
  final hslCount = List<int>.filled(8, 0);

  for (int y = 0; y < image.height; y += step) {
    for (int x = 0; x < image.width; x += step) {
      final pixel = image.getPixel(x, y);
      final r = pixel.r.toDouble() / 255.0;
      final g = pixel.g.toDouble() / 255.0;
      final b = pixel.b.toDouble() / 255.0;

      final ri = (r * 255).round().clamp(0, 255);
      final gi = (g * 255).round().clamp(0, 255);
      final bi = (b * 255).round().clamp(0, 255);

      totalR += r;
      totalG += g;
      totalB += b;

      histR[ri]++;
      histG[gi]++;
      histB[bi]++;

      // Luminance
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final lumI = (lum * 255).round().clamp(0, 255);
      histLum[lumI]++;

      // HSL
      final hsl = _rgbToHsl(r, g, b);
      totalH += hsl[0];
      totalS += hsl[1];
      totalL += hsl[2];

      // Zone classification
      if (lum < 0.25) {
        shadowR += r; shadowG += g; shadowB += b;
        shadowCount++;
      } else if (lum < 0.75) {
        midR += r; midG += g; midB += b;
        midCount++;
      } else {
        highR += r; highG += g; highB += b;
        highCount++;
      }

      // Per-color HSL
      if (hsl[1] > 0.05) { // Only count saturated pixels
        final hue = hsl[0] * 360;
        final colorIdx = _hueToColorIndex(hue);
        if (colorIdx >= 0) {
          hslSatAcc[colorIdx] += hsl[1];
          hslLumAcc[colorIdx] += hsl[2];
          hslCount[colorIdx]++;
        }
      }

      count++;
    }
  }

  // Averages
  final avgR = totalR / count;
  final avgG = totalG / count;
  final avgB = totalB / count;
  final avgH = totalH / count;
  final avgS = totalS / count;
  final avgL = totalL / count;

  print('=== Color Statistics ===');
  print('Average RGB: (${(avgR*255).toStringAsFixed(1)}, ${(avgG*255).toStringAsFixed(1)}, ${(avgB*255).toStringAsFixed(1)})');
  print('Average RGB normalized: (${avgR.toStringAsFixed(3)}, ${avgG.toStringAsFixed(3)}, ${avgB.toStringAsFixed(3)})');
  print('Average HSL: H=${(avgH*360).toStringAsFixed(1)}, S=${(avgS*100).toStringAsFixed(1)}%, L=${(avgL*100).toStringAsFixed(1)}%');
  print('Sampled pixels: $count');
  print('');

  // Temperature analysis (warm-cool balance)
  // Warm: more R, less B. Cool: less R, more B.
  final warmCoolRatio = (avgR - avgB);
  print('=== Temperature Analysis ===');
  print('R-B difference: ${warmCoolRatio.toStringAsFixed(4)} (positive=warm, negative=cool)');
  print('R-G difference: ${(avgR - avgG).toStringAsFixed(4)}');
  print('G-B difference: ${(avgG - avgB).toStringAsFixed(4)}');
  print('');

  // Contrast analysis (standard deviation of luminance)
  double lumVariance = 0;
  int lumTotal = 0;
  for (int i = 0; i < 256; i++) {
    lumTotal += histLum[i];
  }
  double lumMean = 0;
  for (int i = 0; i < 256; i++) {
    lumMean += i * histLum[i];
  }
  lumMean /= lumTotal;
  for (int i = 0; i < 256; i++) {
    lumVariance += (i - lumMean) * (i - lumMean) * histLum[i];
  }
  lumVariance /= lumTotal;
  final lumStdDev = math.sqrt(lumVariance);

  print('=== Contrast/Exposure Analysis ===');
  print('Luminance mean: ${lumMean.toStringAsFixed(1)} / 255');
  print('Luminance StdDev: ${lumStdDev.toStringAsFixed(1)} (higher = more contrast)');

  // Find min/max non-zero luminance (for blacks/whites analysis)
  int minLum = 0, maxLum = 255;
  for (int i = 0; i < 256; i++) {
    if (histLum[i] > lumTotal * 0.001) { minLum = i; break; }
  }
  for (int i = 255; i >= 0; i--) {
    if (histLum[i] > lumTotal * 0.001) { maxLum = i; break; }
  }
  print('Black point (0.1%): $minLum / 255');
  print('White point (0.1%): $maxLum / 255');
  print('');

  // Shadow/Highlight tone analysis
  print('=== Zone Color Analysis ===');
  if (shadowCount > 0) {
    print('Shadows avg RGB: (${(shadowR/shadowCount*255).toStringAsFixed(1)}, ${(shadowG/shadowCount*255).toStringAsFixed(1)}, ${(shadowB/shadowCount*255).toStringAsFixed(1)})');
    final sHsl = _rgbToHsl(shadowR/shadowCount, shadowG/shadowCount, shadowB/shadowCount);
    print('Shadows avg HSL: H=${(sHsl[0]*360).toStringAsFixed(1)}, S=${(sHsl[1]*100).toStringAsFixed(1)}%, L=${(sHsl[2]*100).toStringAsFixed(1)}%');
  }
  if (midCount > 0) {
    print('Midtones avg RGB: (${(midR/midCount*255).toStringAsFixed(1)}, ${(midG/midCount*255).toStringAsFixed(1)}, ${(midB/midCount*255).toStringAsFixed(1)})');
    final mHsl = _rgbToHsl(midR/midCount, midG/midCount, midB/midCount);
    print('Midtones avg HSL: H=${(mHsl[0]*360).toStringAsFixed(1)}, S=${(mHsl[1]*100).toStringAsFixed(1)}%, L=${(mHsl[2]*100).toStringAsFixed(1)}%');
  }
  if (highCount > 0) {
    print('Highlights avg RGB: (${(highR/highCount*255).toStringAsFixed(1)}, ${(highG/highCount*255).toStringAsFixed(1)}, ${(highB/highCount*255).toStringAsFixed(1)})');
    final hHsl = _rgbToHsl(highR/highCount, highG/highCount, highB/highCount);
    print('Highlights avg HSL: H=${(hHsl[0]*360).toStringAsFixed(1)}, S=${(hHsl[1]*100).toStringAsFixed(1)}%, L=${(hHsl[2]*100).toStringAsFixed(1)}%');
  }
  print('Pixel distribution: Shadow=$shadowCount (${(shadowCount*100/count).toStringAsFixed(1)}%), Mid=$midCount (${(midCount*100/count).toStringAsFixed(1)}%), High=$highCount (${(highCount*100/count).toStringAsFixed(1)}%)');
  print('');

  // Per-color saturation analysis
  print('=== Per-Color HSL Analysis ===');
  final colorNames = ['Red', 'Orange', 'Yellow', 'Green', 'Aqua', 'Blue', 'Purple', 'Magenta'];
  for (int i = 0; i < 8; i++) {
    if (hslCount[i] > 0) {
      print('${colorNames[i]}: count=${hslCount[i]} (${(hslCount[i]*100/count).toStringAsFixed(1)}%), '
            'avgSat=${(hslSatAcc[i]/hslCount[i]*100).toStringAsFixed(1)}%, '
            'avgLum=${(hslLumAcc[i]/hslCount[i]*100).toStringAsFixed(1)}%');
    } else {
      print('${colorNames[i]}: no pixels');
    }
  }
  print('');

  // ===================================================
  // Compute recommended adjustment values
  // ===================================================
  print('=== RECOMMENDED ADJUSTMENT VALUES (UI -100 to +100) ===');
  print('');

  // Temperature: Based on R-B balance
  // Neutral image has R-B ≈ 0. Positive = warm.
  // Scale: UI ±100 → shader ±0.5
  // Image warmCoolRatio is typically 0-0.1 for warm images
  final tempUI = (warmCoolRatio * 300).clamp(-100.0, 100.0);
  print('Temperature: ${tempUI.toStringAsFixed(0)} (shader: ${(tempUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Tint: Based on G deviation (magenta = less G, green = more G)
  final neutralG = (avgR + avgB) / 2;
  final tintRatio = (neutralG - avgG) * 300;
  final tintUI = tintRatio.clamp(-100.0, 100.0);
  print('Tint: ${tintUI.toStringAsFixed(0)} (shader: ${(tintUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Exposure: Based on luminance mean vs neutral (127.5)
  // A perfectly exposed image has mean ≈ 127.5
  // UI ±100 → shader ±2.0 stops
  final expOffset = (lumMean - 127.5) / 127.5; // -1 to +1
  final expUI = (expOffset * 50).clamp(-100.0, 100.0); // Scale down
  print('Exposure: ${expUI.toStringAsFixed(0)} (shader: ${(expUI / 100.0 * 2.0).toStringAsFixed(3)})');

  // Contrast: Based on luminance StdDev
  // Normal contrast image: stddev ≈ 55-65
  // Low contrast: stddev < 45, High contrast: stddev > 75
  final contrastOffset = (lumStdDev - 60) / 60;
  final contrastUI = (contrastOffset * 50).clamp(-100.0, 100.0);
  print('Contrast: ${contrastUI.toStringAsFixed(0)} (shader: ${(1.0 + contrastUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Shadows: Based on black point lifting
  // If minLum > 10, shadows are lifted
  final shadowsUI = ((minLum - 5) / 255.0 * 200).clamp(-100.0, 100.0);
  print('Shadows: ${shadowsUI.toStringAsFixed(0)} (shader: ${(shadowsUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Blacks: Similar to shadows but more about the very bottom
  final blacksUI = ((minLum - 3) / 255.0 * 150).clamp(-100.0, 100.0);
  print('Blacks: ${blacksUI.toStringAsFixed(0)} (shader: ${(blacksUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Highlights: Based on white point compression
  final highlightsUI = ((maxLum - 250) / 255.0 * 200).clamp(-100.0, 100.0);
  print('Highlights: ${highlightsUI.toStringAsFixed(0)} (shader: ${(highlightsUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Whites
  final whitesUI = ((maxLum - 245) / 255.0 * 150).clamp(-100.0, 100.0);
  print('Whites: ${whitesUI.toStringAsFixed(0)} (shader: ${(whitesUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Saturation: Based on average saturation
  // Normal image saturation: ~30-50%
  final satNormal = 0.40; // reference
  final satOffset = (avgS - satNormal) / satNormal;
  final satUI = (satOffset * 60).clamp(-100.0, 100.0);
  print('Saturation: ${satUI.toStringAsFixed(0)} (shader: ${(1.0 + satUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Vibrance: adaptive saturation (affects less saturated colors more)
  final vibUI = (satUI * 0.7).clamp(-100.0, 100.0);
  print('Vibrance: ${vibUI.toStringAsFixed(0)} (shader: ${(vibUI / 100.0 * 0.5).toStringAsFixed(3)})');

  // Dehaze: negative = more haze/dreamy
  final dehazeUI = ((lumStdDev - 60) / 60 * -20).clamp(-100.0, 100.0);
  print('Dehaze: ${dehazeUI.toStringAsFixed(0)} (shader: ${(dehazeUI / 100.0 * 0.5).toStringAsFixed(3)})');

  print('Clarity: 0');
  print('Texture: 0');
  print('');

  // Color Grading
  print('=== COLOR GRADING (UI values) ===');
  if (shadowCount > 0) {
    final sHsl = _rgbToHsl(shadowR/shadowCount, shadowG/shadowCount, shadowB/shadowCount);
    print('Shadow Hue: ${(sHsl[0]*360).toStringAsFixed(0)} (shader: ${sHsl[0].toStringAsFixed(3)})');
    print('Shadow Sat: ${(sHsl[1]*100).toStringAsFixed(0)} (shader: ${sHsl[1].toStringAsFixed(3)})');
  }
  if (highCount > 0) {
    final hHsl = _rgbToHsl(highR/highCount, highG/highCount, highB/highCount);
    print('Highlight Hue: ${(hHsl[0]*360).toStringAsFixed(0)} (shader: ${hHsl[0].toStringAsFixed(3)})');
    print('Highlight Sat: ${(hHsl[1]*100).toStringAsFixed(0)} (shader: ${hHsl[1].toStringAsFixed(3)})');
  }
}

int _hueToColorIndex(double hue) {
  // Map hue (0-360) to color index
  if (hue < 15 || hue >= 345) return 0; // Red
  if (hue < 45) return 1; // Orange
  if (hue < 75) return 2; // Yellow
  if (hue < 165) return 3; // Green
  if (hue < 195) return 4; // Aqua
  if (hue < 255) return 5; // Blue
  if (hue < 285) return 6; // Purple
  if (hue < 345) return 7; // Magenta
  return 0;
}

List<double> _rgbToHsl(double r, double g, double b) {
  final max = math.max(r, math.max(g, b));
  final min = math.min(r, math.min(g, b));
  final l = (max + min) / 2;

  if (max == min) return [0.0, 0.0, l];

  final d = max - min;
  final s = l > 0.5 ? d / (2.0 - max - min) : d / (max + min);

  double h;
  if (max == r) {
    h = (g - b) / d + (g < b ? 6 : 0);
  } else if (max == g) {
    h = (b - r) / d + 2;
  } else {
    h = (r - g) / d + 4;
  }
  h /= 6.0;

  return [h, s, l];
}
