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
    this.flags = const [],
    this.tasksDone = const [],
    this.tasksPending = const [],
    this.orderLines,
    this.orderUnits,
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
    final photos = m['photos'];
    return AdminVisit(
      visit: Visit.fromLocalMap(id, m),
      photoCounts: {
        if (photos is Map)
          for (final e in photos.entries)
            '${e.key}': (e.value as num?)?.toInt() ?? 0,
      },
      flags: [
        for (final f in strings(m['flags']))
          ?VisitFlag.values.where((v) => v.name == f).firstOrNull,
      ],
      tasksDone: strings(m['tasksDone']),
      tasksPending: strings(m['tasksPending']),
      orderLines: (m['orderLines'] as num?)?.toInt(),
      orderUnits: (m['orderUnits'] as num?)?.toInt(),
      sentAt: DateTime.tryParse(m['sentAt'] as String? ?? ''),
      receivedAt: receivedAt,
    );
  }

  final Visit visit;

  /// Fotos por tipo (`before` / `after`).
  final Map<String, int> photoCounts;
  final List<VisitFlag> flags;
  final List<String> tasksDone;
  final List<String> tasksPending;
  final int? orderLines;
  final int? orderUnits;
  final DateTime? sentAt;
  final DateTime? receivedAt;

  String get id => visit.id;
  bool get isOpen => visit.isOpen;
  int get before => photoCounts['before'] ?? 0;
  int get after => photoCounts['after'] ?? 0;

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
    for (final f in flags) f.label,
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
