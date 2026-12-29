import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'schema_v1.dart';

/// Raised when an imported backup JSON file or string is malformed or unsafe
/// to restore into the Klippy SQLite database.
class BackupFormatException implements Exception {
  const BackupFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum RestoreMode {
  /// Clears existing database rows and restores the exact backup snapshot.
  replace,

  /// Keeps existing rows and inserts only backup rows whose IDs do not exist.
  merge,
}

class BackupPayload {
  const BackupPayload({
    required this.schemaVersion,
    required this.exportedAt,
    required this.wallets,
    required this.categories,
    required this.categoryKeywords,
    required this.transactions,
    required this.preferences,
  });

  final int schemaVersion;
  final DateTime exportedAt;
  final List<Map<String, Object?>> wallets;
  final List<Map<String, Object?>> categories;
  final List<Map<String, Object?>> categoryKeywords;
  final List<Map<String, Object?>> transactions;
  final List<Map<String, Object?>> preferences;

  int get walletCount => wallets.length;
  int get categoryCount => categories.length;
  int get keywordCount => categoryKeywords.length;
  int get transactionCount => transactions.length;

  Map<String, Object?> toJsonMap() {
    return {
      'app': BackupService.appIdentifier,
      'schemaVersion': schemaVersion,
      'exportedAt': exportedAt.toIso8601String(),
      'data': {
        'wallets': wallets,
        'categories': categories,
        'category_keywords': categoryKeywords,
        'transactions': transactions,
        'preferences': preferences,
      },
    };
  }
}

class RestoreResult {
  const RestoreResult({
    required this.mode,
    required this.walletsCount,
    required this.categoriesCount,
    required this.keywordsCount,
    required this.transactionsCount,
  });

  final RestoreMode mode;
  final int walletsCount;
  final int categoriesCount;
  final int keywordsCount;
  final int transactionsCount;
}

/// Exports and atomically restores the entire local SQLite database as a
/// versioned JSON backup suitable for phone transfers or factory resets.
class BackupService {
  const BackupService(this.db);

  static const String appIdentifier = 'klippy';

  final Database db;

  Future<BackupPayload> exportPayload({DateTime? now}) async {
    return db.transaction((txn) async {
      final wallets = await txn.query('wallets', orderBy: 'sort_order ASC, created_at ASC');
      final categories = await txn.query('categories', orderBy: 'type ASC, sort_order ASC');
      final keywords = await txn.query('category_keywords', orderBy: 'category_id ASC, keyword ASC');
      final transactions = await txn.query('transactions', orderBy: 'occurred_at DESC, created_at DESC');
      final preferences = await txn.query('preferences', orderBy: 'key ASC');

      return BackupPayload(
        schemaVersion: SchemaV1.version,
        exportedAt: now ?? DateTime.now(),
        wallets: wallets.map(_copyMap).toList(growable: false),
        categories: categories.map(_copyMap).toList(growable: false),
        categoryKeywords: keywords.map(_copyMap).toList(growable: false),
        transactions: transactions.map(_copyMap).toList(growable: false),
        preferences: preferences.map(_copyMap).toList(growable: false),
      );
    });
  }

  Future<String> exportJson({bool pretty = true, DateTime? now}) async {
    final payload = await exportPayload(now: now);
    final encoder = pretty ? const JsonEncoder.withIndent('  ') : const JsonEncoder();
    return encoder.convert(payload.toJsonMap());
  }

