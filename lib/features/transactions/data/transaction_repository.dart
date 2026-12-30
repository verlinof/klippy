import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/utils/csv_exporter.dart';
import '../../reports/domain/report_summary.dart';
import '../domain/transaction_filter.dart';
import '../domain/transaction_item.dart';

/// SQLite repository for transactions, batch OCR imports, reports, and CSV
/// export rows.
class TransactionRepository {
  TransactionRepository(this._db);

  final Database _db;
  static const _uuid = Uuid();

  static const String _joinedSelect = '''
    SELECT
      t.id,
      t.wallet_id,
      t.to_wallet_id,
      t.category_id,
      t.type,
      t.amount,
      t.title,
      t.note,
      t.occurred_at,
      t.source,
      t.import_batch_id,
      t.created_at,
      t.updated_at,
      w.name AS wallet_name,
      tw.name AS to_wallet_name,
      c.name AS category_name,
      c.icon_key AS category_icon_key
    FROM transactions t
    LEFT JOIN wallets w ON w.id = t.wallet_id
    LEFT JOIN wallets tw ON tw.id = t.to_wallet_id
    LEFT JOIN categories c ON c.id = t.category_id
  ''';

  Future<List<TransactionItem>> getTransactions(
    TransactionFilter filter,
  ) async {
    final conditions = <String>[];
    final args = <Object?>[];

    if (filter.month != null) {
      final (startMs, endMs) = _monthBoundsMs(filter.month!);
      conditions.add('t.occurred_at >= ? AND t.occurred_at < ?');
      args.add(startMs);
      args.add(endMs);
    }

    if (filter.walletId != null && filter.walletId!.isNotEmpty) {
      conditions.add('(t.wallet_id = ? OR t.to_wallet_id = ?)');
      args.add(filter.walletId);
      args.add(filter.walletId);
    }

    if (filter.categoryId != null && filter.categoryId!.isNotEmpty) {
      conditions.add('t.category_id = ?');
      args.add(filter.categoryId);
    }

    if (filter.type != null && filter.type!.isNotEmpty) {
      conditions.add('t.type = ?');
      args.add(filter.type);
    }

    final rawQuery = filter.query?.trim();
    if (rawQuery != null && rawQuery.isNotEmpty) {
      final escaped = _escapeLike(rawQuery.toLowerCase());
      conditions.add(
        "(LOWER(t.title) LIKE ? ESCAPE '\\' OR LOWER(t.note) LIKE ? ESCAPE '\\')",
      );
      args.add('%$escaped%');
      args.add('%$escaped%');
    }

    final whereClause =
        conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await _db.rawQuery(
      '$_joinedSelect $whereClause ORDER BY t.occurred_at DESC, t.created_at DESC',
      args,
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<TransactionItem>> getRecent({
    int limit = 20,
    DateTime? month,
  }) async {
    final whereClause =
        month != null ? 'WHERE t.occurred_at >= ? AND t.occurred_at < ?' : '';
    final args = <Object?>[
      if (month != null) ...() {
        final (startMs, endMs) = _monthBoundsMs(month);
        return [startMs, endMs];
      }(),
      limit,
    ];
    final rows = await _db.rawQuery(
      '$_joinedSelect $whereClause ORDER BY t.occurred_at DESC, t.created_at DESC LIMIT ?',
      args,
    );
    return rows.map(_fromRow).toList();
  }

  Future<List<TransactionItem>> getExistingRefsRaw({String? walletId}) async {
    if (walletId != null && walletId.isNotEmpty) {
      final rows = await _db.rawQuery(
        '$_joinedSelect WHERE t.wallet_id = ? OR t.to_wallet_id = ? ORDER BY t.occurred_at DESC',
        [walletId, walletId],
      );
      return rows.map(_fromRow).toList();
    }

    final rows = await _db.rawQuery(
      '$_joinedSelect ORDER BY t.occurred_at DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<TransactionItem> createTransaction(TransactionDraft draft) async {
    _validate(
      type: draft.type,
      amount: draft.amount,
      walletId: draft.walletId,
      toWalletId: draft.toWalletId,
    );

    final id = _uuid.v4();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final isTransfer = draft.type == 'transfer';

    await _db.insert('transactions', {
      'id': id,
      'wallet_id': draft.walletId,
      'to_wallet_id': isTransfer ? draft.toWalletId : null,
      'category_id': isTransfer ? null : draft.categoryId,
      'type': draft.type,
      'amount': draft.amount,
      'title': draft.title.trim(),
      'note': draft.note.trim(),
      'occurred_at': draft.occurredAt.millisecondsSinceEpoch,
      'source': draft.source,
      'import_batch_id': null,
      'created_at': nowMs,
      'updated_at': nowMs,
    });

    return (await _getById(id))!;
  }

  Future<int> insertBatch(
    List<TransactionDraft> drafts, {
    required String importBatchId,
  }) async {
    if (drafts.isEmpty) return 0;

    for (final draft in drafts) {
      _validate(
        type: draft.type,
        amount: draft.amount,
        walletId: draft.walletId,
        toWalletId: draft.toWalletId,
      );
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final draft in drafts) {
        final isTransfer = draft.type == 'transfer';
        batch.insert('transactions', {
          'id': _uuid.v4(),
          'wallet_id': draft.walletId,
          'to_wallet_id': isTransfer ? draft.toWalletId : null,
          'category_id': isTransfer ? null : draft.categoryId,
          'type': draft.type,
          'amount': draft.amount,
          'title': draft.title.trim(),
          'note': draft.note.trim(),
          'occurred_at': draft.occurredAt.millisecondsSinceEpoch,
          'source': draft.source,
          'import_batch_id': importBatchId,
          'created_at': nowMs,
          'updated_at': nowMs,
        });
      }
      await batch.commit(noResult: true);
    });

    return drafts.length;
  }

  Future<void> updateTransaction(TransactionItem item) async {
    _validate(
      type: item.type,
      amount: item.amount,
      walletId: item.walletId,
      toWalletId: item.toWalletId,
    );

    final isTransfer = item.type == 'transfer';
    await _db.update(
      'transactions',
      {
        'wallet_id': item.walletId,
        'to_wallet_id': isTransfer ? item.toWalletId : null,
        'category_id': isTransfer ? null : item.categoryId,
        'type': item.type,
        'amount': item.amount,
        'title': item.title.trim(),
        'note': item.note.trim(),
        'occurred_at': item.occurredAt.millisecondsSinceEpoch,
        'source': item.source,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [item.id],
    );
  }

  Future<void> deleteTransaction(String id) async {
    await _db.delete(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> restoreTransaction(TransactionItem item) async {
    _validate(
      type: item.type,
      amount: item.amount,
      walletId: item.walletId,
      toWalletId: item.toWalletId,
    );

    final isTransfer = item.type == 'transfer';
    await _db.insert(
      'transactions',
      {
        'id': item.id,
        'wallet_id': item.walletId,
        'to_wallet_id': isTransfer ? item.toWalletId : null,
        'category_id': isTransfer ? null : item.categoryId,
        'type': item.type,
        'amount': item.amount,
        'title': item.title.trim(),
        'note': item.note.trim(),
        'occurred_at': item.occurredAt.millisecondsSinceEpoch,
        'source': item.source,
        'import_batch_id': item.importBatchId,
        'created_at': item.createdAt.millisecondsSinceEpoch,
        'updated_at': item.updatedAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<MonthlySummary> getMonthlySummary(DateTime month) async {
    final (startMs, endMs) = _monthBoundsMs(month);

    final totalsRows = await _db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END), 0) AS total_income,
        COALESCE(SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END), 0) AS total_expense
      FROM transactions
      WHERE occurred_at >= ? AND occurred_at < ?
        AND type IN ('income', 'expense')
      ''',
      [startMs, endMs],
    );

    final income = (totalsRows.first['total_income'] as num?)?.toInt() ?? 0;
    final expense = (totalsRows.first['total_expense'] as num?)?.toInt() ?? 0;

    final breakdownRows = await _db.rawQuery(
      '''
      SELECT
        COALESCE(t.category_id, '') AS category_id,
        COALESCE(c.name, 'Lainnya') AS category_name,
        COALESCE(c.icon_key, 'other') AS icon_key,
        SUM(t.amount) AS total_amount
      FROM transactions t
      LEFT JOIN categories c ON c.id = t.category_id
      WHERE t.occurred_at >= ? AND t.occurred_at < ?
        AND t.type = 'expense'
      GROUP BY COALESCE(t.category_id, ''), COALESCE(c.name, 'Lainnya'), COALESCE(c.icon_key, 'other')
      ORDER BY total_amount DESC, category_name ASC
      ''',
      [startMs, endMs],
    );

    final breakdown = breakdownRows.map((row) {
      final amount = (row['total_amount'] as num?)?.toInt() ?? 0;
      return CategoryBreakdown(
        categoryId: row['category_id'] as String,
        categoryName: row['category_name'] as String,
        iconKey: row['icon_key'] as String,
        amount: amount,
        share: expense > 0 ? amount / expense : 0.0,
      );
    }).toList();

    return MonthlySummary(
      income: income,
      expense: expense,
      net: income - expense,
      categoryBreakdown: breakdown,
    );
  }

  Future<List<CsvExportRow>> getExportRows({DateTime? month}) async {
    final whereClause =
        month != null ? 'WHERE t.occurred_at >= ? AND t.occurred_at < ?' : '';
    final args = month != null
        ? (() {
            final (startMs, endMs) = _monthBoundsMs(month);
            return <Object?>[startMs, endMs];
          })()
        : const <Object?>[];

    final rows = await _db.rawQuery(
      '$_joinedSelect $whereClause ORDER BY t.occurred_at ASC, t.created_at ASC',
      args,
    );

    return rows.map((row) {
      final item = _fromRow(row);
      final categoryLabel = item.type == 'transfer'
          ? 'Transfer'
          : (item.categoryName ?? 'Lainnya');
      return CsvExportRow(
        date: item.occurredAt,
        type: item.type,
        wallet: item.walletName ?? '',
        toWallet: item.toWalletName,
        category: categoryLabel,
        title: item.title,
        amount: item.amount,
        source: item.source,
        note: item.note,
      );
    }).toList();
  }

  Future<TransactionItem?> _getById(String id) async {
    final rows = await _db.rawQuery(
      '$_joinedSelect WHERE t.id = ? LIMIT 1',
      [id],
    );
    if (rows.isEmpty) return null;
    return _fromRow(rows.first);
  }

  static void _validate({
    required String type,
    required int amount,
    required String walletId,
    required String? toWalletId,
  }) {
    if (type != 'expense' && type != 'income' && type != 'transfer') {
      throw ArgumentError.value(
        type,
        'type',
        'Transaction type must be expense, income, or transfer',
      );
    }
    if (amount <= 0) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Transaction amount must be greater than zero',
      );
    }
    if (type == 'transfer') {
      if (toWalletId == null || toWalletId.isEmpty) {
        throw ArgumentError.value(
          toWalletId,
          'toWalletId',
          'Transfer requires a destination wallet',
        );
      }
      if (toWalletId == walletId) {
        throw ArgumentError.value(
          toWalletId,
          'toWalletId',
          'Transfer destination wallet must differ from source wallet',
        );
      }
    }
  }

  static (int, int) _monthBoundsMs(DateTime month) {
    final start = DateTime(month.year, month.month, 1).millisecondsSinceEpoch;
    final end = DateTime(month.year, month.month + 1, 1).millisecondsSinceEpoch;
    return (start, end);
  }

  static String _escapeLike(String input) {
    return input
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  static TransactionItem _fromRow(Map<String, Object?> row) {
    return TransactionItem(
      id: row['id'] as String,
      walletId: row['wallet_id'] as String,
      toWalletId: row['to_wallet_id'] as String?,
      categoryId: row['category_id'] as String?,
      type: row['type'] as String,
      amount: row['amount'] as int,
      title: row['title'] as String,
      note: row['note'] as String? ?? '',
      occurredAt: DateTime.fromMillisecondsSinceEpoch(row['occurred_at'] as int),
      source: row['source'] as String,
      importBatchId: row['import_batch_id'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at'] as int),
      walletName: row['wallet_name'] as String?,
      toWalletName: row['to_wallet_name'] as String?,
      categoryName: row['category_name'] as String?,
      categoryIconKey: row['category_icon_key'] as String?,
    );
  }
}
