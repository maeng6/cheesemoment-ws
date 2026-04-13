import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';
import 'package:cheesemoment_wedding/core/utils/color_space_converter.dart';
import 'package:cheesemoment_wedding/core/utils/image_utils.dart';
import 'package:cheesemoment_wedding/features/filter_compare/filter_compare_screen.dart';

/// Gallery picker screen - a simple wrapper around [ImagePicker].
///
/// In most cases, the home screen directly invokes the system picker.
/// This screen can be used for a more customized gallery experience.
class GalleryPickerScreen extends StatelessWidget {
  const GalleryPickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Immediately trigger the picker
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pickImage(context);
    });

    return Scaffold(
      backgroundColor: AppTheme.accent1.withValues(alpha: 0.3),
      body: const Center(
        child: CircularProgressIndicator(color: Colors.white),
      ),
    );
  }

  Future<void> _pickImage(BuildContext context) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 4096,
      maxHeight: 4096,
    );

    if (!context.mounted) return;

    if (picked == null) {
      Navigator.of(context).pop();
      return;
    }

    final rawBytes = await picked.readAsBytes();
    final srgbBytes = await ColorSpaceConverter.toSrgb(rawBytes);
    // Convert HEIC/WebP to JPEG if needed, then bake EXIF orientation
    final decodable = await ImageUtils.ensureDecodableFormat(srgbBytes);
    final bytes = await ImageUtils.normalizeOrientation(decodable);

    if (!context.mounted) return;

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => FilterCompareScreen(imageBytes: bytes),
      ),
    );
  }
}
