import 'dart:convert';

import 'collections.dart';
import 'config.dart';
import 'models/track_batch.dart';
import 'models/track_point.dart';

/// Cola única del celular (decisión de Jon): TODO lo que se genera sin
/// internet (puntos de ruta, jornada, visitas, formularios, pedidos, fotos)
/// se guarda aquí y se envía junto cada [AppConfig.syncInterval].
///
/// Este archivo solo tiene la lógica pura (qué se envía y cómo se agrupa).
/// Dónde se guarda (SQLite) y a dónde se envía (Firestore) vive en el módulo
/// `sync` de la app, así se puede cambiar el servidor sin tocar esta lógica.

/// Tipo de dato en la cola.
enum OutboxKind {
  /// Un punto de ruta. Se agrupan en paquetes (`trackBatches`).
  point,

  /// Un documento suelto (jornada, visita, formulario, pedido, foto...).
  /// Cada uno va en su propio registro.
  doc;

  static OutboxKind fromId(String id) => values.byName(id);
}

/// Una fila de la cola tal como está guardada en el celular.
class OutboxRow {
  const OutboxRow({
    required this.id,
    required this.kind,
    required this.group,
    required this.payload,
    this.batchId,
  });

  /// Número correlativo: marca el orden en que se generó.
  final int id;
  final OutboxKind kind;

  /// Para puntos: la jornada a la que pertenecen.
  final String group;

  /// JSON con el contenido (ver [OutboxRow.point] y [OutboxRow.doc]).
  final String payload;

  /// Para puntos: paquete al que ya fueron asignados (no cambia después).
  final String? batchId;

  /// Contenido de un punto de ruta, listo para guardar en la cola.
  static String pointPayload(TrackPoint p) => jsonEncode(p.toMap());

  /// Contenido de un documento suelto, listo para guardar en la cola.
  /// [merge] = true: solo cambia los campos enviados (para actualizar).
  static String docPayload({
    required String collection,
    required String docId,
    required Map<String, Object?> data,
    bool merge = true,
  }) =>
      jsonEncode({'c': collection, 'id': docId, 'merge': merge, 'data': data});
}

/// Una escritura a hacer en el servidor.
class PlannedWrite {
  const PlannedWrite({
    required this.collection,
    required this.docId,
    required this.data,
    required this.merge,
    required this.rowIds,
  });

  final String collection;
  final String docId;
  final Map<String, Object?> data;
  final bool merge;

  /// Filas de la cola que se pueden borrar cuando el servidor confirme.
  final List<int> rowIds;

  /// Tamaño aproximado en bytes (para no pasar el límite por envío).
  int get approxBytes => jsonEncode(data).length + docId.length + 64;
}

/// Paso 1 del envío: asigna un paquete a los puntos que aún no tienen.
/// Devuelve `{idDelPaquete: [filas]}`. Una vez asignado, un paquete no
/// cambia: así un reenvío escribe exactamente lo mismo.
Map<String, List<int>> assignPointBatches(
  Iterable<OutboxRow> unassignedPoints, {
  int maxPoints = AppConfig.maxPointsPerBatch,
}) {
  final byShift = <String, List<OutboxRow>>{};
  for (final r in unassignedPoints) {
    if (r.kind != OutboxKind.point || r.batchId != null) continue;
    byShift.putIfAbsent(r.group, () => []).add(r);
  }
  final result = <String, List<int>>{};
  for (final MapEntry(key: shiftId, value: rows) in byShift.entries) {
    rows.sort((a, b) => a.id.compareTo(b.id));
    for (var i = 0; i < rows.length; i += maxPoints) {
      final chunk = rows.sublist(
        i,
        (i + maxPoints) > rows.length ? rows.length : i + maxPoints,
      );
      final first = _pointOf(chunk.first);
      result[TrackBatch.batchIdFor(shiftId, first.time)] = [
        for (final r in chunk) r.id,
      ];
    }
  }
  return result;
}

