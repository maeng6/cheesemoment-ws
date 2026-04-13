import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Utility functions for image loading and conversion.
class ImageUtils {
  ImageUtils._();

  /// Load an asset image as a [ui.Image].
  static Future<ui.Image> loadAssetImage(String assetPath) async {
    final data = await rootBundle.load(assetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Load a [Uint8List] (e.g. from file or picker) as a [ui.Image].
  static Future<ui.Image> loadImageFromBytes(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Ensures image bytes are in a format decodable by the `image` package
  /// (JPEG/PNG). Converts HEIC and other platform-native formats using
  /// Flutter's native codec (which supports HEIC, WebP, etc.).
  ///
  /// Must be called on the main thread (uses ui.instantiateImageCodec).
  static Future<Uint8List> ensureDecodableFormat(Uint8List bytes) async {
    // Quick check: can the `image` package decode it?
    final canDecode = await Isolate.run(() => img.decodeImage(bytes) != null);
    if (canDecode) return bytes;

    debugPrint('ImageUtils: format not supported by image package, converting via Flutter codec...');

    // Use Flutter's native codec (supports HEIC, WebP, etc.)
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    // Get raw RGBA pixel data
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    final height = image.height;
    image.dispose();
    codec.dispose();

    if (byteData == null) {
      debugPrint('ImageUtils: failed to get raw pixels, returning original bytes');
      return bytes;
    }

    // Re-encode as JPEG using the `image` package (in isolate)
    final rgbaBytes = byteData.buffer.asUint8List();
    return await Isolate.run(() {
      final imgImage = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: rgbaBytes.buffer,
        order: img.ChannelOrder.rgba,
        numChannels: 4,
      );
      return Uint8List.fromList(img.encodeJpg(imgImage, quality: 97));
    });
  }

  /// Bakes EXIF orientation into pixel data, returning correctly-oriented JPEG.
  ///
  /// HEIC/JPEG files from iPhone cameras often have EXIF orientation tags
  /// (e.g. tag 6 = 90° CW for portrait). This method reads the orientation,
  /// applies the rotation/flip to the pixel data, and re-encodes as JPEG
  /// with orientation = 1 (normal).
  ///
  /// Returns original bytes if:
  /// - The image can't be decoded by the `image` package
  /// - Orientation is already normal (tag = 1 or absent)
  ///
  /// Runs in a Dart isolate to avoid blocking the UI thread.
  static Future<Uint8List> normalizeOrientation(Uint8List bytes) async {
    return await Isolate.run(() => _normalizeOrientationSync(bytes));
  }

  static Uint8List _normalizeOrientationSync(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return bytes;

    // Check if EXIF orientation needs correction
    final orientTag = decoded.exif.imageIfd[0x0112]; // Orientation tag
    final orientation = orientTag?.toInt() ?? 1;
    if (orientation == 1) return bytes; // Already normal

    // Apply EXIF orientation to pixel data
    final oriented = img.bakeOrientation(decoded);
    return Uint8List.fromList(img.encodeJpg(oriented, quality: 97));
  }

  /// Combined format check + orientation fix in a single isolate decode.
  ///
  /// Avoids decoding the image twice (once for format check, once for EXIF).
  /// Falls back to Flutter native codec for HEIC/WebP, then normalizes in isolate.
  static Future<Uint8List> prepareImage(Uint8List bytes) async {
    // First try: decode + fix orientation in one isolate pass
    final result = await Isolate.run(() {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null; // Needs native codec (HEIC etc.)

      // Check EXIF orientation
      final orientTag = decoded.exif.imageIfd[0x0112];
      final orientation = orientTag?.toInt() ?? 1;
      if (orientation == 1) return bytes; // Already fine

      final oriented = img.bakeOrientation(decoded);
      return Uint8List.fromList(img.encodeJpg(oriented, quality: 97));
    });

    if (result != null) return result;

    // Fallback: HEIC/WebP → decode via Flutter native codec → JPEG
    debugPrint('ImageUtils: converting via Flutter codec + orientation fix...');
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final width = image.width;
    final height = image.height;
    image.dispose();
    codec.dispose();

    if (byteData == null) return bytes;

    final rgbaBytes = byteData.buffer.asUint8List();
    return await Isolate.run(() {
      final imgImage = img.Image.fromBytes(
        width: width,
        height: height,
        bytes: rgbaBytes.buffer,
        order: img.ChannelOrder.rgba,
        numChannels: 4,
      );
      return Uint8List.fromList(img.encodeJpg(imgImage, quality: 97));
    });
  }

  /// Resize an [img.Image] keeping aspect ratio, fitting within [maxDim].
  static img.Image resizeToFit(img.Image image, int maxDim) {
    if (image.width <= maxDim && image.height <= maxDim) return image;

    final double scale;
    if (image.width > image.height) {
      scale = maxDim / image.width;
    } else {
      scale = maxDim / image.height;
    }

    return img.copyResize(
      image,
      width: (image.width * scale).round(),
      height: (image.height * scale).round(),
      interpolation: img.Interpolation.linear,
    );
  }

  /// Convert [ui.Image] to RGBA [Uint8List].
  static Future<Uint8List> imageToRgbaBytes(ui.Image image) async {
    final byteData = await image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    return byteData!.buffer.asUint8List();
  }

  /// Convert [img.Image] (from `image` package) to [ui.Image].
  static Future<ui.Image> imgImageToUiImage(img.Image image) async {
    final pngBytes = img.encodePng(image);
    return loadImageFromBytes(Uint8List.fromList(pngBytes));
  }
}
