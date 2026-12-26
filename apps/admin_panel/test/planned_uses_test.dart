import 'package:admin_panel/modules/common/map_tiles.dart';
import 'package:admin_panel/modules/home_page.dart';
import 'package:admin_panel/modules/planned_routes/planned_routes_page.dart';
import 'package:admin_panel/modules/planned_routes/planned_uses_view.dart';
import 'package:admin_panel/modules/planned_routes/route_templates_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'paso10b_test.dart' show host, mon, places, wide;

const juanita = AppUser(
  id: 'v2',
  name: 'Juanita',
  email: 'j@x.com',
  role: UserRole.seller,
);

AdminData data({List<RouteTemplate> templates = const []}) => AdminData(
  admin: admin,
  places: places,
  tasks: const [],
  users: const [admin, seller, juanita],
  templates: templates,
);

PlannedRoute route(String sellerId, DateTime day, List<Place> places) =>
    PlannedRoute(
      sellerId: sellerId,
      day: day,
      stops: [for (final p in places) PlannedStop.fromPlace(p)],
    );

class BrokenRange extends FakePlanned {
  bool broken = true;

  @override
  Future<List<PlannedRoute>> range(DateTime from, DateTime to) =>
      broken ? Future.error('sin red') : super.range(from, to);
}

/// Color del pin de un local (por su texto al pasar el mouse).
Color pin(WidgetTester tester, String name) => tester
    .widgetList<MapPin>(find.byType(MapPin))
    .singleWhere((p) => p.tooltip!.startsWith(name))
    .color;

Future<void> search(WidgetTester tester, String text) async {
  await tester.enterText(
    find.widgetWithText(TextField, 'Agregar local: nombre o RUC'),
    text,
  );
  await tester.pumpAndSettle();
}

void main() {
  // La ruta que se arma es la de Vendedor Uno para el lunes 14.
  final sunday = DateTime(2026, 12, 13);

  testWidgets('ruta de un día: marca lo planificado y deja repetir', (
    tester,
  ) async {
    await wide(tester);
    final planned = FakePlanned();
    final uno = places.first;
    planned.routes['x'] = route('v2', DateTime(2026, 12, 16), [uno]);
    await tester.pumpWidget(
      host(
        PlannedRoutesPage(
          services: fakeServices(planned: planned),
          data: data(),
          today: sunday,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ya planificados: 1'), findsOneWidget);
    expect(find.text('Libres: 2'), findsOneWidget);
    expect(pin(tester, 'Tienda Uno'), PlanColors.planned);
    expect(pin(tester, 'Tienda Dos'), PlanColors.free);

    await search(tester, 'uno');
    expect(
      find.textContaining('Ya planificado · Juanita: Mié 16/12'),
      findsOneWidget,
    );
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ojo: Tienda Uno ya está'), findsOneWidget);
    expect(find.text('En esta ruta: 1'), findsOneWidget);
    expect(find.text('Ya planificados: 0'), findsOneWidget);
    expect(pin(tester, 'Tienda Uno'), PlanColors.inRoute);

    // Revisando solo ese lunes, el miércoles de Juanita no cuenta.
    await tester.tap(find.byType(DropdownButton<PlannedWindow>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar: Ese mismo día').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Ya planificado · Juanita'), findsNothing);
  });

  testWidgets('si no se pueden leer las otras rutas, avisa y reintenta', (
    tester,
  ) async {
    await wide(tester);
    final planned = BrokenRange();
    planned.routes['x'] = route('v2', mon, [places.first]);
    await tester.pumpWidget(
      host(
        PlannedRoutesPage(
          services: fakeServices(planned: planned),
          data: data(),
          today: sunday,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudieron leer'), findsOneWidget);
    planned.broken = false;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudieron leer'), findsNothing);
    expect(find.text('Ya planificados: 1'), findsOneWidget);
  });

  testWidgets('ruta guardada: marca los locales de otras guardadas', (
    tester,
  ) async {
    await wide(tester);
    await tester.pumpWidget(
      host(
        RouteTemplatesView(
          services: fakeServices(),
          data: data(
            templates: [
              RouteTemplate(
                id: 'v2_1',
                sellerId: 'v2',
                name: 'Lunes Norte',
                stops: [PlannedStop.fromPlace(places.first)],
                weekdays: const [1],
              ),
            ],
          ),
          now: mon,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nueva ruta guardada'));
    await tester.pumpAndSettle();
    expect(find.text('Ya planificados: 1'), findsOneWidget);
    await search(tester, 'uno');
    expect(
      find.textContaining('Juanita: Lunes Norte (Lun · todas las semanas)'),
      findsOneWidget,
    );
  });

  test('texto corto cuando hay muchas fechas', () {
    expect(
      plannedUsesLabel(data(), [
        for (var i = 0; i < 5; i++)
          PlannedUse.onDay('v2', DateTime(2026, 12, 14 + i)),
      ]),
      'Juanita: Lun 14/12, Mar 15/12, Mié 16/12 y 2 más',
    );
  });
}