/// Paso 2 del envío: convierte las filas (ya con paquete asignado) en
/// escrituras, en el orden en que se generaron. Así el inicio de jornada
/// llega antes que sus puntos y el cierre al final.
List<PlannedWrite> planWrites(
  Iterable<OutboxRow> rows, {
  required String sellerId,
}) {
  final sorted = [...rows]..sort((a, b) => a.id.compareTo(b.id));
  final batches = <String, List<OutboxRow>>{};
  final order = <(int, Object)>[]; // (primera fila, doc o id de paquete)
  for (final r in sorted) {
    switch (r.kind) {
      case OutboxKind.doc:
        order.add((r.id, r));
      case OutboxKind.point:
        final b = r.batchId;
        if (b == null) continue; // aún sin paquete: va en el próximo envío
        if (!batches.containsKey(b)) order.add((r.id, b));
        batches.putIfAbsent(b, () => []).add(r);
    }
  }
  final writes = <PlannedWrite>[];
  final byDoc = <String, int>{}; // "colección/id" -> posición en writes
  for (final (_, item) in order) {
    if (item is! OutboxRow) {
      writes.add(_batchWrite(item as String, batches[item]!, sellerId));
      continue;
    }
    final w = _docWrite(item);
    final key = '${w.collection}/${w.docId}';
    final prev = byDoc[key];
    if (prev != null && w.merge && writes[prev].merge) {
      // Dos cambios al mismo documento (ej. inicio y cierre de jornada sin
      // señal): se juntan en una sola escritura, el último gana.
      final p = writes[prev];
      writes[prev] = PlannedWrite(
        collection: p.collection,
        docId: p.docId,
        data: {...p.data, ...w.data},
        merge: true,
        rowIds: [...p.rowIds, ...w.rowIds],
      );
    } else {
      byDoc[key] = writes.length;
      writes.add(w);
    }
  }
  return writes;
}

/// Paso 3 del envío: reparte las escrituras en tandas que el servidor
/// acepta de una vez (máximo de operaciones y de bytes por tanda).
List<List<PlannedWrite>> chunkWrites(
  List<PlannedWrite> writes, {
  int maxWrites = AppConfig.maxWritesPerCommit,
  int maxBytes = AppConfig.maxBytesPerCommit,
}) {
  final chunks = <List<PlannedWrite>>[];
  var current = <PlannedWrite>[];
  var bytes = 0;
  for (final w in writes) {
    final size = w.approxBytes;
    if (current.isNotEmpty &&
        (current.length >= maxWrites || bytes + size > maxBytes)) {
      chunks.add(current);
      current = [];
      bytes = 0;
    }
    current.add(w);
    bytes += size;
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}

TrackPoint _pointOf(OutboxRow r) =>
    TrackPoint.fromMap((jsonDecode(r.payload) as Map).cast<String, Object?>());

PlannedWrite _docWrite(OutboxRow r) {
  final m = (jsonDecode(r.payload) as Map).cast<String, Object?>();
  return PlannedWrite(
    collection: m['c'] as String,
    docId: m['id'] as String,
    data: (m['data'] as Map).cast<String, Object?>(),
    merge: m['merge'] as bool? ?? true,
    rowIds: [r.id],
  );
}

PlannedWrite _batchWrite(String batchId, List<OutboxRow> rows, String seller) {
  final batch = TrackBatch(
    sellerId: seller,
    shiftId: rows.first.group,
    points: [for (final r in rows) _pointOf(r)],
  );
  return PlannedWrite(
    collection: Collections.trackBatches,
    docId: batchId,
    data: batch.toMap(),
    merge: false,
    rowIds: [for (final r in rows) r.id],
  );
}

/// Paso 10b: ficha "última posición" del vendedor a partir de los paquetes
/// de ruta que se acaban de enviar (null si no hubo paquetes).
///
/// Se sobrescribe en cada envío (1 escritura cada 5 min): así el mapa
/// "Ahora" del panel lee 1 documento por vendedor en vez de todos los
/// paquetes. Si en el envío solo hubo pulsos o lecturas sin GPS, se
/// actualiza la hora de la última señal y la batería, y la posición queda
/// la anterior (merge).
PlannedWrite? lastPositionWrite(
  Iterable<PlannedWrite> sent, {
  required String sellerId,
}) {
  TrackPoint? best;
  TrackPoint? signal;
  String? shiftId;
  for (final w in sent) {
    if (w.collection != Collections.trackBatches) continue;
    final points = w.data['points'] as List? ?? const [];
    for (final raw in points) {
      final p = TrackPoint.fromMap((raw as Map).cast<String, Object?>());
      if (signal == null || p.time.isAfter(signal.time)) {
        signal = p;
        shiftId = w.data['shiftId'] as String?;
      }
      if (p.position == null || p.isMocked) continue;
      if (best == null || p.time.isAfter(best.time)) best = p;
    }
  }
  if (signal == null) return null;
  final battery = signal.battery ?? best?.battery;
  return PlannedWrite(
    collection: Collections.lastPositions,
    docId: sellerId,
    data: {
      'sellerId': sellerId,
      'shiftId': ?shiftId,
      'signalAt': signal.time.toUtc().toIso8601String(),
      'battery': ?battery,
      if (best != null) ...{
        'lat': best.lat,
        'lng': best.lng,
        'acc': ?best.accuracyMeters,
        'at': best.time.toUtc().toIso8601String(),
      },
    },
    merge: true,
    rowIds: const [],
  );
}
