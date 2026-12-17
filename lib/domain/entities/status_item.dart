import 'package:flutter/foundation.dart';
import 'status_source.dart';

@immutable
class StatusItem {
  const StatusItem({
    required this.id,
    required this.uri,
    required this.name,
    required this.mimeType,
    required this.isVideo,
    required this.sizeBytes,
    required this.lastModifiedMs,
    this.durationMs,
    this.isSaved = false,
    this.isFromSavedFolder = false,
    this.source,
  });

  final String id;
  final String uri;
  final String name;
  final String mimeType;
  final bool isVideo;
  final int sizeBytes;
  final int lastModifiedMs;
  final int? durationMs;
  final bool isSaved;
  final bool isFromSavedFolder;
  final StatusSource? source;

  StatusItem copyWith({
    bool? isSaved,
    int? durationMs,
  }) {
    return StatusItem(
      id: id,
      uri: uri,
      name: name,
      mimeType: mimeType,
      isVideo: isVideo,
      sizeBytes: sizeBytes,
      lastModifiedMs: lastModifiedMs,
      durationMs: durationMs ?? this.durationMs,
      isSaved: isSaved ?? this.isSaved,
      isFromSavedFolder: isFromSavedFolder,
      source: source,
    );
  }

  factory StatusItem.fromMap(
    Map<dynamic, dynamic> map, {
    StatusSource? source,
  }) {
    return StatusItem(
      id: map['id'] as String,
      uri: map['uri'] as String,
      name: map['name'] as String,
      mimeType: map['mimeType'] as String,
      isVideo: map['isVideo'] as bool? ?? false,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      lastModifiedMs: (map['lastModifiedMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt(),
      isSaved: map['isSaved'] as bool? ?? false,
      isFromSavedFolder: map['isFromSavedFolder'] as bool? ?? false,
      source: source,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is StatusItem && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
