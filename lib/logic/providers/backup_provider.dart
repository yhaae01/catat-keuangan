import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../core/constants/hive_constants.dart';
import '../../data/models/backup_payload.dart';
import '../../data/services/backup_service.dart';
import '../../data/services/backup_store.dart';
import '../../theme_provider.dart';
import 'auth_provider.dart';
import 'category_provider.dart';
import 'transaction_provider.dart';

enum AutoRestoreStatus { noUser, noBackup, restored, needsConfirmation, failed }

/// Mengatur backup manual/otomatis, ekspor/impor file, dan restore data akun.
class BackupProvider extends ChangeNotifier {
  static const Duration _autoBackupDelay = Duration(seconds: 2);

  final BackupService _backupService;
  final AuthProvider _authProvider;
  final TransactionProvider _transactionProvider;
  final CategoryProvider _categoryProvider;
  final ThemeProvider _themeProvider;

  Timer? _autoBackupTimer;
  bool _disposed = false;
  bool _suppressAutoBackup = false;
  bool _startupAutoRestoreChecked = false;

  BackupMetadata? _lastBackup;
  String? _lastExportPath;
  String? _lastExportFileName;
  bool _isBackingUp = false;
  bool _isRestoring = false;
  String? _message;
  bool _messageIsError = false;
  bool _autoBackupEnabled = true;
  bool _autoRestoreOnLogin = true;

  BackupProvider(
    this._authProvider,
    this._transactionProvider,
    this._categoryProvider,
    this._themeProvider, {
    BackupService? backupService,
  }) : _backupService = backupService ?? BackupService() {
    _loadSettings();

    _authProvider.addListener(_handleAuthChanged);
    _transactionProvider.addListener(_handleDataChanged);
    _categoryProvider.addListener(_handleDataChanged);
    _themeProvider.addListener(_handleDataChanged);

    refreshMetadata();
  }

  BackupMetadata? get lastBackup => _lastBackup;
  DateTime? get lastBackupAt => _lastBackup?.lastBackupAt;
  bool get hasBackup => _lastBackup != null;
  String? get lastExportPath => _lastExportPath;
  String? get lastExportFileName => _lastExportFileName;
  bool get isBackingUp => _isBackingUp;
  bool get isRestoring => _isRestoring;
  bool get isBusy => _isBackingUp || _isRestoring;
  String? get message => _message;
  bool get messageIsError => _messageIsError;
  bool get autoBackupEnabled => _autoBackupEnabled;
  bool get autoRestoreOnLogin => _autoRestoreOnLogin;
  BackupSyncStatus get syncStatus => _backupService.syncStatus;
  bool get isCloudActive => syncStatus.isCloudActive;
  String? get cloudError => syncStatus.cloudError;

  /// Memuat ulang metadata backup untuk akun yang sedang login.
  Future<void> refreshMetadata() async {
    final user = _authProvider.currentUser;
    if (user == null) {
      _lastBackup = null;
      _safeNotify();
      return;
    }

    try {
      final metadata = await _backupService.metadata(user.id);
      if (_disposed) return;
      if (_authProvider.currentUser?.id != user.id) return;

      _lastBackup = metadata;
      _safeNotify();
    } catch (_) {
      // Metadata gagal dibaca bukan kondisi fatal; backup manual tetap tersedia.
    }
  }

  /// Backup Data: membuat snapshot akun (jika login) sekaligus file JSON.
  Future<bool> backupNow() async {
    if (_isBackingUp) return false;

    _isBackingUp = true;
    _safeNotify();

    try {
      final user = _authProvider.currentUser;
      final result = await _backupService.exportToFile(userId: user?.id);

      _lastExportPath = result.path;
      _lastExportFileName = result.fileName;

      if (user != null) {
        _lastBackup = result.metadata ?? await _backupService.metadata(user.id);
      } else {
        _lastBackup = null;
      }

      final destination = user == null
          ? 'File backup berhasil dibuat'
          : 'Backup akun dan file JSON berhasil dibuat';
      final message =
          '$destination: ${result.fileName} '
          '(${result.transactionCount} transaksi, '
          '${result.categoryCount} kategori).';
      _setMessage(
        _withCloudWarning(message),
        isError: syncStatus.hasCloudIssue,
      );
      return true;
    } on BackupException catch (error) {
      _setMessage(error.message, isError: true);
      return false;
    } catch (_) {
      _setMessage('Backup gagal. Coba lagi.', isError: true);
      return false;
    } finally {
      _isBackingUp = false;
      _safeNotify();
    }
  }

