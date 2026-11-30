class HiveConstants {
  // Box names
  static const String categoriesBox = 'categories_box';
  static const String transactionsBox = 'transactions_box';
  static const String settingsBox = 'settings_box';
  static const String authBox = 'auth_box';
  static const String backupsBox = 'backups_box';

  // Hive Type IDs
  static const int transactionTypeTypeId = 0;
  static const int categoryTypeId = 1;
  static const int transactionTypeId = 2;
}

/// Key yang dipakai bersama oleh ThemeProvider, AuthService, dan BackupService
/// di dalam `settings_box`.
class SettingsKeys {
  static const String isDarkMode = 'is_dark_mode';
  static const String themeColor = 'theme_color';
  static const String autoBackupEnabled = 'auto_backup_enabled';
  static const String autoRestoreOnLogin = 'auto_restore_on_login';

  // Auto-Record Keys
  static const String autoRecordNotificationsEnabled = 'auto_record_notifications_enabled';
  static const String autoRecordReceiptWatcherEnabled = 'auto_record_receipt_watcher_enabled';
  static const String autoRecordEnabledPackages = 'auto_record_enabled_packages';
  static const String autoRecordDedupEntries = 'auto_record_dedup_entries';
  static const String autoRecordRecentLogs = 'auto_record_recent_logs';
}
