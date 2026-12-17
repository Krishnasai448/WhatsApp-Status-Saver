import 'dart:io';
import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/toast_helper.dart';
import '../../domain/entities/status_item.dart';
import '../providers/app_providers.dart';

class MediaViewerScreen extends ConsumerStatefulWidget {
  const MediaViewerScreen({
    super.key,
    required this.items,
    required this.initialIndex,
  });

  final List<StatusItem> items;
  final int initialIndex;

  @override
  ConsumerState<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends ConsumerState<MediaViewerScreen> {
  late final PageController _pageController;
  late List<StatusItem> _items;
  late int _currentIndex;
  bool _isActionBusy = false;

  @override
  void initState() {
    super.initState();
    _items = List<StatusItem>.from(widget.items);
    _currentIndex = widget.initialIndex.clamp(0, _items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  StatusItem get _currentItem => _items[_currentIndex];

  Future<void> _handleSave() async {
    if (_isActionBusy) return;
    if (_currentItem.isSaved) {
      ToastHelper.show(context, 'Already saved in Gallery');
      return;
    }
    setState(() => _isActionBusy = true);
    HapticFeedback.mediumImpact();
    try {
      final ok = await ref.read(statusActionsProvider).saveSingle(_currentItem);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _items[_currentIndex] = _currentItem.copyWith(isSaved: true);
        });
        ToastHelper.show(context, 'Saved in lossless HD');
      } else {
        ToastHelper.show(context, 'Could not save status', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handleShare() async {
    if (_isActionBusy) return;
    HapticFeedback.lightImpact();
    await ref.read(statusActionsProvider).shareItems([_currentItem]);
  }

  Future<void> _handleDelete() async {
    if (_isActionBusy || !_currentItem.isFromSavedFolder) return;
    setState(() => _isActionBusy = true);
    HapticFeedback.mediumImpact();
    try {
      final ok =
          await ref.read(statusActionsProvider).deleteSavedSingle(_currentItem);
      if (!mounted) return;
      if (ok) {
        ToastHelper.show(context, 'Deleted from StatusVault');
        setState(() {
          _items.removeAt(_currentIndex);
          if (_items.isEmpty) {
            Navigator.of(context).pop();
            return;
          }
          if (_currentIndex >= _items.length) {
            _currentIndex = _items.length - 1;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.45),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_currentIndex + 1} / ${_items.length}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              Formatters.fileSize(_currentItem.sizeBytes),
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            itemCount: _items.length,
            onPageChanged: (idx) => setState(() => _currentIndex = idx),
            itemBuilder: (context, index) {
              final item = _items[index];
              if (item.isVideo) {
                return _VideoStatusPage(
                  key: ValueKey(item.id),
                  item: item,
                  isActive: index == _currentIndex,
                );
              }
              return _ImageStatusPage(
                key: ValueKey(item.id),
                item: item,
              );
            },
          ),

          // Floating Bottom Action Pill
          Positioned(
            left: 20,
            right: 20,
            bottom: 24,
            child: SafeArea(
              top: false,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.darkSurface.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.darkBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!_currentItem.isFromSavedFolder) ...[
                        _ViewerActionButton(
                          icon: _currentItem.isSaved
                              ? Icons.check_circle_rounded
                              : Icons.download_rounded,
                          label: _currentItem.isSaved ? 'Saved' : 'Save HD',
                          accent: AppColors.emerald,
                          onTap: _handleSave,
                        ),
                        const SizedBox(width: 12),
                      ],
                      _ViewerActionButton(
                        icon: Icons.share_rounded,
                        label: 'Share / Repost',
                        accent: Colors.white,
                        onTap: _handleShare,
                      ),
                      if (_currentItem.isFromSavedFolder) ...[
                        const SizedBox(width: 12),
                        _ViewerActionButton(
                          icon: Icons.delete_outline_rounded,
                          label: 'Delete',
                          accent: AppColors.danger,
                          onTap: _handleDelete,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ViewerActionButton extends StatelessWidget {
  const _ViewerActionButton({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImageStatusPage extends ConsumerStatefulWidget {
  const _ImageStatusPage({super.key, required this.item});
  final StatusItem item;

  @override
  ConsumerState<_ImageStatusPage> createState() => _ImageStatusPageState();
}

class _ImageStatusPageState extends ConsumerState<_ImageStatusPage> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _toggleDoubleTapZoom() {
    if (_transformController.value != Matrix4.identity()) {
      _transformController.value = Matrix4.identity();
    } else {
      _transformController.value = Matrix4.diagonal3Values(2.2, 2.2, 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pathAsync = ref.watch(mediaPreviewPathProvider(widget.item));
    return pathAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.emerald),
      ),
      error: (_, __) => const Center(
        child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 42),
      ),
      data: (path) {
        if (path == null || !File(path).existsSync()) {
          return const Center(
            child:
                Icon(Icons.broken_image_rounded, color: Colors.white54, size: 42),
          );
        }
        return GestureDetector(
          onDoubleTap: _toggleDoubleTapZoom,
          child: InteractiveViewer(
            transformationController: _transformController,
            minScale: 1.0,
            maxScale: 4.0,
            child: Center(
              child: Hero(
                tag: 'status_hero_${widget.item.id}',
                child: Image.file(
                  File(path),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _VideoStatusPage extends ConsumerStatefulWidget {
  const _VideoStatusPage({
    super.key,
    required this.item,
    required this.isActive,
  });

  final StatusItem item;
  final bool isActive;

  @override
  ConsumerState<_VideoStatusPage> createState() => _VideoStatusPageState();
}

class _VideoStatusPageState extends ConsumerState<_VideoStatusPage> {
  VideoPlayerController? _videoController;
  ChewieController? _chewieController;
  bool _isMuted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant _VideoStatusPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive != widget.isActive && _videoController != null) {
      if (widget.isActive) {
        _videoController!.play();
      } else {
        _videoController!.pause();
      }
    }
  }

  Future<void> _initPlayer() async {
    try {
      final repo = ref.read(statusRepositoryProvider);
      final localPath = await repo.materializeToCache(widget.item);
      if (!mounted) return;

      final vc = VideoPlayerController.file(File(localPath));
      await vc.initialize();
      if (!mounted) {
        await vc.dispose();
        return;
      }

      final cc = ChewieController(
        videoPlayerController: vc,
        autoPlay: widget.isActive,
        looping: true,
        allowMuting: true,
        allowFullScreen: false,
        showControlsOnInitialize: false,
        materialProgressColors: ChewieProgressColors(
          playedColor: AppColors.emerald,
          handleColor: AppColors.emerald,
          bufferedColor: Colors.white38,
          backgroundColor: Colors.white24,
        ),
      );

      setState(() {
        _videoController = vc;
        _chewieController = cc;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  void _toggleMute() {
    final vc = _videoController;
    if (vc == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isMuted = !_isMuted;
      vc.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return const Center(
        child: Text(
          'Unable to play video',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    if (_chewieController == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.emerald),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 72, bottom: 96),
          child: Hero(
            tag: 'status_hero_${widget.item.id}',
            child: Chewie(controller: _chewieController!),
          ),
        ),
        Positioned(
          top: 96,
          right: 16,
          child: Material(
            color: Colors.black.withValues(alpha: 0.55),
            shape: const CircleBorder(),
            child: IconButton(
              tooltip: _isMuted ? 'Unmute' : 'Mute',
              icon: Icon(
                _isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                color: Colors.white,
                size: 20,
              ),
              onPressed: _toggleMute,
            ),
          ),
        ),
      ],
    );
  }
}
