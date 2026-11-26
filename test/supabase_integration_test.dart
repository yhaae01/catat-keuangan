import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:catat_keuangan/data/models/app_user.dart';
import 'package:catat_keuangan/data/models/backup_payload.dart';
import 'package:catat_keuangan/data/models/category_model.dart';
import 'package:catat_keuangan/data/models/transaction_model.dart';
import 'package:catat_keuangan/data/models/transaction_type.dart';
import 'package:catat_keuangan/data/services/auth_service.dart';
import 'package:catat_keuangan/data/services/cloud_backup_store.dart';

import 'support/memory_backup_store.dart';
import 'support/supabase_admin.dart';

const _urlDefine = String.fromEnvironment('SUPABASE_URL');
const _keyDefine = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  defaultValue: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
);

final String _supabaseUrl = _urlDefine.isNotEmpty
    ? _urlDefine
    : (Platform.environment['SUPABASE_URL'] ?? '');
final String _supabaseKey = _keyDefine.isNotEmpty
    ? _keyDefine
    : (Platform.environment['SUPABASE_ANON_KEY'] ??
          Platform.environment['SUPABASE_PUBLISHABLE_KEY'] ??
          '');

String? get _skipReason {
  if (_supabaseUrl.isEmpty || _supabaseKey.isEmpty) {
    return 'Set SUPABASE_URL dan SUPABASE_ANON_KEY (atau '
        'SUPABASE_PUBLISHABLE_KEY) untuk menjalankan test integrasi.';
  }
  return null;
}

sb.SupabaseClient _device() {
  // Dua client terpisah mensimulasikan dua perangkat dengan sesi masing-masing.
  // Alur implicit dipakai karena client mentah tidak punya asyncStorage yang
  // dibutuhkan alur PKCE.
  return sb.SupabaseClient(
    _supabaseUrl,
    _supabaseKey,
    authOptions: const sb.AuthClientOptions(
      autoRefreshToken: false,
      authFlowType: sb.AuthFlowType.implicit,
    ),
  );
}

void main() {
  group(
    'Supabase integration: daftar, backup, restore antarperangkat',
    skip: _skipReason,
    () {
      test(
        'akun yang sama dapat backup di perangkat A dan restore di perangkat B',
        () async {
          final suffix = DateTime.now().microsecondsSinceEpoch;
          final email = 'catat.integration.$suffix@example.com';
          const password = 'CatatTest123!';

          final deviceA = _device();
          final deviceB = _device();
          addTearDown(() async {
            await deviceA.dispose();
            await deviceB.dispose();
          });

          final authA = AuthService(cloudClient: deviceA);
          final authB = AuthService(cloudClient: deviceB);

          AppUser user;
          try {
            user = await authA.register(
              email: email,
              password: password,
              displayName: 'Integration A',
            );
          } on AuthException catch (error) {
            if (error.message.contains('konfirmasi')) {
              markTestSkipped(
                'Confirm email aktif. Nonaktifkan sementara di Supabase '
                'Authentication → Providers → Email agar test dapat berjalan.',
              );
              return;
            }
            rethrow;
          }

          addTearDown(() async {
            try {
              await SupabaseBackupStore(client: deviceA).delete(user.id);
            } catch (_) {
              // Best-effort; penghapusan akun di bawah ikut menghapus baris
              // backup lewat FK `on delete cascade`.
            }

            final admin = SupabaseAdmin.tryFromEnvironment(_supabaseUrl);
            if (admin == null) {
              // ignore: avoid_print
              print(
                'SUPABASE_SECRET_KEY tidak di-set; akun uji ${user.id} '
                'dibiarkan di Supabase Auth.',
              );
              return;
            }
            await admin.cleanupUser(user.id);
          });

          expect(user.id, isNotEmpty);
          expect(deviceA.auth.currentUser?.id, user.id);

          // Perangkat B memakai email + kata sandi yang sama, bukan sesi A.
          final userB = await authB.login(email: email, password: password);
          expect(userB.id, user.id);
          expect(deviceB.auth.currentUser?.id, user.id);

          final now = DateTime.now().toUtc();
          const category = CategoryModel(
            id: 'cat-integration',
            name: 'Integration',
            icon: 'science',
            type: TransactionType.expense,
          );
          final payload = BackupPayload(
            userId: user.id,
            exportedAt: now,
            transactions: [
              TransactionModel(
                id: 'tx-integration',
                title: 'Backup antarperangkat',
                amount: 125000,
                date: now,
                type: TransactionType.expense,
                categoryId: category.id,
              ),
            ],
            categories: const [category],
            preferences: const {'theme_color': 'Emerald'},
          );

          // Perangkat A: lokal + cloud.
          final localA = MemoryBackupStore();
          final syncedA = SyncedBackupStore(
            local: localA,
            cloud: SupabaseBackupStore(client: deviceA),
          );
          await syncedA.writePayload(user.id, payload);

          expect(
            syncedA.status.cloudError,
            isNull,
            reason: 'Unggahan cloud dari perangkat A gagal.',
          );
          expect(localA.payloads[user.id], isNotNull);

          final metadataA = await SupabaseBackupStore(client: deviceA)
              .readMetadata(user.id);
          expect(metadataA, isNotNull);
          expect(metadataA!.transactionCount, 1);
          expect(metadataA.categoryCount, 1);

          // Perangkat B: Hive kosong, lalu restore snapshot cloud.
          final localB = MemoryBackupStore();
          final syncedB = SyncedBackupStore(
            local: localB,
            cloud: SupabaseBackupStore(client: deviceB),
          );
          final restored = await syncedB.readPayload(user.id);

          expect(restored, isNotNull);
          expect(restored!.userId, user.id);
          expect(restored.transactions, hasLength(1));
          expect(restored.transactions.single.title, 'Backup antarperangkat');
          expect(restored.transactions.single.amount, 125000);
          expect(restored.categories.single.name, 'Integration');
          expect(restored.preferences['theme_color'], 'Emerald');

          // Snapshot cloud di-cache ke penyimpanan lokal perangkat B.
          expect(localB.payloads[user.id], isNotNull);
          expect(syncedB.status.cloudError, isNull);
        },
        timeout: Timeout(const Duration(minutes: 2)),
      );
    },
  );
}
