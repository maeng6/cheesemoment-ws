import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';

/// A single filter thumbnail in the horizontal filter strip.
///
/// Priority: [filteredImageBytes] (GPU-rendered preview) > [imageBytes] (original).
class FilterThumbnail extends StatelessWidget {
  const FilterThumbnail({
    super.key,
    required this.label,
    required this.imageBytes,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.filteredImageBytes,
    this.isOriginal = false,
  });

  final String label;
  final Uint8List imageBytes;
  /// GPU-rendered thumbnail with filter applied.
  final Uint8List? filteredImageBytes;
  final bool isSelected;
  final VoidCallback onTap;
  final String? icon;
  final bool isOriginal;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isSelected ? AppTheme.accent1 : Colors.transparent,
                  width: 2,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.memory(
                      filteredImageBytes ?? imageBytes,
                      fit: BoxFit.cover,
                      cacheWidth: 120,
                      filterQuality: FilterQuality.medium,
                    ),
                    if (icon != null)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.3),
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            icon!,
                            style: const TextStyle(fontSize: 18),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                color: isSelected ? AppTheme.accent1 : Colors.black,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
