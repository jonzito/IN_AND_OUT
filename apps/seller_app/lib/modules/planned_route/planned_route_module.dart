import 'package:inout_core/inout_core.dart';

/// Paso 10: ruta del día que armó el administrador en el panel.
///
/// Contrato intercambiable: hoy la lee de Firestore; mañana puede venir
/// del servidor de la empresa sin tocar las pantallas.
abstract interface class PlannedRouteSource {
  /// Ruta de hoy (null si el administrador no armó ninguna). Con señal la
  /// pide al servidor; sin señal usa la última copia guardada.
  Future<PlannedRoute?> today();

  /// Locales de la ruta de hoy en los que ya entró (en este celular).
  Future<Set<String>> visitedToday();

  /// Anota que entró al local [placeId] hoy.
  Future<void> markVisited(String placeId);
}

/// Local de la ruta como [Place] para poder "Entrar" (solo se usan id,
/// nombre y ubicación).
Place placeFromStop(PlannedStop s, DateTime day) => Place(
  id: s.placeId,
  name: s.name,
  ruc: '',
  position: s.position,
  createdBy: '',
  createdAt: day,
);
