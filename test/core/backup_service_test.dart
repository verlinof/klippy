import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/database/backup_service.dart';
import 'package:klippy/core/database/preferences_store.dart';
import 'package:klippy/features/categories/data/category_repository.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/domain/transaction_item.dart';
import 'package:klippy/features/wallets/data/wallet_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late Database sourceDb;
  late Database targetDb;

  setUp(() async {
    sourceDb = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    targetDb = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await sourceDb.close();
    await targetDb.close();
  });

  test('exports full SQLite state and restores cleanly with replace mode', () async {
    final walletRepo = WalletRepository(sourceDb);
    final categoryRepo = CategoryRepository(sourceDb);
    final txRepo = TransactionRepository(sourceDb);
    final prefs = PreferencesStore(sourceDb);

    final bank = await walletRepo.createWallet(
      name: 'Bank Utama',
      kind: 'bank',
      initialBalance: 1000000,
    );
    final cash = await walletRepo.createWallet(name: 'Cash', kind: 'cash');
    final customCat = await categoryRepo.createCategory(
      name: 'Langganan',
      type: 'expense',
      iconKey: 'bills',
    );
    await categoryRepo.addKeyword(customCat.id, 'spotify');

    await txRepo.createTransaction(
      TransactionDraft(
        walletId: bank.id,
        categoryId: customCat.id,
        type: 'expense',
        amount: 55000,
        title: 'Spotify Duo',
        occurredAt: DateTime(2026, 12, 10),
        source: 'manual',
      ),
    );
    await txRepo.createTransaction(
      TransactionDraft(
        walletId: bank.id,
        toWalletId: cash.id,
        type: 'transfer',
        amount: 200000,
        title: 'Tarik Tunai',
        occurredAt: DateTime(2026, 12, 12),
        source: 'manual',
      ),
    );
    await prefs.setBool('hide_balance', true);

    final backupJson = await BackupService(sourceDb).exportJson();

    final targetBackup = BackupService(targetDb);
    final parsed = targetBackup.parseAndValidate(backupJson);
    expect(parsed.walletCount, 2);
    expect(parsed.transactionCount, 2);

    final result = await targetBackup.restore(parsed, mode: RestoreMode.replace);
    expect(result.walletsCount, 2);
    expect(result.transactionsCount, 2);

    final restoredWallets = await WalletRepository(targetDb).getWallets();
    final restoredBank =
        restoredWallets.firstWhere((w) => w.name == 'Bank Utama');
    final restoredCash = restoredWallets.firstWhere((w) => w.name == 'Cash');
    expect(restoredBank.balance, 745000);
    expect(restoredCash.balance, 200000);
    expect(await PreferencesStore(targetDb).getBool('hide_balance'), isTrue);
  });

  test('merge mode skips existing IDs and adds only new records', () async {
    final sourceWallets = WalletRepository(sourceDb);
    final targetWallets = WalletRepository(targetDb);

    final w1 = await sourceWallets.createWallet(name: 'Bank 1', kind: 'bank');
    await TransactionRepository(sourceDb).createTransaction(
      TransactionDraft(
        walletId: w1.id,
        type: 'expense',
        amount: 25000,
        title: 'Kopi Lama',
        occurredAt: DateTime(2026, 12, 1),
        source: 'manual',
      ),
    );

    final firstJson = await BackupService(sourceDb).exportJson();
    final targetBackup = BackupService(targetDb);
    await targetBackup.restore(
      targetBackup.parseAndValidate(firstJson),
      mode: RestoreMode.replace,
    );

    // Add a new local transaction in targetDb that must survive merge.
    await TransactionRepository(targetDb).createTransaction(
      TransactionDraft(
        walletId: w1.id,
        type: 'income',
        amount: 500000,
        title: 'Bonus Lokal',
        occurredAt: DateTime(2026, 12, 5),
        source: 'manual',
      ),
    );

    // Add a different transaction in sourceDb and re-export.
    await TransactionRepository(sourceDb).createTransaction(
      TransactionDraft(
        walletId: w1.id,
        type: 'expense',
        amount: 40000,
        title: 'Makan Siang',
        occurredAt: DateTime(2026, 12, 6),
        source: 'ocr',
      ),
    );
    final secondJson = await BackupService(sourceDb).exportJson();
    final mergeResult = await targetBackup.restore(
      targetBackup.parseAndValidate(secondJson),
      mode: RestoreMode.merge,
    );

    expect(mergeResult.transactionsCount, 1);
    final finalWallets = await targetWallets.getWallets();
    expect(finalWallets.single.balance, 500000 - 25000 - 40000);
  });

  test('rejects invalid JSON, wrong app id, unsupported schema, and broken references', () {
    final service = BackupService(targetDb);

    expect(
      () => service.parseAndValidate(''),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => service.parseAndValidate('{bad json'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => service.parseAndValidate('{"app":"other","schemaVersion":1,"data":{}}'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => service.parseAndValidate('{"app":"klippy","schemaVersion":99,"data":{}}'),
      throwsA(isA<BackupFormatException>()),
    );
    expect(
      () => service.parseAndValidate(
        '{"app":"klippy","schemaVersion":1,"data":{"wallets":[],"categories":[],"category_keywords":[],"transactions":[{"id":"t1","wallet_id":"missing","type":"expense","amount":1000,"title":"Test","occurred_at":1,"source":"manual","created_at":1,"updated_at":1}],"preferences":[]}}',
      ),
      throwsA(isA<BackupFormatException>()),
    );
  });
}
