import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../domain/category.dart';

/// SQLite repository for categories and auto-categorization keywords.
class CategoryRepository {
  CategoryRepository(this._db);

  final Database _db;
  static const _uuid = Uuid();

  Future<List<Category>> getCategories({String? type}) async {
    final rows = await _db.query(
      'categories',
      where: type != null ? 'type = ?' : null,
      whereArgs: type != null ? [type] : null,
      orderBy: 'sort_order ASC, name ASC',
    );

    final keywordRows = await _db.query(
      'category_keywords',
      orderBy: 'keyword ASC',
    );
    final keywordsByCategory = <String, List<CategoryKeyword>>{};
    for (final row in keywordRows) {
      final keyword = CategoryKeyword(
        id: row['id'] as String,
        categoryId: row['category_id'] as String,
        keyword: row['keyword'] as String,
      );
      keywordsByCategory.putIfAbsent(keyword.categoryId, () => []).add(keyword);
    }

    return rows.map((row) {
      final id = row['id'] as String;
      return Category(
        id: id,
        name: row['name'] as String,
        type: row['type'] as String,
        iconKey: row['icon_key'] as String,
        isDefault: (row['is_default'] as int) == 1,
        sortOrder: row['sort_order'] as int,
        keywords: List.unmodifiable(keywordsByCategory[id] ?? const []),
      );
    }).toList();
  }

  Future<List<CategoryKeywordWithMeta>> getKeywordRules() async {
    final rows = await _db.rawQuery('''
      SELECT
        ck.category_id,
        c.name AS category_name,
        c.type AS category_type,
        ck.keyword
      FROM category_keywords ck
      INNER JOIN categories c ON c.id = ck.category_id
      ORDER BY LENGTH(ck.keyword) DESC, ck.keyword ASC
    ''');

    return rows
        .map(
          (row) => CategoryKeywordWithMeta(
            categoryId: row['category_id'] as String,
            categoryName: row['category_name'] as String,
            type: row['category_type'] as String,
            keyword: row['keyword'] as String,
          ),
        )
        .toList();
  }

  Future<Category> createCategory({
    required String name,
    required String type,
    required String iconKey,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Category name cannot be empty');
    }
    if (type != 'expense' && type != 'income') {
      throw ArgumentError.value(
        type,
        'type',
        'Category type must be expense or income',
      );
    }

    final maxOrderRows = await _db.rawQuery(
      'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM categories WHERE type = ?',
      [type],
    );
    final nextSortOrder = (maxOrderRows.first['max_order'] as int) + 1;
    final id = _uuid.v4();

    await _db.insert('categories', {
      'id': id,
      'name': trimmedName,
      'type': type,
      'icon_key': iconKey,
      'is_default': 0,
      'sort_order': nextSortOrder,
    });

    return Category(
      id: id,
      name: trimmedName,
      type: type,
      iconKey: iconKey,
      isDefault: false,
      sortOrder: nextSortOrder,
    );
  }

  Future<void> updateCategory({
    required String id,
    required String name,
    required String iconKey,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Category name cannot be empty');
    }

    await _db.update(
      'categories',
      {'name': trimmedName, 'icon_key': iconKey},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteCategory(String id) async {
    await _db.delete(
      'categories',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<CategoryKeyword> addKeyword(String categoryId, String keyword) async {
    final normalized = keyword.trim().toLowerCase();
    if (normalized.isEmpty) {
      throw ArgumentError.value(keyword, 'keyword', 'Keyword cannot be empty');
    }

    final existing = await _db.query(
      'category_keywords',
      where: 'category_id = ? AND keyword = ?',
      whereArgs: [categoryId, normalized],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return CategoryKeyword(
        id: existing.first['id'] as String,
        categoryId: categoryId,
        keyword: normalized,
      );
    }

    final id = _uuid.v4();
    await _db.insert('category_keywords', {
      'id': id,
      'category_id': categoryId,
      'keyword': normalized,
    });

    return CategoryKeyword(
      id: id,
      categoryId: categoryId,
      keyword: normalized,
    );
  }

  Future<void> deleteKeyword(String keywordId) async {
    await _db.delete(
      'category_keywords',
      where: 'id = ?',
      whereArgs: [keywordId],
    );
  }
}
