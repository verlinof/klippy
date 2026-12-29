import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/features/scan/domain/duplicate_detector.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';

ParsedTransaction _parsed({
  required String id,
  required String title,
  required int amount,
  String type = 'expense',
  DateTime? occurredAt,
  bool isDuplicate = false,
  String? duplicateOfId,
  bool selected = true,
}) {
  return ParsedTransaction(
    id: id,
    title: title,
    amount: amount,
    type: type,
    occurredAt: occurredAt ?? DateTime(2026, 12, 28, 12, 0),
    confidence: ConfidenceLevel.high,
    note: '',
    isDuplicate: isDuplicate,
    duplicateOfId: duplicateOfId,
    selected: selected,
    rawLine: '$title $amount',
  );
}

void main() {
  group('DuplicateDetector.markDuplicates', () {
    test('flags exact match on same wallet, date, amount, and title', () {
      final items = [
        _parsed(id: 'p1', title: 'Kopi Kenangan', amount: 28000),
      ];
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'gopay',
          type: 'expense',
          amount: 28000,
          title: 'Kopi Kenangan',
          occurredAt: DateTime(2026, 12, 28, 9, 15),
        ),
      ];

      final result = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'gopay',
      );

      expect(result.single.isDuplicate, isTrue);
      expect(result.single.duplicateOfId, 'e1');
      expect(result.single.selected, isFalse);
    });

    test('matches within +/- 1 calendar day window and rejects 2 days apart', () {
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'mandiri',
          type: 'expense',
          amount: 55000,
          title: 'Indomaret Sudirman',
          occurredAt: DateTime(2026, 12, 28, 23, 30),
        ),
      ];
      final items = [
        _parsed(
          id: 'within',
          title: 'Indomaret Sudirman',
          amount: 55000,
          occurredAt: DateTime(2026, 12, 29, 1, 0),
        ),
        _parsed(
          id: 'outside',
          title: 'Indomaret Sudirman',
          amount: 55000,
          occurredAt: DateTime(2026, 12, 30, 0, 10),
        ),
      ];

      final result = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'mandiri',
      );

      expect(result[0].isDuplicate, isTrue);
      expect(result[0].selected, isFalse);
      expect(result[1].isDuplicate, isFalse);
      expect(result[1].duplicateOfId, isNull);
      expect(result[1].selected, isTrue);
    });

    test('does not flag two distinct same-day purchases with identical amount', () {
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'gopay',
          type: 'expense',
          amount: 20000,
          title: 'GoRide Kantor',
          occurredAt: DateTime(2026, 12, 28, 8, 30),
        ),
      ];
      final items = [
        _parsed(
          id: 'p1',
          title: 'Kopi Kenangan',
          amount: 20000,
          occurredAt: DateTime(2026, 12, 28, 13, 0),
        ),
      ];

      final result = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'gopay',
      );

      expect(result.single.isDuplicate, isFalse);
      expect(result.single.duplicateOfId, isNull);
      expect(result.single.selected, isTrue);
    });

    test('does not falsely match two transfers sharing only the word transfer', () {
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'bni',
          type: 'expense',
          amount: 100000,
          title: 'Transfer Budi',
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];
      final items = [
        _parsed(
          id: 'p1',
          title: 'Transfer Ani',
          amount: 100000,
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];

      final result = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'bni',
      );

      expect(result.single.isDuplicate, isFalse);
      expect(result.single.selected, isTrue);
    });

    test('matches substring titles when shorter normalized title has length >= 4', () {
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'mandiri',
          type: 'expense',
          amount: 32000,
          title: 'Kopi Kenangan Menara Sudirman',
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];
      final items = [
        _parsed(
          id: 'p1',
          title: 'Kopi Kenangan',
          amount: 32000,
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];

      final result = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'mandiri',
      );

      expect(result.single.isDuplicate, isTrue);
      expect(result.single.duplicateOfId, 'e1');
    });

    test('matches outbound side of transfer for source wallet and inbound for destination', () {
      final existing = [
        ExistingTransactionRef(
          id: 'tr1',
          walletId: 'mandiri',
          toWalletId: 'gopay',
          type: 'transfer',
          amount: 200000,
          title: 'Top Up GoPay',
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];
      final expenseItem = _parsed(
        id: 'p-out',
        title: 'Top Up GoPay',
        amount: 200000,
        type: 'expense',
      );
      final incomeItem = _parsed(
        id: 'p-in',
        title: 'Top Up GoPay',
        amount: 200000,
        type: 'income',
      );

      final onMandiri = DuplicateDetector.markDuplicates(
        [expenseItem, incomeItem],
        existing,
        targetWalletId: 'mandiri',
      );
      expect(onMandiri[0].isDuplicate, isTrue);
      expect(onMandiri[0].duplicateOfId, 'tr1');
      expect(onMandiri[1].isDuplicate, isFalse);

      final onGopay = DuplicateDetector.markDuplicates(
        [expenseItem, incomeItem],
        existing,
        targetWalletId: 'gopay',
      );
      expect(onGopay[0].isDuplicate, isFalse);
      expect(onGopay[1].isDuplicate, isTrue);
      expect(onGopay[1].duplicateOfId, 'tr1');
    });

    test('resets duplicate flags and restores selected when targetWalletId changes', () {
      final existing = [
        ExistingTransactionRef(
          id: 'e1',
          walletId: 'bni',
          type: 'expense',
          amount: 75000,
          title: 'Shell Bensin',
          occurredAt: DateTime(2026, 12, 28),
        ),
      ];
      final items = [
        _parsed(
          id: 'p1',
          title: 'Shell Bensin',
          amount: 75000,
          isDuplicate: true,
          duplicateOfId: 'e1',
          selected: false,
        ),
      ];

      final onMandiri = DuplicateDetector.markDuplicates(
        items,
        existing,
        targetWalletId: 'mandiri',
      );
      expect(onMandiri.single.isDuplicate, isFalse);
      expect(onMandiri.single.duplicateOfId, isNull);
      expect(onMandiri.single.selected, isTrue);

      final backOnBni = DuplicateDetector.markDuplicates(
        onMandiri,
        existing,
        targetWalletId: 'bni',
      );
      expect(backOnBni.single.isDuplicate, isTrue);
      expect(backOnBni.single.duplicateOfId, 'e1');
      expect(backOnBni.single.selected, isFalse);
    });
  });
}
