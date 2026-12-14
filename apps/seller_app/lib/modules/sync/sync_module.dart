import 'package:inout_core/inout_core.dart';

/// Contrato de la cola sin internet.
abstract interface class SyncQueue {
  Future<void> enqueuePoint(TrackPoint point);

  /// Cantidad de datos aún sin enviar (se muestra al cerrar la jornada).
  Future<int> pendingCount();

  /// Envía lo pendiente. Devuelve cuántos datos confirmó el servidor.
  Future<int> flush();
}
