import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../home_page.dart';
import 'planned_uses_view.dart';
import 'route_templates_view.dart';
import 'stops_editor.dart';

/// Paso 10: el administrador arma la ruta del día de cada vendedor (lista
/// de locales en orden). El vendedor la ve en su celular ("Ruta de hoy") y
/// el mapa de rutas muestra cuánto cumplió.
///
/// Paso 10b: dos modos. "Por día" (la ruta de un día concreto) y "Rutas
/// guardadas" (con nombre, programadas por día de la semana y en rotación).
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
  int _mode = 0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<int>(
            segments: const [
              ButtonSegment(
                value: 0,
                icon: Icon(Icons.today),
                label: Text('Ruta de un día'),
              ),
              ButtonSegment(
                value: 1,
                icon: Icon(Icons.bookmarks_outlined),
                label: Text('Rutas guardadas'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (v) => setState(() => _mode = v.first),
          ),
        ),
      ),
      Expanded(
        child: _mode == 0
            ? DayPlanner(
                services: widget.services,
                data: widget.data,
                today: widget.today,
              )
            : RouteTemplatesView(services: widget.services, data: widget.data),
      ),
    ],
  );
}

/// Ruta de un vendedor en un día concreto.
class DayPlanner extends StatefulWidget {
  const DayPlanner({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime? today;

  @override
  State<DayPlanner> createState() => _DayPlannerState();
}

class _DayPlannerState extends State<DayPlanner> {
  late DateTime _day;
  String? _seller;
  PlannedRoute? _saved;

  /// Paso 10b: ruta guardada programada para este día (si no hay una
  /// propia del día).
  RouteTemplate? _template;
  int _templateCount = 0;
  bool _loaded = false;
  var _stops = <PlannedStop>[];
  final _note = TextEditingController();
  bool _dirty = false;
  bool _saving = false;
  String _query = '';
  StreamSubscription<PlannedRoute?>? _sub;

  // Rutas de todos en los días que se revisan, para no repetir locales.
  PlannedWindow _window = PlannedWindow.week;
  List<PlannedRoute>? _others; // null = aún no se leen
  (DateTime, DateTime)? _othersRange;
  bool _othersFailed = false;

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
    unawaited(_loadOthers());
    _sub = widget.services.plannedRoutes.watch(seller, _day).listen((r) {
      final programmed = templatesOn(widget.data.templates, seller, _day);
      setState(() {
        _saved = r;
        _loaded = true;
        _template = r == null && programmed.isNotEmpty
            ? programmed.first
            : null;
        _templateCount = programmed.length;
        if (!_dirty) {
          final shown = r ?? _template?.forDay(_day);
          _stops = [...?shown?.stops];
          _note.text = shown?.note ?? '';
        }
      });
    }, onError: (Object e) => _toast('No se pudo leer la ruta: $e'));
  }

  Future<void> _loadOthers() async {
    final range = _window.around(_day);
    setState(() {
      // Mismos días: se deja lo que ya se veía mientras se vuelve a leer.
      if (range != _othersRange) _others = null;
      _othersRange = range;
      _othersFailed = false;
    });
    try {
      final all = await widget.services.plannedRoutes.range(range.$1, range.$2);
      if (!mounted || range != _othersRange) return;
      setState(() => _others = all);
    } catch (_) {
      if (!mounted || range != _othersRange) return;
      setState(() => _othersFailed = true);
    }
  }

  /// Locales que ya están en otra ruta en los días revisados.
  Map<String, String> get _planned {
    final (from, to) = _window.around(_day);
    final uses = plannedUsesBetween(
      dayRoutes: _others ?? const [],
      templates: widget.data.templates,
      sellerIds: [for (final u in widget.data.sellers) u.id],
      from: from,
      to: to,
      exceptSellerId: _seller,
      exceptDay: _day,
    );
    return {
      for (final e in uses.entries)
        e.key: plannedUsesLabel(widget.data, e.value),
    };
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
      if (_planned[p.id] case final label?) {
        _toast('Ojo: ${p.name} ya está planificado · $label');
      }
    }
  }

