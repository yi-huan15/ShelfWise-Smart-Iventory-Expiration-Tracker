import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../viewmodels/auth_viewmodel.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  bool _isLogin = true;
  bool _hide = true;
  bool _remember = false;
  bool _useOther = false; // user chose "Use another account"

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  void _showError(AuthViewModel vm) {
    if (mounted && vm.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(vm.error!)));
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final vm = context.read<AuthViewModel>();
    final email = _email.text.trim();
    final ok = _isLogin
        ? await vm.login(email, _password.text, remember: _remember)
        : await vm.register(
      email,
      _password.text,
      _name.text.trim(),
      _phone.text.trim(),
      remember: _remember,
      storeCode: _code.text,
    );
    if (!ok) _showError(vm);
  }

  Future<void> _quick(String email) async {
    final vm = context.read<AuthViewModel>();
    final ok = await vm.quickLogin(email: email);
    if (!ok) _showError(vm);
  }

  Widget _savedAccountTile(AuthViewModel vm, RememberedAccount r) {
    final shown = r.fullName.trim().isNotEmpty ? r.fullName.trim() : r.email;
    final firstName = shown.split(' ').first;
    final avatarChar = shown.isNotEmpty ? shown[0].toUpperCase() : '?';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          CircleAvatar(
            radius: 28,
            child: Text(avatarChar, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(height: 10),
          Text(shown, style: Theme.of(context).textTheme.titleMedium),
          Text(r.email, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: vm.busy ? null : () => _quick(r.email),
              icon: vm.busy
                  ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.login),
              label: Text('Continue as $firstName'),
            ),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: vm.busy ? null : () => vm.forgetAccount(r.email),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('Forget this account'),
          ),
        ]),
      ),
    );
  }

  Widget _savedAccountsList(AuthViewModel vm) {
    final accounts = vm.rememberedAccounts;
    final prefillEmail = accounts.isNotEmpty ? accounts.first.email : '';

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in accounts) _savedAccountTile(vm, r),
      TextButton(
        onPressed: vm.busy
            ? null
            : () => setState(() {
          _useOther = true;
          _email.text = prefillEmail;
        }),
        child: const Text('Use another account'),
      ),
      TextButton.icon(
        onPressed: vm.busy ? null : () => vm.forgetRemembered(),
        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
        label: const Text('Forget all accounts on this device'),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AuthViewModel>();
    final cs = Theme.of(context).colorScheme;
    final hasSaved = vm.rememberedAccounts.isNotEmpty;
    final showSaved = hasSaved && _isLogin && !_useOther;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.inventory_2, size: 64, color: cs.primary),
                  const SizedBox(height: 8),
                  Text(
                    'ShelfWise',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    'Inventory & expiry tracker for small shops - staff and managers',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.outline),
                  ),
                  const SizedBox(height: 24),
                  if (showSaved)
                    _savedAccountsList(vm)
                  else
                    Form(
                      key: _form,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        if (!_isLogin) ...[
                          TextFormField(
                            controller: _name,
                            decoration: const InputDecoration(
                              labelText: 'Your name',
                              prefixIcon: Icon(Icons.person),
                            ),
                            validator: (v) =>
                            (v == null || v.trim().length < 2) ? 'Enter your name' : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _phone,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone (optional)',
                              prefixIcon: Icon(Icons.phone),
                            ),
                            validator: (v) => (v == null ||
                                v.trim().isEmpty ||
                                RegExp(r'^[0-9+\-\s]{7,15}$').hasMatch(v.trim()))
                                ? null
                                : 'Enter a valid phone number',
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            decoration: const InputDecoration(
                              labelText: 'Store code (optional)',
                              helperText: 'From your Store Manager. Leave empty to join later.',
                              prefixIcon: Icon(Icons.vpn_key),
                            ),
                            validator: (v) => (v == null ||
                                v.trim().isEmpty ||
                                v.trim().length >= 4)
                                ? null
                                : 'Store codes have at least 4 characters',
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.email),
                          ),
                          validator: (v) =>
                          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v?.trim() ?? '')
                              ? null
                              : 'Enter a valid email',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          obscureText: _hide,
                          decoration: InputDecoration(
                            labelText: 'Password',
                            prefixIcon: const Icon(Icons.lock),
                            suffixIcon: IconButton(
                              icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _hide = !_hide),
                            ),
                          ),
                          validator: (v) =>
                          (v == null || v.length < 6) ? 'At least 6 characters' : null,
                        ),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _remember,
                          onChanged: (v) => setState(() => _remember = v ?? false),
                          title: const Text('Remember me on this device'),
                          subtitle: const Text('One-tap login next time. Only tick on your own phone.'),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: vm.busy ? null : _submit,
                          child: vm.busy
                              ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                              : Text(_isLogin ? 'Log in' : 'Create account'),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _isLogin = !_isLogin;
                            _useOther = false;
                          }),
                          child: Text(
                            _isLogin ? 'New shop? Create an account' : 'Already registered? Log in',
                          ),
                        ),
                        if (hasSaved && _isLogin && _useOther)
                          TextButton(
                            onPressed: () => setState(() => _useOther = false),
                            child: const Text('Back to saved accounts'),
                          ),
                      ]),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}