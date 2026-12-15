import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('panel: actividad nueva se lee igual en el celular', () {
    expect(VisitTask.validateTitle(' a '), isNotNull);
    expect(VisitTask.validateTitle('Revisar exhibición'), isNull);
    final doc = VisitTask.newDoc(
      title: '  Revisar   exhibición ',
      assignedTo: VisitTask.everyone,
      createdBy: 'admin1',
      at: DateTime.utc(2026, 12, 15),
      placeId: 'p1',
      everyVisit: true,
    );
    expect(doc['status'], 'pending');
    final t = VisitTask.fromMap('t1', doc);
    expect(t.title, 'Revisar exhibición');
    expect(t.placeId, 'p1');
    expect(t.everyVisit, isTrue);
    expect(t.required, isTrue);
    expect(t.done, isFalse);
    final general = VisitTask.newDoc(
      title: 'Cobrar',
      assignedTo: 'v1',
      createdBy: 'admin1',
      at: DateTime.utc(2026, 12, 15),
      required: false,
    );
    expect(general.containsKey('placeId'), isFalse);
    expect(VisitTask.fromMap('t2', general).required, isFalse);
  });

  final general = VisitTask.fromMap('t1', {
    'title': ' Revisar exhibición ',
    'assignedTo': 'all',
    'everyVisit': true,
  });
  final oneShop = VisitTask.fromMap('t2', {
    'title': 'Cobrar factura',
    'assignedTo': 'v1',
    'placeId': 'A',
  });
  final optional = VisitTask.fromMap('t3', {
    'title': 'Preguntar por la promo',
    'assignedTo': 'v1',
    'required': false,
  });
  final done = VisitTask.fromMap('t4', {
    'title': 'Ya hecha',
    'assignedTo': 'v1',
    'status': 'done',
  });

  test('lee el documento con valores por defecto', () {
    expect(general.title, 'Revisar exhibición');
    expect(general.everyVisit, isTrue);
    expect(general.required, isTrue);
    expect(oneShop.placeId, 'A');
    expect(oneShop.everyVisit, isFalse);
    expect(VisitTask.fromMap('x', {}).title, 'Actividad sin nombre');
  });

  test('a qué visitas aplica', () {
    expect(general.appliesTo('B'), isTrue);
    expect(oneShop.appliesTo('A'), isTrue);
    expect(oneShop.appliesTo('B'), isFalse);
    expect(done.appliesTo('A'), isFalse);
    expect(oneShop.markDone().appliesTo('A'), isFalse);
  });

  test('pendientes al salir: obligatorias sin hacer y fotos faltantes', () {
    final p = VisitPending.of(
      placeId: 'A',
      beforePhotos: 1,
      afterPhotos: 0,
      tasks: [general, oneShop, optional, done],
      doneIds: {'t1'},
    );
    expect(p.tasks.map((t) => t.id), ['t2']);
    expect(p.missingBefore, 0);
    expect(p.missingAfter, 1);
    expect(p.isEmpty, isFalse);
    expect(p.describe(), '1 actividad (Cobrar factura), fotos de después');
  });

  test('sin pendientes', () {
    final p = VisitPending.of(
      placeId: 'B',
      beforePhotos: 2,
      afterPhotos: 1,
      tasks: [oneShop, optional],
      doneIds: const {},
    );
    expect(p.isEmpty, isTrue);
  });

  test('la copia local se lee igual', () {
    final back = VisitTask.fromMap(oneShop.id, oneShop.toMap());
    expect(back.title, oneShop.title);
    expect(back.placeId, 'A');
    expect(back.done, isFalse);
  });

  test('Paso 8b: cuenta solo las programadas para ese local', () {
    final all = [general, oneShop, optional, done];
    expect(VisitTask.countFor('A', all), 1);
    expect(VisitTask.countFor('B', all), 0);
  });
}
