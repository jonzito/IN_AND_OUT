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
    this.hasPhoto = true,
    this.photoAt,
    this.deleted = false,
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

  /// Panel: false cuando el administrador borró la foto de la fachada y
  /// el vendedor debe tomarla de nuevo.
  final bool hasPhoto;

  /// Hora de la foto de fachada vigente (solo si se volvió a tomar). Sirve
  /// para que los celulares sepan que la foto guardada ya no sirve.
  final String? photoAt;

  /// Panel: el administrador lo eliminó. Se oculta en la app y el panel,
  /// pero el documento queda para que las visitas viejas sigan teniendo nombre.
  final bool deleted;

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
    'hasPhoto': hasPhoto,
    if (photoAt != null) 'photoAt': photoAt,
    if (deleted) 'deleted': true,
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
    // Locales anteriores al panel no traen el campo: tenían foto.
    hasPhoto: map['hasPhoto'] != false,
    photoAt: map['photoAt'] as String?,
    deleted: map['deleted'] == true,
  );

  /// Copia con la foto de fachada nueva (el vendedor la volvió a tomar).
  Place withNewPhoto(DateTime at) => Place(
    id: id,
    name: name,
    ruc: ruc,
    position: position,
    createdBy: createdBy,
    createdAt: createdAt,
    accuracyMeters: accuracyMeters,
    address: address,
    photoAt: at.toUtc().toIso8601String(),
  );

  /// Lo que el vendedor envía al volver a tomar la foto (las reglas solo le
  /// dejan cambiar estos campos, y solo si el administrador la había borrado).
  static Map<String, Object?> photoRetakenUpdate(DateTime at) => {
    'hasPhoto': true,
    'photoAt': at.toUtc().toIso8601String(),
  };

  /// Lo que el panel escribe al borrar la foto de la fachada.
  static Map<String, Object?> photoRemovedUpdate({
    required String adminId,
    required DateTime at,
  }) => {
    'hasPhoto': false,
    'photoRemovedBy': adminId,
    'photoRemovedAt': at.toUtc().toIso8601String(),
  };

  /// Lo que el panel escribe al eliminar el local.
  static Map<String, Object?> deletedUpdate({
    required String adminId,
    required DateTime at,
  }) => {
    'deleted': true,
    'deletedBy': adminId,
    'deletedAt': at.toUtc().toIso8601String(),
  };

  /// Coincide con lo que el vendedor escribe en el buscador (nombre o RUC).
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final digits = Ruc.normalize(q);
    return name.toLowerCase().contains(q) ||
        (digits.isNotEmpty && ruc.contains(digits));
  }
}
