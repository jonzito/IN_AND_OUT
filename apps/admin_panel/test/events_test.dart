import 'dart:async';

import 'package:admin_panel/app.dart';
import 'package:admin_panel/modules/events/events.dart';
import 'package:admin_panel/modules/events/events_page.dart';
import 'package:admin_panel/modules/events/firestore_events_source.dart';
import 'package:admin_panel/modules/home_page.dart';
import 'package:admin_panel/modules/orders_admin/orders_admin_repository.dart';
import 'package:admin_panel/modules/visits_report/visits_report_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

final today = DateTime(2026, 12, 16);
final tomorrow = DateTime(2026, 12, 17);
DateTime at(int h, int m) => DateTime(2026, 12, 16, h, m);
String iso(DateTime t) => t.toUtc().toIso8601String();

const juanita = AppUser(
  id: 'v2',
  name: 'Juanita',
  email: 'v2@x.com',
  role: UserRole.seller,
);

AdminVisit visit(
  String id, {
  String sellerId = 'v1',
  String placeId = 'p1',
  String placeName = 'Tienda Uno',
  required DateTime checkIn,
  DateTime? checkOut,
  List<String> flags = const [],
  String endReason = 'manual',
  int photos = 0,
  List<String> done = const [],
  List<String> pending = const [],
}) => AdminVisit.fromMap(id, {
  'sellerId': sellerId,
  'shiftId': 's1',
  'placeId': placeId,
  'placeName': placeName,
  'placeLat': -2.17,
  'placeLng': -79.92,
  'checkInAt': iso(checkIn),
  if (checkOut != null) ...{
    'checkOutAt': iso(checkOut),
    'endReason': endReason,
    'photos': {'before': photos, 'after': photos},
    'flags': flags,
    'tasksDone': done,
    'tasksPending': pending,
  },
});

AdminOrder order(String id, DateTime saved, {String? comment}) =>
    AdminOrder.fromMap(id, {
      'sellerId': 'v1',
      'visitId': id,
      'shiftId': 's1',
      'placeId': 'p1',
      'placeName': 'Tienda Uno',
      'lines': [
        {'code': 'A1', 'product': 'Arroz', 'qty': 3},
      ],
      'comment': ?comment,
      'createdAt': iso(saved),
      'savedAt': iso(saved),
    });

final input = EventsInput(
  documents: 5,
  shifts: [
    Shift(
      id: 's1',
      sellerId: 'v1',
      startedAt: at(8, 0),
      autoCloseAt: at(20, 0),
      endedAt: at(17, 30),
      endReason: ShiftEndReason.manual,
      startBattery: 90,
      endBattery: 40,
      meters: 12340,
    ),
  ],
  visits: [
    visit(
      'a',
      checkIn: at(9, 0),
      checkOut: at(9, 30),
      photos: 2,
      flags: ['tooShort'],
      done: ['t1'],
      pending: ['t2'],
    ),
    visit(
      'b',
      sellerId: 'v2',
      placeId: 'p2',
      placeName: 'Bodega Dos',
      checkIn: at(10, 0),
    ),
  ],
  orders: [order('a', at(9, 20))],
);

String name(String id) => id == 'v2' ? 'Juanita' : 'Vendedor Uno';

List<PanelEvent> events([EventsInput? i]) => sortEvents(
  buildEvents(i ?? input, from: today, to: tomorrow, taskTitle: (id) => id),
  newest: false,
);

AdminData data() => AdminData(
  admin: admin,
  places: [place('p1', 'Tienda Uno'), place('p2', 'Bodega Dos')],
  tasks: const [],
  users: const [admin, seller, juanita],
);