  /// Parses and validates a Klippy JSON backup without touching the database.
  BackupPayload parseAndValidate(String jsonString) {
    final trimmed = jsonString.trim();
    if (trimmed.isEmpty) {
      throw const BackupFormatException('Teks backup kosong.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } on FormatException {
      throw const BackupFormatException('Format JSON tidak valid.');
    }

    if (decoded is! Map<String, Object?>) {
      throw const BackupFormatException('Struktur file backup tidak dikenali.');
    }

    if (decoded['app'] != appIdentifier) {
      throw const BackupFormatException('File ini bukan backup Klippy.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int || schemaVersion < 1 || schemaVersion > SchemaV1.version) {
      throw BackupFormatException(
        'Versi backup ($schemaVersion) tidak didukung oleh aplikasi ini.',
      );
    }

    final rawExportedAt = decoded['exportedAt'];
    final exportedAt = rawExportedAt is String
        ? (DateTime.tryParse(rawExportedAt) ?? DateTime.now())
        : DateTime.now();

    final data = decoded['data'];
    if (data is! Map<String, Object?>) {
      throw const BackupFormatException('Bagian data pada backup tidak ditemukan.');
    }

    final wallets = _readTableList(data, 'wallets');
    final categories = _readTableList(data, 'categories');
    final keywords = _readTableList(data, 'category_keywords');
    final transactions = _readTableList(data, 'transactions');
    final preferences = _readTableList(data, 'preferences');

    final walletIds = <String>{};
    for (final w in wallets) {
      final id = _requireString(w, 'id', 'wallets');
      _requireString(w, 'name', 'wallets');
      _requireString(w, 'kind', 'wallets');
      walletIds.add(id);
    }

    final categoryIds = <String>{};
    for (final c in categories) {
      final id = _requireString(c, 'id', 'categories');
      _requireString(c, 'name', 'categories');
      final type = _requireString(c, 'type', 'categories');
      if (type != 'expense' && type != 'income') {
        throw BackupFormatException('Tipe kategori "$type" tidak valid.');
      }
      _requireString(c, 'icon_key', 'categories');
      categoryIds.add(id);
    }

    for (final kw in keywords) {
      _requireString(kw, 'id', 'category_keywords');
      final catId = _requireString(kw, 'category_id', 'category_keywords');
      _requireString(kw, 'keyword', 'category_keywords');
      if (!categoryIds.contains(catId)) {
        throw BackupFormatException(
          'Kata kunci merujuk kategori yang tidak ada ($catId).',
        );
      }
    }

    for (final tx in transactions) {
      _requireString(tx, 'id', 'transactions');
      final walletId = _requireString(tx, 'wallet_id', 'transactions');
      if (!walletIds.contains(walletId)) {
        throw BackupFormatException(
          'Transaksi merujuk dompet yang tidak ada ($walletId).',
        );
      }

      final type = _requireString(tx, 'type', 'transactions');
      if (type != 'expense' && type != 'income' && type != 'transfer') {
        throw BackupFormatException('Tipe transaksi "$type" tidak valid.');
      }

      final toWalletId = tx['to_wallet_id'];
      if (type == 'transfer') {
        if (toWalletId is! String || toWalletId.isEmpty || toWalletId == walletId) {
          throw const BackupFormatException(
            'Transaksi transfer memiliki dompet tujuan yang tidak valid.',
          );
        }
        if (!walletIds.contains(toWalletId)) {
          throw BackupFormatException(
            'Transfer merujuk dompet tujuan yang tidak ada ($toWalletId).',
          );
        }
      }

      final categoryId = tx['category_id'];
      if (categoryId != null) {
        if (categoryId is! String || !categoryIds.contains(categoryId)) {
          throw BackupFormatException(
            'Transaksi merujuk kategori yang tidak ada ($categoryId).',
          );
        }
      }

      final amount = tx['amount'];
      if (amount is! int || amount <= 0) {
        throw BackupFormatException(
          'Nominal transaksi harus bilangan bulat lebih dari 0 (ditemukan: $amount).',
        );
      }

      _requireString(tx, 'title', 'transactions');
      _requireInt(tx, 'occurred_at', 'transactions');
      _requireString(tx, 'source', 'transactions');
      _requireInt(tx, 'created_at', 'transactions');
      _requireInt(tx, 'updated_at', 'transactions');
    }

    for (final pref in preferences) {
      _requireString(pref, 'key', 'preferences');
      _requireString(pref, 'value', 'preferences');
    }

    return BackupPayload(
      schemaVersion: schemaVersion,
      exportedAt: exportedAt,
      wallets: wallets,
      categories: categories,
      categoryKeywords: keywords,
      transactions: transactions,
      preferences: preferences,
    );
  }

  /// Restores [payload] atomically inside a single SQLite transaction.
  Future<RestoreResult> restore(
    BackupPayload payload, {
    required RestoreMode mode,
  }) async {
    return db.transaction((txn) async {
      final algorithm = mode == RestoreMode.replace
          ? ConflictAlgorithm.replace
          : ConflictAlgorithm.ignore;

      if (mode == RestoreMode.replace) {
        // Delete child tables before parent tables to satisfy FK constraints.
        await txn.delete('transactions');
        await txn.delete('category_keywords');
        await txn.delete('categories');
        await txn.delete('wallets');
        await txn.delete('preferences');
      }

      var walletsCount = 0;
      for (final row in payload.wallets) {
        final id = await txn.insert('wallets', row, conflictAlgorithm: algorithm);
        if (id != 0) walletsCount++;
      }

      var categoriesCount = 0;
      for (final row in payload.categories) {
        final id = await txn.insert('categories', row, conflictAlgorithm: algorithm);
        if (id != 0) categoriesCount++;
      }

      var keywordsCount = 0;
      for (final row in payload.categoryKeywords) {
        final id = await txn.insert(
          'category_keywords',
          row,
          conflictAlgorithm: algorithm,
        );
        if (id != 0) keywordsCount++;
      }

      var transactionsCount = 0;
      for (final row in payload.transactions) {
        final id = await txn.insert(
          'transactions',
          row,
          conflictAlgorithm: algorithm,
        );
        if (id != 0) transactionsCount++;
      }

      for (final row in payload.preferences) {
        await txn.insert('preferences', row, conflictAlgorithm: algorithm);
      }

      return RestoreResult(
        mode: mode,
        walletsCount: walletsCount,
        categoriesCount: categoriesCount,
        keywordsCount: keywordsCount,
        transactionsCount: transactionsCount,
      );
    });
  }

  static Map<String, Object?> _copyMap(Map<String, Object?> row) {
    return Map<String, Object?>.from(row);
  }

  static List<Map<String, Object?>> _readTableList(
    Map<String, Object?> data,
    String table,
  ) {
    final raw = data[table];
    if (raw is! List) {
      throw BackupFormatException('Daftar "$table" pada backup tidak valid.');
    }
    return raw.map((item) {
      if (item is! Map<String, Object?>) {
        throw BackupFormatException('Baris pada "$table" tidak valid.');
      }
      return Map<String, Object?>.from(item);
    }).toList(growable: false);
  }

  static String _requireString(
    Map<String, Object?> row,
    String key,
    String table,
  ) {
    final value = row[key];
    if (value is! String || value.isEmpty) {
      throw BackupFormatException(
        'Kolom "$key" pada "$table" wajib berupa teks.',
      );
    }
    return value;
  }

  static int _requireInt(
    Map<String, Object?> row,
    String key,
    String table,
  ) {
    final value = row[key];
    if (value is! int) {
      throw BackupFormatException(
        'Kolom "$key" pada "$table" wajib berupa angka.',
      );
    }
    return value;
  }
}
