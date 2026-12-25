import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../utils/net.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/facility_viewmodel.dart';
import '../viewmodels/inventory_viewmodel.dart';
import '../viewmodels/nav_state.dart';
import '../viewmodels/store_viewmodel.dart';
import 'account_page.dart';
import 'dashboard_page.dart';
import 'facility_page.dart';
import 'inventory_page.dart';
import 'join_store_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const _destinations = [
    (Icons.dashboard_outlined, Icons.dashboard, 'Dashboard'),
    (Icons.inventory_2_outlined, Icons.inventory_2, 'Inventory'),
    (Icons.place_outlined, Icons.place, 'Nearby'),
    (Icons.person_outline, Icons.person, 'Account'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final sv = context.read<StoreViewModel>();
      final iv = context.read<InventoryViewModel>();
      final code = context.read<AuthViewModel>().takePendingJoinCode();
      context.read<FacilityViewModel>().load();

      await sv.load();
      if (code != null) {
        final err = await sv.joinStore(code);
        toast(err == null
            ? 'Joined your store'
            : 'Account created, but the store code was not accepted ($err). You can join later.');
      }
      if (!mounted) return;
      final sid = sv.current?.id;
      await iv.setStore(sid);
      if (sid != null) {
        await iv.sync(silent: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();

    final currentStoreId = sv.current?.id;
    final iv = context.read<InventoryViewModel>();
    if (currentStoreId != null && iv.storeId != currentStoreId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) iv.setStore(currentStoreId);
      });
    } else if (currentStoreId == null && iv.storeId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) iv.setStore(null);
      });
    }

    if (sv.profile == null) {
      if (sv.error == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.cloud_off, size: 56),
              const SizedBox(height: 12),
              Text(sv.error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: sv.load, child: const Text('Try again')),
              TextButton(onPressed: () => context.read<AuthViewModel>().logout(), child: const Text('Log out')),
            ]),
          ),
        ),
      );
    }

    final nav = context.watch<NavState>();
    final index = nav.index;
    final pages = [
      DashboardPage(onSeeAll: () => nav.go(1)),
      const InventoryPage(),
      const FacilityPage(),
      const AccountPage(),
    ];
    final online = context.select<InventoryViewModel, bool>((v) => v.online);
    final syncError = context.select<InventoryViewModel, String?>((v) => v.lastSyncError);

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 720;
      final body = Column(children: [
        if (currentStoreId == null)
          MaterialBanner(
            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
            content: const Text('You have not joined a store yet. Viewing empty inventory.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const JoinStorePage(canGoBack: true)),
                ),
                child: const Text('Join store'),
              ),
              TextButton(
                onPressed: sv.loading ? null : () => sv.load(),
                child: const Text('Refresh'),
              ),
            ],
          ),
        if (!online)
          Container(
            width: double.infinity,
            color: Colors.orange.shade100,
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: const Text('Offline mode - showing saved data. Changes will sync automatically.',
                style: TextStyle(fontSize: 12), textAlign: TextAlign.center),
          ),
        if (syncError != null)
          Container(
            width: double.infinity,
            color: Colors.red.shade50,
            padding: const EdgeInsets.only(left: 12),
            child: Row(children: [
              Expanded(child: Text(syncError, style: const TextStyle(fontSize: 12, color: Colors.red))),
              TextButton(onPressed: () => context.read<InventoryViewModel>().sync(), child: const Text('Retry')),
            ]),
          ),
        Expanded(child: pages[index]),
      ]);

      if (wide) {
        return Scaffold(
          body: SafeArea(
            child: Row(children: [
              NavigationRail(
                selectedIndex: index,
                labelType: NavigationRailLabelType.all,
                onDestinationSelected: nav.go,
                destinations: [
                  for (final d in _destinations)
                    NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ]),
          ),
        );
      }
      return Scaffold(
        body: SafeArea(child: body),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: nav.go,
          destinations: [
            for (final d in _destinations)
              NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
          ],
        ),
      );
    });
  }
}
