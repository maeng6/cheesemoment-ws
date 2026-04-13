import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';

/// CPU-based filter processor for full-resolution image export.
///
/// Uses trilinear 3D LUT lookup + user adjustments, running in an isolate.
/// Mirrors the GLSL shader pipeline exactly for consistent preview/export output.
class CpuFilterProcessor {
  CpuFilterProcessor._();

  /// Process an image with 3D LUT filter and user adjustments.
  ///
  /// When [rawPixelData], [pixelWidth], and [pixelHeight] are provided,
  /// the processor uses these raw RGBA pixels directly instead of decoding
  /// [imageBytes]. This ensures GPU preview and CPU export use identical
  /// pixel data (eliminating JPEG decoder differences).
  static Future<Uint8List> process({
    required Uint8List imageBytes,
    required List<List<double>> lutData,
    required int lutSize,
    double strength = 1.0,
    double grainAmount = 0.0,
    double grainSize = 25.0,
    double grainFrequency = 50.0,
    int originalWidth = 0,
    AdjustmentParams adjustments = const AdjustmentParams(),
    int jpegQuality = 95,
    Uint8List? rawPixelData,
    int pixelWidth = 0,
    int pixelHeight = 0,
    void Function(double progress)? onProgress,
  }) async {
    if (onProgress == null) {
      return await Isolate.run(() {
        return _processInIsolate(
          imageBytes: imageBytes,
          lutData: lutData,
          lutSize: lutSize,
          strength: strength,
          grainAmount: grainAmount,
          grainSize: grainSize,
          grainFrequency: grainFrequency,
          originalWidth: originalWidth,
          adjustments: adjustments,
          jpegQuality: jpegQuality,
          rawPixelData: rawPixelData,
          pixelWidth: pixelWidth,
          pixelHeight: pixelHeight,
        );
      });
    }

    // Use Isolate.spawn + SendPort for progress reporting
    final receivePort = ReceivePort();
    await Isolate.spawn(
      _processWithProgressEntry,
      (
        sendPort: receivePort.sendPort,
        imageBytes: imageBytes,
        lutData: lutData,
        lutSize: lutSize,
        strength: strength,
        grainAmount: grainAmount,
        grainSize: grainSize,
        grainFrequency: grainFrequency,
        originalWidth: originalWidth,
        adjustments: adjustments,
        jpegQuality: jpegQuality,
        rawPixelData: rawPixelData,
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight,
      ),
    );

    Uint8List? result;
    await for (final message in receivePort) {
      if (message is double) {
        onProgress(message);
      } else if (message is Uint8List) {
        result = message;
        receivePort.close();
      }
    }
    return result!;
  }

  /// Entry point for isolate with progress reporting.
  static void _processWithProgressEntry(
    ({
      SendPort sendPort,
      Uint8List imageBytes,
      List<List<double>> lutData,
      int lutSize,
      double strength,
      double grainAmount,
      double grainSize,
      double grainFrequency,
      int originalWidth,
      AdjustmentParams adjustments,
      int jpegQuality,
      Uint8List? rawPixelData,
      int pixelWidth,
      int pixelHeight,
    }) args,
  ) {
    final result = _processInIsolate(
      imageBytes: args.imageBytes,
      lutData: args.lutData,
      lutSize: args.lutSize,
      strength: args.strength,
      grainAmount: args.grainAmount,
      grainSize: args.grainSize,
      grainFrequency: args.grainFrequency,
      originalWidth: args.originalWidth,
      adjustments: args.adjustments,
      jpegQuality: args.jpegQuality,
      rawPixelData: args.rawPixelData,
      pixelWidth: args.pixelWidth,
      pixelHeight: args.pixelHeight,
      sendPort: args.sendPort,
    );
    args.sendPort.send(result);
  }

  /// Process adjustments only (no filter).
  static Future<Uint8List> processAdjustmentsOnly({
    required Uint8List imageBytes,
    AdjustmentParams adjustments = const AdjustmentParams(),
    double grainAmount = 0.0,
    double grainSize = 25.0,
    double grainFrequency = 50.0,
    int jpegQuality = 95,
    Uint8List? rawPixelData,
    int pixelWidth = 0,
    int pixelHeight = 0,
    void Function(double progress)? onProgress,
  }) async {
    if (onProgress == null) {
      return await Isolate.run(() {
        return _processAdjustmentsInIsolate(
          imageBytes: imageBytes,
          adjustments: adjustments,
          grainAmount: grainAmount,
          grainSize: grainSize,
          grainFrequency: grainFrequency,
          jpegQuality: jpegQuality,
          rawPixelData: rawPixelData,
          pixelWidth: pixelWidth,
          pixelHeight: pixelHeight,
        );
      });
    }

    final receivePort = ReceivePort();
    await Isolate.spawn(
      _processAdjustmentsWithProgressEntry,
      (
        sendPort: receivePort.sendPort,
        imageBytes: imageBytes,
        adjustments: adjustments,
        grainAmount: grainAmount,
        grainSize: grainSize,
        grainFrequency: grainFrequency,
        jpegQuality: jpegQuality,
        rawPixelData: rawPixelData,
        pixelWidth: pixelWidth,
        pixelHeight: pixelHeight,
      ),
    );

    Uint8List? result;
    await for (final message in receivePort) {
      if (message is double) {
        onProgress(message);
      } else if (message is Uint8List) {
        result = message;
        receivePort.close();
      }
    }
    return result!;
  }

  /// Entry point for adjustments-only isolate with progress.
  static void _processAdjustmentsWithProgressEntry(
    ({
      SendPort sendPort,
      Uint8List imageBytes,
      AdjustmentParams adjustments,
      double grainAmount,
      double grainSize,
      double grainFrequency,
      int jpegQuality,
      Uint8List? rawPixelData,
      int pixelWidth,
      int pixelHeight,
    }) args,
  ) {
    final result = _processAdjustmentsInIsolate(
      imageBytes: args.imageBytes,
      adjustments: args.adjustments,
      grainAmount: args.grainAmount,
      grainSize: args.grainSize,
      grainFrequency: args.grainFrequency,
      jpegQuality: args.jpegQuality,
      rawPixelData: args.rawPixelData,
      pixelWidth: args.pixelWidth,
      pixelHeight: args.pixelHeight,
      sendPort: args.sendPort,
    );
    args.sendPort.send(result);
  }

  /// Resize image bytes to a smaller width for thumbnail use.
  static Future<Uint8List> resizeForThumbnail({
    required Uint8List imageBytes,
    int width = 150,
    int jpegQuality = 85,
  }) async {
    return await Isolate.run(() {
      final image = img.decodeImage(imageBytes);
      if (image == null) return imageBytes;
      final resized = img.copyResize(
        image,
        width: width,
        interpolation: img.Interpolation.average,
      );
      return Uint8List.fromList(img.encodeJpg(resized, quality: jpegQuality));
    });
  }

  /// Apply LUT filter to a small image for thumbnail preview.
  /// Only applies LUT lookup — no grain, adjustments, or dithering.
  /// Designed for fast filter selection previews.
  static Future<Uint8List> generateFilterThumbnail({
    required Uint8List smallImageBytes,
    required List<List<double>> lutData,
    required int lutSize,
    int jpegQuality = 85,
  }) async {
    return await Isolate.run(() {
      return _applyLutOnly(
        imageBytes: smallImageBytes,
        lutData: lutData,
        lutSize: lutSize,
        jpegQuality: jpegQuality,
      );
    });
  }

