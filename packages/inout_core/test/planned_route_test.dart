import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  PlannedStop stop(String id) => PlannedStop(
    placeId: id,
    name: 'Local $id',
    position: LatLng(-2.1, -79.9),
  );

  final route = PlannedRoute(
    sellerId: 'v1',
    day: DateTime(2026, 12, 16),
    stops: [stop('a'), stop('b'), stop('c'), stop('d')],
    note: '  Empezar por el norte  ',
  );

  test('id y fecha del documento', () {
    expect(route.id, 'v1_2026-12-16');
    expect(
      PlannedRoute.idFor('v1', DateTime(2027, 1, 5, 23, 59)),
      'v1_2027-01-05',
    );
  });

  test('ida y vuelta por el mapa de Firestore', () {
    final m = route.toMap(adminId: 'a1', at: DateTime.utc(2026, 12, 16, 8));
    expect(m['date'], '2026-12-16');
    expect(m['stopCount'], 4);
    expect(m['note'], 'Empezar por el norte');
    final back = PlannedRoute.fromMap(m);
    expect(back.id, route.id);
    expect([for (final s in back.stops) s.placeId], ['a', 'b', 'c', 'd']);
    expect(back.stops.first.position.lat, -2.1);
    expect(back.updatedBy, 'a1');
  });

  test('valida antes de guardar', () {
    expect(route.error, isNull);
    expect(
      PlannedRoute(sellerId: 'v1', day: DateTime(2026), stops: const []).error,
      contains('al menos'),
    );
    expect(
      PlannedRoute(
        sellerId: 'v1',
        day: DateTime(2026),
        stops: [stop('a'), stop('a')],
      ).error,
      contains('repetido'),
    );
    expect(
      PlannedRoute(
        sellerId: 'v1',
        day: DateTime(2026),
        stops: [
          for (var i = 0; i <= AppConfig.plannedRouteMaxStops; i++) stop('$i'),
        ],
      ).error,
      contains('Máximo'),
    );
  });

  test('cumplimiento: visitados, fuera de orden y no planificados', () {
    final t = DateTime(2026, 12, 16, 9);
    final c = checkPlannedRoute(route, [
      ('a', t),
      ('c', t.add(const Duration(minutes: 30))),
      ('b', t.add(const Duration(minutes: 60))), // b iba antes que c
      ('a', t.add(const Duration(minutes: 90))), // segunda visita: no cuenta
      ('x', t.add(const Duration(minutes: 100))), // no estaba en la ruta
    ]);
    expect(c.total, 4);
    expect(c.visited, 3);
    expect(c.percent, 75);
    expect(c.stops[0].visitedAt, t);
    expect(c.stops[1].outOfOrder, isTrue);
    expect(c.stops[2].outOfOrder, isFalse);
    expect(c.stops[3].visited, isFalse);
    expect(c.outOfOrder, 1);
    expect(c.unplanned, ['x']);
  });

  test('ruta sin visitas', () {
    final c = checkPlannedRoute(route, const []);
    expect(c.visited, 0);
    expect(c.percent, 0);
    expect(c.unplanned, isEmpty);
  });
}
