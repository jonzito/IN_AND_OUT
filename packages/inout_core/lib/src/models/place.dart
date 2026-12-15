import '../geo.dart';
import '../geohash.dart';
import '../ruc.dart';

/// Local o punto de venta (colección `places`, R07).
///
/// El id es `<vendedor>_<milisegundos>`: se crea en el celular, así el local
/// se puede usar al instante aunque no haya señal y reenviarlo no duplica.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.ruc,
    required this.position,
    required this.createdBy,
    required this.createdAt,
    this.accuracyMeters,
    this.address,
  });

  /// Crea un local nuevo desde el formulario. Limpia el nombre y el RUC.
  factory Place.create({
    required String sellerId,
    required String name,
    required String ruc,
    required GeoFix fix,
    String? address,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final cleanAddress = address?.trim();
    return Place(
      id: '${sellerId}_${t.millisecondsSinceEpoch}',
      name: cleanName(name),
      ruc: Ruc.normalize(ruc),
      position: fix.position,
      accuracyMeters: fix.accuracyMeters,
      createdBy: sellerId,
      createdAt: t,
      address: cleanAddress == null || cleanAddress.isEmpty
          ? null
          : cleanAddress,
    );
  }

  final String id;
  final String name;
  final String ruc;
  final LatLng position;
  final String createdBy;
  final DateTime createdAt;

  /// Error del GPS cuando se registró (para saber qué tan bien ubicado está).
  final double? accuracyMeters;

  /// Referencia opcional (calle, esquina).
  final String? address;

  /// Celda geohash de 6 letras: para buscar locales cercanos en Firestore.
  String get gh6 => Geohash.encode(position);

  /// Quita espacios repetidos y en los extremos.
  static String cleanName(String input) =>
      input.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Revisa el formulario. Devuelve el error a mostrar, o null si está bien.
  static String? validateName(String input) {
    final n = cleanName(input);
    if (n.length < 2) return 'Escribe el nombre del local';
    if (n.length > 80) return 'Máximo 80 letras';
    return null;
  }

  static String? validateRuc(String input) {
    if (Ruc.normalize(input).isEmpty) return 'Escribe el RUC';
    if (!Ruc.isValid(input)) return 'El RUC debe tener 13 números';
    return null;
  }

  Map<String, Object?> toMap() => {
    'name': name,
    // En minúsculas, para buscar por nombre sin importar mayúsculas.
    'nameLower': name.toLowerCase(),
    'ruc': ruc,
    'lat': position.lat,
    'lng': position.lng,
    'gh6': gh6,
    if (accuracyMeters != null) 'acc': accuracyMeters,
    if (address != null) 'address': address,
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
    accuracyMeters: (map['acc'] as num?)?.toDouble(),
    address: map['address'] as String?,
    createdBy: map['createdBy'] as String,
    createdAt: DateTime.parse(map['createdAt'] as String),
  );

  /// Coincide con lo que el vendedor escribe en el buscador (nombre o RUC).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = Ruc.normalize(q);
    return name.toLowerCase().contains(q) ||
        (digits.isNotEmpty && ruc.contains(digits));
  }
}
