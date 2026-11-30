import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:notification_listener_service/notification_event.dart';
import 'package:notification_listener_service/notification_listener_service.dart';
import '../../core/constants/hive_constants.dart';
import '../../core/utils/auto_transaction_parser.dart';
import '../datasources/hive_service.dart';
import '../models/auto_record_models.dart';

typedef OnAutoTransactionDetected = Future<void> Function(AutoParsedTransaction parsedTx);

class NotificationTransactionService {
  final HiveService _hiveService;
  StreamSubscription<ServiceNotificationEvent>? _subscription;
  OnAutoTransactionDetected? _onTransactionDetected;
  bool _isListening = false;

  NotificationTransactionService({
    HiveService? hiveService,
  }) : _hiveService = hiveService ?? HiveService();

  bool get isListening => _isListening;

  /// Cek apakah izin Android Notification Listener sudah diberikan oleh pengguna
  Future<bool> isPermissionGranted() async {
    try {
      return await NotificationListenerService.isPermissionGranted();
    } catch (_) {
      return false;
    }
  }

  /// Membuka layar pengaturan Android agar pengguna mengaktifkan akses notifikasi
  Future<bool> requestPermission() async {
    try {
      return await NotificationListenerService.requestPermission();
    } catch (_) {
      return false;
    }
  }

  /// Cek apakah fitur catat otomatis dari notifikasi aktif di pengaturan
  bool isFeatureEnabled() {
    try {
      final box = _hiveService.settingsBox;
      return box.get(
        SettingsKeys.autoRecordNotificationsEnabled,
        defaultValue: true,
      ) as bool;
    } catch (_) {
      return true;
    }
  }

  /// Ambil daftar package name yang diizinkan oleh pengguna
  List<String> getEnabledPackageNames() {
    try {
      final box = _hiveService.settingsBox;
      final raw = box.get(SettingsKeys.autoRecordEnabledPackages);
      if (raw is List) {
        return raw.map((e) => e.toString()).toList();
      }
    } catch (_) {
      // Fallback
    }
    // Default: semua bank & e-wallet didukung
    return SupportedBankEWallet.getAllPackageNames();
  }

  /// Mulai mendengarkan stream notifikasi masuk
  void startListening({required OnAutoTransactionDetected onDetected}) {
    if (_isListening) return;

    _onTransactionDetected = onDetected;

    try {
      _subscription = NotificationListenerService.notificationsStream.listen(
        _handleNotificationEvent,
        onError: (err) {
          debugPrint('NotificationListenerService stream error: $err');
        },
      );
      _isListening = true;
    } catch (e) {
      debugPrint('Failed to start NotificationListenerService: $e');
    }
  }

  /// Menangani event notifikasi yang masuk
  Future<void> _handleNotificationEvent(ServiceNotificationEvent event) async {
    // Abaikan event saat notifikasi dihapus/dismissed
    if (event.hasRemoved == true) return;

    // Periksa apakah fitur aktif
    if (!isFeatureEnabled()) return;

    final packageName = event.packageName;
    if (packageName.isEmpty) return;

    // Filter package name terhadap checklist pengguna
    final enabledPackages = getEnabledPackageNames();
    final isAllowedPackage = enabledPackages.any(
      (pkg) => pkg.toLowerCase() == packageName.toLowerCase(),
    );

    if (!isAllowedPackage) {
      return;
    }

    // Parse notifikasi
    final parsed = AutoTransactionParser.parseNotification(
      packageName: packageName,
      title: event.title,
      content: event.content,
      timestamp: DateTime.now(),
    );

    if (parsed != null && _onTransactionDetected != null) {
      await _onTransactionDetected!(parsed);
    }
  }

  /// Memproses notifikasi secara manual / simulasi untuk testing
  Future<AutoParsedTransaction?> processManualNotification({
    required String packageName,
    required String title,
    required String content,
    DateTime? timestamp,
  }) async {
    final parsed = AutoTransactionParser.parseNotification(
      packageName: packageName,
      title: title,
      content: content,
      timestamp: timestamp,
    );

    if (parsed != null && _onTransactionDetected != null) {
      await _onTransactionDetected!(parsed);
    }
    return parsed;
  }

  /// Berhenti mendengarkan notifikasi
  void stopListening() {
    _subscription?.cancel();
    _subscription = null;
    _isListening = false;
  }

  void dispose() {
    stopListening();
  }
}
