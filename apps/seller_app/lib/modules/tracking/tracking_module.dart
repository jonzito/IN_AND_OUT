import 'package:inout_core/inout_core.dart';

/// Contrato del módulo de rastreo. Entrega puntos que el módulo sync guarda.
abstract interface class TrackingService {
  Stream<TrackPoint> get points;

  Future<void> start();

  Future<void> stop();
}
