import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/store_viewmodel.dart';
import 'join_store_page.dart';

/// Home for an account that has not joined a store yet (the user skipped joining).
/// The account is already visible to admins as "registered account without a store".
class NoStorePage extends StatelessWidget {
  const NoStorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    final name = sv.profile?.fullName ?? '';
    return Scaffold(
      appBar: AppBar(
        title: const Text('ShelfWise'),
        actions: [
          IconButton(tooltip: 'Log out', icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthViewModel>().logout()),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Icon(Icons.storefront_outlined, size: 72, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 12),
              Text(name.isEmpty ? 'Welcome!' : 'Welcome, $name!',
                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              const Text('Your account is ready, but you have not joined a store yet. '
                  'Join one to start tracking stock and expiry dates.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.vpn_key),
                label: const Text('Join a store with a code'),
                onPressed: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const JoinStorePage(canGoBack: true))),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('I was added by an admin - refresh'),
                onPressed: sv.loading ? null : () => sv.load(),
              ),
              const SizedBox(height: 16),
              Card(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No code? Ask your Store Manager for the store code, or ask an admin to add '
                      'your email. Your account already appears in the admin panel as waiting for a store.'),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