  PlannedRoute get _draft => PlannedRoute(
    sellerId: _seller!,
    day: _day,
    stops: _stops,
    note: _note.text,
    templateName: _template?.name,
  );

  /// Carga los locales de una ruta guardada (para ajustarla solo este día).
  void _useTemplate(RouteTemplate t) => _change(() {
    _stops = [
      for (final s in t.stops)
        if (widget.data.place(s.placeId) != null) s,
    ];
    _note.text = t.note ?? '';
  });

  List<RouteTemplate> get _sellerTemplates => [
    for (final t in widget.data.templates)
      if (t.sellerId == _seller) t,
  ];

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
    final planned = _planned;
    final editor = _seller == null
        ? const Center(child: Text('No hay vendedores activos.'))
        : !_loaded
        ? const Center(child: CircularProgressIndicator())
        : StopsEditor(
            stops: _stops,
            note: _note,
            places: widget.data.places,
            planned: planned,
            query: _query,
            onQuery: (q) => setState(() => _query = q),
            onToggle: _toggle,
            onNoteChanged: () => setState(() => _dirty = true),
            onReorder: (from, to) =>
                _change(() => _stops.insert(to, _stops.removeAt(from))),
            onRemove: (i) => _change(() => _stops.removeAt(i)),
            onAutoOrder: () => _change(() => _stops = shortestOrder(_stops)),
            top: [
              if (_saved == null && _template != null)
                _Banner(
                  'Este día usa la ruta guardada "${_template!.name}" '
                  '(${_template!.scheduleLabel}). Si la cambias aquí y '
                  'guardas, queda una ruta solo para este día.'
                  '${_templateCount > 1 ? ' Ojo: hay $_templateCount rutas guardadas programadas para este día; se usa la primera.' : ''}',
                ),
              if (_saved?.isExplicit == true &&
                  templatesOn(widget.data.templates, _seller!, _day).isNotEmpty)
                const _Banner(
                  'Este día tiene su propia ruta: reemplaza a la ruta '
                  'guardada programada. Bórrala para volver a la programada.',
                ),
            ],
          );
    final map = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlannedLegend(
          places: widget.data.places,
          stops: _stops,
          planned: planned,
          loading: _others == null,
          failed: _othersFailed,
          onRetry: () => unawaited(_loadOthers()),
          scope: DropdownButton<PlannedWindow>(
            value: _window,
            isDense: true,
            items: [
              for (final w in PlannedWindow.values)
                DropdownMenuItem(value: w, child: Text('Revisar: ${w.label}')),
            ],
            onChanged: (w) {
              if (w == null) return;
              _window = w;
              unawaited(_loadOthers());
            },
          ),
        ),
        Expanded(
          child: PlanMap(
            key: ValueKey('$_seller-$_day'),
            places: widget.data.places,
            stops: _stops,
            planned: planned,
            onToggle: _toggle,
            tiles: widget.services.mapTiles,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayBar(
          title: 'Ruta del día',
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
            if (_sellerTemplates.isNotEmpty)
              PopupMenuButton<RouteTemplate>(
                tooltip: 'Usar una ruta guardada',
                onSelected: _useTemplate,
                itemBuilder: (_) => [
                  for (final t in _sellerTemplates)
                    PopupMenuItem(value: t, child: Text(t.name)),
                ],
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.bookmarks_outlined, size: 18),
                      SizedBox(width: 6),
                      Text('Usar ruta guardada'),
                    ],
                  ),
                ),
              ),
            if (_saved != null)
              TextButton.icon(
                onPressed: () => unawaited(_delete()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Borrar ruta de este día'),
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

class _Banner extends StatelessWidget {
  const _Banner(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.secondaryContainer,
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(padding: const EdgeInsets.all(12), child: Text(text)),
  );
}
