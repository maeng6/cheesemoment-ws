// ignore_for_file: avoid_print

// Generates a 64x64x64 identity .cube LUT file.
//
// An identity LUT maps every color to itself (input = output).
// Use this to verify the filter pipeline: applying this LUT at intensity 1.0
// should produce a result identical to the original image.
//
// Usage:
//   dart run tool/generate_identity_cube.dart [output_path]
//   Default output: assets/luts/identity_filter.cube

import 'dart:io';

void main(List<String> args) {
  final outputPath =
      args.isNotEmpty ? args[0] : 'assets/luts/identity_filter.cube';
  const size = 64;

  final buffer = StringBuffer();
  buffer.writeln('TITLE "Identity LUT"');
  buffer.writeln('LUT_3D_SIZE $size');
  buffer.writeln('');

  // .cube order: R fastest, G middle, B slowest
  for (var b = 0; b < size; b++) {
    for (var g = 0; g < size; g++) {
      for (var r = 0; r < size; r++) {
        final rf = r / (size - 1);
        final gf = g / (size - 1);
        final bf = b / (size - 1);
        buffer.writeln(
            '${rf.toStringAsFixed(6)} ${gf.toStringAsFixed(6)} ${bf.toStringAsFixed(6)}');
      }
    }
  }

  File(outputPath).writeAsStringSync(buffer.toString());
  print('Identity LUT written to $outputPath ($size x $size x $size)');
}
