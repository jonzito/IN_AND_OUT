import '../config.dart';
import '../geo.dart';
import 'custom_form.dart';
import 'visit.dart';

/// Producto elegido en una pregunta de productos.
class ProductAnswer {
  const ProductAnswer({
    required this.code,
    required this.name,
    this.quantity,
    this.comment,
  });

  final String code;
  final String name;
  final int? quantity;
  final String? comment;

  Map<String, Object?> toMap() => {
    'code': code,
    'name': name,
    if (quantity != null) 'qty': quantity,
    if (comment != null) 'comment': comment,
  };

  factory ProductAnswer.fromMap(Map<String, Object?> m) => ProductAnswer(
    code: m['code'] as String? ?? '',
    name: m['name'] as String? ?? '',
    quantity: (m['qty'] as num?)?.toInt(),
    comment: m['comment'] as String?,
  );
}

/// Foto de una pregunta. La imagen va aparte: en el celular es un archivo y
/// en Firestore un documento de `formPhotos` con este mismo [id].
class FormPhoto {
  const FormPhoto({
    required this.id,
    required this.capturedAt,
    this.fix,
    this.fromGallery = false,
    this.noTime = false,
    this.hash,
  });

  final String id;
  final DateTime capturedAt;
  final GeoFix? fix;
  final bool fromGallery;

  /// De galería y sin hora de toma: [capturedAt] es cuando se agregó.
  final bool noTime;
  final String? hash;

  Map<String, Object?> toMap() => {
    'id': id,
    'capturedAt': capturedAt.toUtc().toIso8601String(),
    if (fix != null) ...fix!.toMap(),
    if (fromGallery) 'source': 'gallery',
    if (noTime) 'noTime': true,
    if (hash != null) 'hash': hash,
  };

  factory FormPhoto.fromMap(Map<String, Object?> m) {
    final at = DateTime.parse(m['capturedAt'] as String);
    return FormPhoto(
      id: m['id'] as String,
      capturedAt: at,
      fix: GeoFix.fromMap(m, at),
      fromGallery: m['source'] == 'gallery',
      noTime: m['noTime'] == true,
      hash: m['hash'] as String?,
    );
  }
}

/// Valor de cada pregunta (por id). Según el tipo: texto y una opción
/// `String`; número `num`; sí o no `bool`; varias opciones `List<String>`;
/// fecha `DateTime`; foto `List<FormPhoto>`; productos `List<ProductAnswer>`.
/// Una pregunta sin responder no está en el mapa.
typedef FormValues = Map<String, Object>;

/// Qué falta o está mal en la respuesta a [q], o null si está bien.
String? answerError(FormQuestion q, Object? value) {
  final empty = switch (value) {
    null => true,
    final String s => s.trim().isEmpty,
    final List<Object?> l => l.isEmpty,
    _ => false,
  };
  return empty && q.required ? 'Falta responder' : null;
}

/// Preguntas obligatorias de [form] que faltan en [values].
int missingAnswers(CustomForm form, FormValues values) =>
    form.questions.where((q) => answerError(q, values[q.id]) != null).length;

/// Respuesta con la pregunta copiada: si el formulario cambia después, lo
/// que ya se respondió se sigue leyendo igual.
class AnsweredQuestion {
  const AnsweredQuestion({
    required this.id,
    required this.type,
    required this.label,
    required this.value,
  });

  final String id;
  final QuestionType type;
  final String label;
  final Object value;

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type.name,
    'label': label,
    'value': encodeAnswer(value),
  };

  static AnsweredQuestion? fromMap(Map<String, Object?> m) {
    final type = QuestionType.values
        .where((t) => t.name == m['type'])
        .firstOrNull;
    final value = type == null ? null : decodeAnswer(type, m['value']);
    if (type == null || value == null) return null;
    return AnsweredQuestion(
      id: m['id'] as String,
      type: type,
      label: m['label'] as String? ?? '',
      value: value,
    );
  }

  List<ProductAnswer> get products => switch (value) {
    final List<ProductAnswer> l => l,
    _ => const [],
  };

  List<FormPhoto> get photos => switch (value) {
    final List<FormPhoto> l => l,
    _ => const [],
  };

  /// Respuesta en texto, para el panel y Excel.
  String get text => switch (value) {
    final bool b => b ? 'Sí' : 'No',
    final DateTime d => '${_two(d.day)}/${_two(d.month)}/${d.year}',
    final List<ProductAnswer> l => [
      for (final p in l)
        [
          if (p.quantity case final q?) '$q ×',
          '${p.code} ${p.name}',
          if (p.comment case final c?) '($c)',
        ].join(' '),
    ].join('; '),
    final List<FormPhoto> l => l.length == 1 ? '1 foto' : '${l.length} fotos',
    final List<Object?> l => l.join('; '),
    final v => '$v',
  };
}

String _two(int n) => n.toString().padLeft(2, '0');

/// Valor listo para guardar (JSON o Firestore).
Object encodeAnswer(Object value) => switch (value) {
  final DateTime d => '${d.year}-${_two(d.month)}-${_two(d.day)}',
  final List<ProductAnswer> l => [for (final p in l) p.toMap()],
  final List<FormPhoto> l => [for (final p in l) p.toMap()],
  _ => value,
};

