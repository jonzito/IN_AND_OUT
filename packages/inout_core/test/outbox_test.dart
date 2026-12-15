import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

OutboxRow point(int id, int minute, {String shift = 's1', String? batch}) =>
    OutboxRow(
      id: id,
      kind: OutboxKind.point,
      group: shift,
      batchId: batch,
      payload: OutboxRow.pointPayload(
        TrackPoint(
          time: DateTime.utc(2026, 12, 15, 9, minute),
          lat: -2.17,
          lng: -79.92,
          accuracyMeters: 5,
          battery: 80,
        ),
      ),
    );

OutboxRow doc(int id, String docId, Map<String, Object?> data) => OutboxRow(
  id: id,
  kind: OutboxKind.doc,
  group: 's1',
  payload: OutboxRow.docPayload(
    collection: Collections.shifts,
    docId: docId,
    data: data,
  ),
);

void main() {
  test('asigna paquetes por jornada respetando el tope de puntos', () {
    final rows = [for (var i = 1; i <= 5; i++) point(i, i)];
    final batches = assignPointBatches(rows, maxPoints: 2);
    expect(batches.length, 3);
    expect(batches.values.first, [1, 2]);
    expect(batches.values.last, [5]);
    // el id depende del primer punto: siempre el mismo para el mismo paquete
    expect(
      batches.keys.first,
      's1_${DateTime.utc(2026, 12, 15, 9, 1).millisecondsSinceEpoch}',
    );
  });

  test('no reasigna puntos que ya tienen paquete', () {
    final batches = assignPointBatches([point(1, 1, batch: 'b')]);
    expect(batches, isEmpty);
  });

  test('arma escrituras en el orden en que se generaron', () {
    final writes = planWrites([
      doc(9, 'visita1', {'status': 'ended'}),
      point(2, 2, batch: 'b1'),
      doc(1, 's1', {'status': 'active'}),
      point(3, 3, batch: 'b1'),
      point(4, 4), // sin paquete aún: no se envía
    ], sellerId: 'v1');
    expect(writes.length, 3);
    expect(writes[0].data['status'], 'active');
    expect(writes[1].collection, Collections.trackBatches);
    expect(writes[1].docId, 'b1');
    expect(writes[1].data['count'], 2);
    expect(writes[1].data['sellerId'], 'v1');
    expect(writes[1].rowIds, [2, 3]);
    final pts = writes[1].data['points'] as List;
    expect((pts.first as Map)['acc'], 5);
    expect((pts.first as Map)['bat'], 80);
    expect(writes[2].data['status'], 'ended');
  });

  test('junta inicio y cierre del mismo documento en una escritura', () {
    final writes = planWrites([
      doc(1, 's1', {'status': 'active', 'startedAt': 'a'}),
      point(2, 2, batch: 'b1'),
      doc(3, 's1', {'status': 'ended', 'endedAt': 'b'}),
    ], sellerId: 'v1');
    expect(writes.length, 2);
    expect(writes[0].data, {
      'status': 'ended',
      'startedAt': 'a',
      'endedAt': 'b',
    });
    expect(writes[0].rowIds, [1, 3]);
  });

  test('reparte en tandas por cantidad', () {
    final writes = planWrites([
      for (var i = 1; i <= 5; i++) doc(i, 'd$i', {'n': i}),
    ], sellerId: 'v1');
    final chunks = chunkWrites(writes, maxWrites: 2);
    expect(chunks.map((c) => c.length), [2, 2, 1]);
  });
}
