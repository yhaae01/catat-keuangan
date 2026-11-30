import '../../data/models/auto_record_models.dart';
import '../../data/models/transaction_type.dart';
import 'receipt_parser_helper.dart';

class AutoTransactionParser {
  // Regex untuk mendeteksi promo/iklan yang BUKAN transaksi riil
  static final RegExp promoRegex = RegExp(
    r'\b(?:promo\b|cashback\s*hingga|diskon\b|voucher\b|yuk\b|klaim\b|dapatkan\b|kesempatan\b|bonus\b|spesial\b|terbatas\b|selamat\s*kamu\b|cek\s*sekarang|ajak\s*teman|serbu\b|flash\s*sale|gratis\s*ongkir|hanya\s*hari\s*ini)\b',
    caseSensitive: false,
  );

  // Kata kunci indikator penawaran masa depan (bukan transaksi selesai)
  static final RegExp futureOfferRegex = RegExp(
    r'\b(?:berikutnya|akan\s*datang|untuk\s*transaksi\s*selanjutnya|segera\b|nikmati\b|menangkan\b)\b',
    caseSensitive: false,
  );

  // Kata kunci Pengeluaran (Expense)
  static final List<String> expenseKeywords = [
    'pembayaran',
    'bayar',
    'transaksi berhasil',
    'debit',
    'transfer ke',
    'pembelian',
    'berhasil bayar',
    'tagihan',
    'berhasil kirim',
    'keluar',
    'kirim uang ke',
    'pembayaran qris',
    'belanja di',
    'merchant',
    'tarik tunai',
  ];

  // Kata kunci Pemasukan (Income)
  static final List<String> incomeKeywords = [
    'transfer masuk',
    'dana masuk',
    'top up',
    'kredit',
    'berhasil diterima',
    'saldo masuk',
    'terima uang',
    'penerimaan',
    'uang masuk',
    'menerima transfer',
    'telah dikreditkan',
    'diterima dari',
    'kiriman uang',
    'gaji',
  ];

  // Indikator valid struk/bukti transfer pada gambar OCR
  static final List<String> receiptIndicators = [
    'transaksi berhasil',
    'pembayaran berhasil',
    'bukti transfer',
    'total bayar',
    'nominal',
    'berhasil kirim',
    'qris',
    'status transaksi',
    'status: berhasil',
    'transfer berhasil',
    'rincian transfer',
    'm-transfer',
    'struk pembayaran',
    'bukti transaksi',
    'berhasil',
    'sukses',
    'no. referensi',
    'nomor referensi',
    'transaksi sukses',
  ];

  // Regex format nominal Rupiah
  static final RegExp idrRegex = RegExp(
    r'(?:(?:Rp\.?|IDR)\s*)([0-9]{1,3}(?:[.,][0-9]{3})*(?:[.,][0-9]{2})?|[0-9]{4,}(?:[.,][0-9]{2})?|[0-9]{3,})',
    caseSensitive: false,
  );

  // Pola ekstraksi nama penerima / merchant / pengirim
  static final List<RegExp> merchantPatterns = [
    RegExp(r'(?:transfer\s*ke|kirim\s*ke|ke)\s+([A-Za-z0-9\s.,&\-\/]+?)(?:\s+(?:sebesar|berhasil|rp|idr|\.|\n|$))', caseSensitive: false),
    RegExp(r'(?:bayar\s*di|pembayaran\s*(?:di|ke))\s+([A-Za-z0-9\s.,&\-\/]+?)(?:\s+(?:sebesar|berhasil|rp|idr|\.|\n|$))', caseSensitive: false),
    RegExp(r'(?:dana\s*masuk\s*dari|transfer\s*masuk\s*dari|dari)\s+([A-Za-z0-9\s.,&\-\/]+?)(?:\s+(?:sebesar|berhasil|rp|idr|\.|\n|$))', caseSensitive: false),
    RegExp(r'(?:merchant|penerima|tujuan|kepada)\s*[:\-]?\s*([A-Za-z0-9\s.,&\-\/]+?)(?:\s+(?:sebesar|rp|idr|\.|\n|$))', caseSensitive: false),
    RegExp(r'(?:qris\s*di|qris\s*kepada)\s+([A-Za-z0-9\s.,&\-\/]+?)(?:\s+(?:sebesar|berhasil|rp|idr|\.|\n|$))', caseSensitive: false),
  ];

  /// Menilai apakah sebuah teks merupakan iklan/promo tanpa transaksi aktual
  static bool isPromotionalNotification(String text) {
    final lower = text.toLowerCase();
    final hasPromo = promoRegex.hasMatch(lower);
    if (!hasPromo) return false;

    // Jika mengandung kata promo DAN penawaran masa depan, hampir pasti promo
    if (futureOfferRegex.hasMatch(lower)) return true;

    // Periksa apakah ada konfirmasi transaksi eksplisit
    final hasExplicitConfirmation = lower.contains('transaksi berhasil') ||
        lower.contains('pembayaran berhasil') ||
        lower.contains('berhasil bayar') ||
        lower.contains('transfer berhasil') ||
        lower.contains('dana masuk') ||
        lower.contains('transfer masuk') ||
        lower.contains('telah dikreditkan');

    return !hasExplicitConfirmation;
  }

