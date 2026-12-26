import 'package:admin_panel/modules/common/xlsx.dart';
import 'package:admin_panel/modules/forms_builder/forms_admin_page.dart';
import 'package:admin_panel/modules/home_page.dart';
import 'package:admin_panel/modules/products_admin/products_admin_page.dart';
import 'package:admin_panel/modules/products_admin/products_admin_repository.dart';
import 'package:admin_panel/modules/progress/progress.dart';
import 'package:admin_panel/modules/progress/progress_page.dart';
import 'package:admin_panel/modules/progress/results_workbook.dart';
import 'package:admin_panel/modules/visits_report/visits_report_repository.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

final _day = DateTime(2026, 12, 26);
String _iso(int h, int m) =>
    DateTime(2026, 12, 26, h, m).toUtc().toIso8601String();

AdminVisit _visit(
  String placeId,
  int hour, {
  bool closed = true,
  int photos = 1,
  List<String> pending = const [],
  List<(String, FormProgress)> forms = const [],
}) => AdminVisit.fromMap('v1_$placeId$hour', {
  'sellerId': 'v1',
  'shiftId': 's1',
  'placeId': placeId,
  'placeName': 'Local $placeId',
  'placeLat': 0,
  'placeLng': 0,
  'checkInAt': _iso(hour, 0),
  if (closed) ...{
    'checkOutAt': _iso(hour, 30),
    'endReason': 'manual',
    'photos': {'before': photos, 'after': photos},
    'tasksPending': pending,
  },
  'forms': [
    for (final (id, state) in forms)
      VisitFormStatus(formId: id, title: 'Form $id', state: state).toMap(),
  ],
});

PlannedRoute _route(List<String> ids) => PlannedRoute(
  sellerId: 'v1',
  day: _day,
  stops: [
    for (final id in ids)
      PlannedStop(placeId: id, name: 'Local $id', position: const LatLng(0, 0)),
  ],
);

FormAnswer _answer(String visitId, List<AnsweredQuestion> answers) =>
    FormAnswer(
      visitId: visitId,
      formId: 'f1',
      formTitle: 'Percha',
      sellerId: 'v1',
      placeId: 'A',
      placeName: 'Local A',
      visitAt: DateTime(2026, 12, 26, 9),
      savedAt: DateTime(2026, 12, 26, 9, 20),
      answers: answers,
      comment: 'bien & <ok>',
    );

const _items = [
  CatalogItem(code: '1', name: 'JABON AVENA', brand: 'Uno', kind: 'PROPIA'),
  CatalogItem(code: '2', name: 'SHAMPOO COCO', brand: 'Dos', kind: 'CLIENTE'),
  CatalogItem(code: '3', name: 'CREMA COCO', brand: 'Dos', kind: 'CLIENTE'),
];

final _data = AdminData(
  admin: admin,
  places: [place('p1', 'Tienda Uno'), place('p2', 'Bodega Dos')],
  tasks: const [],
  users: const [admin, seller],
);

Future<void> _pump(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(1600, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: page)));
  await tester.pumpAndSettle();
}

