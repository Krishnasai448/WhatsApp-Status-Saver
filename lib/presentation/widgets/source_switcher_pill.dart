import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/status_source.dart';

class SourceSwitcherPill extends StatelessWidget {
  const SourceSwitcherPill({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final StatusSource selected;
  final ValueChanged<StatusSource> onChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerBg = isDark ? AppColors.darkSurface : AppColors.lightSurface;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: containerBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: StatusSource.values.map((source) {
          final active = source == selected;
          return GestureDetector(
            onTap: () {
              if (!active) {
                HapticFeedback.selectionClick();
                onChanged(source);
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: active ? AppColors.emerald : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                source.shortLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: active
                          ? const Color(0xFF052E20)
                          : (isDark
                              ? AppColors.darkTextSecondary
                              : AppColors.lightTextSecondary),
                    ),
              ),
            ),
          );
        }).toList(growable: false),
      ),
    );
  }
}
