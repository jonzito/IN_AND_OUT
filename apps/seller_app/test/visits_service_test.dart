import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/visits/queue_visits_service.dart';

import 'fakes.dart';

const _shop = LatLng(-2.170998, -79.922359);

void main() {
  late MemoryVisitStore store;
  late MemoryDocQueue queue;
  late DateTime now;
  late QueueVisitsService visits;
  final place = Place.create(
    sellerId: 'v1',
    name: 'Tienda Uno',
    ruc: '0912345678001',
    fix: GeoFix(position: _shop, accuracyMeters: 5, time: DateTime(2026)),
  );
  GeoFix here() => GeoFix(position: _shop, accuracyMeters: 6, time: now);
  CapturedPhoto shot(int b) => CapturedPhoto(
    jpeg: Uint8List.fromList([b, b, b]),
    capturedAt: now,
    width: 1,
    height: 1,
  );

  setUp(() {
    store = MemoryVisitStore();
    queue = MemoryDocQueue();
    now = DateTime(2026, 12, 15, 10);
    visits = QueueVisitsService(
      sellerId: 'v1',
      store: store,
      queue: queue,
      clock: () => now,
    );
  });

  test('entrada, fotos y cierre quedan en la cola en orden', () async {
    await visits.checkIn(place: place, shiftId: 's1', fix: here());
    expect(queue.docs.single.collection, Collections.visits);
    expect(queue.docs.single.data['status'], 'open');

    now = now.add(const Duration(minutes: 1));
    await visits.addPhoto(PhotoKind.before, shot(1), here());
    now = now.add(const Duration(minutes: 15));
    await visits.addPhoto(PhotoKind.after, shot(2), here());
    now = now.add(const Duration(minutes: 2));
    final audit = await visits.finish(comment: ' todo bien ');

    expect(audit.isClean, isTrue, reason: '${audit.visitFlags}');
    final ids = [for (final d in queue.docs) d.id];
    final visitId = ids.first;
    expect(ids, [
      visitId,
      '${visitId}_before_1',
      '${visitId}_after_1',
      visitId,
    ]);
    final photo = queue.docs[1].data;
    expect(base64Decode(photo['jpg']! as String), [1, 1, 1]);
    expect(photo['flags'], isEmpty);
    expect(photo['sellerId'], 'v1');
    final closed = queue.docs.last.data;
    expect(closed['status'], 'closed');
    expect(closed['comment'], 'todo bien');
    expect(closed['photos'], {'before': 1, 'after': 1});
    expect(await visits.current(), isNull);
  });

  test('visita relámpago queda marcada', () async {
    await visits.checkIn(place: place, shiftId: 's1', fix: here());
    await visits.addPhoto(PhotoKind.before, shot(1), here());
    await visits.addPhoto(PhotoKind.after, shot(2), here());
    now = now.add(const Duration(seconds: 30));
    final audit = await visits.finish();
    expect(
      audit.visitFlags,
      containsAll([VisitFlag.tooShort, VisitFlag.photosTooClose]),
    );
    expect(queue.docs.last.data['flagCount'], greaterThanOrEqualTo(2));
  });

  test('una sola visita a la vez y tope de fotos', () async {
    await visits.checkIn(place: place, shiftId: 's1', fix: here());
    await expectLater(
      visits.checkIn(place: place, shiftId: 's1', fix: here()),
      throwsStateError,
    );
    for (var i = 0; i < AppConfig.photosMaxPerKind; i++) {
      await visits.addPhoto(PhotoKind.before, shot(i), here());
    }
    await expectLater(
      visits.addPhoto(PhotoKind.before, shot(9), here()),
      throwsStateError,
    );
  });

  test('borrar una foto antes de terminar', () async {
    await visits.checkIn(place: place, shiftId: 's1', fix: here());
    final p = await visits.addPhoto(PhotoKind.before, shot(1), here());
    await visits.removePhoto(p);
    expect((await visits.current())!.photos, isEmpty);
  });

  test('visita de una jornada que ya terminó se cierra sola', () async {
    await visits.checkIn(place: place, shiftId: 's1', fix: here());
    await visits.closeIfShiftChanged('s1');
    expect(await visits.current(), isNotNull);
    await visits.closeIfShiftChanged(null);
    expect(await visits.current(), isNull);
    expect(queue.docs.last.data['endReason'], 'abandoned');
    expect(
      queue.docs.last.data['flags'],
      contains(VisitFlag.notClosedBySeller.name),
    );
  });
}
