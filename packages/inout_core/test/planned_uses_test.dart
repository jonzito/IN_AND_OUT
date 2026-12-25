import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

// 14/12/2026 es lunes.
final mon = DateTime(2026, 12, 14);
DateTime d(int n) => DateTime(2026, 12, 14 + n);

List<PlannedStop> stops(List<String> ids) => [
  for (final id in ids)
    PlannedStop(placeId: id, name: id, position: const LatLng(-2.1, -79.9)),
];

PlannedRoute route(String seller, DateTime day, List<String> ids) =>
    PlannedRoute(sellerId: seller, day: day, stops: stops(ids));

RouteTemplate tpl(
  String seller,
  String name,
  List<int> weekdays,
  List<String> ids, {
  bool active = true,
}) => RouteTemplate(
  id: '${seller}_$name',
  sellerId: seller,
  name: name,
  stops: stops(ids),
  weekdays: weekdays,
  startWeek: mon,
  active: active,
);

void main() {
  Map<String, List<(String, DateTime?)>> between({
    List<PlannedRoute> days = const [],
    List<RouteTemplate> templates = const [],
    DateTime? to,
  }) => {
    for (final e in plannedUsesBetween(
      dayRoutes: days,
      templates: templates,
      sellerIds: ['juana', 'pedro'],
      from: mon,
      to: to ?? d(6),
      exceptSellerId: 'pedro',
      exceptDay: mon,
    ).entries)
      e.key: [for (final u in e.value) (u.sellerId, u.day)],
  };

  test('rutas de otros y de otros días; no la que se arma', () {
    expect(
      between(
        days: [
          route('pedro', mon, ['a']), // la que se está armando
          route('pedro', d(2), ['b']),
          route('juana', mon, ['b', 'c']),
          route('juana', d(7), ['z']), // fuera de la semana
          route('inactivo', mon, ['x']),
        ],
      ),
      {
        'b': [('juana', mon), ('pedro', d(2))],
        'c': [('juana', mon)],
      },
    );
  });

  test('la ruta propia de un día reemplaza a la guardada programada', () {
    expect(
      between(
        days: [
          route('juana', mon, ['b']),
        ],
        templates: [
          tpl('juana', 'Norte', [1, 4], ['a']),
          tpl('juana', 'Apagada', [2], ['q'], active: false),
        ],
      ),
      {
        'b': [('juana', mon)],
        'a': [('juana', d(3))],
      },
    );
  });

  test('un solo día revisa solo ese día', () {
    expect(
      between(
        to: mon,
        days: [
          route('juana', mon, ['b']),
          route('juana', d(1), ['c']),
        ],
      ).keys,
      ['b'],
    );
  });

  test('desde una ruta guardada', () {
    final draft = tpl('pedro', 'Mía', [1], ['a']);
    final uses = plannedUsesForTemplate(
      draft: draft,
      dayRoutes: [
        route('pedro', d(7), ['a']), // reemplaza a la mía ese lunes
        route('pedro', d(1), ['b']),
        route('juana', d(1), ['c', 'e']),
        route('juana', d(40), ['f']),
      ],
      templates: [
        draft,
        tpl('juana', 'Norte', [1], ['c']),
        tpl('juana', 'Sin programar', [], ['g']),
        tpl('juana', 'Apagada', [2], ['h'], active: false),
      ],
      sellerIds: ['juana', 'pedro'],
      from: mon,
      to: d(27),
    );
    expect(
      {
        for (final e in uses.entries)
          e.key: [for (final u in e.value) u.template?.name ?? u.day],
      },
      {
        'c': ['Norte'], // el día suelto de Juana no se repite
        'b': [d(1)],
        'e': [d(1)],
      },
    );
  });
}
