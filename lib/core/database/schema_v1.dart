import 'package:sqflite/sqflite.dart';

/// SQLite schema definition and initial seed data for Klippy v1.
abstract final class SchemaV1 {
  static const int version = 1;

  static Future<void> createTables(Database db) async {
    await db.execute('''
      CREATE TABLE wallets (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        kind TEXT NOT NULL,
        initial_balance INTEGER NOT NULL DEFAULT 0,
        is_archived INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE categories (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('expense', 'income')),
        icon_key TEXT NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE category_keywords (
        id TEXT PRIMARY KEY,
        category_id TEXT NOT NULL REFERENCES categories(id) ON DELETE CASCADE,
        keyword TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        wallet_id TEXT NOT NULL REFERENCES wallets(id),
        to_wallet_id TEXT NULL REFERENCES wallets(id),
        category_id TEXT NULL REFERENCES categories(id) ON DELETE SET NULL,
        type TEXT NOT NULL CHECK(type IN ('expense', 'income', 'transfer')),
        amount INTEGER NOT NULL CHECK(amount > 0),
        title TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        occurred_at INTEGER NOT NULL,
        source TEXT NOT NULL,
        import_batch_id TEXT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        CHECK(type != 'transfer' OR (to_wallet_id IS NOT NULL AND to_wallet_id != wallet_id))
      )
    ''');

    await db.execute('''
      CREATE TABLE preferences (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_transactions_occurred_at ON transactions(occurred_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_wallet_id ON transactions(wallet_id)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_to_wallet_id ON transactions(to_wallet_id)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_category_id ON transactions(category_id)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_dedup ON transactions(amount, type, occurred_at)',
    );
  }

  static Future<void> seedInitialData(Database db) async {
    final batch = db.batch();

    const categories = [
      (
        id: 'cat-exp-food',
        name: 'Makanan',
        type: 'expense',
        iconKey: 'food',
        sortOrder: 0,
      ),
      (
        id: 'cat-exp-snack',
        name: 'Jajan & Minuman',
        type: 'expense',
        iconKey: 'drink',
        sortOrder: 1,
      ),
      (
        id: 'cat-exp-shopping',
        name: 'Belanja',
        type: 'expense',
        iconKey: 'shopping',
        sortOrder: 2,
      ),
      (
        id: 'cat-exp-transport',
        name: 'Transport',
        type: 'expense',
        iconKey: 'transport',
        sortOrder: 3,
      ),
      (
        id: 'cat-exp-bills',
        name: 'Tagihan',
        type: 'expense',
        iconKey: 'bills',
        sortOrder: 4,
      ),
      (
        id: 'cat-exp-entertainment',
        name: 'Hiburan',
        type: 'expense',
        iconKey: 'entertainment',
        sortOrder: 5,
      ),
      (
        id: 'cat-exp-health',
        name: 'Kesehatan',
        type: 'expense',
        iconKey: 'health',
        sortOrder: 6,
      ),
      (
        id: 'cat-exp-education',
        name: 'Pendidikan',
        type: 'expense',
        iconKey: 'education',
        sortOrder: 7,
      ),
      (
        id: 'cat-exp-other',
        name: 'Lainnya',
        type: 'expense',
        iconKey: 'other',
        sortOrder: 8,
      ),
      (
        id: 'cat-inc-salary',
        name: 'Gaji',
        type: 'income',
        iconKey: 'salary',
        sortOrder: 0,
      ),
      (
        id: 'cat-inc-bonus',
        name: 'Bonus',
        type: 'income',
        iconKey: 'bonus',
        sortOrder: 1,
      ),
      (
        id: 'cat-inc-refund',
        name: 'Refund',
        type: 'income',
        iconKey: 'refund',
        sortOrder: 2,
      ),
      (
        id: 'cat-inc-transfer',
        name: 'Transfer Masuk',
        type: 'income',
        iconKey: 'transfer',
        sortOrder: 3,
      ),
      (
        id: 'cat-inc-other',
        name: 'Lainnya',
        type: 'income',
        iconKey: 'other',
        sortOrder: 4,
      ),
    ];

    for (final c in categories) {
      batch.insert('categories', {
        'id': c.id,
        'name': c.name,
        'type': c.type,
        'icon_key': c.iconKey,
        'is_default': 1,
        'sort_order': c.sortOrder,
      });
    }

    const keywordsByCategory = <String, List<String>>{
      'cat-exp-food': [
        'warung',
        'resto',
        'gofood',
        'grabfood',
        'shopeefood',
        'makan',
        'warteg',
        'bakso',
        'nasi',
        'soto',
        'bubur',
        'mie',
      ],
      'cat-exp-snack': [
        'jajan',
        'minum',
        'kopi',
        'cafe',
        'kafe',
        'starbucks',
        'bakery',
        'mixue',
        'chatime',
        'boba',
        'es teh',
        'matcha',
        'janji jiwa',
        'kenangan',
        'fore',
        'tomoro',
        'haus',
        'snack',
        'martabak',
        'gorengan',
        'donat',
        'roti',
        'cimory',
      ],
      'cat-exp-shopping': [
        'indomaret',
        'alfamart',
        'alfamidi',
        'tokopedia',
        'shopee',
        'lazada',
        'blibli',
        'superindo',
        'hypermart',
        'belanja',
        'minimarket',
        'uniqlo',
      ],
      'cat-exp-transport': [
        'goride',
        'gocar',
        'grab',
        'gojek',
        'mrt',
        'krl',
        'lrt',
        'transjakarta',
        'bensin',
        'pertamina',
        'shell',
        'parkir',
        'tol',
        'etoll',
        'bluebird',
        'maxim',
        'kai',
      ],
      'cat-exp-bills': [
        'pln',
        'pdam',
        'telkomsel',
        'indihome',
        'bpjs',
        'listrik',
        'internet',
        'pulsa',
        'token',
        'indosat',
        'smartfren',
        'tagihan',
        'wifi',
        'pbb',
        'cicilan',
      ],
      'cat-exp-entertainment': [
        'netflix',
        'spotify',
        'bioskop',
        'cgv',
        'xxi',
        'steam',
        'youtube',
        'disney',
        'game',
        'cinema',
        'konser',
      ],
      'cat-exp-health': [
        'apotek',
        'rumah sakit',
        'klinik',
        'kimia farma',
        'guardian',
        'halodoc',
        'alodokter',
        'dokter',
        'obat',
      ],
      'cat-exp-education': [
        'buku',
        'kuliah',
        'kursus',
        'gramedia',
        'sekolah',
        'spp',
        'udemy',
        'coursera',
        'seminar',
      ],
      'cat-inc-salary': ['gaji', 'payroll', 'salary', 'upah', 'honor'],
      'cat-inc-bonus': ['bonus', 'thr', 'insentif', 'komisi'],
      'cat-inc-refund': ['refund', 'cashback', 'pengembalian', 'reversal'],
      'cat-inc-transfer': [
        'transfer masuk',
        'top up masuk',
        'setor tunai',
        'terima transfer',
      ],
    };

    var keywordIndex = 0;
    for (final entry in keywordsByCategory.entries) {
      for (final keyword in entry.value) {
        batch.insert('category_keywords', {
          'id': 'kw-${keywordIndex++}',
          'category_id': entry.key,
          'keyword': keyword,
        });
      }
    }

    await batch.commit(noResult: true);
  }

  /// Idempotent v1 -> v2 seed migration adding the default `Jajan & Minuman`
  /// category and moving cafe/drink keywords out of `Makanan`.
  static Future<void> seedSnackCategoryMigration(Database db) async {
    const snackId = 'cat-exp-snack';
    const snackKeywords = [
      'jajan',
      'minum',
      'kopi',
      'cafe',
      'kafe',
      'starbucks',
      'bakery',
      'mixue',
      'chatime',
      'boba',
      'es teh',
      'matcha',
      'janji jiwa',
      'kenangan',
      'fore',
      'tomoro',
      'haus',
      'snack',
      'martabak',
      'gorengan',
      'donat',
      'roti',
      'cimory',
    ];

    final existing = await db.query(
      'categories',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [snackId],
      limit: 1,
    );
    if (existing.isNotEmpty) return;

    await db.transaction((txn) async {
      await txn.rawUpdate('''
        UPDATE categories
        SET sort_order = sort_order + 1
        WHERE type = 'expense'
          AND is_default = 1
          AND id != 'cat-exp-food'
          AND id != ?
      ''', [snackId]);

      await txn.insert(
        'categories',
        {
          'id': snackId,
          'name': 'Jajan & Minuman',
          'type': 'expense',
          'icon_key': 'drink',
          'is_default': 1,
          'sort_order': 1,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );

      final existingSnackKws = await txn.query(
        'category_keywords',
        columns: ['keyword'],
        where: 'category_id = ?',
        whereArgs: [snackId],
      );
      final present = existingSnackKws
          .map((row) => (row['keyword'] as String).toLowerCase())
          .toSet();

      for (final kw in snackKeywords) {
        await txn.update(
          'category_keywords',
          {'category_id': snackId},
          where: 'category_id = ? AND LOWER(keyword) = ?',
          whereArgs: ['cat-exp-food', kw],
        );

        final alreadyMoved = await txn.query(
          'category_keywords',
          columns: ['id'],
          where: 'category_id = ? AND LOWER(keyword) = ?',
          whereArgs: [snackId, kw],
          limit: 1,
        );
        if (alreadyMoved.isEmpty && !present.contains(kw)) {
          await txn.insert(
            'category_keywords',
            {
              'id': 'kw-snack-${kw.replaceAll(' ', '-')}',
              'category_id': snackId,
              'keyword': kw,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      }
    });
  }
}
