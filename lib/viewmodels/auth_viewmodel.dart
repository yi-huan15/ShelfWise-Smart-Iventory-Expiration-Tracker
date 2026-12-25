import 'package:flutter/foundation.dart';
import '../services/auth_service.dart';
import '../utils/net.dart';

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthViewModel extends ChangeNotifier {
  AuthViewModel(this._auth);
  final AuthService _auth;
  VoidCallback? onLoggedOut;

  AuthStatus status = AuthStatus.unknown;
  bool busy = false;
  String? error;

  /// All accounts saved on this device with "Remember me" (enables one-tap login).
  List<RememberedAccount> rememberedAccounts = [];

  /// Most recently saved/used account (kept for compatibility).
  RememberedAccount? get remembered =>
      rememberedAccounts.isNotEmpty ? rememberedAccounts.first : null;

  AuthSession? get session => _auth.session;
  int? _failStatus;

  /// Store code typed at registration; HomeShell uses it to join right after the account exists.
  String? _pendingJoinCode;
  String? takePendingJoinCode() {
    final c = _pendingJoinCode;
    _pendingJoinCode = null;
    return c;
  }

  /// Restores a saved session. Works offline: the token is refreshed lazily
  /// on the first API call, so shop staff can still open the app without data.
  Future<void> init() async {
    rememberedAccounts = await _auth.loadRememberedAccounts();
    final s = await _auth.loadSession();
    status = s == null ? AuthStatus.unauthenticated : AuthStatus.authenticated;
    notifyListeners();
  }

  Future<bool> login(String email, String password, {bool remember = false}) =>
      _run(
            () => _auth.login(email, password),
        email: email,
        password: password,
        remember: remember,
      );

  Future<bool> register(
      String email,
      String password,
      String name,
      String phone, {
        bool remember = false,
        String? storeCode,
      }) async {
    final code = storeCode?.trim();
    _pendingJoinCode = (code == null || code.isEmpty) ? null : code; // set BEFORE the shell appears
    final ok = await _run(
          () => _auth.register(email, password, name, phone),
      email: email,
      password: password,
      remember: remember,
    );
    if (!ok) _pendingJoinCode = null;
    return ok;
  }

  /// One-tap login with a specific remembered account (or the latest one if omitted).
  Future<bool> quickLogin({String? email}) async {
    final target = email == null
        ? remembered
        : rememberedAccounts
        .where((a) => a.email.toLowerCase() == email.trim().toLowerCase())
        .firstOrNull;
    if (target == null) return false;
    final ok = await _run(
          () => _auth.login(target.email, target.password),
      email: target.email,
      password: target.password,
      remember: true,
    );
    if (!ok && (_failStatus == 400 || _failStatus == 401)) {
      // password was changed elsewhere: this saved login is no longer valid
      await forgetAccount(target.email);
      error = 'Saved login for ${target.email} is no longer valid. Please log in again.';
      notifyListeners();
    }
    return ok;
  }

  Future<void> forgetAccount(String email) async {
    await _auth.forgetAccount(email);
    rememberedAccounts = await _auth.loadRememberedAccounts();
    notifyListeners();
  }

  Future<void> forgetRemembered() async {
    await _auth.forgetRemembered();
    rememberedAccounts = [];
    notifyListeners();
  }

  Future<bool> _run(
      Future<AuthSession> Function() action, {
        required String email,
        required String password,
        required bool remember,
      }) async {
    busy = true;
    error = null;
    _failStatus = null;
    notifyListeners();
    try {
      await action();
      final cleanEmail = email.trim();
      if (remember) {
        await _auth.saveRemembered(cleanEmail, password, _auth.session?.fullName ?? '');
      } else {
        await _auth.forgetAccount(cleanEmail); // user un-ticked "Remember me"
      }
      rememberedAccounts = await _auth.loadRememberedAccounts();
      status = AuthStatus.authenticated;
      return true;
    } on OfflineException {
      error = 'No internet connection. Please connect to log in.';
    } on ApiException catch (e) {
      _failStatus = e.status;
      error = e.message;
    } catch (e) {
      error = 'Something went wrong. Please try again.';
    } finally {
      busy = false;
      notifyListeners();
    }
    return false;
  }

  /// Logging out keeps the remembered accounts (if any) so the next login is one tap.
  Future<void> logout() async {
    await _auth.logout();
    status = AuthStatus.unauthenticated;
    onLoggedOut?.call();
    notifyListeners();
  }
}