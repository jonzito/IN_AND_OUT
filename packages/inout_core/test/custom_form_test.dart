import 'dart:convert';

import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

FormQuestion _q(
  String id,
  QuestionType type, {
  bool required = false,
  List<String> options = const [],
}) => FormQuestion(
  id: id,
  type: type,
  label: 'Pregunta $id',
  required: required,
  options: options,
);

void main() {
  final form = CustomForm(
    id: 'f1',
    title: 'Percha',
    questions: [
      _q('a', QuestionType.text, required: true),
      _q('b', QuestionType.number),
      _q('c', QuestionType.yesNo, required: true),
      _q('d', QuestionType.multiple, options: ['x', 'y']),
      _q('e', QuestionType.date),
      _q('f', QuestionType.photo),
      _q('g', QuestionType.product),
      _q('h', QuestionType.single, options: ['1', '2']),
    ],
  );
  final visit = Visit(
    id: 'v1_1',
    sellerId: 'v1',
    shiftId: 's1',
    placeId: 'p1',
    placeName: 'Tienda',
    placePosition: const LatLng(0, 0),
    checkInAt: DateTime(2026, 12, 26, 10),
  );

  test('a quién y dónde le sale', () {
    bool applies(CustomForm f) => f.appliesTo(sellerId: 'v1', placeId: 'p1');
    expect(applies(form), isTrue);
    expect(applies(form.copyWith(sellerIds: ['v2'])), isFalse);
    expect(applies(form.copyWith(placeIds: ['p1', 'p2'])), isTrue);
    expect(applies(form.copyWith(placeIds: ['p2'])), isFalse);
    expect(applies(form.copyWith(active: false)), isFalse);
  });

  test('errores al armarlo', () {
    expect(form.error, isNull);
    expect(form.copyWith(title: ' ').error, contains('nombre'));
    expect(form.copyWith(questions: []).error, contains('al menos una'));
    CustomForm single(List<String> o) =>
        form.copyWith(questions: [_q('h', QuestionType.single, options: o)]);
    expect(single(['a']).error, contains('dos opciones'));
    expect(single(['a', 'a ']).error, contains('repetidas'));
    expect(single(['a', '']).error, contains('vacía'));
  });

  test('el formulario va y vuelve; un tipo desconocido se omite', () {
    final m = jsonDecode(jsonEncode(form.toMap())) as Map<String, Object?>;
    (m['questions'] as List).add({'id': 'z', 'type': 'firma', 'label': 'F'});
    final back = CustomForm.fromMap('f1', m);
    expect(back.questions, hasLength(8));
    expect(back.toMap(), form.toMap());
  });

  test('respuestas de todos los tipos van y vuelven', () {
    final values = <String, Object>{
      'a': 'hola',
      'b': 2.5,
      'c': false,
      'd': ['x', 'y'],
      'e': DateTime(2026, 1, 5),
      'f': [FormPhoto(id: 'ph1', capturedAt: DateTime.utc(2026))],
      'g': [
        const ProductAnswer(
          code: '100',
          name: 'Jabón',
          quantity: 3,
          comment: 'roto',
        ),
        const ProductAnswer(code: '200', name: 'Coco'),
      ],
      'h': '2',
    };
    final answer = FormAnswer.of(
      visit: visit,
      form: form,
      values: values,
      savedAt: DateTime(2026, 12, 26, 11),
    );
    expect(answer.id, 'v1_1_f1');
    expect(answer.missing, 0);
    final back = FormAnswer.fromMap(
      jsonDecode(jsonEncode(answer.toMap())) as Map<String, Object?>,
    );
    expect(
      [for (final a in back.answers) a.text],
      [
        'hola',
        '2.5',
        'No',
        'x; y',
        '05/01/2026',
        '1 foto',
        '3 × 100 Jabón (roto); 200 Coco',
        '2',
      ],
    );
    expect(back.toMap(), answer.toMap());
  });

  test('"No" cuenta como respuesta; lo obligatorio vacío falta', () {
    expect(missingAnswers(form, {'c': false}), 1);
    expect(missingAnswers(form, {'c': false, 'a': '  '}), 1);
    expect(missingAnswers(form, const {}), 2);
  });
}
