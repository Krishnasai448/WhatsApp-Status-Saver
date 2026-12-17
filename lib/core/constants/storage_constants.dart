class StorageConstants {
  StorageConstants._();

  static const String safChannelName = 'com.statusvault.app/saf_mediastore';

  // Relative paths for Android 11-16 EXTRA_INITIAL_URI pre-navigation
  static const String whatsappRelativePath =
      'Android/media/com.whatsapp/WhatsApp/Media/.Statuses';
  static const String whatsappBusinessRelativePath =
      'Android/media/com.whatsapp.w4b/WhatsApp Business/Media/.Statuses';

  // SharedPreferences keys
  static const String prefWaTreeUri = 'saf_uri_whatsapp';
  static const String prefWabTreeUri = 'saf_uri_whatsapp_business';
  static const String prefThemeMode = 'app_theme_mode';
}
