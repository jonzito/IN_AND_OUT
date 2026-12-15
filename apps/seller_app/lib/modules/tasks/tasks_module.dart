import 'package:inout_core/inout_core.dart';

/// Contrato de actividades precargadas (Paso 8).
///
/// Las actividades se descargan con señal y se guardan en el celular, así
/// la visita y el aviso al salir del local funcionan sin internet.
abstract interface class TasksRepository {
  /// Pide a Firestore las actividades pendientes del vendedor (las suyas y
  /// las de todos) y las guarda en el celular. Devuelve cuántas hay.
  /// Lanza un error si no hay señal (se sigue con la copia guardada).
  Future<int> download();

  /// Copia guardada en el celular (sin las que ya se hicieron aquí).
  Future<List<VisitTask>> cached();

  /// Marca hecha una actividad de una sola vez: deja de mostrarse en este
  /// celular y el cambio se envía con la cola.
  Future<void> markDone(
    VisitTask task, {
    required String visitId,
    required DateTime at,
  });
}