void main() {
  group('Excel', () {
    test('lo que se escribe se vuelve a leer', () {
      final bytes = writeXlsx([
        XlsxSheet('A/B', [
          ['Código', 'Nombre', null, 'Cantidad'],
          ['007', 'Ñandú & <co> "x"', null, 2.5],
          ['8', ' con\nsalto ', DateTime(2026, 1, 2), 3],
        ]),
        const XlsxSheet('A B', [
          ['otra'],
        ]),
      ]);
      expect(readXlsx(bytes), [
        ['Código', 'Nombre', '', 'Cantidad'],
        ['007', 'Ñandú & <co> "x"', '', '2.5'],
        ['8', ' con\nsalto ', '46024', '3'],
      ]);
    });

    test('otro archivo se rechaza', () {
      expect(() => readXlsx(onePixelPng), throwsFormatException);
    });

    test('productos: títulos del sistema o escritos a mano', () {
      final a = catalogFromRows([
        ['T[CodeBars]', 'T[MARCA_NOMBRE]', 'T[ItemCode]', 'T[ItemName]'],
        ['779', 'Uno', ' 12-a ', 'JABON   AVENA'],
        ['', '', '', ''],
        ['', '', '12-A', 'REPETIDO'],
        ['', '', '13', ''],
      ]);
      expect(a.skipped, 2);
      expect(a.items.single.toMap(), {
        'code': '12-A',
        'name': 'JABON AVENA',
        'barcode': '779',
        'brand': 'Uno',
      });
      final b = catalogFromRows([
        ['Código', 'Descripción'],
        ['1', 'X'],
      ]);
      expect(b.items.single.name, 'X');
      expect(
        () => catalogFromRows([
          ['Producto'],
          ['X'],
        ]),
        throwsFormatException,
      );
    });
  });

  testWidgets('subir productos conserva los ocultos', (tester) async {
    final products = FakeProducts([
      _items[0],
      _items[1].withHidden(true),
      _items[2],
    ]);
    final files = FakeFiles()
      ..toOpen = writeXlsx([
        const XlsxSheet('Hoja1', [
          ['ItemCode', 'ItemName'],
          ['1', 'JABON AVENA'],
          ['2', 'SHAMPOO COCO'],
          ['9', 'NUEVO'],
        ]),
      ]);
    await _pump(
      tester,
      ProductsAdminPage(
        services: fakeServices(products: products, files: files),
        data: _data,
      ),
    );
    await tester.tap(find.text('Subir Excel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 nuevos y 1 que ya no'), findsOneWidget);
    await tester.tap(find.text('Subir'));
    await tester.pumpAndSettle();
    expect([for (final p in products.items) p.code], ['1', '2', '9']);
    expect([for (final p in products.items) p.hidden], [false, true, false]);
  });

  testWidgets('filtrar productos y ocultarlos al vendedor', (tester) async {
    final products = FakeProducts(_items);
    await _pump(
      tester,
      ProductsAdminPage(
        services: fakeServices(products: products),
        data: _data,
      ),
    );
    await tester.enterText(find.byType(TextField), 'champoo');
    await tester.pumpAndSettle();
    expect(find.text('SHAMPOO COCO'), findsOneWidget);
    expect(find.text('CREMA COCO'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tipo: todos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CLIENTE').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('2 de 3 productos'), findsOneWidget);
    await tester.tap(find.text('Ocultar estos al vendedor'));
    await tester.pumpAndSettle();
    expect([for (final p in products.items) p.hidden], [false, true, true]);
  });

  group('formularios', () {
    testWidgets('crear uno, ordenar arrastrando y elegir local', (
      tester,
    ) async {
      final forms = FakeForms();
      await _pump(
        tester,
        FormsAdminPage(
          services: fakeServices(forms: forms),
          data: _data,
        ),
      );
      await tester.tap(find.text('Nuevo formulario'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('formTitle')), 'Percha');
      await tester.tap(find.byKey(const Key('add_single')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_product')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('question0')), '¿Hay stock?');
      await tester.enterText(find.byKey(const Key('question1')), '¿Qué falta?');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.textContaining('al menos dos opciones'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('options0')),
        'Sí\n\n No \nPoco',
      );
      await tester.pump();
      await tester.tap(find.text('Obligatoria').first);

      // Arrastra la segunda pregunta por encima de la primera.
      final drag = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.drag_indicator).last),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(const Duration(milliseconds: 100));
      for (var i = 0; i < 12; i++) {
        await drag.moveBy(const Offset(0, -30));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await drag.up();
      await tester.pumpAndSettle();

      await tester.tap(find.text('En qué locales sale'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bodega Dos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final f = forms.forms.single;
      expect(f.title, 'Percha');
      expect(f.placeIds, ['p2']);
      expect(
        [for (final q in f.questions) (q.label, q.type)],
        [
          ('¿Qué falta?', QuestionType.product),
          ('¿Hay stock?', QuestionType.single),
        ],
      );
      expect(f.questions.last.options, ['Sí', 'No', 'Poco']);
      expect(f.questions.last.required, isTrue);
      expect(find.textContaining('2 preguntas · 1 local'), findsOneWidget);
    });

    testWidgets('cambiar el tipo crea otra pregunta; el texto no', (
      tester,
    ) async {
      final forms = FakeForms([
        const CustomForm(
          id: 'f1',
          title: 'Percha',
          questions: [
            FormQuestion(id: 'a', type: QuestionType.text, label: 'Uno'),
            FormQuestion(id: 'b', type: QuestionType.text, label: 'Dos'),
          ],
        ),
      ]);
      await _pump(
        tester,
        FormsAdminPage(
          services: fakeServices(forms: forms),
          data: _data,
        ),
      );
      await tester.tap(find.byTooltip('Duplicar'));
      await tester.pumpAndSettle();
      expect(forms.forms.last.title, 'Percha (copia)');
      expect(forms.forms.last.active, isFalse);

      await tester.tap(find.text('Percha'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('question0')), 'Uno nuevo');
      await tester.tap(find.byType(DropdownButton<QuestionType>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Número').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final q = forms.forms.first.questions;
      expect((q[0].id, q[0].label), ('a', 'Uno nuevo'));
      expect(q[1].id, isNot('b'));
      expect((q[1].type, q[1].label), (QuestionType.number, 'Dos'));
    });
  });

  group('avance', () {
    test('ruta, fuera de ruta, repetidas y lo que falta', () {
      final rows = progressOfDay(
        day: _day,
        routes: [
          _route(['A', 'B', 'C']),
        ],
        visits: [
          _visit('X', 12),
          _visit('A', 15, photos: 0, pending: ['t1', 't2']),
          _visit('A', 9, forms: [('1', FormProgress.complete)]),
          _visit(
            'C',
            10,
            forms: [('1', FormProgress.incomplete), ('2', FormProgress.empty)],
          ),
          _visit('Y', 16, closed: false, photos: 0),
        ],
      );
      expect(
        [for (final r in rows) (r.placeId, r.planned, r.missing.join('|'))],
        [
          ('A', true, ''),
          ('A', true, 'Fotos de antes|Fotos de después|2 actividades'),
          ('B', true, 'Visita'),
          ('C', true, 'Form 1 (incompleto)|Form 2'),
          ('X', false, ''),
          ('Y', false, ''),
        ],
      );
      expect(
        [for (final r in rows) r.isComplete],
        [true, false, false, false, true, false],
      );
    });

    test('Excel: una columna por pregunta y productos aparte', () {
      const text = QuestionType.text;
      final sheets = resultsWorkbook(
        rows: progressOfDay(day: _day, routes: const [], visits: const []),
        answers: [
          _answer('v1_1', const [
            AnsweredQuestion(id: 'vieja', type: text, label: 'V', value: 'x'),
            AnsweredQuestion(id: 'a', type: text, label: 'Antes', value: 'y'),
          ]),
          _answer('v1_2', const [
            AnsweredQuestion(
              id: 'b',
              type: QuestionType.product,
              label: '¿Qué falta?',
              value: [
                ProductAnswer(code: '1', name: 'JABON', quantity: 2),
                ProductAnswer(code: '2', name: 'COCO', comment: 'roto'),
              ],
            ),
          ]),
        ],
        forms: const [
          CustomForm(
            id: 'f1',
            title: 'Percha',
            questions: [
              FormQuestion(
                id: 'b',
                type: QuestionType.product,
                label: '¿Qué falta?',
              ),
              FormQuestion(id: 'a', type: text, label: 'Ahora'),
            ],
          ),
        ],
        sellerName: (_) => 'Ana',
      );
      expect(
        [for (final s in sheets) s.name],
        ['Avance', 'Percha', 'Productos'],
      );
      expect(sheets[1].rows.first.sublist(4, 7), ['¿Qué falta?', 'Ahora', 'V']);
      expect(sheets[1].rows[1].sublist(4, 7), [null, 'y', 'x']);
      expect(sheets[1].rows[2][4], '2 × 1 JABON; 2 COCO (roto)');
      expect(sheets[2].rows.skip(1).map((r) => r.sublist(6)), [
        ['1', 'JABON', 2, null],
        ['2', 'COCO', null, 'roto'],
      ]);
      for (final s in sheets) {
        expect({for (final r in s.rows) r.length}, hasLength(1));
      }
    });

    testWidgets('la tabla resalta lo que falta y abre la visita', (
      tester,
    ) async {
      final visit = _visit('A', 9, forms: [('f1', FormProgress.complete)]);
      final visits = FakeVisits()..byDay[_day] = [visit];
      final planned = FakePlanned();
      final route = _route(['A', 'B']);
      planned.routes[route.id] = route;
      final files = FakeFiles();
      final services = fakeServices(
        visits: visits,
        planned: planned,
        files: files,
        answers: FakeAnswers([
          _answer(visit.id, [
            const AnsweredQuestion(
              id: 'a',
              type: QuestionType.text,
              label: '¿Quién atendió?',
              value: 'Rosa',
            ),
            AnsweredQuestion(
              id: 'b',
              type: QuestionType.photo,
              label: 'Foto',
              value: [FormPhoto(id: 'ph', capturedAt: _day)],
            ),
          ]),
        ]),
      );
      await _pump(
        tester,
        ProgressPage(services: services, data: _data, today: _day),
      );
      expect(
        find.text('1 completos · 0 incompletos · 1 sin visitar'),
        findsOneWidget,
      );
      expect(find.text('1 de 1'), findsOneWidget);
      await tester.tap(find.text('Ver'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Rosa'), findsOneWidget);
      expect(find.text('Form f1 · completo'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Descargar Excel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descargar'));
      await tester.pumpAndSettle();
      final rows = readXlsx(files.saved['avance-2026-12-26.xlsx']!);
      expect(rows, hasLength(3));
      expect(rows[2][4], 'Sin visitar');

      await tester.tap(find.text('Solo lo que falta'));
      await tester.pumpAndSettle();
      expect(find.text('Local A'), findsNothing);
      expect(find.text('Local B'), findsOneWidget);
    });
  });
}
