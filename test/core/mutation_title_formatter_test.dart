import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/core/utils/mutation_title_formatter.dart';

void main() {
  group('MutationTitleFormatter.combine', () {
    test('formats screenshot QRIS, E-Wallet, and Biaya examples to max 3 words', () {
      expect(
        MutationTitleFormatter.combine(
          label: 'Pembayaran QRIS',
          description: 'WR. NASI KHAS SUNDA, PGDA - TANGE...',
        ),
        'Pembayaran QRIS - WR. NASI KHAS',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Pembayaran QRIS',
          description: 'BUBUR AYAM JUNA, SAMARA V - TANG...',
        ),
        'Pembayaran QRIS - BUBUR AYAM JUNA',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Pembayaran QRIS',
          description: 'KOPI DOMU BSD QR - TANGSEL',
        ),
        'Pembayaran QRIS - KOPI DOMU BSD',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'E-Wallet',
          description: 'TOP UP GOPAY 6285733841588',
        ),
        'E-Wallet - TOP UP GOPAY',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Biaya',
          description: 'EWALLET TOP UP GOPAY',
        ),
        'Biaya - EWALLET TOP UP',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Pembayaran QRIS',
          description: 'SOTO SEMARANG BU DIYAH - TANGSEL',
        ),
        'Pembayaran QRIS - SOTO SEMARANG BU',
      );
    });

    test('preserves recipient name after short single-word bank prefix', () {
      expect(
        MutationTitleFormatter.combine(
          label: 'Transfer',
          description: 'BNI - DIN AMALIA SHALIHA',
        ),
        'Transfer - BNI DIN AMALIA',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Transfer',
          description: 'BNI · TEGAR HADMAYUARDI',
        ),
        'Transfer - BNI TEGAR HADMAYUARDI',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'E-Wallet',
          description: 'DANA · 628821',
        ),
        'E-Wallet - DANA',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Transfer',
          description: 'BNI TABUNGAN - 9988776655',
        ),
        'Transfer - BNI TABUNGAN',
      );
    });

    test('handles generic label, empty description, standalone trim, and multi-line subtitles', () {
      expect(
        MutationTitleFormatter.combine(
          label: 'Lainnya',
          description: 'Pengkreditan gaji',
        ),
        'Pengkreditan gaji',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Transfer',
          description: '',
        ),
        'Transfer',
      );
      expect(
        MutationTitleFormatter.combine(
          label: 'Tarik Tunai',
          description:
              'Penarikan tunai di ATM · BANK MANDIRI MLG ID MORODADIPRIMA 01',
        ),
        'Tarik Tunai - Penarikan tunai di',
      );
      expect(
        MutationTitleFormatter.shortenStandalone(
          'Status Transaksi Dikirim ke Bank oleh Penerima Rincian Transfer Bank',
        ),
        'Status Transaksi Dikirim',
      );
      expect(
        MutationTitleFormatter.combine(
          label: '',
          description: '',
        ),
        'Transaksi',
      );
    });
  });
}
