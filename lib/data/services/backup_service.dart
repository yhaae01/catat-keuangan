import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../../core/constants/hive_constants.dart';
import '../datasources/hive_service.dart';
import '../models/backup_payload.dart';
import '../models/transaction_type.dart';
import 'backup_store.dart';
import 'cloud_backup_store.dart';
import 'supabase_runtime.dart';

/// Ringkasan hasil restore/import untuk ditampilkan ke pengguna.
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

/// Hasil pembuatan file backup JSON.
class BackupFileResult {
  final String path;
  final String fileName;
  final BackupPayload payload;
  final BackupMetadata? metadata;
  final int sizeBytes;

  const BackupFileResult({
    required this.path,
    required this.fileName,
    required this.payload,
    required this.metadata,
    required this.sizeBytes,
  });

  int get transactionCount => payload.transactionCount;
  int get categoryCount => payload.categoryCount;
}

/// Membuat snapshot Hive, mengekspor/mengimpor file JSON, dan memulihkan data.
///
/// Duplikasi dicegah berdasarkan `id` unik transaksi/kategori. Kategori dengan
/// nama dan tipe yang sama juga tidak digandakan; transaksi yang merujuk ke
/// kategori hasil padanan akan diarahkan ke `id` kategori lokal tersebut.
class BackupService {
  static const int _maxImportBytes = 25 * 1024 * 1024;

  static const List<String> _allowedPreferenceKeys = [
    SettingsKeys.isDarkMode,
    SettingsKeys.themeColor,
    SettingsKeys.autoBackupEnabled,
    SettingsKeys.autoRestoreOnLogin,
  ];

  final HiveService _hiveService;
  final BackupStore _store;
  final Future<Directory> Function() _exportDirectoryProvider;

  BackupService({
    HiveService? hiveService,
    BackupStore? store,
    Future<Directory> Function()? exportDirectoryProvider,
  }) : _hiveService = hiveService ?? HiveService(),
       _store =
           store ??
           SyncedBackupStore(
             local: HiveBackupStore(hiveService: hiveService),
             cloud: SupabaseRuntime.isReady ? SupabaseBackupStore() : null,
           ),
       _exportDirectoryProvider =
           exportDirectoryProvider ?? getApplicationDocumentsDirectory;

  /// Status sinkronisasi cloud terakhir untuk UI.
  BackupSyncStatus get syncStatus {
    final store = _store;
    if (store is SyncedBackupStore) return store.status;
    return const BackupSyncStatus.localOnly();
  }

  Future<BackupMetadata?> metadata(String userId) {
    return _store.readMetadata(userId);
  }

  /// Membungkus data Hive ke payload JSON. [userId] null untuk export tamu.
  Future<BackupPayload> createPayload({String? userId}) async {
    try {
      final settingsBox = _hiveService.settingsBox;
      final preferences = <String, dynamic>{};

      for (final key in _allowedPreferenceKeys) {
        if (settingsBox.containsKey(key)) {
          preferences[key] = settingsBox.get(key);
        }
      }

      final normalizedUserId = userId?.trim();
      return BackupPayload(
        userId: normalizedUserId == null || normalizedUserId.isEmpty
            ? null
            : normalizedUserId,
        exportedAt: DateTime.now(),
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

  /// Menyimpan snapshot backup terbaru untuk `userId` tanpa membuat file.
  ///
  /// Dipakai oleh backup otomatis agar tidak membanjiri penyimpanan file.
  Future<BackupMetadata> backup(String userId) async {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      throw const BackupException('Silakan masuk ke akun sebelum backup.');
    }

    final payload = await createPayload(userId: normalizedUserId);
    await _store.writePayload(normalizedUserId, payload);

    final metadata = await _store.readMetadata(normalizedUserId);
    if (metadata == null) {
      throw const BackupException(
        'Backup tersimpan, tetapi informasi backup tidak dapat dibaca.',
      );
    }
    return metadata;
  }

  /// Membuat file JSON lokal dan sekaligus snapshot akun bila [userId] ada.
  Future<BackupFileResult> exportToFile({String? userId}) async {
    try {
      final normalizedUserId = userId?.trim();
      final hasUser = normalizedUserId != null && normalizedUserId.isNotEmpty;
      final payload = await createPayload(
        userId: hasUser ? normalizedUserId : null,
      );

      BackupMetadata? metadata;
      if (hasUser) {
        await _store.writePayload(normalizedUserId, payload);
        metadata = await _store.readMetadata(normalizedUserId);
      }

      final encoded = jsonEncode(payload.toJson());
      final directory = await _exportDirectoryProvider();
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      final fileName =
          'catat_keuangan_backup_${_fileTimestamp(payload.exportedAt)}.json';
      final file = File('${directory.path}${Platform.pathSeparator}$fileName');
      await file.writeAsString(encoded, flush: true);

      return BackupFileResult(
        path: file.path,
        fileName: fileName,
        payload: payload,
        metadata: metadata,
        sizeBytes: utf8.encode(encoded).length,
      );
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
        'Gagal membuat file backup. Periksa ruang penyimpanan lalu coba lagi.',
      );
    }
  }

  /// Membaca dan memvalidasi file backup JSON.
  Future<BackupPayload> readPayloadFromFile(File file) async {
    try {
      if (!await file.exists()) {
        throw const BackupException('File backup tidak ditemukan.');
      }

      final length = await file.length();
      if (length > _maxImportBytes) {
        throw const BackupException(
          'Ukuran file backup terlalu besar (maksimal 25 MB).',
        );
      }

      return decodePayload(await file.readAsString(), sourceName: file.path);
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
        'File backup tidak dapat dibaca. Pastikan file berisi JSON yang valid.',
      );
    }
  }

