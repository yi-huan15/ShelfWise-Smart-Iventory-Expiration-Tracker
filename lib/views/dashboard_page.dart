import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../viewmodels/inventory_viewmodel.dart';
import 'app_drawer.dart';
import 'product_form_page.dart';
import 'widgets.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onSeeAll});
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<InventoryViewModel>();
    final money = NumberFormat.currency(symbol: 'RM ', decimalDigits: 2);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: const StoreSwitcher(),
        actions: [
          if (vm.syncing)
            const Padding(padding: EdgeInsets.all(16),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          else
            IconButton(icon: const Icon(Icons.sync), tooltip: 'Sync now', onPressed: () => vm.sync()),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => vm.sync(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LayoutBuilder(builder: (context, c) {
                    final cols = c.maxWidth > 600 ? 4 : 2;
                    return GridView.count(
                      crossAxisCount: cols, shrinkWrap: true, crossAxisSpacing: 12, mainAxisSpacing: 12,
                      childAspectRatio: 1.5, physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _Stat('Products', '${vm.total}', Icons.inventory_2, cs.primary),
                        _Stat('Expiring soon', '${vm.soonCount}', Icons.hourglass_bottom, Colors.orange.shade800),
                        _Stat('Expired', '${vm.expiredCount}', Icons.warning_amber, Colors.red.shade700),
                        _Stat('Out of stock', '${vm.outOfStockCount}', Icons.remove_shopping_cart, Colors.blueGrey),
                      ],
                    );
                  }),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Value of stock at risk', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(child: _Money('Expired (write-off)', money.format(vm.expiredValue), Colors.red.shade700)),
                          Expanded(child: _Money('Expiring within ${vm.alertDays}d', money.format(vm.atRiskValue), Colors.orange.shade800)),
                        ]),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('Needs attention', style: Theme.of(context).textTheme.titleMedium),
                    TextButton(onPressed: onSeeAll, child: const Text('See inventory')),
                  ]),
                  if (vm.loading)
                    const Center(child: CircularProgressIndicator())
                  else if (vm.expiringList.isEmpty)
                    const Card(child: ListTile(leading: Icon(Icons.check_circle, color: Colors.green),
                        title: Text('Nothing is expiring soon. Well done!')))
                  else
                    ...vm.expiringList.take(8).map((p) => Card(
                      child: ListTile(
                        leading: ProductThumb(product: p),
                        title: Text(p.name),
                        subtitle: Text('${p.quantity} ${p.unit} - ${DateFormat('d MMM yyyy').format(p.expiryDate)}'),
                        trailing: StatusChip(product: p, soonDays: vm.alertDays),
                        onTap: () => Navigator.push(context,
                            MaterialPageRoute(builder: (_) => ProductFormPage(product: p))),
                      ),
                    )),
                  const SizedBox(height: 16),
                  Text('Products by category', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  ...vm.byCategory.entries.map((e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      SizedBox(width: 130, child: Text(e.key, overflow: TextOverflow.ellipsis)),
                      Expanded(child: LinearProgressIndicator(
                          value: vm.total == 0 ? 0 : e.value / vm.total, minHeight: 10,
                          borderRadius: BorderRadius.circular(6))),
                      SizedBox(width: 32, child: Text('${e.value}', textAlign: TextAlign.right)),
                    ]),
                  )),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon, this.color);
  final String label, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: color),
        const Spacer(),
        Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold, color: color)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]),
    ),
  );
}

class _Money extends StatelessWidget {
  const _Money(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color, fontWeight: FontWeight.bold)),
    Text(label, style: Theme.of(context).textTheme.bodySmall),
  ]);
}
