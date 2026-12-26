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
    FakeGallery? gallery,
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
          gallery: gallery,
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

    places.facades[places.places.first.id] = testFacade;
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
    await tester.tap(find.byTooltip('Ampliar fachada de Tienda Uno'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOne);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Locales cerca'), findsOne);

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

  testWidgets('galería: durante la visita y después de terminarla', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    CapturedPhoto picked(int n, DateTime? at) => CapturedPhoto(
      jpeg: Uint8List.fromList([n]),
      capturedAt: at ?? DateTime.now(),
      exifAt: at,
      hash: 'h$n',
      width: 1,
      height: 1,
    );
    final gallery = FakeGallery();
    await pumpApp(tester, gallery: gallery);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    gallery.next = [
      picked(1, DateTime.now()),
      picked(2, DateTime.now().subtract(const Duration(days: 1))),
      picked(3, null),
    ];
    await tester.tap(find.text('Galería').first);
    await tester.pumpAndSettle();
    expect(find.text('2 fotos agregadas'), findsOneWidget);
    expect(find.textContaining('fuera de tu visita'), findsOneWidget);
    expect(find.textContaining('WhatsApp'), findsOneWidget);
    await tester.tap(find.text('Entendido'));
    await tester.pumpAndSettle();
    expect(find.text('2/${AppConfig.photosMaxPerKind}'), findsOneWidget);
    expect(find.text('Sin hora'), findsOneWidget);

    await tester.tap(find.text('Terminar sin todas las fotos'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Terminar'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Agregar fotos a visitas terminadas'));
    await tester.pumpAndSettle();
    expect(find.text('Antes (2)'), findsOneWidget);
    gallery.next = [picked(4, DateTime.now())];
    await tester.tap(find.text('Después (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Después (1)'), findsOneWidget);
    expect(find.text('1 foto agregada'), findsOneWidget);
    expect(queue.docs.last.data['latePhotos'], {'before': 0, 'after': 1});
  });

  testWidgets('Paso 9: pedido con dos líneas dentro de la visita', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpApp(tester);
    await openPlaces(tester);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tomar foto').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tomar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Línea 1'), findsOneWidget);

    // Guardar vacío: avisa y no sale.
    await tester.tap(find.text('Guardar pedido'));
    await tester.pumpAndSettle();
    expect(find.text('Agrega al menos una línea'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('code0')), 'a1');
    await tester.enterText(find.byKey(const Key('product0')), 'Arroz 1 kg');
    await tester.enterText(find.byKey(const Key('qty0')), '3');
    await tester.tap(find.text('Agregar línea'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('code1')), 'B2');
    await tester.enterText(find.byKey(const Key('product1')), 'Azúcar');
    await tester.tap(find.byTooltip('Más').last);
    await tester.pumpAndSettle();
    expect(find.text('2 líneas · 5 unidades'), findsOneWidget);
    await tester.tap(find.text('Guardar pedido'));
    await tester.pumpAndSettle();

    expect(find.text('Pedido'), findsOneWidget);
    expect(find.text('2 líneas · 5 u.'), findsOneWidget);
    expect(find.text('3 × Arroz 1 kg (A1)'), findsOneWidget);
    expect(find.text('Editar pedido'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(FilledButton, 'Terminar visita y enviar'),
    );
    await tester.pumpAndSettle();

    final collections = [for (final d in queue.docs) d.collection];
    expect(collections, [
      Collections.visits,
      Collections.photos,
      Collections.photos,
      Collections.visits,
      Collections.orders,
    ]);
    final order = queue.docs.last;
    expect(order.id, queue.docs.first.id, reason: 'id del pedido = visita');
    expect(order.data['lines'], [
      {'code': 'A1', 'product': 'Arroz 1 kg', 'qty': 3},
      {'code': 'B2', 'product': 'Azúcar', 'qty': 2},
    ]);
    expect(order.data['units'], 5);
    expect(queue.docs[3].data['orderLines'], 2);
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
