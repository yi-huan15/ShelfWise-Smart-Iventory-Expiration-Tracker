import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/product.dart';
import '../models/store.dart';
import '../viewmodels/store_viewmodel.dart';

Color statusColor(ExpiryStatus s) {
  switch (s) {
    case ExpiryStatus.expired:
      return Colors.red.shade700;
    case ExpiryStatus.soon:
      return Colors.orange.shade800;
    case ExpiryStatus.ok:
      return Colors.green.shade700;
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.product, required this.soonDays});
  final Product product;
  final int soonDays;

  @override
  Widget build(BuildContext context) {
    if (product.quantity <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.blueGrey.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blueGrey.withValues(alpha: 0.5)),
        ),
        child: const Text('Out of stock',
            style: TextStyle(color: Colors.blueGrey, fontSize: 12, fontWeight: FontWeight.w600)),
      );
    }
    final s = product.statusFor(soonDays);
    final d = product.daysLeft;
    final label = s == ExpiryStatus.expired
        ? 'Expired ${-d}d ago'
        : d == 0 ? 'Expires today' : '$d day${d == 1 ? '' : 's'} left';
    final c = statusColor(s);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, required this.product, this.size = 48});
  final Product product;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget child;
    final lp = product.localImagePath;
    if (lp != null && File(lp).existsSync()) {
      child = Image.file(File(lp), fit: BoxFit.cover);
    } else if (product.imageUrl != null) {
      child = Image.network(product.imageUrl!, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const Icon(Icons.inventory_2_outlined));
    } else {
      child = const Icon(Icons.inventory_2_outlined);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(width: size, height: size, child: child),
    );
  }
}

/// App-bar title that shows the current store; tap to switch outlet
/// when the user has more than one.
class StoreSwitcher extends StatelessWidget {
  const StoreSwitcher({super.key});

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    final name = sv.current?.name ?? 'ShelfWise';
    if (sv.stores.length < 2) return Text(name, overflow: TextOverflow.ellipsis);
    return PopupMenuButton<Store>(
      tooltip: 'Switch store',
      onSelected: sv.select,
      itemBuilder: (_) => [
        for (final s in sv.stores)
          CheckedPopupMenuItem<Store>(value: s, checked: s.id == sv.current?.id, child: Text(s.name)),
      ],
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Flexible(child: Text(name, overflow: TextOverflow.ellipsis)),
        const Icon(Icons.arrow_drop_down),
      ]),
    );
  }
}
