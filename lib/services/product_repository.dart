import 'dart:convert';
import 'dart:io';
import '../config.dart';
import '../models/product.dart';
import '../utils/net.dart';
import 'api_client.dart';
import 'local_db.dart';

class SyncReport {
  final int failed; // pending changes the server refused
  final String? firstError;
  final int badRows; // server rows that could not be read
  const SyncReport({this.failed = 0, this.firstError, this.badRows = 0});
}

/// Offline-first repository: the UI always reads/writes SQLite;
/// sync() reconciles with the REST API when the network is available.
class ProductRepository {
  ProductRepository(this.api, this.db);
  final ApiClient api;
  final LocalDb db;

  Future<List<Product>> local(String? storeId) => db.products(storeId);
  Future<int> pendingCount() async => (await db.pending()).length;

  /// Full edit (form / new product): the absolute values are pushed.
  Future<void> saveLocal(Product p) => db.upsertProduct(p.copyWith(synced: false, pendingDelta: 0));

  /// Stock movement (sell / restock / counter scan). On a product that already exists on the
  /// server only the +/- change is queued, so two tills selling the same item never overwrite
  /// each other. Returns the quantity now shown locally.
  Future<int> applyDelta(Product p, int delta) async {
    final q = (p.quantity + delta) < 0 ? 0 : p.quantity + delta;
    final effective = q - p.quantity;
    if (effective == 0) return p.quantity;
    if (p.synced || p.pendingDelta != 0) {
      await db.upsertProduct(p.copyWith(quantity: q, pendingDelta: p.pendingDelta + effective, synced: false));
    } else {
      // new / fully edited row: the pending upsert carries the absolute quantity
      await db.upsertProduct(p.copyWith(quantity: q, synced: false));
    }
    return q;
  }

  Future<void> delete(Product p) async {
    if (p.synced) {
      await db.markDeleted(p.id); // push delete on next sync
    } else {
      await db.hardDelete(p.id); // never reached the server
    }
  }

  Future<String> _uploadImage(String path, String uid, String productId) async {
    final bytes = await File(path).readAsBytes();
    final objectPath = '$uid/$productId.jpg';
    await api.send('POST', '/storage/v1/object/${AppConfig.imageBucket}/$objectPath',
        bytes: bytes, contentType: 'image/jpeg', headers: {'x-upsert': 'true'});
    return '${AppConfig.supabaseUrl}/storage/v1/object/public/${AppConfig.imageBucket}/$objectPath';
  }

  /// Push pending changes one by one (a failing item never blocks the others),
  /// then ALWAYS pull the store's latest list.
  /// Throws OfflineException / SessionExpiredException only when nothing can be done.
  Future<SyncReport> sync(String storeId) async {
    final uid = api.auth.session?.userId;
    if (uid == null) return const SyncReport();
    var failed = 0;
    String? firstError;

    for (final p in await db.pending()) {
      try {
        if (p.deleted) {
          await api.send('DELETE', '/rest/v1/products?id=eq.${p.id}');
          await db.hardDelete(p.id);
        } else if (p.pendingDelta != 0) {
          await _pushDelta(p);
        } else {
          var item = p;
          if (p.localImagePath != null && p.imageUrl == null && File(p.localImagePath!).existsSync()) {
            try {
              item = p.copyWith(imageUrl: await _uploadImage(p.localImagePath!, uid, p.id));
            } on ApiException {
              // photo could not be uploaded: still save the product, keep the photo on this phone
            }
          }
          await api.send('POST', '/rest/v1/products',
              json: [item.toRemote()],
              headers: {'Prefer': 'resolution=merge-duplicates,return=minimal'});
          await db.upsertProduct(item.copyWith(synced: true, pendingDelta: 0));
        }
      } on OfflineException {
        rethrow;
      } on SessionExpiredException {
        rethrow;
      } on ApiException catch (e) {
        failed++;
        firstError ??= '${p.name}: ${e.message}';
      }
    }

    final res = await api.send('GET', '/rest/v1/products?select=*&store_id=eq.$storeId&order=expiry_date.asc');
    final list = <Product>[];
    var bad = 0;
    for (final row in jsonDecode(res.body) as List) {
      try {
        list.add(Product.fromRemote(row as Map<String, dynamic>));
      } catch (_) {
        bad++; // one unreadable row must not stop the others
      }
    }
    await db.replaceSynced(storeId, list);
    return SyncReport(failed: failed, firstError: firstError, badRows: bad);
  }

  Future<void> _pushDelta(Product p) async {
    final sent = p.pendingDelta;
    try {
      final res = await api.send('POST', '/rest/v1/rpc/adjust_stock', json: {'p_id': p.id, 'p_delta': sent});
      final serverQty = jsonDecode(res.body) as int;
      // movements made while the request was in flight stay queued
      final cur = await db.product(p.id) ?? p;
      final remaining = cur.pendingDelta - sent;
      await db.upsertProduct(cur.copyWith(
          quantity: serverQty + remaining, pendingDelta: remaining, synced: remaining == 0));
    } on ApiException catch (e) {
      if (e.message.toLowerCase().contains('not found')) {
        await db.hardDelete(p.id); // someone deleted the product on the server
        throw ApiException(e.status, '"${p.name}" was deleted by a colleague');
      }
      rethrow;
    }
  }
}
