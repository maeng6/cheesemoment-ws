import 'package:flutter/services.dart';

/// Converts images to sRGB color space using platform-native APIs.
///
/// On iOS, uses Core Graphics to detect and convert Display P3
/// (or other non-sRGB profiles) to sRGB. Returns original bytes
/// if already sRGB or if conversion is unavailable.
class ColorSpaceConverter {
  ColorSpaceConverter._();

  static const _channel = MethodChannel('com.cheesemoment.weddingsnap/color_space');

  /// Convert image bytes to sRGB. Returns original if already sRGB.
  static Future<Uint8List> toSrgb(Uint8List imageBytes) async {
    try {
      final result = await _channel.invokeMethod<Uint8List>(
        'convertToSrgb',
        imageBytes,
      );
      return result ?? imageBytes;
    } on MissingPluginException {
      // Platform doesn't support conversion (e.g. Android)
      return imageBytes;
    }
  }
}
