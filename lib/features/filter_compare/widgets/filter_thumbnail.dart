import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';

/// A single filter thumbnail in the horizontal filter strip.
///
/// Shows either a sample asset image ([sampleAssetPath]) or falls back to
/// [imageBytes]. Original thumbnails always show [imageBytes] directly.
class FilterThumbnail extends StatelessWidget {
  const FilterThumbnail({
    super.key,
    required this.label,
    required this.imageBytes,
    required this.isSelected,
    required this.onTap,
    this.icon,
    this.sampleAssetPath,
    this.isOriginal = false,
  });

  final String label;
  final Uint8List imageBytes;
  /// Asset path for pre-made sample thumbnail (e.g. 'assets/thumbnails/물들다.jpg').
  final String? sampleAssetPath;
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
                    if (sampleAssetPath != null && !isOriginal)
                      Image.asset(
                        sampleAssetPath!,
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        filterQuality: FilterQuality.medium,
                        frameBuilder: (context, child, frame, wasSyncLoaded) {
                          if (wasSyncLoaded || frame != null) return child;
                          return const _ShimmerSkeleton();
                        },
                      )
                    else
                      Image.memory(
                        imageBytes,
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

/// Shimmer skeleton shown briefly while asset image decodes.
class _ShimmerSkeleton extends StatefulWidget {
  const _ShimmerSkeleton();

  @override
  State<_ShimmerSkeleton> createState() => _ShimmerSkeletonState();
}

class _ShimmerSkeletonState extends State<_ShimmerSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-1.0 + 2.0 * _controller.value, 0),
              end: Alignment(1.0 + 2.0 * _controller.value, 0),
              colors: [
                AppTheme.accent1.withValues(alpha: 0.15),
                AppTheme.accent1.withValues(alpha: 0.08),
                AppTheme.accent1.withValues(alpha: 0.15),
              ],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}
