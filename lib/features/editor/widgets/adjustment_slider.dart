import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';

/// A single adjustment slider row with icon, label, slider, and value display.
///
/// Double-tap the slider thumb to reset value to 0.
class AdjustmentSliderWidget extends StatelessWidget {
  const AdjustmentSliderWidget({
    super.key,
    this.icon,
    this.iconWidget,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final IconData? icon;
  final Widget? iconWidget;
  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (iconWidget != null)
            iconWidget!
          else
            Icon(
              icon ?? Icons.tune,
              size: 18,
              color: AppTheme.textSecondary.withValues(alpha: 0.7),
            ),
          const SizedBox(width: 8),
          SizedBox(
            width: 36,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onDoubleTap: () {
                HapticFeedback.lightImpact();
                onChanged(0);
              },
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                    elevation: 2,
                    pressedElevation: 4,
                  ),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                  activeTrackColor: AppTheme.accent1,
                  inactiveTrackColor: AppTheme.accent1.withValues(alpha: 0.15),
                  thumbColor: Colors.white,
                  overlayColor: AppTheme.accent1.withValues(alpha: 0.1),
                ),
                child: Slider(
                  value: value.clamp(min, max),
                  min: min,
                  max: max,
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              value.round().toString(),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: value != 0
                    ? AppTheme.textPrimary
                    : AppTheme.textSecondary.withValues(alpha: 0.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