  /// Membaca payload dari byte hasil file picker.
  Future<BackupPayload> readPayloadFromBytes(
    List<int> bytes, {
    String? sourceName,
  }) async {
    if (bytes.isEmpty) {
      throw const BackupException('File backup kosong.');
    }
    if (bytes.length > _maxImportBytes) {
      throw const BackupException(
        'Ukuran file backup terlalu besar (maksimal 25 MB).',
      );
    }

    try {
      return decodePayload(utf8.decode(bytes), sourceName: sourceName);
    } on BackupException {
      rethrow;
    } on FormatException {
      throw const BackupException(
        'File backup bukan teks UTF-8/JSON yang valid.',
      );
    } catch (_) {
      throw const BackupException(
        'File backup tidak dapat dibaca. Pastikan formatnya benar.',
      );
    }
  }

  /// Validasi struktur JSON sebelum data apa pun ditulis ke Hive.
  BackupPayload decodePayload(String content, {String? sourceName}) {
    final label = sourceName == null ? 'File backup' : 'File "$sourceName"';

    if (content.trim().isEmpty) {
      throw BackupException('$label kosong.');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      throw BackupException('$label bukan JSON yang valid.');
    }

    if (decoded is! Map) {
      throw BackupException(
        '$label tidak memiliki struktur backup yang valid.',
      );
    }

    final map = Map<String, dynamic>.from(decoded);
    final version = map['version'];
    if (version is! num) {
      throw BackupException('$label tidak memiliki metadata versi backup.');
    }
    if (version.toInt() < 1 || version.toInt() > BackupPayload.schemaVersion) {
      throw BackupException(
        'Versi backup tidak didukung (v${version.toInt()}). '
        'Perbarui aplikasi lalu coba lagi.',
      );
    }
    if (map['transactions'] is! List || map['categories'] is! List) {
      throw BackupException(
        '$label tidak lengkap: daftar transaksi atau kategori tidak ditemukan.',
      );
    }
    if (map['preferences'] != null && map['preferences'] is! Map) {
      throw BackupException(
        '$label memiliki format preferensi yang tidak valid.',
      );
    }
    if (map['userId'] != null && map['userId'] is! String) {
      throw BackupException(
        '$label memiliki metadata userId yang tidak valid.',
      );
    }

    try {
      return BackupPayload.fromJson(map);
    } catch (_) {
      throw BackupException(
        '$label berisi data transaksi atau kategori yang tidak valid.',
      );
    }
  }

  /// Memulihkan snapshot akun yang tersimpan di Hive.
  Future<RestoreResult> restore({
    required String userId,
    bool replaceLocal = false,
  }) async {
    final normalizedUserId = userId.trim();
    if (normalizedUserId.isEmpty) {
      throw const BackupException('Silakan masuk ke akun sebelum restore.');
    }

    final payload = await _store.readPayload(normalizedUserId);
    if (payload == null) {
      final sync = syncStatus;
      if (sync.cloudSignedIn && sync.hasCloudIssue) {
        throw BackupException(sync.cloudError!);
      }
      throw const BackupException(
        'Belum ada backup untuk akun ini. Jalankan Backup Data terlebih dahulu.',
      );
    }

    return restoreFromPayload(
      payload,
      replaceLocal: replaceLocal,
      currentUserId: normalizedUserId,
    );
  }

  /// Memulihkan payload dari snapshot atau file JSON.
  ///
  /// Jika pengguna sedang login dan file backup milik akun lain, proses
  /// dihentikan sebelum ada data lokal yang berubah.
  Future<RestoreResult> restoreFromPayload(
    BackupPayload payload, {
    bool replaceLocal = false,
    String? currentUserId,
  }) async {
    if (payload.version > BackupPayload.schemaVersion) {
      throw const BackupException(
        'Versi file backup lebih baru daripada aplikasi ini.',
      );
    }

    final normalizedCurrentUserId = currentUserId?.trim();
    if (normalizedCurrentUserId != null &&
        normalizedCurrentUserId.isNotEmpty &&
        payload.userId != null &&
        payload.userId != normalizedCurrentUserId) {
      throw const BackupException(
        'File backup ini milik akun lain. Masuk dengan akun yang sesuai '
        'atau logout untuk memulihkannya sebagai data lokal.',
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

  String _fileTimestamp(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}${two(date.month)}${two(date.day)}_'
        '${two(date.hour)}${two(date.minute)}${two(date.second)}';
  }
}
