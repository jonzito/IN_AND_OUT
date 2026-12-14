import '../geo.dart';

/// Local o punto de venta (colección `places`, R07).
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.ruc,
    required this.position,
    required this.createdBy,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String ruc;
  final LatLng position;
  final String createdBy;
  final DateTime createdAt;

  Map<String, Object?> toMap() => {
    'name': name,
    'ruc': ruc,
    'lat': position.lat,
    'lng': position.lng,
    'createdBy': createdBy,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory Place.fromMap(String id, Map<String, Object?> map) => Place(
    id: id,
    name: map['name'] as String,
    ruc: map['ruc'] as String,
    position: LatLng(
      (map['lat'] as num).toDouble(),
      (map['lng'] as num).toDouble(),
    ),
    createdBy: map['createdBy'] as String,
    createdAt: DateTime.parse(map['createdAt'] as String),
  );
}
