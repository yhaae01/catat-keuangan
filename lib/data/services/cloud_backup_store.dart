import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/cloud_config.dart';
import '../models/backup_payload.dart';
import 'backup_store.dart';
import 'supabase_runtime.dart';

/// Store backup cloud yang bisa dipalsukan pada pengujian.
abstract class CloudBackupStore implements BackupStore {
  bool get isReady;
  bool get isAuthenticated;
  String? get signedInUserId;
}

/// Menyimpan satu snapshot JSON per akun di tabel Supabase `backups`.
///
/// Keamanan bergantung pada RLS: pengguna hanya dapat membaca/menulis baris
/// dengan `user_id = auth.uid()`. Kunci anon/publishable di aplikasi tidak
/// memberi akses ke data pengguna lain.
class SupabaseBackupStore implements CloudBackupStore {
  static const Duration _networkTimeout = Duration(seconds: 8);

  final sb.SupabaseClient? client;

  SupabaseBackupStore({this.client});

  sb.SupabaseClient? get _supabase => client ?? SupabaseRuntime.client;

  @override
  bool get isReady => _supabase != null;

  @override
  bool get isAuthenticated => _supabase?.auth.currentUser != null;

  @override
  String? get signedInUserId => _supabase?.auth.currentUser?.id;

  @override
  Future<BackupMetadata?> readMetadata(String userId) async {
    final client = _requireClient(userId);

    try {
      final row = await client
          .from(CloudConfig.backupTable)
          .select('updated_at,transaction_count,category_count,size_bytes')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_networkTimeout);

      if (row == null) return null;

      return BackupMetadata(
        userId: userId,
        lastBackupAt:
            DateTime.tryParse(row['updated_at']?.toString() ?? '')?.toLocal() ??
            DateTime.now(),
        transactionCount: _asInt(row['transaction_count']),
        categoryCount: _asInt(row['category_count']),
        sizeBytes: _asInt(row['size_bytes']),
      );
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException(_mapError(error));
    }
  }

  @override
  Future<BackupPayload?> readPayload(String userId) async {
    final client = _requireClient(userId);

    try {
      final row = await client
          .from(CloudConfig.backupTable)
          .select('payload')
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(_networkTimeout);

      if (row == null) return null;

      final rawPayload = row['payload'];
      if (rawPayload is! Map) {
        throw const BackupException('Payload backup cloud tidak valid.');
      }

      final BackupPayload payload;
      try {
        payload = BackupPayload.fromJson(Map<String, dynamic>.from(rawPayload));
      } catch (_) {
        throw const BackupException(
          'Payload backup cloud rusak. Buat backup baru dari perangkat ini.',
        );
      }

      if (payload.userId == null || payload.userId != userId) {
        throw const BackupException(
          'Backup cloud ini tidak cocok dengan akun yang sedang masuk.',
        );
      }
      return payload;
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException(_mapError(error));
    }
  }

  @override
  Future<void> writePayload(String userId, BackupPayload payload) async {
    final client = _requireClient(userId);
    if (payload.userId != userId) {
      throw const BackupException(
        'Payload backup tidak cocok dengan akun yang sedang masuk.',
      );
    }

    try {
      final json = payload.toJson();
      final encodedSize = utf8.encode(jsonEncode(json)).length;

      await client
          .from(CloudConfig.backupTable)
          .upsert({
            'user_id': userId,
            'payload': json,
            'updated_at': payload.exportedAt.toUtc().toIso8601String(),
            'transaction_count': payload.transactionCount,
            'category_count': payload.categoryCount,
            'size_bytes': encodedSize,
            'schema_version': payload.version,
          }, onConflict: 'user_id')
          .timeout(_networkTimeout);
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException(_mapError(error));
    }
  }

  @override
  Future<void> delete(String userId) async {
    final client = _requireClient(userId);

    try {
      await client
          .from(CloudConfig.backupTable)
          .delete()
          .eq('user_id', userId)
          .timeout(_networkTimeout);
    } on BackupException {
      rethrow;
    } catch (error) {
      throw BackupException(_mapError(error));
    }
  }

  sb.SupabaseClient _requireClient(String userId) {
    final client = _supabase;
    if (client == null) {
      throw const BackupException(
        'Cloud belum siap. Backup tetap tersimpan di perangkat ini.',
      );
    }

    final cloudUser = client.auth.currentUser;
    if (cloudUser == null) {
      throw const BackupException(
        'Sesi cloud tidak ditemukan. Masuk ulang untuk sinkronisasi.',
      );
    }
    if (cloudUser.id != userId) {
      throw const BackupException(
        'Sesi cloud tidak cocok dengan akun yang sedang masuk.',
      );
    }
    return client;
  }

  int _asInt(dynamic value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _mapError(Object error) {
    if (error is BackupException) return error.message;
    if (error is TimeoutException) {
      return 'Cloud tidak merespons. Periksa koneksi lalu coba lagi.';
    }

    if (error is sb.PostgrestException) {
      final code = error.code ?? '';
      if (code == '42P01' || code == 'PGRST205') {
        return 'Tabel backup cloud belum dibuat. Jalankan SQL setup Supabase.';
      }
      if (code == '42501') {
        return 'Akses backup cloud ditolak. Periksa policy RLS Supabase.';
      }
      if (code == 'PGRST301' ||
          code == 'PGRST302' ||
          error.message.toLowerCase().contains('jwt')) {
        return 'Sesi cloud berakhir. Masuk ulang untuk melanjutkan sinkronisasi.';
      }
      return 'Cloud menolak permintaan backup (${code.isEmpty ? 'error' : code}).';
    }

    if (error is sb.AuthException) {
      if (error.statusCode == '401' || error.code == 'invalid_jwt') {
        return 'Sesi cloud berakhir. Masuk ulang untuk melanjutkan sinkronisasi.';
      }
      return 'Cloud menolak permintaan autentikasi. Masuk ulang lalu coba lagi.';
    }

    return 'Tidak dapat terhubung ke cloud. Periksa internet lalu coba lagi.';
  }
}

