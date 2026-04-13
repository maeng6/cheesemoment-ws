import 'package:flutter/material.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';

/// A horizontal slider for adjusting filter intensity (0-100%).
class FilterIntensitySlider extends StatelessWidget {
  const FilterIntensitySlider({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// Current intensity (0.0 - 1.0).
  final double value;

  /// Called when the intensity changes.
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.tune_rounded,
            size: 18,
            color: AppTheme.textSecondary,
          ),
          const SizedBox(width: 8),
          Text(
            '\ud544\ud130',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppTheme.textSecondary,
                ),
          ),
          Expanded(
            child: Slider(
              value: value,
              onChanged: onChanged,
              activeColor: AppTheme.accent1,
              inactiveColor: AppTheme.accent1.withValues(alpha: 0.2),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${(value * 100).round()}%',
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppTheme.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
