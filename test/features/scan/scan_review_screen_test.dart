import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:klippy/app/providers.dart';
import 'package:klippy/core/database/app_database.dart';
import 'package:klippy/core/theme/app_theme.dart';
import 'package:klippy/features/scan/data/mlkit_ocr_service.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';
import 'package:klippy/features/scan/presentation/scan_review_screen.dart';
import 'package:klippy/features/transactions/data/transaction_repository.dart';
import 'package:klippy/features/transactions/domain/transaction_item.dart';
import 'package:klippy/features/wallets/data/wallet_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

OcrLine _line(
  String text, {
  required double left,
  required double top,
  double width = 140,
  double height = 20,
}) {
  return OcrLine(
    text,
    OcrRect(left, top, left + width, top + height),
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

  final refDate = DateTime(2026, 12, 29);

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

  OcrImageResult sampleBniOcr() {
    final lines = [
      _line('BNI Mobile Banking', left: 20, top: 10, width: 220),
      _line('Saldo Akhir Rp 12.450.000', left: 20, top: 40, width: 240),
      _line('28/12/2026', left: 20, top: 80, width: 90),
      _line('Kopi Kenangan', left: 20, top: 108, width: 160),
      _line('28.000 DB', left: 260, top: 108, width: 90),
      _line('12.422.000', left: 370, top: 108, width: 95),
      _line('28/12/2026', left: 20, top: 150, width: 90),
      _line('Indomaret Sudirman', left: 20, top: 178, width: 180),
      _line('45.000 DB', left: 260, top: 178, width: 90),
      _line('12.377.000', left: 370, top: 178, width: 95),
    ];
    return OcrImageResult(
      lines: lines,
      rawText: lines.map((l) => l.text).join('\n'),
    );
  }

  Widget buildScreen(OcrImageResult ocrResult) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: ScanReviewScreen(
          initialOcrResult: ocrResult,
          referenceDate: refDate,
        ),
      ),
    );
  }

  Future<void> pumpReview(
    WidgetTester tester,
    OcrImageResult ocrResult,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildScreen(ocrResult));
    await _pumpUntilSettled(tester);
  }

  testWidgets(
    'shows factual summary strip without guessing bank name and disables save until wallet selected',
    (tester) async {
      await pumpReview(tester, sampleBniOcr());

      expect(find.text('2 transaksi terbaca'), findsOneWidget);
      expect(find.textContaining('Terdeteksi:'), findsNothing);
      expect(find.text('BNI'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byTooltip('Hapus transaksi'), findsNWidgets(2));

      expect(
        find.text('Pilih dompet tujuan dulu untuk menyimpan'),
        findsOneWidget,
      );

      final cta = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan 2 transaksi'),
      );
      expect(cta.onPressed, isNull);
    },
  );

  testWidgets(
    'picking target wallet flags duplicates and Hapus duplikat removes them cleanly',
    (tester) async {
      final wallets = await walletRepo.getWallets();
      final bni = wallets.firstWhere((w) => w.name == 'BNI');

      await txRepo.createTransaction(
        TransactionDraft(
          walletId: bni.id,
          type: 'expense',
          amount: 28000,
          title: 'Kopi Kenangan',
          occurredAt: DateTime(2026, 12, 28),
          source: 'manual',
        ),
      );

      await pumpReview(tester, sampleBniOcr());

      expect(find.text('Duplikat'), findsNothing);
      expect(find.text('Simpan 2 transaksi'), findsOneWidget);

      await tester.tap(find.text('Dompet tujuan'));
      await _pumpUntilSettled(tester);
      await tester.tap(find.text('BNI'));
      await _pumpUntilSettled(tester);

      expect(find.text('Duplikat'), findsOneWidget);
      expect(find.text('1 mungkin duplikat'), findsOneWidget);
      expect(find.text('Hapus duplikat'), findsOneWidget);

      await tester.tap(find.text('Hapus duplikat'));
      await _pumpUntilSettled(tester);

      expect(find.text('Duplikat'), findsNothing);
      expect(find.text('Simpan 1 transaksi'), findsOneWidget);

      final cta = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Simpan 1 transaksi'),
      );
      expect(cta.onPressed, isNotNull);
    },
  );

  testWidgets('deleting a row updates count and offers concise Undo', (
    tester,
  ) async {
    await pumpReview(tester, sampleBniOcr());

    expect(find.text('Simpan 2 transaksi'), findsOneWidget);

    await tester.tap(find.byTooltip('Hapus transaksi').first);
    await _pumpUntilSettled(tester);

    expect(find.text('Simpan 1 transaksi'), findsOneWidget);
    expect(find.text('Transaksi dihapus'), findsOneWidget);
    expect(find.text('Urungkan'), findsOneWidget);

    await tester.tap(find.text('Urungkan'));
    await _pumpUntilSettled(tester);
    expect(find.text('Simpan 2 transaksi'), findsOneWidget);
  });

  testWidgets('Kemarin chip applies one date to all rows and close returns to per-item label', (
    tester,
  ) async {
    await pumpReview(tester, sampleBniOcr());

    expect(find.text('Edit per item'), findsOneWidget);
    expect(find.text('29 Des · Makanan'), findsNothing);

    await tester.tap(find.text('Kemarin'));
    await _pumpUntilSettled(tester);

    expect(find.text('Semua: 28 Des'), findsOneWidget);
    expect(find.textContaining('28 Des ·'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Kembali ke mode per item'));
    await _pumpUntilSettled(tester);
    expect(find.text('Edit per item'), findsOneWidget);
  });

  testWidgets(
    'tapping edit button opens ScanRowEditSheet and converts row to Transfer with destination wallet',
    (tester) async {
      await pumpReview(tester, sampleBniOcr());

      await tester.tap(find.text('Dompet tujuan'));
      await _pumpUntilSettled(tester);
      await tester.tap(find.text('BNI'));
      await _pumpUntilSettled(tester);

      expect(find.byTooltip('Edit transaksi'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Edit transaksi').first);
      await _pumpUntilSettled(tester);

      expect(find.text('Edit transaksi'), findsOneWidget);
      expect(find.text('Catatan (opsional)'), findsNothing);

      await tester.tap(find.text('Transfer'));
      await _pumpUntilSettled(tester);

      final destDropdown = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(destDropdown);
      await tester.tap(destDropdown);
      await _pumpUntilSettled(tester);

      await tester.tap(find.text('GoPay').last);
      await _pumpUntilSettled(tester);

      await tester.ensureVisible(find.text('Simpan perubahan'));
      await tester.tap(find.text('Simpan perubahan'));
      await _pumpUntilSettled(tester);

      expect(find.textContaining('Transfer → GoPay'), findsOneWidget);
    },
  );

  testWidgets(
    'empty OCR result shows guidance with Lihat teks OCR, Pilih gambar lain, and Input manual',
    (tester) async {
      await pumpReview(
        tester,
        const OcrImageResult(lines: [], rawText: ''),
      );

      expect(find.text('Tidak ada transaksi terbaca'), findsOneWidget);
      expect(find.text('Lihat teks OCR'), findsOneWidget);
      expect(find.text('Pilih gambar lain'), findsOneWidget);
      expect(find.text('Input manual'), findsOneWidget);
    },
  );
}
