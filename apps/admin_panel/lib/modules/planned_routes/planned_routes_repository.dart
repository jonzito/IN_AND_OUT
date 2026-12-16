import 'package:inout_core/inout_core.dart';

/// Paso 10: rutas planificadas (colección `plannedRoutes`, una por
/// vendedor y día).
abstract interface class PlannedRoutesRepository {
  /// Ruta de un vendedor en un día (null si no tiene). Se actualiza sola.
  Stream<PlannedRoute?> watch(String sellerId, DateTime day);

  /// Rutas de todos los vendedores en los días entre [from] y [to]
  /// (incluidos). Una sola lectura.
  Future<List<PlannedRoute>> range(DateTime from, DateTime to);

  /// Guarda (crea o reemplaza) la ruta.
  Future<void> save(PlannedRoute route, {required String adminId});

  Future<void> delete(String sellerId, DateTime day);
}
