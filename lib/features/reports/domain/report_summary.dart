/// Per-category expense share within a monthly report summary.
class CategoryBreakdown {
  const CategoryBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.iconKey,
    required this.amount,
    required this.share,
  });

  final String categoryId;
  final String categoryName;
  final String iconKey;
  final int amount;
  final double share;
}

/// Monthly cashflow summary excluding internal transfers.
class MonthlySummary {
  const MonthlySummary({
    required this.income,
    required this.expense,
    required this.net,
    required this.categoryBreakdown,
  });

  final int income;
  final int expense;
  final int net;
  final List<CategoryBreakdown> categoryBreakdown;
}
