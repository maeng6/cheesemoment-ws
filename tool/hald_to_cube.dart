// ignore_for_file: avoid_print

// Converts a processed HALD PNG back to a .cube LUT file.
//
// After applying a Lightroom preset to the identity HALD PNG, this tool
// reads the processed image and extracts the color mapping into .cube format.
//
// Usage:
//   dart run tool/hald_to_cube.dart <input.png> [--title="Filter Name"] [--output=output.cube]
//
// The input PNG must be 512x512 with the same 8x8 tile layout as the
// identity HALD (64x64 LUT, 8 tiles per row).

import 'dart:io';

import 'package:image/image.dart' as img;

void main(List<String> args) {
  if (args.isEmpty) {
    print('Usage: dart run tool/hald_to_cube.dart <input.png> [--title="Name"] [--output=path.cube]');
    exit(1);
  }

  final inputPath = args.firstWhere((a) => !a.startsWith('--'));
  final titleArg = args.firstWhere((a) => a.startsWith('--title='), orElse: () => '');
  final outputArg = args.firstWhere((a) => a.startsWith('--output='), orElse: () => '');

  final title = titleArg.isNotEmpty ? titleArg.split('=').skip(1).join('=').replaceAll('"', '') : 'Untitled';
  final outputPath = outputArg.isNotEmpty
      ? outputArg.split('=').skip(1).join('=')
      : 'assets/luts/${_sanitize(title)}.cube';

  final bytes = File(inputPath).readAsBytesSync();
  final image = img.decodePng(bytes);
  if (image == null) {
    print('Error: Failed to decode PNG: $inputPath');
    exit(1);
  }

  if (image.width != 512 || image.height != 512) {
    print('Error: Expected 512x512 PNG, got ${image.width}x${image.height}');
    exit(1);
  }

  const lutSize = 64;
  const tilesPerRow = 8;

  final buffer = StringBuffer();
  buffer.writeln('TITLE "$title"');
  buffer.writeln('LUT_3D_SIZE $lutSize');
  buffer.writeln('');

  // .cube order: R fastest, G middle, B slowest
  for (int blueSlice = 0; blueSlice < lutSize; blueSlice++) {
    final tileRow = blueSlice ~/ tilesPerRow;
    final tileCol = blueSlice % tilesPerRow;
    final tileOriginX = tileCol * lutSize;
    final tileOriginY = tileRow * lutSize;

    for (int green = 0; green < lutSize; green++) {
      for (int red = 0; red < lutSize; red++) {
        final px = tileOriginX + red;
        final py = tileOriginY + green;
        final pixel = image.getPixel(px, py);

        final r = (pixel.r / 255.0).toStringAsFixed(6);
        final g = (pixel.g / 255.0).toStringAsFixed(6);
        final b = (pixel.b / 255.0).toStringAsFixed(6);

        buffer.writeln('$r $g $b');
      }
    }
  }

  final outFile = File(outputPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsStringSync(buffer.toString());
  print('LUT written to $outputPath (${lutSize}x${lutSize}x$lutSize, title: "$title")');
}

String _sanitize(String name) {
  return name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_').replaceAll(RegExp(r'_+'), '_');
}
