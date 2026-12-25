import 'package:admin_panel/app.dart';
import 'package:admin_panel/modules/home_page.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_repository.dart';
import 'package:admin_panel/modules/planned_routes/planned_routes_page.dart';
import 'package:admin_panel/modules/routes_map/routes_map_page.dart';
import 'package:admin_panel/modules/stats/stats.dart';
import 'package:admin_panel/modules/stats/stats_page.dart';
import 'package:admin_panel/modules/users/users_admin_page.dart';
import 'package:admin_panel/modules/users/users_repository.dart';
import 'package:admin_panel/modules/visits_report/visits_report_page.dart';
import 'package:admin_panel/modules/visits_report/visits_report_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

final today = DateTime(2026, 12, 16);
DateTime at(int h, int m) => DateTime(2026, 12, 16, h, m);
String iso(DateTime t) => t.toUtc().toIso8601String();

/// Visita guardada tal como la sube el celular.
AdminVisit visit(
  String id, {
  String placeId = 'p1',
  String placeName = 'Tienda Uno',
  required DateTime checkIn,
  DateTime? checkOut,
  DateTime? arrived,
  DateTime? left,
  List<String> flags = const [],
  String endReason = 'manual',
  int units = 0,
}) => AdminVisit.fromMap(id, {
  'sellerId': 'v1',
  'shiftId': 's1',
  'placeId': placeId,
  'placeName': placeName,
  'placeLat': -2.17,
  'placeLng': -79.92,
  'status': checkOut == null ? 'open' : 'closed',
  'checkInAt': iso(checkIn),
  'inlat': -2.17,
  'inlng': -79.92,
  'inacc': 5.0,
  'arrivedAt': ?arrived == null ? null : iso(arrived),
  if (checkOut != null) ...{
    'checkOutAt': iso(checkOut),
    'endReason': endReason,
    'photos': {'before': 1, 'after': 1},
    'flags': flags,
    'tasksDone': <String>[],
    'tasksPending': <String>[],
  },
  'leftAt': ?left == null ? null : iso(left),
  if (units > 0) ...{'orderLines': 1, 'orderUnits': units},
});

AdminData dataWith({List<Place>? places, List<AppUser>? users}) => AdminData(
  admin: admin,
  places: places ?? [place('p1', 'Tienda Uno'), place('p2', 'Bodega Dos')],
  tasks: const [],
  users: users ?? const [admin, seller],
);

