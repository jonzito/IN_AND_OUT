import '../config.dart';
import '../geo.dart';
import 'planned_route.dart';

/// Paso 10b: ruta guardada con nombre (colección `routeTemplates`).
///
/// El administrador guarda varias rutas por vendedor ("Lunes Norte",
/// "Martes Centro"...), las edita cuando quiere y las programa: qué días de
/// la semana y cada cuántas semanas (1 = todas, 2 = semana por medio, para
/// rotar dos versiones). El celular y el panel calculan solos la ruta de
/// cada día; una ruta guardada SOLO para un día ([PlannedRoute]) manda
/// sobre la programada.
class RouteTemplate {
  const RouteTemplate({
    required this.id,
    required this.sellerId,
    required this.name,
    required this.stops,
    this.note,
    this.weekdays = const [],
    this.everyWeeks = 1,
    this.startWeek,
    this.active = true,
    this.updatedBy,
    this.updatedAt,
  });

  final String id;
  final String sellerId;
  final String name;
  final List<PlannedStop> stops;
  final String? note;

  /// Días en que se usa: 1 = lunes ... 7 = domingo. Vacía = no se programa
  /// (solo se usa a mano).
  final List<int> weekdays;

  /// Cada cuántas semanas (1 a 4). Con 2 y dos rutas que empiezan en semanas
  /// seguidas, se alternan.
  final int everyWeeks;

  /// Semana desde la que cuenta la rotación (cualquier día de esa semana).
  final DateTime? startWeek;
  final bool active;
  final String? updatedBy;
  final DateTime? updatedAt;

  static const maxEveryWeeks = 4;
  static const dayNames = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  /// Nuevo id: `<vendedor>_<milisegundos>`.
  static String newId(String sellerId, DateTime now) =>
      '${sellerId}_${now.millisecondsSinceEpoch}';

  /// Lunes de la semana de [d] (sin hora).
  static DateTime mondayOf(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return DateTime(day.year, day.month, day.day - (day.weekday - 1));
  }

  /// ¿Toca esta ruta el día [day]?
  bool appliesOn(DateTime day) {
    if (!active || !weekdays.contains(day.weekday)) return false;
    if (everyWeeks <= 1) return true;
    final start = mondayOf(startWeek ?? day);
    // Días entre lunes (con DateTime local puede haber 23 o 25 h por
    // horario de verano: se redondea).
    final days = (mondayOf(day).difference(start).inHours / 24).round();
    final weeks = days ~/ 7;
    return weeks % everyWeeks == 0;
  }

  /// Texto corto de la programación ("Lun, Jue · semana por medio").
  String get scheduleLabel {
    if (weekdays.isEmpty) return 'Sin programar';
    final days = [
      for (final d in [...weekdays]..sort()) dayNames[d - 1],
    ];
    final every = switch (everyWeeks) {
      <= 1 => 'todas las semanas',
      2 => 'semana por medio',
      final n => 'cada $n semanas',
    };
    return '${days.join(', ')} · $every';
  }

  /// La ruta de [day] armada con esta ruta guardada.
  PlannedRoute forDay(DateTime day) => PlannedRoute(
    sellerId: sellerId,
    day: DateTime(day.year, day.month, day.day),
    stops: stops,
    note: note,
    templateId: id,
    templateName: name,
  );

  RouteTemplate copyWith({
    String? id,
    String? name,
    List<PlannedStop>? stops,
    String? note,
    List<int>? weekdays,
    int? everyWeeks,
    DateTime? startWeek,
    bool? active,
  }) => RouteTemplate(
    id: id ?? this.id,
    sellerId: sellerId,
    name: name ?? this.name,
    stops: stops ?? this.stops,
    note: note ?? this.note,
    weekdays: weekdays ?? this.weekdays,
    everyWeeks: everyWeeks ?? this.everyWeeks,
    startWeek: startWeek ?? this.startWeek,
    active: active ?? this.active,
    updatedBy: updatedBy,
    updatedAt: updatedAt,
  );

  /// Error para el administrador, o null si se puede guardar.
  String? get error {
    final n = name.trim();
    if (n.length < 2) return 'Ponle un nombre (mínimo 2 letras)';
    if (n.length > 60) return 'Nombre muy largo (máx. 60)';
    if (stops.isEmpty) return 'Agrega al menos un local';
    if (stops.length > AppConfig.plannedRouteMaxStops) {
      return 'Máximo ${AppConfig.plannedRouteMaxStops} locales';
    }
    if ({for (final s in stops) s.placeId}.length != stops.length) {
      return 'Hay un local repetido';
    }
    if (weekdays.any((d) => d < 1 || d > 7)) return 'Día no válido';
    if (everyWeeks < 1 || everyWeeks > maxEveryWeeks) {
      return 'Cada 1 a $maxEveryWeeks semanas';
    }
    if ((note?.length ?? 0) > 300) return 'Indicación muy larga (máx. 300)';
    return null;
  }