  /// Generate all filter thumbnails in a single isolate call.
  ///
  /// Decodes the base image once and applies each LUT sequentially on a copy,
  /// avoiding repeated isolate creation and JPEG decoding overhead.
  /// Returns a map of filter ID → JPEG thumbnail bytes.
  static Future<Map<String, Uint8List>> generateAllFilterThumbnails({
    required Uint8List smallImageBytes,
    required Map<String, ({List<List<double>> data, int size})> filters,
    int jpegQuality = 85,
  }) async {
    return await Isolate.run(() {
      final baseImage = img.decodeImage(smallImageBytes);
      if (baseImage == null) return <String, Uint8List>{};

      final results = <String, Uint8List>{};
      for (final entry in filters.entries) {
        final image = baseImage.clone();
        final lutData = entry.value.data;
        final lutSize = entry.value.size;

        for (int y = 0; y < image.height; y++) {
          for (int x = 0; x < image.width; x++) {
            final pixel = image.getPixel(x, y);
            final r = pixel.r / 255.0;
            final g = pixel.g / 255.0;
            final b = pixel.b / 255.0;

            final lut = _lutLookup(r, g, b, lutData, lutSize);
            pixel.r = (lut[0].clamp(0.0, 1.0) * 255).round().toDouble();
            pixel.g = (lut[1].clamp(0.0, 1.0) * 255).round().toDouble();
            pixel.b = (lut[2].clamp(0.0, 1.0) * 255).round().toDouble();
          }
        }

        results[entry.key] = Uint8List.fromList(
          img.encodeJpg(image, quality: jpegQuality),
        );
      }
      return results;
    });
  }

  /// Generate all filter thumbnails from raw .cube file contents.
  ///
  /// Parses .cube text AND applies LUT entirely inside a single isolate,
  /// keeping the main thread completely free (no stutter on loading indicator).
  /// Returns a map of filter ID → JPEG thumbnail bytes.
  static Future<Map<String, Uint8List>> generateThumbnailsFromCubeTexts({
    required Uint8List smallImageBytes,
    required Map<String, String> cubeTexts, // filter ID → .cube file content
    int jpegQuality = 85,
  }) async {
    return await Isolate.run(() {
      final baseImage = img.decodeImage(smallImageBytes);
      if (baseImage == null) return <String, Uint8List>{};

      final results = <String, Uint8List>{};
      for (final entry in cubeTexts.entries) {
        // Parse .cube inside isolate
        final parsed = _parseCubeInIsolate(entry.value);
        if (parsed == null) continue;

        final flatLut = _flattenLut(parsed.data);
        final image = baseImage.clone();
        _applyFlatLutToImage(image, flatLut, parsed.size);

        results[entry.key] = Uint8List.fromList(
          img.encodeJpg(image, quality: jpegQuality),
        );
      }
      return results;
    });
  }

  /// Generate a single filter thumbnail from .cube file content.
  ///
  /// Runs in its own isolate for progressive/parallel thumbnail generation.
  static Future<Uint8List> generateSingleThumbnailFromCubeText({
    required Uint8List smallImageBytes,
    required String cubeText,
    double strength = 0.8,
    int jpegQuality = 85,
  }) async {
    return await Isolate.run(() {
      final baseImage = img.decodeImage(smallImageBytes);
      if (baseImage == null) return smallImageBytes;

      final parsed = _parseCubeInIsolate(cubeText);
      if (parsed == null) return smallImageBytes;

      final flatLut = _flattenLut(parsed.data);
      _applyFlatLutToImage(baseImage, flatLut, parsed.size, strength: strength);

      return Uint8List.fromList(img.encodeJpg(baseImage, quality: jpegQuality));
    });
  }

  /// Flatten nested list to [Float64List] for cache-friendly access.
  static Float64List _flattenLut(List<List<double>> data) {
    final flat = Float64List(data.length * 3);
    for (int i = 0; i < data.length; i++) {
      final entry = data[i];
      flat[i * 3] = entry[0];
      flat[i * 3 + 1] = entry[1];
      flat[i * 3 + 2] = entry[2];
    }
    return flat;
  }

  /// Apply flat LUT to image pixels in-place (no per-pixel allocation).
  static void _applyFlatLutToImage(img.Image image, Float64List flatLut, int lutSize, {double strength = 1.0}) {
    final maxIdx = lutSize - 1;
    final size2 = lutSize * lutSize;
    final inv255 = 1.0 / 255.0;

    for (int y = 0; y < image.height; y++) {
      for (int x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        final r = pixel.r * inv255;
        final g = pixel.g * inv255;
        final b = pixel.b * inv255;

        // Inline trilinear lookup (no allocation)
        final rf = r * maxIdx;
        final gf = g * maxIdx;
        final bf = b * maxIdx;

        final r0 = rf.toInt().clamp(0, maxIdx - 1);
        final g0 = gf.toInt().clamp(0, maxIdx - 1);
        final b0 = bf.toInt().clamp(0, maxIdx - 1);
        final r1 = r0 + 1;
        final g1 = g0 + 1;
        final b1 = b0 + 1;

        final rFrac = rf - r0;
        final gFrac = gf - g0;
        final bFrac = bf - b0;

        final i000 = (b0 * size2 + g0 * lutSize + r0) * 3;
        final i100 = (b0 * size2 + g0 * lutSize + r1) * 3;
        final i010 = (b0 * size2 + g1 * lutSize + r0) * 3;
        final i110 = (b0 * size2 + g1 * lutSize + r1) * 3;
        final i001 = (b1 * size2 + g0 * lutSize + r0) * 3;
        final i101 = (b1 * size2 + g0 * lutSize + r1) * 3;
        final i011 = (b1 * size2 + g1 * lutSize + r0) * 3;
        final i111 = (b1 * size2 + g1 * lutSize + r1) * 3;

        // Unrolled trilinear for R, G, B channels
        for (int ch = 0; ch < 3; ch++) {
          final c00 = flatLut[i000 + ch] + (flatLut[i100 + ch] - flatLut[i000 + ch]) * rFrac;
          final c01 = flatLut[i001 + ch] + (flatLut[i101 + ch] - flatLut[i001 + ch]) * rFrac;
          final c10 = flatLut[i010 + ch] + (flatLut[i110 + ch] - flatLut[i010 + ch]) * rFrac;
          final c11 = flatLut[i011 + ch] + (flatLut[i111 + ch] - flatLut[i011 + ch]) * rFrac;
          final c0 = c00 + (c10 - c00) * gFrac;
          final c1 = c01 + (c11 - c01) * gFrac;
          double v = c0 + (c1 - c0) * bFrac;
          // Mix LUT output with original based on strength
          if (strength < 1.0) {
            final orig = ch == 0 ? r : (ch == 1 ? g : b);
            v = orig * (1.0 - strength) + v * strength;
          }
          v = v.clamp(0.0, 1.0);
          if (ch == 0) {
            pixel.r = (v * 255).roundToDouble();
          } else if (ch == 1) {
            pixel.g = (v * 255).roundToDouble();
          } else {
            pixel.b = (v * 255).roundToDouble();
          }
        }
      }
    }
  }

