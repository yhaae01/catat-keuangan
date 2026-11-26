import 'package:catat_keuangan/data/models/backup_payload.dart';
import 'package:catat_keuangan/data/services/backup_store.dart';
import 'package:catat_keuangan/data/services/cloud_backup_store.dart';

class MemoryBackupStore implements BackupStore {
  final Map<String, BackupMetadata> metadata = {};
  final Map<String, BackupPayload> payloads = {};

  bool failReads = false;
  bool failWrites = false;
  int writeCount = 0;

  @override
  Future<BackupMetadata?> readMetadata(String userId) async {
    if (failReads) throw const BackupException('cloud read failed');
    return metadata[userId];
  }

  @override
  Future<BackupPayload?> readPayload(String userId) async {
    if (failReads) throw const BackupException('cloud read failed');
    return payloads[userId];
  }

  @override
  Future<void> writePayload(String userId, BackupPayload payload) async {
    if (failWrites) throw const BackupException('cloud write failed');
    writeCount++;
    payloads[userId] = payload;
    metadata[userId] = metadataFrom(payload);
  }

  @override
  Future<void> delete(String userId) async {
    payloads.remove(userId);
    metadata.remove(userId);
  }
}

class FakeCloudStore extends MemoryBackupStore implements CloudBackupStore {
  bool ready = true;
  bool authenticated = true;

  @override
  bool get isReady => ready;

  @override
  bool get isAuthenticated => authenticated;

  @override
  String? get signedInUserId => authenticated ? 'user-1' : null;
}

BackupPayload makePayload(
  DateTime exportedAt, {
  String marker = 'local',
  String userId = 'user-1',
}) {
  return BackupPayload(
    userId: userId,
    exportedAt: exportedAt,
    transactions: const [],
    categories: const [],
    preferences: {'marker': marker},
  );
}

BackupMetadata metadataFrom(BackupPayload payload) {
  return BackupMetadata(
    userId: payload.userId!,
    lastBackupAt: payload.exportedAt,
    transactionCount: payload.transactionCount,
    categoryCount: payload.categoryCount,
    sizeBytes: 100,
  );
}
