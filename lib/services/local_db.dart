import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/facility.dart';
import '../models/product.dart';

/// SQLite cache. Products carry flags used for offline-first sync:
///   synced=0       -> local change not yet pushed to the server
///   deleted=1      -> delete waiting to be pushed
///   pending_delta  -> +/- stock movement waiting to be applied on the server
class LocalDb {
  LocalDb._();
  static final LocalDb instance = LocalDb._();
  Database? _db;

  static const _productsSql = '''CREATE TABLE IF NOT EXISTS products(
    id TEXT PRIMARY KEY, store_id TEXT NOT NULL, name TEXT NOT NULL, category TEXT NOT NULL,
    quantity INTEGER NOT NULL, unit TEXT NOT NULL, unit_cost REAL NOT NULL,
    expiry_date TEXT NOT NULL, image_url TEXT, local_image_path TEXT, notes TEXT, barcode TEXT,
    pending_delta INTEGER NOT NULL DEFAULT 0,
    synced INTEGER NOT NULL DEFAULT 0, deleted INTEGER NOT NULL DEFAULT 0)''';

  static const _facilitiesSql = '''CREATE TABLE IF NOT EXISTS facilities(
    id TEXT PRIMARY KEY, name TEXT NOT NULL, type TEXT NOT NULL,
    address TEXT NOT NULL, lat REAL NOT NULL, lng REAL NOT NULL, phone TEXT)''';

  /// Runs on every open, so devices with any older layout are repaired
  /// (no "table products has no column named ..." errors).
  static Future<void> _ensureSchema(Database d) async {
    await d.execute(_productsSql);
    await d.execute(_facilitiesSql);
    final cols = (await d.rawQuery('PRAGMA table_info(products)')).map((r) => r['name'] as String).toSet();
    if (!cols.contains('store_id')) {
      // very old cache: it is only a copy of the server data, so rebuild it
      await d.execute('DROP TABLE products');
      await d.execute(_productsSql);
      return;
    }
    if (!cols.contains('barcode')) await d.execute('ALTER TABLE products ADD COLUMN barcode TEXT');
    if (!cols.contains('pending_delta')) {
      await d.execute('ALTER TABLE products ADD COLUMN pending_delta INTEGER NOT NULL DEFAULT 0');
    }
  }

  Future<Database> get db async {
    _db ??= await openDatabase(
      join(await getDatabasesPath(), 'shelfwise.db'),
      version: 3,
      onCreate: (d, v) async {
        await d.execute(_productsSql);
        await d.execute(_facilitiesSql);
      },
      onOpen: _ensureSchema,
    );
    return _db!;
  }

  Future<List<Product>> products(String? storeId) async {
    if (storeId == null) return [];
    final rows = await (await db).query('products',
        where: 'deleted = 0 AND store_id = ?', whereArgs: [storeId], orderBy: 'expiry_date ASC');
    return rows.map(Product.fromDb).toList();
  }

  Future<Product?> product(String id) async {
    final rows = await (await db).query('products', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Product.fromDb(rows.first);
  }

  Future<void> upsertProduct(Product p) async =>
      (await db).insert('products', p.toDb(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<Product>> pending() async {
    final rows = await (await db).query('products', where: 'synced = 0');
    return rows.map(Product.fromDb).toList();
  }

  Future<void> hardDelete(String id) async => (await db).delete('products', where: 'id = ?', whereArgs: [id]);

  Future<void> markDeleted(String id) async =>
      (await db).update('products', {'deleted': 1, 'synced': 0}, where: 'id = ?', whereArgs: [id]);

  /// Replace everything that is already synced with the fresh server copy.
  /// Rows with pending local changes are kept (PK conflict is ignored).
  Future<void> replaceSynced(String storeId, List<Product> remote) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('products', where: 'synced = 1 AND store_id = ?', whereArgs: [storeId]);
      final batch = txn.batch();
      for (final p in remote) {
        batch.insert('products', p.toDb(), conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Facility>> facilities() async =>
      (await (await db).query('facilities')).map(Facility.fromDb).toList();

  Future<void> replaceFacilities(List<Facility> list) async {
    final d = await db;
    await d.transaction((txn) async {
      await txn.delete('facilities');
      for (final f in list) {
        await txn.insert('facilities', f.toDb());
      }
    });
  }

  Future<void> clearAll() async {
    final d = await db;
    await d.delete('products');
    await d.delete('facilities');
  }
}
