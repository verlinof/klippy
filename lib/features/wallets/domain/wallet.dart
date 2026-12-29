/// Immutable domain model representing a user wallet or account.
class Wallet {
  const Wallet({
    required this.id,
    required this.name,
    required this.kind,
    required this.initialBalance,
    required this.isArchived,
    required this.sortOrder,
    required this.createdAt,
    this.balance = 0,
  });

  final String id;
  final String name;
  final String kind;
  final int initialBalance;
  final bool isArchived;
  final int sortOrder;
  final DateTime createdAt;
  final int balance;

  Wallet copyWith({
    String? id,
    String? name,
    String? kind,
    int? initialBalance,
    bool? isArchived,
    int? sortOrder,
    DateTime? createdAt,
    int? balance,
  }) {
    return Wallet(
      id: id ?? this.id,
      name: name ?? this.name,
      kind: kind ?? this.kind,
      initialBalance: initialBalance ?? this.initialBalance,
      isArchived: isArchived ?? this.isArchived,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      balance: balance ?? this.balance,
    );
  }
}
