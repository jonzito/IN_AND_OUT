import 'package:inout_core/inout_core.dart';

/// Contrato del módulo de mapa (Paso 6). El servicio de jornada guarda aquí
/// cada punto con coordenadas y la pantalla del mapa los lee.
///
/// La ruta se guarda EN EL CELULAR (aparte de la cola de envío): así el
/// mapa funciona sin señal, al instante y sin gastar lecturas de Firestore.
abstract interface class RouteStore {
  /// Guarda un punto de la jornada [shiftId] (solo los que tienen
  /// coordenadas; los pulsos y "sin señal" no se dibujan).
  Future<void> add(String shiftId, TrackPoint point);

  /// Puntos de una jornada, en orden de hora.
  Future<List<TrackPoint>> points(String shiftId);

  /// Jornada más reciente que tiene puntos (o null si no hay ninguna).
  Future<String?> latestShiftId();

  /// Borra lo anterior a [time] para no llenar el celular.
  Future<void> deleteBefore(DateTime time);
}

/// Abre el almacén de la ruta (en pruebas se usa uno falso).
typedef RouteStoreOpener = Future<RouteStore> Function();
