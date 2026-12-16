import 'package:admin_panel/app.dart';
import 'package:admin_panel/modules/home_page.dart';
import 'package:admin_panel/modules/live_map/live_map_page.dart';
import 'package:admin_panel/modules/live_map/live_repository.dart';
import 'package:admin_panel/modules/planned_routes/planned_routes_page.dart';
import 'package:admin_panel/modules/planned_routes/route_templates_view.dart';
import 'package:admin_panel/modules/stats/stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'paso10_test.dart' show visit;

// 14/12/2026 es lunes.
final mon = DateTime(2026, 12, 14);

Future<void> wide(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Place placeAt(String id, String name, double lat) => Place.fromMap(id, {
  'name': name,
  'ruc': '0912345678001',
  'lat': lat,
  'lng': -79.92,
  'createdBy': 'v1',
  'createdAt': '2026-12-15T15:00:00.000Z',
});

final places = [
  placeAt('p1', 'Tienda Uno', -2.170),
  placeAt('p3', 'Tienda Tres', -2.190),
  placeAt('p2', 'Tienda Dos', -2.180),
];

RouteTemplate tpl(String name, List<int> days, {int every = 1}) =>
    RouteTemplate(
      id: 'v1_$name',
      sellerId: 'v1',
      name: name,
      stops: [for (final p in places) PlannedStop.fromPlace(p)],
      weekdays: days,
      everyWeeks: every,
      startWeek: mon,
    );

AdminData data({List<RouteTemplate> templates = const []}) => AdminData(
  admin: admin,
  places: places,
  tasks: const [],
  users: const [admin, seller],
  templates: templates,
);

Widget host(Widget w) => MaterialApp(home: Scaffold(body: w));

void main() {
  testWidgets('crear una ruta guardada con nombre, días y orden automático', (
    tester,
  ) async {
    await wide(tester);
    final planned = FakePlanned();
    await tester.pumpWidget(
      host(
        RouteTemplatesView(
          services: fakeServices(planned: planned),
          data: data(),
          now: mon,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Aún no hay rutas guardadas'), findsOneWidget);
    await tester.tap(find.text('Nueva ruta guardada'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nombre (ej.: Lunes Norte)'),
      'Lunes Norte',
    );
    await tester.tap(find.text('Lun'));
    await tester.tap(find.text('Jue'));
    // Agregar los 3 locales desde la búsqueda, en desorden.
    final search = find.widgetWithText(
      TextField,
      'Agregar local: nombre o RUC',
    );
    for (final q in ['uno', 'tres', 'dos']) {
      await tester.enterText(search, q);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add).last);
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text('Ordenar automáticamente'));
    await tester.tap(find.text('Ordenar automáticamente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final saved = planned.templates.values.single;
    expect(saved.name, 'Lunes Norte');
    expect(saved.sellerId, 'v1');
    expect(saved.weekdays, [1, 4]);
    expect([for (final s in saved.stops) s.placeId], ['p1', 'p2', 'p3']);
    expect(find.text('Guardada'), findsOneWidget);
  });

  testWidgets('el día sin ruta propia muestra la ruta guardada programada', (
    tester,
  ) async {
    await wide(tester);
    final planned = FakePlanned();
    await tester.pumpWidget(
      host(
        PlannedRoutesPage(
          services: fakeServices(planned: planned),
          data: data(
            templates: [
              tpl('Lunes Norte', [1]),
            ],
          ),
          // Mañana = lunes 14.
          today: DateTime(2026, 12, 13),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('usa la ruta guardada "Lunes Norte"'), findsOne);
    expect(find.textContaining('3 locales, en orden'), findsOneWidget);
    expect(find.text('Guardado'), findsOneWidget); // no hay nada que guardar
    // Cambiarla solo para ese día crea una ruta propia del día.
    await tester.ensureVisible(find.byTooltip('Quitar').first);
    await tester.tap(find.byTooltip('Quitar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(planned.saved.single.id, 'v1_2026-12-14');
    expect(planned.saved.single.stops.length, 2);
  });

  test('estadísticas: km y ruta guardada programada', () {
    final shift = Shift(
      id: 's1',
      sellerId: 'v1',
      startedAt: DateTime(2026, 12, 14, 8),
      autoCloseAt: DateTime(2026, 12, 14, 20),
      endedAt: DateTime(2026, 12, 14, 17),
      meters: 4200,
    );
    final r = computeStats(
      StatsInput(
        shifts: [shift],
        visits: [
          visit(
            'a',
            checkIn: DateTime(2026, 12, 14, 9),
            checkOut: DateTime(2026, 12, 14, 9, 30),
          ),
        ],
      ),
      templates: [
        tpl('Lunes Norte', [1]),
      ],
      from: mon,
      to: DateTime(2026, 12, 21),
      now: DateTime(2026, 12, 20),
    );
    final s = r.sellers.single;
    expect(s.km, 4.2);
    expect(s.plannedStops, 3); // solo el lunes
    expect(s.plannedVisited, 1);
  });

  test('última posición de cada vendedor', () {
    TrackPoint p(int min, {double? lat, bool pulse = false, int? bat}) =>
        TrackPoint(
          time: DateTime(2026, 12, 16, 10, min),
          lat: pulse ? null : lat,
          lng: pulse ? null : -79.9,
          isPulse: pulse,
          battery: bat,
        );
    final out = latestPositions([
      ('v1', [p(0, lat: -2.1), p(5, lat: -2.2)]),
      ('v1', [p(10, pulse: true, bat: 55)]),
      ('v2', [p(3, lat: -2.3)]),
    ]);
    expect(out['v1']!.point.lat, -2.2);
    expect(out['v1']!.battery, 55);
    expect(out['v2']!.point.time.minute, 3);
  });

  testWidgets('mapa "Ahora": colores y "hace X min"', (tester) async {
    await wide(tester);
    final now = DateTime(2026, 12, 16, 10, 30);
    final live = FakeLive(
      LiveSnapshot(
        positions: {
          'v1': LivePosition(
            sellerId: 'v1',
            point: TrackPoint(
              time: DateTime(2026, 12, 16, 10, 24),
              lat: -2.17,
              lng: -79.92,
              battery: 80,
            ),
          ),
        },
        activeShifts: {'v1': DateTime(2026, 12, 16, 8)},
      ),
    );
    await tester.pumpWidget(
      host(
        LiveMapPage(
          services: fakeServices(live: live),
          data: data(),
          now: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 con jornada abierta · 1 con ubicación'), findsOne);
    expect(find.textContaining('hace 6 min'), findsOneWidget);
    expect(find.textContaining('batería 80 %'), findsOneWidget);
    expect(liveColor(const Duration(minutes: 6)), Colors.green.shade700);
  });

  testWidgets('el menú tiene "Ahora"', (tester) async {
    await wide(tester);
    await tester.pumpWidget(AdminPanelApp(services: fakeServices()));
    await tester.pumpAndSettle();
    expect(adminDestinations.length, 9);
    await tester.tap(find.text('Ahora'));
    await tester.pumpAndSettle();
    expect(find.textContaining('con jornada abierta'), findsOneWidget);
  });
}
