import 'package:inout_core/inout_core.dart';

import '../orders_admin/orders_admin_repository.dart';
import '../visits_report/visits_report_repository.dart';

/// Paso 10: fuente de datos de las estadísticas. Intercambiable: hoy lee
/// Firestore; mañana puede leer el servidor de la empresa.
abstract interface class StatsSource {
  /// Todo lo del período [from] (incluido) a [to] (excluido).
  Future<StatsInput> load(DateTime from, DateTime to);
}

class StatsInput {
  const StatsInput({
    this.shifts = const [],
    this.visits = const [],
    this.orders = const [],
    this.planned = const [],
  });

  final List<Shift> shifts;
  final List<AdminVisit> visits;
  final List<AdminOrder> orders;
  final List<PlannedRoute> planned;
}

/// Números de un vendedor en el período.
class SellerStats {
  SellerStats(this.sellerId);

  final String sellerId;
  int shifts = 0;
  Duration worked = Duration.zero;
  int visits = 0;
  int flaggedVisits = 0;
  int closedVisits = 0;
  Duration inPlaces = Duration.zero;
  int orders = 0;
  int units = 0;
  int plannedStops = 0;
  int plannedVisited = 0;

  /// Paso 10b: metros de las jornadas cerradas (los calcula el celular).
  int meters = 0;
  int shiftsWithKm = 0;

  double get km => meters / 1000;

  /// Promedio de tiempo por visita terminada.
  Duration? get avgVisit => closedVisits == 0
      ? null
      : Duration(seconds: inPlaces.inSeconds ~/ closedVisits);

  /// Porcentaje de la ruta planificada que cumplió (null = sin rutas).
  int? get plannedPercent =>
      plannedStops == 0 ? null : (plannedVisited * 100 / plannedStops).round();
}

/// Números de un local en el período.
class PlaceStats {
  PlaceStats(this.placeId, this.name);

  final String placeId;
  final String name;
  int visits = 0;
  int flagged = 0;
  int closed = 0;
  Duration total = Duration.zero;
  DateTime? last;
  final sellers = <String>{};

  Duration? get avgVisit =>
      closed == 0 ? null : Duration(seconds: total.inSeconds ~/ closed);
}

class StatsReport {
  const StatsReport({required this.sellers, required this.places});

  /// Por vendedor, de más a menos visitas.
  final List<SellerStats> sellers;

  /// Por local, de más a menos visitas.
  final List<PlaceStats> places;

  int get visits => sellers.fold(0, (s, x) => s + x.visits);
  int get flagged => sellers.fold(0, (s, x) => s + x.flaggedVisits);
  int get orders => sellers.fold(0, (s, x) => s + x.orders);
  int get units => sellers.fold(0, (s, x) => s + x.units);
}

/// Calcula las estadísticas. No cuenta las visitas "solo pasó por ahí".
/// Una jornada abierta cuenta hasta [now] (o hasta su cierre automático).
///
/// Paso 10b: con [templates] y el período [from]-[to] (días), los días sin
/// ruta propia usan la ruta guardada programada para ese día.
StatsReport computeStats(
  StatsInput input, {
  DateTime? now,
  List<RouteTemplate> templates = const [],
  DateTime? from,
  DateTime? to,
}) {
  final t = now ?? DateTime.now();
  final by = <String, SellerStats>{};
  SellerStats s(String id) => by[id] ??= SellerStats(id);

  for (final sh in input.shifts) {
    final x = s(sh.sellerId)..shifts += 1;
    var end = sh.endedAt ?? (t.isBefore(sh.autoCloseAt) ? t : sh.autoCloseAt);
    if (end.isBefore(sh.startedAt)) end = sh.startedAt;
    x.worked += end.difference(sh.startedAt);
    if (sh.meters case final m?) {
      x
        ..meters += m
        ..shiftsWithKm += 1;
    }
  }

  final places = <String, PlaceStats>{};
  final visitsBySellerDay = <String, List<(String, DateTime)>>{};
  for (final v in input.visits) {
    if (v.passedBy) continue;
    final sellerId = v.visit.sellerId;
    final x = s(sellerId)..visits += 1;
    if (v.flagged) x.flaggedVisits += 1;
    final p = places[v.visit.placeId] ??= PlaceStats(
      v.visit.placeId,
      v.visit.placeName,
    );
    p
      ..visits += 1
      ..sellers.add(sellerId);
    if (v.flagged) p.flagged += 1;
    if (p.last == null || v.start.isAfter(p.last!)) p.last = v.start;
    if (v.timeInPlace case final d?) {
      x
        ..closedVisits += 1
        ..inPlaces += d;
      p
        ..closed += 1
        ..total += d;
    }
    final local = v.start.toLocal();
    (visitsBySellerDay[PlannedRoute.idFor(sellerId, local)] ??= []).add((
      v.visit.placeId,
      v.start,
    ));
  }

  for (final o in input.orders) {
    s(o.order.sellerId)
      ..orders += 1
      ..units += o.order.units;
  }

  final planned = {for (final r in input.planned) r.id: r};
  if (templates.isNotEmpty && from != null && to != null) {
    final sellers = {for (final tp in templates) tp.sellerId};
    for (
      var d = DateTime(from.year, from.month, from.day);
      d.isBefore(to);
      d = DateTime(d.year, d.month, d.day + 1)
    ) {
      for (final sid in sellers) {
        final id = PlannedRoute.idFor(sid, d);
        if (planned.containsKey(id)) continue;
        final on = templatesOn(templates, sid, d);
        if (on.isNotEmpty) planned[id] = on.first.forDay(d);
      }
    }
  }
  for (final r in planned.values) {
    final c = checkPlannedRoute(r, visitsBySellerDay[r.id] ?? const []);
    s(r.sellerId)
      ..plannedStops += c.total
      ..plannedVisited += c.visited;
  }

  return StatsReport(
    sellers: by.values.toList()..sort((a, b) => b.visits.compareTo(a.visits)),
    places: places.values.toList()
      ..sort((a, b) => b.visits.compareTo(a.visits)),
  );
}
