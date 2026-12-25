import 'config.dart';
import 'geo.dart';
import 'models/track_point.dart';
import 'models/visit.dart';

/// Horario en que se aceptan fotos de galería para una visita: desde que
/// entró al local hasta que salió, con el margen de
/// [AppConfig.photoClockTolerance] a cada lado.
class PhotoWindow {
  const PhotoWindow(this.from, this.to);

  /// Entrada: lo primero entre la llegada por GPS y el botón "Entrar".
  /// Salida: la del GPS; si no la hubo, la hora en que terminó la visita; si
  /// sigue abierta, [now].
  factory PhotoWindow.of(Visit visit, {DateTime? now}) {
    final arrived = visit.arrivedAt;
    final from = arrived != null && arrived.isBefore(visit.checkInAt)
        ? arrived
        : visit.checkInAt;
    return PhotoWindow(
      from,
      visit.leftAt ?? visit.checkOutAt ?? now ?? DateTime.now(),
    );
  }

  final DateTime from;
  final DateTime to;

  bool contains(DateTime t) =>
      !t.isBefore(from.subtract(AppConfig.photoClockTolerance)) &&
      !t.isAfter(to.add(AppConfig.photoClockTolerance));
}

/// Dónde estaba el vendedor a la hora [t] según su ruta ([points] en orden de
/// hora), o null si no se puede saber.
///
/// La ruta del celular solo guarda puntos con movimiento: si antes y después
/// de [t] estaba en el mismo sitio, es que no se movió, aunque haya pasado
/// más de [AppConfig.photoRouteMaxGap].
GeoFix? positionAt(List<TrackPoint> points, DateTime t) {
  TrackPoint? before, after;
  for (final p in points) {
    if (p.position == null || p.noFix) continue;
    if ((p.accuracyMeters ?? double.infinity) > AppConfig.maxAccuracyMeters) {
      continue;
    }
    if (p.time.isAfter(t)) {
      after = p;
      break;
    }
    before = p;
  }
  GeoFix fix(TrackPoint p) => GeoFix(
    position: p.position!,
    accuracyMeters: p.accuracyMeters!,
    time: p.time,
    isMocked: p.isMocked,
  );
  final b = before, a = after;
  if (b != null &&
      a != null &&
      distanceMeters(b.position!, a.position!) <= AppConfig.exitRadiusMeters) {
    return fix(b);
  }
  final gapB = b == null ? null : t.difference(b.time);
  final gapA = a?.time.difference(t);
  final useAfter = gapA != null && (gapB == null || gapA < gapB);
  final gap = useAfter ? gapA : gapB;
  if (gap == null || gap > AppConfig.photoRouteMaxGap) return null;
  return fix(useAfter ? a! : b!);
}
