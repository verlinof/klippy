/// Immutable input model used to create or batch-insert transactions.
class TransactionDraft {
  const TransactionDraft({
    required this.walletId,
    this.toWalletId,
    this.categoryId,
    required this.type,
    required this.amount,
    required this.title,
    this.note = '',
    required this.occurredAt,
    required this.source,
  });

  final String walletId;
  final String? toWalletId;
  final String? categoryId;
  final String type;
  final int amount;
  final String title;
  final String note;
  final DateTime occurredAt;
  final String source;
}

/// Immutable domain model representing a persisted transaction row joined with
/// wallet and category display metadata.
class TransactionItem {
  const TransactionItem({
    required this.id,
    required this.walletId,
    this.toWalletId,
    this.categoryId,
    required this.type,
    required this.amount,
    required this.title,
    this.note = '',
    required this.occurredAt,
    required this.source,
    this.importBatchId,
    required this.createdAt,
    required this.updatedAt,
    this.walletName,
    this.toWalletName,
    this.categoryName,
    this.categoryIconKey,
  });

  final String id;
  final String walletId;
  final String? toWalletId;
  final String? categoryId;
  final String type;
  final int amount;
  final String title;
  final String note;
  final DateTime occurredAt;
  final String source;
  final String? importBatchId;
  final DateTime createdAt;
  final DateTime updatedAt;

  final String? walletName;
  final String? toWalletName;
  final String? categoryName;
  final String? categoryIconKey;

  TransactionItem copyWith({
    String? id,
    String? walletId,
    String? toWalletId,
    bool clearToWalletId = false,
    String? categoryId,
    bool clearCategoryId = false,
    String? type,
    int? amount,
    String? title,
    String? note,
    DateTime? occurredAt,
    String? source,
    String? importBatchId,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? walletName,
    String? toWalletName,
    bool clearToWalletName = false,
    String? categoryName,
    bool clearCategoryName = false,
    String? categoryIconKey,
    bool clearCategoryIconKey = false,
  }) {
    return TransactionItem(
      id: id ?? this.id,
      walletId: walletId ?? this.walletId,
      toWalletId: clearToWalletId ? null : (toWalletId ?? this.toWalletId),
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      type: type ?? this.type,
      amount: amount ?? this.amount,
      title: title ?? this.title,
      note: note ?? this.note,
      occurredAt: occurredAt ?? this.occurredAt,
      source: source ?? this.source,
      importBatchId: importBatchId ?? this.importBatchId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      walletName: walletName ?? this.walletName,
      toWalletName:
          clearToWalletName ? null : (toWalletName ?? this.toWalletName),
      categoryName:
          clearCategoryName ? null : (categoryName ?? this.categoryName),
      categoryIconKey: clearCategoryIconKey
          ? null
          : (categoryIconKey ?? this.categoryIconKey),
    );
  }
}
