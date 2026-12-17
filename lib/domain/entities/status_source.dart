import '../../core/constants/storage_constants.dart';

enum StatusSource {
  whatsapp(
    label: 'WhatsApp',
    shortLabel: 'WhatsApp',
    relativePath: StorageConstants.whatsappRelativePath,
    prefKey: StorageConstants.prefWaTreeUri,
  ),
  whatsappBusiness(
    label: 'WhatsApp Business',
    shortLabel: 'Business',
    relativePath: StorageConstants.whatsappBusinessRelativePath,
    prefKey: StorageConstants.prefWabTreeUri,
  );

  const StatusSource({
    required this.label,
    required this.shortLabel,
    required this.relativePath,
    required this.prefKey,
  });

  final String label;
  final String shortLabel;
  final String relativePath;
  final String prefKey;
}
