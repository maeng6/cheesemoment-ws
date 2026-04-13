import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Generates a 512x512 2D tiled LUT texture from parsed 3D LUT data.
///
/// The output texture arranges the LUT as an 8x8 grid of tiles (for a
/// 64-size LUT). Each tile is [lutSize] x [lutSize] pixels and represents
/// one slice of the blue channel. Within each tile, the x-axis corresponds
/// to red and the y-axis corresponds to green.
///
/// The tiling layout matches the convention used by the GLSL shader:
/// ```
///   tile column = blueSlice % tilesPerRow
///   tile row    = blueSlice / tilesPerRow
/// ```
///
/// For a 64-size LUT this produces:
/// - 64 blue slices arranged in an 8x8 grid
/// - Each tile is 64x64 pixels
/// - Total texture size: 512x512 pixels
///
/// The texture uses **Float32** pixel format to preserve full LUT precision.
/// This eliminates 8-bit quantization artifacts (banding on sky gradients,
/// contour shadows on skin tones) that occur when LUT values are rounded
/// to 0-255 integers.
class LutTextureGenerator {
  /// The width and height of the output texture in pixels.
  static const int textureSize = 512;

  /// Generates a [ui.Image] from parsed LUT data.
  ///
  /// Parameters:
  /// - [lutData]: A list of `lutSize^3` entries, each being `[r, g, b]` in
  ///   the range [0.0, 1.0]. The entries are ordered with red varying
  ///   fastest, then green, then blue (standard .cube file ordering).
  /// - [lutSize]: The cube dimension (e.g. 64). Must divide evenly into
  ///   [textureSize] so that `512 / lutSize` is an integer.
  ///
  /// Returns a 512x512 RGBA Float32 [ui.Image] suitable for use as a
  /// shader sampler.
  static Future<ui.Image> generate({
    required List<List<double>> lutData,
    required int lutSize,
  }) {
    final tilesPerRow = textureSize ~/ lutSize; // 8 for lutSize=64

    // Allocate RGBA Float32 pixel buffer: 512 * 512 * 4 floats
    final pixels = Float32List(textureSize * textureSize * 4);

    for (int blueSlice = 0; blueSlice < lutSize; blueSlice++) {
      // Determine the tile position in the grid
      final tileRow = blueSlice ~/ tilesPerRow;
      final tileCol = blueSlice % tilesPerRow;

      // Pixel origin of this tile in the output texture
      final tileOriginX = tileCol * lutSize;
      final tileOriginY = tileRow * lutSize;

      for (int green = 0; green < lutSize; green++) {
        for (int red = 0; red < lutSize; red++) {
          // .cube files are ordered: red fastest, then green, then blue
          final lutIndex =
              blueSlice * lutSize * lutSize + green * lutSize + red;
          final entry = lutData[lutIndex];

          // Map to pixel position within the tile
          final px = tileOriginX + red;
          final py = tileOriginY + green;

          // Write RGBA float values (full precision, no 8-bit rounding)
          final offset = (py * textureSize + px) * 4;
          pixels[offset + 0] = entry[0].clamp(0.0, 1.0); // R
          pixels[offset + 1] = entry[1].clamp(0.0, 1.0); // G
          pixels[offset + 2] = entry[2].clamp(0.0, 1.0); // B
          pixels[offset + 3] = 1.0;                       // A (fully opaque)
        }
      }
    }

    return _decodePixelsToImage(pixels);
  }

  /// Decodes raw RGBA Float32 pixel data into a [ui.Image] using
  /// [ui.decodeImageFromPixels].
  static Future<ui.Image> _decodePixelsToImage(Float32List pixels) {
    final completer = Completer<ui.Image>();

    ui.decodeImageFromPixels(
      pixels.buffer.asUint8List(),
      textureSize,
      textureSize,
      ui.PixelFormat.rgbaFloat32,
      (ui.Image image) {
        completer.complete(image);
      },
    );

    return completer.future;
  }
}
