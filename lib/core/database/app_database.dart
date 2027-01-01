import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'schema_v1.dart';

/// Opens and migrates Klippy's local SQLite database.
abstract final class AppDatabase {
  static const int version = 2;
  static const String defaultFileName = 'klippy.db';

  /// Opens the SQLite database using [factory] (defaults to platform
  /// [databaseFactory]). Passing [inMemoryDatabasePath] creates an isolated
  /// in-memory instance for tests.
  static Future<Database> open({
    String? dbPath,
    DatabaseFactory? factory,
  }) async {
    final resolvedFactory = factory ?? databaseFactory;
    final resolvedPath =
        dbPath ?? p.join(await resolvedFactory.getDatabasesPath(), defaultFileName);
    final isInMemory = resolvedPath == inMemoryDatabasePath;

    return resolvedFactory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: version,
        singleInstance: !isInMemory,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, dbVersion) async {
          await SchemaV1.createTables(db);
          await SchemaV1.seedInitialData(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await SchemaV1.seedSnackCategoryMigration(db);
          }
        },
      ),
    );
  }
}
