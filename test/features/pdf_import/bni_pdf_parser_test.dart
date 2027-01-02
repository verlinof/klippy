import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/features/pdf_import/data/pdf_statement_service.dart';
import 'package:klippy/features/pdf_import/domain/bni_pdf_parser.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';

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

void main() {
  final wartegRule = const CategoryKeywordRule(
    categoryId: 'cat-exp-food',
    categoryName: 'Makanan',
    type: 'expense',
    keyword: 'warteg',
  );
  final nasgorRule = const CategoryKeywordRule(
    categoryId: 'cat-exp-food',
    categoryName: 'Makanan',
    type: 'expense',
    keyword: 'nasi goreng',
  );

  test('parses BNI multi-page statement reproducing uploaded screenshot layout', () {
    final lines = <PdfPageLine>[
      // Page 1 header & summary banner
      _seg(0, 28, 30, 'BNI', width: 50),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 440, 48, 'Periode: 1 - 30 November 2026', width: 130),
      _seg(0, 28, 80, 'VERLINO RAYA FAJRI', width: 120),
      _seg(0, 420, 80, 'TAPLUS MUDA - 2117559713', width: 150),

      _seg(0, 50, 120, 'Saldo Awal', width: 60),
      _seg(0, 180, 120, 'Total Pemasukan', width: 80),
      _seg(0, 330, 120, 'Total Pengeluaran', width: 90),
      _seg(0, 480, 120, 'Saldo Akhir', width: 60),

      _seg(0, 50, 136, '2,388,681', width: 60),
      _seg(0, 180, 136, '+743,500', width: 80),
      _seg(0, 330, 136, '-32,181', width: 90),
      _seg(0, 480, 136, '3,100,000', width: 60),

      // Column headers
      _seg(0, 30, 170, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 170, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 170, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 170, 'Saldo (IDR)', width: 70),

      // Saldo Awal row inside table (must be skipped)
      _seg(0, 130, 200, 'Saldo Awal', width: 60),
      _seg(0, 500, 200, '2,388,681', width: 60),

      // Row 1
      _seg(0, 30, 228, '01 Nov 2026', width: 60),
      _seg(0, 130, 228, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 228, '-28,000', width: 50),
      _seg(0, 500, 228, '2,360,681', width: 60),
      _seg(0, 30, 241, '09:27:33 WIB', width: 65),
      _seg(0, 130, 241, 'WARTEG PUTRA GADING BAHAR - TANGSEL', width: 200),

      // Row 2
      _seg(0, 30, 268, '01 Nov 2026', width: 60),
      _seg(0, 130, 268, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 268, '-48,000', width: 50),
      _seg(0, 500, 268, '2,312,681', width: 60),
      _seg(0, 30, 281, '09:45:08 WIB', width: 65),
      _seg(0, 130, 281, 'KOPI DOMU BSD QR - TANGSEL', width: 160),

      // Row 3
      _seg(0, 30, 308, '01 Nov 2026', width: 60),
      _seg(0, 130, 308, 'Transfer', width: 50),
      _seg(0, 385, 308, '-140,500', width: 55),
      _seg(0, 500, 308, '2,172,181', width: 60),
      _seg(0, 30, 321, '11:00:50 WIB', width: 65),
      _seg(0, 130, 321, 'BNI - DIN AMALIA SHALIHA', width: 140),

      // Row 4
      _seg(0, 30, 348, '01 Nov 2026', width: 60),
      _seg(0, 130, 348, 'Transfer', width: 50),
      _seg(0, 390, 348, '+24,000', width: 50),
      _seg(0, 500, 348, '2,196,181', width: 60),
      _seg(0, 30, 361, '11:07:31 WIB', width: 65),
      _seg(0, 130, 361, 'BNI - DIN AMALIA SHALIHA', width: 140),

      // Row 5 (+15,000)
      _seg(0, 30, 388, '01 Nov 2026', width: 60),
      _seg(0, 130, 388, 'Transfer', width: 50),
      _seg(0, 390, 388, '+15,000', width: 50),
      _seg(0, 500, 388, '2,211,181', width: 60),
      _seg(0, 30, 401, '11:08:36 WIB', width: 65),
      _seg(0, 130, 401, 'BNI - DIN AMALIA SHALIHA', width: 140),

      // Row 6
      _seg(0, 30, 428, '01 Nov 2026', width: 60),
      _seg(0, 130, 428, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 428, '-13,000', width: 50),
      _seg(0, 500, 428, '2,198,181', width: 60),
      _seg(0, 30, 441, '17:17:02 WIB', width: 65),
      _seg(0, 130, 441, 'WARTEG PUTRA GADING BAHAR - TANGSEL', width: 200),

      // Row 7 (-15,000 opposite direction same day)
      _seg(0, 30, 468, '01 Nov 2026', width: 60),
      _seg(0, 130, 468, 'Transfer', width: 50),
      _seg(0, 390, 468, '-15,000', width: 50),
      _seg(0, 500, 468, '2,183,181', width: 60),
      _seg(0, 30, 481, '18:49:26 WIB', width: 65),
      _seg(0, 130, 481, 'BNI - DIN AMALIA SHALIHA', width: 140),

      // Row 8
      _seg(0, 30, 508, '02 Nov 2026', width: 60),
      _seg(0, 130, 508, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 508, '-14,000', width: 50),
      _seg(0, 500, 508, '2,169,181', width: 60),
      _seg(0, 30, 521, '08:27:07 WIB', width: 65),
      _seg(0, 130, 521, 'WARTEG PUTRA GADING BAHAR - TANGSEL', width: 200),

      // Row 9
      _seg(0, 30, 548, '02 Nov 2026', width: 60),
      _seg(0, 130, 548, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 548, '-17,000', width: 50),
      _seg(0, 500, 548, '2,152,181', width: 60),
      _seg(0, 30, 561, '10:43:52 WIB', width: 65),
      _seg(0, 130, 561, 'WARUNG NASI MAMAH RIKO 2 - TANGERANG', width: 210),

      // Row 10 (+1,000,000)
      _seg(0, 30, 588, '02 Nov 2026', width: 60),
      _seg(0, 130, 588, 'Lainnya', width: 50),
      _seg(0, 380, 588, '+1,000,000', width: 60),
      _seg(0, 500, 588, '3,152,181', width: 60),
      _seg(0, 30, 601, '18:21:50 WIB', width: 65),
      _seg(
        0,
        130,
        601,
        'KARTU 4616994837861923 0760 JL. PUSPITEK SERPTAN G',
        width: 230,
      ),

      // Row 11
      _seg(0, 30, 628, '02 Nov 2026', width: 60),
      _seg(0, 130, 628, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 628, '-20,000', width: 50),
      _seg(0, 500, 628, '3,132,181', width: 60),
      _seg(0, 30, 641, '18:54:16 WIB', width: 65),
      _seg(0, 130, 641, 'NASI GORENG BABEH, SERPON - TANGSEL', width: 200),

      // Page 1 footer
      _seg(
        0,
        80,
        740,
        'PT Bank Negara Indonesia (Persero) Tbk. berizin dan diawasi oleh Otoritas Jasa Keuangan (OJK)',
        width: 390,
      ),
      _seg(0, 80, 752, 'peserta penjaminan Lembaga Penjamin Simpanan (LPS).', width: 260),
      _seg(0, 520, 746, '1 dari 12', width: 45),

      // Page 2 WITHOUT repeated column headers (must carry forward column bounds)
      _seg(1, 30, 60, '03 Nov 2026', width: 60),
      _seg(1, 130, 60, 'Pembayaran Qris', width: 90),
      _seg(1, 390, 60, '-32,181', width: 50),
      _seg(1, 500, 60, '3,100,000', width: 60),
      _seg(1, 30, 73, '07:15:00 WIB', width: 65),
      _seg(1, 130, 73, 'WARTEG PAGI - TANGSEL', width: 150),
      _seg(1, 520, 746, '2 dari 12', width: 45),
    ];

    final result = BniPdfParser.parse(
      PdfExtractResult(pageCount: 2, lines: lines, rawText: 'BNI Laporan Mutasi'),
      keywordRules: [wartegRule, nasgorRule],
    );

    expect(result.format, StatementFormat.bni);
    expect(result.pageCount, 2);
    expect(result.summary.periodLabel, '1 - 30 November 2026');
    expect(result.summary.accountLabel, 'TAPLUS MUDA - 2117559713');
    expect(result.summary.openingBalance, 2388681);
    expect(result.summary.totalIncome, 743500);
    expect(result.summary.totalExpense, 32181);
    expect(result.summary.closingBalance, 3100000);
    expect(result.summary.mismatchedRowIds, isEmpty);
    expect(result.summary.balanceMatchesRows, isTrue);

    expect(result.items, hasLength(12));

    final first = result.items[0];
    expect(first.occurredAt, DateTime(2026, 11, 1, 9, 27, 33));
    expect(first.title, 'Pembayaran Qris - WARTEG PUTRA GADING');
    expect(first.note, isEmpty);
    expect(first.amount, 28000);
    expect(first.type, 'expense');
    expect(first.categoryId, 'cat-exp-food');
    expect(first.confidence, ConfidenceLevel.high);

    // Same-day opposite direction 15,000 transfers
    expect(result.items[4].amount, 15000);
    expect(result.items[4].type, 'income');
    expect(result.items[4].occurredAt, DateTime(2026, 11, 1, 11, 8, 36));
    expect(result.items[6].amount, 15000);
    expect(result.items[6].type, 'expense');
    expect(result.items[6].occurredAt, DateTime(2026, 11, 1, 18, 49, 26));

    // Row 10 (+1,000,000 Lainnya)
    expect(result.items[9].title, 'KARTU 0760 JL.');
    expect(result.items[9].note, isEmpty);
    expect(result.items[9].amount, 1000000);
    expect(result.items[9].type, 'income');

    // Row 11 (Nasi goreng keyword)
    expect(result.items[10].categoryName, 'Makanan');

    // Page 2 row carried forward without repeated header
    final page2Row = result.items[11];
    expect(page2Row.occurredAt, DateTime(2026, 11, 3, 7, 15, 0));
    expect(page2Row.title, 'Pembayaran Qris - WARTEG PAGI');
    expect(page2Row.amount, 32181);
    expect(page2Row.type, 'expense');
    expect(page2Row.confidence, ConfidenceLevel.high);
  });

  test('flags mismatched running balance row and recomputes after edit', () {
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI'),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening'),
      _seg(0, 50, 120, 'Saldo Awal'),
      _seg(0, 50, 136, '1,000,000'),
      _seg(0, 30, 170, 'Tanggal & Waktu'),
      _seg(0, 130, 170, 'Rincian Transaksi'),
      _seg(0, 380, 170, 'Nominal (IDR)'),
      _seg(0, 495, 170, 'Saldo (IDR)'),

      _seg(0, 30, 220, '01 Nov 2026'),
      _seg(0, 130, 220, 'Pembayaran Qris'),
      _seg(0, 390, 220, '-50,000'),
      _seg(0, 500, 220, '950,000'),
      _seg(0, 130, 233, 'WARTEG A'),

      // Intentionally wrong nominal (-20,000 instead of -25,000) vs saldo 925,000
      _seg(0, 30, 260, '01 Nov 2026'),
      _seg(0, 130, 260, 'Pembayaran Qris'),
      _seg(0, 390, 260, '-20,000'),
      _seg(0, 500, 260, '925,000'),
      _seg(0, 130, 273, 'WARTEG B'),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'BNI'),
    );

    expect(parsed.items, hasLength(2));
    expect(parsed.summary.balanceMatchesRows, isFalse);
    expect(parsed.summary.mismatchedRowIds, contains(parsed.items[1].id));
    expect(parsed.items[1].confidence, ConfidenceLevel.low);

    // Fix amount to 25,000 -> verifyBalances clears mismatch
    final fixed = [
      parsed.items[0],
      parsed.items[1].copyWith(amount: 25000),
    ];
    final recomputed = BniPdfParser.verifyBalances(
      parsed.summary,
      fixed,
      rowBalances: parsed.rowBalances,
    );
    expect(recomputed.mismatchedRowIds, isEmpty);
    expect(recomputed.balanceMatchesRows, isTrue);
  });

  test('supports Indonesian and English month abbreviations', () {
    final months = [
      ('05 Mei 2026', 5),
      ('06 May 2026', 5),
      ('07 Agu 2026', 8),
      ('08 Agt 2026', 8),
      ('09 Aug 2026', 8),
      ('10 Okt 2026', 10),
      ('11 Oct 2026', 10),
      ('12 Des 2026', 12),
      ('13 Dec 2026', 12),
    ];

    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI'),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening'),
      _seg(0, 30, 170, 'Tanggal & Waktu'),
      _seg(0, 130, 170, 'Rincian Transaksi'),
      _seg(0, 380, 170, 'Nominal (IDR)'),
      _seg(0, 495, 170, 'Saldo (IDR)'),
    ];

    var y = 210.0;
    for (final (dateLabel, _) in months) {
      lines.addAll([
        _seg(0, 30, y, dateLabel),
        _seg(0, 130, y, 'Transfer'),
        _seg(0, 390, y, '-10,000'),
        _seg(0, 130, y + 12, 'TOKO $dateLabel'),
      ]);
      y += 32;
    }

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'BNI'),
    );

    expect(parsed.items, hasLength(months.length));
    for (var i = 0; i < months.length; i++) {
      expect(parsed.items[i].occurredAt.month, months[i].$2);
    }
  });

  test('falls back to generic parser for non-BNI statement layout', () {
    final lines = <PdfPageLine>[
      _seg(0, 20, 40, 'Mutasi Rekening Umum'),
      _seg(0, 20, 80, '14/11/2026', width: 60),
      _seg(0, 100, 80, 'INDOMARET BSD', width: 120),
      _seg(0, 300, 80, '-Rp 35.000', width: 70),
      _seg(0, 20, 104, '15/11/2026', width: 60),
      _seg(0, 100, 104, 'REFUND TOKOPEDIA', width: 120),
      _seg(0, 300, 104, 'CR 50.000', width: 70),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(
        pageCount: 1,
        lines: lines,
        rawText: 'Mutasi Rekening Umum',
      ),
    );

    expect(parsed.format, StatementFormat.generic);
    expect(parsed.items, hasLength(2));
    expect(parsed.items[0].occurredAt, DateTime(2026, 11, 14));
    expect(parsed.items[0].amount, 35000);
    expect(parsed.items[0].type, 'expense');
    expect(parsed.items[1].occurredAt, DateTime(2026, 11, 15));
    expect(parsed.items[1].amount, 50000);
    expect(parsed.items[1].type, 'income');
  });

  test('returns empty items for blank or image-only PDF extract', () {
    final parsed = BniPdfParser.parse(
      const PdfExtractResult(pageCount: 3, lines: [], rawText: '   '),
    );

    expect(parsed.items, isEmpty);
    expect(parsed.summary.balanceMatchesRows, isNull);
  });

  test('merges word-by-word PDF segments within the same cell', () {
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI', width: 25),
      _seg(0, 390, 30, 'Laporan', width: 38),
      _seg(0, 431, 30, 'Mutasi', width: 32),
      _seg(0, 466, 30, 'Rekening', width: 42),

      _seg(0, 30, 170, 'Tanggal', width: 36),
      _seg(0, 69, 170, '&', width: 8),
      _seg(0, 80, 170, 'Waktu', width: 30),
      _seg(0, 140, 170, 'Rincian', width: 34),
      _seg(0, 177, 170, 'Transaksi', width: 44),
      _seg(0, 380, 170, 'Nominal', width: 38),
      _seg(0, 421, 170, '(IDR)', width: 24),
      _seg(0, 495, 170, 'Saldo', width: 28),
      _seg(0, 526, 170, '(IDR)', width: 24),

      _seg(0, 30, 220, '01', width: 12),
      _seg(0, 45, 220, 'Nov', width: 20),
      _seg(0, 68, 220, '2026', width: 24),
      _seg(0, 140, 220, 'Pembayaran', width: 55),
      _seg(0, 198, 220, 'Qris', width: 22),
      _seg(0, 395, 220, '-28,000', width: 42),
      _seg(0, 500, 220, '972,000', width: 44),
      _seg(0, 30, 234, '09:27:33', width: 42),
      _seg(0, 75, 234, 'WIB', width: 20),
      _seg(0, 140, 234, 'WARTEG', width: 42),
      _seg(0, 185, 234, 'BAHARI', width: 40),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: ''),
    );

    expect(parsed.format, StatementFormat.bni);
    expect(parsed.items, hasLength(1));
    expect(parsed.items.single.occurredAt, DateTime(2026, 11, 1, 9, 27, 33));
    expect(parsed.items.single.note, isEmpty);
    expect(parsed.items.single.title, 'Pembayaran Qris - WARTEG BAHARI');
    expect(parsed.items.single.amount, 28000);
  });

  test('reports balanceMatchesRows false when trailing row is dropped even if banner math matches', () {
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI', width: 50),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 50, 120, 'Saldo Awal', width: 60),
      _seg(0, 180, 120, 'Total Pemasukan', width: 80),
      _seg(0, 330, 120, 'Total Pengeluaran', width: 90),
      _seg(0, 480, 120, 'Saldo Akhir', width: 60),
      _seg(0, 50, 136, '1,000,000', width: 60),
      _seg(0, 180, 136, '+0', width: 40),
      _seg(0, 330, 136, '-50,000', width: 60),
      _seg(0, 480, 136, '950,000', width: 60),

      _seg(0, 30, 170, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 170, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 170, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 170, 'Saldo (IDR)', width: 70),

      // Only row 1 (-20,000 -> 980,000) is present; row 2 (-30,000 -> 950,000) dropped.
      _seg(0, 30, 220, '01 Nov 2026', width: 60),
      _seg(0, 130, 220, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 220, '-20,000', width: 50),
      _seg(0, 500, 220, '980,000', width: 60),
      _seg(0, 130, 233, 'WARTEG A', width: 80),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'BNI'),
    );

    expect(parsed.items, hasLength(1));
    expect(parsed.summary.balanceMatchesRows, isFalse);
  });

  test('parses same-row period/account, preserves post-header account-like tx, and skips Saldo Akhir & Halaman footer', () {
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI', width: 50),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 30, 52, 'Periode: 1 - 30 November 2026', width: 180),
      _seg(0, 380, 52, 'TAPLUS MUDA - 2117559713', width: 170),

      // Unparsed banner header row followed immediately by table headers
      _seg(0, 50, 90, 'Saldo Awal', width: 60),
      _seg(0, 480, 90, 'Saldo Akhir', width: 60),

      _seg(0, 30, 130, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 130, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 130, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 130, 'Saldo (IDR)', width: 70),

      _seg(0, 130, 160, 'Saldo Awal', width: 60),
      _seg(0, 500, 160, '10,000,000', width: 65),

      // Wide right-aligned amount (+100,000,000) & account-like detail text
      _seg(0, 30, 200, '01 Nov 2026', width: 60),
      _seg(0, 130, 200, 'Transfer', width: 50),
      _seg(0, 338, 200, '+100,000,000', width: 100),
      _seg(0, 470, 200, '110,000,000', width: 90),
      _seg(0, 130, 213, 'BNI TABUNGAN - 9988776655', width: 170),

      _seg(0, 130, 250, 'Saldo Akhir', width: 60),
      _seg(0, 470, 250, '110,000,000', width: 90),
      _seg(0, 470, 740, 'Halaman 1 dari 12', width: 90),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'BNI'),
    );

    expect(parsed.summary.periodLabel, '1 - 30 November 2026');
    expect(parsed.summary.accountLabel, 'TAPLUS MUDA - 2117559713');
    expect(parsed.summary.closingBalance, isNull);
    expect(parsed.items, hasLength(1));
    expect(parsed.items.single.title, 'Transfer - BNI TABUNGAN');
    expect(parsed.items.single.note, isEmpty);
    expect(parsed.items.single.amount, 100000000);
    expect(parsed.items.single.type, 'income');
    expect(parsed.summary.balanceMatchesRows, isTrue);
  });

  test('parses BNI statement when Nominal and Saldo are vertically centered on a separate baseline', () {
    final lines = <PdfPageLine>[
      _seg(0, 28, 30, 'BNI', width: 50),
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 50, 120, 'Saldo Awal', width: 60),
      _seg(0, 50, 136, '1,000,000', width: 60),
      _seg(0, 30, 170, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 170, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 170, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 170, 'Saldo (IDR)', width: 70),

      // Row 1: date/details at y=220 and y=236; nominal/saldo centered at y=228 (> tolerance=6.0)
      _seg(0, 30, 220, '01 Nov 2026', width: 60),
      _seg(0, 130, 220, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 228, '-28,000', width: 50),
      _seg(0, 500, 228, '972,000', width: 60),
      _seg(0, 30, 236, '09:27:33 WIB', width: 65),
      _seg(0, 130, 236, 'WARTEG PUTRA GADING', width: 150),

      // Row 2: nominal/saldo centered at y=278
      _seg(0, 30, 270, '02 Nov 2026', width: 60),
      _seg(0, 130, 270, 'Transfer', width: 55),
      _seg(0, 390, 278, '+100,000', width: 55),
      _seg(0, 500, 278, '1,072,000', width: 65),
      _seg(0, 30, 286, '11:00:50 WIB', width: 65),
      _seg(0, 130, 286, 'BNI - BUDI SANTOSO', width: 140),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'BNI Laporan Mutasi'),
    );

    expect(parsed.format, StatementFormat.bni);
    expect(parsed.items, hasLength(2));
    expect(parsed.items[0].amount, 28000);
    expect(parsed.items[0].type, 'expense');
    expect(parsed.items[0].occurredAt, DateTime(2026, 11, 1, 9, 27, 33));
    expect(parsed.items[1].amount, 100000);
    expect(parsed.items[1].type, 'income');
    expect(parsed.items[1].occurredAt, DateTime(2026, 11, 2, 11, 0, 50));
    expect(parsed.summary.balanceMatchesRows, isTrue);
  });

  test('detects BNI statement from Bank Negara Indonesia footer and parses DB/CR & numeric dates', () {
    final lines = <PdfPageLine>[
      _seg(0, 390, 30, 'Laporan Mutasi Rekening', width: 170),
      _seg(0, 30, 170, 'Tanggal & Waktu', width: 80),
      _seg(0, 130, 170, 'Rincian Transaksi', width: 100),
      _seg(0, 380, 170, 'Nominal (IDR)', width: 70),
      _seg(0, 495, 170, 'Saldo (IDR)', width: 70),

      _seg(0, 30, 220, '01/11/2026', width: 60),
      _seg(0, 130, 220, 'Pembayaran Qris', width: 90),
      _seg(0, 390, 220, '28,000.00 DB', width: 70),
      _seg(0, 500, 220, '972,000.00', width: 65),
      _seg(0, 130, 234, 'WARTEG A', width: 80),

      _seg(0, 30, 260, '02 Nov 26', width: 60),
      _seg(0, 130, 260, 'Transfer', width: 55),
      _seg(0, 390, 260, '50,000 CR', width: 60),
      _seg(0, 500, 260, '1,022,000', width: 65),
      _seg(0, 130, 274, 'BUDI SANTOSO', width: 100),

      _seg(0, 80, 740, 'PT Bank Negara Indonesia (Persero) Tbk. berizin dan diawasi OJK', width: 350),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: ''),
    );

    expect(parsed.format, StatementFormat.bni);
    expect(parsed.items, hasLength(2));
    expect(parsed.items[0].occurredAt, DateTime(2026, 11, 1));
    expect(parsed.items[0].amount, 28000);
    expect(parsed.items[0].type, 'expense');
    expect(parsed.items[1].occurredAt, DateTime(2026, 11, 2));
    expect(parsed.items[1].amount, 50000);
    expect(parsed.items[1].type, 'income');
  });

  test('generic parser handles multi-line rows where amount is on the following line', () {
    final lines = <PdfPageLine>[
      _seg(0, 20, 40, 'e-Statement Rekening'),
      _seg(0, 20, 80, '14 Nov 2026', width: 70),
      _seg(0, 120, 80, 'Pembayaran QRIS Indomaret BSD', width: 180),
      _seg(0, 360, 96, '-Rp 35.000', width: 70),

      _seg(0, 20, 124, '15/11/2026', width: 70),
      _seg(0, 120, 124, 'Transfer Masuk dari Budi', width: 160),
      _seg(0, 360, 140, '+Rp 150.000', width: 80),
    ];

    final parsed = BniPdfParser.parse(
      PdfExtractResult(pageCount: 1, lines: lines, rawText: 'e-Statement'),
    );

    expect(parsed.format, StatementFormat.generic);
    expect(parsed.items, hasLength(2));
    expect(parsed.items[0].occurredAt, DateTime(2026, 11, 14));
    expect(parsed.items[0].amount, 35000);
    expect(parsed.items[0].type, 'expense');
    expect(parsed.items[1].occurredAt, DateTime(2026, 11, 15));
    expect(parsed.items[1].amount, 150000);
    expect(parsed.items[1].type, 'income');
  });
}
