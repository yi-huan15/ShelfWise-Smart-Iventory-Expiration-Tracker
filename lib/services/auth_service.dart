import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../utils/net.dart';

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final int expiresAt; // epoch seconds
  final String userId;
  final String email;
  final String fullName;

  AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
    required this.fullName,
  });

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt,
    'user_id': userId,
    'email': email,
    'full_name': fullName,
  };

  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
    accessToken: j['access_token'],
    refreshToken: j['refresh_token'],
    expiresAt: j['expires_at'],
    userId: j['user_id'],
    email: j['email'],
    fullName: j['full_name'] ?? '',
  );
}

/// Credentials the user chose to keep on this device ("Remember me").
/// Stored only in encrypted storage (Android Keystore), never in plain prefs.
class RememberedAccount {
  RememberedAccount({
    required this.email,
    required this.password,
    this.fullName = '',
  });

  final String email;
  final String password;
  final String fullName;

  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
    'full_name': fullName,
  };

  factory RememberedAccount.fromJson(Map<String, dynamic> json) =>
      RememberedAccount(
        email: (json['email'] ?? '').toString(),
        password: (json['password'] ?? '').toString(),
        fullName: (json['full_name'] ?? json['name'] ?? '').toString(),
      );
}

/// Token management: login / register / refresh / logout. Tokens live in
/// encrypted storage (Android Keystore via flutter_secure_storage).
class AuthService {
  final _store = const FlutterSecureStorage();
  static const _key = 'shelfwise_session';
  static const _rememberKey = 'shelfwise_remembered';
  static const _rememberListKey = 'shelfwise_remembered_accounts_v1';

  AuthSession? session;

  Map<String, String> get _headers => {
    'apikey': AppConfig.anonKey,
    'Content-Type': 'application/json',
  };

  String _normEmail(String email) => email.trim().toLowerCase();

