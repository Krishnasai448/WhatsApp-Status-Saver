import '../entities/status_item.dart';
import '../entities/status_source.dart';

abstract class StatusRepository {
  Future<bool> hasPermission(StatusSource source);
  Future<bool> requestFolderPermission(StatusSource source);
  Future<List<StatusItem>> getStatuses(StatusSource source);
  Future<List<StatusItem>> getSavedStatuses();
  Future<bool> saveStatusToGallery(StatusItem item);
  Future<bool> deleteSavedStatus(StatusItem item);
  Future<String> materializeToCache(StatusItem item);
  Future<String?> getVideoThumbnail(StatusItem item);
}
