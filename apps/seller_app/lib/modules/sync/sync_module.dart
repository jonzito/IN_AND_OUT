import 'dart:convert';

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

/// Paso 7: buzón de entrada a la cola para las PANTALLAS.
///
/// La cola SQLite la maneja un solo dueño a la vez (el servicio "Jornada
/// activa" o, si no corre, la pantalla). Para que las pantallas (locales,
/// visitas, fotos) no escriban a la vez que el servicio, dejan cada dato
/// en este buzón (un archivo por dato) y el dueño de la cola lo pasa a la
/// cola en el siguiente envío. Nada se pierde si se cierra la app.
abstract interface class DocQueue {
  Future<void> put({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  });
}

/// Lado del dueño de la cola: lee y vacía el buzón.
abstract interface class OutboxInbox {
  /// Datos en el buzón, en el orden en que se dejaron.
  Future<List<InboxItem>> pending();

  /// Quita un dato del buzón (ya está en la cola).
  Future<void> remove(InboxItem item);

  Future<int> count();
}

class InboxItem {
  const InboxItem({required this.key, required this.payload});

  /// Identifica el dato dentro del buzón (nombre del archivo).
  final String key;

  /// Igual que [OutboxRow.docPayload].
  final String payload;

  /// Colección del dato (para agruparlo en la cola).
  String get collection =>
      ((jsonDecode(payload) as Map)['c'] as String?) ?? 'docs';
}

/// Junta la cola local con el servidor. No sabe nada de SQLite ni Firestore.
class OutboxSync implements SyncQueue {
  OutboxSync({
    required this.store,
    required this.sender,
    required this.sellerId,
    this.inbox,
  });

  final OutboxStore store;
  final OutboxSender sender;
  final String sellerId;

  /// Paso 7: lo que dejaron las pantallas (ver [DocQueue]).
  final OutboxInbox? inbox;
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
  Future<int> pendingCount() async =>
      await store.count() + (await inbox?.count() ?? 0);

  /// Pasa a la cola lo que las pantallas dejaron en el buzón. Si la app se
  /// cierra a la mitad, un dato puede quedar en ambos lados: se envía dos
  /// veces el mismo documento (mismo id), sin duplicar nada.
  Future<void> _drainInbox() async {
    final box = inbox;
    if (box == null) return;
    for (final item in await box.pending()) {
      await store.insert(
        kind: OutboxKind.doc,
        group: item.collection,
        payload: item.payload,
      );
      await box.remove(item);
    }
  }

  @override
  Future<int> flush() async {
    if (_flushing) return 0; // ya hay un envío en curso
    _flushing = true;
    try {
      await _drainInbox();
      await store.assignBatches(
        assignPointBatches(await store.unassignedPoints()),
      );
      final writes = planWrites(await store.readyRows(), sellerId: sellerId);
      if (writes.isEmpty) return 0;
      if (!await sender.isReachable()) {
        throw const SyncFailure('Sin conexión con el servidor');
      }
      var sent = 0;
      final ok = <PlannedWrite>[];
      for (final chunk in chunkWrites(writes)) {
        try {
          await sender.commit(chunk);
          sent += await _done(chunk);
          ok.addAll(chunk);
        } on SyncRejected {
          // Un dato malo no debe frenar a los demás: se envían uno por uno
          // y se aparta solo el que el servidor rechace.
          for (final w in chunk) {
            try {
              await sender.commit([w]);
              sent += await _done([w]);
              ok.add(w);
            } on SyncRejected {
              await store.markRejected(w.rowIds);
            }
          }
        }
      }
      await _sendLastPosition(ok);
      return sent;
    } finally {
      _flushing = false;
    }
  }

  /// Paso 10b: actualiza la ficha "última posición" (para el mapa "Ahora"
  /// del panel). Si falla no pasa nada: los paquetes ya llegaron y la
  /// ficha se corrige en el siguiente envío.
  Future<void> _sendLastPosition(List<PlannedWrite> sent) async {
    final w = lastPositionWrite(sent, sellerId: sellerId);
    if (w == null) return;
    try {
      await sender.commit([w]);
    } catch (_) {}
  }

  Future<int> _done(List<PlannedWrite> writes) async {
    final ids = [for (final w in writes) ...w.rowIds];
    await store.delete(ids);
    return ids.length;
  }
}
