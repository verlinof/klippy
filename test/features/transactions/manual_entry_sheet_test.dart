import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:klippy/app/providers.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/theme/app_theme.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/presentation/manual_entry_sheet.dart';
import 'package:klippy/features/wallets/data/wallet_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _pumpUntilSettled(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    await initializeDateFormatting('id_ID');
  });

  late Database db;
  late WalletRepository walletRepo;
  late TransactionRepository txRepo;

  setUp(() async {
    db = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfiNoIsolate,
    );
    walletRepo = WalletRepository(db);
    txRepo = TransactionRepository(db);

    await walletRepo.createWallet(name: 'BNI', kind: 'bank');
    await walletRepo.createWallet(name: 'Mandiri', kind: 'bank');
    await walletRepo.createWallet(name: 'GoPay', kind: 'ewallet');
    await walletRepo.createWallet(name: 'Tunai', kind: 'cash');
  });

  tearDown(() async {
    await db.close();
  });

  Widget buildHost({String? initialWalletId}) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => ManualEntrySheet.show(
                  context,
                  initialWalletId: initialWalletId,
                ),
                child: const Text('Buka sheet'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openSheet(WidgetTester tester, {String? initialWalletId}) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildHost(initialWalletId: initialWalletId));
    await _pumpUntilSettled(tester);

    await tester.tap(find.text('Buka sheet'));
    await _pumpUntilSettled(tester);
  }

  testWidgets('rejects empty and zero amount with inline error', (
    tester,
  ) async {
    await openSheet(tester);

    // Empty amount.
    await tester.ensureVisible(find.text('Simpan transaksi'));
    await tester.tap(find.text('Simpan transaksi'));
    await _pumpUntilSettled(tester);
    expect(find.text('Nominal harus lebih dari Rp 0'), findsOneWidget);

    // Zero amount (RupiahInputFormatter strips leading zeros to empty string).
    await tester.enterText(find.byType(TextField).first, '0');
    await tester.ensureVisible(find.text('Simpan transaksi'));
    await tester.tap(find.text('Simpan transaksi'));
    await _pumpUntilSettled(tester);
    expect(find.text('Nominal harus lebih dari Rp 0'), findsOneWidget);
  });

  testWidgets('rejects same-wallet Transfer with inline error', (tester) async {
    final wallets = await walletRepo.getWallets();
    final mandiri = wallets.firstWhere((w) => w.name == 'Mandiri');

    await openSheet(tester, initialWalletId: mandiri.id);

    await tester.tap(find.text('Transfer'));
    await _pumpUntilSettled(tester);

    await tester.enterText(find.byType(TextField).first, '100000');

    // Select Mandiri as destination wallet (same as source).
    final dropdowns = find.byType(DropdownButtonFormField<String>);
    expect(dropdowns, findsNWidgets(2));

    await tester.ensureVisible(dropdowns.last);
    await tester.tap(dropdowns.last);
    await _pumpUntilSettled(tester);

    await tester.tap(find.text('Mandiri').last);
    await _pumpUntilSettled(tester);

    await tester.ensureVisible(find.text('Simpan transaksi'));
    await tester.tap(find.text('Simpan transaksi'));
    await _pumpUntilSettled(tester);

    expect(
      find.text('Dompet tujuan harus berbeda dari dompet asal'),
      findsOneWidget,
    );
  });

  testWidgets('saves valid Pengeluaran and updates wallet balance', (
    tester,
  ) async {
    final walletsBefore = await walletRepo.getWallets();
    final bniBefore = walletsBefore.firstWhere((w) => w.name == 'BNI');
    expect(bniBefore.balance, 0);

    await openSheet(tester, initialWalletId: bniBefore.id);

    expect(find.text('Catatan (opsional)'), findsNothing);
    final amountSize = tester.getSize(find.byType(TextField).at(0));
    final titleSize = tester.getSize(find.byType(TextField).at(1));
    expect(amountSize.height, equals(titleSize.height));
    await tester.enterText(find.byType(TextField).at(0), '28000');
    await tester.enterText(find.byType(TextField).at(1), 'Kopi Kenangan');

    await tester.ensureVisible(find.text('Simpan transaksi'));
    await tester.tap(find.text('Simpan transaksi'));
    await _pumpUntilSettled(tester);

    expect(find.text('Transaksi disimpan'), findsOneWidget);

    final walletsAfter = await walletRepo.getWallets();
    final bniAfter = walletsAfter.firstWhere((w) => w.name == 'BNI');
    expect(bniAfter.balance, -28000);

    final now = DateTime.now();
    final summary = await txRepo.getMonthlySummary(DateTime(now.year, now.month));
    expect(summary.expense, 28000);
    expect(summary.income, 0);
  });

  testWidgets(
    'saves valid Transfer (Mandiri -> GoPay) and excludes from monthly totals',
    (tester) async {
      final walletsBefore = await walletRepo.getWallets();
      final mandiriBefore =
          walletsBefore.firstWhere((w) => w.name == 'Mandiri');

      await openSheet(tester, initialWalletId: mandiriBefore.id);

      await tester.tap(find.text('Transfer'));
      await _pumpUntilSettled(tester);

      await tester.enterText(find.byType(TextField).at(0), '150000');
      await tester.enterText(find.byType(TextField).at(1), 'Top up GoPay');

      final dropdowns = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(dropdowns.last);
      await tester.tap(dropdowns.last);
      await _pumpUntilSettled(tester);

      await tester.tap(find.text('GoPay').last);
      await _pumpUntilSettled(tester);

      await tester.ensureVisible(find.text('Simpan transaksi'));
      await tester.tap(find.text('Simpan transaksi'));
      await _pumpUntilSettled(tester);

      expect(find.text('Transaksi disimpan'), findsOneWidget);

      final walletsAfter = await walletRepo.getWallets();
      final mandiriAfter = walletsAfter.firstWhere((w) => w.name == 'Mandiri');
      final gopayAfter = walletsAfter.firstWhere((w) => w.name == 'GoPay');
      expect(mandiriAfter.balance, -150000);
      expect(gopayAfter.balance, 150000);

      final now = DateTime.now();
      final summary =
          await txRepo.getMonthlySummary(DateTime(now.year, now.month));
      expect(summary.income, 0);
      expect(summary.expense, 0);
    },
  );

  testWidgets('creates a custom category inline via Kategori baru chip', (
    tester,
  ) async {
    await openSheet(tester);

    final addChip = find.text('Kategori baru');
    await tester.ensureVisible(addChip);
    await tester.tap(addChip);
    await _pumpUntilSettled(tester);

    expect(find.text('Tambah kategori'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama kategori'),
      'Langganan',
    );
    await tester.tap(find.text('Simpan'));
    await _pumpUntilSettled(tester);

    expect(find.text('Langganan'), findsOneWidget);
  });
}
