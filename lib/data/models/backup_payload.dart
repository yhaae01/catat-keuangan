import 'category_model.dart';
import 'transaction_model.dart';

/// Snapshot terstruktur data aplikasi.
///
/// Payload yang disimpan sebagai snapshot akun selalu memiliki [userId].
/// Payload hasil ekspor file dapat memiliki `userId` null bila dibuat tanpa
/// login, sehingga file tetap bisa dipakai untuk memindahkan data lokal.
class BackupPayload {
  static const int schemaVersion = 2;

  final int version;
  final String? userId;
  final DateTime exportedAt;
  final List<TransactionModel> transactions;
  final List<CategoryModel> categories;
  final Map<String, dynamic> preferences;

  const BackupPayload({
    required this.exportedAt,
    required this.transactions,
    required this.categories,
    required this.preferences,
    this.userId,
    this.version = schemaVersion,
  });

  int get transactionCount => transactions.length;
  int get categoryCount => categories.length;

  Map<String, dynamic> toJson() {
    final json = <String, dynamic>{
      'version': version,
      'exportedAt': exportedAt.toIso8601String(),
      'transactions': transactions.map((tx) => tx.toMap()).toList(),
      'categories': categories.map((category) => category.toMap()).toList(),
      'preferences': preferences,
    };

    final normalizedUserId = userId?.trim();
    if (normalizedUserId != null && normalizedUserId.isNotEmpty) {
      json['userId'] = normalizedUserId;
    }
    return json;
  }

  factory BackupPayload.fromJson(Map<String, dynamic> json) {
    final rawTransactions = json['transactions'];
    final rawCategories = json['categories'];
    final rawPreferences = json['preferences'];
    final rawUserId = json['userId'];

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

    // `createdAt` dibaca untuk kompatibilitas dengan backup versi pertama.
    final rawExportedAt = json['exportedAt'] ?? json['createdAt'];

    return BackupPayload(
      version: (json['version'] as num?)?.toInt() ?? schemaVersion,
      userId: rawUserId is String && rawUserId.trim().isNotEmpty
          ? rawUserId
          : null,
      exportedAt:
          DateTime.tryParse(rawExportedAt as String? ?? '') ?? DateTime.now(),
      transactions: transactions,
      categories: categories,
      preferences: preferences,
    );
  }
}

/// Informasi ringkas backup snapshot terakhir untuk sebuah akun.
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
