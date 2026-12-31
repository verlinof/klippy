import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:klippy/app/providers.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/theme/app_theme.dart';
import 'package:klippy/features/pdf_import/data/pdf_statement_service.dart';
import 'package:klippy/features/pdf_import/presentation/pdf_import_controller.dart';
import 'package:klippy/features/pdf_import/presentation/pdf_import_review_screen.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/domain/transaction_filter.dart';
import 'package:klippy/features/transactions/domain/transaction_item.dart';
import 'package:klippy/features/wallets/data/wallet_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

PdfPageLine _seg(
  int page,
  double x,
  double y,
  String text, {
  double width = 80,
  double height = 10,
}) {
  return PdfPageLine(
    pageIndex: page,
    text: text,
    left: x,
    top: y,
    right: x + width,
    bottom: y + height,
  );
}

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
  late String bniWalletId;

  setUp(() async {
    db = await AppDatabase.open(
      dbPath: inMemoryDatabasePath,
      factory: databaseFactoryFfiNoIsolate,
    );
    walletRepo = WalletRepository(db);
    txRepo = TransactionRepository(db);

    final bni = await walletRepo.createWallet(name: 'BNI', kind: 'bank');
    bniWalletId = bni.id;
    await walletRepo.createWallet(name: 'Mandiri', kind: 'bank');
  });

  tearDown(() async {
    await db.close();
  });

  PdfExtractResult sampleBniExtract({bool withMismatch = false}) {
    final secondNominal = withMismatch ? '-20,000' : '-13,000';
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI', width: 50),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 440, 48, 'Periode: 1 - 30 November 2026', width: 130),
      _seg(0, 420, 80, 'TAPLUS MUDA - 2117559713', width: 150),

      _seg(0, 50, 120, 'Saldo Awal', width: 60),
      _seg(0, 180, 120, 'Total Pemasukan', width: 80),
      _seg(0, 330, 120, 'Total Pengeluaran', width: 90),
      _seg(0, 480, 120, 'Saldo Akhir', width: 60),

      _seg(0, 50, 136, '1,000,000', width: 60),
      _seg(0, 180, 136, '+0', width: 40),
      _seg(0, 330, 136, '-26,000', width: 55),
      _seg(0, 480, 136, '974,000', width: 60),

      _seg(0, 30, 170, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 170, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 170, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 170, 'Saldo (IDR)', width: 70),

      _seg(0, 130, 200, 'Saldo Awal', width: 60),
      _seg(0, 500, 200, '1,000,000', width: 60),

      // Repeat warteg row 1 (matches DB row by exact time)
      _seg(0, 30, 228, '01 Nov 2026', width: 60),
      _seg(0, 130, 228, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 228, '-13,000', width: 50),
      _seg(0, 500, 228, '987,000', width: 60),
      _seg(0, 30, 241, '09:15:00 WIB', width: 65),
      _seg(0, 130, 241, 'WARTEG PUTRA GADING', width: 150),

      // Repeat warteg row 2 (legitimate second purchase -> NOT duplicate!)
      _seg(0, 30, 268, '01 Nov 2026', width: 60),
      _seg(0, 130, 268, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 268, secondNominal, width: 50),
      _seg(0, 500, 268, '974,000', width: 60),
      _seg(0, 30, 281, '17:17:02 WIB', width: 65),
      _seg(0, 130, 281, 'WARTEG PUTRA GADING', width: 150),
    ];

    return PdfExtractResult(
      pageCount: 12,
      lines: lines,
      rawText: lines.map((l) => l.text).join('\n'),
    );
  }

  Widget buildScreen(PdfExtractResult extract, {ProviderContainer? container}) {
    final child = MaterialApp(
      theme: AppTheme.dark(),
      home: PdfImportReviewScreen(
        fileName: 'mutasi_nov_2026.pdf',
        extractResult: extract,
      ),
    );
    if (container != null) {
      return UncontrolledProviderScope(container: container, child: child);
    }
    return ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: child,
    );
  }

  testWidgets('shows summary card, runs 1-to-1 duplicate check, and saves source=pdf',
      (tester) async {
    // Seed 1 existing transaction matching row 1 exact timestamp.
    await txRepo.insertBatch([
      TransactionDraft(
        walletId: bniWalletId,
        type: 'expense',
        amount: 13000,
        title: 'WARTEG PUTRA GADING',
        occurredAt: DateTime(2026, 11, 1, 9, 15, 0),
        source: 'manual',
      ),
    ], importBatchId: 'seed-1');

    await tester.pumpWidget(buildScreen(sampleBniExtract()));
    await _pumpUntilSettled(tester);

    expect(find.text('TAPLUS MUDA - 2117559713'), findsOneWidget);
    expect(find.text('Saldo cocok'), findsOneWidget);
    expect(find.text('2 dari 2 dipilih'), findsOneWidget);
    // Verifies explicit edit button is visible on each row.
    expect(find.byTooltip('Edit transaksi'), findsNWidgets(2));
    // Verifies CategoryIcon resolves via iconKey ('food') rather than Indonesian name ('Makanan').
    expect(find.byIcon(Icons.restaurant_outlined), findsWidgets);

    // Select BNI wallet -> 1-to-1 duplicate check flags only 1 of the 2 rows.
    await tester.tap(find.widgetWithText(ChoiceChip, 'BNI'));
    await _pumpUntilSettled(tester);

    expect(find.text('1 duplikat'), findsOneWidget);
    expect(find.text('1 dari 2 dipilih'), findsOneWidget);

    // Save selected -> persists only the non-duplicate row with source == 'pdf'.
    await tester.tap(find.widgetWithText(FilledButton, 'Simpan 1 transaksi'));
    await _pumpUntilSettled(tester);

    final all = await txRepo.getTransactions(
      TransactionFilter(month: DateTime(2026, 11, 1)),
    );
    final pdfRows = all.where((t) => t.source == 'pdf').toList();
    expect(pdfRows, hasLength(1));
    expect(pdfRows.single.amount, 13000);
    expect(pdfRows.single.occurredAt, DateTime(2026, 11, 1, 17, 17, 2));
    expect(pdfRows.single.title, 'Pembayaran Qris - WARTEG PUTRA GADING');
    expect(pdfRows.single.note, isEmpty);
  });

  testWidgets('bulk actions select all, clear all, and skip duplicates work',
      (tester) async {
    await txRepo.insertBatch([
      TransactionDraft(
        walletId: bniWalletId,
        type: 'expense',
        amount: 13000,
        title: 'WARTEG PUTRA GADING',
        occurredAt: DateTime(2026, 11, 1, 9, 15, 0),
        source: 'manual',
      ),
    ], importBatchId: 'seed-1');

    await tester.pumpWidget(buildScreen(sampleBniExtract()));
    await _pumpUntilSettled(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'BNI'));
    await _pumpUntilSettled(tester);
    expect(find.text('1 dari 2 dipilih'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Pilih semua'));
    await _pumpUntilSettled(tester);
    expect(find.text('2 dari 2 dipilih'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Lewati duplikat'));
    await _pumpUntilSettled(tester);
    expect(find.text('1 dari 2 dipilih'), findsOneWidget);

    await tester.tap(find.widgetWithText(ActionChip, 'Kosongkan'));
    await _pumpUntilSettled(tester);
    expect(find.text('0 dari 2 dipilih'), findsOneWidget);
  });

  testWidgets('recomputes balance check on PDF row edits ignoring manual drafts',
      (tester) async {
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      buildScreen(sampleBniExtract(withMismatch: true), container: container),
    );
    await _pumpUntilSettled(tester);

    expect(find.text('1 selisih saldo'), findsOneWidget);

    final notifier = container.read(pdfImportControllerProvider.notifier);
    // Adding a manual draft must NOT affect PDF balance check.
    notifier.addManualDraft(
      TransactionDraft(
        walletId: bniWalletId,
        type: 'expense',
        amount: 50000,
        title: 'Parkir',
        occurredAt: DateTime(2026, 11, 1, 19, 0, 0),
        source: 'manual',
      ),
    );
    await _pumpUntilSettled(tester);
    expect(find.text('1 selisih saldo'), findsOneWidget);

    // Fixing the misparsed PDF row clears the mismatch warning even if unselected.
    final badRow = container
        .read(pdfImportControllerProvider)
        .items
        .firstWhere((item) => item.amount == 20000);
    notifier.updateItem(badRow.copyWith(amount: 13000, selected: false));
    await _pumpUntilSettled(tester);

    expect(find.text('Saldo cocok'), findsOneWidget);
  });
}
