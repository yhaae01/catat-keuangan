import 'package:flutter/material.dart';
import '../../core/constants/hive_constants.dart';
import '../../data/datasources/hive_service.dart';
import '../../data/models/auto_record_models.dart';
import '../../data/services/auto_record_coordinator.dart';

class AutoRecordProvider extends ChangeNotifier {
  final HiveService _hiveService;
  final AutoRecordCoordinator _coordinator;

  bool _notificationsEnabled = true;
  bool _receiptWatcherEnabled = true;
  List<String> _enabledPackages = [];
  bool _hasNotificationPermission = false;
  bool _hasMediaPermission = false;
  bool _isLoading = false;

  AutoRecordProvider({
    HiveService? hiveService,
    AutoRecordCoordinator? coordinator,
  })  : _hiveService = hiveService ?? HiveService(),
        _coordinator = coordinator ?? AutoRecordCoordinator() {
    _loadSettings();
    checkPermissions();
  }

  bool get notificationsEnabled => _notificationsEnabled;
  bool get receiptWatcherEnabled => _receiptWatcherEnabled;
  List<String> get enabledPackages => List.unmodifiable(_enabledPackages);
  bool get hasNotificationPermission => _hasNotificationPermission;
  bool get hasMediaPermission => _hasMediaPermission;
  bool get isLoading => _isLoading;
  List<AutoRecordLogEntry> get recentLogs => _coordinator.recentLogs;

  void _loadSettings() {
    try {
      final box = _hiveService.settingsBox;
      _notificationsEnabled = box.get(
        SettingsKeys.autoRecordNotificationsEnabled,
        defaultValue: true,
      ) as bool;
      _receiptWatcherEnabled = box.get(
        SettingsKeys.autoRecordReceiptWatcherEnabled,
        defaultValue: true,
      ) as bool;

      final rawPkgs = box.get(SettingsKeys.autoRecordEnabledPackages);
      if (rawPkgs is List) {
        _enabledPackages = rawPkgs.map((e) => e.toString()).toList();
      } else {
        _enabledPackages = SupportedBankEWallet.getAllPackageNames();
      }
    } catch (_) {
      _notificationsEnabled = true;
      _receiptWatcherEnabled = true;
      _enabledPackages = SupportedBankEWallet.getAllPackageNames();
    }
  }

  /// Memeriksa status izin sistem
  Future<void> checkPermissions() async {
    _hasNotificationPermission =
        await _coordinator.notificationService.isPermissionGranted();
    _hasMediaPermission =
        await _coordinator.mediaWatcherService.hasPermission();
    notifyListeners();
  }

  /// Meminta izin notifikasi listener
  Future<void> requestNotificationPermission() async {
    await _coordinator.notificationService.requestPermission();
    await checkPermissions();
  }

  /// Meminta izin akses galeri / media
  Future<void> requestMediaPermission() async {
    await _coordinator.mediaWatcherService.requestPermission();
    await checkPermissions();
  }

  /// Mengubah status toggle fitur notifikasi
  Future<void> setNotificationsEnabled(bool value) async {
    _notificationsEnabled = value;
    final box = _hiveService.settingsBox;
    await box.put(SettingsKeys.autoRecordNotificationsEnabled, value);

    if (value) {
      _coordinator.notificationService.startListening(
        onDetected: _coordinator.handleDetectedTransaction,
      );
    } else {
      _coordinator.notificationService.stopListening();
    }

    notifyListeners();
  }

  /// Mengubah status toggle fitur screenshot watcher
  Future<void> setReceiptWatcherEnabled(bool value) async {
    _receiptWatcherEnabled = value;
    final box = _hiveService.settingsBox;
    await box.put(SettingsKeys.autoRecordReceiptWatcherEnabled, value);

    if (value) {
      await _coordinator.mediaWatcherService.startWatching(
        onDetected: _coordinator.handleDetectedTransaction,
      );
    } else {
      await _coordinator.mediaWatcherService.stopWatching();
    }

    notifyListeners();
  }

  /// Memeriksa apakah suatu bank/e-wallet aktif
  bool isBankEnabled(SupportedBankEWallet bank) {
    return bank.packageNames.any((pkg) => _enabledPackages.contains(pkg));
  }

  /// Mengaktifkan atau menonaktifkan bank/e-wallet tertentu
  Future<void> toggleBank(SupportedBankEWallet bank, bool enabled) async {
    if (enabled) {
      for (final pkg in bank.packageNames) {
        if (!_enabledPackages.contains(pkg)) {
          _enabledPackages.add(pkg);
        }
      }
    } else {
      _enabledPackages.removeWhere((pkg) => bank.packageNames.contains(pkg));
    }

    final box = _hiveService.settingsBox;
    await box.put(SettingsKeys.autoRecordEnabledPackages, _enabledPackages);
    notifyListeners();
  }

  /// Mengaktifkan semua bank & e-wallet
  Future<void> enableAllBanks() async {
    _enabledPackages = SupportedBankEWallet.getAllPackageNames();
    final box = _hiveService.settingsBox;
    await box.put(SettingsKeys.autoRecordEnabledPackages, _enabledPackages);
    notifyListeners();
  }

  /// Menonaktifkan semua bank & e-wallet
  Future<void> disableAllBanks() async {
    _enabledPackages.clear();
    final box = _hiveService.settingsBox;
    await box.put(SettingsKeys.autoRecordEnabledPackages, _enabledPackages);
    notifyListeners();
  }

  /// Membatalkan (Undo) transaksi dari log
  Future<bool> undoLogTransaction(String transactionId) async {
    _isLoading = true;
    notifyListeners();

    final result = await _coordinator.undoTransaction(transactionId);

    _isLoading = false;
    notifyListeners();
    return result;
  }
}
