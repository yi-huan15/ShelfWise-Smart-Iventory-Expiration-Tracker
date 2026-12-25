import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store.dart';
import '../services/auth_service.dart';
import '../services/store_repository.dart';
import '../utils/net.dart';

/// Who am I, which outlets can I use, which one is selected, whom to contact.
class StoreViewModel extends ChangeNotifier {
  StoreViewModel(this._repo, this._auth);
  final StoreRepository _repo;
  final AuthService _auth;

  Profile? profile;
  List<Store> stores = [];
  Store? current;
  List<Contact> contacts = [];
  bool loading = false;
  String? error;

  /// The user chose "Skip for now" on the join-store screen (remembered on this device).
  bool skippedJoin = false;

  Future<void> skipJoin() async {
    skippedJoin = true;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('skipped_join', true);
  }

  bool get isSuperAdmin => profile?.isSuperAdmin ?? false;
  String get roleLabel => isSuperAdmin ? 'Super Admin' : (current?.roleLabel ?? 'Staff');

  Future<void> load() async {
    final uid = _auth.session?.userId;
    if (uid == null) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      profile = await _repo.profile(uid);
      stores = await _repo.stores(uid, profile!.isSuperAdmin);
      final saved = (await SharedPreferences.getInstance()).getString('current_store');
      current = stores.where((s) => s.id == saved).firstOrNull ?? stores.firstOrNull;
      final prefs = await SharedPreferences.getInstance();
      skippedJoin = prefs.getBool('skipped_join') ?? false;
      if (stores.isNotEmpty) {
        skippedJoin = false;
        await prefs.remove('skipped_join');
      }
    } on OfflineException {
      error = 'You are offline and nothing is saved on this device yet.';
    } on SessionExpiredException {
      // handled by AuthViewModel
    } on ApiException catch (e) {
      error = e.message;
    }
    loading = false;
    notifyListeners();
    await loadContacts();
  }

  Future<void> select(Store s) async {
    current = s;
    (await SharedPreferences.getInstance()).setString('current_store', s.id);
    notifyListeners();
    await loadContacts();
  }

  Future<void> loadContacts() async {
    final c = current;
    if (c == null) return;
    try {
      contacts = await _repo.contacts(c.id);
    } catch (_) {
      contacts = [];
    }
    notifyListeners();
  }

  /// Returns null on success, otherwise an error message.
  Future<String?> joinStore(String code) async {
    try {
      await _repo.joinStore(code);
      await load();
      return null;
    } on OfflineException {
      return 'No internet connection.';
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<String?> updateProfile(String name, String phone) async {
    final p = profile;
    if (p == null) return 'Not loaded';
    try {
      await _repo.updateProfile(p.id, name, phone);
      profile = Profile(id: p.id, email: p.email, fullName: name, phone: phone, role: p.role);
      notifyListeners();
      await load();
      return null;
    } on OfflineException {
      return 'You need an internet connection to change your details.';
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<void> clear() async {
    profile = null;
    stores = [];
    current = null;
    contacts = [];
    error = null;
    skippedJoin = false;
    await _repo.clearCache();
    notifyListeners();
  }
}
