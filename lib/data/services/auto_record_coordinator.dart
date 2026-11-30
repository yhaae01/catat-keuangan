import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../core/constants/hive_constants.dart';
import '../../logic/providers/backup_provider.dart';
import '../../logic/providers/category_provider.dart';
import '../../logic/providers/transaction_provider.dart';
import '../datasources/hive_service.dart';
import '../models/auto_record_models.dart';
import '../models/category_model.dart';
import '../models/transaction_model.dart';
import '../models/transaction_type.dart';
import 'auto_record_notification_service.dart';
import 'notification_transaction_service.dart';
import 'receipt_media_watcher_service.dart';
import 'transaction_deduplication_service.dart';

class AutoRecordLogEntry {
  final String transactionId;
  final String title;
  final double amount;
  final TransactionType type;
  final String sourceApp;
  final AutoRecordedSource sourceType;
  final DateTime recordedAt;

  const AutoRecordLogEntry({
    required this.transactionId,
    required this.title,
    required this.amount,
    required this.type,
    required this.sourceApp,
    required this.sourceType,
    required this.recordedAt,
  });

  Map<String, dynamic> toMap() => {
    'transactionId': transactionId,
    'title': title,
    'amount': amount,
    'type': type.name,
    'sourceApp': sourceApp,
    'sourceType': sourceType.name,
    'recordedAt': recordedAt.toIso8601String(),
  };

