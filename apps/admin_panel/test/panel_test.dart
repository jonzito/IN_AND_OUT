import 'package:admin_panel/app.dart';
import 'package:admin_panel/modules/auth/admin_auth.dart';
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
      expect(find.text('Locales'), findsOneWidget);
      await tester.tap(find.byTooltip('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('Panel del administrador'), findsOneWidget);
    });
  });

  group('locales', () {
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
}
