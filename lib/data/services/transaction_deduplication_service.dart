import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../../core/constants/hive_constants.dart';
import '../datasources/hive_service.dart';
import '../models/auto_record_models.dart';

class TransactionDeduplicationService {
  final HiveService _hiveService;
  static const int defaultTimeWindowMinutes = 15;
  static const int maxCacheEntries = 200;

  // In-memory cache of recent transaction signatures: signature -> timestamp ms
  final Map<String, int> _recentSignatures = {};

  TransactionDeduplicationService({HiveService? hiveService})
      : _hiveService = hiveService ?? HiveService() {
    _loadFromStorage();
  }

  void _loadFromStorage() {
    try {
      final box = _hiveService.settingsBox;
      final raw = box.get(SettingsKeys.autoRecordDedupEntries);
      if (raw is Map) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final cutoff = now - (24 * 60 * 60 * 1000); // 24 hours
        raw.forEach((key, val) {
          if (val is int && val > cutoff) {
            _recentSignatures[key.toString()] = val;
          }
        });
      }
    } catch (_) {
      // Ignore reading errors on fresh setup
    }
  }

  Future<void> _persistToStorage() async {
    try {
      final box = _hiveService.settingsBox;
      await box.put(
        SettingsKeys.autoRecordDedupEntries,
        Map<String, int>.from(_recentSignatures),
      );
    } catch (_) {
      // Ignore persist error
    }
  }

  /// Menghasilkan hash unik berdasarkan atribut inti transaksi
  String generateSignature({
    required double amount,
    required String type,
    String? referenceId,
    String? counterparty,
  }) {
    if (referenceId != null && referenceId.trim().isNotEmpty) {
      final bytes = utf8.encode('ref_${referenceId.trim().toLowerCase()}');
      return sha256.convert(bytes).toString();
    }

    final cleanParty = (counterparty ?? '')
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    final roundedAmount = amount.toStringAsFixed(0);
    final rawKey = '${type.toLowerCase()}_${roundedAmount}_$cleanParty';
    return sha256.convert(utf8.encode(rawKey)).toString();
  }

  /// Mengecek apakah transaksi ini merupakan duplikasi (dari notifikasi/screenshot lain atau database Hive)
  bool isDuplicate(
    AutoParsedTransaction parsedTx, {
    int windowMinutes = defaultTimeWindowMinutes,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _cleanOldEntries(now);

    // 1. Cek jika referenceId sama persis di memori
    if (parsedTx.referenceId != null && parsedTx.referenceId!.isNotEmpty) {
      final refSignature = generateSignature(
        amount: parsedTx.amount,
        type: parsedTx.type.name,
        referenceId: parsedTx.referenceId,
      );
      if (_recentSignatures.containsKey(refSignature)) {
        return true;
      }
    }

    // 2. Cek signature nominal + tipe + counterparty dalam rentang waktu
    final signature = generateSignature(
      amount: parsedTx.amount,
      type: parsedTx.type.name,
      counterparty: parsedTx.merchantOrSender,
    );

    if (_recentSignatures.containsKey(signature)) {
      final recordedAt = _recentSignatures[signature]!;
      final diffMinutes = (now - recordedAt).abs() / (60 * 1000);
      if (diffMinutes <= windowMinutes) {
        return true;
      }
    }

    // 3. Cek juga terhadap transaksi yang sudah ada di dalam Hive transactionBox
    try {
      final box = _hiveService.transactionBox;
      final recentTxs = box.values.toList();
      for (final tx in recentTxs) {
        // Cek kecocokan tipe dan nominal
        if (tx.type == parsedTx.type && (tx.amount - parsedTx.amount).abs() < 1.0) {
          final diffMinutes = tx.date.difference(parsedTx.date).abs().inMinutes;
          if (diffMinutes <= windowMinutes) {
            // Jika rentang waktu sangat dekat (<= 15 menit) dan nominal sama
            final txTitle = tx.title.toLowerCase();
            final parsedTitle = parsedTx.title.toLowerCase();
            final party = (parsedTx.merchantOrSender ?? '').toLowerCase();

            if (party.isNotEmpty && txTitle.contains(party)) {
              return true;
            }

            // Jika keduanya dari e-wallet/bank yang sama atau keduanya dari pencatatan otomatis
            if (txTitle.contains(parsedTx.sourceApp.toLowerCase()) ||
                parsedTitle.contains(txTitle) ||
                txTitle.contains(parsedTitle)) {
              return true;
            }

            // Jika dalam rentang waktu <= 5 menit untuk nominal spesifik (> Rp 1.000)
            if (diffMinutes <= 5 && parsedTx.amount >= 1000) {
              return true;
            }
          }
        }
      }
    } catch (_) {
      // Abaikan jika box belum siap
    }

    return false;
  }

  /// Menandai transaksi telah berhasil dicatat agar tidak terduplikasi
  Future<void> markAsRecorded(AutoParsedTransaction parsedTx) async {
    final now = DateTime.now().millisecondsSinceEpoch;

    // Simpan signature utama
    final signature = generateSignature(
      amount: parsedTx.amount,
      type: parsedTx.type.name,
      counterparty: parsedTx.merchantOrSender,
    );
    _recentSignatures[signature] = now;

    // Jika ada nomor referensi, simpan juga
    if (parsedTx.referenceId != null && parsedTx.referenceId!.isNotEmpty) {
      final refSignature = generateSignature(
        amount: parsedTx.amount,
        type: parsedTx.type.name,
        referenceId: parsedTx.referenceId,
      );
      _recentSignatures[refSignature] = now;
    }

    // Batasi ukuran cache memori
    if (_recentSignatures.length > maxCacheEntries) {
      final sortedEntries = _recentSignatures.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      _recentSignatures.clear();
      _recentSignatures.addEntries(sortedEntries.take(maxCacheEntries));
    }

    await _persistToStorage();
  }

  void _cleanOldEntries(int nowEpochMs) {
    final cutoff = nowEpochMs - (24 * 60 * 60 * 1000);
    _recentSignatures.removeWhere((_, timestamp) => timestamp < cutoff);
  }

  /// Menghapus transaksi dari daftar dedup (berguna saat aksi Undo/Batal)
  Future<void> unmark(AutoParsedTransaction parsedTx) async {
    final signature = generateSignature(
      amount: parsedTx.amount,
      type: parsedTx.type.name,
      counterparty: parsedTx.merchantOrSender,
    );
    _recentSignatures.remove(signature);

    if (parsedTx.referenceId != null) {
      final refSignature = generateSignature(
        amount: parsedTx.amount,
        type: parsedTx.type.name,
        referenceId: parsedTx.referenceId,
      );
      _recentSignatures.remove(refSignature);
    }

    await _persistToStorage();
  }

  void clearForTesting() {
    _recentSignatures.clear();
  }
}
