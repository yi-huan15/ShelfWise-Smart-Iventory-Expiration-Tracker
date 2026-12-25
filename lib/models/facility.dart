class Facility {
  final String id;
  final String name;
  final String type; // food_bank | recycling | supplier | disposal
  final String address;
  final double lat;
  final double lng;
  final String? phone;
  double? distanceKm;

  Facility({
    required this.id,
    required this.name,
    required this.type,
    required this.address,
    required this.lat,
    required this.lng,
    this.phone,
    this.distanceKm,
  });

  factory Facility.fromJson(Map<String, dynamic> j) => Facility(
        id: j['id'] as String,
        name: j['name'] as String,
        type: j['type'] as String,
        address: (j['address'] ?? '') as String,
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        phone: j['phone'] as String?,
      );

  Map<String, Object?> toDb() => {
        'id': id, 'name': name, 'type': type, 'address': address,
        'lat': lat, 'lng': lng, 'phone': phone,
      };

  factory Facility.fromDb(Map<String, Object?> m) => Facility(
        id: m['id'] as String,
        name: m['name'] as String,
        type: m['type'] as String,
        address: m['address'] as String,
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        phone: m['phone'] as String?,
      );

  static const typeLabels = {
    'food_bank': 'Food bank / donation',
    'recycling': 'Recycling point',
    'disposal': 'Waste disposal',
    'supplier': 'Supplier',
  };
  String get typeLabel => typeLabels[type] ?? type;
}

final List<Facility> sibuFacilities = [
  Facility(
    id: 'sibu-tzuchi-rejang-park',
    name: 'Tzu-Chi Recycling Centre Sibu',
    type: 'recycling',
    address: 'Lorong Rejang Park 14, 96000 Sibu, Sarawak',
    lat: 2.3350,
    lng: 111.8450,
    phone: '084-349 712',
  ),
  Facility(
    id: 'sibu-pahlawan-recycling',
    name: 'Jalan Pahlawan Recycling Centre',
    type: 'recycling',
    address: 'Lorong Pahlawan 7C / Jalan Diong Lik, 96000 Sibu, Sarawak',
    lat: 2.3000,
    lng: 111.8300,
    phone: null,
  ),
  Facility(
    id: 'sibu-agape-centre',
    name: 'Sibu AGAPE Centre',
    type: 'food_bank',
    address: 'No. 1-9, Pusat Suria Permata, Lorong Upper Lanang 10A, 96000 Sibu, Sarawak',
    lat: 2.3100,
    lng: 111.8550,
    phone: null,
  ),
];