Future<void> wide(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget host(Widget page) => MaterialApp(home: Scaffold(body: page));

void main() {
  group('Paso 10: usuarios', () {
    test('validaciones del formulario', () {
      expect(
        newUserError(name: 'Ana', email: 'ana@x.com', password: '12345678'),
        isNull,
      );
      expect(
        newUserError(name: 'A', email: 'ana@x.com', password: '12345678'),
        contains('nombre'),
      );
      expect(
        newUserError(name: 'Ana', email: 'ana', password: '12345678'),
        contains('Correo'),
      );
      expect(
        newUserError(name: 'Ana', email: 'ana@x.com', password: '123'),
        contains('8'),
      );
      expect(randomPassword().length, 10);
    });

    test('el administrador no se quita el acceso a sí mismo', () {
      expect(selfChangeError(admin, admin, active: false), isNotNull);
      expect(selfChangeError(admin, admin, role: UserRole.seller), isNotNull);
      expect(selfChangeError(admin, seller, active: false), isNull);
      expect(selfChangeError(admin, admin, role: UserRole.admin), isNull);
    });

    testWidgets('crear un vendedor y desactivarlo', (tester) async {
      await wide(tester);
      final users = FakeUsers();
      final services = fakeServices(users: users);
      await tester.pumpWidget(
        host(
          StreamBuilder(
            stream: users.watchUsers(),
            builder: (context, snap) => UsersAdminPage(
              services: services,
              data: dataWith(users: snap.data ?? const []),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Vendedor Uno'), findsOneWidget);
      expect(find.text('Admin Prueba (tú)'), findsOneWidget);

      await tester.tap(find.text('Nuevo usuario'));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'Ana Pérez');
      await tester.enterText(fields.at(1), 'ana@x.com');
      await tester.tap(find.text('Crear'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez ya puede entrar'), findsOneWidget);
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(users.users.last.email, 'ana@x.com');
      expect(users.users.last.role, UserRole.seller);
      expect(find.text('Ana Pérez'), findsOneWidget);

      // Desactivar a Ana (con confirmación): pasa a "Desactivados".
      final ana = find.ancestor(
        of: find.text('Ana Pérez'),
        matching: find.byType(ListTile),
      );
      await tester.tap(
        find.descendant(of: ana, matching: find.byTooltip('Desactivar')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Desactivar'));
      await tester.pumpAndSettle();
      expect(users.users.last.active, isFalse);
      expect(find.text('Ana Pérez'), findsNothing);
      await tester.tap(find.text('Desactivados'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez'), findsOneWidget);

      // No puede desactivarse a sí mismo.
      await tester.tap(find.text('Activos'));
      await tester.pumpAndSettle();
      final me = find.ancestor(
        of: find.text('Admin Prueba (tú)'),
        matching: find.byType(ListTile),
      );
      await tester.tap(
        find.descendant(of: me, matching: find.byTooltip('Desactivar')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No puedes desactivar tu propia cuenta.'),
        findsOneWidget,
      );
      expect(users.users.first.active, isTrue);

      // Correo para cambiar la contraseña.
      final v1 = find.ancestor(
        of: find.text('Vendedor Uno'),
        matching: find.byType(ListTile),
      );
      await tester.tap(
        find.descendant(
          of: v1,
          matching: find.byTooltip('Enviar correo para cambiar contraseña'),
        ),
      );
      await tester.pumpAndSettle();
      expect(users.resets, ['v1@x.com']);
    });
  });

  group('Paso 10: visitas', () {
    test('fotos de galería agregadas después de terminar', () {
      final base = {
        ...Visit(
          id: 'v1_1',
          sellerId: 'v1',
          shiftId: 's1',
          placeId: 'p1',
          placeName: 'Tienda Uno',
          placePosition: const LatLng(-2.17, -79.92),
          checkInAt: DateTime(2026, 12, 15, 9),
          checkOutAt: DateTime(2026, 12, 15, 9, 20),
          endReason: VisitEndReason.manual,
        ).toLocalMap(),
        'photos': {'before': 1, 'after': 0},
        'flags': ['missingPhotos'],
      };
      expect(AdminVisit.fromMap('v1_1', base).currentFlags, [
        VisitFlag.missingPhotos,
      ]);
      final v = AdminVisit.fromMap('v1_1', {
        ...base,
        'latePhotos': {'before': 0, 'after': 2},
        'latePhotosFlagged': 1,
      });
      expect((v.before, v.after, v.latePhotos), (1, 2, 2));
      expect(v.currentFlags, [VisitFlag.photoFlags]);
    });

    testWidgets('lista con tiempos, fotos y marcas de "sabidos"', (
      tester,
    ) async {
      await wide(tester);
      final visits = FakeVisits()
        ..byDay[today] = [
          visit(
            'v1_1',
            checkIn: at(9, 0),
            arrived: at(8, 58),
            checkOut: at(9, 20),
            left: at(9, 25),
            flags: const ['photosTooClose'],
            units: 12,
          ),
          visit(
            'v1_2',
            placeId: 'p2',
            placeName: 'Bodega Dos',
            checkIn: at(10, 0),
            checkOut: at(10, 15),
          ),
          visit(
            'v1_3',
            placeId: 'p2',
            placeName: 'Bodega Dos',
            checkIn: at(11, 0),
            checkOut: at(11, 2),
            endReason: 'passedBy',
          ),
        ]
        ..photosByVisit['v1_1'] = [
          AdminPhoto(
            photo: VisitPhoto(
              id: 'v1_1_before_1',
              visitId: 'v1_1',
              sellerId: 'v1',
              placeId: 'p1',
              kind: PhotoKind.before,
              capturedAt: at(9, 1),
            ),
            flags: const [PhotoFlag.farFromPlace],
            jpeg: onePixelPng,
          ),
          AdminPhoto(
            photo: VisitPhoto(
              id: 'v1_1_before_2',
              visitId: 'v1_1',
              sellerId: 'v1',
              placeId: 'p1',
              kind: PhotoKind.before,
              capturedAt: at(12, 34),
              addedAt: at(12, 34),
              fromGallery: true,
              noTime: true,
            ),
            flags: const [PhotoFlag.noTime],
            jpeg: onePixelPng,
          ),
        ];
      final services = fakeServices(visits: visits);
      await tester.pumpWidget(
        host(
          VisitsReportPage(services: services, data: dataWith(), today: today),
        ),
      );
      await tester.pumpAndSettle();
      // "Solo pasó" se esconde por defecto.
      expect(find.textContaining('2 visitas · 1 marcadas'), findsOneWidget);
      // Tiempo en el local = llegada GPS 08:58 a salida GPS 09:25.
      expect(find.textContaining('08:58–09:25 · 27 min'), findsOneWidget);
      expect(find.textContaining('pedido 12 u.'), findsOneWidget);

      await tester.tap(find.text('Solo marcadas ("sabidos")'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bodega Dos'), findsNothing);

      await tester.tap(find.textContaining('Tienda Uno'));
      await tester.pumpAndSettle();
      expect(find.text(VisitFlag.photosTooClose.label), findsOneWidget);
      expect(find.textContaining(PhotoFlag.farFromPlace.label), findsOneWidget);
      expect(
        find.text(
          'Antes · de galería, subida 12:34 · ${PhotoFlag.noTime.label}',
        ),
        findsOneWidget,
      );
      expect(find.text('Falta.'), findsOneWidget); // sin foto de después

      await tester.tap(find.text('Solo marcadas ("sabidos")'));
      await tester.tap(find.text('Ver "solo pasó"'));
      await tester.pumpAndSettle();
      expect(find.textContaining('3 visitas'), findsOneWidget);
    });

    test('tiempo en el local sin GPS usa entrada y fin de la visita', () {
      final v = visit('x', checkIn: at(9, 0), checkOut: at(9, 40));
      expect(v.timeInPlace, const Duration(minutes: 40));
      expect(visit('y', checkIn: at(9, 0)).timeInPlace, isNull);
    });
  });

  group('Paso 10: mapa de rutas', () {
    testWidgets('recorrido, tiempos por local y ruta planificada', (
      tester,
    ) async {
      await wide(tester);
      final routes = FakeRoutes()
        ..bySeller['v1'] = [
          TrackPoint(
            time: at(8, 0),
            lat: -2.170,
            lng: -79.920,
            accuracyMeters: 5,
          ),
          TrackPoint(
            time: at(8, 5),
            lat: -2.175,
            lng: -79.920,
            accuracyMeters: 5,
          ),
          TrackPoint(
            time: at(8, 10),
            lat: -2.180,
            lng: -79.920,
            accuracyMeters: 5,
          ),
        ];
      final visits = FakeVisits()
        ..byDay[today] = [
          visit('v1_1', checkIn: at(9, 0), checkOut: at(9, 30)),
        ];
      final planned = FakePlanned();
      await planned.save(
        PlannedRoute(
          sellerId: 'v1',
          day: today,
          stops: [
            PlannedStop.fromPlace(place('p1', 'Tienda Uno')),
            PlannedStop.fromPlace(place('p2', 'Bodega Dos')),
          ],
        ),
        adminId: 'a1',
      );
      final services = fakeServices(
        routes: routes,
        visits: visits,
        planned: planned,
      );
      await tester.pumpWidget(
        host(RoutesMapPage(services: services, data: dataWith(), today: today)),
      );
      await tester.pumpAndSettle();
      expect(routes.asked, [('v1', today)]);
      expect(find.textContaining('1.11 km'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.textContaining('1 de 2 locales (50 %)'), findsOneWidget);
      expect(find.text('Sin visitar'), findsOneWidget);
    });
  });

  group('Paso 10: planificar ruta', () {
    testWidgets('agregar locales y guardar', (tester) async {
      await wide(tester);
      final planned = FakePlanned();
      final services = fakeServices(planned: planned);
      await tester.pumpWidget(
        host(
          PlannedRoutesPage(services: services, data: dataWith(), today: today),
        ),
      );
      await tester.pumpAndSettle();
      // Por defecto, mañana.
      expect(find.text('17/12/2026'), findsOneWidget);
      expect(find.text('Guardado'), findsOneWidget);

      final search = find.widgetWithText(
        TextField,
        'Agregar local: nombre o RUC',
      );
      await tester.enterText(search, 'bodega');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.enterText(search, 'tienda');
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 locales, en orden'), findsOneWidget);

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final saved = planned.saved.single;
      expect(saved.id, 'v1_2026-12-17');
      expect([for (final s in saved.stops) s.placeId], ['p2', 'p1']);
      expect(find.text('Guardado'), findsOneWidget);
    });
  });

  group('Paso 10: estadísticas', () {
    test('cuenta por vendedor y por local', () {
      final shift = Shift(
        id: 's1',
        sellerId: 'v1',
        startedAt: at(8, 0),
        autoCloseAt: at(20, 0),
        endedAt: at(17, 30),
      );
      final r = computeStats(
        StatsInput(
          shifts: [shift],
          visits: [
            visit('a', checkIn: at(9, 0), checkOut: at(9, 30)),
            visit(
              'b',
              placeId: 'p2',
              placeName: 'Bodega Dos',
              checkIn: at(10, 0),
              checkOut: at(10, 10),
              flags: const ['tooShort'],
            ),
            visit(
              'c',
              checkIn: at(11, 0),
              checkOut: at(11, 1),
              endReason: 'passedBy',
            ),
            visit('d', checkIn: at(12, 0)), // abierta
          ],
          orders: [
            AdminOrder.fromMap('a', {
              'visitId': 'a',
              'sellerId': 'v1',
              'shiftId': 's1',
              'placeId': 'p1',
              'placeName': 'Tienda Uno',
              'lines': [
                {'code': 'A1', 'product': 'Agua', 'qty': 5},
              ],
              'createdAt': iso(at(9, 10)),
              'savedAt': iso(at(9, 10)),
            }),
          ],
          planned: [
            PlannedRoute(
              sellerId: 'v1',
              day: today,
              stops: [
                PlannedStop.fromPlace(place('p1', 'Tienda Uno')),
                PlannedStop.fromPlace(place('p3', 'Otro')),
              ],
            ),
          ],
        ),
        now: at(18, 0),
      );
      final s = r.sellers.single;
      expect(s.shifts, 1);
      expect(s.worked, const Duration(hours: 9, minutes: 30));
      expect(s.visits, 3); // sin "solo pasó"
      expect(s.flaggedVisits, 1);
      expect(s.inPlaces, const Duration(minutes: 40));
      expect(s.avgVisit, const Duration(minutes: 20));
      expect(s.orders, 1);
      expect(s.units, 5);
      expect(s.plannedPercent, 50);
      expect(r.places.first.placeId, 'p1');
      expect(r.places.first.visits, 2);
    });

    testWidgets('pantalla y periodo', (tester) async {
      await wide(tester);
      final stats = FakeStats(
        StatsInput(
          visits: [visit('a', checkIn: at(9, 0), checkOut: at(9, 30))],
        ),
      );
      await tester.pumpWidget(
        host(
          StatsPage(
            services: fakeServices(stats: stats),
            data: dataWith(),
            today: today,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(stats.asked.single, (today, DateTime(2026, 12, 17)));
      expect(find.text('Vendedor Uno'), findsOneWidget);
      await tester.tap(find.text('Últimos 7 días'));
      await tester.pumpAndSettle();
      expect(stats.asked.last.$1, DateTime(2026, 12, 10));
      final tsv = statsToTsv(
        computeStats(stats.input),
        (id) => 'Vendedor Uno',
        'Hoy',
      );
      expect(
        tsv.split('\n')[1],
        startsWith('Hoy\tVendedor Uno\t0\t0\t\t1\t0\t30'),
      );
    });
  });

  testWidgets('el menú abre los 8 módulos', (tester) async {
    await wide(tester);
    await tester.pumpWidget(AdminPanelApp(services: fakeServices()));
    await tester.pumpAndSettle();
    for (final (_, _, label) in adminDestinations) {
      await tester.tap(find.text(label).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
  });
}
