import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/sync/sync_module.dart';

/// Cola en memoria (la real usa SQLite en el celular).
class MemoryStore implements OutboxStore {
  final rows = <OutboxRow>[];
  final rejected = <int>{};
  var _next = 1;

  @override
  Future<void> insert({
    required OutboxKind kind,
    required String group,
    required String payload,
  }) async => rows.add(
    OutboxRow(id: _next++, kind: kind, group: group, payload: payload),
  );

  @override
  Future<List<OutboxRow>> unassignedPoints() async => [
    for (final r in rows)
      if (r.kind == OutboxKind.point &&
          r.batchId == null &&
          !rejected.contains(r.id))
        r,
  ];

  @override
  Future<void> assignBatches(Map<String, List<int>> batches) async {
    for (final MapEntry(key: b, value: ids) in batches.entries) {
      for (var i = 0; i < rows.length; i++) {
        final r = rows[i];
        if (ids.contains(r.id)) {
          rows[i] = OutboxRow(
            id: r.id,
            kind: r.kind,
            group: r.group,
            payload: r.payload,
            batchId: b,
          );
        }
      }
    }
  }

  @override
  Future<List<OutboxRow>> readyRows() async => [
    for (final r in rows)
      if ((r.kind == OutboxKind.doc || r.batchId != null) &&
          !rejected.contains(r.id))
        r,
  ];

  @override
  Future<void> delete(List<int> ids) async =>
      rows.removeWhere((r) => ids.contains(r.id));

  @override
  Future<void> markRejected(List<int> ids) async => rejected.addAll(ids);

  @override
  Future<int> count() async =>
      rows.where((r) => !rejected.contains(r.id)).length;
}

class FakeSender implements OutboxSender {
  bool online = true;
  String? rejectDocId;
  final received = <PlannedWrite>[];

  @override
  Future<bool> isReachable() async => online;

  @override
  Future<void> commit(List<PlannedWrite> writes) async {
    if (writes.any((w) => w.docId == rejectDocId)) {
      throw const SyncRejected('permission-denied');
    }
    received.addAll(writes);
  }
}

TrackPoint _p(int minute) => TrackPoint(
  time: DateTime.utc(2026, 12, 15, 9, minute),
  lat: -2.17,
  lng: -79.92,
  accuracyMeters: 5,
);

void main() {
  late MemoryStore store;
  late FakeSender sender;
  late OutboxSync sync;

  setUp(() {
    store = MemoryStore();
    sender = FakeSender();
    sync = OutboxSync(store: store, sender: sender, sellerId: 'v1');
  });

  test('sin señal no borra nada; al volver la señal envía todo', () async {
    await sync.enqueueDoc(
      collection: Collections.shifts,
      docId: 's1',
      data: {'sellerId': 'v1', 'status': 'active'},
    );
    for (var m = 0; m < 3; m++) {
      await sync.enqueuePoint('s1', _p(m));
    }
    sender.online = false;
    await expectLater(sync.flush(), throwsA(isA<SyncFailure>()));
    expect(await sync.pendingCount(), 4);

    // Llegan más puntos mientras no hay señal: van en otro paquete.
    await sync.enqueuePoint('s1', _p(3));
    sender.online = true;
    expect(await sync.flush(), 5);
    expect(await sync.pendingCount(), 0);
    expect(sender.received.first.collection, Collections.shifts);
    final batches = sender.received
        .where((w) => w.collection == Collections.trackBatches)
        .toList();
    expect(batches.map((b) => b.data['count']), [3, 1]);
    // Paso 10b: al final, la ficha con la última posición (la del min 3).
    final last = sender.received.last;
    expect(last.collection, Collections.lastPositions);
    expect(last.docId, 'v1');
    expect(last.data['at'], '2026-12-15T09:03:00.000Z');
    expect(last.data['shiftId'], 's1');
  });

  test('ficha de última posición: con solo pulsos no borra la posición', () {
    final w = lastPositionWrite([
      PlannedWrite(
        collection: Collections.trackBatches,
        docId: 'b1',
        data: TrackBatch(
          sellerId: 'v1',
          shiftId: 's1',
          points: [
            TrackPoint.pulse(DateTime.utc(2026, 12, 15, 10), battery: 40),
          ],
        ).toMap(),
        merge: false,
        rowIds: const [1],
      ),
    ], sellerId: 'v1')!;
    expect(w.merge, isTrue);
    expect(w.data['signalAt'], '2026-12-15T10:00:00.000Z');
    expect(w.data['battery'], 40);
    expect(w.data.containsKey('lat'), isFalse);
    expect(lastPositionWrite(const [], sellerId: 'v1'), isNull);
  });

  test('un dato rechazado no frena a los demás', () async {
    await sync.enqueueDoc(collection: 'shifts', docId: 'malo', data: {});
    await sync.enqueueDoc(collection: 'shifts', docId: 'bueno', data: {});
    sender.rejectDocId = 'malo';
    expect(await sync.flush(), 1);
    expect(sender.received.single.docId, 'bueno');
    expect(await sync.pendingCount(), 0);
    expect(store.rejected, isNotEmpty);
  });
}
