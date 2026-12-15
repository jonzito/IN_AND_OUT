import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/modules/shift/shift_module.dart';
import 'package:seller_app/modules/shift/shift_panel.dart';

import 'fakes.dart';

const _seller = AppUser(
  id: 'v1',
  name: 'Vendedor',
  email: 'v@x.com',
  role: UserRole.seller,
);

Future<FakeShiftService> _pump(
  WidgetTester tester, [
  void Function(FakeShiftService)? setup,
]) async {
  final service = FakeShiftService(_seller);
  setup?.call(service);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: ShiftPanel(service: service)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

void main() {
  testWidgets('pide los permisos uno por uno y luego deja iniciar', (
    tester,
  ) async {
    await _pump(tester, (s) {
      s.missing = [
        ShiftRequirement.notifications,
        ShiftRequirement.batteryUnrestricted,
      ];
    });
    expect(find.text('Falta: Notificaciones · Batería'), findsOne);
    expect(find.text('Iniciar jornada'), findsNothing);

    await tester.tap(find.text(ShiftRequirement.notifications.label));
    await tester.pumpAndSettle();
    expect(find.text('Falta: Batería'), findsOne);

    await tester.tap(find.text(ShiftRequirement.batteryUnrestricted.label));
    await tester.pumpAndSettle();
    expect(find.textContaining('Falta:'), findsNothing);
    expect(find.text('Iniciar jornada'), findsOne);
  });

  testWidgets('iniciar y terminar jornada', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Iniciar jornada'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jornada activa desde'), findsOne);
    expect(find.textContaining('Cierre automático'), findsOne);

    await tester.tap(find.text('Terminar jornada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminar'));
    await tester.pumpAndSettle();
    expect(find.text('Jornada no iniciada'), findsOne);
    expect(find.textContaining('Todo fue enviado'), findsOne);
  });

  testWidgets('avisa si quedan datos sin enviar al terminar', (tester) async {
    await _pump(tester, (s) {
      s.shift = Shift.start(sellerId: 'v1', now: DateTime(2026, 12, 15, 8));
      s.pendingAfterEnd = 7;
    });
    await tester.tap(find.text('Terminar jornada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terminar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Quedan 7 datos'), findsOne);
    expect(find.text('Enviar ahora'), findsOne);
  });
}
