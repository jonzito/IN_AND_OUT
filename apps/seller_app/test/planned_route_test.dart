import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/app.dart';
import 'package:seller_app/modules/auth/auth_module.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/planned_route/planned_route_card.dart';
import 'package:seller_app/modules/route_map/route_map_page.dart';

import 'fakes.dart';

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor Prueba',
  email: 'v@x.com',
  role: UserRole.seller,
);
const _shop = LatLng(-2.170998, -79.922359);

PlannedStop _stop(String id, String name, [LatLng p = _shop]) =>
    PlannedStop(placeId: id, name: name, position: p);

PlannedRoute _route(List<PlannedStop> stops) => PlannedRoute(
  sellerId: 'v1',
  day: DateTime.now(),
  stops: stops,
  note: 'Empieza temprano',
);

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
  testWidgets('"Ruta de hoy" lista los locales en orden y deja entrar', (
    tester,
  ) async {
    final source = FakePlannedSource(
      _route([_stop('a', 'Tienda Uno'), _stop('b', 'Bodega Dos')]),
    )..visited.add('a');
    Place? entered;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlannedRouteCard(
            source: source,
            onEnter: (p) => entered = p,
            onDirections: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ruta de hoy: 1 de 2 locales'), findsOneWidget);
    expect(find.text('Empieza temprano'), findsOneWidget);
    expect(find.text('Siguiente'), findsOneWidget); // Bodega Dos
    await tester.tap(find.text('Entrar').last);
    expect(entered?.id, 'b');
    expect(entered?.name, 'Bodega Dos');
  });

  testWidgets('sin ruta no se muestra nada', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlannedRouteCard(
            source: FakePlannedSource(),
            onEnter: (_) {},
            onDirections: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Ruta de hoy'), findsNothing);
  });

  testWidgets('el mapa numera los locales de la ruta', (tester) async {
    final store = FakeRouteStore();
    await store.add(
      's1',
      TrackPoint(
        time: DateTime(2026, 12, 16, 8),
        lat: _shop.lat,
        lng: _shop.lng,
        accuracyMeters: 5,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: RouteMapPage(
          openStore: () async => store,
          shiftService: FakeShiftService(_seller),
          showTiles: false,
          loadPlanned: () async => _route([
            _stop('a', 'Tienda Uno'),
            _stop('b', 'Bodega Dos', const LatLng(-2.172, -79.922)),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('1. Tienda Uno'), findsOneWidget);
    expect(find.byTooltip('2. Bodega Dos'), findsOneWidget);
  });

  testWidgets('entrar desde la ruta abre la visita y deja el visto', (
    tester,
  ) async {
    final places = FakePlaces();
    final place = await places.register(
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
    places.facades[place.id] = testFacade;
    final source = FakePlannedSource(
      _route([PlannedStop.fromPlace(place), _stop('b', 'Bodega Dos')]),
    );
    await tester.pumpWidget(
      SellerApp(
        auth: _SignedInAuth(),
        shiftFactory: (u) =>
            FakeShiftService(u)
              ..shift = Shift.start(sellerId: u.id, now: DateTime.now()),
        fieldFactory: (u) => fakeField(
          u,
          places: places,
          location: FakeLocation(_shop),
          plannedRoute: source,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ruta de hoy: 0 de 2 locales'), findsOneWidget);
    final card = find.byType(PlannedRouteCard);
    final photo = find.byTooltip('Ampliar fachada de Tienda Uno');
    await tester.tap(find.descendant(of: card, matching: photo));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOne);
    expect(source.visited, isEmpty);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: card, matching: find.text('Entrar')).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Fotos de antes'), findsOneWidget);
    expect(source.visited, {place.id});
    await tester.tap(photo);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOne);
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Fotos de antes'), findsOne);
  });
}
