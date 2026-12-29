class OcrRect {
  const OcrRect(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
}

class OcrLine {
  const OcrLine(this.text, this.boundingBox);

  final String text;
  final OcrRect boundingBox;
}

enum DirectionHint { income, expense, neutral }

enum BankLayout { bni, mandiri, gopay, generic }

enum ConfidenceLevel { high, medium, low }

class ExistingTransactionRef {
  const ExistingTransactionRef({
    required this.id,
    required this.walletId,
    this.toWalletId,
    required this.type,
    required this.amount,
    required this.title,
    required this.occurredAt,
  });

  final String id;
  final String walletId;
  final String? toWalletId;
  final String type; // 'expense' | 'income' | 'transfer'
  final int amount;
  final String title;
  final DateTime occurredAt;
}

class CategoryKeywordRule {
  const CategoryKeywordRule({
    required this.categoryId,
    required this.categoryName,
    required this.type,
    required this.keyword,
  });

  final String categoryId;
  final String categoryName;
  final String type; // 'expense' | 'income'
  final String keyword;
}

class ParsedTransaction {
  const ParsedTransaction({
    required this.id,
    required this.title,
    required this.amount,
    required this.type,
    this.toWalletId,
    this.categoryId,
    this.categoryName,
    required this.occurredAt,
    required this.confidence,
    this.note = '',
    this.isDuplicate = false,
    this.duplicateOfId,
    this.selected = true,
    required this.rawLine,
  });

  final String id;
  final String title;
  final int amount;
  final String type; // 'expense' | 'income' | 'transfer'
  final String? toWalletId;
  final String? categoryId;
  final String? categoryName;
  final DateTime occurredAt;
  final ConfidenceLevel confidence;
  final String note;
  final bool isDuplicate;
  final String? duplicateOfId;
  final bool selected;
  final String rawLine;

  ParsedTransaction copyWith({
    String? id,
    String? title,
    int? amount,
    String? type,
    String? toWalletId,
    bool clearToWalletId = false,
    String? categoryId,
    String? categoryName,
    bool clearCategory = false,
    DateTime? occurredAt,
    ConfidenceLevel? confidence,
    String? note,
    bool? isDuplicate,
    String? duplicateOfId,
    bool clearDuplicateOfId = false,
    bool? selected,
    String? rawLine,
  }) {
    return ParsedTransaction(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      toWalletId: clearToWalletId ? null : (toWalletId ?? this.toWalletId),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      categoryName: clearCategory ? null : (categoryName ?? this.categoryName),
      occurredAt: occurredAt ?? this.occurredAt,
      confidence: confidence ?? this.confidence,
      note: note ?? this.note,
      isDuplicate: isDuplicate ?? this.isDuplicate,
      duplicateOfId:
          clearDuplicateOfId ? null : (duplicateOfId ?? this.duplicateOfId),
      selected: selected ?? this.selected,
      rawLine: rawLine ?? this.rawLine,
    );
  }
}

class ParseResult {
  const ParseResult({
    required this.detectedBank,
    required this.items,
    required this.rawText,
    this.skippedFailedCount = 0,
  });

  final BankLayout detectedBank;
  final List<ParsedTransaction> items;
  final String rawText;
  final int skippedFailedCount;
}
