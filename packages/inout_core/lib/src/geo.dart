import 'dart:math' as math;

/// Punto geográfico simple (grados decimales).
class LatLng {
  const LatLng(this.lat, this.lng);
  final double lat;
  final double lng;

  @override
  String toString() => 'LatLng($lat, $lng)';
}

const _earthRadiusMeters = 6371000.0;

/// Distancia en metros entre dos puntos (fórmula de Haversine).
double distanceMeters(LatLng a, LatLng b) {
  double rad(double deg) => deg * math.pi / 180;
  final dLat = rad(b.lat - a.lat);
  final dLng = rad(b.lng - a.lng);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.lat)) *
          math.cos(rad(b.lat)) *
          math.pow(math.sin(dLng / 2), 2);
  return 2 * _earthRadiusMeters * math.asin(math.min(1.0, math.sqrt(h)));
}

/// Resultado de [nearby]: un elemento con su distancia al punto de consulta.
class Nearby<T> {
  const Nearby(this.item, this.meters);
  final T item;
  final double meters;
}

/// R11: devuelve los elementos a menos de [radiusMeters], del más cercano al
/// más lejano. No adivina un solo local: el vendedor elige.
List<Nearby<T>> nearby<T>(
  LatLng from,
  Iterable<T> items,
  LatLng Function(T) positionOf, {
  required double radiusMeters,
}) {
  final result = <Nearby<T>>[];
  for (final item in items) {
    final d = distanceMeters(from, positionOf(item));
    if (d <= radiusMeters) result.add(Nearby(item, d));
  }
  result.sort((a, b) => a.meters.compareTo(b.meters));
  return result;
}

/// Una lectura de ubicación tomada en un momento puntual (al registrar un
/// local, al entrar a una visita o al tomar una foto).
class GeoFix {
  const GeoFix({
    required this.position,
    required this.accuracyMeters,
    required this.time,
    this.isMocked = false,
  });

  final LatLng position;

  /// Error estimado en metros.
  final double accuracyMeters;
  final DateTime time;

  /// Android avisa si la posición viene de una app de ubicación falsa.
  final bool isMocked;

  /// Campos para guardar junto al dato (prefijo para distinguir varios).
  Map<String, Object?> toMap([String prefix = '']) => {
    '${prefix}lat': position.lat,
    '${prefix}lng': position.lng,
    '${prefix}acc': accuracyMeters,
    if (isMocked) '${prefix}mock': true,
  };

  static GeoFix? fromMap(
    Map<String, Object?> m,
    DateTime time, [
    String prefix = '',
  ]) {
    final lat = m['${prefix}lat'] as num?;
    final lng = m['${prefix}lng'] as num?;
    if (lat == null || lng == null) return null;
    return GeoFix(
      position: LatLng(lat.toDouble(), lng.toDouble()),
      accuracyMeters: (m['${prefix}acc'] as num?)?.toDouble() ?? 0,
      time: time,
      isMocked: m['${prefix}mock'] == true,
    );
  }
}
