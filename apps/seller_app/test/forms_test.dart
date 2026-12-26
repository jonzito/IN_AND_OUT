import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/modules/orders/orders_module.dart';
import 'package:seller_app/modules/photos/photos_module.dart';
import 'package:seller_app/modules/visits/queue_visits_service.dart';
import 'package:seller_app/modules/visits/visit_page.dart';
import 'package:seller_app/modules/visits/visits_module.dart';

import 'fakes.dart';

const _shop = LatLng(-2.170998, -79.922359);

const _form = CustomForm(
  id: 'f1',
  title: 'Estado de la percha',
  questions: [
    FormQuestion(
      id: 'q1',
      type: QuestionType.text,
      label: '¿Quién te atendió?',
      required: true,
    ),
    FormQuestion(id: 'q2', type: QuestionType.yesNo, label: '¿Hay stock?'),
    FormQuestion(
      id: 'q3',
      type: QuestionType.product,
      label: '¿Qué falta?',
      required: true,
    ),
    FormQuestion(id: 'q4', type: QuestionType.photo, label: 'Foto'),
    FormQuestion(
      id: 'q5',
      type: QuestionType.single,
      label: 'Zona',
      options: ['Norte', 'Sur'],
    ),
  ],
);

CompanyProductsCatalog _catalog(
  Map<String, String> phone, {
  Future<List<Product>?> Function()? fetch,
}) => CompanyProductsCatalog(
  fetch:
      fetch ??
      () async => const [
        Product(code: '100', name: 'SHAMPOO MANZANILLA 250ML'),
        Product(code: '205', name: 'JABON DE AVENA'),
      ],
  load: () async => phone['list'],
  save: (json) async => phone['list'] = json,
  remembered: memoryCatalog(),
);

