import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/core/utils/csv_exporter.dart';

void main() {
  group('CsvExporter.serialize', () {
    test('returns header only when rows are empty', () {
      expect(
        CsvExporter.serialize(const []),
        'date,type,wallet,to_wallet,category,title,amount,source,note',
      );
    });

    test('serializes expense, income, and transfer rows', () {
      final csv = CsvExporter.serialize([
        CsvExportRow(
          date: DateTime(2026, 12, 28),
          type: 'expense',
          wallet: 'BNI',
          category: 'Makanan',
          title: 'Kopi Kenangan',
          amount: 28000,
          source: 'ocr',
          note: 'Pagi',
        ),
        CsvExportRow(
          date: DateTime(2026, 12, 29),
          type: 'transfer',
          wallet: 'Mandiri',
          toWallet: 'GoPay',
          category: '',
          title: 'Top up GoPay',
          amount: 200000,
          source: 'manual',
          note: '',
        ),
      ]);

      final lines = csv.split('\n');
      expect(lines.length, 3);
      expect(
        lines[0],
        'date,type,wallet,to_wallet,category,title,amount,source,note',
      );
      expect(
        lines[1],
        '2026-12-28,expense,BNI,,Makanan,Kopi Kenangan,28000,ocr,Pagi',
      );
      expect(
        lines[2],
        '2026-12-29,transfer,Mandiri,GoPay,,Top up GoPay,200000,manual,',
      );
    });

    test('escapes commas, quotes, and newlines per RFC-4180', () {
      final csv = CsvExporter.serialize([
        CsvExportRow(
          date: DateTime(2026, 12, 30),
          type: 'expense',
          wallet: 'GoPay',
          category: 'Belanja',
          title: 'Toko "Maju", Jakarta',
          amount: 150000,
          source: 'manual',
          note: 'Baris 1\nBaris 2',
        ),
      ]);

      expect(
        csv,
        'date,type,wallet,to_wallet,category,title,amount,source,note\n'
        '2026-12-30,expense,GoPay,,Belanja,"Toko ""Maju"", Jakarta",150000,manual,"Baris 1\nBaris 2"',
      );
    });
  });
}
