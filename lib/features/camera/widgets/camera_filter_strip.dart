import 'package:flutter/material.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';

/// Horizontal filter strip for the camera screen.
///
/// Shows small circular filter indicators that the user can tap
/// to select a filter for the camera preview.
class CameraFilterStrip extends StatelessWidget {
  const CameraFilterStrip({
    super.key,
    required this.filters,
    this.selectedFilter,
    required this.onFilterSelected,
  });

  final List<FilterModel> filters;
  final FilterModel? selectedFilter;
  final ValueChanged<FilterModel?> onFilterSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 60,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: filters.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildItem(
              label: '\uc6d0\ubcf8',
              isSelected: selectedFilter == null,
              onTap: () => onFilterSelected(null),
            );
          }

          final filter = filters[index - 1];
          return _buildItem(
            label: filter.icon ?? filter.name,
            isSelected: selectedFilter?.id == filter.id,
            onTap: () => onFilterSelected(filter),
          );
        },
      ),
    );
  }

  Widget _buildItem({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? AppTheme.accent1
                    : Colors.white.withValues(alpha: 0.2),
                border: Border.all(
                  color: isSelected
                      ? AppTheme.accent1
                      : Colors.white.withValues(alpha: 0.5),
                  width: 2,
                ),
              ),
              child: Center(
                child: Text(
                  label.length > 2 ? label.substring(0, 1) : label,
                  style: TextStyle(
                    fontSize: 14,
                    color: isSelected ? Colors.white : Colors.white70,
                    fontWeight:
                        isSelected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
