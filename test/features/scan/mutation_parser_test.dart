import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/features/scan/domain/mutation_parser.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';

OcrLine _line(
  String text, {
  required double left,
  required double top,
  double width = 120,
  double height = 20,
}) {
  return OcrLine(
    text,
    OcrRect(left, top, left + width, top + height),
  );
}

void main() {
  final refDate = DateTime(2026, 12, 29);

  const keywordRules = [
    CategoryKeywordRule(
      categoryId: 'cat-food',
      categoryName: 'Makanan',
      type: 'expense',
      keyword: 'kopi',
    ),
    CategoryKeywordRule(
      categoryId: 'cat-bill',
      categoryName: 'Tagihan',
      type: 'expense',
      keyword: 'pln',
    ),
    CategoryKeywordRule(
      categoryId: 'cat-salary',
      categoryName: 'Gaji',
      type: 'income',
      keyword: 'gaji',
    ),
  ];

  group('MutationParser.parse', () {
    test('parses BNI layout with DB/CR, multi-line transfer, and ignores running balance', () {
      final lines = [
        _line('BNI Mobile Banking', left: 20, top: 10, width: 220),
        _line('Saldo Akhir Rp 12.450.000', left: 20, top: 40, width: 240),
        _line('28/12/2026', left: 20, top: 80, width: 90),
        _line('Transfer Ke', left: 20, top: 108, width: 140),
        _line('Budi Santoso', left: 20, top: 132, width: 140),
        _line('150.000 DB', left: 210, top: 132, width: 100),
        _line('12.450.000', left: 330, top: 132, width: 100),
        _line('28/12/2026', left: 20, top: 170, width: 90),
        _line('Pembayaran QRIS Kopi Kenangan', left: 20, top: 198, width: 200),
        _line('28.000 DB', left: 240, top: 198, width: 90),
        _line('12.422.000', left: 350, top: 198, width: 95),
        _line('27/12/2026', left: 20, top: 236, width: 90),
        _line('Transfer Dari PT Maju Gaji', left: 20, top: 264, width: 210),
        _line('8.500.000 CR', left: 250, top: 264, width: 100),
        _line('20.922.000', left: 365, top: 264, width: 95),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        keywordRules: keywordRules,
      );

      expect(result.detectedBank, BankLayout.bni);
      expect(result.items, hasLength(3));

      expect(result.items[0].title, contains('Budi Santoso'));
      expect(result.items[0].amount, 150000);
      expect(result.items[0].type, 'expense');
      expect(result.items[0].occurredAt, refDate);

      expect(result.items[1].title, contains('Kopi Kenangan'));
      expect(result.items[1].amount, 28000);
      expect(result.items[1].type, 'expense');
      expect(result.items[1].categoryId, 'cat-food');

      expect(result.items[2].title, contains('PT Maju Gaji'));
      expect(result.items[2].amount, 8500000);
      expect(result.items[2].type, 'income');
      expect(result.items[2].categoryId, 'cat-salary');
      expect(result.items[2].occurredAt, refDate);
    });

    test('parses Mandiri Livin layout with date headers and skips summary banners', () {
      final lines = [
        _line("Livin' by Mandiri", left: 20, top: 10, width: 200),
        _line('Pemasukan', left: 20, top: 44, width: 100),
        _line('+Rp 10.000.000', left: 20, top: 68, width: 130),
        _line('Pengeluaran', left: 180, top: 44, width: 100),
        _line('-Rp 2.400.000', left: 180, top: 68, width: 130),
        _line('Selisih', left: 340, top: 44, width: 80),
        _line('+Rp 7.600.000', left: 340, top: 68, width: 120),
        _line('28 Des 2026', left: 20, top: 112, width: 120),
        _line('PLN Prabayar', left: 20, top: 146, width: 160),
        _line('-Rp 200.000,00', left: 260, top: 146, width: 140),
        _line('Refund Tokopedia', left: 20, top: 188, width: 160),
        _line('+Rp 75.000', left: 260, top: 188, width: 120),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        keywordRules: keywordRules,
      );

      expect(result.detectedBank, BankLayout.mandiri);
      expect(result.items, hasLength(2));

      expect(result.items[0].title, 'PLN Prabayar');
      expect(result.items[0].amount, 200000);
      expect(result.items[0].type, 'expense');
      expect(result.items[0].categoryId, 'cat-bill');
      expect(result.items[0].occurredAt, refDate);

      expect(result.items[1].title, 'Refund Tokopedia');
      expect(result.items[1].amount, 75000);
      expect(result.items[1].type, 'income');
      expect(result.items[1].occurredAt, refDate);
    });

    test('parses GoPay layout, strips status badges, and skips failed/cancelled rows', () {
      final lines = [
        _line('Riwayat GoPay', left: 20, top: 10, width: 180),
        _line('GoFood Ayam Geprek', left: 20, top: 60, width: 190),
        _line('-Rp 35.000', left: 290, top: 60, width: 110),
        _line('28 Des, 14:32 Berhasil', left: 20, top: 86, width: 180),
        _line('Top Up dari Mandiri', left: 20, top: 132, width: 190),
        _line('+Rp 250.000', left: 290, top: 132, width: 110),
        _line('28 Des, 10:12 Selesai', left: 20, top: 158, width: 180),
        _line('GoPay Later Tagihan', left: 20, top: 204, width: 190),
        _line('-Rp 120.000', left: 290, top: 204, width: 110),
        _line('27 Des, 19:00 Gagal', left: 20, top: 230, width: 180),
        _line('GoRide Senayan', left: 20, top: 276, width: 190),
        _line('-Rp 18.000', left: 290, top: 276, width: 110),
        _line('27 Des, 08:15 Dibatalkan', left: 20, top: 302, width: 180),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        keywordRules: keywordRules,
      );

      expect(result.detectedBank, BankLayout.gopay);
      expect(result.skippedFailedCount, 2);
      expect(result.items, hasLength(2));

      expect(result.items[0].title, 'GoFood Ayam Geprek');
      expect(result.items[0].amount, 35000);
      expect(result.items[0].type, 'expense');
      expect(result.items[0].occurredAt, refDate);

      expect(result.items[1].title, 'Top Up dari Mandiri');
      expect(result.items[1].amount, 250000);
      expect(result.items[1].type, 'income');
    });

    test('uses colorHintForBox when text has no explicit sign or direction keyword', () {
      final incomeBox = const OcrRect(260, 60, 380, 80);
      final expenseBox = const OcrRect(260, 110, 380, 130);
      final unknownBox = const OcrRect(260, 160, 380, 180);

      final lines = [
        _line('28 Des 2026', left: 20, top: 20),
        _line('Alfamart Sudirman', left: 20, top: 60),
        OcrLine('Rp 145.000', incomeBox),
        _line('Warung Makan Sederhana', left: 20, top: 110),
        OcrLine('Rp 22.000', expenseBox),
        _line('Merchant Misterius', left: 20, top: 160),
        OcrLine('Rp 99.000', unknownBox),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        colorHintForBox: (box) {
          if (box.top == 60) return DirectionHint.income;
          if (box.top == 110) return DirectionHint.expense;
          return DirectionHint.neutral;
        },
      );

      expect(result.items, hasLength(3));
      expect(result.items[0].type, 'income');
      expect(result.items[0].confidence, ConfidenceLevel.medium);
      expect(result.items[1].type, 'expense');
      expect(result.items[1].confidence, ConfidenceLevel.medium);
      expect(result.items[2].type, 'expense');
      expect(result.items[2].confidence, ConfidenceLevel.low);
    });

    test('ignores OCR dates and uses referenceDate while keeping date headers out of title', () {
      final janRef = DateTime(2026, 1, 5);
      final lines = [
        _line('28 Des', left: 20, top: 20),
        _line('Warung Kopi', left: 20, top: 56),
        _line('-Rp 15.000', left: 250, top: 56),
      ];

      final result = MutationParser.parse(lines, referenceDate: janRef);
      expect(result.items.single.title, 'Warung Kopi');
      expect(result.items.single.occurredAt, DateTime(2026, 1, 5));
    });

    test('filters noise lines (times, phone numbers, ref IDs, percentages) and handles empty input', () {
      final emptyResult = MutationParser.parse(const [], referenceDate: refDate);
      expect(emptyResult.items, isEmpty);
      expect(emptyResult.detectedBank, BankLayout.generic);
      expect(emptyResult.skippedFailedCount, 0);

      final noisyLines = [
        _line('09:41', left: 20, top: 10),
        _line('REF 123456789012', left: 20, top: 40),
        _line('081234567890', left: 20, top: 70),
        _line('Cashback 15%', left: 20, top: 100),
        _line('Saldo Awal Rp 5.000.000', left: 20, top: 130),
        _line('Toko Buku Gramedia', left: 20, top: 170),
        _line('Rp 89,000.00', left: 250, top: 170),
      ];

      final result = MutationParser.parse(noisyLines, referenceDate: refDate);
      expect(result.items, hasLength(1));
      expect(result.items.single.title, 'Toko Buku Gramedia');
      expect(result.items.single.amount, 89000);
    });

    test('parses wondr by BNI Bukti transaksi layout with subtitles and Berhasil under amounts', () {
      final lines = [
        _line('10:49', left: 16, top: 8, width: 50, height: 14),
        _line('61%', left: 340, top: 8, width: 40, height: 14),
        _line('Bukti transaksi', left: 120, top: 44, width: 150, height: 22),
        _line('kt', left: 4, top: 96, width: 22, height: 16),
        _line('Nov', left: 52, top: 96, width: 32, height: 16),
        _line('Des', left: 112, top: 96, width: 32, height: 16),
        _line('Jan', left: 172, top: 96, width: 32, height: 16),
        _line('Feb', left: 232, top: 96, width: 32, height: 16),
        _line('Mar', left: 292, top: 96, width: 32, height: 16),
        _line('05 Maret 2025', left: 20, top: 160, width: 120, height: 18),
        _line('E-Wallet', left: 82, top: 210, width: 90, height: 18),
        _line('-Rp350.000', left: 268, top: 210, width: 110, height: 18),
        _line('DANA · 628821', left: 82, top: 236, width: 120, height: 16),
        _line('Berhasil', left: 310, top: 236, width: 68, height: 16),
        _line('Transfer', left: 82, top: 292, width: 90, height: 18),
        _line('-Rp100.000', left: 268, top: 292, width: 110, height: 18),
        _line('BNI · TEGAR HADMAYUARDI', left: 82, top: 318, width: 190, height: 16),
        _line('Berhasil', left: 310, top: 318, width: 68, height: 16),
        _line('E-Wallet', left: 82, top: 374, width: 90, height: 18),
        _line('-Rp400.325', left: 268, top: 374, width: 110, height: 18),
        _line('DANA · 62815', left: 82, top: 400, width: 110, height: 16),
        _line('Berhasil', left: 310, top: 400, width: 68, height: 16),
        _line('Transfer', left: 82, top: 456, width: 90, height: 18),
        _line('-Rp3.116.000', left: 256, top: 456, width: 122, height: 18),
        _line('BNI · Ibu PUJIANTI', left: 82, top: 482, width: 150, height: 16),
        _line('Berhasil', left: 310, top: 482, width: 68, height: 16),
        _line('04 Maret 2025', left: 20, top: 540, width: 120, height: 18),
        _line('E-Wallet', left: 82, top: 590, width: 90, height: 18),
        _line('-Rp100.000', left: 268, top: 590, width: 110, height: 18),
        _line('DANA · 62821', left: 82, top: 616, width: 110, height: 16),
        _line('Berhasil', left: 310, top: 616, width: 68, height: 16),
        _line('03 Maret 2025', left: 20, top: 676, width: 120, height: 18),
        _line('Transfer', left: 82, top: 726, width: 90, height: 18),
        _line('-Rp1.896.000', left: 256, top: 726, width: 122, height: 18),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        keywordRules: keywordRules,
      );

      expect(result.items, hasLength(6));

      expect(result.items[0].title, 'E-Wallet');
      expect(result.items[0].note, 'DANA · 628821');
      expect(result.items[0].amount, 350000);
      expect(result.items[0].type, 'expense');
      expect(result.items[0].occurredAt, refDate);

      expect(result.items[1].title, 'Transfer');
      expect(result.items[1].note, 'BNI · TEGAR HADMAYUARDI');
      expect(result.items[1].amount, 100000);
      expect(result.items[1].type, 'expense');
      expect(result.items[1].occurredAt, refDate);

      expect(result.items[2].title, 'E-Wallet');
      expect(result.items[2].note, 'DANA · 62815');
      expect(result.items[2].amount, 400325);
      expect(result.items[2].occurredAt, refDate);

      expect(result.items[3].title, 'Transfer');
      expect(result.items[3].note, 'BNI · Ibu PUJIANTI');
      expect(result.items[3].amount, 3116000);
      expect(result.items[3].occurredAt, refDate);

      expect(result.items[4].title, 'E-Wallet');
      expect(result.items[4].note, 'DANA · 62821');
      expect(result.items[4].amount, 100000);
      expect(result.items[4].occurredAt, refDate);

      expect(result.items[5].title, 'Transfer');
      expect(result.items[5].note, isEmpty);
      expect(result.items[5].amount, 1896000);
      expect(result.items[5].occurredAt, refDate);
    });

    test('parses Livin by Mandiri Transaksi layout with superscript zeros, header card, and multi-line subtitles', () {
      final lines = [
        _line('Tabungan SiMakmur IDR', left: 100, top: 70, width: 200, height: 18),
        _line('BPNT CAIR', left: 140, top: 100, width: 120, height: 22),
        _line('Rp 709.50000', left: 115, top: 136, width: 170, height: 26),
        _line('Transaksi', left: 20, top: 240, width: 100, height: 22),
        _line('e-Statement', left: 290, top: 240, width: 90, height: 18),
        _line('Mei', left: 30, top: 290, width: 35, height: 18),
        _line('Juni', left: 110, top: 290, width: 40, height: 18),
        _line('Juli', left: 190, top: 290, width: 35, height: 18),
        _line('Agustus', left: 265, top: 290, width: 70, height: 18),
        _line('19 Agu 2026', left: 20, top: 344, width: 100, height: 16),
        _line('Lainnya', left: 60, top: 378, width: 80, height: 18),
        _line('+ Rp 600.00000', left: 255, top: 378, width: 130, height: 18),
        _line('Pengkreditan gaji', left: 60, top: 402, width: 140, height: 16),
        _line('0002618200000796211493970', left: 60, top: 424, width: 210, height: 14),
        _line('14 Agu 2026', left: 20, top: 472, width: 100, height: 16),
        _line('Tarik Tunai', left: 60, top: 506, width: 100, height: 18),
        _line('- Rp 1.400.000⁰⁰', left: 245, top: 506, width: 140, height: 18),
        _line('Penarikan tunai di ATM', left: 60, top: 530, width: 170, height: 16),
        _line('BANK MANDIRI MLG ID MORODADIPRIMA 01', left: 60, top: 552, width: 280, height: 14),
        _line('Lainnya', left: 60, top: 600, width: 80, height: 18),
        _line('+ Rp 1.500.000 00', left: 240, top: 600, width: 145, height: 18),
        _line('Pengkreditan gaji', left: 60, top: 624, width: 140, height: 16),
        _line('0002618200000796982156180', left: 60, top: 646, width: 210, height: 14),
        _line('Anda telah mencapai akhir mutasi transaksi bulan ini.', left: 40, top: 700, width: 320, height: 16),
      ];

      final result = MutationParser.parse(
        lines,
        referenceDate: refDate,
        keywordRules: keywordRules,
      );

      expect(result.items, hasLength(3));

      expect(result.items[0].title, 'Pengkreditan gaji');
      expect(result.items[0].note, isEmpty);
      expect(result.items[0].amount, 600000);
      expect(result.items[0].type, 'income');
      expect(result.items[0].categoryId, 'cat-salary');
      expect(result.items[0].occurredAt, refDate);

      expect(result.items[1].title, 'Tarik Tunai');
      expect(
        result.items[1].note,
        'Penarikan tunai di ATM · BANK MANDIRI MLG ID MORODADIPRIMA 01',
      );
      expect(result.items[1].amount, 1400000);
      expect(result.items[1].type, 'expense');
      expect(result.items[1].occurredAt, refDate);

      expect(result.items[2].title, 'Pengkreditan gaji');
      expect(result.items[2].note, isEmpty);
      expect(result.items[2].amount, 1500000);
      expect(result.items[2].type, 'income');
      expect(result.items[2].categoryId, 'cat-salary');
      expect(result.items[2].occurredAt, refDate);
    });
  });
}