  /// Restore manual dari snapshot akun. [replaceLocal] menimpa data lokal.
  Future<RestoreResult?> restoreNow({bool replaceLocal = false}) async {
    if (_isRestoring) return null;

    final user = _authProvider.currentUser;
    if (user == null) {
      _setMessage(
        'Silakan masuk ke akun sebelum restore snapshot.',
        isError: true,
      );
      return null;
    }

    _isRestoring = true;
    _suppressAutoBackup = true;
    _autoBackupTimer?.cancel();
    _safeNotify();

    try {
      final result = await _backupService.restore(
        userId: user.id,
        replaceLocal: replaceLocal,
      );

      _refreshLocalState();
      _loadSettings();
      await refreshMetadata();
      _setMessage(_withCloudWarning(result.summary), isError: false);
      return result;
    } on BackupException catch (error) {
      _setMessage(error.message, isError: true);
      return null;
    } catch (_) {
      _setMessage(
        'Restore gagal. Periksa data backup lalu coba lagi.',
        isError: true,
      );
      return null;
    } finally {
      _isRestoring = false;
      _suppressAutoBackup = false;
      _autoBackupTimer?.cancel();
      _safeNotify();
    }
  }

  /// Import file JSON pilihan pengguna ke Hive.
  Future<RestoreResult?> importFromFile({
    required List<int> bytes,
    required String fileName,
    bool replaceLocal = false,
  }) async {
    if (_isRestoring) return null;

    _isRestoring = true;
    _suppressAutoBackup = true;
    _autoBackupTimer?.cancel();
    _safeNotify();

    try {
      final payload = await _backupService.readPayloadFromBytes(
        bytes,
        sourceName: fileName,
      );
      final currentUserId = _authProvider.currentUser?.id;
      final result = await _backupService.restoreFromPayload(
        payload,
        replaceLocal: replaceLocal,
        currentUserId: currentUserId,
      );

      _refreshLocalState();
      _loadSettings();
      if (currentUserId != null) {
        await refreshMetadata();
      }

      _setMessage(
        'Import "$fileName" berhasil. ${result.summary}',
        isError: false,
      );
      return result;
    } on BackupException catch (error) {
      _setMessage(error.message, isError: true);
      return null;
    } catch (_) {
      _setMessage(
        'Import file backup gagal. Pastikan file JSON valid lalu coba lagi.',
        isError: true,
      );
      return null;
    } finally {
      _isRestoring = false;
      _suppressAutoBackup = false;
      _autoBackupTimer?.cancel();
      _safeNotify();
    }
  }

  /// Dipanggil setelah login/register berhasil.
  ///
  /// Auto-restore berjalan bila lokal masih kosong, atau bila pengguna
  /// mengaktifkan "Auto-restore saat login". Bila nonaktif dan lokal sudah
  /// berisi data, UI akan meminta konfirmasi. Restore gabungan tidak menghapus
  /// data baru secara diam-diam.
  Future<AutoRestoreStatus> handleLogin() async {
    final user = _authProvider.currentUser;
    if (user == null) return AutoRestoreStatus.noUser;

    try {
      final metadata = await _backupService.metadata(user.id);
      if (metadata == null) {
        _lastBackup = null;
        _safeNotify();

        final sync = syncStatus;
        if (sync.isCloudActive && sync.hasCloudIssue) {
          _setMessage(
            'Backup cloud belum dapat diperiksa. ${sync.cloudError}',
            isError: true,
          );
          return AutoRestoreStatus.failed;
        }
        return AutoRestoreStatus.noBackup;
      }

      _lastBackup = metadata;
      _safeNotify();

      final shouldRestore = _isLocalEffectivelyEmpty() || _autoRestoreOnLogin;
      if (!shouldRestore) return AutoRestoreStatus.needsConfirmation;

      final result = await restoreNow(replaceLocal: false);
      return result == null
          ? AutoRestoreStatus.failed
          : AutoRestoreStatus.restored;
    } on BackupException catch (error) {
      _setMessage(error.message, isError: true);
      return AutoRestoreStatus.failed;
    } catch (_) {
      _setMessage('Gagal memeriksa backup akun. Coba lagi.', isError: true);
      return AutoRestoreStatus.failed;
    }
  }

