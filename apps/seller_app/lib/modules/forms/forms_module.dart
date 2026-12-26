import 'package:inout_core/inout_core.dart';

/// Contrato de los formularios armados en el panel.
abstract interface class FormsRepository {
  /// Trae los formularios activos y los guarda en el celular. Lanza un error
  /// si no hay señal (se sigue con la copia guardada).
  Future<void> download();

  /// Copia guardada en el celular.
  Future<List<CustomForm>> cached();
}

/// Un formulario de la visita abierta con lo que ya se respondió.
class VisitForm {
  const VisitForm({
    required this.form,
    this.values = const {},
    this.comment,
    this.savedAt,
  });

  final CustomForm form;
  final FormValues values;
  final String? comment;

  /// Última vez que se guardó (null = no se ha tocado).
  final DateTime? savedAt;

  bool get isEmpty => values.isEmpty && comment == null;
  int get missing => missingAnswers(form, values);

  FormProgress get progress => isEmpty
      ? FormProgress.empty
      : missing == 0
      ? FormProgress.complete
      : FormProgress.incomplete;

  VisitFormStatus get status =>
      VisitFormStatus(formId: form.id, title: form.title, state: progress);

  Map<String, Object?> toMap() => {
    'form': {'id': form.id, ...form.toMap()},
    'values': {for (final e in values.entries) e.key: encodeAnswer(e.value)},
    if (comment != null) 'comment': comment,
    if (savedAt != null) 'savedAt': savedAt!.toUtc().toIso8601String(),
  };

  factory VisitForm.fromMap(Map<String, Object?> m) {
    final f = (m['form'] as Map).cast<String, Object?>();
    final form = CustomForm.fromMap(f['id'] as String, f);
    final raw = (m['values'] as Map).cast<String, Object?>();
    return VisitForm(
      form: form,
      values: {
        for (final q in form.questions)
          if (raw[q.id] case final v?) q.id: ?decodeAnswer(q.type, v),
      },
      comment: m['comment'] as String?,
      savedAt: DateTime.tryParse(m['savedAt'] as String? ?? ''),
    );
  }
}
