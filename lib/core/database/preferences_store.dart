import 'package:sqflite/sqflite.dart';

/// Lightweight key-value preferences store backed by the SQLite `preferences`
/// table.
class PreferencesStore {
  const PreferencesStore(this._db);

  final Database _db;

  Future<String?> getString(String key) async {
    final rows = await _db.query(
      'preferences',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setString(String key, String value) async {
    await _db.insert(
      'preferences',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<bool> getBool(String key, {bool defaultValue = false}) async {
    final raw = await getString(key);
    if (raw == null) return defaultValue;
    return raw == '1' || raw.toLowerCase() == 'true';
  }

  Future<void> setBool(String key, bool value) {
    return setString(key, value ? '1' : '0');
  }
}