  /// Minimal .cube parser for use inside isolates (no Flutter dependencies).
  static ({List<List<double>> data, int size})? _parseCubeInIsolate(String content) {
    final lines = content.split('\n');
    int? lutSize;
    final data = <List<double>>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('LUT_3D_SIZE')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) lutSize = int.tryParse(parts[1]);
        continue;
      }

      // Skip header/comment lines
      if (line.startsWith('#') || line.startsWith('TITLE') ||
          line.startsWith('DOMAIN')) {
        continue;
      }

      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 3) {
        final r = double.tryParse(parts[0]);
        final g = double.tryParse(parts[1]);
        final b = double.tryParse(parts[2]);
        if (r != null && g != null && b != null) {
          data.add([r, g, b]);
        }
      }
    }

    if (lutSize == null || data.length != lutSize * lutSize * lutSize) {
      return null;
    }
    return (data: data, size: lutSize);
  }

  static Uint8List _applyLutOnly({
    required Uint8List imageBytes,
    required List<List<double>> lutData,
    required int lutSize,
    required int jpegQuality,
  }) {
    final image = img.decodeImage(imageBytes);
    if (image == null) return imageBytes;

    for (int y = 0; y < image.height; y++) {
      for (int x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        final r = pixel.r / 255.0;
        final g = pixel.g / 255.0;
        final b = pixel.b / 255.0;

        final lut = _lutLookup(r, g, b, lutData, lutSize);
        pixel.r = (lut[0].clamp(0.0, 1.0) * 255).round().toDouble();
        pixel.g = (lut[1].clamp(0.0, 1.0) * 255).round().toDouble();
        pixel.b = (lut[2].clamp(0.0, 1.0) * 255).round().toDouble();
      }
    }

    return Uint8List.fromList(img.encodeJpg(image, quality: jpegQuality));
  }

  /// Bake all user adjustments into LUT data for saving as a new filter.
  ///
  /// Runs each LUT entry through the full adjustment pipeline
  /// (temperature, tint, exposure, contrast, highlights, shadows, whites,
  /// blacks, texture, clarity, dehaze, vibrance, saturation, HSL, color grading).
  /// Spatial effects (soft focus, grain) cannot be baked into a LUT.
  ///
  /// The baking mirrors the actual rendering pipeline:
  ///   input → LUT(input) → mix(input, LUT(input), strength) → adjustments
  /// so the saved filter at strength=1.0 reproduces the exact same output.
  /// Bake current intensity + adjustments into a new LUT.
  ///
  /// [defaultIntensity] is the intensity the new filter will default to
  /// when loaded (e.g. 0.5). The baked LUT is compensated so that applying
  /// it at [defaultIntensity] reproduces the current preview exactly:
  ///   newLUT[i] = (target - input * (1 - defaultIntensity)) / defaultIntensity
  /// When defaultIntensity == 0, no compensation is applied (legacy behavior).
  static List<List<double>> bakeLut({
    required List<List<double>> lutData,
    required int lutSize,
    required AdjustmentParams adjustments,
    double strength = 1.0,
    double defaultIntensity = 0.0,
  }) {
    final totalEntries = lutSize * lutSize * lutSize;
    final maxIdx = lutSize - 1.0;
    // Single buffer reused across all 64^3 entries (no per-entry allocation)
    final bakeBuf = Float64List(3);
    return List<List<double>>.generate(totalEntries, (i) {
      // Reconstruct the input grid RGB from the flat index
      // .cube ordering: red fastest, then green, then blue
      final bIdx = i ~/ (lutSize * lutSize);
      final gIdx = (i ~/ lutSize) % lutSize;
      final rIdx = i % lutSize;
      final inR = rIdx / maxIdx;
      final inG = gIdx / maxIdx;
      final inB = bIdx / maxIdx;

      // LUT output for this grid position
      final lutOut = lutData[i];

      // Mix input with LUT output (same as rendering pipeline)
      final mixR = inR * (1.0 - strength) + lutOut[0] * strength;
      final mixG = inG * (1.0 - strength) + lutOut[1] * strength;
      final mixB = inB * (1.0 - strength) + lutOut[2] * strength;

      // Apply all adjustments to the mixed result → this is the "target"
      _applyAdjustmentsInto(mixR, mixG, mixB, adjustments, bakeBuf);

      // Compensate so that mix(input, newLUT, defaultIntensity) == target
      if (defaultIntensity > 0.001) {
        final invD = 1.0 / defaultIntensity;
        final oneMinusD = 1.0 - defaultIntensity;
        return [
          ((bakeBuf[0] - inR * oneMinusD) * invD).clamp(0.0, 1.0),
          ((bakeBuf[1] - inG * oneMinusD) * invD).clamp(0.0, 1.0),
          ((bakeBuf[2] - inB * oneMinusD) * invD).clamp(0.0, 1.0),
        ];
      }

      return [
        bakeBuf[0].clamp(0.0, 1.0),
        bakeBuf[1].clamp(0.0, 1.0),
        bakeBuf[2].clamp(0.0, 1.0),
      ];
    });
  }

  static Uint8List _processInIsolate({
    required Uint8List imageBytes,
    required List<List<double>> lutData,
    required int lutSize,
    required double strength,
    required double grainAmount,
    required double grainSize,
    required double grainFrequency,
    required int originalWidth,
    required AdjustmentParams adjustments,
    required int jpegQuality,
    Uint8List? rawPixelData,
    int pixelWidth = 0,
    int pixelHeight = 0,
    SendPort? sendPort,
  }) {
    // Use raw pixels from ui.Image if available (same data as GPU preview),
    // otherwise fall back to JPEG decoding via image package.
    final img.Image image;
    if (rawPixelData != null && pixelWidth > 0 && pixelHeight > 0) {
      image = img.Image.fromBytes(
        width: pixelWidth,
        height: pixelHeight,
        bytes: rawPixelData.buffer,
        order: img.ChannelOrder.rgba,
        numChannels: 4,
      );
    } else {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) throw Exception('Failed to decode image');
      image = decoded;
    }

    // Pre-compute blurred image for film blur (pure softness, no glow)
    img.Image? filmBlurImage;
    if (adjustments.filmBlur > 0.001) {
      final radius = (adjustments.filmBlur * math.min(image.width, image.height) * 0.02).round().clamp(1, 80);
      filmBlurImage = _boxBlur(image, radius);
    }

    // Pre-compute blurred image for soft focus
    img.Image? blurredImage;
    if (adjustments.softFocus > 0.001) {
      final radius = (adjustments.softFocus * math.min(image.width, image.height) * 0.03).round().clamp(1, 100);
      blurredImage = _boxBlur(image, radius);
    }

    // Pre-compute subtle blur for large grain size (Lightroom-like softening)
    final grainSizeNorm = grainSize / 100.0;
    img.Image? grainBlurImage;
    double grainBlurStr = 0.0;
    if (grainAmount > 0.5 && grainSizeNorm > 0.15) {
      grainBlurStr = (grainSizeNorm - 0.15) * 0.06;
      final grainBlurRadius = math.max(1, (grainSizeNorm * 2.0).round());
      grainBlurImage = _boxBlur(image, grainBlurRadius);
    }

    // Progress reporting: send every ~2% to avoid overhead
    final totalRows = image.height;
    final progressInterval = math.max(1, totalRows ~/ 50);
    int lastReportedRow = -1;

    // Reusable per-pixel buffers — allocated once, reused for every pixel
    final lutBuf = Float64List(3);   // LUT lookup result
    final adjBuf = Float64List(3);   // adjustment pipeline result

    for (int y = 0; y < image.height; y++) {
      // Report progress per row batch
      if (sendPort != null && (y - lastReportedRow) >= progressInterval) {
        sendPort.send(y / totalRows);
        lastReportedRow = y;
      }
      for (int x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        double r = pixel.r / 255.0;
        double g = pixel.g / 255.0;
        double b = pixel.b / 255.0;

        // Input de-banding: triangular noise ±3/255 per channel
        // Breaks 8-bit quantisation steps before LUT amplifies them into banding
        final dbR1 = _hash(x + 113.0, y + 271.0);
        final dbR2 = _hash(x + 213.0, y + 371.0);
        final dbG1 = _hash(x + 337.0, y + 89.0);
        final dbG2 = _hash(x + 437.0, y + 189.0);
        final dbB1 = _hash(x + 53.0, y + 193.0);
        final dbB2 = _hash(x + 153.0, y + 293.0);
        r = (r + (dbR1 + dbR2 - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);
        g = (g + (dbG1 + dbG2 - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);
        b = (b + (dbB1 + dbB2 - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);

        final origR = r, origG = g, origB = b;

        // 1. LUT lookup + mix with original
        if (strength > 0.001) {
          _lutLookupInto(r, g, b, lutData, lutSize, lutBuf);
          r = lutBuf[0]; g = lutBuf[1]; b = lutBuf[2];

          r = origR * (1.0 - strength) + r * strength;
          g = origG * (1.0 - strength) + g * strength;
          b = origB * (1.0 - strength) + b * strength;

          // Post-LUT de-banding: triangular noise ±2/255 per channel
          // LUT lookup introduces its own quantisation on smooth gradients (sky).
          final plR1 = _hash(x + 71.0, y + 347.0);
          final plR2 = _hash(x + 173.0, y + 449.0);
          final plG1 = _hash(x + 251.0, y + 127.0);
          final plG2 = _hash(x + 353.0, y + 229.0);
          final plB1 = _hash(x + 419.0, y + 67.0);
          final plB2 = _hash(x + 521.0, y + 169.0);
          r = (r + (plR1 + plR2 - 1.0) * 2.0 / 255.0).clamp(0.0, 1.0);
          g = (g + (plG1 + plG2 - 1.0) * 2.0 / 255.0).clamp(0.0, 1.0);
          b = (b + (plB1 + plB2 - 1.0) * 2.0 / 255.0).clamp(0.0, 1.0);
        }

        // Film Blur: pure softness (no glow), applied before adjustments
        if (adjustments.filmBlur > 0.001 && filmBlurImage != null) {
          final bp = filmBlurImage.getPixel(x, y);
          final fbr = bp.r / 255.0, fbg = bp.g / 255.0, fbb = bp.b / 255.0;
          final mix = adjustments.filmBlur;
          r = r * (1.0 - mix) + fbr * mix;
          g = g * (1.0 - mix) + fbg * mix;
          b = b * (1.0 - mix) + fbb * mix;
        }

        // Apply all user adjustments
        _applyAdjustmentsInto(r, g, b, adjustments, adjBuf, px: x.toDouble(), py: y.toDouble());
        r = adjBuf[0]; g = adjBuf[1]; b = adjBuf[2];

        // Soft Focus: blend with blurred + LUT-processed version
        if (adjustments.softFocus > 0.001 && blurredImage != null) {
          final bp = blurredImage.getPixel(x, y);
          double br = bp.r / 255.0, bg = bp.g / 255.0, bb = bp.b / 255.0;
          // Apply LUT to blurred for color-matched glow
          if (strength > 0.001) {
            _lutLookupInto(br, bg, bb, lutData, lutSize, lutBuf);
            br = br * (1.0 - strength) + lutBuf[0] * strength;
            bg = bg * (1.0 - strength) + lutBuf[1] * strength;
            bb = bb * (1.0 - strength) + lutBuf[2] * strength;
          }
          final sf = adjustments.softFocus;
          // Soft blend (main softness)
          final softMix = sf * 0.6;
          r = r * (1.0 - softMix) + br * softMix;
          g = g * (1.0 - softMix) + bg * softMix;
          b = b * (1.0 - softMix) + bb * softMix;
          // Screen blend (dreamy glow)
          final glowMix = sf * 0.5;
          final sr = 1.0 - (1.0 - r) * (1.0 - br);
          final sg = 1.0 - (1.0 - g) * (1.0 - bg);
          final sb = 1.0 - (1.0 - b) * (1.0 - bb);
          r = r * (1.0 - glowMix) + sr * glowMix;
          g = g * (1.0 - glowMix) + sg * glowMix;
          b = b * (1.0 - glowMix) + sb * glowMix;
        }

        // Subtle grain-size blur (Lightroom-like softening before grain)
        if (grainBlurImage != null && grainBlurStr > 0.0) {
          final gbp = grainBlurImage.getPixel(x, y);
          r = r * (1.0 - grainBlurStr) + (gbp.r / 255.0) * grainBlurStr;
          g = g * (1.0 - grainBlurStr) + (gbp.g / 255.0) * grainBlurStr;
          b = b * (1.0 - grainBlurStr) + (gbp.b / 255.0) * grainBlurStr;
        }

        // Film Grain
        if (grainAmount > 0.5) {
          final grained = _applyFilmGrain(r, g, b, x.toDouble(), y.toDouble(),
              grainAmount, grainSize, grainFrequency,
              image.width.toDouble(), image.height.toDouble());
          r = grained[0]; g = grained[1]; b = grained[2];
        }

        // Per-channel independent triangular dithering (±1.5/255)
        // Each channel gets its own dither to break both luminance AND
        // chrominance banding (e.g. blue sky where R/G/B step at different rates)
        final dr1 = _hash(x.toDouble(), y.toDouble());
        final dr2 = _hash(x.toDouble() + 17.0, y.toDouble() + 59.0);
        final dg1 = _hash(x.toDouble() + 97.0, y.toDouble() + 43.0);
        final dg2 = _hash(x.toDouble() + 151.0, y.toDouble() + 223.0);
        final db1 = _hash(x.toDouble() + 233.0, y.toDouble() + 179.0);
        final db2 = _hash(x.toDouble() + 307.0, y.toDouble() + 311.0);
        r = (r + (dr1 + dr2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);
        g = (g + (dg1 + dg2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);
        b = (b + (db1 + db2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);

        pixel.r = (r * 255).round().toDouble();
        pixel.g = (g * 255).round().toDouble();
        pixel.b = (b * 255).round().toDouble();
      }
    }

    return Uint8List.fromList(img.encodeJpg(image, quality: jpegQuality));
  }

  static Uint8List _processAdjustmentsInIsolate({
    required Uint8List imageBytes,
    required AdjustmentParams adjustments,
    required double grainAmount,
    required double grainSize,
    required double grainFrequency,
    required int jpegQuality,
    Uint8List? rawPixelData,
    int pixelWidth = 0,
    int pixelHeight = 0,
    SendPort? sendPort,
  }) {
    final img.Image image;
    if (rawPixelData != null && pixelWidth > 0 && pixelHeight > 0) {
      image = img.Image.fromBytes(
        width: pixelWidth,
        height: pixelHeight,
        bytes: rawPixelData.buffer,
        order: img.ChannelOrder.rgba,
        numChannels: 4,
      );
    } else {
      final decoded = img.decodeImage(imageBytes);
      if (decoded == null) throw Exception('Failed to decode image');
      image = decoded;
    }

    // Pre-compute blurred image for film blur (pure softness, no glow)
    img.Image? filmBlurImage;
    if (adjustments.filmBlur > 0.001) {
      final radius = (adjustments.filmBlur * math.min(image.width, image.height) * 0.02).round().clamp(1, 80);
      filmBlurImage = _boxBlur(image, radius);
    }

    // Pre-compute blurred image for soft focus
    img.Image? blurredImage;
    if (adjustments.softFocus > 0.001) {
      final radius = (adjustments.softFocus * math.min(image.width, image.height) * 0.03).round().clamp(1, 100);
      blurredImage = _boxBlur(image, radius);
    }

    // Pre-compute subtle blur for large grain size (Lightroom-like softening)
    final grainSizeNorm2 = grainSize / 100.0;
    img.Image? grainBlurImage2;
    double grainBlurStr2 = 0.0;
    if (grainAmount > 0.5 && grainSizeNorm2 > 0.15) {
      grainBlurStr2 = (grainSizeNorm2 - 0.15) * 0.06;
      final grainBlurRadius = math.max(1, (grainSizeNorm2 * 2.0).round());
      grainBlurImage2 = _boxBlur(image, grainBlurRadius);
    }

    final totalRows = image.height;
    final progressInterval = math.max(1, totalRows ~/ 50);
    int lastReportedRow = -1;

    // Reusable per-pixel buffer — allocated once, reused for every pixel
    final adjBuf2 = Float64List(3); // adjustment pipeline result

    for (int y = 0; y < image.height; y++) {
      if (sendPort != null && (y - lastReportedRow) >= progressInterval) {
        sendPort.send(y / totalRows);
        lastReportedRow = y;
      }
      for (int x = 0; x < image.width; x++) {
        final pixel = image.getPixel(x, y);
        double r = pixel.r / 255.0;
        double g = pixel.g / 255.0;
        double b = pixel.b / 255.0;

        // Input de-banding: triangular noise ±3/255 per channel
        final dbR2a = _hash(x + 113.0, y + 271.0);
        final dbR2b = _hash(x + 213.0, y + 371.0);
        final dbG2a = _hash(x + 337.0, y + 89.0);
        final dbG2b = _hash(x + 437.0, y + 189.0);
        final dbB2a = _hash(x + 53.0, y + 193.0);
        final dbB2b = _hash(x + 153.0, y + 293.0);
        r = (r + (dbR2a + dbR2b - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);
        g = (g + (dbG2a + dbG2b - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);
        b = (b + (dbB2a + dbB2b - 1.0) * 3.0 / 255.0).clamp(0.0, 1.0);

        // Film Blur: pure softness (no glow), applied before adjustments
        if (adjustments.filmBlur > 0.001 && filmBlurImage != null) {
          final bp = filmBlurImage.getPixel(x, y);
          final fbr = bp.r / 255.0, fbg = bp.g / 255.0, fbb = bp.b / 255.0;
          final mix = adjustments.filmBlur;
          r = r * (1.0 - mix) + fbr * mix;
          g = g * (1.0 - mix) + fbg * mix;
          b = b * (1.0 - mix) + fbb * mix;
        }

        // Apply all user adjustments
        _applyAdjustmentsInto(r, g, b, adjustments, adjBuf2, px: x.toDouble(), py: y.toDouble());
        r = adjBuf2[0]; g = adjBuf2[1]; b = adjBuf2[2];

        // Soft Focus: blend with blurred version
        if (adjustments.softFocus > 0.001 && blurredImage != null) {
          final bp = blurredImage.getPixel(x, y);
          double br = bp.r / 255.0, bg = bp.g / 255.0, bb = bp.b / 255.0;
          final sf = adjustments.softFocus;
          final softMix = sf * 0.6;
          r = r * (1.0 - softMix) + br * softMix;
          g = g * (1.0 - softMix) + bg * softMix;
          b = b * (1.0 - softMix) + bb * softMix;
          final glowMix = sf * 0.5;
          final sr = 1.0 - (1.0 - r) * (1.0 - br);
          final sg = 1.0 - (1.0 - g) * (1.0 - bg);
          final sb = 1.0 - (1.0 - b) * (1.0 - bb);
          r = r * (1.0 - glowMix) + sr * glowMix;
          g = g * (1.0 - glowMix) + sg * glowMix;
          b = b * (1.0 - glowMix) + sb * glowMix;
        }

        // Subtle grain-size blur (Lightroom-like softening before grain)
        if (grainBlurImage2 != null && grainBlurStr2 > 0.0) {
          final gbp = grainBlurImage2.getPixel(x, y);
          r = r * (1.0 - grainBlurStr2) + (gbp.r / 255.0) * grainBlurStr2;
          g = g * (1.0 - grainBlurStr2) + (gbp.g / 255.0) * grainBlurStr2;
          b = b * (1.0 - grainBlurStr2) + (gbp.b / 255.0) * grainBlurStr2;
        }

        // Film Grain
        if (grainAmount > 0.5) {
          final grained = _applyFilmGrain(r, g, b, x.toDouble(), y.toDouble(),
              grainAmount, grainSize, grainFrequency,
              image.width.toDouble(), image.height.toDouble());
          r = grained[0]; g = grained[1]; b = grained[2];
        }

        // Per-channel independent triangular dithering (±1.5/255)
        final dr1 = _hash(x.toDouble(), y.toDouble());
        final dr2 = _hash(x.toDouble() + 17.0, y.toDouble() + 59.0);
        final dg1 = _hash(x.toDouble() + 97.0, y.toDouble() + 43.0);
        final dg2 = _hash(x.toDouble() + 151.0, y.toDouble() + 223.0);
        final db1 = _hash(x.toDouble() + 233.0, y.toDouble() + 179.0);
        final db2 = _hash(x.toDouble() + 307.0, y.toDouble() + 311.0);
        r = (r + (dr1 + dr2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);
        g = (g + (dg1 + dg2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);
        b = (b + (db1 + db2 - 1.0) * 1.5 / 255.0).clamp(0.0, 1.0);

        pixel.r = (r * 255).round().toDouble();
        pixel.g = (g * 255).round().toDouble();
        pixel.b = (b * 255).round().toDouble();
      }
    }

    return Uint8List.fromList(img.encodeJpg(image, quality: jpegQuality));
  }

  // ===========================================================================
  // User Adjustments Pipeline (mirrors GLSL shader order exactly)
  // ===========================================================================

  /// Apply all user adjustments in the same order as the GLSL shader.
  /// Writes the clamped result into [out] (indices 0, 1, 2).
  static void _applyAdjustmentsInto(
    double r, double g, double b,
    AdjustmentParams adj,
    Float64List out, {
    double px = 0.0,
    double py = 0.0,
  }) {
    // Scratch buffer reused for _lumAdjustInto calls (avoids per-call allocation)
    final scratch = Float64List(3);

    // 2. Temperature / Tint (additive channel shifts, 0.1 scale)
    r += adj.temperature * 0.1;
    b -= adj.temperature * 0.1;
    g -= adj.tint * 0.1;

    // 3. Exposure: c * pow(2.0, exposure)
    if (adj.exposure != 0.0) {
      final expMul = math.pow(2.0, adj.exposure).toDouble();
      r *= expMul;
      g *= expMul;
      b *= expMul;
    }

    // 4. Contrast: (c - 0.5) * contrast + 0.5
    r = (r - 0.5) * adj.contrast + 0.5;
    g = (g - 0.5) * adj.contrast + 0.5;
    b = (b - 0.5) * adj.contrast + 0.5;

    // 5. Highlights / Shadows / Whites / Blacks (luminance tone curve + ratio scaling)
    //    Matches GLSL: ratio-based for brights (preserves saturation), additive for darks.
    if (adj.highlights != 0.0 || adj.shadows != 0.0 ||
        adj.whites != 0.0 || adj.blacks != 0.0) {
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;

      final hiMask = math.pow(_smoothstep(0.33, 1.0, lum), 1.5).toDouble();
      final shMask = math.pow(1.0 - _smoothstep(0.0, 0.67, lum), 1.5).toDouble();
      final whMask = math.pow(_smoothstep(0.67, 1.0, lum), 2.5).toDouble();
      final blMask = math.pow(1.0 - _smoothstep(0.0, 0.33, lum), 2.5).toDouble();

      final lumDelta = adj.highlights * hiMask * 2.0
                     + adj.shadows * shMask * 2.0
                     + adj.whites * whMask * 1.5
                     + adj.blacks * blMask * 1.5;

      if (lumDelta.abs() > 0.0005) {
        final newLum = (lum + lumDelta).clamp(0.0, 1.0);

        // Blend: ratio-based (bright) ↔ additive chroma (dark)
        final blend = _smoothstep(0.05, 0.35, lum);

        final ratio = newLum / math.max(lum, 0.001);
        // Ratio result
        final rRatio = r * ratio;
        final gRatio = g * ratio;
        final bRatio = b * ratio;
        // Additive chroma result
        final rChroma = newLum + (r - lum);
        final gChroma = newLum + (g - lum);
        final bChroma = newLum + (b - lum);
        // Mix
        r = rChroma * (1.0 - blend) + rRatio * blend;
        g = gChroma * (1.0 - blend) + gRatio * blend;
        b = bChroma * (1.0 - blend) + bRatio * blend;
      }
    }

    // 6. Texture: detail enhancement via midtone mask
    if (adj.texture != 0.0) {
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final midtoneMask = 4.0 * lum * (1.0 - lum);
      final detail = (lum - 0.5) * 2.0;
      final newLum = (lum + detail * adj.texture * 0.3 * midtoneMask).clamp(0.0, 1.0);
      _lumAdjustInto(r, g, b, lum, newLum, scratch);
      r = scratch[0]; g = scratch[1]; b = scratch[2];
    }

    // 7. Clarity: midtone local contrast — luminance only
    if (adj.clarity != 0.0) {
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final midtoneMask = _smoothstep(0.0, 0.25, lum) *
          _smoothstep(1.0, 0.75, lum);
      final newLum = ((lum - 0.5) * (1.0 + adj.clarity * 1.5 * midtoneMask) + 0.5).clamp(0.0, 1.0);
      _lumAdjustInto(r, g, b, lum, newLum, scratch);
      r = scratch[0]; g = scratch[1]; b = scratch[2];
    }

    // 8. Dehaze: dark channel prior based
    if (adj.dehaze != 0.0) {
      final darkCh = math.min(math.min(r, g), b);
      final t = (1.0 - 0.9 * darkCh).clamp(0.15, 1.0);

      // Scene recovery: J = (I - A) / t + A  (A ≈ 1.0)
      final recR = (r - 1.0) / t + 1.0;
      final recG = (g - 1.0) / t + 1.0;
      final recB = (b - 1.0) / t + 1.0;

      final amt = adj.dehaze.clamp(0.0, 1.0);
      r = r + (recR - r) * amt;
      g = g + (recG - g) * amt;
      b = b + (recB - b) * amt;

      // Negative dehaze: add haze
      if (adj.dehaze < 0.0) {
        final negAmt = -adj.dehaze;
        final fogR = r + (0.88 - r) * darkCh;
        final fogG = g + (0.88 - g) * darkCh;
        final fogB = b + (0.92 - b) * darkCh;
        r = r + (fogR - r) * negAmt;
        g = g + (fogG - g) * negAmt;
        b = b + (fogB - b) * negAmt;
      }

      // Saturation boost
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final satMul = 1.0 + adj.dehaze * 0.2;
      r = lum + (r - lum) * satMul;
      g = lum + (g - lum) * satMul;
      b = lum + (b - lum) * satMul;
    }

    // 9. Vibrance: adaptive saturation (less effect on already-saturated colors)
    if (adj.vibrance != 0.0) {
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      final maxCh = math.max(math.max(r, g), b);
      final minCh = math.min(math.min(r, g), b);
      final currentSat = (maxCh > 0.001) ? (maxCh - minCh) / maxCh : 0.0;
      final vibranceFactor = adj.vibrance * (1.0 - currentSat);
      final vibMul = 1.0 + vibranceFactor;
      r = lum + (r - lum) * vibMul;
      g = lum + (g - lum) * vibMul;
      b = lum + (b - lum) * vibMul;
    }

    // 10. Saturation: mix(vec3(lum), c, sat)
    {
      final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      r = lum + (r - lum) * adj.saturation;
      g = lum + (g - lum) * adj.saturation;
      b = lum + (b - lum) * adj.saturation;
    }

    // 11. Per-Color HSL (8 colors)
    if (!adj.isHslDefault) {
      final result = _applyPerColorHSL(r, g, b, adj, px, py);
      r = result[0]; g = result[1]; b = result[2];
    }

    // 12. Color Grading
    if (!adj.isColorGradingDefault) {
      final result = _applyColorGrading(r, g, b, adj);
      r = result[0]; g = result[1]; b = result[2];
    }

    // 13. Write clamped result into output buffer
    out[0] = r.clamp(0.0, 1.0);
    out[1] = g.clamp(0.0, 1.0);
    out[2] = b.clamp(0.0, 1.0);
  }

  // ===========================================================================
  // Per-Color HSL Adjustment — Lightroom-style adjacent-pair interpolation
  //
  // For any hue, only the two nearest color channels contribute,
  // with weights that always sum to 1.0.
  // ===========================================================================

  static List<double> _applyPerColorHSL(
    double r, double g, double b,
    AdjustmentParams adj, double px, double py,
  ) {
    final hsl = _rgb2hsl(r, g, b);
    final double sat = hsl[1];

    // Skip very desaturated pixels — HSL hue is unreliable near gray
    if (sat < 0.02) return [r, g, b];

    double hDeg = hsl[0] * 360.0;
    if (hDeg >= 360.0) hDeg -= 360.0;

    // Find adjacent pair and blend weight
    int loIdx, hiIdx;
    double blend;

    if (hDeg < 30.0) {
      loIdx = 0; hiIdx = 1;
      blend = hDeg / 30.0;
    } else if (hDeg < 60.0) {
      loIdx = 1; hiIdx = 2;
      blend = (hDeg - 30.0) / 30.0;
    } else if (hDeg < 120.0) {
      loIdx = 2; hiIdx = 3;
      blend = (hDeg - 60.0) / 60.0;
    } else if (hDeg < 180.0) {
      loIdx = 3; hiIdx = 4;
      blend = (hDeg - 120.0) / 60.0;
    } else if (hDeg < 240.0) {
      loIdx = 4; hiIdx = 5;
      blend = (hDeg - 180.0) / 60.0;
    } else if (hDeg < 270.0) {
      loIdx = 5; hiIdx = 6;
      blend = (hDeg - 240.0) / 30.0;
    } else if (hDeg < 330.0) {
      loIdx = 6; hiIdx = 7;
      blend = (hDeg - 270.0) / 60.0;
    } else {
      loIdx = 7; hiIdx = 0;
      blend = (hDeg - 330.0) / 30.0;
    }

    // Smoothstep for smoother transitions at segment boundaries
    blend = blend * blend * (3.0 - 2.0 * blend);

    final wLo = 1.0 - blend;
    final wHi = blend;

    // Get adjustments for the two neighboring colors
    final hueShift = adj.getHslHue(loIdx) * wLo + adj.getHslHue(hiIdx) * wHi;
    final satShift = adj.getHslSat(loIdx) * wLo + adj.getHslSat(hiIdx) * wHi;
    final lumShift = adj.getHslLum(loIdx) * wLo + adj.getHslLum(hiIdx) * wHi;

    double h = hsl[0], s = hsl[1], l = hsl[2];

    // Apply hue shift (additive)
    h = (h + hueShift) % 1.0;
    if (h < 0.0) h += 1.0;

    // Apply saturation — multiplicative for natural Lightroom-like behavior
    // satShift range: -0.5 to +0.5 → multiplier: 0.0 to 2.0
    s = (s * (1.0 + satShift * 2.0)).clamp(0.0, 1.0);

    // Apply luminance shift
    l = (l + lumShift).clamp(0.0, 1.0);

    final result = _hsl2rgb(h, s, l);

    // Post-HSL de-banding: triangular noise in luminance domain
    // to break 8-bit quantisation staircase after the shift.
    final dbA = _hash(px + 431.0, py + 157.0);
    final dbBn = _hash(px + 283.0, py + 419.0);
    final triLumNoise = (dbA + dbBn - 1.0) * 4.0 / 255.0;
    final rLum = 0.2126 * result[0] + 0.7152 * result[1] + 0.0722 * result[2];
    final ditheredLum = (rLum + triLumNoise).clamp(0.0, 1.0);
    final ditheredScratch = Float64List(3);
    _lumAdjustInto(result[0], result[1], result[2], rLum, ditheredLum, ditheredScratch);

    // Smooth blend by original saturation — protect near-gray pixels
    final weight = _smoothstep(0.02, 0.15, sat);
    return [
      r + (ditheredScratch[0] - r) * weight,
      g + (ditheredScratch[1] - g) * weight,
      b + (ditheredScratch[2] - b) * weight,
    ];
  }

  // ===========================================================================
  // Color Grading
  // ===========================================================================

  static List<double> _applyColorGrading(
    double r, double g, double b,
    AdjustmentParams adj,
  ) {
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final origLum = lum;

    // === Lightroom-style Zone Masks (power-curve model) ===
    // balance: warp luminance to shift shadow/highlight boundary
    // blending: control zone reach via mask falloff gamma
    final balPow = math.pow(2.0, -adj.cgBalance * 4.0).toDouble();
    final wLum = math.pow(math.max(lum, 0.0001), balPow).toDouble();

    // Falloff gamma: steep at blend=0, gentle at blend=1
    final gamma = 4.0 + (1.2 - 4.0) * adj.cgBlending; // mix(4.0, 1.2, blending)

    final shadowMask = math.pow(1.0 - wLum, gamma).toDouble();
    final highlightMask = math.pow(wLum, gamma).toDouble();
    final midtoneMask = math.max(1.0 - shadowMask - highlightMask, 0.0);

    // === Luminance-Preserving Tinting ===
    // Extract pure chrominance direction (colour minus its luminance),
    // then add scaled by saturation and zone mask.
    double rr = r, gg = g, bb = b;

    if (adj.cgShadowSat > 0.001) {
      final tint = _hsl2rgb(adj.cgShadowHue, 1.0, 0.5);
      final tL = 0.2126 * tint[0] + 0.7152 * tint[1] + 0.0722 * tint[2];
      rr += (tint[0] - tL) * adj.cgShadowSat * shadowMask * 0.8;
      gg += (tint[1] - tL) * adj.cgShadowSat * shadowMask * 0.8;
      bb += (tint[2] - tL) * adj.cgShadowSat * shadowMask * 0.8;
    }
    if (adj.cgMidtoneSat > 0.001) {
      final tint = _hsl2rgb(adj.cgMidtoneHue, 1.0, 0.5);
      final tL = 0.2126 * tint[0] + 0.7152 * tint[1] + 0.0722 * tint[2];
      rr += (tint[0] - tL) * adj.cgMidtoneSat * midtoneMask * 0.8;
      gg += (tint[1] - tL) * adj.cgMidtoneSat * midtoneMask * 0.8;
      bb += (tint[2] - tL) * adj.cgMidtoneSat * midtoneMask * 0.8;
    }
    if (adj.cgHighlightSat > 0.001) {
      final tint = _hsl2rgb(adj.cgHighlightHue, 1.0, 0.5);
      final tL = 0.2126 * tint[0] + 0.7152 * tint[1] + 0.0722 * tint[2];
      rr += (tint[0] - tL) * adj.cgHighlightSat * highlightMask * 0.8;
      gg += (tint[1] - tL) * adj.cgHighlightSat * highlightMask * 0.8;
      bb += (tint[2] - tL) * adj.cgHighlightSat * highlightMask * 0.8;
    }

    // Restore original luminance after tinting (colour shift only)
    final tintedLum = 0.2126 * rr + 0.7152 * gg + 0.0722 * bb;
    final cgScratch = Float64List(3);
    _lumAdjustInto(rr, gg, bb, tintedLum, origLum, cgScratch);
    rr = cgScratch[0]; gg = cgScratch[1]; bb = cgScratch[2];

    // === Per-Zone Luminance Shift (gamut-safe) ===
    final lumDelta = adj.cgShadowLum * shadowMask
                   + adj.cgMidtoneLum * midtoneMask
                   + adj.cgHighlightLum * highlightMask;
    if (lumDelta.abs() > 0.001) {
      final targetLum = (origLum + lumDelta).clamp(0.0, 1.0);
      _lumAdjustInto(rr, gg, bb, origLum, targetLum, cgScratch);
      rr = cgScratch[0]; gg = cgScratch[1]; bb = cgScratch[2];
    }

    return [rr.clamp(0.0, 1.0), gg.clamp(0.0, 1.0), bb.clamp(0.0, 1.0)];
  }

  // ===========================================================================
  // 3D LUT Trilinear Interpolation
  // ===========================================================================

  /// Trilinear lookup in a 3D LUT.
  ///
  /// LUT data is ordered: R fastest, G middle, B slowest (standard .cube).
  /// index = b * size^2 + g * size + r
  static List<double> _lutLookup(
    double r, double g, double b,
    List<List<double>> data, int size,
  ) {
    r = r.clamp(0.0, 1.0);
    g = g.clamp(0.0, 1.0);
    b = b.clamp(0.0, 1.0);

    final maxIdx = size - 1;
    final rf = r * maxIdx;
    final gf = g * maxIdx;
    final bf = b * maxIdx;

    final r0 = rf.floor().clamp(0, maxIdx);
    final r1 = (r0 + 1).clamp(0, maxIdx);
    final g0 = gf.floor().clamp(0, maxIdx);
    final g1 = (g0 + 1).clamp(0, maxIdx);
    final b0 = bf.floor().clamp(0, maxIdx);
    final b1 = (b0 + 1).clamp(0, maxIdx);

    final rFrac = rf - r0;
    final gFrac = gf - g0;
    final bFrac = bf - b0;

    final size2 = size * size;

    // 8-corner trilinear interpolation
    final c000 = data[b0 * size2 + g0 * size + r0];
    final c100 = data[b0 * size2 + g0 * size + r1];
    final c010 = data[b0 * size2 + g1 * size + r0];
    final c110 = data[b0 * size2 + g1 * size + r1];
    final c001 = data[b1 * size2 + g0 * size + r0];
    final c101 = data[b1 * size2 + g0 * size + r1];
    final c011 = data[b1 * size2 + g1 * size + r0];
    final c111 = data[b1 * size2 + g1 * size + r1];

    final result = List<double>.filled(3, 0.0);
    for (int i = 0; i < 3; i++) {
      // Interpolate along R
      final c00 = c000[i] + (c100[i] - c000[i]) * rFrac;
      final c01 = c001[i] + (c101[i] - c001[i]) * rFrac;
      final c10 = c010[i] + (c110[i] - c010[i]) * rFrac;
      final c11 = c011[i] + (c111[i] - c011[i]) * rFrac;

      // Interpolate along G
      final c0 = c00 + (c10 - c00) * gFrac;
      final c1 = c01 + (c11 - c01) * gFrac;

      // Interpolate along B
      result[i] = c0 + (c1 - c0) * bFrac;
    }

    return result;
  }

  /// Trilinear lookup in a 3D LUT. Writes result into [out] (indices 0, 1, 2).
  /// Zero-allocation version of [_lutLookup] for use in hot pixel loops.
  static void _lutLookupInto(
    double r, double g, double b,
    List<List<double>> data, int size,
    Float64List out,
  ) {
    r = r.clamp(0.0, 1.0);
    g = g.clamp(0.0, 1.0);
    b = b.clamp(0.0, 1.0);

    final maxIdx = size - 1;
    final rf = r * maxIdx;
    final gf = g * maxIdx;
    final bf = b * maxIdx;

    final r0 = rf.floor().clamp(0, maxIdx);
    final r1 = (r0 + 1).clamp(0, maxIdx);
    final g0 = gf.floor().clamp(0, maxIdx);
    final g1 = (g0 + 1).clamp(0, maxIdx);
    final b0 = bf.floor().clamp(0, maxIdx);
    final b1 = (b0 + 1).clamp(0, maxIdx);

    final rFrac = rf - r0;
    final gFrac = gf - g0;
    final bFrac = bf - b0;

    final size2 = size * size;

    // 8-corner trilinear interpolation
    final c000 = data[b0 * size2 + g0 * size + r0];
    final c100 = data[b0 * size2 + g0 * size + r1];
    final c010 = data[b0 * size2 + g1 * size + r0];
    final c110 = data[b0 * size2 + g1 * size + r1];
    final c001 = data[b1 * size2 + g0 * size + r0];
    final c101 = data[b1 * size2 + g0 * size + r1];
    final c011 = data[b1 * size2 + g1 * size + r0];
    final c111 = data[b1 * size2 + g1 * size + r1];

    for (int i = 0; i < 3; i++) {
      // Interpolate along R
      final c00 = c000[i] + (c100[i] - c000[i]) * rFrac;
      final c01 = c001[i] + (c101[i] - c001[i]) * rFrac;
      final c10 = c010[i] + (c110[i] - c010[i]) * rFrac;
      final c11 = c011[i] + (c111[i] - c011[i]) * rFrac;

      // Interpolate along G
      final c0 = c00 + (c10 - c00) * gFrac;
      final c1 = c01 + (c11 - c01) * gFrac;

      // Interpolate along B
      out[i] = c0 + (c1 - c0) * bFrac;
    }
  }

  // ===========================================================================
  // Hash & Noise functions
  // ===========================================================================

  static double _fract(double x) => x - x.floorToDouble();

  /// High-quality hash — no axis-aligned artifacts.
  /// Matches GLSL: fract(vec3(p.xyx) * vec3(...)) based hash.
  static double _hash(double px, double py) {
    var p0 = _fract(px * 0.1031);
    var p1 = _fract(py * 0.1030);
    var p2 = _fract(px * 0.0973);
    final d = p0 * (p1 + 33.33) + p1 * (p2 + 33.33) + p2 * (p0 + 33.33);
    p0 += d; p1 += d; p2 += d;
    return _fract((p0 + p1) * p2);
  }

  /// Value noise with smooth interpolation (spatially correlated).
  /// Matches the GLSL valueNoise function.
  static double _valueNoise(double px, double py) {
    final ix = px.floorToDouble();
    final iy = py.floorToDouble();
    var fx = px - ix;
    var fy = py - iy;
    // Hermite smoothstep
    fx = fx * fx * (3.0 - 2.0 * fx);
    fy = fy * fy * (3.0 - 2.0 * fy);

    final a = _hash(ix, iy);
    final b = _hash(ix + 1.0, iy);
    final c = _hash(ix, iy + 1.0);
    final d = _hash(ix + 1.0, iy + 1.0);

    final ab = a * (1.0 - fx) + b * fx;
    final cd = c * (1.0 - fx) + d * fx;
    return ab * (1.0 - fy) + cd * fy;
  }

  // ===========================================================================
  // Film Grain — realistic silver-halide emulation (matches GLSL)
  //
  // Two-layer approach:
  //   Fine grain:  per-pixel hash noise — individual silver halide crystals
  //   Coarse grain: value noise — developed grain clumps (UV-based)
  //
  // grainSize blends fine ↔ coarse (0=sharp random, 100=soft clumps)
  // Luminance response: bell-curve peaking at midtones (real film behavior)
  // Subtle per-channel variation for organic color grain
  // ===========================================================================

  static List<double> _applyFilmGrain(
    double r, double g, double b,
    double px, double py,
    double amount, double grainSize, double freq,
    double imgWidth, double imgHeight,
  ) {
    if (amount < 0.5) return [r, g, b];

    final sizeNorm = grainSize / 100.0;

    // NOTE: Subtle image softening at larger grain sizes is applied
    // as a pre-pass in the caller (box blur), not per-pixel here.
    // GPU does it inline via texture sampling; CPU uses separable blur.

    // --- Resolution-independent grain coordinate ---
    final uvx = px / imgWidth;
    final uvy = py / imgHeight;
    final baseScale = 500.0 + (80.0 - 500.0) * sizeNorm;
    final gcx = uvx * baseScale;
    final gcy = uvy * baseScale;
    // Break axis alignment with slight rotation (~17°)
    final rcx = gcx * 0.9563 - gcy * 0.2924;
    final rcy = gcx * 0.2924 + gcy * 0.9563;

    // --- Multi-octave value noise (organic clumps) ---
    final freqMix = freq / 100.0;
    final n1 = _valueNoise(rcx, rcy);
    final n2 = _valueNoise(rcx * 2.13 + 127.1, rcy * 2.13 + 311.7);
    final n3 = _valueNoise(rcx * 4.37 + 269.5, rcy * 4.37 + 183.3);
    double coarse = 0.5 * n1 + 0.3 * n2 + 0.2 * (0.5 * (1.0 - freqMix) + n3 * freqMix);
    coarse = (coarse - 0.5) * 2.0;

    // Triangular distribution via second noise sample
    final coarse2 = _valueNoise(rcx + 431.0, rcy + 157.0);
    coarse = (coarse + (coarse2 - 0.5) * 2.0) * 0.5;

    // --- Per-pixel fine grain (uncorrelated, sharp) ---
    final fine1 = _hash(px + 13.37, py + 47.53);
    final fine2 = _hash(px + 89.71, py + 131.97);
    final fine = fine1 + fine2 - 1.0;

    // --- Blend fine + coarse based on grainSize ---
    final grain = fine * (1.0 - sizeNorm * 0.75) + coarse * (sizeNorm * 0.75);

    // --- Film-like luminance response (Lightroom-matched) ---
    // Bell curve peaks at midtones, nearly zero at pure black/white.
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final midtonePeak = 4.0 * lum * (1.0 - lum);
    // Steeper falloff at extremes with pow, minimum 0.15
    final lumWeight = math.pow(midtonePeak, 0.7) * 0.85 + 0.15;

    // --- Amplitude ---
    final amplitude = (amount / 100.0) * 0.25;

    // --- Subtle per-channel variation (organic color grain) ---
    final grainR = grain;
    final grainG = grain + (_hash(px + 571.0, py + 293.0) - 0.5) * 0.16;
    final grainB = grain + (_hash(px + 317.0, py + 631.0) - 0.5) * 0.16;

    final amp = amplitude * lumWeight;
    return [
      (r + grainR * amp).clamp(0.0, 1.0),
      (g + grainG * amp).clamp(0.0, 1.0),
      (b + grainB * amp).clamp(0.0, 1.0),
    ];
  }

  // ===========================================================================
  // HSL Color Space Conversion
  // ===========================================================================

  static List<double> _rgb2hsl(double r, double g, double b) {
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

  static double _hue2rgb(double p, double q, double t) {
    if (t < 0.0) t += 1.0;
    if (t > 1.0) t -= 1.0;
    if (t < 1.0 / 6.0) return p + (q - p) * 6.0 * t;
    if (t < 1.0 / 2.0) return q;
    if (t < 2.0 / 3.0) return p + (q - p) * (2.0 / 3.0 - t) * 6.0;
    return p;
  }

  static List<double> _hsl2rgb(double h, double s, double l) {
    if (s < 0.001) {
      return [l, l, l];
    }

    final q = (l < 0.5) ? l * (1.0 + s) : l + s - l * s;
    final p = 2.0 * l - q;

    final r = _hue2rgb(p, q, h + 1.0 / 3.0);
    final g = _hue2rgb(p, q, h);
    final b = _hue2rgb(p, q, h - 1.0 / 3.0);

    return [r, g, b];
  }

  // ===========================================================================
  // Utilities
  // ===========================================================================

  /// Reconstruct RGB from adjusted luminance while preserving chrominance.
  /// Softly reduces saturation instead of hard-clamping when channels
  /// would exceed [0,1] — prevents color washout at extreme settings.
  /// Gamut-safe luminance adjustment. Writes result into [out] (indices 0,1,2).
  static void _lumAdjustInto(
    double r, double g, double b, double oldLum, double newLum, Float64List out,
  ) {
    final chromaR = r - oldLum;
    final chromaG = g - oldLum;
    final chromaB = b - oldLum;

    var rr = newLum + chromaR;
    var gg = newLum + chromaG;
    var bb = newLum + chromaB;

    final maxC = math.max(math.max(rr, gg), bb);
    final minC = math.min(math.min(rr, gg), bb);

    double chromaScale = 1.0;
    if (maxC > 1.0 && newLum < 1.0) {
      chromaScale = math.min(chromaScale, (1.0 - newLum) / (maxC - newLum));
    }
    if (minC < 0.0 && newLum > 0.0) {
      chromaScale = math.min(chromaScale, newLum / (newLum - minC));
    }
    chromaScale = math.max(chromaScale, 0.0);

    out[0] = newLum + chromaR * chromaScale;
    out[1] = newLum + chromaG * chromaScale;
    out[2] = newLum + chromaB * chromaScale;
  }

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  // ===========================================================================
  // Box Blur (for Soft Focus pre-pass)
  // ===========================================================================

  /// Fast separable box blur (horizontal then vertical).
  /// Returns a new blurred image. Uses running-sum for O(1) per pixel.
  static img.Image _boxBlur(img.Image src, int radius) {
    final w = src.width;
    final h = src.height;
    final temp = img.Image(width: w, height: h);
    final dst = img.Image(width: w, height: h);

    final kernelSize = 2 * radius + 1;
    final invKernel = 1.0 / kernelSize;

    // --- Horizontal pass: src → temp ---
    for (int y = 0; y < h; y++) {
      double sumR = 0, sumG = 0, sumB = 0;

      // Seed the window with [-radius, radius]
      for (int kx = -radius; kx <= radius; kx++) {
        final sx = kx.clamp(0, w - 1);
        final p = src.getPixel(sx, y);
        sumR += p.r;
        sumG += p.g;
        sumB += p.b;
      }

      for (int x = 0; x < w; x++) {
        final tp = temp.getPixel(x, y);
        tp.r = (sumR * invKernel).roundToDouble();
        tp.g = (sumG * invKernel).roundToDouble();
        tp.b = (sumB * invKernel).roundToDouble();

        // Slide window right: add right edge, remove left edge
        final addX = (x + radius + 1).clamp(0, w - 1);
        final remX = (x - radius).clamp(0, w - 1);
        final addP = src.getPixel(addX, y);
        final remP = src.getPixel(remX, y);
        sumR += addP.r - remP.r;
        sumG += addP.g - remP.g;
        sumB += addP.b - remP.b;
      }
    }

    // --- Vertical pass: temp → dst ---
    for (int x = 0; x < w; x++) {
      double sumR = 0, sumG = 0, sumB = 0;

      for (int ky = -radius; ky <= radius; ky++) {
        final sy = ky.clamp(0, h - 1);
        final p = temp.getPixel(x, sy);
        sumR += p.r;
        sumG += p.g;
        sumB += p.b;
      }

      for (int y = 0; y < h; y++) {
        final dp = dst.getPixel(x, y);
        dp.r = (sumR * invKernel).roundToDouble();
        dp.g = (sumG * invKernel).roundToDouble();
        dp.b = (sumB * invKernel).roundToDouble();

        final addY = (y + radius + 1).clamp(0, h - 1);
        final remY = (y - radius).clamp(0, h - 1);
        final addP = temp.getPixel(x, addY);
        final remP = temp.getPixel(x, remY);
        sumR += addP.r - remP.r;
        sumG += addP.g - remP.g;
        sumB += addP.b - remP.b;
      }
    }

    return dst;
  }
}
