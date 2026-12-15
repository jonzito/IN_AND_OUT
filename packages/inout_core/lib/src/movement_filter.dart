import 'dart:math' as math;

import 'config.dart';
import 'geo.dart';
import 'models/track_point.dart';

/// Una lectura cruda del GPS, antes de decidir si es punto o pulso.
class GpsFix {
  const GpsFix({
    required this.time,
    required this.lat,
    required this.lng,
    required this.accuracyMeters,
    this.isMocked = false,
  });

  final DateTime time;
  final double lat;
  final double lng;
  final double accuracyMeters;
  final bool isMocked;

  LatLng get position => LatLng(lat, lng);
}

/// R01: convierte cada lectura en punto (si se movió) o pulso (si sigue en
/// el mismo sitio). Guarda el último punto real para comparar.
///
/// Para no confundir el "temblor" del GPS con movimiento, el umbral es el
/// mayor entre [minMovementMeters] y el error de la lectura nueva.
class MovementFilter {
  MovementFilter({this.minMovementMeters = AppConfig.minMovementMeters});

  final double minMovementMeters;
  GpsFix? _lastPoint;

  /// Último punto con coordenadas que se guardó.
  GpsFix? get lastPoint => _lastPoint;

  TrackPoint classify(GpsFix fix) {
    final last = _lastPoint;
    if (last != null) {
      final moved = distanceMeters(last.position, fix.position);
      final threshold = math.max(minMovementMeters, fix.accuracyMeters);
      if (moved < threshold && !fix.isMocked) {
        return TrackPoint.pulse(fix.time, accuracyMeters: fix.accuracyMeters);
      }
    }
    // Un punto muy impreciso no se usa como referencia si ya hay una mejor.
    if (last == null || fix.accuracyMeters <= AppConfig.maxAccuracyMeters) {
      _lastPoint = fix;
    }
    return TrackPoint(
      time: fix.time,
      lat: fix.lat,
      lng: fix.lng,
      accuracyMeters: fix.accuracyMeters,
      isMocked: fix.isMocked,
    );
  }
}

/// Máxima precisión: de varias lecturas tomadas en la ventana de muestreo,
/// devuelve la de menor error (o null si no hubo ninguna).
GpsFix? bestFix(Iterable<GpsFix> fixes) {
  GpsFix? best;
  for (final f in fixes) {
    if (best == null || f.accuracyMeters < best.accuracyMeters) best = f;
  }
  return best;
}
