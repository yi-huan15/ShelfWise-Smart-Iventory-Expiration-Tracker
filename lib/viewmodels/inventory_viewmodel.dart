import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../services/local_db.dart';
import '../services/notification_service.dart';
import '../services/product_repository.dart';
import '../utils/net.dart';
import 'settings_viewmodel.dart';

enum ExpiryFilter { all, expired, soon, ok }
enum StockFilter { all, inStock, outOfStock }

enum CounterStatus { ok, short, outOfStock, notFound }

class CounterOutcome {
  final CounterStatus status;
  final String message;
  final String? warning;
  final Product? product;
  CounterOutcome(this.status, this.message, {this.warning, this.product});
}

/// MVVM view-model: the Dashboard and Inventory screens both listen to this.
class InventoryViewModel extends ChangeNotifier with WidgetsBindingObserver {
  InventoryViewModel(this._repo, this._notif, this._settings) {
    _settings.addListener(_onSettings);
    // Shared inventory: colleagues of the same store change the same rows, so pull their
    // changes every minute while the app is open and whenever the app returns to the foreground.
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _autoSync());
    Connectivity().onConnectivityChanged.listen((r) {
      final on = !r.contains(ConnectivityResult.none);
      if (on && !online) sync(silent: false);
      online = on;
      notifyListeners();
    });
  }

  Timer? _timer;

  void _autoSync() {
    if (storeId != null && online && !syncing) sync(silent: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _autoSync();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  final ProductRepository _repo;
  final NotificationService _notif;
  final SettingsViewModel _settings;

  String? storeId;
  List<Product> _all = [];
  bool loading = false;
  bool syncing = false;
  bool online = true;
  int pending = 0;
  DateTime? lastSync;
  String? lastSyncError; // shown as a red banner until the next successful sync

  String query = '';
  String? categoryFilter;
  ExpiryFilter expiryFilter = ExpiryFilter.all;
  StockFilter stockFilter = StockFilter.all;

  int get alertDays => _settings.alertDays;

  // ---------- derived data for Dashboard ----------
  List<Product> get all => _all;
  int get total => _all.length;
  // Out-of-stock products (quantity 0) have nothing on the shelf that can expire,
  // so they are never counted as expired / expiring soon and never trigger alerts.
  bool _is(Product p, ExpiryStatus s) => p.quantity > 0 && p.statusFor(alertDays) == s;
  int get expiredCount => _all.where((p) => _is(p, ExpiryStatus.expired)).length;
  int get soonCount => _all.where((p) => _is(p, ExpiryStatus.soon)).length;
  int get okCount => total - expiredCount - soonCount - outOfStockCount;
  int get outOfStockCount => _all.where((p) => p.quantity <= 0).length;
  double get expiredValue =>
      _all.where((p) => _is(p, ExpiryStatus.expired)).fold(0.0, (s, p) => s + p.totalValue);
  double get atRiskValue =>
      _all.where((p) => _is(p, ExpiryStatus.soon)).fold(0.0, (s, p) => s + p.totalValue);
  List<Product> get expiringList =>
      _all.where((p) => p.quantity > 0 && p.statusFor(alertDays) != ExpiryStatus.ok).toList()
        ..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
  Map<String, int> get byCategory {
    final m = <String, int>{};
    for (final p in _all) {
      m[p.category] = (m[p.category] ?? 0) + 1;
    }
    return m;
  }

  // ---------- search & filter ----------
  List<Product> get filtered {
    final q = query.trim().toLowerCase();
    return _all.where((p) {
      if (q.isNotEmpty && !p.name.toLowerCase().contains(q) && !p.category.toLowerCase().contains(q)) return false;
      if (categoryFilter != null && p.category != categoryFilter) return false;
      switch (stockFilter) {
        case StockFilter.inStock:
          if (p.quantity <= 0) return false;
        case StockFilter.outOfStock:
          if (p.quantity > 0) return false;
        case StockFilter.all:
          break;
      }
      switch (expiryFilter) {
        case ExpiryFilter.expired:
          if (!_is(p, ExpiryStatus.expired)) return false;
        case ExpiryFilter.soon:
          if (!_is(p, ExpiryStatus.soon)) return false;
        case ExpiryFilter.ok:
          if (!_is(p, ExpiryStatus.ok)) return false;
        case ExpiryFilter.all:
          break;
      }
      return true;
    }).toList();
  }

  void setQuery(String v) { query = v; notifyListeners(); }
  void setCategory(String? v) { categoryFilter = v; notifyListeners(); }
  void setExpiry(ExpiryFilter v) { expiryFilter = v; notifyListeners(); }
  void setStock(StockFilter v) { stockFilter = v; notifyListeners(); }
  void clearFilters() {
    query = ''; categoryFilter = null;
    expiryFilter = ExpiryFilter.all; stockFilter = StockFilter.all;
    notifyListeners();
  }

  // ---------- loading & sync ----------
  /// Called when the user switches store (outlet): reloads that store's stock.
  Future<void> setStore(String? id) async {
    if (id == storeId) {
      if (id != null && _all.isEmpty && !syncing) await sync(silent: true);
      return;
    }
    storeId = id;
    if (id == null) {
      _all = [];
      notifyListeners();
      return;
    }
    await load();
  }

  Future<void> load() async {
    if (storeId == null) return;
    loading = true;
    notifyListeners();
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    loading = false;
    await _changed();
    await sync(silent: true);
  }

  Future<void> sync({bool silent = false}) async {
    if (syncing || storeId == null) return;
    syncing = true;
    notifyListeners();
    try {
      final rep = await _repo.sync(storeId!);
      lastSync = DateTime.now();
      online = true;
      if (rep.failed > 0) {
        lastSyncError = '${rep.failed} change(s) could not sync: ${rep.firstError}';
        toast(lastSyncError!);
      } else {
        lastSyncError = null;
        if (!silent) toast('Inventory synced');
      }
    } on OfflineException {
      online = false;
      if (!silent) toast('Offline - changes are saved on this device');
    } on SessionExpiredException {
      // AuthViewModel handles logout through ApiClient.onSessionExpired
    } on ApiException catch (e) {
      lastSyncError = 'Sync failed: ${e.message}';
      toast(lastSyncError!);
    } catch (e) {
      // any other error (parsing, local database, ...) must never leave syncing stuck on true
      lastSyncError = 'Sync failed: $e';
      if (!silent) toast(lastSyncError!);
    } finally {
      syncing = false;
    }
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    await _changed();
  }

  /// Quick +/- on the inventory list (sell 1 / restock 1). Reaching 0 marks the product out of stock.
  /// Only the +/- movement is queued, so colleagues selling the same product at the same time
  /// never overwrite each other.
  Future<void> adjustQuantity(Product p, int delta) async {
    final q = await _repo.applyDelta(p, delta);
    if (q == p.quantity) return;
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    await _changed();
    if (q == 0) toast('"${p.name}" is now out of stock');
    sync(silent: true);
  }

  // ---------- counter: scan / enter a barcode to check out (sell) or check in (restock) ----------
  /// All batches (different expiry dates) of the product with this barcode, earliest expiry first.
  List<Product> batchesFor(String barcode) {
    final code = barcode.trim();
    return _all.where((p) => p.barcode == code).toList()
      ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
  }

  /// Check out: take [qty] units from the batches that expire first (FIFO).
  Future<CounterOutcome> checkOut(String barcode, {int qty = 1}) async {
    final batches = batchesFor(barcode);
    if (batches.isEmpty) {
      return CounterOutcome(CounterStatus.notFound, 'Barcode ${barcode.trim()} is not in this store\'s inventory');
    }
    final name = batches.first.name;
    final inStock = batches.where((p) => p.quantity > 0).toList();
    if (inStock.isEmpty) return CounterOutcome(CounterStatus.outOfStock, '$name is OUT OF STOCK', product: batches.first);
    var remaining = qty;
    String? warning;
    if (inStock.first.daysLeft < 0) warning = 'The batch taken was EXPIRED - remove it from the shelf';
    for (final b in inStock) {
      if (remaining <= 0) break;
      final take = remaining < b.quantity ? remaining : b.quantity;
      await _repo.applyDelta(b, -take);
      remaining -= take;
    }
    await _afterCounterChange();
    final left = batchesFor(barcode).fold<int>(0, (s, p) => s + p.quantity);
    final sold = qty - remaining;
    if (remaining > 0) {
      return CounterOutcome(CounterStatus.short, 'Only $sold of $qty available - $name is now out of stock',
          product: batches.first, warning: warning);
    }
    return CounterOutcome(CounterStatus.ok, 'Checked out $sold x $name - $left left',
        product: batches.first, warning: warning);
  }

  /// Check in: add [qty] units. Same barcode + same expiry date = same batch; a new expiry date
  /// creates a new batch (copy of the product details). Returns null if the barcode is unknown.
  Future<CounterOutcome?> checkIn(String barcode, int qty, DateTime expiry) async {
    final batches = batchesFor(barcode);
    if (batches.isEmpty || storeId == null) return null;
    final tpl = batches.last;
    bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final same = batches.where((b) => sameDay(b.expiryDate, expiry)).firstOrNull;
    if (same != null) {
      await _repo.applyDelta(same, qty);
    } else {
      await _repo.saveLocal(Product(
        id: const Uuid().v4(), storeId: storeId!, name: tpl.name, category: tpl.category, quantity: qty,
        unit: tpl.unit, unitCost: tpl.unitCost, expiryDate: expiry, imageUrl: tpl.imageUrl,
        localImagePath: tpl.localImagePath, notes: tpl.notes, barcode: tpl.barcode,
      ));
    }
    await _afterCounterChange();
    final total = batchesFor(barcode).fold<int>(0, (s, p) => s + p.quantity);
    return CounterOutcome(CounterStatus.ok, 'Checked in $qty x ${tpl.name} - $total in stock', product: tpl);
  }

  Future<void> _afterCounterChange() async {
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    await _changed();
    sync(silent: true);
  }

  Future<void> save(Product p) async {
    storeId ??= p.storeId;
    await _repo.saveLocal(p);
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    await _changed();
    toast('Saved "${p.name}"');
    sync(silent: true);
  }

  Future<void> remove(Product p) async {
    await _repo.delete(p);
    _all = await _repo.local(storeId);
    pending = await _repo.pendingCount();
    await _changed();
    toast('Deleted "${p.name}"');
    sync(silent: true);
  }

  Future<void> clearAll() async {
    await LocalDb.instance.clearAll();
    await _notif.cancelAll();
    _all = [];
    pending = 0;
    notifyListeners();
  }

  Future<void> _changed() async {
    notifyListeners();
    await _notif.reschedule(_all, alertDays);
  }

  void _onSettings() => _changed();
}