Future<void> wide(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> pumpPage(WidgetTester tester, FakeEvents source) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: EventsPage(
          services: fakeServices(events: source),
          data: data(),
          today: at(18, 0),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder tile(String text) =>
    find.descendant(of: find.byType(ListTile), matching: find.text(text));

void main() {
  group('eventos', () {
    test('salen en orden, y a la misma hora la salida va al final', () {
      final list = events();
      expect(
        [for (final e in list) e.kind],
        [
          EventKind.shiftStart,
          EventKind.visitIn,
          EventKind.order,
          EventKind.photos,
          EventKind.tasks,
          EventKind.visitOut,
          EventKind.visitIn,
          EventKind.shiftEnd,
        ],
      );
      expect(list.last.detail, '9 h 30 min · 12.3 km · batería 40 %');
      expect(list[3].detail, '4 fotos (antes 2, después 2)');
      expect(list[4].detail, 'hizo: t1 · sin hacer: t2');
      expect(list[6].detail, 'visita en curso');
      expect(
        [for (final e in sortEvents(list)) e.kind],
        [for (final e in list.reversed) e.kind],
      );
    });

    test('las marcas de la visita se cuentan una sola vez', () {
      final flagged = events().where((e) => e.flags.isNotEmpty).toList();
      expect(flagged.single.kind, EventKind.visitOut);
      expect(flagged.single.flags, ['Visita muy corta']);
    });

    test('"solo pasó" es un solo evento', () {
      final list = events(
        EventsInput(
          visits: [
            visit(
              'x',
              checkIn: at(9, 0),
              checkOut: at(9, 3),
              endReason: 'passedBy',
            ),
          ],
        ),
      );
      expect(list.single.kind, EventKind.passedBy);
    });

    test('locales registrados: solo los del período', () {
      final p = place('p1', 'Tienda Uno'); // 15/12 15:00 UTC
      List<PanelEvent> on(DateTime from, DateTime to) =>
          buildEvents(const EventsInput(), from: from, to: to, places: [p]);
      expect(on(today, tomorrow), isEmpty);
      final e = on(DateTime(2026, 12, 14), today).single;
      expect(e.kind, EventKind.placeCreated);
      expect(e.sellerId, 'v1');
    });

    test('filtros', () {
      int count(EventFilter f) => f.apply(events(), name).length;
      expect(count(const EventFilter()), 8);
      expect(count(const EventFilter(sellerId: 'v2')), 1);
      expect(count(const EventFilter(placeId: 'p1')), 5);
      expect(count(const EventFilter(kinds: {EventKind.order})), 1);
      expect(count(const EventFilter(onlyFlagged: true)), 1);
      expect(count(const EventFilter(query: 'BODEGA')), 1);
      expect(count(const EventFilter(query: 'bateria')), 2);
    });

    test('grupos por vendedor, local, tipo, día y hora', () {
      List<String> titles(EventGroup g) => [
        for (final s in groupEvents(events(), g, name))
          '${s.title} ${s.events.length}',
      ];
      expect(titles(EventGroup.seller), ['Juanita 1', 'Vendedor Uno 7']);
      expect(titles(EventGroup.place), [
        'Bodega Dos 1',
        'Tienda Uno 5',
        'Sin local 2',
      ]);
      expect(titles(EventGroup.kind).first, 'Inicio de jornada 1');
      expect(titles(EventGroup.day), ['16/12/2026 8']);
      expect(titles(EventGroup.hour), [
        '08:00 1',
        '09:00 5',
        '10:00 1',
        '17:00 1',
      ]);
    });

    test('Excel: un comentario no se vuelve fórmula ni parte la fila', () {
      final tsv = eventsToTsv([
        PanelEvent(
          kind: EventKind.visitOut,
          at: at(9, 0),
          sellerId: 'v1',
          placeName: '=1+1',
          detail: 'a\tb\nc',
        ),
      ], name);
      final row = tsv.trim().split('\n').last.split('\t');
      expect(row, [
        '16/12/2026',
        '09:00',
        'Vendedor Uno',
        'Salida del local',
        "'=1+1",
        'a b c',
      ]);
    });
  });

  test('junta las tres consultas y deja de escuchar al cancelar', () async {
    final s = StreamController<EventDocs<Shift>>();
    final v = StreamController<EventDocs<AdminVisit>>();
    final o = StreamController<EventDocs<AdminOrder>>();
    final got = <EventsInput>[];
    final sub = combineEventDocs(s.stream, v.stream, o.stream).listen(got.add);
    s.add(EventDocs(input.shifts, documents: 1));
    v.add(EventDocs(input.visits, documents: 2));
    await pumpEventQueue();
    expect(got, isEmpty);
    o.add(EventDocs(input.orders, documents: 1, truncated: true));
    await pumpEventQueue();
    expect(got.single.documents, 4);
    expect(got.single.truncated, isTrue);
    v.add(const EventDocs([], documents: 0));
    await pumpEventQueue();
    expect(got.last.visits, isEmpty);
    expect(got.last.shifts, hasLength(1));
    await sub.cancel();
    expect(s.hasListener || v.hasListener || o.hasListener, isFalse);
  });

  group('pantalla', () {
    testWidgets('agrupa por vendedor y cambia a local y tipo', (tester) async {
      await wide(tester);
      final source = FakeEvents(input);
      await pumpPage(tester, source);
      expect(source.asked.single, (today, tomorrow));
      expect(
        find.text('8 eventos · 1 con marcas · 5 lecturas de la cuota diaria'),
        findsOneWidget,
      );
      expect(find.text('7 eventos · 1 con marcas'), findsOneWidget);
      expect(find.text('Visita muy corta'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('group')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Local').last);
      await tester.pumpAndSettle();
      expect(find.text('Sin local'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('subgroup')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vendedor').last);
      await tester.pumpAndSettle();
      expect(find.text('5 eventos · 1 con marcas'), findsNWidgets(2));

      await tester.tap(find.text('Cerrar grupos'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNothing);
      await tester.tap(find.text('Sin local'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(2));
      // Cambiar la vista no vuelve a leer la base.
      expect(source.asked, hasLength(1));
    });

    testWidgets('filtra por tipo y abre el pedido y la visita', (tester) async {
      await wide(tester);
      await pumpPage(tester, FakeEvents(input));
      await tester.tap(find.widgetWithText(FilterChip, 'Pedido'));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget);
      await tester.tap(tile('Pedido · Vendedor Uno · Tienda Uno'));
      await tester.pumpAndSettle();
      expect(find.text('Arroz'), findsOneWidget);
      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilterChip, 'Pedido'));
      await tester.pumpAndSettle();
      await tester.tap(tile('Salida del local · Vendedor Uno · Tienda Uno'));
      await tester.pumpAndSettle();
      expect(find.text('Tienda Uno · Vendedor Uno'), findsOneWidget);
    });

    testWidgets('7 días lee el rango; 30 días pide confirmación', (
      tester,
    ) async {
      await wide(tester);
      final source = FakeEvents(input);
      await pumpPage(tester, source);
      await tester.tap(find.text('7 días'));
      await tester.pumpAndSettle();
      expect(source.asked.last, (DateTime(2026, 12, 10), tomorrow));
      await tester.tap(find.text('30 días'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(source.asked, hasLength(2));
    });

    testWidgets('cabe en una pantalla angosta', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpPage(tester, FakeEvents(input));
      expect(tester.takeException(), isNull);
      expect(find.text('Eventos'), findsOneWidget);
    });

    testWidgets('está en el menú', (tester) async {
      await wide(tester);
      await tester.pumpWidget(AdminPanelApp(services: fakeServices()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Eventos'));
      await tester.pumpAndSettle();
      expect(find.text('No hay eventos en estas fechas.'), findsOneWidget);
    });
  });
}
