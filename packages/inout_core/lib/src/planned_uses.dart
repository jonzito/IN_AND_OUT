import 'models/planned_route.dart';
import 'models/route_template.dart';

/// Un local que YA está en otra ruta: de quién es y cuándo toca. Sirve para
/// no repetir locales al armar una ruta nueva.
class PlannedUse {
  const PlannedUse.onDay(this.sellerId, DateTime this.day) : template = null;
  const PlannedUse.inTemplate(this.sellerId, RouteTemplate this.template)
    : day = null;

  final String sellerId;

  /// Día concreto en que toca (null si viene de [template]).
  final DateTime? day;

  /// Ruta guardada que lo incluye (null si es de un [day]).
  final RouteTemplate? template;
}

/// Locales ya planificados entre [from] y [to] (incluidos), por id de local
/// y en orden de fecha.
///
/// Cuenta la ruta que de verdad vale cada día ([resolveDayRoute]) de cada
/// vendedor de [sellerIds]. No cuenta la ruta que se está armando
/// ([exceptSellerId] en [exceptDay]).
Map<String, List<PlannedUse>> plannedUsesBetween({
  required Iterable<PlannedRoute> dayRoutes,
  required Iterable<RouteTemplate> templates,
  required Iterable<String> sellerIds,
  required DateTime from,
  required DateTime to,
  String? exceptSellerId,
  DateTime? exceptDay,
}) {
  final own = {for (final r in dayRoutes) r.id: r};
  final except = exceptSellerId == null || exceptDay == null
      ? null
      : PlannedRoute.idFor(exceptSellerId, exceptDay);
  final last = DateTime(to.year, to.month, to.day);
  final out = <String, List<PlannedUse>>{};
  for (
    var day = DateTime(from.year, from.month, from.day);
    !day.isAfter(last);
    day = DateTime(day.year, day.month, day.day + 1)
  ) {
    for (final seller in sellerIds) {
      final id = PlannedRoute.idFor(seller, day);
      if (id == except) continue;
      final route = resolveDayRoute(
        dayRoute: own[id],
        templates: templates,
        sellerId: seller,
        day: day,
      );
      for (final s in route?.stops ?? const <PlannedStop>[]) {
        (out[s.placeId] ??= []).add(PlannedUse.onDay(seller, day));
      }
    }
  }
  return out;
}

/// Locales ya planificados, vistos desde una ruta guardada ([draft]): los de
/// las otras rutas guardadas activas y programadas, y los de las rutas de un
/// día concreto en [dayRoutes] entre [from] y [to] (incluidos).
///
/// No cuentan las rutas de un día que reemplazan a [draft] (mismo vendedor,
/// un día en que toca), ni se repite un vendedor que ya sale por una ruta
/// guardada con ese local.
Map<String, List<PlannedUse>> plannedUsesForTemplate({
  required RouteTemplate draft,
  required Iterable<PlannedRoute> dayRoutes,
  required Iterable<RouteTemplate> templates,
  required Iterable<String> sellerIds,
  required DateTime from,
  required DateTime to,
}) {
  final sellers = sellerIds.toSet();
  final out = <String, List<PlannedUse>>{};
  for (final t in templates) {
    if (t.id == draft.id || !t.active || t.weekdays.isEmpty) continue;
    if (!sellers.contains(t.sellerId)) continue;
    for (final s in t.stops) {
      (out[s.placeId] ??= []).add(PlannedUse.inTemplate(t.sellerId, t));
    }
  }
  final first = PlannedRoute.dayKey(from), last = PlannedRoute.dayKey(to);
  final days = [
    for (final r in dayRoutes)
      if (sellers.contains(r.sellerId) &&
          r.dateKey.compareTo(first) >= 0 &&
          r.dateKey.compareTo(last) <= 0 &&
          !(r.sellerId == draft.sellerId && draft.appliesOn(r.day)))
        r,
  ]..sort((a, b) => a.day.compareTo(b.day));
  for (final r in days) {
    for (final s in r.stops) {
      final uses = out[s.placeId] ??= [];
      if (uses.any((u) => u.template != null && u.sellerId == r.sellerId)) {
        continue;
      }
      uses.add(PlannedUse.onDay(r.sellerId, r.day));
    }
  }
  return out;
}
