import 'dart:convert';
import '../models/facility.dart';
import 'api_client.dart';
import 'local_db.dart';

class FacilityRepository {
  FacilityRepository(this.api, this.db);
  final ApiClient api;
  final LocalDb db;

  /// Returns fresh data when online, otherwise Sibu facilities cached in SQLite.
  Future<List<Facility>> load() async {
    try {
      final res = await api.send('GET', '/rest/v1/facilities?select=*&order=name.asc');
      final list = (jsonDecode(res.body) as List).map((e) => Facility.fromJson(e)).toList();
      if (list.isNotEmpty) {
        await db.replaceFacilities(list);
        return list;
      }
    } catch (_) {
      // Fall back to local SQLite or Sibu seed list below.
    }

    final cached = await db.facilities();
    if (cached.isNotEmpty) {
      return cached;
    }

    await db.replaceFacilities(sibuFacilities);
    return List<Facility>.from(sibuFacilities);
  }
}