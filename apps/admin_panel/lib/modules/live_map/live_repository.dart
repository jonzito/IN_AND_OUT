import 'package:inout_core/inout_core.dart';

/// Paso 10b: última posición de cada vendedor ("Ahora").
abstract interface class LiveRepository {
  /// Última posición de cada vendedor que dio señal en las últimas
  /// [window] horas y quién tiene la jornada abierta. Se actualiza sola
  /// cuando el celular envía (cada 5 min por vendedor).
  Stream<LiveSnapshot> watch({Duration window = const Duration(hours: 12)});
}

class LivePosition {
  const LivePosition({
    required this.sellerId,
    required this.point,
    this.lastSignal,
  });

  final String sellerId;

  /// Último punto con coordenadas.
  final TrackPoint point;

  /// Última lectura de cualquier tipo (también "quieto" o "sin señal").
  final TrackPoint? lastSignal;

  int? get battery => lastSignal?.battery ?? point.battery;
}

class LiveSnapshot {
  const LiveSnapshot({this.positions = const {}, this.activeShifts = const {}});

  /// Por vendedor.
  final Map<String, LivePosition> positions;

  /// Vendedores con jornada abierta (id -> inicio).
  final Map<String, DateTime> activeShifts;
}

/// Lee la ficha `lastPositions/<vendedor>` que el celular sobrescribe en
/// cada envío. Null si aún no tiene posición.
LivePosition? livePositionFromMap(String sellerId, Map<String, Object?> m) {
  final lat = (m['lat'] as num?)?.toDouble();
  final lng = (m['lng'] as num?)?.toDouble();
  final at = DateTime.tryParse(m['at'] as String? ?? '');
  if (lat == null || lng == null || at == null) return null;
  final battery = (m['battery'] as num?)?.toInt();
  final signalAt = DateTime.tryParse(m['signalAt'] as String? ?? '');
  return LivePosition(
    sellerId: sellerId,
    point: TrackPoint(
      time: at.toLocal(),
      lat: lat,
      lng: lng,
      accuracyMeters: (m['acc'] as num?)?.toDouble(),
    ),
    lastSignal: signalAt == null
        ? null
        : TrackPoint.pulse(signalAt.toLocal(), battery: battery),
  );
}
