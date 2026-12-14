import '../config.dart';
import '../geo.dart';

/// Un punto de la ruta (R01, R02). Si [isPulse] es verdadero, el vendedor no
/// se movió y el punto solo dice "sigo aquí" (sin coordenadas nuevas).
class TrackPoint {
  const TrackPoint({
    required this.time,
    this.lat,
    this.lng,
    this.accuracyMeters,
    this.isPulse = false,
    this.isMocked = false,
  }) : assert(isPulse || (lat != null && lng != null));

  const TrackPoint.pulse(DateTime time) : this(time: time, isPulse: true);

  final DateTime time;
  final double? lat;
  final double? lng;
  final double? accuracyMeters;
  final bool isPulse;

  /// Seguridad: Android marca los puntos que vienen de una app de ubicación falsa.
  final bool isMocked;

  LatLng? get position =>
      (lat != null && lng != null) ? LatLng(lat!, lng!) : null;

  /// Sirve para dibujar la ruta: tiene coordenadas, error aceptable y no es falso.
  bool get isUsableForRoute =>
      !isPulse &&
      !isMocked &&
      position != null &&
      (accuracyMeters ?? double.infinity) <= AppConfig.maxAccuracyMeters;

  Map<String, Object?> toMap() => {
    't': time.toUtc().toIso8601String(),
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
    if (accuracyMeters != null) 'acc': accuracyMeters,
    'pulse': isPulse,
    if (isMocked) 'mock': true,
  };

  factory TrackPoint.fromMap(Map<String, Object?> map) => TrackPoint(
    time: DateTime.parse(map['t'] as String),
    lat: (map['lat'] as num?)?.toDouble(),
    lng: (map['lng'] as num?)?.toDouble(),
    accuracyMeters: (map['acc'] as num?)?.toDouble(),
    isPulse: map['pulse'] as bool? ?? false,
    isMocked: map['mock'] as bool? ?? false,
  );
}
