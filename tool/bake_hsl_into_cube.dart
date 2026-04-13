// ignore_for_file: avoid_print
// Bakes per-color HSL adjustments into an existing .cube LUT file.
///
/// Usage:
///   dart run tool/bake_hsl_into_cube.dart assets/luts/Cherry_Blossom.cube \
///       --orangeSat=-0.035 --orangeLum=0.06
///
/// Values are in shader-internal format (not UI slider values).
/// UI → internal conversion: value / 100.0 * 0.5
///   e.g. slider -7  → -7/100*0.5  = -0.035
///   e.g. slider +12 → 12/100*0.5  = +0.06
import 'dart:io';
import 'dart:math' as math;

// ---------------------------------------------------------------------------
// Per-color HSL adjustment values (8 colors × 3 axes)
// Index: 0=Red, 1=Orange, 2=Yellow, 3=Green, 4=Aqua, 5=Blue, 6=Purple, 7=Magenta
// ---------------------------------------------------------------------------
final List<double> hslHue = List.filled(8, 0.0);
final List<double> hslSat = List.filled(8, 0.0);
final List<double> hslLum = List.filled(8, 0.0);

void main(List<String> args) {
  if (args.isEmpty) {
    print('Usage: dart run tool/bake_hsl_into_cube.dart <cube_file> [options]');
    print('Options:');
    print('  --redHue=, --redSat=, --redLum=');
    print('  --orangeHue=, --orangeSat=, --orangeLum=');
    print('  --yellowHue=, --yellowSat=, --yellowLum=');
    print('  --greenHue=, --greenSat=, --greenLum=');
    print('  --aquaHue=, --aquaSat=, --aquaLum=');
    print('  --blueHue=, --blueSat=, --blueLum=');
    print('  --purpleHue=, --purpleSat=, --purpleLum=');
    print('  --magentaHue=, --magentaSat=, --magentaLum=');
    print('');
    print('Values are in shader-internal format.');
    print('UI slider → internal: value / 100.0 * 0.5');
    exit(1);
  }

  final cubePath = args[0];
  final file = File(cubePath);
  if (!file.existsSync()) {
    print('Error: File not found: $cubePath');
    exit(1);
  }

  // Parse CLI arguments
  final colorNames = [
    'red', 'orange', 'yellow', 'green', 'aqua', 'blue', 'purple', 'magenta'
  ];
  for (final arg in args.skip(1)) {
    for (int i = 0; i < colorNames.length; i++) {
      final name = colorNames[i];
      if (arg.startsWith('--${name}Hue=')) {
        hslHue[i] = double.parse(arg.split('=')[1]);
      } else if (arg.startsWith('--${name}Sat=')) {
        hslSat[i] = double.parse(arg.split('=')[1]);
      } else if (arg.startsWith('--${name}Lum=')) {
        hslLum[i] = double.parse(arg.split('=')[1]);
      }
    }
  }

  // Print what we're applying
  print('Baking HSL adjustments into: $cubePath');
  for (int i = 0; i < 8; i++) {
    if (hslHue[i] != 0 || hslSat[i] != 0 || hslLum[i] != 0) {
      print(
          '  ${colorNames[i]}: hue=${hslHue[i]}, sat=${hslSat[i]}, lum=${hslLum[i]}');
    }
  }

  // Parse .cube file
  final lines = file.readAsLinesSync();
  final headerLines = <String>[];
  final dataLines = <List<double>>[];
  int lutSize = 0;

  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      headerLines.add(line);
      continue;
    }
    if (trimmed.startsWith('#') ||
        trimmed.startsWith('TITLE') ||
        trimmed.startsWith('LUT_3D_SIZE') ||
        trimmed.startsWith('DOMAIN_MIN') ||
        trimmed.startsWith('DOMAIN_MAX')) {
      headerLines.add(line);
      if (trimmed.startsWith('LUT_3D_SIZE')) {
        lutSize = int.parse(trimmed.split(RegExp(r'\s+')).last);
      }
      continue;
    }

    // Try to parse as data line (3 floats)
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length == 3) {
      try {
        final r = double.parse(parts[0]);
        final g = double.parse(parts[1]);
        final b = double.parse(parts[2]);
        dataLines.add([r, g, b]);
      } catch (_) {
        headerLines.add(line);
      }
    } else {
      headerLines.add(line);
    }
  }

  final expectedEntries = lutSize * lutSize * lutSize;
  print('LUT size: $lutSize (${dataLines.length} entries, expected $expectedEntries)');

  if (dataLines.length != expectedEntries) {
    print('Error: Entry count mismatch!');
    exit(1);
  }

  // Process each LUT entry
  int modifiedCount = 0;
  for (int i = 0; i < dataLines.length; i++) {
    final entry = dataLines[i];
    final result = applyPerColorHSL(entry[0], entry[1], entry[2]);
    if ((result[0] - entry[0]).abs() > 1e-7 ||
        (result[1] - entry[1]).abs() > 1e-7 ||
        (result[2] - entry[2]).abs() > 1e-7) {
      modifiedCount++;
    }
    dataLines[i] = result;
  }

  print('Modified $modifiedCount / ${dataLines.length} entries');

  // Write output
  final output = StringBuffer();
  for (final h in headerLines) {
    output.writeln(h);
  }
  for (final entry in dataLines) {
    output.writeln(
        '${entry[0].toStringAsFixed(6)} ${entry[1].toStringAsFixed(6)} ${entry[2].toStringAsFixed(6)}');
  }

  file.writeAsStringSync(output.toString());
  print('Done! Saved to: $cubePath');
}

