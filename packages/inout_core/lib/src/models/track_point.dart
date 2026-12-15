import '../config.dart';
import '../geo.dart';

/// Un punto de la ruta (R01, R02).
///
/// Hay tres tipos:
/// - Punto normal: coordenadas + precisión.
/// - Pulso ([isPulse]): el vendedor no se movió; solo dice "sigo aquí" y la
///   precisión de esa lectura, sin repetir coordenadas.
/// - Sin señal ([noFix]): el GPS no dio ninguna posición en esa lectura.
class TrackPoint {
  const TrackPoint({
    required this.time,
    this.lat,
    this.lng,
    this.accuracyMeters,
    this.isPulse = false,
    this.isMocked = false,
    this.noFix = false,
    this.battery,
  }) : assert(isPulse || noFix || (lat != null && lng != null));

  const TrackPoint.pulse(DateTime time, {double? accuracyMeters, int? battery})
    : this(
        time: time,
        isPulse: true,
        accuracyMeters: accuracyMeters,
        battery: battery,
      );

  const TrackPoint.noFix(DateTime time, {int? battery})
    : this(time: time, noFix: true, battery: battery);

  final DateTime time;
  final double? lat;
  final double? lng;

  /// Error estimado en metros (radio del círculo de confianza del GPS).
  final double? accuracyMeters;
  final bool isPulse;

  /// Seguridad: Android marca los puntos que vienen de una app de ubicación falsa.
  final bool isMocked;

  /// El GPS no respondió en esa lectura (interiores, GPS apagado, etc.).
  final bool noFix;

  /// R16: batería del celular en esa lectura (0-100).
  final int? battery;

  /// Copia con la batería indicada.
  TrackPoint withBattery(int? value) => TrackPoint(
    time: time,
    lat: lat,
    lng: lng,
    accuracyMeters: accuracyMeters,
    isPulse: isPulse,
    isMocked: isMocked,
    noFix: noFix,
    battery: value,
  );

  LatLng? get position =>
      (lat != null && lng != null) ? LatLng(lat!, lng!) : null;

  /// Sirve para dibujar la ruta: tiene coordenadas, error aceptable y no es falso.
  bool get isUsableForRoute =>
      !isPulse &&
      !noFix &&
      !isMocked &&
      position != null &&
      (accuracyMeters ?? double.infinity) <= AppConfig.maxAccuracyMeters;

  Map<String, Object?> toMap() => {
    't': time.toUtc().toIso8601String(),
    if (lat != null) 'lat': lat,
    if (lng != null) 'lng': lng,
    if (accuracyMeters != null)
      'acc': (accuracyMeters! * 10).roundToDouble() / 10,
    'pulse': isPulse,
    if (isMocked) 'mock': true,
    if (noFix) 'nofix': true,
    if (battery != null) 'bat': battery,
  };

  factory TrackPoint.fromMap(Map<String, Object?> map) => TrackPoint(
    time: DateTime.parse(map['t'] as String),
    lat: (map['lat'] as num?)?.toDouble(),
    lng: (map['lng'] as num?)?.toDouble(),
    accuracyMeters: (map['acc'] as num?)?.toDouble(),
    isPulse: map['pulse'] as bool? ?? false,
    isMocked: map['mock'] as bool? ?? false,
    noFix: map['nofix'] as bool? ?? false,
    battery: (map['bat'] as num?)?.toInt(),
  );
}
