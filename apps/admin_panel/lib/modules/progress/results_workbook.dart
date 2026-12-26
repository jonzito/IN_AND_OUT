import 'package:inout_core/inout_core.dart';

import '../common/day_bar.dart';
import '../common/xlsx.dart';
import 'progress.dart';

/// Hojas del Excel de resultados.
///
/// [forms] son los formularios de hoy: dan el orden de las columnas. Las
/// preguntas que ya se quitaron siguen al final si alguien las respondió.
List<XlsxSheet> resultsWorkbook({
  required List<ProgressRow> rows,
  required List<FormAnswer> answers,
  required List<CustomForm> forms,
  required String Function(String sellerId) sellerName,
}) => [
  _progressSheet(rows, sellerName),
  ..._formSheets(answers, forms, sellerName),
  ?_productsSheet(answers, sellerName),
];

XlsxSheet _progressSheet(
  List<ProgressRow> rows,
  String Function(String) sellerName,
) => XlsxSheet('Avance', [
  const [
    'Fecha',
    'Vendedor',
    'Local',
    'En la ruta',
    'Estado',
    'Entrada',
    'Salida',
    'Minutos',
    'Fotos antes',
    'Fotos después',
    'Actividades hechas',
    'Actividades sin hacer',
    'Formularios completos',
    'Formularios',
    'Pedido (unidades)',
    'Falta',
    'Comentario',
  ],
  for (final r in rows)
    [
      r.day,
      sellerName(r.sellerId),
      r.placeName,
      r.planned ? 'Sí' : 'No',
      r.visit == null
          ? 'Sin visitar'
          : r.inProgress
          ? 'En curso'
          : r.isComplete
          ? 'Completo'
          : 'Incompleto',
      if (r.visit case final v?) ...[
        formatHour(v.start),
        v.end == null ? null : formatHour(v.end!),
        v.timeInPlace?.inMinutes,
        v.before,
        v.after,
        v.tasksDone.length,
        v.tasksPending.length,
        v.forms.where((f) => f.state == FormProgress.complete).length,
        v.forms.length,
        v.orderUnits,
      ] else
        for (var i = 0; i < 10; i++) null,
      r.missing.join(', '),
      r.visit?.visit.comment,
    ],
]);

List<Object?> _visitCells(FormAnswer a, String Function(String) sellerName) => [
  dayOf(a.visitAt.toLocal()),
  formatHour(a.visitAt),
  sellerName(a.sellerId),
  a.placeName,
];

const _visitTitles = ['Fecha', 'Hora', 'Vendedor', 'Local'];

Iterable<XlsxSheet> _formSheets(
  List<FormAnswer> answers,
  List<CustomForm> forms,
  String Function(String) sellerName,
) sync* {
  final byForm = <String, List<FormAnswer>>{};
  for (final a in answers) {
    (byForm[a.formId] ??= []).add(a);
  }
  final current = {for (final f in forms) f.id: f};
  for (final MapEntry(key: id, value: list) in byForm.entries) {
    // Pregunta -> título: primero las de hoy, en su orden; luego las viejas.
    final columns = <String, String>{
      for (final q in current[id]?.questions ?? const <FormQuestion>[])
        q.id: q.label,
    };
    for (final a in list) {
      for (final q in a.answers) {
        columns.putIfAbsent(q.id, () => q.label);
      }
    }
    yield XlsxSheet(current[id]?.title ?? list.last.formTitle, [
      [
        ..._visitTitles,
        ...columns.values,
        'Comentarios',
        'Respuestas que faltan',
        'Guardado',
      ],
      for (final a in list)
        [
          ..._visitCells(a, sellerName),
          for (final q in columns.keys)
            switch (a.answers.where((x) => x.id == q).firstOrNull) {
              null => null,
              AnsweredQuestion(value: final num n) => n,
              AnsweredQuestion(value: final DateTime d) => d,
              final x => x.text,
            },
          a.comment,
          a.missing,
          formatHour(a.savedAt),
        ],
    ]);
  }
}

XlsxSheet? _productsSheet(
  List<FormAnswer> answers,
  String Function(String) sellerName,
) {
  final rows = [
    for (final a in answers)
      for (final q in a.answers)
        for (final p in q.products)
          [
            ..._visitCells(a, sellerName),
            a.formTitle,
            q.label,
            p.code,
            p.name,
            p.quantity,
            p.comment,
          ],
  ];
  return rows.isEmpty
      ? null
      : XlsxSheet('Productos', [
          const [
            ..._visitTitles,
            'Formulario',
            'Pregunta',
            'Código',
            'Producto',
            'Cantidad',
            'Comentario',
          ],
          ...rows,
        ]);
}