  /// Ekstraksi nominal Rupiah dari teks
  static double extractAmount(String text) {
    final match = idrRegex.firstMatch(text);
    if (match != null) {
      final numStr = match.group(1);
      if (numStr != null) {
        final parsed = ReceiptParserHelper.parseFormattedNumber(numStr);
        if (parsed != null && parsed > 0) {
          return parsed;
        }
      }
    }

    // Fallback: gunakan ReceiptParserHelper
    final grandTotal = ReceiptParserHelper.extractTotalAmount(text);
    if (grandTotal > 0) return grandTotal;

    return ReceiptParserHelper.extractLargestAmount(text);
  }

  /// Menentukan jenis transaksi (Expense vs Income)
  static TransactionType determineTransactionType(String text) {
    final lower = text.toLowerCase();

    // Hitung kemunculan kata kunci pemasukan
    int incomeScore = 0;
    for (final kw in incomeKeywords) {
      if (lower.contains(kw)) {
        incomeScore += kw.contains('masuk') || kw.contains('top up') ? 2 : 1;
      }
    }

    // Hitung kemunculan kata kunci pengeluaran
    int expenseScore = 0;
    for (final kw in expenseKeywords) {
      if (lower.contains(kw)) {
        expenseScore += kw.contains('bayar') || kw.contains('debit') || kw.contains('ke ') ? 2 : 1;
      }
    }

    if (incomeScore > expenseScore) {
      return TransactionType.income;
    }
    return TransactionType.expense;
  }

