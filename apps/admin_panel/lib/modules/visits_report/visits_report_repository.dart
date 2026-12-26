import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

/// Paso 10: visitas que suben los vendedores (solo lectura).
abstract interface class VisitsReportRepository {
  /// Visitas que EMPEZARON en el día [day] (hora local del navegador), de
  /// la más nueva a la más vieja. Se actualiza sola.
  Stream<List<AdminVisit>> watchDay(DateTime day);

  /// Visitas que empezaron entre [from] y [to] (para estadísticas). Una
  /// sola lectura.
  Future<List<AdminVisit>> range(DateTime from, DateTime to);

  /// Fotos de antes y después de una visita (con la imagen).
  Future<List<AdminPhoto>> photos(String visitId);
}

/// Visita con lo que solo ve el panel.
class AdminVisit {
  const AdminVisit({
    required this.visit,
    this.photoCounts = const {},
    this.latePhotoCounts = const {},
    this.latePhotosFlagged = 0,
    this.flags = const [],
    this.tasksDone = const [],
    this.tasksPending = const [],
    this.orderLines,
    this.orderUnits,
    this.forms = const [],
    this.sentAt,
    this.receivedAt,
  });

  /// Lee el documento `visits/{id}` tal como lo guarda el celular.
  factory AdminVisit.fromMap(
    String id,
    Map<String, Object?> m, {
    DateTime? receivedAt,
  }) {
    List<String> strings(Object? v) => [
      for (final x in (v as List? ?? const [])) '$x',
    ];
    Map<String, int> counts(Object? v) => {
      if (v is Map)
        for (final e in v.entries) '${e.key}': (e.value as num?)?.toInt() ?? 0,
    };
    return AdminVisit(
      visit: Visit.fromLocalMap(id, m),
      photoCounts: counts(m['photos']),
      latePhotoCounts: counts(m['latePhotos']),
      latePhotosFlagged: (m['latePhotosFlagged'] as num?)?.toInt() ?? 0,
      flags: [
        for (final f in strings(m['flags']))
          ?VisitFlag.values.where((v) => v.name == f).firstOrNull,
      ],
      tasksDone: strings(m['tasksDone']),
      tasksPending: strings(m['tasksPending']),
      orderLines: (m['orderLines'] as num?)?.toInt(),
      orderUnits: (m['orderUnits'] as num?)?.toInt(),
      forms: [
        for (final f in (m['forms'] as List? ?? const []))
          ?VisitFormStatus.fromMap((f as Map).cast<String, Object?>()),
      ],
      sentAt: DateTime.tryParse(m['sentAt'] as String? ?? ''),
      receivedAt: receivedAt,
    );
  }

  final Visit visit;

  /// Fotos por tipo (`before` / `after`).
  final Map<String, int> photoCounts;

  /// Fotos de galería que agregó después de terminar la visita.
  final Map<String, int> latePhotoCounts;
  final int latePhotosFlagged;
  final List<VisitFlag> flags;
  final List<String> tasksDone;
  final List<String> tasksPending;
  final int? orderLines;
  final int? orderUnits;

  /// Formularios que tocaban en la visita y cómo quedaron.
  final List<VisitFormStatus> forms;
  final DateTime? sentAt;
  final DateTime? receivedAt;

  String get id => visit.id;
  bool get isOpen => visit.isOpen;
  int get before => _photos('before');
  int get after => _photos('after');
  int get latePhotos => latePhotoCounts.values.fold(0, (a, b) => a + b);

  int _photos(String kind) =>
      (photoCounts[kind] ?? 0) + (latePhotoCounts[kind] ?? 0);

  /// Marcas al día: las fotos agregadas después pueden completar las que
  /// faltaban o traer marcas nuevas.
  List<VisitFlag> get currentFlags {
    final complete =
        before >= AppConfig.photosMinPerKind &&
        after >= AppConfig.photosMinPerKind;
    return [
      for (final f in flags)
        if (f != VisitFlag.missingPhotos || !complete) f,
      if (latePhotosFlagged > 0 && !flags.contains(VisitFlag.photoFlags))
        VisitFlag.photoFlags,
    ];
  }

  /// Solo pasó por ahí (la app abrió la visita sola y no hizo nada).
  bool get passedBy => visit.endReason == VisitEndReason.passedBy;

  /// Llegada: la del GPS si la hay; si no, cuando tocó "Entrar".
  DateTime get start => visit.arrivedAt ?? visit.checkInAt;

  /// Salida: la del GPS si la hay; si no, cuando terminó la visita.
  DateTime? get end => visit.leftAt ?? visit.checkOutAt;

  /// Tiempo en el local (null si sigue abierta).
  Duration? get timeInPlace {
    final e = end;
    if (e == null) return null;
    final d = e.difference(start);
    return d.isNegative ? Duration.zero : d;
  }

  /// La hora del celular no coincide con la del servidor.
  bool get clockSkew {
    final s = sentAt, r = receivedAt;
    return s != null && r != null && hasClockSkew(s, r);
  }

  /// Marcas para el panel ("sabidos").
  List<String> get flagLabels => [
    for (final f in currentFlags) f.label,
    if (clockSkew) 'Hora del celular cambiada al enviar',
  ];

  bool get flagged => flagLabels.isNotEmpty;
}

/// Foto de visita con su imagen y sus marcas.
class AdminPhoto {
  const AdminPhoto({required this.photo, required this.flags, this.jpeg});

  final VisitPhoto photo;
  final List<PhotoFlag> flags;
  final Uint8List? jpeg;
}
