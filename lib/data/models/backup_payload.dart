import 'category_model.dart';
import 'transaction_model.dart';

/// Snapshot terstruktur data aplikasi milik satu akun.
///
/// Payload ini disimpan sebagai JSON di `BackupStore`, sehingga mudah
/// dipindahkan ke penyimpanan cloud apa pun tanpa mengubah logika Hive.
class BackupPayload {
  static const int schemaVersion = 1;

  final int version;
  final String userId;
  final DateTime createdAt;
  final List<TransactionModel> transactions;
  final List<CategoryModel> categories;
  final Map<String, dynamic> preferences;

  const BackupPayload({
    required this.userId,
    required this.createdAt,
    required this.transactions,
    required this.categories,
    required this.preferences,
    this.version = schemaVersion,
  });

  int get transactionCount => transactions.length;
  int get categoryCount => categories.length;

  Map<String, dynamic> toJson() {
    return {
      'version': version,
      'userId': userId,
      'createdAt': createdAt.toIso8601String(),
      'transactions': transactions.map((tx) => tx.toMap()).toList(),
      'categories': categories.map((category) => category.toMap()).toList(),
      'preferences': preferences,
    };
  }

  factory BackupPayload.fromJson(Map<String, dynamic> json) {
    final rawTransactions = json['transactions'];
    final rawCategories = json['categories'];
    final rawPreferences = json['preferences'];

    final transactions = <TransactionModel>[];
    if (rawTransactions is List) {
      for (final item in rawTransactions) {
        if (item is Map) {
          transactions.add(
            TransactionModel.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final categories = <CategoryModel>[];
    if (rawCategories is List) {
      for (final item in rawCategories) {
        if (item is Map) {
          categories.add(
            CategoryModel.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final preferences = <String, dynamic>{};
    if (rawPreferences is Map) {
      for (final entry in rawPreferences.entries) {
        preferences[entry.key.toString()] = entry.value;
      }
    }

    return BackupPayload(
      version: (json['version'] as num?)?.toInt() ?? schemaVersion,
      userId: json['userId'] as String,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      transactions: transactions,
      categories: categories,
      preferences: preferences,
    );
  }
}

/// Informasi ringkas backup terakhir untuk sebuah akun.
class BackupMetadata {
  final String userId;
  final DateTime lastBackupAt;
  final int transactionCount;
  final int categoryCount;
  final int sizeBytes;

  const BackupMetadata({
    required this.userId,
    required this.lastBackupAt,
    required this.transactionCount,
    required this.categoryCount,
    required this.sizeBytes,
  });

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'lastBackupAt': lastBackupAt.toIso8601String(),
      'transactionCount': transactionCount,
      'categoryCount': categoryCount,
      'sizeBytes': sizeBytes,
    };
  }

  factory BackupMetadata.fromMap(Map<String, dynamic> map) {
    return BackupMetadata(
      userId: map['userId'] as String,
      lastBackupAt:
          DateTime.tryParse(map['lastBackupAt'] as String? ?? '') ??
          DateTime.now(),
      transactionCount: (map['transactionCount'] as num?)?.toInt() ?? 0,
      categoryCount: (map['categoryCount'] as num?)?.toInt() ?? 0,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}
