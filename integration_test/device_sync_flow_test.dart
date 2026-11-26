import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:catat_keuangan/main.dart' as app;

/// Alur dua perangkat memakai aplikasi asli di emulator/perangkat.
///
/// Jalankan dua kali dengan data aplikasi dikosongkan di antaranya:
///
/// ```bash
/// flutter test integration_test/device_sync_flow_test.dart -d emulator-5554 \
///   --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_PUBLISHABLE_KEY=... \
///   --dart-define=FLOW_ROLE=seed --dart-define=FLOW_EMAIL=... \
///   --dart-define=FLOW_PASSWORD=...
/// adb shell pm clear com.example.catat_keuangan
/// flutter test integration_test/device_sync_flow_test.dart -d emulator-5554 \
///   ... --dart-define=FLOW_ROLE=restore ...
/// ```
const String _role = String.fromEnvironment('FLOW_ROLE');
const String _email = String.fromEnvironment('FLOW_EMAIL');
const String _password = String.fromEnvironment('FLOW_PASSWORD');
const String _displayName = String.fromEnvironment(
  'FLOW_NAME',
  defaultValue: 'Perangkat A',
);
const String _txTitle = 'Bensin Perangkat A';

/// Splash memakai animasi berulang sehingga `pumpAndSettle` tidak pernah
/// selesai. Helper di bawah memakai `pump` bertahap dengan waktu nyata.
Future<void> _pump(WidgetTester tester, {int steps = 12}) async {
  for (var i = 0; i < steps; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

Future<void> _waitFor(
  WidgetTester tester,
  Finder finder, {
  required String description,
  int attempts = 60,
}) async {
  for (var i = 0; i < attempts; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Tidak menemukan $description setelah menunggu.');
}

Future<void> _startApp(WidgetTester tester) async {
  app.main();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 900));

  final skip = find.text('Lewati');
  if (skip.evaluate().isNotEmpty) {
    await tester.tap(skip);
  }
  await _waitFor(tester, find.text('Catat / Scan'), description: 'dashboard');
}

Future<void> _openAccountBackup(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Pengaturan'));
  await _waitFor(tester, find.text('Akun & Backup'), description: 'pengaturan');

  final tile = find.text('Akun & Backup');
  await tester.ensureVisible(tile);
  await tester.tap(tile);
  await _waitFor(
    tester,
    find.text('Backup Data'),
    description: 'halaman Akun & Backup',
  );
}

Future<void> _enterField(
  WidgetTester tester,
  String label,
  String value,
) async {
  final field = find.widgetWithText(TextField, label);
  await tester.ensureVisible(field);
  await tester.tap(field);
  await tester.pump(const Duration(milliseconds: 120));
  await tester.enterText(field, value);
  await tester.pump(const Duration(milliseconds: 120));
  // Tutup papan ketik agar tombol di bawah tetap bisa ditekan.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Tap yang aman untuk tombol yang mungkin berada di bawah area pandang atau
/// tertutup animasi papan ketik.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _addTransaction(WidgetTester tester) async {
  await tester.tap(find.text('Catat / Scan'));
  await _waitFor(
    tester,
    find.text('Input Transaksi Manual'),
    description: 'sheet tambah transaksi',
  );
  await tester.tap(find.text('Input Transaksi Manual'));
  await _waitFor(
    tester,
    find.text('Simpan Transaksi'),
    description: 'form transaksi',
  );

  await _enterField(tester, 'Nama Item', _txTitle);
  await _enterField(tester, 'Harga Satuan', '25000');

  final save = find.text('Simpan Transaksi');
  await tester.ensureVisible(save);
  await tester.pump(const Duration(milliseconds: 200));
  await tester.tap(save);

  // Kembali ke dashboard dengan transaksi baru.
  await _waitFor(
    tester,
    find.text(_txTitle),
    description: 'transaksi tersimpan',
  );
  await _pump(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'perangkat A: daftar akun cloud, catat transaksi, backup ke cloud',
    (tester) async {
      expect(_email, isNotEmpty, reason: 'FLOW_EMAIL wajib diisi.');
      expect(_password, isNotEmpty, reason: 'FLOW_PASSWORD wajib diisi.');

      await _startApp(tester);
      await _addTransaction(tester);
      await _openAccountBackup(tester);

      // Daftar akun cloud dari guest card.
      await tester.tap(find.text('Daftar'));
      await _waitFor(
        tester,
        find.text('Nama lengkap'),
        description: 'form daftar',
      );

      await _enterField(tester, 'Nama lengkap', _displayName);
      await _enterField(tester, 'Email', _email);
      await _enterField(tester, 'Kata sandi', _password);

      await _tap(tester, find.widgetWithText(FilledButton, 'Daftar'));
      await _waitFor(
        tester,
        find.textContaining('Masuk berhasil'),
        description: 'snackbar login berhasil',
      );

      // Snapshot akun + unggah cloud. Teks 'Backup Data' juga dipakai judul
      // bagian, jadi tombol diambil dari kemunculan terakhir.
      await _tap(tester, find.text('Backup Data').last);
      await _waitFor(
        tester,
        find.textContaining('berhasil dibuat'),
        description: 'snackbar backup berhasil',
        attempts: 80,
      );
      await _waitFor(
        tester,
        find.text('Sinkron cloud aktif'),
        description: 'status sinkron cloud aktif',
        attempts: 40,
      );
      expect(find.textContaining('1 transaksi'), findsWidgets);
    },
    skip: _role != 'seed',
  );

  testWidgets('perangkat B: login akun yang sama lalu restore snapshot cloud', (
    tester,
  ) async {
    expect(_email, isNotEmpty, reason: 'FLOW_EMAIL wajib diisi.');
    expect(_password, isNotEmpty, reason: 'FLOW_PASSWORD wajib diisi.');

    await _startApp(tester);

    // Perangkat baru: belum ada transaksi lokal.
    expect(find.text(_txTitle), findsNothing);

    await _openAccountBackup(tester);
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
    await _waitFor(tester, find.text('Email'), description: 'form login');

    await _enterField(tester, 'Email', _email);
    await _enterField(tester, 'Kata sandi', _password);
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));

    // Auto-restore saat login memulihkan snapshot cloud ke Hive kosong.
    await _waitFor(
      tester,
      find.textContaining('dipulihkan'),
      description: 'snackbar restore otomatis',
      attempts: 120,
    );
    await _waitFor(
      tester,
      find.text('Sinkron cloud aktif'),
      description: 'status sinkron cloud aktif',
      attempts: 40,
    );
    expect(find.textContaining('1 transaksi'), findsWidgets);

    // Transaksi hasil restore terlihat di dashboard.
    // Jalurnya Dashboard → Pengaturan → Akun & Backup, jadi perlu kembali
    // lebih dari satu layar.
    for (var i = 0; i < 3; i++) {
      if (find.text('Catat / Scan').evaluate().isNotEmpty) break;
      final backs = find.byTooltip('Back');
      if (backs.evaluate().isEmpty) break;
      await tester.tap(backs.first);
      await _pump(tester);
    }
    await _waitFor(
      tester,
      find.text('Catat / Scan'),
      description: 'dashboard setelah restore',
      attempts: 40,
    );
    await _waitFor(
      tester,
      find.text(_txTitle),
      description: 'transaksi hasil restore di dashboard',
      attempts: 40,
    );
  }, skip: _role != 'restore');
}
