import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../utils/net.dart';
import '../viewmodels/auth_viewmodel.dart';
import '../viewmodels/store_viewmodel.dart';

/// Shown when an account has no store yet (or from the sidebar to add another outlet).
class JoinStorePage extends StatefulWidget {
  const JoinStorePage({super.key, this.canGoBack = false});
  final bool canGoBack;
  @override
  State<JoinStorePage> createState() => _JoinStorePageState();
}

class _JoinStorePageState extends State<JoinStorePage> {
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final err = await context.read<StoreViewModel>().joinStore(_code.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      toast(err);
    } else {
      toast('Joined store');
      if (widget.canGoBack) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sv = context.watch<StoreViewModel>();
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.canGoBack ? 'Join another store' : 'Join your store'),
        actions: [
          if (!widget.canGoBack)
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout),
              onPressed: () => context.read<AuthViewModel>().logout(),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(Icons.store_mall_directory, size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                const Text('Enter the store code from your Store Manager, or skip and join later from the app. An admin can also add your email to a store.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Store code (e.g. A1B2C3)', prefixIcon: Icon(Icons.vpn_key)),
                  validator: (v) => (v == null || v.trim().length < 4) ? 'Enter the store code' : null,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _join,
                  child: _busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Join store'),
                ),
                if (!widget.canGoBack)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => sv.skipJoin(),
                      child: const Text('Skip for now - I will join later'),
                    ),
                  ),
                if (!widget.canGoBack)
                  TextButton.icon(
                    onPressed: sv.loading ? null : () => sv.load(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('I was added by an admin - refresh'),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
