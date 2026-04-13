// ignore_for_file: avoid_print

// Generates a Level-8 identity HALD CLUT PNG (512x512).
//
// A HALD CLUT is a visual representation of a 3D color lookup table where
// every possible input color maps to itself. When processed through Lightroom
// (or any photo editor), the output HALD captures the exact color transform.
//
// Layout: 8x8 grid of 64x64 tiles (same as LutTextureGenerator).
//   - Blue axis: selects tile (0-63)
//   - Red axis: x within tile (0-63)
//   - Green axis: y within tile (0-63)
//
// Usage:
//   dart run tool/generate_hald_png.dart [output_path]
//   Default output: identity_hald.png

import 'dart:io';

import 'package:image/image.dart' as img;

void main(List<String> args) {
  final outputPath = args.isNotEmpty ? args[0] : 'identity_hald.png';
  const lutSize = 64;
  const tilesPerRow = 8; // 512 / 64
  const textureSize = 512; // 8 * 64

  final image = img.Image(width: textureSize, height: textureSize);

  for (int blueSlice = 0; blueSlice < lutSize; blueSlice++) {
    final tileRow = blueSlice ~/ tilesPerRow;
    final tileCol = blueSlice % tilesPerRow;
    final tileOriginX = tileCol * lutSize;
    final tileOriginY = tileRow * lutSize;

    for (int green = 0; green < lutSize; green++) {
      for (int red = 0; red < lutSize; red++) {
        final px = tileOriginX + red;
        final py = tileOriginY + green;

        final r = (red * 255 / (lutSize - 1)).round();
        final g = (green * 255 / (lutSize - 1)).round();
        final b = (blueSlice * 255 / (lutSize - 1)).round();

        image.setPixelRgba(px, py, r, g, b, 255);
      }
    }
  }

  final png = img.encodePng(image);
  File(outputPath).writeAsBytesSync(png);
  print('Identity HALD PNG written to $outputPath (${textureSize}x$textureSize, LUT size $lutSize)');
  print('');
  print('Next steps:');
  print('  1. Open in Lightroom and apply your preset');
  print('  2. Export as PNG (sRGB, 512x512, no sharpening)');
  print('  3. Convert: dart run tool/hald_to_cube.dart processed.png --title="FilterName"');
}
