import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:klippy/app/klippy_app.dart';
import 'package:klippy/app/providers.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/database/preferences_store.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/domain/transaction_item.dart';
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
  late PreferencesStore prefs;
  late WalletRepository walletRepo;

  setUp(() async {
    db = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfiNoIsolate,
    );
    prefs = PreferencesStore(db);
    walletRepo = WalletRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedWallets() async {
    await walletRepo.createWallet(name: 'Bank 1', kind: 'bank');
    await walletRepo.createWallet(name: 'Cash', kind: 'cash');
  }

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: const KlippyApp(),
    );
  }

  testWidgets('first run prompts creating first wallet then opens Beranda', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await _pumpUntilSettled(tester);

    expect(find.text('Buat dompet pertamamu'), findsOneWidget);
    expect(find.text('Pulihkan dari backup JSON'), findsOneWidget);

    final nameSize = tester.getSize(find.byType(TextField).at(0));
    final balanceSize = tester.getSize(find.byType(TextField).at(1));
    expect(nameSize.height, equals(balanceSize.height));

    // Verify restore button opens Backup & pulihkan screen cleanly.
    await tester.tap(find.text('Pulihkan dari backup JSON'));
    await _pumpUntilSettled(tester);
    expect(find.text('Backup & pulihkan'), findsOneWidget);
    await tester.pageBack();
    await _pumpUntilSettled(tester);

    await tester.ensureVisible(find.text('Mulai pakai Klippy'));
    await tester.tap(find.text('Mulai pakai Klippy'));
    await _pumpUntilSettled(tester);
    expect(find.text('Nama dompet wajib diisi'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Rekening Utama');
    await tester.ensureVisible(find.text('Mulai pakai Klippy'));
    await tester.tap(find.text('Mulai pakai Klippy'));
    await _pumpUntilSettled(tester);

    expect(find.text('Klippy'), findsOneWidget);
    expect(find.text('Total saldo'), findsOneWidget);
    expect(find.text('Rekening Utama'), findsOneWidget);
  });

  testWidgets('renders Klippy wordmark, wallets, and Total saldo', (
    tester,
  ) async {
    await seedWallets();
    await tester.pumpWidget(buildApp());
    await _pumpUntilSettled(tester);

    expect(find.text('Klippy'), findsOneWidget);
    expect(find.text('Total saldo'), findsOneWidget);
    expect(find.text('Rp 0'), findsWidgets);

    expect(find.text('Bank 1'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);
  });

  testWidgets('eye toggle hides and shows balance and persists preference', (
    tester,
  ) async {
    await seedWallets();
    final wallets = await walletRepo.getWallets();
    final txRepo = TransactionRepository(db);
    await txRepo.createTransaction(
      TransactionDraft(
        walletId: wallets.first.id,
        type: 'expense',
        amount: 25000,
        title: 'Kopi',
        occurredAt: DateTime.now(),
        source: 'manual',
      ),
    );

    await tester.pumpWidget(buildApp());
    await _pumpUntilSettled(tester);

    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.text('Rp ••••••'), findsNothing);
    expect(find.textContaining('25.000'), findsWidgets);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await _pumpUntilSettled(tester);

    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    expect(find.text('Rp ••••••'), findsWidgets);
    // Transaction row amounts stay visible on Beranda even when balances are hidden.
    expect(find.textContaining('25.000'), findsWidgets);
    expect(await prefs.getBool(AppPreferenceKeys.hideBalance), isTrue);

    // Transaction row amounts also stay visible on Riwayat.
    await tester.tap(find.text('Riwayat'));
    await _pumpUntilSettled(tester);
    expect(find.textContaining('25.000'), findsWidgets);

    await tester.tap(find.text('Beranda'));
    await _pumpUntilSettled(tester);

    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await _pumpUntilSettled(tester);

    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.text('Rp ••••••'), findsNothing);
    expect(await prefs.getBool(AppPreferenceKeys.hideBalance), isFalse);
  });

  testWidgets('quick + action sheet and tab navigation work across all tabs', (
    tester,
  ) async {
    await seedWallets();
    await tester.pumpWidget(buildApp());
    await _pumpUntilSettled(tester);

    // Bottom navigation tabs exist.
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Laporan'), findsOneWidget);
    expect(find.text('Dompet'), findsOneWidget);

    // Center + button opens AddActionSheet.
    await tester.tap(find.byTooltip('Tambah transaksi'));
    await _pumpUntilSettled(tester);

    expect(find.text('Scan mutasi'), findsWidgets);
    expect(find.text('Input manual'), findsWidgets);

    // Dismiss sheet by tapping outside.
    await tester.tapAt(const Offset(20, 20));
    await _pumpUntilSettled(tester);

    // Switch through Riwayat, Laporan, Dompet, and back to Beranda.
    await tester.tap(find.text('Riwayat'));
    await _pumpUntilSettled(tester);
    expect(find.text('Riwayat'), findsWidgets);

    await tester.tap(find.text('Laporan'));
    await _pumpUntilSettled(tester);
    expect(find.text('Ekspor CSV'), findsOneWidget);

    await tester.tap(find.text('Dompet'));
    await _pumpUntilSettled(tester);
    expect(find.text('Tambah dompet'), findsOneWidget);

    await tester.tap(find.byTooltip('Pengaturan'));
    await _pumpUntilSettled(tester);
    expect(find.text('Kategori & kata kunci'), findsOneWidget);
    await tester.pageBack();
    await _pumpUntilSettled(tester);

    await tester.tap(find.text('Beranda'));
    await _pumpUntilSettled(tester);
    expect(find.text('Klippy'), findsOneWidget);
    expect(find.text('Total saldo'), findsOneWidget);
  });

  testWidgets('switching month on Beranda filters transaction list', (
    tester,
  ) async {
    final wallet = await walletRepo.createWallet(name: 'BCA', kind: 'bank');
    final txRepo = TransactionRepository(db);
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1, 15);

    await txRepo.createTransaction(
      TransactionDraft(
        walletId: wallet.id,
        type: 'expense',
        amount: 25000,
        title: 'Kopi Bulan Ini',
        occurredAt: DateTime(now.year, now.month, 10),
        source: 'manual',
      ),
    );
    await txRepo.createTransaction(
      TransactionDraft(
        walletId: wallet.id,
        type: 'expense',
        amount: 50000,
        title: 'Makan Bulan Lalu',
        occurredAt: prevMonth,
        source: 'manual',
      ),
    );

    await tester.pumpWidget(buildApp());
    await _pumpUntilSettled(tester);

    expect(find.text('Kopi Bulan Ini'), findsOneWidget);
    expect(find.text('Makan Bulan Lalu'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left_outlined));
    await _pumpUntilSettled(tester);

    expect(find.text('Makan Bulan Lalu'), findsOneWidget);
    expect(find.text('Kopi Bulan Ini'), findsNothing);
  });
}
