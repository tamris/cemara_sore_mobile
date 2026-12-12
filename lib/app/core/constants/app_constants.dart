class AppConstants {
  static const String appName = 'Cemara Sore POS';
  static const String appVersion = '1.0.0';
  static const String appBuild = '1';
  static const String appReleaseType = 'Stabil';

  static String get fullVersion => 'v$appVersion+$appBuild';
  static String get versionTag => 'v$appVersion ($appReleaseType)';
  static String get displayVersion => '$appName v$appVersion ($appReleaseType)';
}