/// Menulis ke Hive terlebih dahulu, lalu mencerminkan snapshot yang sama ke
/// cloud bila sesi cloud aktif.
///
/// Kegagalan cloud tidak membatalkan backup lokal. Error cloud disimpan di
/// [status] agar UI bisa memberi tahu pengguna dan pengguna tetap dapat bekerja
/// offline. Saat membaca, snapshot dengan `exportedAt` terbaru yang dipakai.
class SyncedBackupStore implements BackupStore {
  final BackupStore local;
  final CloudBackupStore? cloud;

  static const Duration _retryDelay = Duration(seconds: 30);

  DateTime? _lastCloudSyncAt;
  DateTime? _lastCloudErrorAt;
  String? _lastCloudError;

  SyncedBackupStore({required this.local, this.cloud});

  bool get _canUseCloud =>
      cloud?.isReady == true && cloud?.isAuthenticated == true;

  /// Setelah gagal, hindari menunggu timeout cloud berulang kali pada operasi
  /// baca berikutnya. Backup manual tetap mencoba unggah lagi.
  bool get _shouldSkipCloudRead {
    final errorAt = _lastCloudErrorAt;
    if (_lastCloudError == null || errorAt == null) return false;
    return DateTime.now().difference(errorAt) < _retryDelay;
  }

  BackupSyncStatus get status {
    final cloudError =
        _lastCloudError ??
        (CloudConfig.isConfigured && cloud == null
            ? SupabaseRuntime.error ?? 'Cloud tidak tersedia.'
            : null);

    return BackupSyncStatus(
      cloudConfigured: CloudConfig.isConfigured,
      cloudReady: cloud?.isReady ?? false,
      cloudSignedIn: cloud?.isAuthenticated ?? false,
      lastCloudSyncAt: _lastCloudSyncAt,
      cloudError: cloudError,
    );
  }

  @override
  Future<BackupMetadata?> readMetadata(String userId) async {
    final localMetadata = await local.readMetadata(userId);
    if (!_canUseCloud || _shouldSkipCloudRead) return localMetadata;

    try {
      final cloudMetadata = await cloud!.readMetadata(userId);

      if (cloudMetadata == null) return localMetadata;
      if (localMetadata == null ||
          cloudMetadata.lastBackupAt.isAfter(localMetadata.lastBackupAt)) {
        return cloudMetadata;
      }
      return localMetadata;
    } catch (error) {
      _setCloudError(error);
      return localMetadata;
    }
  }

  @override
  Future<BackupPayload?> readPayload(String userId) async {
    final localMetadata = await local.readMetadata(userId);
    BackupPayload? localPayload;

    if (localMetadata != null) {
      try {
        localPayload = await local.readPayload(userId);
      } on BackupException {
        // Snapshot lokal rusak. Bila cloud tersedia, coba pulihkan dari cloud.
        if (!_canUseCloud) rethrow;
      }
    }

    if (!_canUseCloud) return localPayload;

    try {
      final cloudMetadata = await cloud!.readMetadata(userId);
      _clearCloudError();

      if (cloudMetadata == null) {
        if (localPayload != null) {
          await _uploadToCloud(userId, localPayload);
        }
        return localPayload;
      }

      final cloudIsNewer =
          localPayload == null ||
          localMetadata == null ||
          cloudMetadata.lastBackupAt.isAfter(localMetadata.lastBackupAt);

      if (!cloudIsNewer) {
        // Snapshot perangkat ini lebih baru; naikkan ke cloud agar perangkat
        // lain mendapat versi terbaru saat restore berikutnya.
        await _uploadToCloud(userId, localPayload);
        return localPayload;
      }

      final cloudPayload = await cloud!.readPayload(userId);
      if (cloudPayload == null) return localPayload;

      await local.writePayload(userId, cloudPayload);
      _clearCloudError();
      _lastCloudSyncAt = DateTime.now();
      return cloudPayload;
    } catch (error) {
      _setCloudError(error);
      return localPayload;
    }
  }

  @override
  Future<void> writePayload(String userId, BackupPayload payload) async {
    await local.writePayload(userId, payload);

    if (!_canUseCloud) return;

    try {
      await cloud!.writePayload(userId, payload);
      _clearCloudError();
      _lastCloudSyncAt = DateTime.now();
    } catch (error) {
      _setCloudError(error);
    }
  }

  @override
  Future<void> delete(String userId) async {
    await local.delete(userId);
    if (!_canUseCloud) return;

    try {
      await cloud!.delete(userId);
      _clearCloudError();
    } catch (error) {
      _setCloudError(error);
    }
  }

  Future<void> _uploadToCloud(String userId, BackupPayload payload) async {
    await cloud!.writePayload(userId, payload);
    _clearCloudError();
    _lastCloudSyncAt = DateTime.now();
  }

  void _setCloudError(Object error) {
    _lastCloudError = _friendlyError(error);
    _lastCloudErrorAt = DateTime.now();
  }

  void _clearCloudError() {
    _lastCloudError = null;
    _lastCloudErrorAt = null;
  }

  String _friendlyError(Object error) {
    if (error is BackupException) return error.message;
    return 'Tidak dapat menyinkronkan backup ke cloud. Coba lagi nanti.';
  }
}
