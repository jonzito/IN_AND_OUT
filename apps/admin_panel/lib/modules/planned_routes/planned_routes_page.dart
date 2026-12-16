import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../common/map_tiles.dart';
import '../home_page.dart';

/// Paso 10: el administrador arma la ruta del día de cada vendedor (lista
/// de locales en orden). El vendedor la ve en su celular ("Ruta de hoy") y
/// el mapa de rutas muestra cuánto cumplió.
class PlannedRoutesPage extends StatefulWidget {
  const PlannedRoutesPage({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime? today;

  @override
  State<PlannedRoutesPage> createState() => _PlannedRoutesPageState();
}

class _PlannedRoutesPageState extends State<PlannedRoutesPage> {
  late DateTime _day;
  String? _seller;
  PlannedRoute? _saved;
  bool _loaded = false;
  var _stops = <PlannedStop>[];
  final _note = TextEditingController();
  bool _dirty = false;
  bool _saving = false;
  String _query = '';
  StreamSubscription<PlannedRoute?>? _sub;

  @override
  void initState() {
    super.initState();
    // Por defecto se planifica mañana.
    _day = dayOf((widget.today ?? DateTime.now()).add(const Duration(days: 1)));
    final sellers = widget.data.sellers;
    if (sellers.isNotEmpty) {
      _seller = sellers.first.id;
      _listen();
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _note.dispose();
    super.dispose();
  }

  void _listen() {
    final seller = _seller;
    unawaited(_sub?.cancel());
    setState(() {
      _loaded = false;
      _dirty = false;
      _saved = null;
      _stops = [];
      _note.text = '';
    });
    if (seller == null) return;
    _sub = widget.services.plannedRoutes.watch(seller, _day).listen((r) {
      setState(() {
        _saved = r;
        _loaded = true;
        if (!_dirty) {
          _stops = [...?r?.stops];
          _note.text = r?.note ?? '';
        }
      });
    }, onError: (Object e) => _toast('No se pudo leer la ruta: $e'));
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Cambios sin guardar'),
            content: const Text('¿Descartar los cambios de esta ruta?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Seguir editando'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  void _change(void Function() f) => setState(() {
    f();
    _dirty = true;
  });

  void _toggle(Place p) {
    final i = _stops.indexWhere((s) => s.placeId == p.id);
    if (i >= 0) {
      _change(() => _stops.removeAt(i));
    } else if (_stops.length >= AppConfig.plannedRouteMaxStops) {
      _toast('Máximo ${AppConfig.plannedRouteMaxStops} locales por día.');
    } else {
      _change(() => _stops.add(PlannedStop.fromPlace(p)));
    }
  }

  PlannedRoute get _draft => PlannedRoute(
    sellerId: _seller!,
    day: _day,
    stops: _stops,
    note: _note.text,
  );

  Future<void> _save() async {
    final route = _draft;
    if (route.error case final e?) return _toast(e);
    setState(() => _saving = true);
    try {
      await widget.services.plannedRoutes.save(
        route,
        adminId: widget.data.admin.id,
      );
      setState(() => _dirty = false);
      _toast('Ruta guardada. El vendedor la verá en "Ruta de hoy".');
    } catch (e) {
      _toast('No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    try {
      await widget.services.plannedRoutes.delete(_seller!, _day);
      setState(() {
        _dirty = false;
        _stops = [];
        _note.text = '';
      });
      _toast('Ruta borrada.');
    } catch (e) {
      _toast('No se pudo borrar: $e');
    }
  }

  /// Copia los locales de la ruta de otro día (por ejemplo, el mismo día
  /// de la semana pasada).
  Future<void> _copyFrom() async {
    final d = await showDatePicker(
      context: context,
      helpText: 'Copiar la ruta de qué día',
      initialDate: _day.subtract(const Duration(days: 7)),
      firstDate: DateTime(2026),
      lastDate: DateTime.now().add(const Duration(days: 60)),
    );
    if (d == null || !mounted) return;
    final other = await widget.services.plannedRoutes
        .watch(_seller!, d)
        .first
        .catchError((_) => null);
    if (other == null) return _toast('Ese día no tiene ruta.');
    final alive = {for (final p in widget.data.places) p.id};
    _change(() {
      _stops = [
        for (final s in other.stops)
          if (alive.contains(s.placeId)) s,
      ];
      if (_note.text.isEmpty) _note.text = other.note ?? '';
    });
    final gone = other.stops.length - _stops.length;
    _toast(
      'Copiados ${_stops.length} locales${gone > 0 ? ' ($gone ya no existen)' : ''}. '
      'Revisa y guarda.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final editor = _seller == null
        ? const Center(child: Text('No hay vendedores activos.'))
        : !_loaded
        ? const Center(child: CircularProgressIndicator())
        : _Editor(
            stops: _stops,
            note: _note,
            places: widget.data.places,
            query: _query,
            onQuery: (q) => setState(() => _query = q),
            onToggle: _toggle,
            onNoteChanged: () => setState(() => _dirty = true),
            onReorder: (from, to) =>
                _change(() => _stops.insert(to, _stops.removeAt(from))),
            onRemove: (i) => _change(() => _stops.removeAt(i)),
          );
    final map = _PlanMap(
      key: ValueKey('$_seller-$_day'),
      places: widget.data.places,
      stops: _stops,
      onToggle: _toggle,
      tiles: widget.services.mapTiles,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayBar(
          title: 'Planificar ruta',
          day: _day,
          onDay: (d) async {
            if (!await _confirmDiscard()) return;
            _day = dayOf(d);
            _listen();
          },
          users: widget.data.users,
          seller: _seller,
          allSellers: false,
          onSeller: (v) async {
            if (!await _confirmDiscard()) return;
            _seller = v;
            _listen();
          },
          extra: [
            FilledButton.icon(
              onPressed: _seller == null || _saving || !_dirty
                  ? null
                  : () => unawaited(_save()),
              icon: const Icon(Icons.save),
              label: Text(_dirty ? 'Guardar' : 'Guardado'),
            ),
            OutlinedButton.icon(
              onPressed: _seller == null ? null : () => unawaited(_copyFrom()),
              icon: const Icon(Icons.copy_all),
              label: const Text('Copiar de otro día'),
            ),
            if (_saved != null)
              TextButton.icon(
                onPressed: () => unawaited(_delete()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Borrar ruta'),
              ),
          ],
        ),
        Expanded(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 420, child: editor),
                    const VerticalDivider(width: 1),
                    Expanded(child: map),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: editor),
                    const Divider(height: 1),
                    Expanded(flex: 2, child: map),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Editor extends StatelessWidget {
  const _Editor({
    required this.stops,
    required this.note,
    required this.places,
    required this.query,
    required this.onQuery,
    required this.onToggle,
    required this.onNoteChanged,
    required this.onReorder,
    required this.onRemove,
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
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
              subtitle: Text(p.ruc),
              trailing: const Icon(Icons.add),
              onTap: () => onToggle(p),
            ),
          const SizedBox(height: 12),
          Text(
            stops.isEmpty
                ? 'Sin locales. Búscalos arriba o tócalos en el mapa.'
                : '${stops.length} locales, en orden (arrastra para cambiarlo)',
            style: text.bodySmall,
          ),
          Expanded(
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: stops.length,
              onReorderItem: onReorder,
              itemBuilder: (context, i) => ListTile(
                key: ValueKey(stops[i].placeId),
                dense: true,
                leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                title: Text(stops[i].name),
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
          ),
        ],
      ),
    );
  }
}

class _PlanMap extends StatelessWidget {
  const _PlanMap({
    super.key,
    required this.places,
    required this.stops,
    required this.onToggle,
    required this.tiles,
  });

  final List<Place> places;
  final List<PlannedStop> stops;
  final ValueChanged<Place> onToggle;
  final MapTiles? tiles;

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
            for (final p in places)
              Marker(
                point: toLl(p.position),
                width: order.containsKey(p.id) ? 28 : 18,
                height: order.containsKey(p.id) ? 28 : 18,
                child: MapPin(
                  color: order.containsKey(p.id)
                      ? scheme.tertiary
                      : Colors.grey,
                  label: order[p.id]?.toString(),
                  icon: Icons.circle,
                  tooltip:
                      '${p.name} · ${order.containsKey(p.id) ? 'tocar para quitar' : 'tocar para agregar'}',
                  onTap: () => onToggle(p),
                ),
              ),
          ],
        ),
        ...?tiles?.layers().skip(1),
      ],
    );
  }
}
