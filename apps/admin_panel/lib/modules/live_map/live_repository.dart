import 'package:inout_core/inout_core.dart';

/// Paso 10b: última posición de cada vendedor ("Ahora").
abstract interface class LiveRepository {
  /// Última posición conocida de cada vendedor en las últimas [window]
  /// horas y quién tiene la jornada abierta. Se actualiza sola cuando llega
  /// un paquete nuevo (cada 5 min por vendedor).
  Stream<LiveSnapshot> watch({Duration window = const Duration(hours: 3)});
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

/// Junta los paquetes recibidos en la última posición de cada vendedor.
Map<String, LivePosition> latestPositions(
  Iterable<(String sellerId, List<TrackPoint> points)> batches,
) {
  final best = <String, TrackPoint>{};
  final signal = <String, TrackPoint>{};
  for (final (seller, points) in batches) {
    for (final p in points) {
      final s = signal[seller];
      if (s == null || p.time.isAfter(s.time)) signal[seller] = p;
      if (p.position == null || p.isMocked) continue;
      final b = best[seller];
      if (b == null || p.time.isAfter(b.time)) best[seller] = p;
    }
  }
  return {
    for (final e in best.entries)
      e.key: LivePosition(
        sellerId: e.key,
        point: e.value,
        lastSignal: signal[e.key],
      ),
  };
}
