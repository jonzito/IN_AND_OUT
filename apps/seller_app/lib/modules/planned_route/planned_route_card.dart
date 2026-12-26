import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../places/facade_photo_view.dart';
import '../places/places_module.dart';
import 'planned_route_module.dart';

/// Paso 10: "Ruta de hoy" en la pantalla principal. Lista los locales que
/// el administrador pidió visitar, en orden, con un visto en los que ya
/// entró. Si no hay ruta para hoy no se muestra nada.
class PlannedRouteCard extends StatefulWidget {
  const PlannedRouteCard({
    super.key,
    required this.source,
    this.places,
    required this.onEnter,
    required this.onDirections,
    this.refreshToken = 0,
    this.now,
  });

  final PlacesRepository? places;
  final PlannedRouteSource source;
  final void Function(Place place) onEnter;

  /// "Cómo llegar" a ese local (abre Google Maps).
  final void Function(PlannedStop stop) onDirections;

  /// Cambiarlo vuelve a leer los visitados (al terminar una visita).
  final int refreshToken;

  /// Para las pruebas.
  final DateTime Function()? now;

  @override
  State<PlannedRouteCard> createState() => _PlannedRouteCardState();
}

class _PlannedRouteCardState extends State<PlannedRouteCard> {
  PlannedRoute? _route;
  Set<String> _visited = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(PlannedRouteCard old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final r = await widget.source.today();
      final v = await widget.source.visitedToday();
      if (mounted) {
        setState(() {
          _route = r;
          _visited = v;
        });
      }
    } catch (_) {
      // Sin ruta la pantalla sigue funcionando igual.
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _route;
    if (r == null || r.stops.isEmpty) return const SizedBox.shrink();
    final done = r.stops.where((s) => _visited.contains(s.placeId)).length;
    final next = r.stops.indexWhere((s) => !_visited.contains(s.placeId));
    final scheme = Theme.of(context).colorScheme;
    final day = (widget.now ?? DateTime.now)();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ExpansionTile(
        initiallyExpanded: true,
        shape: const Border(),
        textColor: scheme.onSurface,
        title: Text('Ruta de hoy: $done de ${r.stops.length} locales'),
        subtitle: r.note == null ? null : Text(r.note!),
        children: [
          for (var i = 0; i < r.stops.length; i++)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
              titleTextStyle: Theme.of(context).textTheme.titleMedium,
              leading: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: _visited.contains(r.stops[i].placeId)
                        ? Colors.green.shade700
                        : scheme.primary,
                    child: _visited.contains(r.stops[i].placeId)
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : Text(
                            '${i + 1}',
                            style: const TextStyle(color: Colors.white),
                          ),
                  ),
                  if (widget.places != null) ...[
                    const SizedBox(width: 6),
                    FacadePhotoView(
                      id: r.stops[i].placeId,
                      name: r.stops[i].name,
                      repository: widget.places,
                      size: 48,
                    ),
                  ],
                ],
              ),
              title: Text(r.stops[i].name),
              subtitle: i == next ? const Text('Siguiente') : null,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Cómo llegar a ${r.stops[i].name}',
                    icon: const Icon(Icons.directions),
                    color: scheme.primary,
                    onPressed: () => widget.onDirections(r.stops[i]),
                  ),
                  TextButton(
                    onPressed: () =>
                        widget.onEnter(placeFromStop(r.stops[i], day)),
                    child: const Text('Entrar'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