  Map<String, Object?> toMap({required String adminId, required DateTime at}) {
    final n = note?.trim();
    return {
      'sellerId': sellerId,
      'name': name.trim(),
      'stops': [for (final s in stops) s.toMap()],
      'stopCount': stops.length,
      'note': n == null || n.isEmpty ? null : n,
      'weekdays': [...weekdays]..sort(),
      'everyWeeks': everyWeeks,
      'startWeek': PlannedRoute.dayKey(mondayOf(startWeek ?? at.toLocal())),
      'active': active,
      'updatedBy': adminId,
      'updatedAt': at.toUtc().toIso8601String(),
    };
  }

  factory RouteTemplate.fromMap(String id, Map<String, Object?> m) =>
      RouteTemplate(
        id: id,
        sellerId: m['sellerId'] as String,
        name: m['name'] as String? ?? '',
        stops: [
          for (final s in (m['stops'] as List? ?? const []))
            PlannedStop.fromMap((s as Map).cast<String, Object?>()),
        ],
        note: m['note'] as String?,
        weekdays: [
          for (final d in (m['weekdays'] as List? ?? const []))
            (d as num).toInt(),
        ],
        everyWeeks: (m['everyWeeks'] as num?)?.toInt() ?? 1,
        startWeek: DateTime.tryParse(m['startWeek'] as String? ?? ''),
        active: m['active'] as bool? ?? true,
        updatedBy: m['updatedBy'] as String?,
        updatedAt: DateTime.tryParse(m['updatedAt'] as String? ?? ''),
      );
}

/// Rutas guardadas de [sellerId] que tocan el día [day], por nombre. Si hay
/// más de una, el panel avisa (se usa la primera).
List<RouteTemplate> templatesOn(
  Iterable<RouteTemplate> templates,
  String sellerId,
  DateTime day,
) => [
  for (final t in templates)
    if (t.sellerId == sellerId && t.appliesOn(day)) t,
]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

/// Ruta que vale para [sellerId] en [day]: la guardada para ese día si
/// existe; si no, la primera ruta guardada programada para ese día.
PlannedRoute? resolveDayRoute({
  required PlannedRoute? dayRoute,
  required Iterable<RouteTemplate> templates,
  required String sellerId,
  required DateTime day,
}) {
  if (dayRoute != null) return dayRoute;
  final t = templatesOn(templates, sellerId, day);
  return t.isEmpty ? null : t.first.forDay(day);
}

/// Paso 10b: ordena los locales por el camino más corto en línea recta
/// (vecino más cercano y luego mejora 2-opt). Empieza en [start] si se da
/// (por ejemplo, la casa o la bodega); si no, deja primero el primer local
/// de la lista. Es aproximado: no conoce calles ni sentidos.
List<PlannedStop> shortestOrder(List<PlannedStop> stops, {LatLng? start}) {
  if (stops.length < 3 && start == null) return [...stops];
  final rest = [...stops];
  final out = <PlannedStop>[];
  var here = start;
  if (here == null) {
    out.add(rest.removeAt(0));
    here = out.first.position;
  }
  while (rest.isNotEmpty) {
    var best = 0;
    var bestD = double.infinity;
    for (var i = 0; i < rest.length; i++) {
      final d = distanceMeters(here!, rest[i].position);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    final next = rest.removeAt(best);
    out.add(next);
    here = next.position;
  }
  // 2-opt sobre un camino abierto: el primer punto queda fijo (o el inicio).
  final fixed = start == null ? 1 : 0;
  double d(LatLng a, LatLng b) => distanceMeters(a, b);
  LatLng at(int i) => i < 0 ? start! : out[i].position;
  var improved = true;
  var rounds = 0;
  while (improved && rounds < 50) {
    improved = false;
    rounds++;
    for (var i = fixed; i < out.length - 1; i++) {
      for (var k = i + 1; k < out.length; k++) {
        final before = at(i - 1);
        final a = out[i].position, b = out[k].position;
        final after = k + 1 < out.length ? out[k + 1].position : null;
        final oldD = d(before, a) + (after == null ? 0 : d(b, after));
        final newD = d(before, b) + (after == null ? 0 : d(a, after));
        if (newD + 0.01 < oldD) {
          final seg = out.sublist(i, k + 1).reversed.toList();
          out.replaceRange(i, k + 1, seg);
          improved = true;
        }
      }
    }
  }
  return out;
}

/// Largo del camino en línea recta (metros), desde [start] si se da.
double pathMeters(List<PlannedStop> stops, {LatLng? start}) {
  var total = 0.0;
  var prev = start;
  for (final s in stops) {
    if (prev != null) total += distanceMeters(prev, s.position);
    prev = s.position;
  }
  return total;
}
