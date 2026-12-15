import 'track_point.dart';

/// Paquete de puntos de ruta (colección `trackBatches`). Se arma en el
/// celular y se envía junto con el resto cada [syncInterval] (ver AppConfig).
///
/// El id es `<jornada>_<milisegundos del primer punto>` y los puntos de un
/// paquete no cambian una vez armado: si un envío se repite (por ejemplo, se
/// cortó la señal a la mitad), se escribe lo mismo sobre el mismo documento
/// en vez de duplicarlo.
class TrackBatch {
  TrackBatch({
    required this.sellerId,
    required this.shiftId,
    required this.points,
  }) : assert(points.isNotEmpty);

  final String sellerId;
  final String shiftId;
  final List<TrackPoint> points;

  String get id => batchIdFor(shiftId, points.first.time);

  static String batchIdFor(String shiftId, DateTime firstPointTime) =>
      '${shiftId}_${firstPointTime.millisecondsSinceEpoch}';

  Map<String, Object?> toMap() => {
    'sellerId': sellerId,
    'shiftId': shiftId,
    'from': points.first.time.toUtc().toIso8601String(),
    'to': points.last.time.toUtc().toIso8601String(),
    'count': points.length,
    'points': [for (final p in points) p.toMap()],
  };
}