  /// Ekstrak pihak lawan transaksi (merchant, penerima, atau pengirim)
  static String? extractCounterparty(String text) {
    for (final pattern in merchantPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final name = match.group(1)?.trim();
        if (name != null &&
            name.length >= 2 &&
            !name.toLowerCase().startsWith('rp') &&
            !name.toLowerCase().startsWith('sebesar') &&
            RegExp(r'[A-Za-z]').hasMatch(name)) {
          // Bersihkan karakter aneh di ujung
          return name.replaceAll(RegExp(r'[\-.,;:_]+$'), '').trim();
        }
      }
    }
    return null;
  }

  /// Ekstrak nomor referensi transaksi jika ada
  static String? extractReferenceId(String text) {
    final refRegex = RegExp(
      r'\b(?:no\.?\s*referensi|nomor\s*referensi|no\.?\s*ref|nomor\s*ref|id\s*transaksi|no\.?\s*resi|ref(?:\.|\s*:|\b)|no(?:\.|\s*:))\s*[:\-]?\s*([A-Za-z0-9]{6,30})\b',
      caseSensitive: false,
    );
    for (final match in refRegex.allMatches(text)) {
      final id = match.group(1);
      if (id != null) {
        final upper = id.toUpperCase();
        if (upper != 'REFERENSI' &&
            upper != 'TRANSAKSI' &&
            upper != 'PEMBAYARAN' &&
            upper != 'BERHASIL' &&
            upper != 'SELESAI') {
          return id;
        }
      }
    }
    return null;
  }

  /// Menentukan nama kategori default yang cocok
  static String matchCategoryName({
    required String text,
    required TransactionType type,
    String? counterparty,
  }) {
    final searchTarget = '$text ${counterparty ?? ''}'.toLowerCase();

    if (type == TransactionType.income) {
      if (searchTarget.contains('gaji') || searchTarget.contains('salary')) {
        return 'Gaji Pokok';
      }
      if (searchTarget.contains('bonus') || searchTarget.contains('thr')) {
        return 'Bonus & THR';
      }
      if (searchTarget.contains('investasi') || searchTarget.contains('dividen') || searchTarget.contains('reksadana')) {
        return 'Investasi';
      }
      if (searchTarget.contains('jual') || searchTarget.contains('penjualan') || searchTarget.contains('omset')) {
        return 'Penjualan / Usaha';
      }
      if (searchTarget.contains('hadiah') || searchTarget.contains('gift')) {
        return 'Hadiah / Pemberian';
      }
      return 'Lainnya (Pemasukan)';
    } else {
      // Expense matching menggunakan kamus keyword dari ReceiptParserHelper
      for (final entry in ReceiptParserHelper.categoryKeywords.entries) {
        final catName = entry.key;
        for (final kw in entry.value) {
          if (searchTarget.contains(kw.toLowerCase())) {
            return catName;
          }
        }
      }

      // Deteksi tagihan
      if (searchTarget.contains('listrik') ||
          searchTarget.contains('pln') ||
          searchTarget.contains('pdam') ||
          searchTarget.contains('pulsa') ||
          searchTarget.contains('paket data') ||
          searchTarget.contains('bpjs') ||
          searchTarget.contains('wifi') ||
          searchTarget.contains('indihome')) {
        return 'Tagihan & Utilitas';
      }

      return 'Lainnya (Pengeluaran)';
    }
  }

  /// Parsing notifikasi Android yang masuk
  static AutoParsedTransaction? parseNotification({
    required String? packageName,
    required String? title,
    required String? content,
    DateTime? timestamp,
  }) {
    final safeTitle = title?.trim() ?? '';
    final safeContent = content?.trim() ?? '';
    final combinedText = '$safeTitle $safeContent'.trim();

    if (combinedText.isEmpty) return null;

    // Filter promo/iklan
    if (isPromotionalNotification(combinedText)) {
      return null;
    }

    // Ekstraksi nominal
    final amount = extractAmount(combinedText);
    if (amount <= 0) return null;

    // Deteksi bank/e-wallet sumber
    final bankInfo = packageName != null ? SupportedBankEWallet.findByPackage(packageName) : null;
    final fallbackBank = SupportedBankEWallet.findByText(combinedText);
    final sourceApp = bankInfo?.name ?? fallbackBank?.name ?? 'E-Wallet/Bank';

    // Jenis transaksi
    final type = determineTransactionType(combinedText);

    // Pihak lawan transaksi
    final counterparty = extractCounterparty(combinedText);

    // Kategori
    final categoryName = matchCategoryName(
      text: combinedText,
      type: type,
      counterparty: counterparty,
    );

    // Judul transaksi
    final String txTitle;
    final sourceShort = bankInfo?.shortName ?? fallbackBank?.shortName ?? 'Otomatis';
    if (counterparty != null && counterparty.isNotEmpty) {
      if (type == TransactionType.expense) {
        txTitle = 'Bayar ke $counterparty via $sourceShort';
      } else {
        txTitle = 'Terima dana dari $counterparty via $sourceShort';
      }
    } else {
      if (type == TransactionType.expense) {
        txTitle = 'Pembayaran $sourceShort';
      } else {
        txTitle = 'Dana Masuk $sourceShort';
      }
    }

    final refId = extractReferenceId(combinedText);

    return AutoParsedTransaction(
      rawText: combinedText,
      sourceType: AutoRecordedSource.notification,
      sourceApp: sourceApp,
      packageName: packageName,
      amount: amount,
      type: type,
      title: txTitle,
      merchantOrSender: counterparty,
      categoryName: categoryName,
      date: timestamp ?? DateTime.now(),
      referenceId: refId,
    );
  }

  /// Mengecek apakah teks hasil OCR gambar merupakan bukti pembayaran valid
  static bool isReceiptOrTransferProof(String rawText) {
    final lower = rawText.toLowerCase();

    // Cek apakah ada indikator receipt
    bool hasIndicator = false;
    for (final indicator in receiptIndicators) {
      if (lower.contains(indicator)) {
        hasIndicator = true;
        break;
      }
    }

    // Cek apakah ada nama bank atau e-wallet
    bool hasBankOrWallet = false;
    for (final bank in SupportedBankEWallet.supportedList) {
      if (bank.matchesText(lower)) {
        hasBankOrWallet = true;
        break;
      }
    }

    // Juga periksa keberadaan angka nominal Rupiah
    final hasAmount = idrRegex.hasMatch(rawText);

    return (hasIndicator && hasAmount) || (hasBankOrWallet && hasIndicator) || (hasBankOrWallet && hasAmount);
  }

  /// Parsing hasil OCR gambar screenshot atau struk download
  static AutoParsedTransaction? parseReceiptOcr({
    required String rawText,
    required String imagePath,
    AutoRecordedSource sourceType = AutoRecordedSource.screenshot,
    DateTime? timestamp,
  }) {
    if (!isReceiptOrTransferProof(rawText)) {
      return null;
    }

    final amount = extractAmount(rawText);
    if (amount <= 0) return null;

    final bank = SupportedBankEWallet.findByText(rawText);
    final sourceApp = bank?.name ?? 'Struk Pembayaran';
    final sourceShort = bank?.shortName ?? 'Struk';

    final type = determineTransactionType(rawText);
    final counterparty = extractCounterparty(rawText) ?? ReceiptParserHelper.extractMerchantTitle(rawText);

    final categoryName = matchCategoryName(
      text: rawText,
      type: type,
      counterparty: counterparty,
    );

    final String txTitle;
    if (counterparty.isNotEmpty && counterparty != 'Transaksi Struk') {
      if (type == TransactionType.expense) {
        txTitle = '$counterparty ($sourceShort)';
      } else {
        txTitle = 'Transfer Masuk dari $counterparty';
      }
    } else {
      txTitle = type == TransactionType.expense ? 'Pembayaran $sourceShort' : 'Dana Masuk $sourceShort';
    }

    final refId = extractReferenceId(rawText);

    return AutoParsedTransaction(
      rawText: rawText,
      sourceType: sourceType,
      sourceApp: sourceApp,
      amount: amount,
      type: type,
      title: txTitle,
      merchantOrSender: counterparty,
      categoryName: categoryName,
      date: timestamp ?? DateTime.now(),
      referenceId: refId,
      imagePath: imagePath,
    );
  }
}
