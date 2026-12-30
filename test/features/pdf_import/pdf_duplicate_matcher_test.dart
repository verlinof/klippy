import 'package:flutter_test/flutter_test.dart';
import 'package:klippy/features/pdf_import/domain/pdf_duplicate_matcher.dart';
import 'package:klippy/features/scan/domain/ocr_models.dart';

ParsedTransaction _tx({
  required String id,
  required String title,
  required int amount,
  required String type,
  required DateTime occurredAt,
}) {
  return ParsedTransaction(
    id: id,
    title: title,
    amount: amount,
    type: type,
    occurredAt: occurredAt,
    confidence: ConfidenceLevel.high,
    rawLine: title,
  );
}

void main() {
  test('marks exact same-day match as duplicate and unselects it', () {
    final items = [
      _tx(
        id: 'pdf-1',
        title: 'WARTEG PUTRA GADING BAHAR - TANGSEL',
        amount: 28000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 1, 9, 27, 33),
      ),
    ];
    final existing = [
      ExistingTransactionRef(
        id: 'db-1',
        walletId: 'w-bni',
        type: 'expense',
        amount: 28000,
        title: 'Warteg Putra Gading Bahar',
        occurredAt: DateTime(2026, 11, 1, 9, 27, 33),
      ),
    ];

    final result = PdfDuplicateMatcher.markDuplicates(
      items,
      existing,
      targetWalletId: 'w-bni',
    );

    expect(result.single.isDuplicate, isTrue);
    expect(result.single.duplicateOfId, 'db-1');
    expect(result.single.selected, isFalse);
  });

  test('does not match across different calendar days', () {
    final items = [
      _tx(
        id: 'pdf-1',
        title: 'KOPI DOMU BSD QR - TANGSEL',
        amount: 48000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 1, 23, 55, 0),
      ),
    ];
    final existing = [
      ExistingTransactionRef(
        id: 'db-1',
        walletId: 'w-bni',
        type: 'expense',
        amount: 48000,
        title: 'KOPI DOMU BSD QR - TANGSEL',
        occurredAt: DateTime(2026, 11, 2, 0, 5, 0),
      ),
    ];

    final result = PdfDuplicateMatcher.markDuplicates(
      items,
      existing,
      targetWalletId: 'w-bni',
    );

    expect(result.single.isDuplicate, isFalse);
    expect(result.single.selected, isTrue);
  });

  test('does not cross-flag same-day opposite-direction transfers', () {
    final items = [
      _tx(
        id: 'pdf-in',
        title: 'BNI - DIN AMALIA SHALIHA',
        amount: 15000,
        type: 'income',
        occurredAt: DateTime(2026, 11, 1, 11, 8, 36),
      ),
      _tx(
        id: 'pdf-out',
        title: 'BNI - DIN AMALIA SHALIHA',
        amount: 15000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 1, 18, 49, 26),
      ),
    ];
    final existing = [
      ExistingTransactionRef(
        id: 'db-out',
        walletId: 'w-bni',
        type: 'expense',
        amount: 15000,
        title: 'BNI - DIN AMALIA SHALIHA',
        occurredAt: DateTime(2026, 11, 1, 18, 49, 26),
      ),
    ];

    final result = PdfDuplicateMatcher.markDuplicates(
      items,
      existing,
      targetWalletId: 'w-bni',
    );

    expect(result[0].isDuplicate, isFalse);
    expect(result[0].selected, isTrue);
    expect(result[1].isDuplicate, isTrue);
    expect(result[1].duplicateOfId, 'db-out');
    expect(result[1].selected, isFalse);
  });

  test('enforces 1-to-1 matching prioritizing exact timestamp for repeat purchases', () {
    final items = [
      _tx(
        id: 'pdf-morning',
        title: 'WARTEG PUTRA GADING BAHAR - TANGSEL',
        amount: 13000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 1, 8, 10, 0),
      ),
      _tx(
        id: 'pdf-evening',
        title: 'WARTEG PUTRA GADING BAHAR - TANGSEL',
        amount: 13000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 1, 17, 17, 2),
      ),
    ];
    final existing = [
      ExistingTransactionRef(
        id: 'db-evening',
        walletId: 'w-bni',
        type: 'expense',
        amount: 13000,
        title: 'WARTEG PUTRA GADING BAHAR - TANGSEL',
        occurredAt: DateTime(2026, 11, 1, 17, 17, 2),
      ),
    ];

    final result = PdfDuplicateMatcher.markDuplicates(
      items,
      existing,
      targetWalletId: 'w-bni',
    );

    expect(result[0].isDuplicate, isFalse);
    expect(result[0].selected, isTrue);
    expect(result[1].isDuplicate, isTrue);
    expect(result[1].duplicateOfId, 'db-evening');
    expect(result[1].selected, isFalse);
  });

  test('handles existing transfer rows for both outbound and inbound wallet sides', () {
    final items = [
      _tx(
        id: 'pdf-in',
        title: 'Top up Gopay',
        amount: 100000,
        type: 'income',
        occurredAt: DateTime(2026, 11, 2, 10, 0, 0),
      ),
      _tx(
        id: 'pdf-out',
        title: 'Transfer ke BCA',
        amount: 250000,
        type: 'expense',
        occurredAt: DateTime(2026, 11, 2, 12, 0, 0),
      ),
    ];
    final existing = [
      ExistingTransactionRef(
        id: 'tr-in',
        walletId: 'w-mandiri',
        toWalletId: 'w-bni',
        type: 'transfer',
        amount: 100000,
        title: 'Top up Gopay',
        occurredAt: DateTime(2026, 11, 2, 10, 0, 0),
      ),
      ExistingTransactionRef(
        id: 'tr-out',
        walletId: 'w-bni',
        toWalletId: 'w-bca',
        type: 'transfer',
        amount: 250000,
        title: 'Transfer ke BCA',
        occurredAt: DateTime(2026, 11, 2, 12, 0, 0),
      ),
    ];

    final result = PdfDuplicateMatcher.markDuplicates(
      items,
      existing,
      targetWalletId: 'w-bni',
    );

    expect(result[0].isDuplicate, isTrue);
    expect(result[0].duplicateOfId, 'tr-in');
    expect(result[1].isDuplicate, isTrue);
    expect(result[1].duplicateOfId, 'tr-out');
  });
}
