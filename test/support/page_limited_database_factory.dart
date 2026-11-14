import 'package:sqflite_common/sqlite_api.dart';

/// Test-only SQLite page quota: produces real SQLITE_FULL without filling disk.
class PageLimitedDatabaseFactory implements DatabaseFactory {
  PageLimitedDatabaseFactory(this.delegate);
  final DatabaseFactory delegate;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    final database = await delegate.openDatabase(path, options: options);
    final pages =
        (await database.rawQuery('PRAGMA page_count')).single.values.single
            as int;
    await database.rawQuery('PRAGMA max_page_count=$pages');
    return database;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Test factory supports openDatabase only');
}
