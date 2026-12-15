import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/app.dart';
import 'package:seller_app/modules/auth/auth_module.dart';

import 'fakes.dart';

/// Login falso para probar las pantallas sin conectarse a Firebase.
class FakeAuth implements AuthService {
  final _states = StreamController<AuthState>.broadcast();
  AuthState _current = const SignedOut();

  void emit(AuthState s) {
    _current = s;
    _states.add(s);
  }

  @override
  Stream<AuthState> watch() async* {
    yield _current;
    yield* _states.stream;
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> signOut() async => emit(const SignedOut());
}

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor Prueba',
  email: 'v@x.com',
  role: UserRole.seller,
);
const _admin = AppUser(
  id: 'a1',
  name: 'Admin Prueba',
  email: 'a@x.com',
  role: UserRole.admin,
);

void main() {
  testWidgets('sin sesión muestra el login', (tester) async {
    await tester.pumpWidget(
      SellerApp(
        auth: FakeAuth(),
        shiftFactory: FakeShiftService.new,
        fieldFactory: fakeField,
      ),
    );
    await tester.pump();
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Entrar con Google'), findsOneWidget);
  });

  testWidgets('el vendedor ve su jornada', (tester) async {
    final auth = FakeAuth()..emit(const SignedIn(_seller));
    await tester.pumpWidget(
      SellerApp(
        auth: auth,
        shiftFactory: FakeShiftService.new,
        fieldFactory: fakeField,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('in and out · Vendedor'), findsOneWidget);
    expect(find.text('Jornada no iniciada'), findsOneWidget);
  });

  testWidgets('el vendedor abre su ruta de hoy', (tester) async {
    final auth = FakeAuth()..emit(const SignedIn(_seller));
    await tester.pumpWidget(
      SellerApp(
        auth: auth,
        shiftFactory: FakeShiftService.new,
        fieldFactory: fakeField,
        openRouteStore: () async => FakeRouteStore(),
        showMapTiles: false,
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Ver mi ruta de hoy'));
    await tester.pumpAndSettle();
    expect(find.text('Mi ruta de hoy'), findsOneWidget);
    expect(find.textContaining('Aún no hay puntos'), findsOneWidget);
  });

  testWidgets('el administrador ve su pantalla', (tester) async {
    final auth = FakeAuth()..emit(const SignedIn(_admin));
    await tester.pumpWidget(
      SellerApp(
        auth: auth,
        shiftFactory: FakeShiftService.new,
        fieldFactory: fakeField,
      ),
    );
    await tester.pump();
    expect(find.text('in and out · Administrador'), findsOneWidget);
  });

  testWidgets('sin perfil no tiene acceso', (tester) async {
    final auth = FakeAuth()..emit(const NoAccess('intruso@gmail.com'));
    await tester.pumpWidget(
      SellerApp(
        auth: auth,
        shiftFactory: FakeShiftService.new,
        fieldFactory: fakeField,
      ),
    );
    await tester.pump();
    expect(find.textContaining('no tiene acceso'), findsOneWidget);
  });
}