  Future<List<RememberedAccount>> loadRememberedAccounts() async {
    final rawList = await _store.read(key: _rememberListKey);
    if (rawList != null && rawList.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawList);
        if (decoded is List) {
          return decoded
              .whereType()
              .map((e) => RememberedAccount.fromJson(Map<String, dynamic>.from(e)))
              .where((a) => a.email.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }

    // Migrate old single-account entry if present.
    final rawLegacy = await _store.read(key: _rememberKey);
    if (rawLegacy != null && rawLegacy.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLegacy);
        if (decoded is Map) {
          final acc = RememberedAccount.fromJson(Map<String, dynamic>.from(decoded));
          if (acc.email.isNotEmpty) {
            await _store.write(
              key: _rememberListKey,
              value: jsonEncode([acc.toJson()]),
            );
            await _store.delete(key: _rememberKey);
            return [acc];
          }
        }
      } catch (_) {}
    }
    return [];
  }

  Future<RememberedAccount?> loadRemembered({String? email}) async {
    final list = await loadRememberedAccounts();
    if (list.isEmpty) return null;
    if (email == null || email.trim().isEmpty) return list.first;
    final target = _normEmail(email);
    for (final acc in list) {
      if (_normEmail(acc.email) == target) return acc;
    }
    return null;
  }

  Future<void> saveRemembered(String email, String password, String name) async {
    final cleanEmail = email.trim();
    final key = _normEmail(cleanEmail);
    final existing = await loadRememberedAccounts();
    final updated = [
      RememberedAccount(email: cleanEmail, password: password, fullName: name.trim()),
      ...existing.where((a) => _normEmail(a.email) != key),
    ];
    await _store.write(
      key: _rememberListKey,
      value: jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
    await _store.delete(key: _rememberKey);
  }

  Future<void> forgetAccount(String email) async {
    final key = _normEmail(email);
    final remaining = (await loadRememberedAccounts())
        .where((a) => _normEmail(a.email) != key)
        .toList();
    if (remaining.isEmpty) {
      await _store.delete(key: _rememberListKey);
    } else {
      await _store.write(
        key: _rememberListKey,
        value: jsonEncode(remaining.map((e) => e.toJson()).toList()),
      );
    }
  }

  Future<void> forgetRemembered() async {
    await _store.delete(key: _rememberListKey);
    await _store.delete(key: _rememberKey);
  }

  Future<AuthSession?> loadSession() async {
    final raw = await _store.read(key: _key);
    if (raw == null) return null;
    session = AuthSession.fromJson(jsonDecode(raw));
    return session;
  }

  Future<void> _save(AuthSession s) async {
    session = s;
    await _store.write(key: _key, value: jsonEncode(s.toJson()));
  }

  String _error(http.Response r) {
    try {
      final j = jsonDecode(r.body);
      return (j['error_description'] ?? j['msg'] ?? j['message'] ?? 'Request failed (${r.statusCode})')
          .toString();
    } catch (_) {
      return 'Request failed (${r.statusCode})';
    }
  }

  AuthSession _parse(Map<String, dynamic> j, {AuthSession? previous}) {
    final user = (j['user'] ?? {}) as Map<String, dynamic>;
    final meta = (user['user_metadata'] ?? {}) as Map<String, dynamic>;
    final expiresIn = (j['expires_in'] ?? 3600) as int;
    return AuthSession(
      accessToken: j['access_token'],
      refreshToken: j['refresh_token'],
      expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresIn,
      userId: (user['id'] ?? previous?.userId) as String,
      email: (user['email'] ?? previous?.email ?? '') as String,
      fullName: (meta['full_name'] ?? previous?.fullName ?? '') as String,
    );
  }

  Future<AuthSession> login(String email, String password) async {
    final r = await guarded(() => http.post(
      Uri.parse('${AppConfig.supabaseUrl}/auth/v1/token?grant_type=password'),
      headers: _headers,
      body: jsonEncode({'email': email, 'password': password}),
    ));
    if (r.statusCode != 200) throw ApiException(r.statusCode, _error(r));
    final s = _parse(jsonDecode(r.body));
    await _save(s);
    return s;
  }

  Future<AuthSession> register(
      String email,
      String password,
      String fullName,
      String phone,
      ) async {
    final r = await guarded(() => http.post(
      Uri.parse('${AppConfig.supabaseUrl}/auth/v1/signup'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'password': password,
        'data': {'full_name': fullName, 'phone': phone},
      }),
    ));
    if (r.statusCode != 200) throw ApiException(r.statusCode, _error(r));
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    if (!j.containsKey('access_token')) {
      throw ApiException(200, 'Account created. Please confirm your email, then log in.');
    }
    final s = _parse(j);
    await _save(s);
    return s;
  }

  /// Returns true if refreshed, false if the refresh token was rejected.
  /// Throws OfflineException when there is no network.
  Future<bool> refresh() async {
    final cur = session;
    if (cur == null) return false;
    final r = await guarded(() => http.post(
      Uri.parse('${AppConfig.supabaseUrl}/auth/v1/token?grant_type=refresh_token'),
      headers: _headers,
      body: jsonEncode({'refresh_token': cur.refreshToken}),
    ));
    if (r.statusCode == 200) {
      await _save(_parse(jsonDecode(r.body), previous: cur));
      return true;
    }
    if (r.statusCode == 400 || r.statusCode == 401) return false;
    throw ApiException(r.statusCode, _error(r));
  }

  Future<String> validAccessToken() async {
    final cur = session;
    if (cur == null) throw SessionExpiredException();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (cur.expiresAt - now < 60) {
      final ok = await refresh();
      if (!ok) throw SessionExpiredException();
    }
    return session!.accessToken;
  }

  Future<void> logout() async {
    final cur = session;
    if (cur != null) {
      try {
        await http.post(
          Uri.parse('${AppConfig.supabaseUrl}/auth/v1/logout'),
          headers: {..._headers, 'Authorization': 'Bearer ${cur.accessToken}'},
        );
      } catch (_) {}
    }
    session = null;
    await _store.delete(key: _key);
  }
}