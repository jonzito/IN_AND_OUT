import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../common/map_tiles.dart';
import 'planned_uses_view.dart';

/// Lista de locales en orden (buscar, agregar, quitar, arrastrar, ordenar
/// automáticamente). La usan la ruta del día y las rutas guardadas.
class StopsEditor extends StatelessWidget {
  const StopsEditor({
    super.key,
    required this.stops,
    required this.note,
    required this.places,
    required this.query,
    required this.onQuery,
    required this.onToggle,
    required this.onNoteChanged,
    required this.onReorder,
    required this.onRemove,
    this.onAutoOrder,
    this.top = const [],
    this.planned = const {},
  });

  final List<PlannedStop> stops;
  final TextEditingController note;
  final List<Place> places;
  final String query;
  final ValueChanged<String> onQuery;
  final ValueChanged<Place> onToggle;
  final VoidCallback onNoteChanged;
  final void Function(int from, int to) onReorder;
  final ValueChanged<int> onRemove;

  /// Paso 10b: "Ordenar automáticamente" (null = no se muestra).
  final VoidCallback? onAutoOrder;

  /// Campos extra arriba (nombre y programación de una ruta guardada).
  final List<Widget> top;

  /// Locales que ya están en otras rutas (id -> "Juanita: Lun 14/12").
  final Map<String, String> planned;

  /// "Ya planificado · Juanita: Lun 14/12", o null si no está en otra ruta.
  Widget? _plannedNote(String placeId, {String? before}) {
    final label = planned[placeId];
    if (label == null) return null;
    return Text.rich(
      TextSpan(
        children: [
          if (before != null) TextSpan(text: '$before\n'),
          TextSpan(
            text: 'Ya planificado · $label',
            style: TextStyle(color: PlanColors.planned),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final inRoute = {for (final s in stops) s.placeId};
    final found = query.trim().isEmpty
        ? const <Place>[]
        : [
            for (final p in places)
              if (p.matches(query) && !inRoute.contains(p.id)) p,
          ].take(8).toList();
    // Todo en una sola lista con scroll: con la programación arriba y los
    // resultados de búsqueda no entra en pantallas bajas.
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...top,
          TextField(
            controller: note,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Indicación para el vendedor (opcional)',
              isDense: true,
            ),
            onChanged: (_) => onNoteChanged(),
          ),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.add_business_outlined),
              hintText: 'Agregar local: nombre o RUC',
              isDense: true,
            ),
            onChanged: onQuery,
          ),
          for (final p in found)
            ListTile(
              dense: true,
              title: Text(p.name),
              subtitle: _plannedNote(p.id, before: p.ruc) ?? Text(p.ruc),
              trailing: const Icon(Icons.add),
              onTap: () => onToggle(p),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  stops.isEmpty
                      ? 'Sin locales. Búscalos arriba o tócalos en el mapa.'
                      : '${stops.length} locales, en orden (arrastra para '
                            'cambiarlo) · '
                            '${(pathMeters(stops) / 1000).toStringAsFixed(1)} km '
                            'en línea recta',
                  style: text.bodySmall,
                ),
              ),
              if (onAutoOrder != null && stops.length > 2)
                TextButton.icon(
                  onPressed: onAutoOrder,
                  icon: const Icon(Icons.auto_fix_high, size: 18),
                  label: const Text('Ordenar automáticamente'),
                ),
            ],
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: stops.length,
            onReorderItem: onReorder,
            itemBuilder: (context, i) => ListTile(
              key: ValueKey(stops[i].placeId),
              dense: true,
              leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
              title: Text(stops[i].name),
              subtitle: _plannedNote(stops[i].placeId),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Quitar',
                    icon: const Icon(Icons.close),
                    onPressed: () => onRemove(i),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: const Icon(Icons.drag_handle),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PlanMap extends StatelessWidget {
  const PlanMap({
    super.key,
    required this.places,
    required this.stops,
    required this.onToggle,
    required this.tiles,
    this.planned = const {},
  });

  final List<Place> places;
  final List<PlannedStop> stops;
  final ValueChanged<Place> onToggle;
  final MapTiles? tiles;

  /// Locales que ya están en otras rutas (id -> "Juanita: Lun 14/12").
  final Map<String, String> planned;

  /// Un local solo: se agrega o se quita. Varios pegados: se elige de una
  /// lista (para no tocar el equivocado).
  Future<void> _tap(BuildContext context, Place p) async {
    final group = placesNear(p, places);
    if (group.length == 1) return onToggle(p);
    final inRoute = {for (final s in stops) s.placeId};
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('${group.length} locales en este punto'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final g in group)
                  CheckboxListTile(
                    value: inRoute.contains(g.id),
                    title: Text(g.name),
                    subtitle: Text(
                      '${g.ruc} · a '
                      '${distanceMeters(g.position, p.position).round()} m'
                      '${planned[g.id] == null ? '' : '\nYa planificado · ${planned[g.id]}'}',
                    ),
                    onChanged: (_) {
                      onToggle(g);
                      setLocal(() {
                        if (!inRoute.remove(g.id)) inRoute.add(g.id);
                      });
                    },
                  ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Listo'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final order = {
      for (var i = 0; i < stops.length; i++) stops[i].placeId: i + 1,
    };
    final coords = [for (final p in places) toLl(p.position)];
    return FlutterMap(
      options: MapOptions(
        initialCenter: coords.isEmpty
            ? const ll.LatLng(-2.17, -79.92)
            : coords.first,
        initialZoom: 14,
        initialCameraFit: coords.length < 2
            ? null
            : CameraFit.coordinates(
                coordinates: coords,
                padding: const EdgeInsets.all(40),
                maxZoom: 17,
              ),
      ),
      children: [
        ...?tiles?.layers().take(1),
        if (stops.length > 1)
          PolylineLayer(
            polylines: [
              Polyline(
                points: [for (final s in stops) toLl(s.position)],
                color: scheme.tertiary,
                strokeWidth: 3,
              ),
            ],
          ),
        MarkerLayer(
          markers: [
            // Los de la ruta van encima (se dibujan al final) y los ya
            // planificados, debajo de los libres.
            for (final p in [
              for (final p in places)
                if (!order.containsKey(p.id) && planned.containsKey(p.id)) p,
              for (final p in places)
                if (!order.containsKey(p.id) && !planned.containsKey(p.id)) p,
              for (final p in places)
                if (order.containsKey(p.id)) p,
            ])
              Marker(
                point: toLl(p.position),
                width: 32,
                height: 32,
                child: MapPin(
                  color: order.containsKey(p.id)
                      ? PlanColors.inRoute
                      : planned.containsKey(p.id)
                      ? PlanColors.planned
                      : PlanColors.free,
                  // En esta ruta Y en otra: naranja con borde morado.
                  border: order.containsKey(p.id) && planned.containsKey(p.id)
                      ? PlanColors.planned
                      : Colors.white,
                  label: order[p.id]?.toString(),
                  icon: planned.containsKey(p.id)
                      ? Icons.check
                      : Icons.storefront,
                  badge: placesNear(p, places).length,
                  tooltip: planned[p.id] == null
                      ? p.name
                      : '${p.name}\nYa planificado · ${planned[p.id]}',
                  onTap: () => _tap(context, p),
                ),
              ),
          ],
        ),
        ...?tiles?.layers().skip(1),
      ],
    );
  }
}
