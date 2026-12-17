import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../domain/entities/status_item.dart';
import '../providers/app_providers.dart';

class StatusGridCard extends ConsumerWidget {
  const StatusGridCard({
    super.key,
    required this.item,
    required this.isSelected,
    required this.isMultiSelectActive,
    required this.onTap,
    required this.onLongPress,
    required this.onQuickSave,
  });

  final StatusItem item;
  final bool isSelected;
  final bool isMultiSelectActive;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onQuickSave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final previewAsync = ref.watch(mediaPreviewPathProvider(item));
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isSelected
        ? AppColors.emerald
        : (isDark ? AppColors.darkBorder : AppColors.lightBorder);

    return GestureDetector(
      onTap: onTap,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        onLongPress();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: borderColor,
            width: isSelected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Thumbnail / Image with Hero Transition
            Hero(
              tag: 'status_hero_${item.id}',
              child: previewAsync.when(
                data: (path) {
                  if (path == null || !File(path).existsSync()) {
                    return _buildPlaceholder(isDark);
                  }
                  return Image.file(
                    File(path),
                    fit: BoxFit.cover,
                    cacheWidth: 480,
                    errorBuilder: (_, __, ___) => _buildPlaceholder(isDark),
                  );
                },
                loading: () => _buildPlaceholder(isDark),
                error: (_, __) => _buildPlaceholder(isDark),
              ),
            ),

            // Subtle bottom gradient scrim for legibility
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.12),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.68),
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),

            // Top-left "Saved" subtle badge (for non-saved tabs)
            if (item.isSaved && !item.isFromSavedFolder)
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: AppColors.emerald.withValues(alpha: 0.6),
                      width: 1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 12,
                        color: AppColors.emerald,
                      ),
                      SizedBox(width: 3),
                      Text(
                        'Saved',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Multi-select overlay & checkbox
            if (isMultiSelectActive)
              Positioned(
                top: 8,
                right: 8,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.emerald
                        : Colors.black.withValues(alpha: 0.45),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? AppColors.emerald : Colors.white70,
                      width: 1.5,
                    ),
                  ),
                  child: isSelected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: Color(0xFF052E20),
                        )
                      : null,
                ),
              ),

            // Bottom-left video duration badge
            if (item.isVideo)
              Positioned(
                left: 8,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.play_arrow_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        Formatters.duration(item.durationMs),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Bottom-right crisp floating download button
            if (!isMultiSelectActive && !item.isFromSavedFolder)
              Positioned(
                right: 8,
                bottom: 8,
                child: Material(
                  color: item.isSaved
                      ? AppColors.emerald.withValues(alpha: 0.9)
                      : Colors.black.withValues(alpha: 0.65),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      onQuickSave();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        item.isSaved
                            ? Icons.done_all_rounded
                            : Icons.download_rounded,
                        size: 18,
                        color: item.isSaved
                            ? const Color(0xFF052E20)
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceholder(bool isDark) {
    return Container(
      color: isDark ? AppColors.darkSurfaceElevated : AppColors.lightBackground,
      child: Center(
        child: Icon(
          item.isVideo ? Icons.videocam_rounded : Icons.image_rounded,
          color: isDark
              ? AppColors.darkTextSecondary.withValues(alpha: 0.4)
              : AppColors.lightTextSecondary.withValues(alpha: 0.4),
          size: 28,
        ),
      ),
    );
  }
}
