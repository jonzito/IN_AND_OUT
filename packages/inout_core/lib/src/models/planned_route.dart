import '../config.dart';
import '../geo.dart';
import 'place.dart';

/// Paso 10: un local dentro de la ruta planificada.
///
/// Se copia el nombre y la ubicación del local: así el celular dibuja la
/// ruta sin leer los locales uno por uno (menos lecturas del plan gratis) y
/// la ruta vieja conserva el nombre aunque el local se elimine después.
class PlannedStop {
  const PlannedStop({
    required this.placeId,
    required this.name,
    required this.position,
  });

  factory PlannedStop.fromPlace(Place p) =>
      PlannedStop(placeId: p.id, name: p.name, position: p.position);

  final String placeId;
  final String name;
  final LatLng position;

  Map<String, Object?> toMap() => {
    'placeId': placeId,
    'name': name,
    'lat': position.lat,
    'lng': position.lng,
  };

  factory PlannedStop.fromMap(Map<String, Object?> m) => PlannedStop(
    placeId: m['placeId'] as String,
    name: m['name'] as String? ?? '',
    position: LatLng(
      (m['lat'] as num).toDouble(),
      (m['lng'] as num).toDouble(),
    ),
  );
}

/// Paso 10: ruta del día que el administrador arma para un vendedor
/// (colección `plannedRoutes`). Es una lista de locales EN ORDEN.
///
/// El id es `<vendedor>_<AAAA-MM-DD>`: una ruta por vendedor y día, y el
/// celular la encuentra sin buscar (lee un solo documento).
class PlannedRoute {
  const PlannedRoute({
    required this.sellerId,
    required this.day,
    required this.stops,
    this.note,
    this.updatedBy,
    this.updatedAt,
    this.templateId,
    this.templateName,
  });

  final String sellerId;

  /// Día (solo cuenta año, mes y día).
  final DateTime day;
  final List<PlannedStop> stops;

  /// Indicación para el vendedor (opcional).
  final String? note;
  final String? updatedBy;
  final DateTime? updatedAt;

  /// Paso 10b: salió de una ruta guardada (no se guardó para ese día).
  final String? templateId;
  final String? templateName;

  /// Ruta propia del día (no viene de una ruta guardada).
  bool get isExplicit => templateId == null;

  String get id => idFor(sellerId, day);
  String get dateKey => dayKey(day);

  static String idFor(String sellerId, DateTime day) =>
      '${sellerId}_${dayKey(day)}';

  /// `AAAA-MM-DD` del día (hora local).
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// Error para mostrar al administrador, o null si se puede guardar.
  String? get error {
    if (stops.isEmpty) return 'Agrega al menos un local';
    if (stops.length > AppConfig.plannedRouteMaxStops) {
      return 'Máximo ${AppConfig.plannedRouteMaxStops} locales por día';
    }
    final ids = {for (final s in stops) s.placeId};
    if (ids.length != stops.length) return 'Hay un local repetido';
    if ((note?.length ?? 0) > 300) return 'Indicación muy larga (máx. 300)';
    return null;
  }

  Map<String, Object?> toMap({required String adminId, required DateTime at}) {
    final n = note?.trim();
    return {
      'sellerId': sellerId,
      'date': dateKey,
      'stops': [for (final s in stops) s.toMap()],
      'stopCount': stops.length,
      'note': n == null || n.isEmpty ? null : n,
      'updatedBy': adminId,
      'updatedAt': at.toUtc().toIso8601String(),
      // Si se armó a partir de una ruta guardada, queda anotado de cuál.
      'fromTemplate': ?templateName,
    };
  }

  factory PlannedRoute.fromMap(Map<String, Object?> m) {
    final date = DateTime.parse(m['date'] as String);
    return PlannedRoute(
      sellerId: m['sellerId'] as String,
      day: DateTime(date.year, date.month, date.day),
      stops: [
        for (final s in (m['stops'] as List? ?? const []))
          PlannedStop.fromMap((s as Map).cast<String, Object?>()),
      ],
      note: m['note'] as String?,
      updatedBy: m['updatedBy'] as String?,
      updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
    );
  }
}

/// Avance de un local de la ruta planificada.
class StopProgress {
  const StopProgress({
    required this.stop,
    required this.position,
    this.visitedAt,
    this.outOfOrder = false,
  });

  final PlannedStop stop;

  /// Número en la ruta (desde 1).
  final int position;

  /// Primera visita del día a ese local (null = no fue).
  final DateTime? visitedAt;

  /// Fue, pero antes que un local que iba primero en la ruta.
  final bool outOfOrder;

  bool get visited => visitedAt != null;
}

/// Cumplimiento de una ruta planificada.
class RouteCompliance {
  const RouteCompliance({required this.stops, required this.unplanned});

  final List<StopProgress> stops;

  /// Locales visitados que NO estaban en la ruta.
  final List<String> unplanned;

  int get total => stops.length;
  int get visited => stops.where((s) => s.visited).length;
  int get outOfOrder => stops.where((s) => s.outOfOrder).length;

  /// Porcentaje visitado (0 a 100).
  int get percent => total == 0 ? 0 : (visited * 100 / total).round();
}

/// Compara la ruta planificada con las visitas del día ([visits] = id del
/// local y hora de entrada, en cualquier orden).
///
/// Un local cuenta como visitado con su PRIMERA visita del día. Se marca
/// "fuera de orden" el local al que fue después de otro que en la ruta iba
/// más adelante (no se castiga, solo se avisa al administrador).
RouteCompliance checkPlannedRoute(
  PlannedRoute route,
  Iterable<(String placeId, DateTime at)> visits,
) {
  final first = <String, DateTime>{};
  for (final (id, at) in visits) {
    final prev = first[id];
    if (prev == null || at.isBefore(prev)) first[id] = at;
  }
  final planned = {for (final s in route.stops) s.placeId};
  // Orden real de llegada a los locales de la ruta.
  final order = [
    for (var i = 0; i < route.stops.length; i++)
      if (first[route.stops[i].placeId] case final at?) (i, at),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  final late = <int>{};
  var maxIndex = -1;
  for (final (i, _) in order) {
    if (i < maxIndex) late.add(i);
    if (i > maxIndex) maxIndex = i;
  }
  return RouteCompliance(
    stops: [
      for (var i = 0; i < route.stops.length; i++)
        StopProgress(
          stop: route.stops[i],
          position: i + 1,
          visitedAt: first[route.stops[i].placeId],
          outOfOrder: late.contains(i),
        ),
    ],
    unplanned: [
      for (final id in first.keys)
        if (!planned.contains(id)) id,
    ]..sort(),
  );
}
