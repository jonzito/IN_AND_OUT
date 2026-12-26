import '../config.dart';

/// Tipos de pregunta de un formulario.
enum QuestionType {
  text('Texto'),
  number('Número'),
  yesNo('Sí o no'),
  single('Una opción'),
  multiple('Varias opciones'),
  date('Fecha'),
  photo('Foto'),
  product('Productos');

  const QuestionType(this.label);
  final String label;

  bool get hasOptions => this == single || this == multiple;
}

/// Una pregunta de un formulario.
class FormQuestion {
  const FormQuestion({
    required this.id,
    required this.type,
    required this.label,
    this.required = false,
    this.options = const [],
  });

  /// No cambia aunque se edite el texto: une las respuestas viejas con las
  /// nuevas en una misma columna.
  final String id;
  final QuestionType type;
  final String label;
  final bool required;

  /// Solo para una opción o varias opciones.
  final List<String> options;

  FormQuestion copyWith({
    String? id,
    QuestionType? type,
    String? label,
    bool? required,
    List<String>? options,
  }) => FormQuestion(
    id: id ?? this.id,
    type: type ?? this.type,
    label: label ?? this.label,
    required: required ?? this.required,
    options: options ?? this.options,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type.name,
    'label': label,
    'required': required,
    if (type.hasOptions) 'options': options,
  };

  /// Null si es de un tipo que esta versión de la app no conoce.
  static FormQuestion? fromMap(Map<String, Object?> m) {
    final type = QuestionType.values
        .where((t) => t.name == m['type'])
        .firstOrNull;
    if (type == null) return null;
    return FormQuestion(
      id: m['id'] as String,
      type: type,
      label: m['label'] as String? ?? '',
      required: m['required'] == true,
      options: [for (final o in (m['options'] as List? ?? const [])) '$o'],
    );
  }
}

/// Formulario que arma el administrador en el panel (colección `forms`) y el
/// vendedor llena dentro de la visita.
class CustomForm {
  const CustomForm({
    required this.id,
    required this.title,
    required this.questions,
    this.sellerIds = const [],
    this.placeIds = const [],
    this.active = true,
    this.updatedAt,
  });

  final String id;
  final String title;
  final List<FormQuestion> questions;

  /// A qué vendedores les sale (vacío = a todos).
  final List<String> sellerIds;

  /// En qué locales sale (vacío = en todos).
  final List<String> placeIds;

  /// Apagado deja de salir en los celulares; sus respuestas se conservan.
  final bool active;
  final DateTime? updatedAt;

  static String newId(DateTime now) => 'f${now.millisecondsSinceEpoch}';

  bool appliesTo({required String sellerId, required String placeId}) =>
      active &&
      (sellerIds.isEmpty || sellerIds.contains(sellerId)) &&
      (placeIds.isEmpty || placeIds.contains(placeId));

  CustomForm copyWith({
    String? id,
    String? title,
    List<FormQuestion>? questions,
    List<String>? sellerIds,
    List<String>? placeIds,
    bool? active,
  }) => CustomForm(
    id: id ?? this.id,
    title: title ?? this.title,
    questions: questions ?? this.questions,
    sellerIds: sellerIds ?? this.sellerIds,
    placeIds: placeIds ?? this.placeIds,
    active: active ?? this.active,
    updatedAt: updatedAt,
  );

  /// Lo que falta para poder guardarlo, o null si está bien.
  String? get error {
    if (title.trim().isEmpty) return 'Escribe el nombre del formulario';
    if (title.length > AppConfig.formTitleMaxLength) {
      return 'Nombre muy largo (máx. ${AppConfig.formTitleMaxLength})';
    }
    if (questions.isEmpty) return 'Agrega al menos una pregunta';
    if (questions.length > AppConfig.formMaxQuestions) {
      return 'Máximo ${AppConfig.formMaxQuestions} preguntas';
    }
    for (final (i, q) in questions.indexed) {
      final n = 'Pregunta ${i + 1}';
      if (q.label.trim().isEmpty) return '$n: escribe la pregunta';
      if (q.label.length > AppConfig.formLabelMaxLength) {
        return '$n: muy larga (máx. ${AppConfig.formLabelMaxLength})';
      }
      if (!q.type.hasOptions) continue;
      final options = [for (final o in q.options) o.trim()];
      if (options.any((o) => o.isEmpty)) return '$n: hay una opción vacía';
      if (options.length < 2) return '$n: agrega al menos dos opciones';
      if (options.length > AppConfig.formMaxOptions) {
        return '$n: máximo ${AppConfig.formMaxOptions} opciones';
      }
      if (options.toSet().length != options.length) {
        return '$n: hay opciones repetidas';
      }
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'title': title.trim(),
    'questions': [
      for (final q in questions)
        q
            .copyWith(
              label: q.label.trim(),
              options: [for (final o in q.options) o.trim()],
            )
            .toMap(),
    ],
    'sellerIds': sellerIds,
    'placeIds': placeIds,
    'active': active,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  factory CustomForm.fromMap(String id, Map<String, Object?> m) {
    List<String> ids(Object? v) => [
      for (final x in (v as List? ?? const [])) '$x',
    ];
    return CustomForm(
      id: id,
      title: m['title'] as String? ?? '',
      questions: [
        for (final q in (m['questions'] as List? ?? const []))
          ?FormQuestion.fromMap((q as Map).cast<String, Object?>()),
      ],
      sellerIds: ids(m['sellerIds']),
      placeIds: ids(m['placeIds']),
      active: m['active'] != false,
      updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
    );
  }
}
