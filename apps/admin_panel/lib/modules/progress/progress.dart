import 'package:inout_core/inout_core.dart';

import '../visits_report/visits_report_repository.dart';

/// Un local de un vendedor en un día: planificado, visitado o las dos cosas.
class ProgressRow {
  const ProgressRow({
    required this.day,
    required this.sellerId,
    required this.placeId,
    required this.placeName,
    required this.planned,
    this.visit,
  });

  final DateTime day;
  final String sellerId;
  final String placeId;
  final String placeName;

  /// Estaba en la ruta del día.
  final bool planned;

  /// Null = no lo ha visitado.
  final AdminVisit? visit;

  bool get inProgress => visit?.isOpen ?? false;

  /// Lo que falta, en texto (vacío = todo hecho). Una visita en curso
  /// todavía no debe nada.
  List<String> get missing {
    final v = visit;
    if (v == null) return const ['Visita'];
    if (v.isOpen) return const [];
    return [
      if (v.before < AppConfig.photosMinPerKind) 'Fotos de antes',
      if (v.after < AppConfig.photosMinPerKind) 'Fotos de después',
      if (v.tasksPending.length == 1) '1 actividad',
      if (v.tasksPending.length > 1) '${v.tasksPending.length} actividades',
      for (final f in v.forms)
        if (f.state == FormProgress.empty)
          f.title
        else if (f.state == FormProgress.incomplete)
          '${f.title} (incompleto)',
    ];
  }

  bool get isComplete => visit != null && !inProgress && missing.isEmpty;
}

/// Filas de un día. [routes] = ruta de cada vendedor (la que valga para ese
/// día). Primero los locales de la ruta en su orden y luego los que visitó
/// fuera de ella; un local con dos visitas tiene dos filas.
List<ProgressRow> progressOfDay({
  required DateTime day,
  required Iterable<PlannedRoute> routes,
  required Iterable<AdminVisit> visits,
}) {
  final bySeller = <String, List<AdminVisit>>{};
  for (final v in visits) {
    if (!v.passedBy) (bySeller[v.visit.sellerId] ??= []).add(v);
  }
  final routeOf = {for (final r in routes) r.sellerId: r};
  final rows = <ProgressRow>[];
  for (final seller in {...routeOf.keys, ...bySeller.keys}) {
    final pending = [...?bySeller[seller]]
      ..sort((a, b) => a.start.compareTo(b.start));
    ProgressRow row(AdminVisit v, {required bool planned}) => ProgressRow(
      day: day,
      sellerId: seller,
      placeId: v.visit.placeId,
      placeName: v.visit.placeName,
      planned: planned,
      visit: v,
    );
    for (final s in routeOf[seller]?.stops ?? const <PlannedStop>[]) {
      final here = [
        for (final v in pending)
          if (v.visit.placeId == s.placeId) v,
      ];
      pending.removeWhere(here.contains);
      if (here.isEmpty) {
        rows.add(
          ProgressRow(
            day: day,
            sellerId: seller,
            placeId: s.placeId,
            placeName: s.name,
            planned: true,
          ),
        );
      }
      rows.addAll([for (final v in here) row(v, planned: true)]);
    }
    rows.addAll([for (final v in pending) row(v, planned: false)]);
  }
  return rows;
}
