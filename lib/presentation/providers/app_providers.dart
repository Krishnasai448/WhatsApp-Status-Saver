import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/constants/storage_constants.dart';
import '../../data/datasources/native_saf_bridge.dart';
import '../../data/repositories/status_repository_impl.dart';
import '../../domain/entities/status_item.dart';
import '../../domain/entities/status_source.dart';
import '../../domain/repositories/status_repository.dart';

/// Overridden in main.dart with the initialized SharedPreferences instance.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final nativeSafBridgeProvider = Provider<NativeSafBridge>((ref) {
  return NativeSafBridge();
});

final statusRepositoryProvider = Provider<StatusRepository>((ref) {
  return StatusRepositoryImpl(
    bridge: ref.watch(nativeSafBridgeProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});

/// Dark-first theme mode controller (Dark -> Light -> System).
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final saved = prefs.getString(StorageConstants.prefThemeMode);
    return switch (saved) {
      'light' => ThemeMode.light,
      'system' => ThemeMode.system,
      _ => ThemeMode.dark,
    };
  }

  Future<void> cycleTheme() async {
    final next = switch (state) {
      ThemeMode.dark => ThemeMode.light,
      ThemeMode.light => ThemeMode.system,
      ThemeMode.system => ThemeMode.dark,
    };
    state = next;
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString(StorageConstants.prefThemeMode, next.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

/// Active source toggle (WhatsApp vs WhatsApp Business).
class SelectedSourceNotifier extends Notifier<StatusSource> {
  @override
  StatusSource build() => StatusSource.whatsapp;

  void select(StatusSource source) {
    if (state != source) {
      state = source;
      ref.read(selectionProvider.notifier).clear();
    }
  }
}

final selectedSourceProvider =
    NotifierProvider<SelectedSourceNotifier, StatusSource>(
  SelectedSourceNotifier.new,
);

/// Active bottom navigation tab: 0 = Images, 1 = Videos, 2 = Saved.
class ActiveTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) {
    if (state != index) {
      state = index;
      ref.read(selectionProvider.notifier).clear();
    }
  }
}

final activeTabProvider = NotifierProvider<ActiveTabNotifier, int>(
  ActiveTabNotifier.new,
);

/// Checks if persisted SAF permission is granted for the selected source.
final permissionGrantedProvider = FutureProvider.autoDispose<bool>((ref) async {
  final source = ref.watch(selectedSourceProvider);
  final repo = ref.watch(statusRepositoryProvider);
  return repo.hasPermission(source);
});

/// Loads live statuses from the SAF tree URI for the active source.
final liveStatusesProvider =
    FutureProvider.autoDispose<List<StatusItem>>((ref) async {
  final hasPerm = await ref.watch(permissionGrantedProvider.future);
  if (!hasPerm) return const [];
  final source = ref.watch(selectedSourceProvider);
  final repo = ref.watch(statusRepositoryProvider);
  return repo.getStatuses(source);
});

/// Filtered Images tab items.
final imageStatusesProvider = Provider.autoDispose<AsyncValue<List<StatusItem>>>(
  (ref) => ref.watch(liveStatusesProvider).whenData(
        (items) => items.where((e) => !e.isVideo).toList(growable: false),
      ),
);

/// Filtered Videos tab items.
final videoStatusesProvider = Provider.autoDispose<AsyncValue<List<StatusItem>>>(
  (ref) => ref.watch(liveStatusesProvider).whenData(
        (items) => items.where((e) => e.isVideo).toList(growable: false),
      ),
);

/// Loads already-saved statuses from Android MediaStore (Pictures/Movies/StatusVault).
final savedStatusesProvider =
    FutureProvider.autoDispose<List<StatusItem>>((ref) async {
  final repo = ref.watch(statusRepositoryProvider);
  return repo.getSavedStatuses();
});

/// Resolves a local file path for thumbnails / grid previews / media playback.
final mediaPreviewPathProvider =
    FutureProvider.family<String?, StatusItem>((ref, item) async {
  final repo = ref.watch(statusRepositoryProvider);
  if (item.isVideo) {
    return repo.getVideoThumbnail(item);
  }
  return repo.materializeToCache(item);
});

/// Multi-select state for batch save, share, and delete.
class SelectionNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void toggle(String id) {
    final next = Set<String>.from(state);
    if (!next.add(id)) {
      next.remove(id);
    }
    state = next;
  }

  void selectAll(Iterable<String> ids) {
    state = Set<String>.from(ids);
  }

  void clear() {
    if (state.isNotEmpty) state = const {};
  }
}

final selectionProvider = NotifierProvider<SelectionNotifier, Set<String>>(
  SelectionNotifier.new,
);

/// Business actions (save, batch save, share, delete, request SAF permission).
class StatusActions {
  StatusActions(this._ref);
  final Ref _ref;

  StatusRepository get _repo => _ref.read(statusRepositoryProvider);

  Future<bool> requestPermission(StatusSource source) async {
    final granted = await _repo.requestFolderPermission(source);
    if (granted) {
      _ref.invalidate(permissionGrantedProvider);
      _ref.invalidate(liveStatusesProvider);
    }
    return granted;
  }

  Future<void> refreshAll() async {
    _ref.invalidate(permissionGrantedProvider);
    _ref.invalidate(liveStatusesProvider);
    _ref.invalidate(savedStatusesProvider);
    await Future.wait([
      _ref.read(liveStatusesProvider.future).catchError((_) => <StatusItem>[]),
      _ref.read(savedStatusesProvider.future).catchError((_) => <StatusItem>[]),
    ]);
  }

  Future<bool> saveSingle(StatusItem item) async {
    if (item.isSaved) return true;
    final ok = await _repo.saveStatusToGallery(item);
    if (ok) {
      _ref.invalidate(liveStatusesProvider);
      _ref.invalidate(savedStatusesProvider);
    }
    return ok;
  }

  Future<int> saveBatch(List<StatusItem> items) async {
    int count = 0;
    for (final item in items) {
      if (item.isSaved) continue;
      final ok = await _repo.saveStatusToGallery(item);
      if (ok) count++;
    }
    if (count > 0) {
      _ref.invalidate(liveStatusesProvider);
      _ref.invalidate(savedStatusesProvider);
    }
    return count;
  }

  Future<void> shareItems(List<StatusItem> items) async {
    if (items.isEmpty) return;
    final xFiles = <XFile>[];
    for (final item in items) {
      final path = await _repo.materializeToCache(item);
      xFiles.add(XFile(path, mimeType: item.mimeType, name: item.name));
    }
    await SharePlus.instance.share(
      ShareParams(
        files: xFiles,
        title: items.length == 1 ? 'Share Status' : 'Share ${items.length} Statuses',
      ),
    );
  }

  Future<bool> deleteSavedSingle(StatusItem item) async {
    final ok = await _repo.deleteSavedStatus(item);
    if (ok) {
      _ref.invalidate(savedStatusesProvider);
      _ref.invalidate(liveStatusesProvider);
    }
    return ok;
  }

  Future<int> deleteSavedBatch(List<StatusItem> items) async {
    int count = 0;
    for (final item in items) {
      final ok = await _repo.deleteSavedStatus(item);
      if (ok) count++;
    }
    if (count > 0) {
      _ref.invalidate(savedStatusesProvider);
      _ref.invalidate(liveStatusesProvider);
    }
    return count;
  }
}

final statusActionsProvider = Provider<StatusActions>((ref) {
  return StatusActions(ref);
});
