import 'config.dart';
import 'geo.dart';
import 'models/place.dart';

/// Paso 8: llegada o salida de un local detectada por el GPS.
enum PresenceEventType { arrived, left }

class PresenceEvent {
  const PresenceEvent(this.type, this.placeId, this.time);

  final PresenceEventType type;
  final String placeId;

  /// Hora de la PRIMERA lectura que confirmó el cambio (no la de la última):
  /// así la llegada y la salida quedan con la hora real.
  final DateTime time;

  @override
  String toString() => 'PresenceEvent(${type.name}, $placeId, $time)';
}

/// Paso 8: decide en qué local está el vendedor a partir de las lecturas de
/// GPS de la jornada (una por minuto). Usa las mismas reglas que
/// [VisitDetector], pero con todos los locales cercanos a la vez:
///
/// - Llegada: el local MÁS CERCANO a menos de [arriveRadius] (30 m) en
///   [confirmReadings] lecturas seguidas. Si dos locales están pegados, gana
///   el más cercano; si cambia de uno a otro, la cuenta empieza de nuevo.
/// - Salida: a más de [exitRadius] (50 m) del local en [confirmReadings]
///   lecturas seguidas. La diferencia entre ambos radios evita falsas salidas
///   por saltos del GPS.
/// - Lecturas con mucho error (más de [maxAccuracy]) o de ubicación falsa no
///   cuentan para nada: ni suman ni cortan la racha.
///
/// El estado se puede guardar ([toMap]) para seguir igual si Android
/// reinicia el servicio de la jornada.
class PresenceTracker {
  PresenceTracker({
    this.arriveRadius = AppConfig.nearbyRadiusMeters,
    this.exitRadius = AppConfig.exitRadiusMeters,
    this.confirmReadings = AppConfig.confirmReadings,
    this.maxAccuracy = AppConfig.maxAccuracyMeters,
  }) : assert(exitRadius >= arriveRadius);

  final double arriveRadius;
  final double exitRadius;
  final int confirmReadings;
  final double maxAccuracy;

  String? _insideId;
  LatLng? _insidePos;
  DateTime? _insideSince;

  String? _candidateId;
  int _streak = 0;
  DateTime? _firstOfStreak;

  /// Local donde está ahora (o null).
  String? get insidePlaceId => _insideId;

  /// Desde cuándo está en ese local.
  DateTime? get insideSince => _insideSince;

  /// Procesa una lectura con los locales cercanos conocidos. Devuelve el
  /// evento si hubo llegada o salida, o null.
  PresenceEvent? add(GeoFix fix, Iterable<Place> places) {
    if (fix.isMocked || fix.accuracyMeters > maxAccuracy) return null;
    final here = fix.position;

    final insideId = _insideId;
    if (insideId != null) {
      // Si el local sigue en la lista se usa su posición actual (por si el
      // administrador lo corrigió); si no, la que se guardó al llegar.
      final pos =
          places.where((p) => p.id == insideId).firstOrNull?.position ??
          _insidePos!;
      if (distanceMeters(here, pos) <= exitRadius) {
        _resetStreak();
        return null;
      }
      if (_count(insideId, fix.time) < confirmReadings) return null;
      final event = PresenceEvent(
        PresenceEventType.left,
        insideId,
        _firstOfStreak!,
      );
      _insideId = null;
      _insidePos = null;
      _insideSince = null;
      _resetStreak();
      return event;
    }

    final near = nearby(
      here,
      places,
      (p) => p.position,
      radiusMeters: arriveRadius,
    );
    if (near.isEmpty) {
      _resetStreak();
      return null;
    }
    final place = near.first.item;
    if (_count(place.id, fix.time) < confirmReadings) return null;
    final event = PresenceEvent(
      PresenceEventType.arrived,
      place.id,
      _firstOfStreak!,
    );
    _insideId = place.id;
    _insidePos = place.position;
    _insideSince = _firstOfStreak;
    _resetStreak();
    return event;
  }

  /// Olvida el local actual sin generar salida (por ejemplo, al empezar una
  /// jornada nueva).
  void reset() {
    _insideId = null;
    _insidePos = null;
    _insideSince = null;
    _resetStreak();
  }

  int _count(String id, DateTime time) {
    if (_candidateId != id) {
      _candidateId = id;
      _streak = 0;
      _firstOfStreak = time;
    }
    _firstOfStreak ??= time;
    return ++_streak;
  }

  void _resetStreak() {
    _candidateId = null;
    _streak = 0;
    _firstOfStreak = null;
  }

  Map<String, Object?> toMap() => {
    if (_insideId != null) 'in': _insideId,
    if (_insidePos != null) 'lat': _insidePos!.lat,
    if (_insidePos != null) 'lng': _insidePos!.lng,
    if (_insideSince != null) 'since': _insideSince!.toUtc().toIso8601String(),
    if (_candidateId != null) 'cand': _candidateId,
    'streak': _streak,
    if (_firstOfStreak != null)
      'first': _firstOfStreak!.toUtc().toIso8601String(),
  };

  /// Retoma el estado guardado. Si está dañado, empieza de cero.
  void restore(Map<String, Object?> m) {
    try {
      final lat = m['lat'] as num?;
      final lng = m['lng'] as num?;
      _insideId = m['in'] as String?;
      _insidePos = lat == null || lng == null
          ? null
          : LatLng(lat.toDouble(), lng.toDouble());
      if (_insideId != null && _insidePos == null) _insideId = null;
      _insideSince = _date(m['since']);
      _candidateId = m['cand'] as String?;
      _streak = (m['streak'] as num?)?.toInt() ?? 0;
      _firstOfStreak = _date(m['first']);
    } catch (_) {
      reset();
    }
  }

  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;
}
