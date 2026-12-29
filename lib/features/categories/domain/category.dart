/// Immutable keyword rule belonging to a category.
class CategoryKeyword {
  const CategoryKeyword({
    required this.id,
    required this.categoryId,
    required this.keyword,
  });

  final String id;
  final String categoryId;
  final String keyword;
}

/// Flattened keyword rule joined with category metadata, decoupled from scan
/// domain models.
class CategoryKeywordWithMeta {
  const CategoryKeywordWithMeta({
    required this.categoryId,
    required this.categoryName,
    required this.type,
    required this.keyword,
  });

  final String categoryId;
  final String categoryName;
  final String type;
  final String keyword;
}

/// Immutable domain model representing an expense or income category.
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.iconKey,
    required this.isDefault,
    required this.sortOrder,
    this.keywords = const [],
  });

  final String id;
  final String name;
  final String type;
  final String iconKey;
  final bool isDefault;
  final int sortOrder;
  final List<CategoryKeyword> keywords;

  Category copyWith({
    String? id,
    String? name,
    String? type,
    String? iconKey,
    bool? isDefault,
    int? sortOrder,
    List<CategoryKeyword>? keywords,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      type: type ?? this.type,
      iconKey: iconKey ?? this.iconKey,
      isDefault: isDefault ?? this.isDefault,
      sortOrder: sortOrder ?? this.sortOrder,
      keywords: keywords ?? this.keywords,
    );
  }
}
