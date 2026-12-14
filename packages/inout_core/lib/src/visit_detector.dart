import 'config.dart';
import 'geo.dart';

enum VisitEventType { arrived, left }

class VisitEvent {
  const VisitEvent(this.type, this.time);
  final VisitEventType type;
  final DateTime time;
}

/// Decide la llegada y la salida de UN local a partir de lecturas de GPS.
///
/// Regla del manual: llegada cuando está dentro de [arriveRadius] por
/// [confirmReadings] lecturas seguidas; salida cuando está a más de
/// [exitRadius] por [confirmReadings] lecturas seguidas. La diferencia entre
/// ambos radios evita falsas salidas por saltos del GPS.
class VisitDetector {
  VisitDetector({
    required this.place,
    this.arriveRadius = AppConfig.nearbyRadiusMeters,
    this.exitRadius = AppConfig.exitRadiusMeters,
    this.confirmReadings = AppConfig.confirmReadings,
  }) : assert(exitRadius >= arriveRadius);

  final LatLng place;
  final double arriveRadius;
  final double exitRadius;
  final int confirmReadings;

  bool _inside = false;
  int _streak = 0;
  DateTime? _firstOfStreak;

  bool get isInside => _inside;

  /// Procesa una lectura. Devuelve un evento cuando cambia el estado.
  /// La hora del evento es la de la primera lectura de la racha.
  VisitEvent? add(LatLng position, DateTime time) {
    final d = distanceMeters(place, position);
    final pushesChange = _inside ? d > exitRadius : d <= arriveRadius;
    if (!pushesChange) {
      _streak = 0;
      _firstOfStreak = null;
      return null;
    }
    _firstOfStreak ??= time;
    _streak++;
    if (_streak < confirmReadings) return null;

    _inside = !_inside;
    final event = VisitEvent(
      _inside ? VisitEventType.arrived : VisitEventType.left,
      _firstOfStreak!,
    );
    _streak = 0;
    _firstOfStreak = null;
    return event;
  }
}
