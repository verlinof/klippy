import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/database/preferences_store.dart';
import 'package:klippy/features/categories/data/category_repository.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/domain/transaction_filter.dart';
import 'package:klippy/features/transactions/domain/transaction_item.dart';
import 'package:klippy/features/wallets/data/wallet_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database db;
  late WalletRepository walletRepo;
  late CategoryRepository categoryRepo;
  late TransactionRepository txRepo;
  late PreferencesStore prefs;

  setUp(() async {
    db = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    walletRepo = WalletRepository(db);
    categoryRepo = CategoryRepository(db);
    txRepo = TransactionRepository(db);
    prefs = PreferencesStore(db);

    await walletRepo.createWallet(name: 'BNI', kind: 'bank');
    await walletRepo.createWallet(name: 'Mandiri', kind: 'bank');
    await walletRepo.createWallet(name: 'GoPay', kind: 'ewallet');
    await walletRepo.createWallet(name: 'Tunai', kind: 'cash');
  });

  tearDown(() async {
    await db.close();
  });

  group('SchemaV1 seeding & foreign keys', () {
    test('starts with 0 wallets so first run creates user wallet', () async {
      final freshDb = await AppDatabase.open(
        dbPath: inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      try {
        final wallets = await WalletRepository(freshDb).getWallets();
        expect(wallets, isEmpty);
      } finally {
        await freshDb.close();
      }
    });

    test('seeds Indonesian default categories and keyword rules', () async {
      final expenseCats = await categoryRepo.getCategories(type: 'expense');
      final incomeCats = await categoryRepo.getCategories(type: 'income');

      expect(expenseCats.map((c) => c.name), contains('Makanan'));
      expect(expenseCats.map((c) => c.name), contains('Jajan & Minuman'));
      expect(expenseCats.map((c) => c.name), contains('Tagihan'));
      expect(expenseCats.map((c) => c.name), contains('Lainnya'));
      expect(incomeCats.map((c) => c.name), contains('Gaji'));
      expect(incomeCats.map((c) => c.name), contains('Refund'));

      final rules = await categoryRepo.getKeywordRules();
      expect(
        rules.firstWhere((r) => r.keyword == 'kopi').categoryName,
        'Jajan & Minuman',
      );
      expect(rules.any((r) => r.keyword == 'jajan'), isTrue);
      expect(rules.any((r) => r.keyword == 'pln'), isTrue);
      expect(rules.any((r) => r.keyword == 'gofood'), isTrue);
      expect(rules.any((r) => r.keyword == 'gaji'), isTrue);
    });

    test('enforces PRAGMA foreign_keys = ON', () async {
      final result = await db.rawQuery('PRAGMA foreign_keys');
      expect(result.first.values.first, 1);
    });

    test('enforces CHECK(amount > 0) at SQLite level', () async {
      final wallets = await walletRepo.getWallets();
      expect(
        () => db.insert('transactions', {
          'id': 'bad-tx',
          'wallet_id': wallets.first.id,
          'to_wallet_id': null,
          'category_id': null,
          'type': 'expense',
          'amount': 0,
          'title': 'Invalid',
          'note': '',
          'occurred_at': DateTime(2026, 12, 1).millisecondsSinceEpoch,
          'source': 'manual',
          'import_batch_id': null,
          'created_at': 1,
          'updated_at': 1,
        }),
        throwsA(isA<DatabaseException>()),
      );
    });
  });

  group('PreferencesStore', () {
    test('stores and retrieves strings and booleans', () async {
      expect(await prefs.getString('last_wallet_id'), isNull);
      expect(await prefs.getBool('hide_balance'), isFalse);
      expect(await prefs.getBool('hide_balance', defaultValue: true), isTrue);

      await prefs.setString('last_wallet_id', 'w-123');
      await prefs.setBool('hide_balance', true);

      expect(await prefs.getString('last_wallet_id'), 'w-123');
      expect(await prefs.getBool('hide_balance'), isTrue);

      await prefs.setBool('hide_balance', false);
      expect(await prefs.getBool('hide_balance'), isFalse);
    });
  });

  group('Wallet & Transaction accounting', () {
    test(
      'computes balances with initialBalance, income, expense, and transfer',
      () async {
        final wallets = await walletRepo.getWallets();
        final mandiri = wallets.firstWhere((w) => w.name == 'Mandiri');
        final gopay = wallets.firstWhere((w) => w.name == 'GoPay');

        await walletRepo.updateWallet(
          id: mandiri.id,
          name: mandiri.name,
          kind: mandiri.kind,
          initialBalance: 1000000,
        );
        await walletRepo.updateWallet(
          id: gopay.id,
          name: gopay.name,
          kind: gopay.kind,
          initialBalance: 50000,
        );

        final salaryCat = (await categoryRepo.getCategories(
          type: 'income',
        )).firstWhere((c) => c.name == 'Gaji');
        final foodCat = (await categoryRepo.getCategories(
          type: 'expense',
        )).firstWhere((c) => c.name == 'Makanan');

        await txRepo.createTransaction(
          TransactionDraft(
            walletId: mandiri.id,
            categoryId: salaryCat.id,
            type: 'income',
            amount: 500000,
            title: 'Bonus Proyek',
            occurredAt: DateTime(2026, 12, 10),
            source: 'manual',
          ),
        );
        await txRepo.createTransaction(
          TransactionDraft(
            walletId: mandiri.id,
            categoryId: foodCat.id,
            type: 'expense',
            amount: 75000,
            title: 'Makan Malam',
            occurredAt: DateTime(2026, 12, 11),
            source: 'manual',
          ),
        );
        await txRepo.createTransaction(
          TransactionDraft(
            walletId: mandiri.id,
            toWalletId: gopay.id,
            type: 'transfer',
            amount: 200000,
            title: 'Top Up GoPay',
            occurredAt: DateTime(2026, 12, 12),
            source: 'manual',
          ),
        );

        final updatedMandiri = await walletRepo.getWalletById(mandiri.id);
        final updatedGopay = await walletRepo.getWalletById(gopay.id);

        // Mandiri: 1,000,000 + 500,000 - 75,000 - 200,000 = 1,225,000
        expect(updatedMandiri?.balance, 1225000);
        // GoPay: 50,000 + 200,000 = 250,000
        expect(updatedGopay?.balance, 250000);

        // Monthly summary MUST exclude internal transfers.
        final summary = await txRepo.getMonthlySummary(DateTime(2026, 12));
        expect(summary.income, 500000);
        expect(summary.expense, 75000);
        expect(summary.net, 425000);
        expect(summary.categoryBreakdown, hasLength(1));
        expect(summary.categoryBreakdown.first.categoryName, 'Makanan');
        expect(summary.categoryBreakdown.first.amount, 75000);
        expect(summary.categoryBreakdown.first.share, closeTo(1.0, 0.0001));

        // Transfer appears when filtering by either source OR destination wallet.
        final mandiriTxs = await txRepo.getTransactions(
          TransactionFilter(walletId: mandiri.id),
        );
        final gopayTxs = await txRepo.getTransactions(
          TransactionFilter(walletId: gopay.id),
        );
        expect(mandiriTxs.any((t) => t.type == 'transfer'), isTrue);
        expect(gopayTxs.any((t) => t.type == 'transfer'), isTrue);
      },
    );

    test('validates amount > 0 and distinct transfer wallets', () async {
      final wallets = await walletRepo.getWallets();
      final bni = wallets.firstWhere((w) => w.name == 'BNI');

      expect(
        () => txRepo.createTransaction(
          TransactionDraft(
            walletId: bni.id,
            type: 'expense',
            amount: 0,
            title: 'Zero',
            occurredAt: DateTime(2026, 12, 1),
            source: 'manual',
          ),
        ),
        throwsArgumentError,
      );

      expect(
        () => txRepo.createTransaction(
          TransactionDraft(
            walletId: bni.id,
            type: 'transfer',
            amount: 10000,
            title: 'Missing dest',
            occurredAt: DateTime(2026, 12, 1),
            source: 'manual',
          ),
        ),
        throwsArgumentError,
      );

      expect(
        () => txRepo.createTransaction(
          TransactionDraft(
            walletId: bni.id,
            toWalletId: bni.id,
            type: 'transfer',
            amount: 10000,
            title: 'Same wallet',
            occurredAt: DateTime(2026, 12, 1),
            source: 'manual',
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Archived wallets', () {
    test(
      'hides archived wallet from active list while keeping history and CSV',
      () async {
        final wallets = await walletRepo.getWallets();
        final tunai = wallets.firstWhere((w) => w.name == 'Tunai');

        await walletRepo.updateWallet(
          id: tunai.id,
          name: tunai.name,
          kind: tunai.kind,
          initialBalance: 150000,
        );
        await txRepo.createTransaction(
          TransactionDraft(
            walletId: tunai.id,
            type: 'expense',
            amount: 25000,
            title: 'Parkir Lama',
            occurredAt: DateTime(2026, 12, 5),
            source: 'manual',
          ),
        );

        await walletRepo.archiveWallet(tunai.id, true);

        final activeWallets = await walletRepo.getWallets();
        expect(activeWallets.any((w) => w.id == tunai.id), isFalse);

        final allWallets = await walletRepo.getWallets(includeArchived: true);
        expect(allWallets.any((w) => w.id == tunai.id), isTrue);

        // Balance: 150,000 - 25,000 = 125,000
        expect(await walletRepo.getArchivedNonZeroBalance(), 125000);

        // Historical transaction remains in Riwayat, Laporan, and CSV.
        final history = await txRepo.getTransactions(
          TransactionFilter(month: DateTime(2026, 12)),
        );
        expect(history.any((t) => t.title == 'Parkir Lama'), isTrue);

        final summary = await txRepo.getMonthlySummary(DateTime(2026, 12));
        expect(summary.expense, 25000);

        final exportRows = await txRepo.getExportRows(
          month: DateTime(2026, 12),
        );
        expect(exportRows.any((r) => r.title == 'Parkir Lama'), isTrue);
      },
    );
  });

  group('Batch import, update, delete & restore', () {
    test('insertBatch inserts atomically with importBatchId', () async {
      final wallets = await walletRepo.getWallets();
      final gopay = wallets.firstWhere((w) => w.name == 'GoPay');

      final count = await txRepo.insertBatch([
        TransactionDraft(
          walletId: gopay.id,
          type: 'expense',
          amount: 28000,
          title: 'Kopi Kenangan',
          occurredAt: DateTime(2026, 12, 15),
          source: 'ocr',
        ),
        TransactionDraft(
          walletId: gopay.id,
          type: 'expense',
          amount: 35000,
          title: 'GoFood Siang',
          occurredAt: DateTime(2026, 12, 15),
          source: 'ocr',
        ),
      ], importBatchId: 'batch-abc');

      expect(count, 2);
      final saved = await txRepo.getRecent(limit: 10);
      expect(saved, hasLength(2));
      expect(saved.every((t) => t.importBatchId == 'batch-abc'), isTrue);
      expect(saved.every((t) => t.source == 'ocr'), isTrue);
    });

    test('insertBatch rolls back / rejects if any draft is invalid', () async {
      final wallets = await walletRepo.getWallets();
      final bni = wallets.firstWhere((w) => w.name == 'BNI');

      await expectLater(
        txRepo.insertBatch([
          TransactionDraft(
            walletId: bni.id,
            type: 'expense',
            amount: 10000,
            title: 'Valid',
            occurredAt: DateTime(2026, 12, 16),
            source: 'ocr',
          ),
          TransactionDraft(
            walletId: bni.id,
            type: 'expense',
            amount: 0,
            title: 'Invalid',
            occurredAt: DateTime(2026, 12, 16),
            source: 'ocr',
          ),
        ], importBatchId: 'batch-fail'),
        throwsArgumentError,
      );

      expect(await txRepo.getRecent(limit: 10), isEmpty);
    });

    test('update, delete, and restore round-trip cleanly', () async {
      final wallets = await walletRepo.getWallets();
      final bni = wallets.firstWhere((w) => w.name == 'BNI');

      final created = await txRepo.createTransaction(
        TransactionDraft(
          walletId: bni.id,
          type: 'expense',
          amount: 42000,
          title: 'Indomaret',
          note: 'snack',
          occurredAt: DateTime(2026, 12, 20),
          source: 'manual',
        ),
      );

      await txRepo.updateTransaction(
        created.copyWith(amount: 45000, title: 'Indomaret Point'),
      );
      var rows = await txRepo.getTransactions(
        const TransactionFilter(query: 'point'),
      );
      expect(rows, hasLength(1));
      expect(rows.first.amount, 45000);

      final updated = rows.first;
      await txRepo.deleteTransaction(updated.id);
      expect(await txRepo.getRecent(), isEmpty);

      await txRepo.restoreTransaction(updated);
      rows = await txRepo.getRecent();
      expect(rows, hasLength(1));
      expect(rows.first.id, updated.id);
      expect(rows.first.amount, 45000);
      expect(rows.first.title, 'Indomaret Point');
      expect(rows.first.note, 'snack');
    });

    test('getExportRows filters by month or exports all including transfers',
        () async {
      final wallets = await walletRepo.getWallets();
      final bni = wallets.firstWhere((w) => w.name == 'BNI');
      final gopay = wallets.firstWhere((w) => w.name == 'GoPay');

      await txRepo.createTransaction(
        TransactionDraft(
          walletId: bni.id,
          type: 'expense',
          amount: 10000,
          title: 'Nov Item',
          occurredAt: DateTime(2026, 11, 28),
          source: 'manual',
        ),
      );
      await txRepo.createTransaction(
        TransactionDraft(
          walletId: bni.id,
          toWalletId: gopay.id,
          type: 'transfer',
          amount: 100000,
          title: 'Dec Transfer',
          occurredAt: DateTime(2026, 12, 2),
          source: 'manual',
        ),
      );

      final decRows = await txRepo.getExportRows(month: DateTime(2026, 12));
      expect(decRows, hasLength(1));
      expect(decRows.first.title, 'Dec Transfer');
      expect(decRows.first.wallet, 'BNI');
      expect(decRows.first.toWallet, 'GoPay');
      expect(decRows.first.category, 'Transfer');

      final allRows = await txRepo.getExportRows();
      expect(allRows, hasLength(2));
    });
  });

  group('Category CRUD & keywords', () {
    test('creates, updates, adds/deletes keywords, and deletes category',
        () async {
      final cat = await categoryRepo.createCategory(
        name: 'Kucing',
        type: 'expense',
        iconKey: 'other',
      );
      expect(cat.isDefault, isFalse);

      await categoryRepo.updateCategory(
        id: cat.id,
        name: 'Hewan',
        iconKey: 'health',
      );
      final kw = await categoryRepo.addKeyword(cat.id, '  PetShop ');
      expect(kw.keyword, 'petshop');

      var cats = await categoryRepo.getCategories(type: 'expense');
      final updated = cats.firstWhere((c) => c.id == cat.id);
      expect(updated.name, 'Hewan');
      expect(updated.iconKey, 'health');
      expect(updated.keywords.map((k) => k.keyword), ['petshop']);

      await categoryRepo.deleteKeyword(kw.id);
      cats = await categoryRepo.getCategories(type: 'expense');
      expect(cats.firstWhere((c) => c.id == cat.id).keywords, isEmpty);

      await categoryRepo.deleteCategory(cat.id);
      cats = await categoryRepo.getCategories(type: 'expense');
      expect(cats.any((c) => c.id == cat.id), isFalse);
    });
  });
}
