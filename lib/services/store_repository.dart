import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store.dart';
import '../utils/net.dart';
import 'api_client.dart';

/// Profile, stores (outlets) and admin contacts. Every read is cached so the
/// sidebar, store switcher and contact list still work offline.
class StoreRepository {
  StoreRepository(this.api);
  final ApiClient api;

  Future<dynamic> _cached(String key, Future<dynamic> Function() fetch) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final data = await fetch();
      await prefs.setString(key, jsonEncode(data));
      return data;
    } on OfflineException {
      final raw = prefs.getString(key);
      if (raw == null) rethrow;
      return jsonDecode(raw);
    }
  }

  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith('cache_') || k == 'current_store' || k == 'skipped_join').toList()) {
      await prefs.remove(k);
    }
  }

  Future<Profile> profile(String uid) async {
    final data = await _cached('cache_profile', () async {
      final res = await api.send('GET', '/rest/v1/profiles?id=eq.$uid&select=*');
      final list = jsonDecode(res.body) as List;
      if (list.isEmpty) throw ApiException(404, 'Profile not found');
      return list.first;
    });
    return Profile.fromJson(data as Map<String, dynamic>);
  }

  /// Super Admin sees every store; others see the stores they belong to.
  Future<List<Store>> stores(String uid, bool isSuper) async {
    final data = await _cached('cache_stores', () async {
      if (isSuper) {
        final res = await api.send('GET', '/rest/v1/stores?select=*&order=name.asc');
        return (jsonDecode(res.body) as List)
            .map((e) => {...(e as Map<String, dynamic>), 'my_role': 'super_admin'})
            .toList();
      }
      final res = await api.send('GET',
          '/rest/v1/store_members?user_id=eq.$uid&select=role,stores(id,name,address,phone)');
      return (jsonDecode(res.body) as List)
          .where((r) => r['stores'] != null)
          .map((r) => {...(r['stores'] as Map<String, dynamic>), 'my_role': r['role']})
          .toList();
    });
    final list = (data as List).map((e) => Store.fromJson(e as Map<String, dynamic>)).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<List<Contact>> contacts(String storeId) async {
    final data = await _cached('cache_contacts_$storeId', () async {
      final res = await api.send('POST', '/rest/v1/rpc/store_contacts', json: {'p_store': storeId});
      return jsonDecode(res.body);
    });
    return (data as List).map((e) => Contact.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> joinStore(String code) async {
    await api.send('POST', '/rest/v1/rpc/join_store', json: {'p_code': code.trim()});
  }

  Future<void> updateProfile(String uid, String fullName, String phone) async {
    await api.send('PATCH', '/rest/v1/profiles?id=eq.$uid',
        json: {'full_name': fullName, 'phone': phone}, headers: {'Prefer': 'return=minimal'});
  }
}
