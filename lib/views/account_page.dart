import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../utils/net.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/inventory_viewmodel.dart';
import '../viewmodels/settings_viewmodel.dart';
import '../viewmodels/store_viewmodel.dart';
import 'app_drawer.dart';

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  Future<void> _editProfile(BuildContext context) async {
    final sv = context.read<StoreViewModel>();
    final p = sv.profile;
    if (p == null) return;
    final name = TextEditingController(text: p.fullName);
    final phone = TextEditingController(text: p.phone);
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit my details'),
        content: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Full name'),
              validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
              validator: (v) => (v == null || v.trim().isEmpty || RegExp(r'^[0-9+\-\s]{7,15}$').hasMatch(v.trim()))
                  ? null : 'Enter a valid phone number',
            ),
            const SizedBox(height: 8),
            Text('Email (${p.email}) cannot be changed.', style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final err = await sv.updateProfile(name.text.trim(), phone.text.trim());
      toast(err ?? 'Details updated');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    final p = sv.profile;
    final settings = context.watch<SettingsViewModel>();
    final inv = context.watch<InventoryViewModel>();
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(title: const Text('My account')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const CircleAvatar(radius: 26, child: Icon(Icons.person, size: 30)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p?.fullName.isEmpty ?? true ? '(no name)' : p!.fullName,
                            style: Theme.of(context).textTheme.titleMedium),
                        Text(p?.email ?? ''),
                        if (p != null && p.phone.isNotEmpty) Text(p.phone),
                      ]),
                    ),
                    IconButton(icon: const Icon(Icons.edit), tooltip: 'Edit details', onPressed: () => _editProfile(context)),
                  ]),
                  const SizedBox(height: 12),
                  Text('Stores and roles', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  if (sv.isSuperAdmin)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 4),
                        child: Text('Super Admin - access to all stores', style: TextStyle(fontWeight: FontWeight.w600))),
                  for (final s in sv.stores)
                    ListTile(
                      dense: true, contentPadding: EdgeInsets.zero,
                      leading: Icon(s.id == sv.current?.id ? Icons.store : Icons.storefront_outlined),
                      title: Text(s.name),
                      trailing: Chip(label: Text(s.roleLabel), visualDensity: VisualDensity.compact),
                      onTap: () => sv.select(s),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Expiry alert lead time', style: Theme.of(context).textTheme.titleMedium),
                  Text('Notify me ${settings.alertDays} day(s) before a product expires'),
                  Slider(
                    value: settings.alertDays.toDouble(), min: 1, max: 14, divisions: 13,
                    label: '${settings.alertDays} days',
                    onChanged: (v) => settings.setAlertDays(v.round()),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Sync status', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(inv.online ? 'Online' : 'Offline'),
                  Text('Pending changes: ${inv.pending}'),
                  Text('Last sync: ${inv.lastSync == null ? 'not yet' : DateFormat('d MMM, HH:mm').format(inv.lastSync!)}'),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: inv.syncing ? null : () => inv.sync(),
                    icon: const Icon(Icons.sync), label: const Text('Sync now'),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.logout),
              label: const Text('Log out'),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Log out?'),
                    content: inv.pending > 0
                        ? Text('${inv.pending} change(s) are not synced yet and will be lost.')
                        : const Text('Offline data on this device will be cleared.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log out')),
                    ],
                  ),
                );
                if (ok == true && context.mounted) context.read<AuthViewModel>().logout();
              },
            ),
          ]),
        ),
      ),
    );
  }
}