/// Lee lo que guardó [encodeAnswer]. Null si no es del tipo esperado.
Object? decodeAnswer(QuestionType type, Object? raw) {
  List<Map<String, Object?>> maps(List<Object?> l) => [
    for (final m in l) (m as Map).cast<String, Object?>(),
  ];
  return switch ((type, raw)) {
    (QuestionType.text || QuestionType.single, final String s) => s,
    (QuestionType.number, final num n) => n,
    (QuestionType.yesNo, final bool b) => b,
    (QuestionType.multiple, final List<Object?> l) => [for (final x in l) '$x'],
    (QuestionType.date, final String s) => DateTime.tryParse(s),
    (QuestionType.photo, final List<Object?> l) => [
      for (final m in maps(l)) FormPhoto.fromMap(m),
    ],
    (QuestionType.product, final List<Object?> l) => [
      for (final m in maps(l)) ProductAnswer.fromMap(m),
    ],
    _ => null,
  };
}

/// Formulario respondido en una visita (colección `formAnswers`).
///
/// El id es `<visita>_<formulario>`: uno por visita, y reenviarlo no
/// duplica. Se guarda en el celular mientras la visita está abierta y viaja
/// al terminarla, aunque le falten respuestas ([missing]).
class FormAnswer {
  const FormAnswer({
    required this.visitId,
    required this.formId,
    required this.formTitle,
    required this.sellerId,
    required this.placeId,
    required this.placeName,
    required this.visitAt,
    required this.savedAt,
    required this.answers,
    this.missing = 0,
    this.comment,
  });

  factory FormAnswer.of({
    required Visit visit,
    required CustomForm form,
    required FormValues values,
    required DateTime savedAt,
    String? comment,
  }) => FormAnswer(
    visitId: visit.id,
    formId: form.id,
    formTitle: form.title,
    sellerId: visit.sellerId,
    placeId: visit.placeId,
    placeName: visit.placeName,
    visitAt: visit.checkInAt,
    savedAt: savedAt,
    answers: [
      for (final q in form.questions)
        if (values[q.id] case final v?)
          AnsweredQuestion(id: q.id, type: q.type, label: q.label, value: v),
    ],
    missing: missingAnswers(form, values),
    comment: comment,
  );

  final String visitId;
  final String formId;
  final String formTitle;
  final String sellerId;
  final String placeId;
  final String placeName;

  /// Hora de entrada de la visita (para buscar por día).
  final DateTime visitAt;

  /// Última vez que el vendedor lo guardó.
  final DateTime savedAt;
  final List<AnsweredQuestion> answers;

  /// Preguntas obligatorias sin responder.
  final int missing;
  final String? comment;

  String get id => '${visitId}_$formId';

  Map<String, Object?> toMap() => {
    'visitId': visitId,
    'formId': formId,
    'formTitle': formTitle,
    'sellerId': sellerId,
    'placeId': placeId,
    'placeName': placeName,
    'visitAt': visitAt.toUtc().toIso8601String(),
    'savedAt': savedAt.toUtc().toIso8601String(),
    'answers': [for (final a in answers) a.toMap()],
    'missing': missing,
    if (comment != null) 'comment': comment,
  };

  factory FormAnswer.fromMap(Map<String, Object?> m) => FormAnswer(
    visitId: m['visitId'] as String,
    formId: m['formId'] as String,
    formTitle: m['formTitle'] as String? ?? '',
    sellerId: m['sellerId'] as String,
    placeId: m['placeId'] as String? ?? '',
    placeName: m['placeName'] as String? ?? '',
    visitAt: DateTime.parse(m['visitAt'] as String),
    savedAt: DateTime.parse(m['savedAt'] as String),
    answers: [
      for (final a in (m['answers'] as List? ?? const []))
        ?AnsweredQuestion.fromMap((a as Map).cast<String, Object?>()),
    ],
    missing: (m['missing'] as num?)?.toInt() ?? 0,
    comment: m['comment'] as String?,
  );
}

/// Cómo quedó un formulario en una visita.
enum FormProgress { complete, incomplete, empty }

/// Resumen que viaja dentro de la visita (campo `forms`): con esto el panel
/// sabe qué faltó sin leer las respuestas.
class VisitFormStatus {
  const VisitFormStatus({
    required this.formId,
    required this.title,
    required this.state,
  });

  final String formId;
  final String title;
  final FormProgress state;

  Map<String, Object?> toMap() => {
    'id': formId,
    'title': title,
    'state': state.name,
  };

  static VisitFormStatus? fromMap(Map<String, Object?> m) {
    final state = FormProgress.values
        .where((s) => s.name == m['state'])
        .firstOrNull;
    return state == null
        ? null
        : VisitFormStatus(
            formId: m['id'] as String? ?? '',
            title: m['title'] as String? ?? '',
            state: state,
          );
  }
}

/// Texto del comentario listo para guardar (null si está vacío).
String? cleanFormComment(String? text) {
  final t = text?.trim() ?? '';
  if (t.isEmpty) return null;
  const max = AppConfig.formTextMaxLength;
  return t.length > max ? t.substring(0, max) : t;
}
