import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/app.dart';
import 'package:seller_app/modules/auth/auth_module.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/places/places_page.dart';

import 'fakes.dart';

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor Prueba',
  email: 'v@x.com',
  role: UserRole.seller,
);
const _shop = LatLng(-2.170998, -79.922359);

class _SignedInAuth implements AuthService {
  @override
  Stream<AuthState> watch() => Stream.value(const SignedIn(_seller));
  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}
  @override
  Future<void> signInWithGoogle() async {}
  @override
  Future<void> signOut() async {}
}

void main() {
  late FakePlaces places;
  late MemoryDocQueue queue;
  late FakeShiftService shift;

  Future<void> pumpApp(
    WidgetTester tester, {
    bool shiftActive = true,
    FakeTasks? tasks,
  }) async {
    places = FakePlaces();
    queue = MemoryDocQueue();
    await places.register(
      name: 'Tienda Uno',
      ruc: '0912345678001',
      fix: GeoFix(position: _shop, accuracyMeters: 5, time: DateTime(2026)),
      photo: CapturedPhoto(
        jpeg: Uint8List(3),
        capturedAt: DateTime(2026),
        width: 1,
        height: 1,
      ),
    );
    await tester.pumpWidget(
      SellerApp(
        auth: _SignedInAuth(),
        shiftFactory: (u) {
          shift = FakeShiftService(u);
          if (shiftActive) {
            shift.shift = Shift.start(sellerId: u.id, now: DateTime.now());
          }
          return shift;
        },
        fieldFactory: (u) => fakeField(
          u,
          places: places,
          location: FakeLocation(_shop),
          queue: queue,
          tasks: tasks,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPlaces(WidgetTester tester) async {
    await tester.tap(find.text('Locales y visitas'));
    await tester.pumpAndSettle();
  }

  testWidgets('lista los locales cercanos y marca "Estás aquí"', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPlaces(tester);
    expect(find.text('Locales cercanos'), findsOneWidget);
    expect(find.text('Tienda Uno'), findsOneWidget);
    expect(find.textContaining('Estás aquí'), findsOneWidget);
    expect(find.textContaining('Ubicación precisa'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'farmacia');
    await tester.pump();
    expect(find.text('Tienda Uno'), findsNothing);
  });

  testWidgets('registra un local nuevo con nombre y RUC', (tester) async {
    // Pantalla alta: el formulario completo cabe sin desplazar.
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 1.5;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    await openPlaces(tester);
    await tester.tap(find.text('Nuevo local'));
    await tester.pumpAndSettle();

    // Sin foto de fachada no deja guardar.
    final save = find.text('Guardar local');
    final saveButton = find.ancestor(
      of: save,
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    expect(tester.widget<FilledButton>(saveButton).onPressed, isNull);
    expect(find.text('Falta la foto de la fachada.'), findsOneWidget);
    await tester.ensureVisible(find.text('Tomar foto'));
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(find.text('Foto de la fachada lista.'), findsOneWidget);

    // Con foto pero sin nombre: pide el nombre.
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Escribe el nombre del local'));
    expect(find.text('Escribe el nombre del local'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nombre del local'),
      'Bodega Dos',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'RUC (13 números)'),
      '1790012345001',
    );
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(places.places.map((p) => p.name), contains('Bodega Dos'));
    expect(places.photos, hasLength(2)); // la del local de prueba + esta
    expect(find.byType(RegisterPlacePage), findsNothing);
    expect(find.text('Bodega Dos'), findsOneWidget);
  });

  testWidgets('sin jornada no deja entrar al local', (tester) async {
    await pumpApp(tester, shiftActive: false);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Inicia la jornada'), findsOneWidget);
  });

  testWidgets('Paso 8b: "Locales cerca" en la pantalla principal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tasks = FakeTasks();
    await pumpApp(tester, tasks: tasks);
    // Sin actividades: sale en gris.
    expect(find.text('Locales cerca'), findsOneWidget);
    expect(find.text('Tienda Uno'), findsOneWidget);
    expect(find.text('Sin actividades'), findsOneWidget);

    // El administrador le pone 2 actividades: al actualizar se cuentan.
    for (final id in ['t1', 't2']) {
      tasks.tasks.add(
        VisitTask.fromMap(id, {
          'title': 'Actividad $id',
          'assignedTo': 'v1',
          'placeId': places.places.first.id,
        }),
      );
    }
    await tester.tap(find.byTooltip('Actualizar locales cerca'));
    await tester.pumpAndSettle();
    expect(find.text('2 actividades'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    expect(find.text('Actividad t1'), findsOneWidget);
    expect(find.text('Fotos de antes'), findsOneWidget);
  });

  testWidgets('panel admin: falta la foto de la fachada y se vuelve a tomar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester);
    expect(find.textContaining('Falta la foto'), findsNothing);

    // El administrador borra la foto desde el panel.
    final p = places.places.first;
    places.places[0] = Place.fromMap(p.id, {
      ...p.toMap(),
      ...Place.photoRemovedUpdate(adminId: 'a1', at: DateTime(2026)),
    });
    await tester.tap(find.byTooltip('Actualizar locales cerca'));
    await tester.pumpAndSettle();
    expect(
      find.text('Falta la foto de la fachada: tomar foto'),
      findsOneWidget,
    );

    await tester.tap(find.text('Falta la foto de la fachada: tomar foto'));
    await tester.pumpAndSettle();
    expect(places.retaken, [p.id]);
    expect(places.places.first.hasPhoto, isTrue);
    expect(find.textContaining('Falta la foto'), findsNothing);
    expect(find.textContaining('Foto de la fachada guardada'), findsOneWidget);
  });

  testWidgets('Paso 8: actividades en la visita y aviso si faltan', (
    tester,
  ) async {
    final tasks = FakeTasks([
      VisitTask.fromMap('t1', {
        'title': 'Revisar exhibición',
        'assignedTo': 'all',
        'everyVisit': true,
      }),
      VisitTask.fromMap('t2', {
        'title': 'Preguntar por la promo',
        'assignedTo': 'v1',
        'required': false,
      }),
    ]);
    // Pantalla alta para ver fotos y actividades sin desplazar.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, tasks: tasks);
    expect(tasks.downloads, 1);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Actividades'), findsOneWidget);
    expect(find.text('0/2'), findsOneWidget);
    await tester.tap(find.text('Tomar foto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preguntar por la promo'));
    await tester.pumpAndSettle();
    expect(find.text('1/2'), findsOneWidget);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Terminar visita y enviar'),
    );
    await tester.pumpAndSettle();
    expect(find.text('¿Terminar sin 1 actividad?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Terminar'));
    await tester.pumpAndSettle();

    final closed = queue.docs.last.data;
    expect(closed['tasksDone'], ['t2']);
    expect(closed['tasksPending'], ['t1']);
    expect(closed['flags'], contains('pendingTasks'));
  });

  testWidgets('visita completa: entrar, fotos y terminar', (tester) async {
    await pumpApp(tester);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Fotos de antes'), findsOneWidget);
    final finish = find.widgetWithText(
      FilledButton,
      'Terminar visita y enviar',
    );
    expect(tester.widget<FilledButton>(finish).onPressed, isNull);

    await tester.tap(find.text('Tomar foto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto').last);
    await tester.pumpAndSettle();
    expect(find.text('1/${AppConfig.photosMaxPerKind}'), findsNWidgets(2));
    expect(tester.widget<FilledButton>(finish).onPressed, isNotNull);

    await tester.tap(finish);
    await tester.pumpAndSettle();
    expect(find.textContaining('Visita guardada'), findsOneWidget);
    expect(find.text('Locales cercanos'), findsOneWidget);

    final collections = [for (final d in queue.docs) d.collection];
    // Local de prueba (fake no usa cola) + entrada + 2 fotos + cierre.
    expect(collections, [
      Collections.visits,
      Collections.photos,
      Collections.photos,
      Collections.visits,
    ]);
  });

  testWidgets('al terminar la jornada se cierra la visita abierta', (
    tester,
  ) async {
    await pumpApp(tester);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    // Vuelve al inicio con la visita abierta.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('Visita en curso: Tienda Uno'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Terminar jornada'),
      100,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Terminar jornada'));
    await tester.pumpAndSettle();
    // Confirmación.
    await tester.tap(find.widgetWithText(FilledButton, 'Terminar'));
    await tester.pumpAndSettle();
    expect(queue.docs.last.data['endReason'], 'shiftEnded');
  });
}
