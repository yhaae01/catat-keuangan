import 'package:flutter_test/flutter_test.dart';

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

void main() {
  group('SyncedBackupStore', () {
    test(
      'memakai snapshot cloud yang lebih baru lalu menyimpannya ke lokal',
      () async {
        final local = MemoryBackupStore();
        final cloud = FakeCloudStore();
        final synced = SyncedBackupStore(local: local, cloud: cloud);

        final older = makePayload(DateTime(2026, 11, 20, 10), marker: 'lama');
        final newer = makePayload(
          DateTime(2026, 11, 22, 10),
          marker: 'cloud-baru',
        );
        await local.writePayload('user-1', older);
        await cloud.writePayload('user-1', newer);

        final result = await synced.readPayload('user-1');

        expect(result?.preferences['marker'], 'cloud-baru');
        expect(local.payloads['user-1']?.preferences['marker'], 'cloud-baru');
        expect(synced.status.cloudError, isNull);
        expect(synced.status.lastCloudSyncAt, isNotNull);
      },
    );

    test('tetap memakai snapshot lokal saat cloud gagal dibaca', () async {
      final local = MemoryBackupStore();
      final cloud = FakeCloudStore();
      final synced = SyncedBackupStore(local: local, cloud: cloud);

      final localPayload = makePayload(
        DateTime(2026, 11, 22, 10),
        marker: 'lokal',
      );
      await local.writePayload('user-1', localPayload);
      cloud.failReads = true;

      final result = await synced.readPayload('user-1');

      expect(result?.preferences['marker'], 'lokal');
      expect(synced.status.cloudError, 'cloud read failed');
    });

    test('menyimpan lokal lebih dulu saat unggahan cloud gagal', () async {
      final local = MemoryBackupStore();
      final cloud = FakeCloudStore();
      final synced = SyncedBackupStore(local: local, cloud: cloud);

      cloud.failWrites = true;
      final payload = makePayload(
        DateTime(2026, 11, 22, 10),
        marker: 'lokal-baru',
      );

      await synced.writePayload('user-1', payload);

      expect(local.payloads['user-1']?.preferences['marker'], 'lokal-baru');
      expect(cloud.payloads, isEmpty);
      expect(synced.status.cloudError, 'cloud write failed');
    });

    test('mengunggah snapshot lokal yang lebih baru ke cloud', () async {
      final local = MemoryBackupStore();
      final cloud = FakeCloudStore();
      final synced = SyncedBackupStore(local: local, cloud: cloud);

      final older = makePayload(
        DateTime(2026, 11, 20, 10),
        marker: 'cloud-lama',
      );
      final newer = makePayload(
        DateTime(2026, 11, 22, 10),
        marker: 'lokal-baru',
      );
      await local.writePayload('user-1', newer);
      await cloud.writePayload('user-1', older);

      final result = await synced.readPayload('user-1');

      expect(result?.preferences['marker'], 'lokal-baru');
      expect(cloud.payloads['user-1']?.preferences['marker'], 'lokal-baru');
      expect(synced.status.cloudError, isNull);
    });

    test('menyinkronkan metadata dan payload saat cloud tersedia', () async {
      final local = MemoryBackupStore();
      final cloud = FakeCloudStore();
      final synced = SyncedBackupStore(local: local, cloud: cloud);

      final payload = makePayload(
        DateTime(2026, 11, 22, 10),
        marker: 'sinkron',
      );
      await synced.writePayload('user-1', payload);

      expect(local.payloads['user-1']?.preferences['marker'], 'sinkron');
      expect(cloud.payloads['user-1']?.preferences['marker'], 'sinkron');

      final metadata = await synced.readMetadata('user-1');
      expect(metadata?.lastBackupAt, payload.exportedAt);
      expect(synced.status.cloudError, isNull);
      expect(synced.status.lastCloudSyncAt, isNotNull);
    });

    test('tidak mencoba cloud saat sesi cloud tidak aktif', () async {
      final local = MemoryBackupStore();
      final cloud = FakeCloudStore()..authenticated = false;
      final synced = SyncedBackupStore(local: local, cloud: cloud);

      await synced.writePayload(
        'user-1',
        makePayload(DateTime(2026, 11, 22, 10)),
      );

      expect(local.payloads, isNotEmpty);
      expect(cloud.payloads, isEmpty);
      expect(cloud.writeCount, 0);
    });
  });
}