// ---------------------------------------------------------------------------
// Per-Color HSL processing (mirrors CpuFilterProcessor._applyPerColorHSL)
// ---------------------------------------------------------------------------
List<double> applyPerColorHSL(double r, double g, double b) {
  final hsl = rgb2hsl(r, g, b);
  final double sat = hsl[1];

  // Skip very desaturated pixels — HSL hue is unreliable near gray
  if (sat < 0.02) return [r, g, b];

  double hDeg = hsl[0] * 360.0;
  if (hDeg >= 360.0) hDeg -= 360.0;

  // Find adjacent pair and blend weight
  int loIdx, hiIdx;
  double blend;

  if (hDeg < 30.0) {
    loIdx = 0;
    hiIdx = 1;
    blend = hDeg / 30.0;
  } else if (hDeg < 60.0) {
    loIdx = 1;
    hiIdx = 2;
    blend = (hDeg - 30.0) / 30.0;
  } else if (hDeg < 120.0) {
    loIdx = 2;
    hiIdx = 3;
    blend = (hDeg - 60.0) / 60.0;
  } else if (hDeg < 180.0) {
    loIdx = 3;
    hiIdx = 4;
    blend = (hDeg - 120.0) / 60.0;
  } else if (hDeg < 240.0) {
    loIdx = 4;
    hiIdx = 5;
    blend = (hDeg - 180.0) / 60.0;
  } else if (hDeg < 270.0) {
    loIdx = 5;
    hiIdx = 6;
    blend = (hDeg - 240.0) / 30.0;
  } else if (hDeg < 330.0) {
    loIdx = 6;
    hiIdx = 7;
    blend = (hDeg - 270.0) / 60.0;
  } else {
    loIdx = 7;
    hiIdx = 0;
    blend = (hDeg - 330.0) / 30.0;
  }

  // Smoothstep for smoother transitions at segment boundaries
  blend = blend * blend * (3.0 - 2.0 * blend);

  final wLo = 1.0 - blend;
  final wHi = blend;

  // Get adjustments for the two neighboring colors
  final hueShift = hslHue[loIdx] * wLo + hslHue[hiIdx] * wHi;
  final satShift = hslSat[loIdx] * wLo + hslSat[hiIdx] * wHi;
  final lumShift = hslLum[loIdx] * wLo + hslLum[hiIdx] * wHi;

  // Skip if no adjustment applies to this hue region
  if (hueShift.abs() < 1e-7 && satShift.abs() < 1e-7 && lumShift.abs() < 1e-7) {
    return [r, g, b];
  }

  double h = hsl[0], s = hsl[1], l = hsl[2];

  // Apply hue shift (additive)
  h = (h + hueShift) % 1.0;
  if (h < 0.0) h += 1.0;

  // Apply saturation — multiplicative for natural Lightroom-like behavior
  // satShift range: -0.5 to +0.5 → multiplier: 0.0 to 2.0
  s = (s * (1.0 + satShift * 2.0)).clamp(0.0, 1.0);

  // Apply luminance shift
  l = (l + lumShift).clamp(0.0, 1.0);

  final result = hsl2rgb(h, s, l);

  // Note: post-HSL de-banding is skipped for LUT baking since we're
  // processing mathematical LUT entries, not pixel data with quantization.

  // Smooth blend by original saturation — protect near-gray pixels
  final weight = smoothstep(0.02, 0.15, sat);
  return [
    (r + (result[0] - r) * weight).clamp(0.0, 1.0),
    (g + (result[1] - g) * weight).clamp(0.0, 1.0),
    (b + (result[2] - b) * weight).clamp(0.0, 1.0),
  ];
}

// ---------------------------------------------------------------------------
// Color space conversions (mirrors CpuFilterProcessor)
// ---------------------------------------------------------------------------
List<double> rgb2hsl(double r, double g, double b) {
  final cmax = math.max(math.max(r, g), b);
  final cmin = math.min(math.min(r, g), b);
  final delta = cmax - cmin;

  final l = (cmax + cmin) * 0.5;
  double s = 0.0;
  double h = 0.0;

  if (delta > 0.001) {
    s = (l < 0.5) ? delta / (cmax + cmin) : delta / (2.0 - cmax - cmin);

    if (cmax == r) {
      h = ((g - b) / delta) % 6.0;
    } else if (cmax == g) {
      h = (b - r) / delta + 2.0;
    } else {
      h = (r - g) / delta + 4.0;
    }
    h /= 6.0;
    if (h < 0.0) h += 1.0;
  }

  return [h, s, l];
}

double hue2rgb(double p, double q, double t) {
  if (t < 0.0) t += 1.0;
  if (t > 1.0) t -= 1.0;
  if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
  if (t < 1.0 / 2.0) return q;
  if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
  return p;
}

List<double> hsl2rgb(double h, double s, double l) {
  if (s < 0.001) {
    return [l, l, l];
  }

  final q = (l < 0.5) ? l * (1.0 + s) : l + s - l * s;
  final p = 2.0 * l - q;

  final r = hue2rgb(p, q, h + 1.0 / 3.0);
  final g = hue2rgb(p, q, h);
  final b = hue2rgb(p, q, h - 1.0 / 3.0);

  return [r, g, b];
}

double smoothstep(double edge0, double edge1, double x) {
  final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}
