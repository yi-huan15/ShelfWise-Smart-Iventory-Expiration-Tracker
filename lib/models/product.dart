import 'package:intl/intl.dart';

enum ExpiryStatus { expired, soon, ok }

class Product {
  final String id;
  final String storeId;
  final String name;
  final String category;
  final int quantity;
  final String unit;
  final double unitCost;
  final DateTime expiryDate;
  final String? imageUrl;
  final String? localImagePath;
  final String? notes;
  final String? barcode;

  /// Stock movement (+ restock / - sold) not yet sent to the server. Applied there atomically
  /// (adjust_stock) so several tills can sell the same product at the same time.
  final int pendingDelta;
  final bool synced;
  final bool deleted;

  const Product({
    required this.id,
    required this.storeId,
    required this.name,
    required this.category,
    required this.quantity,
    required this.unit,
    required this.unitCost,
    required this.expiryDate,
    this.imageUrl,
    this.localImagePath,
    this.notes,
    this.barcode,
    this.pendingDelta = 0,
    this.synced = false,
    this.deleted = false,
  });

  int get daysLeft {
    final today = DateTime.now();
    final a = DateTime(today.year, today.month, today.day);
    final b = DateTime(expiryDate.year, expiryDate.month, expiryDate.day);
    return b.difference(a).inDays;
  }

  double get totalValue => quantity * unitCost;

  ExpiryStatus statusFor(int soonDays) {
    if (daysLeft < 0) return ExpiryStatus.expired;
    if (daysLeft <= soonDays) return ExpiryStatus.soon;
    return ExpiryStatus.ok;
  }

  Product copyWith({
    String? name, String? category, int? quantity, String? unit, double? unitCost,
    DateTime? expiryDate, String? imageUrl, String? localImagePath, String? notes,
    String? barcode, int? pendingDelta, bool? synced, bool? deleted,
  }) => Product(
    id: id,
    storeId: storeId,
    name: name ?? this.name,
    category: category ?? this.category,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    unitCost: unitCost ?? this.unitCost,
    expiryDate: expiryDate ?? this.expiryDate,
    imageUrl: imageUrl ?? this.imageUrl,
    localImagePath: localImagePath ?? this.localImagePath,
    notes: notes ?? this.notes,
    barcode: barcode ?? this.barcode,
    pendingDelta: pendingDelta ?? this.pendingDelta,
    synced: synced ?? this.synced,
    deleted: deleted ?? this.deleted,
  );

  static final _fmt = DateFormat('yyyy-MM-dd');

  Map<String, dynamic> toRemote() => {
    'id': id,
    'store_id': storeId,
    'name': name,
    'category': category,
    'quantity': quantity,
    'unit': unit,
    'unit_cost': unitCost,
    'expiry_date': _fmt.format(expiryDate),
    'image_url': imageUrl,
    'notes': notes,
    'barcode': barcode,
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  };

  factory Product.fromRemote(Map<String, dynamic> j) => Product(
    id: j['id'] as String,
    storeId: j['store_id'] as String,
    name: j['name'] as String,
    category: (j['category'] ?? 'Other') as String,
    quantity: (j['quantity'] ?? 0) as int,
    unit: (j['unit'] ?? 'pcs') as String,
    unitCost: ((j['unit_cost'] ?? 0) as num).toDouble(),
    expiryDate: DateTime.parse(j['expiry_date'] as String),
    imageUrl: j['image_url'] as String?,
    notes: j['notes'] as String?,
    barcode: j['barcode'] as String?,
    synced: true,
  );

  Map<String, Object?> toDb() => {
    'id': id,
    'store_id': storeId,
    'name': name,
    'category': category,
    'quantity': quantity,
    'unit': unit,
    'unit_cost': unitCost,
    'expiry_date': _fmt.format(expiryDate),
    'image_url': imageUrl,
    'local_image_path': localImagePath,
    'notes': notes,
    'barcode': barcode,
    'pending_delta': pendingDelta,
    'synced': synced ? 1 : 0,
    'deleted': deleted ? 1 : 0,
  };

  factory Product.fromDb(Map<String, Object?> m) => Product(
    id: m['id'] as String,
    storeId: m['store_id'] as String,
    name: m['name'] as String,
    category: m['category'] as String,
    quantity: m['quantity'] as int,
    unit: m['unit'] as String,
    unitCost: (m['unit_cost'] as num).toDouble(),
    expiryDate: DateTime.parse(m['expiry_date'] as String),
    imageUrl: m['image_url'] as String?,
    localImagePath: m['local_image_path'] as String?,
    notes: m['notes'] as String?,
    barcode: m['barcode'] as String?,
    pendingDelta: (m['pending_delta'] ?? 0) as int,
    synced: (m['synced'] as int) == 1,
    deleted: (m['deleted'] as int) == 1,
  );
}