  factory AutoRecordLogEntry.fromMap(Map<dynamic, dynamic> map) {
    return AutoRecordLogEntry(
      transactionId: (map['transactionId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      type: TransactionType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => TransactionType.expense,
      ),
      sourceApp: (map['sourceApp'] as String?) ?? 'E-Wallet',
      sourceType: AutoRecordedSource.values.firstWhere(
        (e) => e.name == map['sourceType'],
        orElse: () => AutoRecordedSource.notification,
      ),
      recordedAt: map['recordedAt'] != null
          ? DateTime.tryParse(map['recordedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class AutoRecordCoordinator {
  static final AutoRecordCoordinator _instance = AutoRecordCoordinator._internal();
  factory AutoRecordCoordinator() => _instance;
  AutoRecordCoordinator._internal();

  final HiveService _hiveService = HiveService();
  final TransactionDeduplicationService _dedupService = TransactionDeduplicationService();
  final NotificationTransactionService _notificationService = NotificationTransactionService();
  final ReceiptMediaWatcherService _mediaWatcherService = ReceiptMediaWatcherService();
  final AutoRecordNotificationService _notificationHelper = AutoRecordNotificationService();
  final Uuid _uuid = const Uuid();

  TransactionProvider? _transactionProvider;
  CategoryProvider? _categoryProvider;
  BackupProvider? _backupProvider;

  bool _isInitialized = false;
  final List<AutoRecordLogEntry> _recentLogs = [];

  NotificationTransactionService get notificationService => _notificationService;
  ReceiptMediaWatcherService get mediaWatcherService => _mediaWatcherService;
  TransactionDeduplicationService get dedupService => _dedupService;
  AutoRecordNotificationService get notificationHelper => _notificationHelper;
  List<AutoRecordLogEntry> get recentLogs => List.unmodifiable(_recentLogs);

  /// Menghubungkan provider utama aplikasi ke coordinator
  void attachProviders({
    TransactionProvider? transactionProvider,
    CategoryProvider? categoryProvider,
    BackupProvider? backupProvider,
  }) {
    if (transactionProvider != null) _transactionProvider = transactionProvider;
    if (categoryProvider != null) _categoryProvider = categoryProvider;
    if (backupProvider != null) _backupProvider = backupProvider;
  }

  /// Inisialisasi seluruh sistem pencatatan otomatis
  Future<void> initialize({
    TransactionProvider? transactionProvider,
    CategoryProvider? categoryProvider,
    BackupProvider? backupProvider,
  }) async {
    if (_isInitialized) return;

    attachProviders(
      transactionProvider: transactionProvider,
      categoryProvider: categoryProvider,
      backupProvider: backupProvider,
    );

    _loadRecentLogs();

    // Inisialisasi local notification plugin
    await _notificationHelper.initialize(
      onNotificationClick: (txId) {
        // Klik notifikasi membawa ke transaksi terkait jika diperlukan
      },
    );

    // Jalankan listener notifikasi jika diaktifkan
    if (_notificationService.isFeatureEnabled()) {
      _notificationService.startListening(
        onDetected: handleDetectedTransaction,
      );
    }

    // Jalankan watcher struk jika diaktifkan
    if (_mediaWatcherService.isFeatureEnabled()) {
      _mediaWatcherService.startWatching(
        onDetected: handleDetectedTransaction,
      );
    }

    _isInitialized = true;
  }

  void _loadRecentLogs() {
    try {
      final box = _hiveService.settingsBox;
      final raw = box.get(SettingsKeys.autoRecordRecentLogs);
      if (raw is List) {
        _recentLogs.clear();
        for (final item in raw) {
          if (item is Map) {
            _recentLogs.add(AutoRecordLogEntry.fromMap(item));
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _persistRecentLogs() async {
    try {
      final box = _hiveService.settingsBox;
      final data = _recentLogs.take(50).map((e) => e.toMap()).toList();
      await box.put(SettingsKeys.autoRecordRecentLogs, data);
    } catch (_) {}
  }

  /// Menangani transaksi baru yang berhasil dideteksi dari Notifikasi atau Screenshot OCR
  Future<TransactionModel?> handleDetectedTransaction(
    AutoParsedTransaction parsedTx,
  ) async {
    // 1. Periksa deduplikasi (mencegah double record dari notif + screenshot bersamaan)
    if (_dedupService.isDuplicate(parsedTx)) {
      debugPrint(
        'AutoRecordCoordinator: Skipped duplicate transaction: '
        '${parsedTx.amount} ${parsedTx.title}',
      );
      return null;
    }

    // 2. Tentukan kategori yang cocok di Hive
    final categoryId = await _resolveCategoryId(
      categoryName: parsedTx.categoryName,
      type: parsedTx.type,
    );

    // 3. Buat dan simpan TransactionModel ke Hive
    final txId = _uuid.v4();
    final transaction = TransactionModel(
      id: txId,
      title: parsedTx.title,
      amount: parsedTx.amount,
      date: parsedTx.date,
      type: parsedTx.type,
      categoryId: categoryId,
      items: const [],
      discount: 0,
    );

    try {
      final txBox = _hiveService.transactionBox;
      await txBox.put(txId, transaction);

      // Tandai di sistem deduplikasi
      await _dedupService.markAsRecorded(parsedTx);

      // Catat ke log riwayat deteksi
      final logEntry = AutoRecordLogEntry(
        transactionId: txId,
        title: parsedTx.title,
        amount: parsedTx.amount,
        type: parsedTx.type,
        sourceApp: parsedTx.sourceApp,
        sourceType: parsedTx.sourceType,
        recordedAt: DateTime.now(),
      );
      _recentLogs.insert(0, logEntry);
      await _persistRecentLogs();

      // Perbarui UI TransactionProvider jika aktif
      _transactionProvider?.loadTransactions();

      // Memicu auto backup cloud Supabase jika ada sesi login aktif
      _triggerCloudSyncIfActive();

      // Tampilkan notifikasi lokal dan banner konfirmasi in-app
      await _notificationHelper.showAutoRecordedNotification(
        transaction: transaction,
        parsedInfo: parsedTx,
      );

      return transaction;
    } catch (e) {
      debugPrint('AutoRecordCoordinator: Error saving auto transaction: $e');
      return null;
    }
  }

  /// Membatalkan/Undo transaksi yang tercatat otomatis
  Future<bool> undoTransaction(String transactionId) async {
    try {
      final txBox = _hiveService.transactionBox;
      final existingTx = txBox.get(transactionId);
      if (existingTx != null) {
        await txBox.delete(transactionId);

        // Hapus dari dedup
        final parsedDummy = AutoParsedTransaction(
          rawText: existingTx.title,
          sourceType: AutoRecordedSource.notification,
          sourceApp: 'Undo',
          amount: existingTx.amount,
          type: existingTx.type,
          title: existingTx.title,
          categoryName: '',
          date: existingTx.date,
        );
        await _dedupService.unmark(parsedDummy);

        // Hapus dari log
        _recentLogs.removeWhere((log) => log.transactionId == transactionId);
        await _persistRecentLogs();

        // Refresh UI
        _transactionProvider?.loadTransactions();

        // Sync ulang ke Supabase
        _triggerCloudSyncIfActive();

        return true;
      }
      return false;
    } catch (e) {
      debugPrint('AutoRecordCoordinator: Error undoing transaction: $e');
      return false;
    }
  }

  /// Mencari categoryId yang cocok dari Hive atau default fallback
  Future<String> _resolveCategoryId({
    required String categoryName,
    required TransactionType type,
  }) async {
    try {
      final catBox = _hiveService.categoryBox;
      final categories = catBox.values.toList();

      // Cari berdasarkan nama persis
      for (final cat in categories) {
        if (cat.name.toLowerCase() == categoryName.toLowerCase() && cat.type == type) {
          return cat.id;
        }
      }

      // Cari berdasarkan tipe
      final fallbackCats = categories.where((c) => c.type == type).toList();
      if (fallbackCats.isNotEmpty) {
        return fallbackCats.first.id;
      }

      // Jika belum ada sama sekali, buat kategori baru
      final newId = _uuid.v4();
      final newCategory = CategoryModel(
        id: newId,
        name: categoryName.isNotEmpty ? categoryName : (type == TransactionType.expense ? 'Lainnya (Pengeluaran)' : 'Lainnya (Pemasukan)'),
        icon: type == TransactionType.expense ? 'receipt_long' : 'savings',
        type: type,
      );
      await catBox.put(newId, newCategory);
      _categoryProvider?.loadCategories();
      return newId;
    } catch (_) {
      return _uuid.v4();
    }
  }

  /// Memicu auto backup cloud Supabase
  void _triggerCloudSyncIfActive() {
    try {
      if (_backupProvider != null && _backupProvider!.isCloudActive) {
        _backupProvider!.backupNow();
      }
    } catch (e) {
      debugPrint('AutoRecordCoordinator: Auto backup cloud sync skipped/failed: $e');
    }
  }
}
