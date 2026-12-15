import 'package:inout_core/inout_core.dart';

/// Contrato de la cola única sin internet (decisión de Jon): todo lo que se
/// genera en el celular pasa por aquí y se envía junto cada
/// [AppConfig.syncInterval]. Solo se borra un dato cuando el servidor
/// confirma que lo recibió.
abstract interface class SyncQueue {
  /// Guarda un punto de ruta de la jornada [shiftId].
  Future<void> enqueuePoint(String shiftId, TrackPoint point);

  /// Guarda un documento suelto (jornada, visita, formulario, pedido, foto).
  /// Cada uno se envía como su propio registro.
  Future<void> enqueueDoc({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  });

  /// Cantidad de datos aún sin enviar (se muestra al cerrar la jornada).
  Future<int> pendingCount();

  /// Envía lo pendiente. Devuelve cuántos datos confirmó el servidor.
  /// Lanza [SyncFailure] si no hay conexión o el servidor rechaza.
  Future<int> flush();
}

class SyncFailure implements Exception {
  const SyncFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// El servidor recibió el envío pero lo rechazó (reglas, datos inválidos).
/// Reintentarlo igual no sirve.
class SyncRejected extends SyncFailure {
  const SyncRejected(super.message);
}

/// Dónde se guarda la cola en el celular (SQLite en la app real).
abstract interface class OutboxStore {
  Future<void> insert({
    required OutboxKind kind,
    required String group,
    required String payload,
  });

  /// Puntos que aún no tienen paquete asignado.
  Future<List<OutboxRow>> unassignedPoints();

  /// Marca a qué paquete pertenece cada fila (no cambia después).
  Future<void> assignBatches(Map<String, List<int>> batches);

  /// Todo lo listo para enviar (documentos y puntos con paquete).
  Future<List<OutboxRow>> readyRows();

  Future<void> delete(List<int> ids);

  /// Aparta filas que el servidor rechazó, para que no bloqueen al resto.
  /// No se borran: quedan como evidencia para revisar.
  Future<void> markRejected(List<int> ids);

  /// Filas pendientes de enviar (sin contar las rechazadas).
  Future<int> count();
}

/// A dónde se envía (Firestore hoy; el servidor propio mañana).
abstract interface class OutboxSender {
  /// Prueba rápida de conexión con el servidor antes de enviar.
  Future<bool> isReachable();

  /// Escribe todas las [writes] de una vez (todo o nada).
  Future<void> commit(List<PlannedWrite> writes);
}

/// Junta la cola local con el servidor. No sabe nada de SQLite ni Firestore.
class OutboxSync implements SyncQueue {
  OutboxSync({
    required this.store,
    required this.sender,
    required this.sellerId,
  });

  final OutboxStore store;
  final OutboxSender sender;
  final String sellerId;
  bool _flushing = false;

  @override
  Future<void> enqueuePoint(String shiftId, TrackPoint point) => store.insert(
    kind: OutboxKind.point,
    group: shiftId,
    payload: OutboxRow.pointPayload(point),
  );

  @override
  Future<void> enqueueDoc({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  }) => store.insert(
    kind: OutboxKind.doc,
    group: collection,
    payload: OutboxRow.docPayload(
      collection: collection,
      docId: docId,
      data: data,
      merge: merge,
    ),
  );

  @override
  Future<int> pendingCount() => store.count();

  @override
  Future<int> flush() async {
    if (_flushing) return 0; // ya hay un envío en curso
    _flushing = true;
    try {
      await store.assignBatches(
        assignPointBatches(await store.unassignedPoints()),
      );
      final writes = planWrites(await store.readyRows(), sellerId: sellerId);
      if (writes.isEmpty) return 0;
      if (!await sender.isReachable()) {
        throw const SyncFailure('Sin conexión con el servidor');
      }
      var sent = 0;
      for (final chunk in chunkWrites(writes)) {
        try {
          await sender.commit(chunk);
          sent += await _done(chunk);
        } on SyncRejected {
          // Un dato malo no debe frenar a los demás: se envían uno por uno
          // y se aparta solo el que el servidor rechace.
          for (final w in chunk) {
            try {
              await sender.commit([w]);
              sent += await _done([w]);
            } on SyncRejected {
              await store.markRejected(w.rowIds);
            }
          }
        }
      }
      return sent;
    } finally {
      _flushing = false;
    }
  }

  Future<int> _done(List<PlannedWrite> writes) async {
    final ids = [for (final w in writes) ...w.rowIds];
    await store.delete(ids);
    return ids.length;
  }
}
