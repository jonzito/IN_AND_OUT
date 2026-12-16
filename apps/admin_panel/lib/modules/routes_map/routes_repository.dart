import 'package:inout_core/inout_core.dart';

/// Paso 10: puntos GPS que envió un vendedor (colección `trackBatches`).
abstract interface class RoutesRepository {
  /// Puntos de los paquetes que empezaron en el día [day] (hora local),
  /// en cualquier orden. Una sola lectura (se vuelve a pedir con el botón
  /// "Actualizar").
  Future<List<TrackPoint>> dayPoints(String sellerId, DateTime day);
}
