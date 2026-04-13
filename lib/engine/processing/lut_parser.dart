/// Result of parsing a .cube LUT file.
class LutParseResult {
  /// The parsed color entries as a list of [r, g, b] triples.
  ///
  /// Each value is a double in the range [0.0, 1.0].
  /// The list length equals `size * size * size`.
  final List<List<double>> data;

  /// The LUT cube dimension (e.g. 33 or 64).
  final int size;

  const LutParseResult({required this.data, required this.size});
}

/// Parses Adobe/Resolve .cube LUT files into structured color data.
///
/// A .cube file contains a header section with metadata lines and a
/// data section with one RGB triple per line. This parser extracts
/// the `LUT_3D_SIZE` value and all color entries.
///
/// Example .cube format:
/// ```
/// # Comment
/// TITLE "My LUT"
/// LUT_3D_SIZE 64
/// DOMAIN_MIN 0.0 0.0 0.0
/// DOMAIN_MAX 1.0 1.0 1.0
/// 0.000000 0.000000 0.000000
/// 0.015625 0.000000 0.000000
/// ...
/// ```
class LutParser {
  /// Header line prefixes that should be skipped during parsing.
  static const _headerPrefixes = [
    '#',
    'TITLE',
    'LUT_3D_SIZE',
    'DOMAIN_MIN',
    'DOMAIN_MAX',
  ];

  /// Parses a .cube file string and returns the color data with LUT size.
  ///
  /// The returned [LutParseResult.data] contains `size^3` entries ordered
  /// with red varying fastest, then green, then blue (standard .cube
  /// ordering).
  ///
  /// Throws [FormatException] if:
  /// - No `LUT_3D_SIZE` header is found.
  /// - The number of data entries does not match `size^3`.
  static LutParseResult parse(String cubeFileContent) {
    final lines = cubeFileContent.split('\n');
    int? lutSize;
    final data = <List<double>>[];

    for (final rawLine in lines) {
      final line = rawLine.trim();

      // Skip empty lines
      if (line.isEmpty) continue;

      // Extract LUT size from header
      if (line.startsWith('LUT_3D_SIZE')) {
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          lutSize = int.tryParse(parts[1]);
        }
        continue;
      }

      // Skip other header/comment lines
      if (_isHeaderLine(line)) continue;

      // Parse data line: three whitespace-separated float values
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

    if (lutSize == null) {
      throw const FormatException(
        'Invalid .cube file: missing LUT_3D_SIZE header.',
      );
    }

    final expectedEntries = lutSize * lutSize * lutSize;
    if (data.length != expectedEntries) {
      throw FormatException(
        'Invalid .cube file: expected $expectedEntries entries '
        '(size=$lutSize), but found ${data.length}.',
      );
    }

    return LutParseResult(data: data, size: lutSize);
  }

  /// Returns true if [line] starts with a recognized header/comment prefix.
  static bool _isHeaderLine(String line) {
    for (final prefix in _headerPrefixes) {
      if (line.startsWith(prefix)) return true;
    }
    return false;
  }
}
