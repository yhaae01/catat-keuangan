import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:catat_keuangan/core/constants/hive_constants.dart';
import 'package:catat_keuangan/core/utils/auto_transaction_parser.dart';
import 'package:catat_keuangan/data/datasources/hive_service.dart';
import 'package:catat_keuangan/data/models/auto_record_models.dart';
import 'package:catat_keuangan/data/models/category_model.dart';
import 'package:catat_keuangan/data/models/transaction_model.dart';
import 'package:catat_keuangan/data/models/transaction_type.dart';
import 'package:catat_keuangan/data/services/auto_record_coordinator.dart';
import 'package:catat_keuangan/data/services/transaction_deduplication_service.dart';
import 'package:catat_keuangan/logic/providers/auto_record_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUpAll(() async {
    await initializeDateFormatting('id_ID', null);

    tempDir = await Directory.systemTemp.createTemp('hive_auto_record_test_');
    Hive.init(tempDir.path);

    if (!Hive.isAdapterRegistered(HiveConstants.transactionTypeTypeId)) {
      Hive.registerAdapter(TransactionTypeAdapter());
    }
    if (!Hive.isAdapterRegistered(HiveConstants.categoryTypeId)) {
      Hive.registerAdapter(CategoryModelAdapter());
    }
    if (!Hive.isAdapterRegistered(HiveConstants.transactionTypeId)) {
      Hive.registerAdapter(TransactionModelAdapter());
    }

    await Hive.openBox<CategoryModel>(HiveConstants.categoriesBox);
    await Hive.openBox<TransactionModel>(HiveConstants.transactionsBox);
    await Hive.openBox(HiveConstants.settingsBox);
    await Hive.openBox(HiveConstants.authBox);
    await Hive.openBox(HiveConstants.backupsBox);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AutoTransactionParser - Notification Parsing Tests', () {
    test('Correctly parses Expense notification from DANA', () {
      const title = 'Pembayaran Berhasil';
      const content = 'Kamu berhasil bayar di Kopi Kenangan sebesar Rp 35.000 menggunakan Saldo DANA.';
      const pkg = 'id.dana';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNotNull);
      expect(result!.type, TransactionType.expense);
      expect(result.amount, 35000.0);
      expect(result.sourceApp, 'DANA');
      expect(result.merchantOrSender, contains('Kopi Kenangan'));
      expect(result.categoryName, 'Makanan & Minuman');
    });

    test('Correctly parses Expense notification from GoPay / Gojek', () {
      const title = 'Transaksi Berhasil';
      const content = 'Pembayaran ke Alfamart sebesar Rp 124.500 lewat GoPay berhasil!';
      const pkg = 'com.gojek.app';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNotNull);
      expect(result!.type, TransactionType.expense);
      expect(result.amount, 124500.0);
      expect(result.sourceApp, 'GoPay / Gojek');
      expect(result.categoryName, 'Belanja');
    });

    test('Correctly parses Income notification from BCA Mobile', () {
      const title = 'm-Transfer Berhasil';
      const content = 'Transfer masuk dari Budi Santoso sebesar Rp 500.000 ke rekening Anda.';
      const pkg = 'com.bca';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNotNull);
      expect(result!.type, TransactionType.income);
      expect(result.amount, 500000.0);
      expect(result.sourceApp, 'BCA Mobile / myBCA');
      expect(result.merchantOrSender, contains('Budi Santoso'));
    });

    test('Correctly parses Expense transfer from Livin Mandiri', () {
      const title = 'Transfer Berhasil';
      const content = 'Transfer ke Siti Aminah sebesar Rp 250.000 berhasil didebit dari rekening Mandiri.';
      const pkg = 'id.co.mandiri.livin';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNotNull);
      expect(result!.type, TransactionType.expense);
      expect(result.amount, 250000.0);
      expect(result.sourceApp, 'Livin\' by Mandiri');
      expect(result.merchantOrSender, contains('Siti Aminah'));
    });

    test('Correctly parses Income top up from ShopeePay', () {
      const title = 'Top Up Berhasil';
      const content = 'Dana masuk sebesar Rp 100.000 ke saldo ShopeePay kamu.';
      const pkg = 'com.shopee.id';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNotNull);
      expect(result!.type, TransactionType.income);
      expect(result.amount, 100000.0);
      expect(result.sourceApp, 'ShopeePay / Shopee');
    });

    test('Ignores promotional/ad notifications without real transaction', () {
      const title = 'Promo Spesial 50% Cashback';
      const content = 'Dapatkan cashback hingga Rp 50.000 untuk transaksi berikutnya. Yuk klaim vouchermu sekarang!';
      const pkg = 'id.dana';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNull);
    });

    test('Ignores random notifications without IDR amount', () {
      const title = 'Keamanan Akun';
      const content = 'Login baru terdeteksi pada perangkat Anda.';
      const pkg = 'com.bca';

      final result = AutoTransactionParser.parseNotification(
        packageName: pkg,
        title: title,
        content: content,
      );

      expect(result, isNull);
    });
  });

  group('AutoTransactionParser - Screenshot & OCR Parsing Tests', () {
    test('Validates receipt indicator and extracts transaction from OCR text', () {
      const ocrReceipt = '''
      BCA Mobile
      STATUS: TRANSAKSI BERHASIL
      TANGGAL: 30/11/2026 10:15
      TRANSFER KE: RESTORAN SEDAP MALAM
      NOMINAL: Rp 185.000
      NO. REFERENSI: 20261130092345
      ''';

      expect(AutoTransactionParser.isReceiptOrTransferProof(ocrReceipt), isTrue);

      final result = AutoTransactionParser.parseReceiptOcr(
        rawText: ocrReceipt,
        imagePath: '/storage/emulated/0/Pictures/Screenshots/bca_tx.jpg',
        sourceType: AutoRecordedSource.screenshot,
      );

      expect(result, isNotNull);
      expect(result!.amount, 185000.0);
      expect(result.type, TransactionType.expense);
      expect(result.sourceApp, contains('BCA'));
      expect(result.referenceId, '20261130092345');
      expect(result.categoryName, 'Makanan & Minuman');
    });

    test('Rejects non-receipt screenshot text (e.g. Chat or random photo)', () {
      const nonReceiptText = '''
      Halo bro, besok jadi ketemuan jam berapa?
      Gue otw ke sana ya nanti kabarin.
      Oke sip!
      ''';

      expect(AutoTransactionParser.isReceiptOrTransferProof(nonReceiptText), isFalse);

      final result = AutoTransactionParser.parseReceiptOcr(
        rawText: nonReceiptText,
        imagePath: '/storage/emulated/0/Pictures/Screenshots/chat.jpg',
      );

      expect(result, isNull);
    });
  });

  group('TransactionDeduplicationService Tests', () {
    late TransactionDeduplicationService dedup;

    setUp(() {
      dedup = TransactionDeduplicationService();
      dedup.clearForTesting();
    });

    test('Detects duplicate transaction within time window', () async {
      final now = DateTime.now();
      final tx1 = AutoParsedTransaction(
        rawText: 'Bayar Kopi Kenangan',
        sourceType: AutoRecordedSource.notification,
        sourceApp: 'DANA',
        amount: 35000.0,
        type: TransactionType.expense,
        title: 'Bayar ke Kopi Kenangan via DANA',
        merchantOrSender: 'Kopi Kenangan',
        categoryName: 'Makanan & Minuman',
        date: now,
      );

      expect(dedup.isDuplicate(tx1), isFalse);
      await dedup.markAsRecorded(tx1);

      // Skenario: Screenshot dari transfer yang sama diambil 2 menit kemudian
      final tx2 = AutoParsedTransaction(
        rawText: 'Screenshot struk Kopi Kenangan',
        sourceType: AutoRecordedSource.screenshot,
        sourceApp: 'DANA',
        amount: 35000.0,
        type: TransactionType.expense,
        title: 'Kopi Kenangan (DANA)',
        merchantOrSender: 'Kopi Kenangan',
        categoryName: 'Makanan & Minuman',
        date: now.add(const Duration(minutes: 2)),
      );

      expect(dedup.isDuplicate(tx2), isTrue);
    });

    test('Matches referenceId directly as duplicate', () async {
      final now = DateTime.now();
      final tx1 = AutoParsedTransaction(
        rawText: 'Notif',
        sourceType: AutoRecordedSource.notification,
        sourceApp: 'BCA',
        amount: 250000.0,
        type: TransactionType.expense,
        title: 'Transfer BCA',
        categoryName: 'Lainnya (Pengeluaran)',
        date: now,
        referenceId: 'REF987654321',
      );

      await dedup.markAsRecorded(tx1);

      final tx2 = AutoParsedTransaction(
        rawText: 'Screenshot',
        sourceType: AutoRecordedSource.screenshot,
        sourceApp: 'BCA',
        amount: 250000.0,
        type: TransactionType.expense,
        title: 'Bukti Transfer BCA',
        categoryName: 'Lainnya (Pengeluaran)',
        date: now.add(const Duration(minutes: 5)),
        referenceId: 'REF987654321',
      );

      expect(dedup.isDuplicate(tx2), isTrue);
    });
  });

  group('AutoRecordCoordinator End-to-End Tests', () {
    late AutoRecordCoordinator coordinator;

    setUp(() {
      coordinator = AutoRecordCoordinator();
      coordinator.dedupService.clearForTesting();
    });

    test('Handles detected transaction, saves to Hive, and allows undo', () async {
      final parsedTx = AutoParsedTransaction(
        rawText: 'Bayar warung kopi',
        sourceType: AutoRecordedSource.notification,
        sourceApp: 'GoPay',
        amount: 22000.0,
        type: TransactionType.expense,
        title: 'Bayar ke Warkop Barokah via GoPay',
        merchantOrSender: 'Warkop Barokah',
        categoryName: 'Makanan & Minuman',
        date: DateTime.now(),
      );

      final savedTx = await coordinator.handleDetectedTransaction(parsedTx);
      expect(savedTx, isNotNull);
      expect(savedTx!.amount, 22000.0);
      expect(savedTx.title, contains('Warkop Barokah'));

      // Verifikasi tersimpan di Hive transactionBox
      final box = HiveService().transactionBox;
      expect(box.containsKey(savedTx.id), isTrue);

      // Verifikasi tercatat di recent logs
      expect(coordinator.recentLogs.any((l) => l.transactionId == savedTx.id), isTrue);

      // Uji Undo
      final undoSuccess = await coordinator.undoTransaction(savedTx.id);
      expect(undoSuccess, isTrue);
      expect(box.containsKey(savedTx.id), isFalse);
    });
  });

  group('AutoRecordProvider Tests', () {
    test('Toggles notification and receipt watcher settings', () async {
      final provider = AutoRecordProvider();

      await provider.setNotificationsEnabled(false);
      expect(provider.notificationsEnabled, isFalse);

      await provider.setNotificationsEnabled(true);
      expect(provider.notificationsEnabled, isTrue);

      await provider.setReceiptWatcherEnabled(false);
      expect(provider.receiptWatcherEnabled, isFalse);

      await provider.setReceiptWatcherEnabled(true);
      expect(provider.receiptWatcherEnabled, isTrue);
    });

    test('Can enable and disable bank checklist items', () async {
      final provider = AutoRecordProvider();
      final dana = SupportedBankEWallet.supportedList.firstWhere((b) => b.id == 'dana');

      await provider.toggleBank(dana, false);
      expect(provider.isBankEnabled(dana), isFalse);

      await provider.toggleBank(dana, true);
      expect(provider.isBankEnabled(dana), isTrue);

      await provider.disableAllBanks();
      expect(provider.enabledPackages, isEmpty);

      await provider.enableAllBanks();
      expect(provider.enabledPackages.isNotEmpty, isTrue);
    });
  });
}
