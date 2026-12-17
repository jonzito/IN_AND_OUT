import 'package:admin_panel/app.dart';
import 'package:admin_panel/modules/auth/admin_auth.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_page.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  Future<void> wide(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('login', () {
    test('solo pasa un administrador activo', () {
      expect(adminRejection(admin), isNull);
      expect(adminRejection(seller), contains('vendedor'));
      expect(adminRejection(null), isNotNull);
      expect(
        adminRejection(
          const AppUser(
            id: 'a2',
            name: 'x',
            email: 'x',
            role: UserRole.admin,
            active: false,
          ),
        ),
        contains('desactivada'),
      );
    });

    testWidgets('un vendedor no entra al panel', (tester) async {
      await wide(tester);
      final auth = FakeAuth()..profile = seller;
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(auth: auth)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Panel del administrador'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'v1@x.com');
      await tester.enterText(find.byType(TextFormField).last, 'ok');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('solo para administradores'), findsOneWidget);
      expect(find.text('Locales'), findsNothing);
    });

    testWidgets('el administrador entra y sale', (tester) async {
      await wide(tester);
      final auth = FakeAuth();
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(auth: auth)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'a@x.com');
      await tester.enterText(find.byType(TextFormField).last, 'mal');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Correo o contraseña incorrectos.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'ok');
      await tester.tap(find.text('Entrar'));
      await tester.pumpAndSettle();
      expect(find.text('Admin Prueba'), findsOneWidget);
      expect(find.text('Locales'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('Panel del administrador'), findsOneWidget);
    });
  });

  group('locales', () {
    testWidgets('el listado se adapta al ancho disponible', (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.view.physicalSize = const Size(360, 740);
      await tester.pumpWidget(
        AdminPanelApp(
          services: fakeServices(
            places: FakePlaces([place('p1', 'Tienda Uno')]),
          ),
        ),
      );
      for (final width in <double>[360, 720, 1024, 1366]) {
        tester.view.physicalSize = Size(width, 740);
        await tester.pumpAndSettle();
        expect(find.text('Tienda Uno'), findsOneWidget);
        expect(find.text('Asignar actividad'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
    testWidgets('lista con foto, filtro y búsqueda', (tester) async {
      await wide(tester);
      final places = FakePlaces([
        place('p1', 'Tienda Uno'),
        place('p2', 'Bodega Dos', hasPhoto: false),
      ]);
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(places: places)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tienda Uno'), findsOneWidget);
      expect(find.text('Bodega Dos'), findsOneWidget);
      expect(find.text('Falta foto de fachada'), findsOneWidget);
      expect(find.textContaining('lejos del local'), findsOneWidget);
      expect(
        find.text(
          'Registrado por Vendedor Uno · 15/12/2026 '
          '${DateTime.utc(2026, 12, 15, 15).toLocal().hour.toString().padLeft(2, '0')}:00',
        ),
        findsNWidgets(2),
      );

      await tester.tap(find.text('Sin foto (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Tienda Uno'), findsNothing);
      expect(find.text('Bodega Dos'), findsOneWidget);

      await tester.tap(find.text('Todos (2)'));
      await tester.enterText(find.byType(TextField).first, 'tienda');
      await tester.pumpAndSettle();
      expect(find.text('Tienda Uno'), findsOneWidget);
      expect(find.text('Bodega Dos'), findsNothing);
    });

    testWidgets('borrar la foto de fachada', (tester) async {
      await wide(tester);
      final places = FakePlaces([place('p1', 'Tienda Uno')]);
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(places: places)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Falta foto de fachada'), findsNothing);
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar foto de fachada'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar foto'));
      await tester.pumpAndSettle();
      expect(places.removedPhotos, ['p1']);
      expect(find.text('Falta foto de fachada'), findsOneWidget);
      expect(find.textContaining('Esperando foto'), findsOneWidget);
    });

    testWidgets('eliminar un local (con confirmación)', (tester) async {
      await wide(tester);
      final places = FakePlaces([place('p1', 'Tienda Uno')]);
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(places: places)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar local'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(places.deleted, isEmpty);

      await tester.tap(find.byTooltip('Más opciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar local'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(places.deleted, ['p1']);
      expect(find.text('Tienda Uno'), findsNothing);
    });
  });

  group('actividades', () {
    testWidgets('asignar una actividad a un local', (tester) async {
      await wide(tester);
      final tasks = FakeTasks();
      final places = FakePlaces([place('p1', 'Tienda Uno')]);
      await tester.pumpWidget(
        AdminPanelApp(
          services: fakeServices(places: places, tasks: tasks),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin actividades'), findsOneWidget);
      await tester.tap(find.text('Asignar actividad'));
      await tester.pumpAndSettle();
      expect(find.text('Actividad para Tienda Uno'), findsOneWidget);
      // Sin título no guarda.
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(tasks.created, isEmpty);

      await tester.enterText(
        find.widgetWithText(TextFormField, '¿Qué debe hacer el vendedor?'),
        'Revisar exhibición',
      );
      await tester.tap(find.text('Todos los vendedores'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vendedor Uno (v1@x.com)').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repetir en cada visita'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(tasks.created.single, containsPair('placeId', 'p1'));
      expect(tasks.created.single, containsPair('assignedTo', 'v1'));
      expect(tasks.created.single, containsPair('everyVisit', true));
      expect(tasks.created.single, containsPair('status', 'pending'));
      expect(find.text('1 actividad pendiente'), findsOneWidget);

      // En la pestaña de actividades sale con el local y el vendedor.
      await tester.tap(find.text('Actividades'));
      await tester.pumpAndSettle();
      expect(find.text('Revisar exhibición'), findsOneWidget);
      expect(
        find.text('Tienda Uno · Vendedor Uno · Cada visita · Obligatoria'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Eliminar actividad'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eliminar'));
      await tester.pumpAndSettle();
      expect(tasks.tasks, isEmpty);
    });

    testWidgets('actividad general desde la pestaña Actividades', (
      tester,
    ) async {
      await wide(tester);
      final tasks = FakeTasks();
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(tasks: tasks)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Actividades'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nueva actividad'));
      await tester.pumpAndSettle();
      expect(find.text('Cualquier local (actividad general)'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, '¿Qué debe hacer el vendedor?'),
        'Cobrar facturas',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(tasks.created.single.containsKey('placeId'), isFalse);
      expect(tasks.created.single, containsPair('assignedTo', 'all'));
      expect(find.text('Cobrar facturas'), findsOneWidget);
    });
  });

  group('Paso 9: pedidos', () {
    AdminOrder order(
      String visitId,
      String sellerId,
      DateTime at, {
      List<String> flags = const [],
      DateTime? sentAt,
      DateTime? receivedAt,
    }) => AdminOrder.fromMap(visitId, {
      'sellerId': sellerId,
      'visitId': visitId,
      'shiftId': 's1',
      'placeId': 'p1',
      'placeName': 'Tienda Uno',
      'lines': [
        {'code': 'A1', 'product': 'Arroz 1 kg', 'qty': 3},
        {'code': 'B2', 'product': 'Azúcar', 'qty': 2},
      ],
      'comment': 'Entregar el lunes',
      'createdAt': at.toUtc().toIso8601String(),
      'savedAt': at.toUtc().toIso8601String(),
      'flags': flags,
      if (sentAt != null) 'sentAt': sentAt.toUtc().toIso8601String(),
    }, receivedAt: receivedAt);

    test('marca la hora del celular cambiada', () {
      final t = DateTime(2026, 12, 15, 10);
      final o = order(
        'v1_1',
        'v1',
        t,
        flags: ['outsideVisit', 'desconocida'],
        sentAt: t,
        receivedAt: t.add(const Duration(hours: 1)),
      );
      expect(o.flags, [OrderFlag.outsideVisit]);
      expect(o.flagLabels, hasLength(2));
      expect(o.flagLabels.last, contains('Hora del celular'));
    });

    test('copia para Excel: una fila por línea', () {
      final tsv = ordersToTsv([
        order('v1_1', 'v1', DateTime(2026, 12, 15, 10, 5)),
      ], (id) => 'Vendedor Uno');
      final rows = tsv.trim().split('\n');
      expect(rows, hasLength(3));
      expect(rows.first, startsWith('Fecha\tHora\tVendedor'));
      expect(
        rows[1],
        '15/12/2026\t10:05\tVendedor Uno\tTienda Uno\tA1\tArroz 1 kg\t3'
        '\tEntregar el lunes\t\tv1_1',
      );
    });

    testWidgets('lista los pedidos del día, filtra y cambia de día', (
      tester,
    ) async {
      await wide(tester);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final orders = FakeOrders()
        ..byDay[today] = [
          order('v1_2', 'v1', today.add(const Duration(hours: 11))),
          order(
            'a1_1',
            'a1',
            today.add(const Duration(hours: 9)),
            flags: ['savedAfterLeaving'],
          ),
        ];
      await tester.pumpWidget(
        AdminPanelApp(services: fakeServices(orders: orders)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();

      expect(find.text('2 pedidos · 10 unidades'), findsOneWidget);
      expect(find.text('Tienda Uno · Vendedor Uno'), findsOneWidget);
      expect(find.text('Tienda Uno · Admin Prueba'), findsOneWidget);

      await tester.tap(find.text('Tienda Uno · Vendedor Uno'));
      await tester.pumpAndSettle();
      expect(find.text('Arroz 1 kg'), findsOneWidget);
      expect(find.text('Comentario: Entregar el lunes'), findsOneWidget);

      await tester.tap(find.text('Solo marcados'));
      await tester.pumpAndSettle();
      expect(find.text('1 pedido · 5 unidades'), findsOneWidget);
      expect(find.text('Tienda Uno · Vendedor Uno'), findsNothing);

      await tester.tap(find.byTooltip('Día anterior'));
      await tester.pumpAndSettle();
      expect(find.text('No hay pedidos este día.'), findsOneWidget);
      expect(orders.asked.last, DateTime(now.year, now.month, now.day - 1));
    });
  });
}
