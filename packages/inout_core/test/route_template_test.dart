import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

PlannedStop stop(String id, double lat, [double lng = -79.92]) =>
    PlannedStop(placeId: id, name: 'Local $id', position: LatLng(lat, lng));

RouteTemplate template(
  String name, {
  List<int> weekdays = const [1],
  int every = 1,
  DateTime? start,
  bool active = true,
  String seller = 'v1',
}) => RouteTemplate(
  id: '${seller}_$name',
  sellerId: seller,
  name: name,
  stops: [stop('a', -2.17)],
  weekdays: weekdays,
  everyWeeks: every,
  startWeek: start,
  active: active,
);

void main() {
  // 14/12/2026 es lunes.
  final mon = DateTime(2026, 12, 14);
  DateTime plus(int days) => DateTime(mon.year, mon.month, mon.day + days);

  test('lunes de la semana', () {
    expect(RouteTemplate.mondayOf(DateTime(2026, 12, 17, 15)), mon);
    expect(RouteTemplate.mondayOf(mon), mon);
    expect(RouteTemplate.mondayOf(DateTime(2026, 12, 20)), mon);
  });

  test('programación por días y rotación semana por medio', () {
    final a = template('A', weekdays: [1, 4], every: 2, start: mon);
    final b = template('B', weekdays: [1, 4], every: 2, start: plus(7));
    expect(a.appliesOn(mon), isTrue);
    expect(a.appliesOn(plus(3)), isTrue); // jueves
    expect(a.appliesOn(plus(1)), isFalse); // martes
    expect(a.appliesOn(plus(7)), isFalse);
    expect(b.appliesOn(plus(7)), isTrue);
    expect(a.appliesOn(plus(14)), isTrue);
    expect(b.appliesOn(plus(14)), isFalse);
    // Antes de la semana de inicio también rota.
    expect(a.appliesOn(plus(-14)), isTrue);
    expect(a.appliesOn(plus(-7)), isFalse);
    expect(template('X', active: false).appliesOn(mon), isFalse);
    expect(a.scheduleLabel, 'Lun, Jue · semana por medio');
    expect(template('Y', weekdays: []).scheduleLabel, 'Sin programar');
  });

  test('la ruta del día manda sobre la guardada', () {
    final t = [template('Norte'), template('Centro')];
    final r = resolveDayRoute(
      dayRoute: null,
      templates: t,
      sellerId: 'v1',
      day: mon,
    );
    expect(r?.templateName, 'Centro'); // por nombre
    expect(r?.isExplicit, isFalse);
    expect(r?.id, 'v1_2026-12-14');
    final own = PlannedRoute(sellerId: 'v1', day: mon, stops: [stop('z', 1)]);
    expect(
      resolveDayRoute(dayRoute: own, templates: t, sellerId: 'v1', day: mon),
      same(own),
    );
    expect(
      resolveDayRoute(dayRoute: null, templates: t, sellerId: 'v2', day: mon),
      isNull,
    );
  });

  test('ida y vuelta por Firestore y validación', () {
    final t = template(
      'Lunes Norte',
      weekdays: [3, 1],
      every: 2,
      start: plus(2),
    );
    final m = t.toMap(adminId: 'a1', at: DateTime.utc(2026, 12, 16));
    expect(m['weekdays'], [1, 3]);
    expect(m['startWeek'], '2026-12-14');
    expect(m['stopCount'], 1);
    final back = RouteTemplate.fromMap(t.id, m);
    expect(back.name, 'Lunes Norte');
    expect(back.everyWeeks, 2);
    expect(back.appliesOn(mon), isTrue);
    expect(t.error, isNull);
    expect(t.copyWith(name: 'x').error, contains('nombre'));
    expect(t.copyWith(everyWeeks: 5).error, isNotNull);
    expect(t.copyWith(stops: []).error, contains('al menos'));
  });

  test('ordenar por el camino más corto', () {
    // En línea: a(0) d(3) b(1) c(2) -> a b c d.
    final mixed = [
      stop('a', 0),
      stop('d', 0.03),
      stop('b', 0.01),
      stop('c', 0.02),
    ];
    final out = shortestOrder(mixed);
    expect([for (final s in out) s.placeId], ['a', 'b', 'c', 'd']);
    expect(pathMeters(out), lessThan(pathMeters(mixed)));
    // Con punto de partida, empieza por el más cercano a él.
    final fromEnd = shortestOrder(mixed, start: LatLng(0.031, -79.92));
    expect(fromEnd.first.placeId, 'd');
    expect(shortestOrder(const []), isEmpty);
  });

  test('km de la jornada viajan en el cierre', () {
    final s = Shift.start(sellerId: 'v1', now: DateTime(2026, 12, 16, 8));
    final e = s.end(
      now: DateTime(2026, 12, 16, 17),
      reason: ShiftEndReason.manual,
      meters: 5234.6,
    );
    expect(e.toMap()['meters'], 5235);
    expect(Shift.fromMap(e.id, e.toMap()).meters, 5235);
    expect(s.toMap().containsKey('meters'), isFalse);
  });
}
