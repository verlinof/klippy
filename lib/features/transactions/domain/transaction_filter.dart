/// Immutable filter criteria for querying the transaction ledger.
class TransactionFilter {
  const TransactionFilter({
    this.month,
    this.walletId,
    this.categoryId,
    this.type,
    this.query,
  });

  final DateTime? month;
  final String? walletId;
  final String? categoryId;
  final String? type;
  final String? query;

  bool get hasActiveFilters =>
      walletId != null ||
      categoryId != null ||
      type != null ||
      (query != null && query!.trim().isNotEmpty);

  TransactionFilter copyWith({
    DateTime? month,
    bool clearMonth = false,
    String? walletId,
    bool clearWallet = false,
    String? categoryId,
    bool clearCategory = false,
    String? type,
    bool clearType = false,
    String? query,
    bool clearQuery = false,
  }) {
    return TransactionFilter(
      month: clearMonth ? null : (month ?? this.month),
      walletId: clearWallet ? null : (walletId ?? this.walletId),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      type: clearType ? null : (type ?? this.type),
      query: clearQuery ? null : (query ?? this.query),
    );
  }
}
