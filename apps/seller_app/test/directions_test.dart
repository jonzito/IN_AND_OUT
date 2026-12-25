import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/app.dart';
import 'package:seller_app/modules/auth/auth_module.dart';
import 'package:seller_app/modules/directions/directions_module.dart';

import 'fakes.dart';

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor Prueba',
  email: 'v@x.com',
  role: UserRole.seller,
);
const _second = LatLng(-2.172, -79.922);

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

Future<void> _pumpHome(WidgetTester tester, FakeDirections directions) async {
  // Ancho de un celular común, para detectar textos que no caben.
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    SellerApp(
      auth: _SignedInAuth(),
      // Sin jornada iniciada: "Cómo llegar" funciona igual.
      shiftFactory: FakeShiftService.new,
      fieldFactory: (u) => fakeField(
        u,
        directions: directions,
        plannedRoute: FakePlannedSource(
          PlannedRoute(
            sellerId: 'v1',
            day: DateTime.now(),
            stops: const [
              PlannedStop(
                placeId: 'a',
                name: 'Tienda Uno',
                position: LatLng(-2.170998, -79.922359),
              ),
              PlannedStop(
                placeId: 'b',
                name: 'Comercial Hermanos Rodríguez y Asociados Sucursal Norte',
                position: _second,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapSecond(WidgetTester tester) async {
  final button = find.byTooltip(
    'Cómo llegar a Comercial Hermanos Rodríguez y Asociados Sucursal Norte',
  );
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  test('el enlace de Google Maps lleva al punto, sin clave', () {
    expect(
      googleMapsDirectionsUri(const LatLng(-2.170998, -79.922359)).toString(),
      'https://www.google.com/maps/dir/?api=1'
      '&destination=-2.170998%2C-79.922359',
    );
  });

  testWidgets('"Cómo llegar" abre los mapas en el local tocado', (
    tester,
  ) async {
    final directions = FakeDirections();
    await _pumpHome(tester, directions);
    await _tapSecond(tester);
    expect(directions.destinations, [_second]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('avisa si no se pudo abrir Google Maps', (tester) async {
    await _pumpHome(tester, FakeDirections(opens: false));
    await _tapSecond(tester);
    expect(find.text('No se pudo abrir Google Maps.'), findsOneWidget);
  });
}
