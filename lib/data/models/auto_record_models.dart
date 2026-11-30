import 'package:flutter/material.dart';
import 'transaction_type.dart';

enum AutoRecordedSource {
  notification,
  screenshot,
  download,
}

class SupportedBankEWallet {
  final String id;
  final String name;
  final String shortName;
  final List<String> packageNames;
  final Color brandColor;
  final IconData icon;
  final List<String> textKeywords;

  const SupportedBankEWallet({
    required this.id,
    required this.name,
    required this.shortName,
    required this.packageNames,
    required this.brandColor,
    required this.icon,
    required this.textKeywords,
  });

  bool matchesPackage(String packageName) {
    return packageNames.any(
      (pkg) => pkg.toLowerCase() == packageName.toLowerCase(),
    );
  }

  bool matchesText(String text) {
    final lower = text.toLowerCase();
    return textKeywords.any((keyword) => lower.contains(keyword.toLowerCase()));
  }

  static const List<SupportedBankEWallet> supportedList = [
    SupportedBankEWallet(
      id: 'dana',
      name: 'DANA',
      shortName: 'DANA',
      packageNames: ['id.dana'],
      brandColor: Color(0xFF108EE9),
      icon: Icons.account_balance_wallet_rounded,
      textKeywords: ['dana', 'dompet digital indonesia'],
    ),
    SupportedBankEWallet(
      id: 'gopay',
      name: 'GoPay / Gojek',
      shortName: 'GoPay',
      packageNames: ['com.gojek.app', 'com.gopay.wallet'],
      brandColor: Color(0xFF00AA13),
      icon: Icons.payments_rounded,
      textKeywords: ['gopay', 'gojek', 'pt dompet anak bangsa'],
    ),
    SupportedBankEWallet(
      id: 'ovo',
      name: 'OVO',
      shortName: 'OVO',
      packageNames: ['ovo.id'],
      brandColor: Color(0xFF4C2A86),
      icon: Icons.wallet_rounded,
      textKeywords: ['ovo', 'visionet internasional'],
    ),
    SupportedBankEWallet(
      id: 'shopeepay',
      name: 'ShopeePay / Shopee',
      shortName: 'ShopeePay',
      packageNames: ['com.shopee.id'],
      brandColor: Color(0xFFEE4D2D),
      icon: Icons.shopping_bag_rounded,
      textKeywords: ['shopeepay', 'shopee', 'airpay'],
    ),
    SupportedBankEWallet(
      id: 'linkaja',
      name: 'LinkAja',
      shortName: 'LinkAja',
      packageNames: ['com.telkom.mwallet'],
      brandColor: Color(0xFFE31E24),
      icon: Icons.qr_code_2_rounded,
      textKeywords: ['linkaja', 'fintek karya nusantara'],
    ),
    SupportedBankEWallet(
      id: 'bca',
      name: 'BCA Mobile / myBCA',
      shortName: 'BCA',
      packageNames: ['com.bca', 'id.co.bca.mybca'],
      brandColor: Color(0xFF005DAA),
      icon: Icons.account_balance_rounded,
      textKeywords: ['bca', 'bank central asia', 'm-bca', 'mybca', 'klikbca'],
    ),
    SupportedBankEWallet(
      id: 'mandiri',
      name: 'Livin\' by Mandiri',
      shortName: 'Livin\' Mandiri',
      packageNames: ['id.co.mandiri.livin', 'id.co.bankmandiri.livin'],
      brandColor: Color(0xFF00387A),
      icon: Icons.account_balance_rounded,
      textKeywords: ['mandiri', 'livin', 'livin\' by mandiri', 'bank mandiri'],
    ),
    SupportedBankEWallet(
      id: 'bri',
      name: 'BRImo (Bank BRI)',
      shortName: 'BRImo',
      packageNames: ['id.co.bri.brimo'],
      brandColor: Color(0xFF00529C),
      icon: Icons.account_balance_rounded,
      textKeywords: ['brimo', 'bri', 'bank rakyat indonesia'],
    ),
    SupportedBankEWallet(
      id: 'bni',
      name: 'BNI Mobile Banking',
      shortName: 'BNI Mobile',
      packageNames: ['src.com.bni'],
      brandColor: Color(0xFFF15A22),
      icon: Icons.account_balance_rounded,
      textKeywords: ['bni', 'bni mobile', 'bank negara indonesia'],
    ),
    SupportedBankEWallet(
      id: 'bsi',
      name: 'BSI Mobile',
      shortName: 'BSI Mobile',
      packageNames: ['com.bsi.mobile'],
      brandColor: Color(0xFF00A29C),
      icon: Icons.account_balance_rounded,
      textKeywords: ['bsi', 'bsi mobile', 'bank syariah indonesia'],
    ),
    SupportedBankEWallet(
      id: 'seabank',
      name: 'SeaBank',
      shortName: 'SeaBank',
      packageNames: ['com.seabank.mobile'],
      brandColor: Color(0xFFFF5722),
      icon: Icons.account_balance_rounded,
      textKeywords: ['seabank', 'bank seabank indonesia'],
    ),
    SupportedBankEWallet(
      id: 'jago',
      name: 'Bank Jago',
      shortName: 'Bank Jago',
      packageNames: ['com.jago.digitalbanking'],
      brandColor: Color(0xFFFF7A00),
      icon: Icons.account_balance_rounded,
      textKeywords: ['jago', 'bank jago', 'kantong jago'],
    ),
  ];

