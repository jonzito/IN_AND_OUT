import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/modules/shift/shift_module.dart';
import 'package:seller_app/modules/shift/shift_panel.dart';
import 'package:seller_app/theme.dart';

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
      theme: appTheme(),
      home: Scaffold(
        body: SingleChildScrollView(child: ShiftPanel(service: service)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return service;
}

class _SlowStart extends FakeShiftService {
  _SlowStart() : super(_seller);
  int starts = 0;
  @override
  Future<void> start() async {
    starts++;
    await Future<void>.delayed(const Duration(seconds: 2));
    await super.start();
  }
}

class _DelayedRefresh extends FakeShiftService {
  _DelayedRefresh() : super(_seller);
  final delayedStatus = Completer<ShiftStatus>();
  bool delayNext = false;
  @override
  Future<ShiftStatus> load() {
    if (!delayNext) return super.load();
    delayNext = false;
    return delayedStatus.future;
  }
}

void main() {
  testWidgets('la lectura anterior al inicio no borra la jornada nueva', (
    tester,
  ) async {
    final service = _DelayedRefresh();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: ShiftPanel(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    service.delayNext = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(service.delayNext, isFalse);
    await tester.tap(find.text('Iniciar jornada'));
    await tester.pumpAndSettle();
    service.delayedStatus.complete(const ShiftStatus());
    await tester.pumpAndSettle();
    expect(find.text('Terminar jornada'), findsOne);
    expect(find.text('Iniciar jornada'), findsNothing);
  });
  testWidgets('un toque inicia una sola jornada aunque tarde el GPS', (
    tester,
  ) async {
    final service = _SlowStart();
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(body: ShiftPanel(service: service)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iniciar jornada'));
    await tester.pump();
    expect(find.text('Iniciando jornada…'), findsOne);
    expect(find.byType(LinearProgressIndicator), findsOne);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(service.starts, 1);
    expect(find.text('Terminar jornada'), findsOne);
  });
  for (final requirement in ShiftRequirement.values) {
    testWidgets(
      'sin jornada y con ${requirement.short} pendiente no ofrece terminar',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 740);
        addTearDown(tester.view.reset);
        final service = await _pump(tester, (s) => s.missing = [requirement]);
        expect(find.text('Jornada no iniciada'), findsOne);
        expect(find.text('Terminar jornada'), findsNothing);
        await tester.tap(find.text(requirement.label));
        await tester.pumpAndSettle();
        expect(service.shift, isNull);
        expect(find.text('Iniciar jornada'), findsOne);
        expect(find.text('Terminar jornada'), findsNothing);
      },
    );
  }

  testWidgets('cancelar el cierre mantiene la jornada y descarta el diálogo', (
    tester,
  ) async {
    final service = await _pump(tester);
    await tester.tap(find.text('Iniciar jornada'));
    await tester.pumpAndSettle();
    final original = service.shift;
    expect(original, isNotNull);
    await tester.tap(find.text('Terminar jornada'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(service.shift, same(original));
    expect(find.text('Terminar jornada'), findsOne);
  });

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
