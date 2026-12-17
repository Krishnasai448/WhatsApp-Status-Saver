import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/toast_helper.dart';
import '../../domain/entities/status_item.dart';
import '../../domain/entities/status_source.dart';
import '../providers/app_providers.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/saf_onboarding_sheet.dart';
import '../widgets/source_switcher_pill.dart';
import '../widgets/status_grid_card.dart';
import 'media_viewer_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final Set<StatusSource> _promptedSources = {};

  void _maybePromptOnboarding(StatusSource source) {
    if (_promptedSources.contains(source)) return;
    _promptedSources.add(source);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _showOnboardingSheet(source);
    });
  }

  void _showOnboardingSheet(StatusSource source) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafOnboardingSheet(
        source: source,
        onGrantTap: () async {
          final granted =
              await ref.read(statusActionsProvider).requestPermission(source);
          if (!mounted) return;
          if (granted) {
            ToastHelper.show(context, '${source.label} access granted');
          } else {
            ToastHelper.show(
              context,
              'Folder access was cancelled',
              isError: true,
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeTab = ref.watch(activeTabProvider);
    final selectedSource = ref.watch(selectedSourceProvider);
    final selectedIds = ref.watch(selectionProvider);
    final themeMode = ref.watch(themeModeProvider);
    final isMultiSelect = selectedIds.isNotEmpty;

    final AsyncValue<List<StatusItem>> activeItemsAsync = switch (activeTab) {
      0 => ref.watch(imageStatusesProvider),
      1 => ref.watch(videoStatusesProvider),
      _ => ref.watch(savedStatusesProvider),
    };

    final permissionAsync = ref.watch(permissionGrantedProvider);

    return Scaffold(
      appBar: isMultiSelect
          ? _buildSelectionAppBar(
              context,
              selectedIds: selectedIds,
              items: activeItemsAsync.asData?.value ?? const [],
              isSavedTab: activeTab == 2,
            )
          : _buildMainAppBar(
              context,
              selectedSource: selectedSource,
              themeMode: themeMode,
              showSourceSwitcher: activeTab != 2,
            ),
      body: activeTab == 2
          ? _buildGridBody(
              context,
              itemsAsync: activeItemsAsync,
              emptyIcon: Icons.bookmark_border_rounded,
              emptyTitle: 'No saved statuses yet',
              emptySubtitle:
                  'Tap the download icon on any photo or video to save it in lossless HD to your Gallery.',
            )
          : permissionAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.emerald),
              ),
              error: (err, _) => EmptyStateView(
                icon: Icons.error_outline_rounded,
                title: 'Unable to check storage permission',
                subtitle: err.toString(),
                actionLabel: 'Retry',
                onAction: () => ref.invalidate(permissionGrantedProvider),
              ),
              data: (hasPerm) {
                if (!hasPerm) {
                  _maybePromptOnboarding(selectedSource);
                  return EmptyStateView(
                    icon: Icons.folder_open_rounded,
                    title: 'Grant ${selectedSource.label} Access',
                    subtitle:
                        'Android requires a one-time folder permission to read ${selectedSource.label} statuses offline.',
                    actionLabel: 'Allow Folder Access',
                    onAction: () => _showOnboardingSheet(selectedSource),
                  );
                }

                return _buildGridBody(
                  context,
                  itemsAsync: activeItemsAsync,
                  emptyIcon: activeTab == 0
                      ? Icons.photo_library_outlined
                      : Icons.video_library_outlined,
                  emptyTitle:
                      activeTab == 0 ? 'No photo statuses found' : 'No video statuses found',
                  emptySubtitle:
                      'View a status in ${selectedSource.label} first, then pull down to refresh.',
                );
              },
            ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).dividerColor,
              width: 1,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: activeTab,
          onDestinationSelected: (idx) {
            HapticFeedback.selectionClick();
            ref.read(activeTabProvider.notifier).setTab(idx);
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.photo_outlined),
              selectedIcon: Icon(Icons.photo_rounded),
              label: 'Images',
            ),
            NavigationDestination(
              icon: Icon(Icons.play_circle_outline_rounded),
              selectedIcon: Icon(Icons.play_circle_rounded),
              label: 'Videos',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder_rounded),
              label: 'Saved',
            ),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildMainAppBar(
    BuildContext context, {
    required StatusSource selectedSource,
    required ThemeMode themeMode,
    required bool showSourceSwitcher,
  }) {
    final themeIcon = switch (themeMode) {
      ThemeMode.dark => Icons.dark_mode_rounded,
      ThemeMode.light => Icons.light_mode_rounded,
      ThemeMode.system => Icons.brightness_auto_rounded,
    };

    return AppBar(
      titleSpacing: 16,
      title: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.emerald.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.shield_rounded,
              color: AppColors.emerald,
              size: 16,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'StatusVault',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
          ),
        ],
      ),
      actions: [
        if (showSourceSwitcher)
          SourceSwitcherPill(
            selected: selectedSource,
            onChanged: (source) =>
                ref.read(selectedSourceProvider.notifier).select(source),
          ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Theme: ${themeMode.name}',
          onPressed: () {
            HapticFeedback.selectionClick();
            ref.read(themeModeProvider.notifier).cycleTheme();
          },
          icon: Icon(themeIcon, size: 20),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(
    BuildContext context, {
    required Set<String> selectedIds,
    required List<StatusItem> items,
    required bool isSavedTab,
  }) {
    final selectedItems =
        items.where((item) => selectedIds.contains(item.id)).toList();

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close_rounded),
        onPressed: () => ref.read(selectionProvider.notifier).clear(),
      ),
      title: Text(
        '${selectedIds.length} selected',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
      actions: [
        IconButton(
          tooltip: 'Select all',
          icon: const Icon(Icons.select_all_rounded),
          onPressed: () {
            if (selectedIds.length == items.length) {
              ref.read(selectionProvider.notifier).clear();
            } else {
              ref
                  .read(selectionProvider.notifier)
                  .selectAll(items.map((e) => e.id));
            }
          },
        ),
        if (!isSavedTab)
          IconButton(
            tooltip: 'Save selected',
            icon: const Icon(Icons.download_rounded, color: AppColors.emerald),
            onPressed: () async {
              HapticFeedback.mediumImpact();
              final savedCount = await ref
                  .read(statusActionsProvider)
                  .saveBatch(selectedItems);
              ref.read(selectionProvider.notifier).clear();
              if (!context.mounted) return;
              ToastHelper.show(
                context,
                savedCount > 0
                    ? 'Saved $savedCount item${savedCount == 1 ? '' : 's'} in HD'
                    : 'Selected items are already saved',
              );
            },
          ),
        IconButton(
          tooltip: 'Share selected',
          icon: const Icon(Icons.share_rounded),
          onPressed: () async {
            HapticFeedback.lightImpact();
            await ref.read(statusActionsProvider).shareItems(selectedItems);
            ref.read(selectionProvider.notifier).clear();
          },
        ),
        if (isSavedTab)
          IconButton(
            tooltip: 'Delete selected',
            icon: const Icon(Icons.delete_outline_rounded,
                color: AppColors.danger),
            onPressed: () async {
              HapticFeedback.mediumImpact();
              final deleted = await ref
                  .read(statusActionsProvider)
                  .deleteSavedBatch(selectedItems);
              ref.read(selectionProvider.notifier).clear();
              if (!context.mounted) return;
              if (deleted > 0) {
                ToastHelper.show(
                  context,
                  'Deleted $deleted item${deleted == 1 ? '' : 's'}',
                );
              }
            },
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildGridBody(
    BuildContext context, {
    required AsyncValue<List<StatusItem>> itemsAsync,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
  }) {
    final selectedIds = ref.watch(selectionProvider);
    final isMultiSelect = selectedIds.isNotEmpty;

    return RefreshIndicator(
      color: AppColors.emerald,
      onRefresh: () => ref.read(statusActionsProvider).refreshAll(),
      child: itemsAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.emerald),
        ),
        error: (error, _) => EmptyStateView(
          icon: Icons.warning_amber_rounded,
          title: 'Could not load statuses',
          subtitle: error.toString(),
          actionLabel: 'Refresh',
          onAction: () => ref.read(statusActionsProvider).refreshAll(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyStateView(
              icon: emptyIcon,
              title: emptyTitle,
              subtitle: emptySubtitle,
              actionLabel: 'Refresh',
              onAction: () => ref.read(statusActionsProvider).refreshAll(),
            );
          }

          final width = MediaQuery.sizeOf(context).width;
          final crossAxisCount = width >= 600 ? 3 : 2;

          return GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.78,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final isSelected = selectedIds.contains(item.id);

              return StatusGridCard(
                item: item,
                isSelected: isSelected,
                isMultiSelectActive: isMultiSelect,
                onLongPress: () =>
                    ref.read(selectionProvider.notifier).toggle(item.id),
                onTap: () {
                  if (isMultiSelect) {
                    ref.read(selectionProvider.notifier).toggle(item.id);
                    return;
                  }
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MediaViewerScreen(
                        items: items,
                        initialIndex: index,
                      ),
                    ),
                  );
                },
                onQuickSave: () async {
                  if (item.isSaved) {
                    ToastHelper.show(context, 'Already saved to Gallery');
                    return;
                  }
                  final ok =
                      await ref.read(statusActionsProvider).saveSingle(item);
                  if (!context.mounted) return;
                  ToastHelper.show(
                    context,
                    ok ? 'Saved in lossless HD' : 'Failed to save status',
                    isError: !ok,
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
