import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../home_page.dart';
import 'planned_uses_view.dart';
import 'stops_editor.dart';

/// Paso 10b: rutas guardadas con nombre ("Pedro – Lunes Norte"). Cada
/// vendedor puede tener varias; se editan cuando se quiera y se programan
/// por día de la semana y cada cuántas semanas (para rotarlas). El celular
/// usa sola la que toca cada día.
class RouteTemplatesView extends StatefulWidget {
  const RouteTemplatesView({
    super.key,
    required this.services,
    required this.data,
    this.now,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime? now;

  @override
  State<RouteTemplatesView> createState() => _RouteTemplatesViewState();
}

class _RouteTemplatesViewState extends State<RouteTemplatesView> {
  String? _filter; // vendedor de la lista (null = todos)

  // Ruta abierta en el editor.
  String? _id; // null = ninguna abierta
  bool _isNew = false;
  String? _seller;
  final _name = TextEditingController();
  final _note = TextEditingController();
  var _stops = <PlannedStop>[];
  var _weekdays = <int>{};
  int _every = 1;
  late DateTime _start;
  bool _active = true;
  bool _dirty = false;
  bool _saving = false;
  String _query = '';

  // Rutas de un día concreto de las próximas semanas (de todos), para no
  // repetir locales.
  static const _weeksAhead = 4;
  late final DateTime _today;
  List<PlannedRoute>? _dayRoutes; // null = aún no se leen
  bool _dayRoutesFailed = false;

  @override
  void initState() {
    super.initState();
    _today = dayOf(widget.now ?? DateTime.now());
    _start = RouteTemplate.mondayOf(_today);
    unawaited(_loadDayRoutes());
  }

  DateTime get _lastDay =>
      DateTime(_today.year, _today.month, _today.day + _weeksAhead * 7 - 1);

  Future<void> _loadDayRoutes() async {
    if (_dayRoutesFailed) setState(() => _dayRoutesFailed = false);
    try {
      final all = await widget.services.plannedRoutes.range(_today, _lastDay);
      if (mounted) setState(() => _dayRoutes = all);
    } catch (_) {
      if (mounted) setState(() => _dayRoutesFailed = true);
    }
  }

  /// Locales que ya están en otra ruta (guardada o de un día próximo).
  Map<String, String> get _planned {
    final uses = plannedUsesForTemplate(
      draft: _draft,
      dayRoutes: _dayRoutes ?? const [],
      templates: widget.data.templates,
      sellerIds: [for (final u in widget.data.sellers) u.id],
      from: _today,
      to: _lastDay,
    );
    return {
      for (final e in uses.entries)
        e.key: plannedUsesLabel(widget.data, e.value),
    };
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  List<RouteTemplate> get _list => [
    for (final t in widget.data.templates)
      if (_filter == null || t.sellerId == _filter) t,
  ];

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

  void _load(RouteTemplate t, {bool asNew = false}) => setState(() {
    _id = asNew ? RouteTemplate.newId(t.sellerId, DateTime.now()) : t.id;
    _isNew = asNew;
    _seller = t.sellerId;
    _name.text = asNew ? '${t.name} (copia)' : t.name;
    _note.text = t.note ?? '';
    _stops = [...t.stops];
    _weekdays = {...t.weekdays};
    _every = t.everyWeeks;
    _start = RouteTemplate.mondayOf(t.startWeek ?? _start);
    _active = t.active;
    _dirty = asNew;
  });

  Future<void> _open(RouteTemplate t) async {
    if (!await _confirmDiscard()) return;
    _load(t);
  }

  Future<void> _new() async {
    if (!await _confirmDiscard()) return;
    final seller =
        _filter ??
        (widget.data.sellers.isEmpty ? null : widget.data.sellers.first.id);
    if (seller == null) return _toast('No hay vendedores activos.');
    setState(() {
      _id = RouteTemplate.newId(seller, DateTime.now());
      _isNew = true;
      _seller = seller;
      _name.text = '';
      _note.text = '';
      _stops = [];
      _weekdays = {};
      _every = 1;
      _active = true;
      _dirty = false;
    });
  }

  RouteTemplate get _draft => RouteTemplate(
    id: _id!,
    sellerId: _seller!,
    name: _name.text,
    stops: _stops,
    note: _note.text,
    weekdays: _weekdays.toList()..sort(),
    everyWeeks: _every,
    startWeek: _start,
    active: _active,
  );

  void _toggle(Place p) {
    final i = _stops.indexWhere((s) => s.placeId == p.id);
    if (i >= 0) {
      _change(() => _stops.removeAt(i));
    } else if (_stops.length >= AppConfig.plannedRouteMaxStops) {
      _toast('Máximo ${AppConfig.plannedRouteMaxStops} locales.');
    } else {
      _change(() => _stops.add(PlannedStop.fromPlace(p)));
      if (_planned[p.id] case final label?) {
        _toast('Ojo: ${p.name} ya está planificado · $label');
      }
    }
  }

  Future<void> _save() async {
    final t = _draft;
    if (t.error case final e?) return _toast(e);
    setState(() => _saving = true);
    try {
      await widget.services.plannedRoutes.saveTemplate(
        t,
        adminId: widget.data.admin.id,
      );
      setState(() {
        _dirty = false;
        _isNew = false;
      });
      final clash = [
        for (final o in widget.data.templates)
          if (o.id != t.id &&
              o.sellerId == t.sellerId &&
              o.active &&
              o.weekdays.any(t.weekdays.contains) &&
              (o.everyWeeks == 1 || t.everyWeeks == 1 || _sameTurn(o, t)))
            o.name,
      ];
      _toast(
        clash.isEmpty
            ? 'Ruta guardada.'
            : 'Guardada. Ojo: algún día coincide con "${clash.first}"; '
                  'ese día se usa la primera por nombre.',
      );
    } catch (e) {
      _toast('No se pudo guardar: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// ¿Dos rutas con rotación caen la misma semana? (se prueba 8 semanas)
  static bool _sameTurn(RouteTemplate a, RouteTemplate b) {
    final start = RouteTemplate.mondayOf(DateTime.now());
    for (var w = 0; w < 8; w++) {
      for (final d in a.weekdays) {
        final day = DateTime(
          start.year,
          start.month,
          start.day + w * 7 + d - 1,
        );
        if (a.appliesOn(day) && b.appliesOn(day)) return true;
      }
    }
    return false;
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Borrar ruta guardada'),
        content: Text(
          'Se borra "${_name.text}". Las rutas de días pasados no cambian.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      if (!_isNew) await widget.services.plannedRoutes.deleteTemplate(_id!);
      setState(() {
        _id = null;
        _dirty = false;
      });
      _toast('Ruta borrada.');
    } catch (e) {
      _toast('No se pudo borrar: $e');
    }
  }

  Future<void> _pickStart() async {
    final d = await showDatePicker(
      context: context,
      helpText: 'Semana en que empieza la rotación',
      initialDate: _start,
      firstDate: DateTime(2026),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) _change(() => _start = RouteTemplate.mondayOf(d));
  }

  Widget _scheduleFields() {
    final sellers = [
      for (final u in widget.data.users)
        if (u.role == UserRole.seller) u,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nombre (ej.: Lunes Norte)',
            isDense: true,
          ),
          onChanged: (_) => setState(() => _dirty = true),
        ),
        DropdownButton<String>(
          value: _seller,
          isExpanded: true,
          items: [
            for (final u in sellers)
              DropdownMenuItem(
                value: u.id,
                child: Text('Vendedor: ${u.name.isEmpty ? u.email : u.name}'),
              ),
          ],
          // Cambiar de vendedor = nueva ruta para él (el id lleva su uid).
          onChanged: !_isNew
              ? null
              : (v) => _change(() {
                  _seller = v;
                  _id = RouteTemplate.newId(v!, DateTime.now());
                }),
        ),
        const SizedBox(height: 8),
        Text('Días', style: Theme.of(context).textTheme.labelLarge),
        Wrap(
          spacing: 4,
          children: [
            for (var d = 1; d <= 7; d++)
              FilterChip(
                label: Text(RouteTemplate.dayNames[d - 1]),
                selected: _weekdays.contains(d),
                onSelected: (on) => _change(() {
                  if (on) {
                    _weekdays.add(d);
                  } else {
                    _weekdays.remove(d);
                  }
                }),
              ),
          ],
        ),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<int>(
              value: _every,
              items: const [
                DropdownMenuItem(value: 1, child: Text('Todas las semanas')),
                DropdownMenuItem(value: 2, child: Text('Semana por medio')),
                DropdownMenuItem(value: 3, child: Text('Cada 3 semanas')),
                DropdownMenuItem(value: 4, child: Text('Cada 4 semanas')),
              ],
              onChanged: (v) => _change(() => _every = v ?? 1),
            ),
            if (_every > 1)
              TextButton.icon(
                onPressed: () => unawaited(_pickStart()),
                icon: const Icon(Icons.event, size: 18),
                label: Text('Desde la semana del ${formatDay(_start)}'),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Activa'),
          subtitle: const Text('Apagada no se usa en ningún día'),
          value: _active,
          onChanged: (v) => _change(() => _active = v),
        ),
        const Divider(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final list = _list;
    final text = Theme.of(context).textTheme;
    final listPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Rutas guardadas', style: text.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButton<String?>(
            value: _filter,
            isExpanded: true,
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Todos los vendedores'),
              ),
              for (final u in widget.data.users)
                if (u.role == UserRole.seller)
                  DropdownMenuItem(
                    value: u.id,
                    child: Text(u.name.isEmpty ? u.email : u.name),
                  ),
            ],
            onChanged: (v) => setState(() => _filter = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: () => unawaited(_new()),
            icon: const Icon(Icons.add),
            label: const Text('Nueva ruta guardada'),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Aún no hay rutas guardadas. Crea una y prográmala: '
                    'el vendedor la verá sola los días que toque.',
                  ),
                )
              : ListView(
                  children: [
                    for (final t in list)
                      ListTile(
                        selected: t.id == _id,
                        leading: Icon(
                          t.active ? Icons.bookmark : Icons.bookmark_border,
                        ),
                        title: Text(t.name),
                        subtitle: Text(
                          '${widget.data.userName(t.sellerId)}\n'
                          '${t.stops.length} locales · ${t.scheduleLabel}'
                          '${t.active ? '' : ' · apagada'}',
                        ),
                        isThreeLine: true,
                        onTap: () => unawaited(_open(t)),
                      ),
                  ],
                ),
        ),
      ],
    );
    if (_id == null) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 320, child: listPanel),
          const VerticalDivider(width: 1),
          const Expanded(
            child: Center(
              child: Text('Elige una ruta de la lista o crea una nueva.'),
            ),
          ),
        ],
      );
    }
    final planned = _planned;
    final editor = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _saving || !_dirty ? null : () => unawaited(_save()),
                icon: const Icon(Icons.save),
                label: Text(_dirty ? 'Guardar' : 'Guardada'),
              ),
              OutlinedButton.icon(
                onPressed: _isNew ? null : () => _load(_draft, asNew: true),
                icon: const Icon(Icons.copy),
                label: const Text('Duplicar'),
              ),
              TextButton.icon(
                onPressed: () => unawaited(_delete()),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Borrar'),
              ),
            ],
          ),
        ),
        Expanded(
          child: StopsEditor(
            key: ValueKey(_id),
            top: [_scheduleFields()],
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
          ),
        ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 300, child: listPanel),
        const VerticalDivider(width: 1),
        SizedBox(width: 430, child: editor),
        if (wide) ...[
          const VerticalDivider(width: 1),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PlannedLegend(
                  places: widget.data.places,
                  stops: _stops,
                  planned: planned,
                  loading: _dayRoutes == null,
                  failed: _dayRoutesFailed,
                  onRetry: () => unawaited(_loadDayRoutes()),
                  scope: const Text(
                    'Se revisan las otras rutas guardadas activas y las rutas '
                    'de un día de las próximas $_weeksAhead semanas.',
                  ),
                ),
                Expanded(
                  child: PlanMap(
                    key: ValueKey('map-$_id'),
                    places: widget.data.places,
                    stops: _stops,
                    planned: planned,
                    onToggle: _toggle,
                    tiles: widget.services.mapTiles,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
