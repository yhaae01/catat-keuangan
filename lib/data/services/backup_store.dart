import 'dart:convert';

import 'package:hive/hive.dart';

import '../datasources/hive_service.dart';
import '../models/backup_payload.dart';

/// Error backup/restore dengan pesan yang siap ditampilkan ke pengguna.
class BackupException implements Exception {
  final String message;

  const BackupException(this.message);

  @override
  String toString() => message;
}

/// Status sinkronisasi cloud untuk ditampilkan ke pengguna.
class BackupSyncStatus {
  final bool cloudConfigured;
  final bool cloudReady;
  final bool cloudSignedIn;
  final DateTime? lastCloudSyncAt;
  final String? cloudError;

  const BackupSyncStatus({
    required this.cloudConfigured,
    required this.cloudReady,
    required this.cloudSignedIn,
    this.lastCloudSyncAt,
    this.cloudError,
  });

  const BackupSyncStatus.localOnly()
    : cloudConfigured = false,
      cloudReady = false,
      cloudSignedIn = false,
      lastCloudSyncAt = null,
      cloudError = null;

  bool get isCloudActive => cloudConfigured && cloudReady && cloudSignedIn;
  bool get hasCloudIssue => cloudError != null && cloudError!.isNotEmpty;
}

/// Kontrak penyimpanan backup per akun.
///
/// Implementasi default memakai Hive lokal. Untuk backup cloud, cukup buat
/// implementasi baru (mis. Supabase/Firebase) lalu suntikkan ke `BackupService`.
abstract class BackupStore {
  Future<BackupMetadata?> readMetadata(String userId);

  Future<BackupPayload?> readPayload(String userId);

  Future<void> writePayload(String userId, BackupPayload payload);

  Future<void> delete(String userId);
}

/// Menyimpan snapshot JSON terstruktur di `backups_box`, dikelompokkan
/// berdasarkan `userId` yang sedang login.
class HiveBackupStore implements BackupStore {
  final HiveService _hiveService;

  HiveBackupStore({HiveService? hiveService})
    : _hiveService = hiveService ?? HiveService();

  Box<dynamic> get _box {
    try {
      return _hiveService.backupsBox;
    } catch (_) {
      throw const BackupException(
        'Penyimpanan backup belum siap. Silakan buka ulang aplikasi.',
      );
    }
  }

  String _payloadKey(String userId) => 'payload_$userId';
  String _metadataKey(String userId) => 'metadata_$userId';

  @override
  Future<BackupMetadata?> readMetadata(String userId) async {
    try {
      final raw = _box.get(_metadataKey(userId));
      if (raw is! Map) return null;
      return BackupMetadata.fromMap(Map<String, dynamic>.from(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<BackupPayload?> readPayload(String userId) async {
    final raw = _box.get(_payloadKey(userId));
    if (raw == null) return null;

    if (raw is! String) {
      throw const BackupException(
        'Format backup tidak dikenali. Silakan buat backup baru.',
      );
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        throw const FormatException('Payload backup bukan objek JSON.');
      }

      final payload = BackupPayload.fromJson(
        Map<String, dynamic>.from(decoded),
      );
      if (payload.userId == null || payload.userId != userId) {
        throw const BackupException(
          'Backup ini milik akun lain dan tidak dapat dipulihkan.',
        );
      }
      return payload;
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException(
        'Data backup rusak atau tidak lengkap. Silakan buat backup baru.',
      );
    }
  }

  @override
  Future<void> writePayload(String userId, BackupPayload payload) async {
    try {
      final encoded = jsonEncode(payload.toJson());
      final metadata = BackupMetadata(
        userId: userId,
        lastBackupAt: payload.exportedAt,
        transactionCount: payload.transactionCount,
        categoryCount: payload.categoryCount,
        sizeBytes: utf8.encode(encoded).length,
      );

      final box = _box;
      await box.put(_payloadKey(userId), encoded);
      await box.put(_metadataKey(userId), metadata.toMap());
    } catch (_) {
      throw const BackupException(
        'Backup gagal disimpan. Periksa ruang penyimpanan lalu coba lagi.',
      );
    }
  }

  @override
  Future<void> delete(String userId) async {
    try {
      final box = _box;
      await box.delete(_payloadKey(userId));
      await box.delete(_metadataKey(userId));
    } catch (_) {
      throw const BackupException('Gagal menghapus backup.');
    }
  }
}
