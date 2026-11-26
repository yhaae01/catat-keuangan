import '../../core/constants/hive_constants.dart';
import '../datasources/hive_service.dart';
import '../models/backup_payload.dart';
import '../models/transaction_type.dart';
import 'backup_store.dart';

/// Ringkasan hasil restore untuk ditampilkan ke pengguna.
class RestoreResult {
  final bool replaced;
  final int addedTransactions;
  final int skippedTransactions;
  final int addedCategories;
  final int skippedCategories;

  const RestoreResult({
    required this.replaced,
    required this.addedTransactions,
    required this.skippedTransactions,
    required this.addedCategories,
    required this.skippedCategories,
  });

  int get changedCount => addedTransactions + addedCategories;

  String get summary {
    if (!replaced && changedCount == 0) {
      return 'Data lokal sudah sama dengan backup. Tidak ada data baru.';
    }

    final parts = <String>[];
    if (addedTransactions > 0) {
      parts.add('$addedTransactions transaksi ditambahkan');
    }
    if (addedCategories > 0) {
      parts.add('$addedCategories kategori ditambahkan');
    }
    if (skippedTransactions > 0) {
      parts.add('$skippedTransactions transaksi duplikat dilewati');
    }
    if (skippedCategories > 0) {
      parts.add('$skippedCategories kategori duplikat dilewati');
    }

    final prefix = replaced ? 'Data lokal dipulihkan' : 'Restore berhasil';
    if (parts.isEmpty) return '$prefix.';
    return '$prefix: ${parts.join(', ')}.';
  }
}

/// Membuat snapshot dari Hive dan memulihkannya kembali dengan aman.
///
/// Duplikasi dicegah berdasarkan `id` unik transaksi/kategori. Kategori dengan
/// nama dan tipe yang sama juga tidak digandakan; transaksi yang merujuk ke
/// kategori hasil padanan akan diarahkan ke `id` kategori lokal tersebut.
class BackupService {
  static const List<String> _allowedPreferenceKeys = [
    SettingsKeys.isDarkMode,
    SettingsKeys.themeColor,
    SettingsKeys.autoBackupEnabled,
    SettingsKeys.autoRestoreOnLogin,
  ];

  final HiveService _hiveService;
  final BackupStore _store;

  BackupService({HiveService? hiveService, BackupStore? store})
    : _hiveService = hiveService ?? HiveService(),
      _store = store ?? HiveBackupStore(hiveService: hiveService);

  Future<BackupMetadata?> metadata(String userId) {
    return _store.readMetadata(userId);
  }

  /// Membungkus seluruh data Hive milik akun ke satu payload JSON.
  Future<BackupPayload> createPayload(String userId) async {
    try {
      final settingsBox = _hiveService.settingsBox;
      final preferences = <String, dynamic>{};

      for (final key in _allowedPreferenceKeys) {
        if (settingsBox.containsKey(key)) {
          preferences[key] = settingsBox.get(key);
        }
      }

      return BackupPayload(
        userId: userId,
        createdAt: DateTime.now(),
        transactions: _hiveService.transactionBox.values.toList(),
        categories: _hiveService.categoryBox.values.toList(),
        preferences: preferences,
      );
    } catch (_) {
      throw const BackupException(
        'Gagal membaca data lokal untuk backup. Coba lagi.',
      );
    }
  }

  /// Menyimpan backup terbaru untuk `userId`.
  Future<BackupMetadata> backup(String userId) async {
    if (userId.trim().isEmpty) {
      throw const BackupException('Silakan masuk ke akun sebelum backup.');
    }

    final payload = await createPayload(userId);
    await _store.writePayload(userId, payload);

    final metadata = await _store.readMetadata(userId);
    if (metadata == null) {
      throw const BackupException(
        'Backup tersimpan, tetapi informasi backup tidak dapat dibaca.',
      );
    }
    return metadata;
  }

