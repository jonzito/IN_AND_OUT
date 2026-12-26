import '../config.dart';

/// Paso 8: actividad precargada por el administrador (colección `tasks`).
///
/// Hasta que exista el panel (Paso 10) se crean a mano en la consola de
/// Firebase. Campos del documento:
///
/// - `assignedTo`: uid del vendedor, o `all` para todos los vendedores.
/// - `title`: lo que debe hacer ("Revisar exhibición", "Cobrar factura").
/// - `placeId` (opcional): solo en ese local. Sin él, en cualquier local.
/// - `everyVisit` (opcional, `true`/`false`): se repite en CADA visita
///   (por ejemplo "Revisar fechas de vencimiento"). Si es `false`, es una
///   sola vez: al hacerla queda terminada para siempre.
/// - `required` (opcional, por defecto `true`): si falta, avisa al salir.
/// - `status`: `pending` (la crea así el administrador) o `done`.
class VisitTask {
  const VisitTask({
    required this.id,
    required this.title,
    required this.assignedTo,
    this.placeId,
    this.everyVisit = false,
    this.required = true,
    this.done = false,
  });

  /// Valor de `assignedTo` para las actividades de todos los vendedores.
  static const everyone = 'all';

  final String id;
  final String title;
  final String assignedTo;
  final String? placeId;
  final bool everyVisit;
  final bool required;

  /// Una actividad de una sola vez ya hecha (en este celular o en el panel).
  final bool done;

  /// Se muestra en la visita a [visitPlaceId].
  bool appliesTo(String visitPlaceId) =>
      !done && (placeId == null || placeId == visitPlaceId);

  /// Paso 8b: actividades PROGRAMADAS para un local (las que el
  /// administrador le puso a ese local). Las generales (sin local) no
  /// cuentan: un local sin actividades propias se muestra en gris.
  static int countFor(String placeId, Iterable<VisitTask> tasks) =>
      tasks.where((t) => !t.done && t.placeId == placeId).length;

  VisitTask markDone() => VisitTask(
    id: id,
    title: title,
    assignedTo: assignedTo,
    placeId: placeId,
    everyVisit: everyVisit,
    required: required,
    done: true,
  );

  factory VisitTask.fromMap(String id, Map<String, Object?> m) {
    final title = (m['title'] as String?)?.trim();
    return VisitTask(
      id: id,
      title: title == null || title.isEmpty ? 'Actividad sin nombre' : title,
      assignedTo: m['assignedTo'] as String? ?? '',
      placeId: switch (m['placeId']) {
        final String s when s.trim().isNotEmpty => s.trim(),
        _ => null,
      },
      everyVisit: m['everyVisit'] == true,
      required: m['required'] != false,
      done: m['status'] == 'done',
    );
  }

  /// Copia para guardar en el celular (trabajar sin señal).
  Map<String, Object?> toMap() => {
    'title': title,
    'assignedTo': assignedTo,
    if (placeId != null) 'placeId': placeId,
    'everyVisit': everyVisit,
    'required': required,
    'status': done ? 'done' : 'pending',
  };

  /// Panel: revisa el título de una actividad nueva. Devuelve el error a
  /// mostrar o null si está bien.
  static String? validateTitle(String input) {
    final t = input.trim();
    if (t.length < 3) return 'Escribe qué debe hacer el vendedor';
    if (t.length > 120) return 'Máximo 120 letras';
    return null;
  }

  /// Panel: documento de una actividad nueva (colección `tasks`).
  /// [placeId] null = en cualquier local; [assignedTo] = uid o [everyone].
  static Map<String, Object?> newDoc({
    required String title,
    required String assignedTo,
    required String createdBy,
    required DateTime at,
    String? placeId,
    bool everyVisit = false,
    bool required = true,
  }) => {
    'title': title.trim().replaceAll(RegExp(r'\s+'), ' '),
    'assignedTo': assignedTo,
    'placeId': ?placeId,
    'everyVisit': everyVisit,
    'required': required,
    'status': 'pending',
    'createdBy': createdBy,
    'createdAt': at.toUtc().toIso8601String(),
  };

  /// Lo que el vendedor envía al terminar una actividad de una sola vez.
  /// Las reglas solo le dejan cambiar estos campos.
  static Map<String, Object?> doneUpdate({
    required DateTime at,
    required String visitId,
  }) => {
    'status': 'done',
    'doneAt': at.toUtc().toIso8601String(),
    'visitId': visitId,
  };
}

/// Paso 8: lo que falta en una visita (para avisar al salir del local).
class VisitPending {
  const VisitPending({
    required this.missingBefore,
    required this.missingAfter,
    required this.tasks,
    this.forms = 0,
  });

  /// Cuántas fotos faltan de cada tipo para llegar al mínimo.
  final int missingBefore;
  final int missingAfter;

  /// Actividades obligatorias sin hacer.
  final List<VisitTask> tasks;

  /// Formularios sin terminar de llenar.
  final int forms;

  bool get isEmpty =>
      missingBefore == 0 && missingAfter == 0 && tasks.isEmpty && forms == 0;

  /// Calcula lo pendiente con las fotos tomadas y las actividades hechas.
  factory VisitPending.of({
    required String placeId,
    required int beforePhotos,
    required int afterPhotos,
    required Iterable<VisitTask> tasks,
    required Set<String> doneIds,
    int forms = 0,
  }) {
    int miss(int n) =>
        n >= AppConfig.photosMinPerKind ? 0 : AppConfig.photosMinPerKind - n;
    return VisitPending(
      missingBefore: miss(beforePhotos),
      missingAfter: miss(afterPhotos),
      forms: forms,
      tasks: [
        for (final t in tasks)
          if (t.required && t.appliesTo(placeId) && !doneIds.contains(t.id)) t,
      ],
    );
  }

  /// Texto corto para el aviso: "2 actividades, fotos de después".
  String describe() {
    final parts = <String>[
      if (tasks.length == 1) '1 actividad (${tasks.first.title})',
      if (tasks.length > 1) '${tasks.length} actividades',
      if (forms > 0) '$forms ${forms == 1 ? 'formulario' : 'formularios'}',
      if (missingBefore > 0) 'fotos de antes',
      if (missingAfter > 0) 'fotos de después',
    ];
    return parts.join(', ');
  }
}
