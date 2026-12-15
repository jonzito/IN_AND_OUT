import 'config.dart';
import 'geo.dart';
import 'models/track_point.dart';

/// Ruta del día lista para dibujar (Paso 6).
///
/// Usa solo los puntos GPS crudos que sirven ([TrackPoint.isUsableForRoute]):
/// sin pulsos, sin "sin señal", sin ubicación falsa y con error aceptable.
/// No usa ninguna API de rutas: se unen los puntos en orden de hora.
class DayRoute {
  DayRoute._(this.segments, this.gaps, this.discarded);

  /// Arma la ruta a partir de los puntos guardados (en cualquier orden).
  ///
  /// - Quita "saltos" del GPS: un punto que exigiría ir a más de
  ///   [AppConfig.maxRouteSpeedKmh] desde el anterior se descarta.
  /// - Si entre dos puntos pasan más de [AppConfig.routeGapSplit] (sin señal,
  ///   celular apagado...), la ruta se corta en tramos y ese hueco se guarda
  ///   en [gaps] para dibujarlo punteado: no se sabe por dónde fue.
  factory DayRoute.fromPoints(Iterable<TrackPoint> points) {
    final usable = points.where((p) => p.isUsableForRoute).toList()
      ..sort((a, b) => a.time.compareTo(b.time));
    final segments = <List<TrackPoint>>[];
    final gaps = <(TrackPoint, TrackPoint)>[];
    var discarded = 0;
    TrackPoint? prev;
    for (final p in usable) {
      if (prev == null) {
        segments.add([p]);
        prev = p;
        continue;
      }
      if (_speedKmh(prev, p) > AppConfig.maxRouteSpeedKmh) {
        discarded++;
        continue;
      }
      if (p.time.difference(prev.time) > AppConfig.routeGapSplit) {
        gaps.add((prev, p));
        segments.add([p]);
      } else {
        segments.last.add(p);
      }
      prev = p;
    }
    return DayRoute._(segments, gaps, discarded);
  }

  /// Tramos continuos de la ruta, cada uno con al menos un punto.
  final List<List<TrackPoint>> segments;

  /// Huecos largos sin datos entre el último punto de un tramo y el primero
  /// del siguiente.
  final List<(TrackPoint, TrackPoint)> gaps;

  /// Puntos descartados por ser saltos imposibles del GPS.
  final int discarded;

  bool get isEmpty => segments.isEmpty;

  /// Todos los puntos usados, en orden.
  List<TrackPoint> get points => [for (final s in segments) ...s];

  TrackPoint? get first => isEmpty ? null : segments.first.first;
  TrackPoint? get last => isEmpty ? null : segments.last.last;

  /// Metros recorridos dentro de los tramos (los huecos no se suman).
  double get distanceMeters {
    var total = 0.0;
    for (final s in segments) {
      for (var i = 1; i < s.length; i++) {
        total += _meters(s[i - 1], s[i]);
      }
    }
    return total;
  }

  /// Tiempo entre el primer y el último punto.
  Duration get duration =>
      isEmpty ? Duration.zero : last!.time.difference(first!.time);
}

double _meters(TrackPoint a, TrackPoint b) =>
    distanceMeters(a.position!, b.position!);

double _speedKmh(TrackPoint a, TrackPoint b) {
  final seconds = b.time.difference(a.time).inMilliseconds / 1000;
  final meters = _meters(a, b);
  if (seconds <= 0) return meters > 0 ? double.infinity : 0;
  return meters / seconds * 3.6;
}
