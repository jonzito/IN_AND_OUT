import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/visits/auto_visit_watcher.dart';
import 'package:seller_app/modules/visits/queue_visits_service.dart';
import 'package:seller_app/modules/visits/visit_notifier.dart';

import 'fakes.dart';

const _a = LatLng(-2.170998, -79.922359);
final _t0 = DateTime.utc(2026, 12, 15, 15);

LatLng _north(LatLng base, double m) => LatLng(base.lat + m / 111195, base.lng);

Place _place(String id, String name, LatLng at) => Place(
  id: id,
  name: name,
  ruc: '0912345678001',
  position: at,
  createdBy: 'v1',
  createdAt: _t0,
);

class _Notes implements VisitNotifier {
  final arrivals = <String>[];
  final exits = <String>[];

  @override
  Future<void> arrived(String title, String body) async =>
      arrivals.add('$title | $body');

  @override
  Future<void> left(String title, String body) async =>
      exits.add('$title | $body');

  final near = <String>[];

  @override
  Future<void> nearby(String title, String body) async =>
      near.add('$title | $body');
}

void main() {
  late MemoryVisitStore store;
  late MemoryDocQueue queue;
  late FakeTasks tasks;
  late QueueVisitsService visits;
  late _Notes notes;
  late AutoVisitWatcher watcher;
  late DateTime now;
  String? saved;
  final shopA = _place('A', 'Tienda Uno', _a);
  final shopB = _place('B', 'Tienda Dos', _north(_a, 300));

  GeoFix fix(LatLng p, int minute) => GeoFix(
    position: p,
    accuracyMeters: 5,
    time: _t0.add(Duration(minutes: minute)),
  );

  Future<void> walk(LatLng p, int minute) async {
    now = _t0.add(Duration(minutes: minute));
    await watcher.onFix(fix(p, minute), 's1');
  }

  setUp(() {
    store = MemoryVisitStore();
    queue = MemoryDocQueue();
    tasks = FakeTasks([
      VisitTask.fromMap('t1', {
        'title': 'Revisar exhibición',
        'assignedTo': 'all',
        'everyVisit': true,
      }),
      VisitTask.fromMap('t2', {
        'title': 'Cobrar factura',
        'assignedTo': 'v1',
        'placeId': 'A',
      }),
    ]);
    now = _t0;
    visits = QueueVisitsService(
      sellerId: 'v1',
      store: store,
      queue: queue,
      taskRepo: tasks,
      clock: () => now,
    );
    notes = _Notes();
    saved = null;
    watcher = AutoVisitWatcher(
      visits: visits,
      places: FakePlaces()..places.addAll([shopA, shopB]),
      notifier: notes,
      tasks: tasks,
      // Estas pruebas cubren el modo opcional "abrir la visita sola".
      autoCheckIn: true,
      saveState: (json) async => saved = json,
      loadState: () async => saved,
      clock: () => now,
    );
  });

  group('Paso 8b (flujo de Jon: aviso y el vendedor elige)', () {
    late AutoVisitWatcher w;
    // C pegado a A (20 m) con su propia actividad; D sin actividades.
    final shopC = _place('C', 'Tienda Tres', _north(_a, 20));
    final shopD = _place('D', 'Tienda Gris', _north(_a, -20));

    setUp(() {
      tasks.tasks.add(
        VisitTask.fromMap('t5', {
          'title': 'Revisar precios',
          'assignedTo': 'v1',
          'placeId': 'C',
        }),
      );
      w = AutoVisitWatcher(
        visits: visits,
        places: FakePlaces()..places.addAll([shopA, shopB, shopC, shopD]),
        notifier: notes,
        tasks: tasks,
        autoCheckIn: false,
        saveState: (json) async => saved = json,
        loadState: () async => saved,
        clock: () => now,
      );
    });

    Future<void> step(LatLng p, int minute) async {
      now = _t0.add(Duration(minutes: minute));
      await w.onFix(fix(p, minute), 's1');
    }

    test(
      'un solo aviso con los locales cercanos que tienen actividades',
      () async {
        await step(_north(_a, 400), 0);
        expect(notes.near, isEmpty);
        await step(_a, 1);
        expect(notes.near.single, startsWith('Tienes 2 locales cerca'));
        expect(notes.near.single, contains('Tienda Uno (1 actividad)'));
        expect(notes.near.single, contains('Tienda Tres (1 actividad)'));
        expect(notes.near.single, isNot(contains('Tienda Gris')));
        // No abre la visita sola ni repite el aviso.
        await step(_a, 2);
        await step(_a, 3);
        expect(await visits.current(), isNull);
        expect(notes.near, hasLength(1));
        expect(notes.arrivals, isEmpty);
      },
    );

    test('local sin actividades no suena', () async {
      tasks.tasks.clear();
      await step(_a, 0);
      await step(_a, 1);
      expect(notes.near, isEmpty);
    });

    test('visita abierta a mano: anota llegada y avisa al salir', () async {
      await visits.checkIn(place: shopA, shiftId: 's1', fix: fix(_a, 0));
      await step(_a, 1);
      await step(_a, 2);
      expect((await visits.current())!.visit.arrivedAt, isNotNull);
      await step(_north(_a, 200), 10);
      await step(_north(_a, 200), 11);
      expect(notes.exits.single, contains('con pendientes'));
    });

    test('el aviso no se repite tras un reinicio del servicio', () async {
      await step(_a, 1);
      final again = AutoVisitWatcher(
        visits: visits,
        places: FakePlaces()..places.addAll([shopA, shopC]),
        notifier: notes,
        tasks: tasks,
        autoCheckIn: false,
        saveState: (json) async => saved = json,
        loadState: () async => saved,
        clock: () => now,
      );
      await again.onFix(fix(_a, 5), 's1');
      expect(notes.near, hasLength(1));
    });
  });

  test(
    'al llegar abre la visita sola con la hora de llegada y avisa',
    () async {
      await walk(_north(_a, 200), 0);
      await walk(_north(_a, 10), 1);
      expect(await visits.current(), isNull);
      await walk(_north(_a, 5), 2);

      final open = (await visits.current())!;
      expect(open.visit.placeId, 'A');
      expect(open.visit.auto, isTrue);
      expect(open.visit.checkInAt, _t0.add(const Duration(minutes: 1)));
      expect(notes.arrivals.single, contains('Llegaste a Tienda Uno'));
      expect(notes.arrivals.single, contains('2 actividades'));
      expect(queue.docs.single.data['auto'], isTrue);
      expect(queue.docs.single.data['arrivedAt'], isNotNull);
      expect(await visits.tasks(), hasLength(2));
    },
  );

  test('salir con pendientes avisa y deja la visita abierta', () async {
    await walk(_a, 0);
    await walk(_a, 1);
    await visits.setTaskDone('t1', true);
    await walk(_north(_a, 80), 10);
    await walk(_north(_a, 90), 11);

    final open = (await visits.current())!;
    expect(open.visit.leftAt, _t0.add(const Duration(minutes: 10)));
    expect(
      notes.exits.single,
      contains('Saliste de Tienda Uno con pendientes'),
    );
    expect(notes.exits.single, contains('Cobrar factura'));
    expect(notes.exits.single, contains('fotos de antes'));

    // Vuelve al local: se borra la salida.
    await walk(_a, 12);
    await walk(_a, 13);
    expect((await visits.current())!.visit.leftAt, isNull);
  });

  test('solo pasaba por ahí: se cierra sin aviso ni marcas', () async {
    await walk(_a, 0);
    await walk(_a, 1);
    await walk(_north(_a, 100), 2);
    await walk(_north(_a, 100), 3);

    expect(await visits.current(), isNull);
    expect(notes.exits, isEmpty);
    final closed = queue.docs.last.data;
    expect(closed['endReason'], 'passedBy');
    expect(closed['flags'], isEmpty);
  });

  test('llegar a otro local con una visita abierta la cierra', () async {
    await walk(_a, 0);
    await walk(_a, 1);
    await visits.addPhoto(
      PhotoKind.before,
      CapturedPhoto(
        jpeg: Uint8List.fromList([1, 2, 3]),
        capturedAt: now,
        width: 1,
        height: 1,
      ),
      fix(_a, 1),
    );
    // Las 2 primeras lecturas en B marcan la salida de A (con aviso de
    // pendientes) y las 2 siguientes la llegada a B.
    await walk(_north(_a, 300), 20);
    await walk(_north(_a, 300), 21);
    expect(notes.exits.single, contains('con pendientes'));
    await walk(_north(_a, 300), 22);
    await walk(_north(_a, 300), 23);

    final open = (await visits.current())!;
    expect(open.visit.placeId, 'B');
    final first = queue.docs.firstWhere(
      (d) => d.collection == Collections.visits && d.data['status'] == 'closed',
    );
    expect(first.data['endReason'], 'leftPlace');
    expect(first.data['tasksPending'], containsAll(['t1', 't2']));
    expect(notes.arrivals.last, contains('se cerró sola'));
  });

  test('entró a mano antes: solo anota la llegada', () async {
    await visits.checkIn(place: shopA, shiftId: 's1', fix: fix(_a, 0));
    await walk(_a, 1);
    await walk(_a, 2);
    final open = (await visits.current())!;
    expect(open.visit.auto, isFalse);
    expect(open.visit.arrivedAt, _t0.add(const Duration(minutes: 1)));
    expect(notes.arrivals, isEmpty);
  });

  test(
    'terminar la visita envía actividades hechas y cierra las únicas',
    () async {
      await walk(_a, 0);
      await walk(_a, 1);
      await visits.setTaskDone('t1', true);
      await visits.setTaskDone('t2', true);
      now = _t0.add(const Duration(minutes: 20));
      await visits.finish();

      final closed = queue.docs.last.data;
      expect(closed['tasksDone'], ['t1', 't2']);
      expect(closed['tasksPending'], isEmpty);
      expect(tasks.doneIds, ['t2']); // t1 se repite en cada visita
    },
  );

  test('el estado sobrevive a un reinicio del servicio', () async {
    await walk(_a, 0);
    await walk(_a, 1);
    final again = AutoVisitWatcher(
      visits: visits,
      places: FakePlaces()..places.add(shopA),
      notifier: notes,
      autoCheckIn: true,
      saveState: (json) async => saved = json,
      loadState: () async => saved,
      clock: () => now,
    );
    now = _t0.add(const Duration(minutes: 30));
    await again.onFix(fix(_north(_a, 90), 30), 's1');
    final e = await again.onFix(fix(_north(_a, 90), 31), 's1');
    expect(e?.type, PresenceEventType.left);
  });
}
