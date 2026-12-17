import 'package:shared_preferences/shared_preferences.dart';
import '../../domain/entities/status_item.dart';
import '../../domain/entities/status_source.dart';
import '../../domain/repositories/status_repository.dart';
import '../datasources/native_saf_bridge.dart';

class StatusRepositoryImpl implements StatusRepository {
  StatusRepositoryImpl({
    required NativeSafBridge bridge,
    required SharedPreferences prefs,
  })  : _bridge = bridge,
        _prefs = prefs;

  final NativeSafBridge _bridge;
  final SharedPreferences _prefs;

  @override
  Future<bool> hasPermission(StatusSource source) async {
    final uri = _prefs.getString(source.prefKey);
    if (uri == null || uri.isEmpty) return false;
    final stillValid = await _bridge.hasPersistedPermission(uri);
    if (!stillValid) {
      await _prefs.remove(source.prefKey);
    }
    return stillValid;
  }

  @override
  Future<bool> requestFolderPermission(StatusSource source) async {
    final grantedUri = await _bridge.requestFolderPermission(source.relativePath);
    if (grantedUri == null || grantedUri.isEmpty) return false;
    await _prefs.setString(source.prefKey, grantedUri);
    return true;
  }

  @override
  Future<List<StatusItem>> getStatuses(StatusSource source) async {
    final uri = _prefs.getString(source.prefKey);
    if (uri == null || uri.isEmpty) return const [];
    final rawList = await _bridge.listStatuses(uri);
    return rawList
        .map((map) => StatusItem.fromMap(map, source: source))
        .toList(growable: false);
  }

  @override
  Future<List<StatusItem>> getSavedStatuses() async {
    final rawList = await _bridge.listSavedStatuses();
    return rawList.map((map) => StatusItem.fromMap(map)).toList(growable: false);
  }

  @override
  Future<bool> saveStatusToGallery(StatusItem item) async {
    final savedUri = await _bridge.saveToGallery(
      contentUri: item.uri,
      fileName: item.name,
      mimeType: item.mimeType,
      isVideo: item.isVideo,
    );
    return savedUri != null && savedUri.isNotEmpty;
  }

  @override
  Future<bool> deleteSavedStatus(StatusItem item) async {
    return _bridge.deleteSavedMedia(item.uri);
  }

  @override
  Future<String> materializeToCache(StatusItem item) async {
    return _bridge.materializeToCache(
      contentUri: item.uri,
      fileName: item.name,
    );
  }

  @override
  Future<String?> getVideoThumbnail(StatusItem item) async {
    return _bridge.getVideoThumbnail(
      contentUri: item.uri,
      cacheKey: '${item.id}_${item.lastModifiedMs}',
    );
  }
}
