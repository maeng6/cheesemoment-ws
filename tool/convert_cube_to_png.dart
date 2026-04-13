// ignore_for_file: avoid_print
import 'dart:io';
import 'package:image/image.dart' as img;

/// Converts a .cube LUT file to a 512x512 PNG texture.
///
/// The 64-size 3D LUT is laid out as an 8x8 grid of 64x64 tiles.
/// Each tile represents one blue slice. Within a tile, x=red, y=green.
///
/// Usage: dart run tool/convert_cube_to_png.dart [input.cube] [output.png]
void main(List<String> args) {
  final inputPath = args.isNotEmpty
      ? args[0]
      : 'assets/luts/blossom_filter.cube';
  final outputPath = args.length > 1
      ? args[1]
      : 'assets/luts/blossom_lut.png';

  print('🎨 CheeseMoment .cube → PNG Converter');
  print('━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━');
  print('Input:  $inputPath');
  print('Output: $outputPath');
  print('');

  // Read .cube file
  final file = File(inputPath);
  if (!file.existsSync()) {
    print('❌ Error: File not found: $inputPath');
    exit(1);
  }

  final lines = file.readAsLinesSync();
  int lutSize = 0;
  final List<List<double>> entries = [];

  // Parse .cube file
  for (final line in lines) {
    final trimmed = line.trim();

    // Skip empty lines and comments
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;

    // Parse header
    if (trimmed.startsWith('TITLE')) continue;
    if (trimmed.startsWith('DOMAIN_MIN')) continue;
    if (trimmed.startsWith('DOMAIN_MAX')) continue;
    if (trimmed.startsWith('LUT_3D_SIZE')) {
      lutSize = int.parse(trimmed.split(RegExp(r'\s+')).last);
      print('📐 LUT Size: $lutSize × $lutSize × $lutSize');
      continue;
    }

    // Parse data line
    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      try {
        entries.add([
          double.parse(parts[0]),
          double.parse(parts[1]),
          double.parse(parts[2]),
        ]);
      } catch (_) {
        // Skip malformed lines
      }
    }
  }

  if (lutSize == 0) {
    print('❌ Error: LUT_3D_SIZE not found in .cube file');
    exit(1);
  }

  final expectedEntries = lutSize * lutSize * lutSize;
  print('📊 Parsed ${entries.length} / $expectedEntries entries');

  if (entries.length != expectedEntries) {
    print('⚠️ Warning: Expected $expectedEntries entries but got ${entries.length}');
  }

  // Calculate tile layout
  final tilesPerRow = 8; // sqrt(64) = 8 for 64-size LUT
  final textureSize = tilesPerRow * lutSize; // 8 * 64 = 512
  print('🖼 Output texture: ${textureSize}x$textureSize');

  // Create image
  final image = img.Image(width: textureSize, height: textureSize);

  // Fill pixels
  int processedCount = 0;
  for (int i = 0; i < entries.length; i++) {
    final entry = entries[i];

    // Decode linear index to 3D coordinates
    // Ordering: R varies fastest, then G, then B
    final r = i % lutSize;
    final g = (i ~/ lutSize) % lutSize;
    final b = (i ~/ (lutSize * lutSize)) % lutSize;

    // Map to 2D tile position
    final tileCol = b % tilesPerRow;
    final tileRow = b ~/ tilesPerRow;
    final px = tileCol * lutSize + r;
    final py = tileRow * lutSize + g;

    // Convert 0.0-1.0 to 0-255
    final red = (entry[0].clamp(0.0, 1.0) * 255).round();
    final green = (entry[1].clamp(0.0, 1.0) * 255).round();
    final blue = (entry[2].clamp(0.0, 1.0) * 255).round();

    image.setPixelRgba(px, py, red, green, blue, 255);
    processedCount++;

    // Progress
    if (processedCount % 50000 == 0) {
      final pct = (processedCount / entries.length * 100).toStringAsFixed(1);
      print('  Processing: $pct%');
    }
  }

  print('  Processing: 100.0%');

  // Encode to PNG
  print('💾 Encoding PNG...');
  final pngBytes = img.encodePng(image);

  // Write output
  final outputFile = File(outputPath);
  outputFile.parent.createSync(recursive: true);
  outputFile.writeAsBytesSync(pngBytes);

  final sizeKB = (pngBytes.length / 1024).toStringAsFixed(1);
  print('');
  print('✅ Done! Output: $outputPath ($sizeKB KB)');
  print('   Texture: ${textureSize}x$textureSize pixels');
  print('   Layout: ${tilesPerRow}x$tilesPerRow grid of ${lutSize}x$lutSize tiles');
}