void main() {
  late MemoryVisitStore store;
  late MemoryDocQueue queue;
  late FakeForms forms;
  late QueueVisitsService visits;
  var now = DateTime(2026, 12, 26, 10);
  final place = Place.create(
    sellerId: 'v1',
    name: 'Tienda Uno',
    ruc: '0912345678001',
    fix: GeoFix(position: _shop, accuracyMeters: 5, time: DateTime(2026)),
  );

  setUp(() async {
    now = DateTime(2026, 12, 26, 10);
    store = MemoryVisitStore();
    queue = MemoryDocQueue();
    forms = FakeForms([_form]);
    visits = QueueVisitsService(
      sellerId: 'v1',
      store: store,
      queue: queue,
      formsRepo: forms,
      clock: () => now,
    );
    await visits.checkIn(place: place, shiftId: 's1', fix: null);
  });

  CapturedPhoto picked(DateTime? at) => CapturedPhoto(
    jpeg: Uint8List.fromList([7]),
    capturedAt: at ?? now,
    exifAt: at,
    width: 1,
    height: 1,
  );
  List<Map<String, Object?>> sent(String collection) => [
    for (final d in queue.docs)
      if (d.collection == collection) d.data,
  ];

  test('se guarda en el celular y viaja al terminar la visita', () async {
    expect((await visits.forms()).single.progress, FormProgress.empty);
    now = now.add(const Duration(minutes: 5));
    final (_, photo) = await visits.addFormPhoto(
      picked(now),
      fromGallery: true,
    );
    await visits.saveForm(_form, {
      'q1': 'Ana',
      'q2': false,
      'q3': const [ProductAnswer(code: '100', name: 'SHAMPOO', quantity: 2)],
      'q4': [photo!],
    }, comment: 'volver el lunes');
    expect((await visits.forms()).single.progress, FormProgress.complete);
    expect((await visits.pending())!.forms, 0);
    expect(queue.docs, hasLength(1), reason: 'aún no se envía');

    now = now.add(const Duration(minutes: 5));
    await visits.finish();
    final visit = queue.docs.lastWhere((d) => d.collection == 'visits');
    expect(visit.data['forms'], [
      {'id': 'f1', 'title': 'Estado de la percha', 'state': 'complete'},
    ]);
    final answer = queue.docs.last;
    expect(answer.id, '${visit.id}_f1');
    final back = FormAnswer.fromMap(answer.data);
    expect(
      [for (final a in back.answers) a.text],
      ['Ana', 'No', '2 × 100 SHAMPOO', '1 foto'],
    );
    expect(back.comment, 'volver el lunes');
    expect(sent(Collections.formPhotos).single, {
      ...photo.toMap(),
      'sellerId': 'v1',
      'visitId': visit.id,
      'formId': 'f1',
      'questionId': 'q4',
      'jpg': 'Bw==',
    });
    expect(store.kv.keys.where((k) => k.startsWith('forms:')), isEmpty);
    expect(store.jpegs, isEmpty);
  });

  test('foto de galería de otro momento no entra', () async {
    final (result, photo) = await visits.addFormPhoto(
      picked(DateTime(2026, 12, 26, 9)),
      fromGallery: true,
    );
    expect(result, GalleryPhotoResult.outsideVisit);
    expect(photo, isNull);
    expect(store.jpegs, isEmpty);
  });

  test('sin llenar o a medias: se envía lo que hay y queda anotado', () async {
    forms.forms = [
      _form,
      _form.copyWith(id: 'f2', title: 'Otro'),
      _form.copyWith(id: 'f3', title: 'De otro local', placeIds: ['x']),
      _form.copyWith(id: 'f4', title: 'De otro vendedor', sellerIds: ['v2']),
    ];
    await visits.saveForm(_form, {'q1': 'Ana'});
    expect((await visits.pending())!.forms, 2);
    await visits.finish();
    final states = sent(Collections.visits).last['forms']! as List;
    expect(
      [for (final s in states) (s as Map)['state']],
      ['incomplete', 'empty'],
    );
    expect(sent(Collections.formAnswers).single['missing'], 1);
  });

  test('si cambia a mitad de la visita, sigue la versión empezada', () async {
    await visits.saveForm(_form, {'q1': 'Ana'});
    forms.forms = [
      _form.copyWith(questions: [_form.questions[1]]),
    ];
    expect((await visits.forms()).single.form.questions, hasLength(5));
    forms.forms = [];
    expect(await visits.forms(), hasLength(1));
  });

  test(
    'lista de la empresa: se descarga, queda sin internet y busca',
    () async {
      final phone = <String, String>{};
      final catalog = _catalog(phone);
      expect(await catalog.search('champu'), isEmpty);
      await catalog.refresh();
      expect((await catalog.search('champoo manza')).single.code, '100');

      final offline = _catalog(
        phone,
        fetch: () => throw StateError('sin señal'),
      );
      await expectLater(offline.refresh(), throwsStateError);
      expect((await offline.search('avna')).single.code, '205');
      expect((await offline.byCode('205'))!.name, 'JABON DE AVENA');
      await offline.remember([
        OrderLine.clean(code: 'z9', product: 'Nuevo', quantity: 1),
      ]);
      expect((await offline.byCode('z9'))!.name, 'Nuevo');
    },
  );

  testWidgets('llenar el formulario desde la visita', (tester) async {
    tester.view.physicalSize = const Size(1080, 4200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final catalog = _catalog({});
    await catalog.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: VisitPage(
          visits: visits,
          places: FakePlaces(),
          camera: FakeCamera(),
          gallery: FakeGallery(),
          location: FakeLocation(_shop),
          products: catalog,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sin llenar'), findsOneWidget);
    await tester.tap(find.text('Estado de la percha'));
    await tester.pumpAndSettle();
    expect(find.text('Listo (faltan 2)'), findsOneWidget);

    // Con respuestas pendientes avisa la primera vez.
    await tester.tap(find.text('Listo (faltan 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Falta responder'), findsNWidgets(2));

    await tester.enterText(find.byType(TextFormField).first, 'Ana');
    await tester.tap(find.text('No'));
    await tester.tap(find.text('Sur'));
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar producto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'champoo mansanilla');
    await tester.pumpAndSettle();
    await tester.tap(find.text('SHAMPOO MANZANILLA 250ML'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Cantidad'), '3');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Comentario'),
      'sin precio',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listo'));
    await tester.pumpAndSettle();
    expect(find.text('Completo'), findsOneWidget);

    final saved = (await visits.forms()).single;
    expect(saved.values['q2'], false);
    expect(saved.values['q5'], 'Sur');
    expect(saved.values['q4'], hasLength(1));
    final product = (saved.values['q3']! as List<ProductAnswer>).single;
    expect(product.toMap(), {
      'code': '100',
      'name': 'SHAMPOO MANZANILLA 250ML',
      'qty': 3,
      'comment': 'sin precio',
    });
  });

  testWidgets('pedido: buscar un producto llena la línea vacía', (
    tester,
  ) async {
    final catalog = _catalog({});
    await catalog.refresh();
    List<OrderLine>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: OrderPage(
          placeName: 'Tienda',
          initial: null,
          catalog: catalog,
          onSave: (lines, _) async => saved = lines,
          onRemove: () async {},
        ),
      ),
    );
    await tester.tap(find.text('Buscar producto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '205');
    await tester.pumpAndSettle();
    await tester.tap(find.text('JABON DE AVENA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar pedido'));
    await tester.pumpAndSettle();
    expect(saved!.single.code, '205');
    expect(saved!.single.product, 'JABON DE AVENA');
  });
}
