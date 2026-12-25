import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import '../models/facility.dart';
import '../services/facility_repository.dart';

class FacilityViewModel extends ChangeNotifier {
  FacilityViewModel(this._repo);
  final FacilityRepository _repo;

  List<Facility> _items = [];
  Position? position;
  String? typeFilter;
  bool loading = false;
  String? locationError;

  List<Facility> get items =>
      _items.where((f) => typeFilter == null || f.type == typeFilter).toList();

  void setType(String? t) { typeFilter = t; notifyListeners(); }

  Future<void> load() async {
    loading = true;
    notifyListeners();
    _items = await _repo.load();
    loading = false;
    notifyListeners();
    await locate();
  }

  /// GPS -> distance to every facility -> sorted nearest first.
  Future<void> locate() async {
    locationError = null;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        locationError = 'Turn on GPS to find the nearest facility.';
      } else {
        var perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
        if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
          locationError = 'Location permission is required to sort by distance.';
        } else {
          position = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
          for (final f in _items) {
            f.distanceKm = Geolocator.distanceBetween(
                    position!.latitude, position!.longitude, f.lat, f.lng) / 1000;
          }
          _items.sort((a, b) => (a.distanceKm ?? 1e9).compareTo(b.distanceKm ?? 1e9));
        }
      }
    } catch (_) {
      locationError = 'Could not get your location.';
    }
    notifyListeners();
  }
}
