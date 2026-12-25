import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../utils/constants.dart';
import '../utils/net.dart';
import '../viewmodels/inventory_viewmodel.dart';
import '../viewmodels/store_viewmodel.dart';
import 'app_drawer.dart';
import 'join_store_page.dart';
import 'product_form_page.dart';
import 'scan_counter_page.dart';
import 'widgets.dart';

class InventoryPage extends StatelessWidget {
  const InventoryPage({super.key});

  void _promptJoinStore(BuildContext context) {
    toast('Join a store first to add products or scan at the counter.');
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const JoinStorePage(canGoBack: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InventoryViewModel>();
    final hasStore = context.watch<StoreViewModel>().current != null;
    final items = vm.filtered;

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: const StoreSwitcher(),
        actions: [
          IconButton(
            tooltip: 'Counter: scan to check out / check in',
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () {
              if (!hasStore) {
                _promptJoinStore(context);
                return;
              }
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ScanCounterPage()),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
        onPressed: () {
          if (!hasStore) {
            _promptJoinStore(context);
            return;
          }
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProductFormPage()),
          );
        },
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                onChanged: vm.setQuery,
                decoration: const InputDecoration(
                  hintText: 'Search by name or category',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                for (final e in const {
                  ExpiryFilter.all: 'All',
                  ExpiryFilter.expired: 'Expired',
                  ExpiryFilter.soon: 'Expiring soon',
                  ExpiryFilter.ok: 'Fresh',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(e.value),
                      selected: vm.expiryFilter == e.key,
                      onSelected: (_) => vm.setExpiry(e.key),
                    ),
                  ),
                FilterChip(
                  label: const Text('In stock'),
                  selected: vm.stockFilter == StockFilter.inStock,
                  onSelected: (s) => vm.setStock(s ? StockFilter.inStock : StockFilter.all),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('Out of stock'),
                  selected: vm.stockFilter == StockFilter.outOfStock,
                  onSelected: (s) => vm.setStock(s ? StockFilter.outOfStock : StockFilter.all),
                ),
                const SizedBox(width: 8),
                DropdownButton<String?>(
                  value: vm.categoryFilter,
                  hint: const Text('Category'),
                  underline: const SizedBox.shrink(),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('All categories')),
                    for (final c in productCategories)
                      DropdownMenuItem(value: c, child: Text(c)),
                  ],
                  onChanged: vm.setCategory,
                ),
              ]),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => vm.sync(),
                child: items.isEmpty
                    ? ListView(children: [
                  const SizedBox(height: 80),
                  Center(
                    child: Text(
                      vm.total == 0
                          ? (hasStore
                          ? 'No products yet. Tap "Add product".'
                          : 'No store joined yet. Tap "Join store" above to start.')
                          : 'No products match your filters.',
                    ),
                  ),
                  if (vm.total != 0)
                    Center(
                      child: TextButton(
                        onPressed: vm.clearFilters,
                        child: const Text('Clear filters'),
                      ),
                    ),
                ])
                    : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final p = items[i];
                    return Dismissible(
                      key: ValueKey(p.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Colors.red,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 20),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                      confirmDismiss: (_) async =>
                      await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Delete product?'),
                          content: Text('"${p.name}" will be removed from your inventory.'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Delete'),
                            ),
                          ],
                        ),
                      ) ??
                          false,
                      onDismissed: (_) => vm.remove(p),
                      child: ListTile(
                        leading: ProductThumb(product: p),
                        title: Text(p.name),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${p.category} - Expires ${DateFormat('d MMM yyyy').format(p.expiryDate)}',
                            ),
                            Row(children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                tooltip: 'Sold / remove 1',
                                icon: const Icon(Icons.remove_circle_outline, size: 22),
                                onPressed: p.quantity > 0 ? () => vm.adjustQuantity(p, -1) : null,
                              ),
                              Text(
                                '${p.quantity} ${p.unit}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                tooltip: 'Restock 1',
                                icon: const Icon(Icons.add_circle_outline, size: 22),
                                onPressed: () => vm.adjustQuantity(p, 1),
                              ),
                            ]),
                          ],
                        ),
                        isThreeLine: true,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            StatusChip(product: p, soonDays: vm.alertDays),
                            if (!p.synced)
                              const Padding(
                                padding: EdgeInsets.only(top: 4),
                                child: Icon(Icons.cloud_off, size: 14, color: Colors.grey),
                              ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => ProductFormPage(product: p)),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}