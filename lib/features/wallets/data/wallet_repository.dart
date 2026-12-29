import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/wallet.dart';

/// SQLite repository for wallets and computed wallet balances.
class WalletRepository {
  WalletRepository(this._db);

  final Database _db;
  static const _uuid = Uuid();

  static const String _balanceSelect = '''
    SELECT
      w.id,
      w.name,
      w.kind,
      w.initial_balance,
      w.is_archived,
      w.sort_order,
      w.created_at,
      w.initial_balance
        + COALESCE((SELECT SUM(t.amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'income'), 0)
        - COALESCE((SELECT SUM(t.amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'expense'), 0)
        - COALESCE((SELECT SUM(t.amount) FROM transactions t WHERE t.wallet_id = w.id AND t.type = 'transfer'), 0)
        + COALESCE((SELECT SUM(t.amount) FROM transactions t WHERE t.to_wallet_id = w.id AND t.type = 'transfer'), 0)
        AS balance
    FROM wallets w
  ''';

  Future<List<Wallet>> getWallets({bool includeArchived = false}) async {
    final whereClause = includeArchived ? '' : 'WHERE w.is_archived = 0';
    final rows = await _db.rawQuery(
      '$_balanceSelect $whereClause ORDER BY w.sort_order ASC, w.created_at ASC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<Wallet?> getWalletById(String id) async {
    final rows = await _db.rawQuery(
      '$_balanceSelect WHERE w.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  Future<Wallet> createWallet({
    required String name,
    required String kind,
    int initialBalance = 0,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Wallet name cannot be empty');
    }

    final maxOrderRows = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM wallets',
    );
    final nextSortOrder = (maxOrderRows.first['max_order'] as int) + 1;
    final now = DateTime.now();
    final id = _uuid.v4();

    await _db.insert('wallets', {
      'id': id,
      'name': trimmedName,
      'kind': kind,
      'initial_balance': initialBalance,
      'is_archived': 0,
      'sort_order': nextSortOrder,
      'created_at': now.millisecondsSinceEpoch,
    });

    return Wallet(
      id: id,
      name: trimmedName,
      kind: kind,
      initialBalance: initialBalance,
      isArchived: false,
      sortOrder: nextSortOrder,
      createdAt: now,
      balance: initialBalance,
    );
  }

  Future<void> updateWallet({
    required String id,
    required String name,
    required String kind,
    required int initialBalance,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Wallet name cannot be empty');
    }

    await _db.update(
      'wallets',
      {
        'name': trimmedName,
        'kind': kind,
        'initial_balance': initialBalance,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> archiveWallet(String id, bool archived) async {
    await _db.update(
      'wallets',
      {'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> getArchivedNonZeroBalance() async {
    final wallets = await getWallets(includeArchived: true);
    var total = 0;
    for (final wallet in wallets) {
      if (wallet.isArchived) {
        total += wallet.balance;
      }
    }
    return total;
  }

  static Wallet _fromRow(Map<String, Object?> row) {
    return Wallet(
      id: row['id'] as String,
      name: row['name'] as String,
      kind: row['kind'] as String,
      initialBalance: row['initial_balance'] as int,
      isArchived: (row['is_archived'] as int) == 1,
      sortOrder: row['sort_order'] as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      balance: (row['balance'] as num?)?.toInt() ?? 0,
    );
  }
}
