import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/nav_state.dart';
import '../viewmodels/store_viewmodel.dart';
import 'contacts_page.dart';
import 'join_store_page.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    final nav = context.read<NavState>();
    final cs = Theme.of(context).colorScheme;
    final p = sv.profile;

    void goTab(int i) {
      Navigator.pop(context);
      nav.go(i);
    }

    return Drawer(
      child: SafeArea(
        child: ListView(padding: EdgeInsets.zero, children: [
          Container(
            color: cs.primaryContainer,
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(
                radius: 26,
                child: Text(((p?.fullName.isNotEmpty ?? false) ? p!.fullName[0] : '?').toUpperCase(),
                    style: const TextStyle(fontSize: 22)),
              ),
              const SizedBox(height: 10),
              Text(p?.fullName.isEmpty ?? true ? 'Your name' : p!.fullName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              Text(p?.email ?? '', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 8),
              Chip(
                avatar: const Icon(Icons.verified_user, size: 16),
                label: Text(sv.roleLabel),
                visualDensity: VisualDensity.compact,
              ),
            ]),
          ),
          if (sv.current != null)
            ExpansionTile(
              leading: const Icon(Icons.store),
              title: Text(sv.current!.name, overflow: TextOverflow.ellipsis),
              subtitle: Text(sv.stores.length > 1 ? 'Tap to switch store' : 'Your store'),
              children: [
                for (final s in sv.stores)
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.only(left: 32, right: 16),
                    leading: Icon(s.id == sv.current!.id ? Icons.radio_button_checked : Icons.radio_button_off, size: 20),
                    title: Text(s.name),
                    subtitle: Text(s.roleLabel),
                    onTap: () {
                      sv.select(s);
                      Navigator.pop(context);
                    },
                  ),
              ],
            ),
          const Divider(),
          ListTile(leading: const Icon(Icons.dashboard), title: const Text('Dashboard'), onTap: () => goTab(0)),
          ListTile(leading: const Icon(Icons.inventory_2), title: const Text('Inventory'), onTap: () => goTab(1)),
          ListTile(leading: const Icon(Icons.place), title: const Text('Nearby facilities'), onTap: () => goTab(2)),
          ListTile(leading: const Icon(Icons.person), title: const Text('My account'), onTap: () => goTab(3)),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.support_agent),
            title: const Text('Contact admins'),
            subtitle: const Text('Store Manager & Super Admin'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsPage()));
            },
          ),
          ListTile(
            leading: const Icon(Icons.add_business),
            title: const Text('Join another store'),
            onTap: () {
              Navigator.pop(context);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const JoinStorePage(canGoBack: true)));
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Log out'),
            onTap: () {
              Navigator.pop(context);
              context.read<AuthViewModel>().logout();
            },
          ),
        ]),
      ),
    );
  }
}
