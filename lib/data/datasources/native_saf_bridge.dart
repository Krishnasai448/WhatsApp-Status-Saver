import 'package:flutter/services.dart';
import '../../core/constants/storage_constants.dart';

class NativeSafBridge {
  NativeSafBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(StorageConstants.safChannelName);

  final MethodChannel _channel;

  Future<String?> requestFolderPermission(String relativePath) async {
    return _channel.invokeMethod<String>(
      'requestFolderPermission',
      {'relativePath': relativePath},
    );
  }

  Future<bool> hasPersistedPermission(String treeUri) async {
    final result = await _channel.invokeMethod<bool>(
      'hasPersistedPermission',
      {'treeUri': treeUri},
    );
    return result ?? false;
  }

  Future<List<Map<dynamic, dynamic>>> listStatuses(String treeUri) async {
    final raw = await _channel.invokeMethod<List<dynamic>>(
      'listStatuses',
      {'treeUri': treeUri},
    );
    if (raw == null) return const [];
    return raw.cast<Map<dynamic, dynamic>>();
  }

  Future<List<Map<dynamic, dynamic>>> listSavedStatuses() async {
    final raw = await _channel.invokeMethod<List<dynamic>>('listSavedStatuses');
    if (raw == null) return const [];
    return raw.cast<Map<dynamic, dynamic>>();
  }

  Future<String?> saveToGallery({
    required String contentUri,
    required String fileName,
    required String mimeType,
    required bool isVideo,
  }) async {
    return _channel.invokeMethod<String>(
      'saveToGallery',
      {
        'contentUri': contentUri,
        'fileName': fileName,
        'mimeType': mimeType,
        'isVideo': isVideo,
      },
    );
  }

  Future<bool> deleteSavedMedia(String mediaUri) async {
    final deleted = await _channel.invokeMethod<bool>(
      'deleteSavedMedia',
      {'mediaUri': mediaUri},
    );
    return deleted ?? false;
  }

  Future<String> materializeToCache({
    required String contentUri,
    required String fileName,
  }) async {
    final path = await _channel.invokeMethod<String>(
      'materializeToCache',
      {
        'contentUri': contentUri,
        'fileName': fileName,
      },
    );
    if (path == null || path.isEmpty) {
      throw Exception('Failed to materialize status media to local cache');
    }
    return path;
  }

  Future<String?> getVideoThumbnail({
    required String contentUri,
    required String cacheKey,
  }) async {
    return _channel.invokeMethod<String>(
      'getVideoThumbnail',
      {
        'contentUri': contentUri,
        'cacheKey': cacheKey,
      },
    );
  }
}