  /// Memulihkan backup ke Hive.
  ///
  /// [replaceLocal] = false akan menggabungkan data dan mempertahankan data
  /// lokal yang tidak ada di backup. [replaceLocal] = true akan mengosongkan
  /// transaksi & kategori lokal lebih dulu, lalu memuat snapshot penuh.
  Future<RestoreResult> restore({
    required String userId,
    bool replaceLocal = false,
  }) async {
    if (userId.trim().isEmpty) {
      throw const BackupException('Silakan masuk ke akun sebelum restore.');
    }

    final payload = await _store.readPayload(userId);
    if (payload == null) {
      throw const BackupException(
        'Belum ada backup untuk akun ini. Jalankan Backup Sekarang terlebih dahulu.',
      );
    }

    final transactionBox = _hiveService.transactionBox;
    final categoryBox = _hiveService.categoryBox;

    if (replaceLocal) {
      await transactionBox.clear();
      await categoryBox.clear();
    }

    var addedCategories = 0;
    var skippedCategories = 0;
    var addedTransactions = 0;
    var skippedTransactions = 0;

    // 1. Pulihkan kategori, hindari duplikasi berdasarkan id lalu nama+tipe.
    final categoryIdRemap = <String, String>{};
    for (final remoteCategory in payload.categories) {
      if (categoryBox.containsKey(remoteCategory.id)) {
        skippedCategories++;
        continue;
      }

      final sameNameAndType = categoryBox.values
          .where(
            (local) =>
                local.type == remoteCategory.type &&
                _normalizeName(local.name) ==
                    _normalizeName(remoteCategory.name),
          )
          .toList();

      if (sameNameAndType.isNotEmpty) {
        categoryIdRemap[remoteCategory.id] = sameNameAndType.first.id;
        skippedCategories++;
        continue;
      }

      await categoryBox.put(remoteCategory.id, remoteCategory);
      addedCategories++;
    }

    // 2. Pulihkan transaksi tanpa menggandakan id yang sudah ada.
    for (final remoteTransaction in payload.transactions) {
      if (transactionBox.containsKey(remoteTransaction.id)) {
        skippedTransactions++;
        continue;
      }

      final mappedCategoryId =
          categoryIdRemap[remoteTransaction.categoryId] ??
          remoteTransaction.categoryId;

      final safeCategoryId = categoryBox.containsKey(mappedCategoryId)
          ? mappedCategoryId
          : _fallbackCategoryId(remoteTransaction.type) ?? mappedCategoryId;

      final transactionToSave = safeCategoryId == remoteTransaction.categoryId
          ? remoteTransaction
          : remoteTransaction.copyWith(categoryId: safeCategoryId);

      await transactionBox.put(transactionToSave.id, transactionToSave);
      addedTransactions++;
    }

    // 3. Pulihkan preferensi tema & pengaturan backup.
    await _applyPreferences(payload.preferences);

    return RestoreResult(
      replaced: replaceLocal,
      addedTransactions: addedTransactions,
      skippedTransactions: skippedTransactions,
      addedCategories: addedCategories,
      skippedCategories: skippedCategories,
    );
  }

  Future<void> _applyPreferences(Map<String, dynamic> preferences) async {
    final settingsBox = _hiveService.settingsBox;

    for (final entry in preferences.entries) {
      if (!_allowedPreferenceKeys.contains(entry.key)) continue;

      final value = entry.value;
      final isValid = switch (entry.key) {
        SettingsKeys.themeColor => value is String && value.isNotEmpty,
        _ => value is bool,
      };
      if (isValid) {
        await settingsBox.put(entry.key, value);
      }
    }
  }

  String? _fallbackCategoryId(TransactionType type) {
    try {
      for (final category in _hiveService.categoryBox.values) {
        if (category.type == type) return category.id;
      }
    } catch (_) {
      // Abaikan: transaksi tetap disimpan dengan categoryId aslinya.
    }
    return null;
  }

  String _normalizeName(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}
