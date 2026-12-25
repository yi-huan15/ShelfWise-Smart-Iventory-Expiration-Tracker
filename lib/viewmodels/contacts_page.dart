import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/store.dart';
import '../utils/net.dart';
import '../viewmodels/store_viewmodel.dart';

/// Who to contact when something goes wrong.
class ContactsPage extends StatelessWidget {
  const ContactsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    final managers = sv.contacts.where((c) => c.roleLabel == 'Store Manager').toList();
    final supers = sv.contacts.where((c) => c.roleLabel == 'Super Admin').toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Contact admins')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Stock or account problem? Contact your Store Manager first. '
                    'Contact the Super Admin for store, location or role issues.'),
              ),
            ),
            const SizedBox(height: 8),
            _Section(title: 'Store Manager - ${sv.current?.name ?? ''}', items: managers, empty: 'No Store Manager appointed yet.'),
            _Section(title: 'Super Admin', items: supers, empty: 'No Super Admin found.'),
          ]),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.items, required this.empty});
  final String title, empty;
  final List<Contact> items;

  void _copy(String label, String v) {
    Clipboard.setData(ClipboardData(text: v));
    toast('$label copied');
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      if (items.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(empty)),
      for (final c in items)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const CircleAvatar(child: Icon(Icons.person)),
                const SizedBox(width: 12),
                Expanded(child: Text(c.fullName.isEmpty ? '(no name)' : c.fullName,
                    style: Theme.of(context).textTheme.titleSmall)),
                Chip(label: Text(c.roleLabel), visualDensity: VisualDensity.compact),
              ]),
              if (c.email.isNotEmpty)
                ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.email_outlined),
                  title: Text(c.email),
                  trailing: IconButton(icon: const Icon(Icons.copy, size: 18), onPressed: () => _copy('Email', c.email)),
                ),
              if (c.phone.isNotEmpty)
                ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(c.phone),
                  trailing: IconButton(icon: const Icon(Icons.copy, size: 18), onPressed: () => _copy('Phone', c.phone)),
                ),
            ]),
          ),
        ),
    ]);
  }
}