  static List<String> getAllPackageNames() {
    return supportedList.expand((item) => item.packageNames).toList();
  }

  static SupportedBankEWallet? findByPackage(String packageName) {
    for (final item in supportedList) {
      if (item.matchesPackage(packageName)) {
        return item;
      }
    }
    return null;
  }

  static SupportedBankEWallet? findByText(String text) {
    for (final item in supportedList) {
      if (item.matchesText(text)) {
        return item;
      }
    }
    return null;
  }
}

class AutoParsedTransaction {
  final String rawText;
  final AutoRecordedSource sourceType;
  final String sourceApp;
  final String? packageName;
  final double amount;
  final TransactionType type;
  final String title;
  final String? merchantOrSender;
  final String categoryName;
  final DateTime date;
  final String? referenceId;
  final String? imagePath;

  const AutoParsedTransaction({
    required this.rawText,
    required this.sourceType,
    required this.sourceApp,
    this.packageName,
    required this.amount,
    required this.type,
    required this.title,
    this.merchantOrSender,
    required this.categoryName,
    required this.date,
    this.referenceId,
    this.imagePath,
  });

  Map<String, dynamic> toMap() => {
    'rawText': rawText,
    'sourceType': sourceType.name,
    'sourceApp': sourceApp,
    'packageName': packageName,
    'amount': amount,
    'type': type.name,
    'title': title,
    'merchantOrSender': merchantOrSender,
    'categoryName': categoryName,
    'date': date.toIso8601String(),
    'referenceId': referenceId,
    'imagePath': imagePath,
  };

  factory AutoParsedTransaction.fromMap(Map<dynamic, dynamic> map) {
    return AutoParsedTransaction(
      rawText: (map['rawText'] as String?) ?? '',
      sourceType: AutoRecordedSource.values.firstWhere(
        (e) => e.name == map['sourceType'],
        orElse: () => AutoRecordedSource.notification,
      ),
      sourceApp: (map['sourceApp'] as String?) ?? 'E-Wallet',
      packageName: map['packageName'] as String?,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      type: TransactionType.values.firstWhere(
        (e) => e.name == map['type'],
        orElse: () => TransactionType.expense,
      ),
      title: (map['title'] as String?) ?? 'Transaksi Otomatis',
      merchantOrSender: map['merchantOrSender'] as String?,
      categoryName: (map['categoryName'] as String?) ?? 'Lainnya (Pengeluaran)',
      date: map['date'] != null
          ? DateTime.tryParse(map['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      referenceId: map['referenceId'] as String?,
      imagePath: map['imagePath'] as String?,
    );
  }
}