  /// Auto-restore sekali saat aplikasi dibuka dengan sesi aktif dan Hive masih
  /// kosong. Hanya memulihkan snapshot akun, bukan file sembarang.
  Future<bool> tryAutoRestoreOnStartup() async {
    if (_startupAutoRestoreChecked) return false;
    _startupAutoRestoreChecked = true;

    if (!_autoRestoreOnLogin) return false;

    final user = _authProvider.currentUser;
    if (user == null || !_isLocalEffectivelyEmpty()) return false;

    try {
      final metadata = await _backupService.metadata(user.id);
      if (metadata == null) {
        _lastBackup = null;
        _safeNotify();
        return false;
      }

      _lastBackup = metadata;
      _safeNotify();
      final result = await restoreNow(replaceLocal: false);
      return result != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> setAutoBackupEnabled(bool value) async {
    _autoBackupEnabled = value;
    _safeNotify();
    await _writeSetting(SettingsKeys.autoBackupEnabled, value);
  }

  Future<void> setAutoRestoreOnLogin(bool value) async {
    _autoRestoreOnLogin = value;
    _safeNotify();
    await _writeSetting(SettingsKeys.autoRestoreOnLogin, value);
  }

  Future<bool> _performBackup({required bool showFeedback}) async {
    final user = _authProvider.currentUser;
    if (user == null) {
      if (showFeedback) {
        _setMessage('Silakan masuk ke akun sebelum backup.', isError: true);
      }
      return false;
    }

    if (_isBackingUp) return false;

    _isBackingUp = true;
    _safeNotify();

    try {
      final metadata = await _backupService.backup(user.id);
      if (_disposed) return true;

      _lastBackup = metadata;
      _setMessage(
        _withCloudWarning(
          'Backup otomatis berhasil: ${metadata.transactionCount} transaksi, '
          '${metadata.categoryCount} kategori tersimpan.',
        ),
        isError: syncStatus.hasCloudIssue,
      );
      return true;
    } on BackupException catch (error) {
      _setMessage(error.message, isError: true);
      return false;
    } catch (_) {
      _setMessage('Backup otomatis gagal. Coba lagi.', isError: true);
      return false;
    } finally {
      _isBackingUp = false;
      _safeNotify();
    }
  }

  void _handleAuthChanged() {
    _message = null;
    _messageIsError = false;
    _lastExportPath = null;
    _lastExportFileName = null;
    refreshMetadata();
  }

  void _handleDataChanged() {
    if (_suppressAutoBackup ||
        !_autoBackupEnabled ||
        !_authProvider.isLoggedIn ||
        _isRestoring ||
        _isBackingUp) {
      return;
    }

    _autoBackupTimer?.cancel();
    _autoBackupTimer = Timer(_autoBackupDelay, () {
      if (!_disposed) {
        _performBackup(showFeedback: false);
      }
    });
  }

  bool _isLocalEffectivelyEmpty() {
    // Fresh install hanya memiliki 14 kategori bawaan dan belum punya
    // transaksi. Kondisi ini memicu auto-restore gabungan tanpa konfirmasi;
    // auto-restore tidak pernah memakai mode Timpa.
    return _transactionProvider.transactions.isEmpty &&
        _categoryProvider.categories.length <= 14;
  }

  void _refreshLocalState() {
    _transactionProvider.loadTransactions();
    _categoryProvider.loadCategories();
    _themeProvider.reloadPreferences();
  }

  void _loadSettings() {
    _autoBackupEnabled = _readBoolSetting(
      SettingsKeys.autoBackupEnabled,
      defaultValue: true,
    );
    _autoRestoreOnLogin = _readBoolSetting(
      SettingsKeys.autoRestoreOnLogin,
      defaultValue: true,
    );
  }

  bool _readBoolSetting(String key, {required bool defaultValue}) {
    try {
      if (!Hive.isBoxOpen(HiveConstants.settingsBox)) return defaultValue;
      return Hive.box(HiveConstants.settingsBox)
              .get(key, defaultValue: defaultValue)
          as bool;
    } catch (_) {
      return defaultValue;
    }
  }

  Future<void> _writeSetting(String key, dynamic value) async {
    try {
      if (!Hive.isBoxOpen(HiveConstants.settingsBox)) return;
      await Hive.box(HiveConstants.settingsBox).put(key, value);
    } catch (_) {
      // Preferensi tetap aktif di sesi ini meskipun penulisan gagal.
    }
  }

  String _withCloudWarning(String message) {
    final error = syncStatus.cloudError;
    if (error == null || error.isEmpty) return message;
    return '$message Sinkron cloud tertunda: $error';
  }

  void _setMessage(String value, {required bool isError}) {
    _message = value;
    _messageIsError = isError;
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _autoBackupTimer?.cancel();
    _authProvider.removeListener(_handleAuthChanged);
    _transactionProvider.removeListener(_handleDataChanged);
    _categoryProvider.removeListener(_handleDataChanged);
    _themeProvider.removeListener(_handleDataChanged);
    super.dispose();
  }
}
