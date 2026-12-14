import 'package:inout_core/inout_core.dart';

/// La regla de llegada/salida ya está en inout_core (VisitDetector).
/// Este módulo la conecta con el GPS y las notificaciones.
abstract interface class VisitsService {
  Stream<VisitEvent> get events;
}
