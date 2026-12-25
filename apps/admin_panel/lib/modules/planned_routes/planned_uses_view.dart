import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../common/day_bar.dart';
import '../home_page.dart';

/// Colores de los locales en el mapa de Planificar.
abstract final class PlanColors {
  static final free = Colors.blue.shade700;
  static const inRoute = Colors.deepOrange;
  static final planned = Colors.purple.shade700;
}

/// Días que se revisan para avisar que un local ya está planificado.
enum PlannedWindow {
  day('Ese mismo día'),
  week('Esa semana (lunes a domingo)'),
  threeWeeks('Semana anterior, esa y la siguiente');

  const PlannedWindow(this.label);

  final String label;

  (DateTime from, DateTime to) around(DateTime day) {
    final mon = RouteTemplate.mondayOf(day);
    DateTime plus(int n) => DateTime(mon.year, mon.month, mon.day + n);
    return switch (this) {
      PlannedWindow.day => (dayOf(day), dayOf(day)),
      PlannedWindow.week => (mon, plus(6)),
      PlannedWindow.threeWeeks => (plus(-7), plus(13)),
    };
  }
}

/// "Juanita: Lun 14/12, Jue 17/12 · Pedro: Lunes Norte (Lun · todas las
/// semanas)". Con muchas fechas se corta ("y 4 más").
String plannedUsesLabel(AdminData data, List<PlannedUse> uses) {
  const max = 3;
  final bySeller = <String, List<String>>{};
  for (final u in uses) {
    (bySeller[u.sellerId] ??= []).add(switch (u) {
      PlannedUse(:final template?) =>
        '${template.name} (${template.scheduleLabel})',
      PlannedUse(:final day?) =>
        '${RouteTemplate.dayNames[day.weekday - 1]} '
            '${formatDay(day).substring(0, 5)}',
      _ => '',
    });
  }
  return [
    for (final MapEntry(key: seller, value: dates) in bySeller.entries)
      '${data.userName(seller)}: ${dates.take(max).join(', ')}'
          '${dates.length > max ? ' y ${dates.length - max} más' : ''}',
  ].join(' · ');
}

/// Franja sobre el mapa: qué significa cada color y cuántos locales faltan
/// por planificar.
class PlannedLegend extends StatelessWidget {
  const PlannedLegend({
    super.key,
    required this.places,
    required this.stops,
    required this.planned,
    required this.scope,
    required this.loading,
    required this.failed,
    required this.onRetry,
  });

  final List<Place> places;
  final List<PlannedStop> stops;

  /// Locales ya planificados en otras rutas (id -> texto).
  final Map<String, String> planned;

  /// Qué días se están revisando (texto o selector).
  final Widget scope;
  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final inRoute = {for (final s in stops) s.placeId};
    var taken = 0, free = 0;
    for (final p in places) {
      if (inRoute.contains(p.id)) continue;
      planned.containsKey(p.id) ? taken++ : free++;
    }
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Key(PlanColors.inRoute, null, 'En esta ruta: ${stops.length}'),
          _Key(PlanColors.planned, Icons.check, 'Ya planificados: $taken'),
          _Key(PlanColors.free, Icons.storefront, 'Libres: $free'),
          scope,
          if (failed)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'No se pudieron leer las otras rutas: puede haber '
                    'locales ya planificados sin marcar.',
                    style: TextStyle(color: scheme.error),
                  ),
                ),
                TextButton(onPressed: onRetry, child: const Text('Reintentar')),
              ],
            )
          else if (loading)
            const Text('Revisando las otras rutas…'),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.icon, this.text);

  final Color color;
  final IconData? icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CircleAvatar(
        radius: 9,
        backgroundColor: color,
        child: icon == null ? null : Icon(icon, size: 12, color: Colors.white),
      ),
      const SizedBox(width: 6),
      Text(text),
    ],
  );
}
