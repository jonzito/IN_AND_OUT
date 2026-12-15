import 'package:admin_panel/app.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

void main() {
  testWidgets('sin sesión muestra el login del panel', (tester) async {
    await tester.pumpWidget(
      AdminPanelApp(services: fakeServices(auth: FakeAuth())),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel del administrador'), findsOneWidget);
    expect(find.text('Entrar con Google'), findsOneWidget);
  });
}
