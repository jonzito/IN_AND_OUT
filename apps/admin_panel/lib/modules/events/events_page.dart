import 'dart:async';

import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../home_page.dart';
import '../orders_admin/orders_admin_repository.dart';
import '../visits_report/visits_report_page.dart' show VisitCard;
import 'events.dart';

/// Panel de eventos: todos los movimientos de los vendedores, con filtros y
/// agrupados como quiera el administrador (hasta dos niveles).
class EventsPage extends StatefulWidget {
  const EventsPage({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;

  /// Para las pruebas (por defecto, hoy).
  final DateTime? today;

  @override
  State<EventsPage> createState() => _EventsPageState();
}

enum _Period {
  today('Hoy', 0, 1),
  yesterday('Ayer', -1, 0),
  week('7 días', -6, 1),
  month('30 días', -29, 1);

  const _Period(this.label, this.fromOffset, this.toOffset);
  final String label;
  final int fromOffset;
  final int toOffset;
}

class _EventsPageState extends State<EventsPage> {
  /// null = un día elegido en el calendario.
  _Period? _period = _Period.today;
  late DateTime _from;
  late DateTime _to;

  EventGroup _group = EventGroup.seller;
  EventGroup _subgroup = EventGroup.none;
  bool _newest = true;

  String? _seller;
  String? _place;
  final _kinds = <EventKind>{};
  bool _onlyFlagged = false;
  String _query = '';

  /// Grupos cerrados por el administrador (`grupo` o `grupo/subgrupo`).
  final _closed = <String>{};

  EventsInput? _input;
  String? _error;
  StreamSubscription<EventsInput>? _sub;

  DateTime get _today => dayOf(widget.today ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _applyPeriod(_Period.today);
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _applyPeriod(_Period p) {
    final d = _today;
    _period = p;
    _from = DateTime(d.year, d.month, d.day + p.fromOffset);
    _to = DateTime(d.year, d.month, d.day + p.toOffset);
    _listen();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    setState(() {
      _input = null;
      _error = null;
    });
    _sub = widget.services.events
        .watch(_from, _to)
        .listen(
          (v) => setState(() => _input = v),
          onError: (Object e) =>
              setState(() => _error = 'No se pudieron leer los eventos: $e'),
        );
  }

  Future<void> _setPeriod(_Period p) async {
    if (p == _Period.month) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('30 días'),
          content: const Text(
            'Con el plan gratis de Firebase hay 50 000 lecturas al día. '
            '30 días con muchos vendedores pueden gastar varios miles. '
            '¿Cargar igual?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cargar'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    _applyPeriod(p);
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _from,
      firstDate: DateTime(2026),
      lastDate: _today,
    );
    if (d == null || !mounted) return;
    _period = null;
    _from = dayOf(d);
    _to = DateTime(d.year, d.month, d.day + 1);
    _listen();
  }

  String _name(String id) => widget.data.userName(id);

  String _taskTitle(String id) {
    for (final t in widget.data.tasks) {
      if (t.task.id == id) return t.task.title;
    }
    return 'Actividad borrada';
  }

  Future<void> _copy(List<PanelEvent> list) async {
    await Clipboard.setData(ClipboardData(text: eventsToTsv(list, _name)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copiado. Pégalo en Excel (Ctrl+V).')),
    );
  }

  /// Grupos, subgrupos y eventos en una sola lista plana: así solo se
  /// dibuja lo que se ve, aunque haya miles.
  List<_Row> _rows(List<PanelEvent> events) {
    if (_group == EventGroup.none) {
      return [for (final e in events) _Row.event(e)];
    }
    final rows = <_Row>[];
    for (final g in groupEvents(events, _group, _name)) {
      rows.add(_Row.header(g, g.key, 0));
      if (_closed.contains(g.key)) continue;
      if (_subgroup == EventGroup.none) {
        rows.addAll([for (final e in g.events) _Row.event(e)]);
        continue;
      }
      for (final s in groupEvents(g.events, _subgroup, _name)) {
        final path = '${g.key}/${s.key}';
        rows.add(_Row.header(s, path, 1));
        if (_closed.contains(path)) continue;
        rows.addAll([for (final e in s.events) _Row.event(e)]);
      }
    }
    return rows;
  }

  /// Cierra o abre todos los grupos del primer nivel.
  void _toggleAll(List<PanelEvent> events) => setState(() {
    if (_closed.isNotEmpty) {
      _closed.clear();
    } else {
      _closed.addAll([
        for (final g in groupEvents(events, _group, _name)) g.key,
      ]);
    }
  });

  Future<void> _open(PanelEvent e) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (e.visit case final v?)
                VisitCard(
                  item: v,
                  data: widget.data,
                  services: widget.services,
                  initiallyExpanded: true,
                )
              else if (e.order case final o?)
                _OrderDetail(item: o, sellerName: _name(e.sellerId)),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final input = _input;
    final all = input == null
        ? const <PanelEvent>[]
        : buildEvents(
            input,
            from: _from,
            to: _to,
            places: widget.data.places,
            taskTitle: _taskTitle,
          );
    final list = sortEvents(
      EventFilter(
        sellerId: _seller,
        placeId: _place,
        kinds: _kinds,
        onlyFlagged: _onlyFlagged,
        query: _query,
      ).apply(all, _name),
      newest: _newest,
    );
    final rows = _rows(list);
    final flagged = list.where((e) => e.flags.isNotEmpty).length;
    final text = Theme.of(context).textTheme;
    final manyDays = _to.difference(_from).inHours > 25;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          sliver: SliverList.list(
            children: [
              _periodBar(text, list),
              const SizedBox(height: 8),
              _filterBar(all),
              const SizedBox(height: 8),
              _kindChips(),
              const SizedBox(height: 8),
              _groupBar(list),
              const SizedBox(height: 8),
              if (input != null)
                Text(
                  '${list.length} ${list.length == 1 ? 'evento' : 'eventos'}'
                  ' · $flagged con marcas'
                  ' · ${input.documents} lecturas de la cuota diaria',
                  style: text.bodySmall,
                ),
              if (input?.truncated ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Hay demasiados registros y faltan los más viejos. Elige '
                    'menos días.',
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_error != null || input == null || list.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: _error != null
                  ? Text(_error!)
                  : input == null
                  ? const CircularProgressIndicator()
                  : Text(
                      all.isEmpty
                          ? 'No hay eventos en estas fechas.'
                          : 'Ningún evento cumple los filtros.',
                    ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, i) {
                final row = rows[i];
                if (row.section case final s?) {
                  return _GroupHeader(
                    section: s,
                    level: row.level,
                    open: !_closed.contains(row.path),
                    onTap: () => setState(() {
                      if (!_closed.remove(row.path)) _closed.add(row.path);
                    }),
                  );
                }
                final e = row.event!;
                return _EventTile(
                  event: e,
                  sellerName: _name(e.sellerId),
                  showDay: manyDays,
                  onTap: e.visit == null && e.order == null
                      ? null
                      : () => unawaited(_open(e)),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _periodBar(TextTheme text, List<PanelEvent> list) => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text('Eventos', style: text.titleLarge),
      SegmentedButton<_Period>(
        segments: [
          for (final p in _Period.values)
            ButtonSegment(value: p, label: Text(p.label)),
        ],
        selected: {?_period},
        emptySelectionAllowed: true,
        showSelectedIcon: false,
        onSelectionChanged: (s) {
          if (s.isNotEmpty) unawaited(_setPeriod(s.first));
        },
      ),
      OutlinedButton.icon(
        onPressed: _pickDay,
        icon: const Icon(Icons.calendar_today, size: 18),
        label: Text(_period == null ? formatDay(_from) : 'Elegir día'),
      ),
      FilledButton.tonalIcon(
        onPressed: list.isEmpty ? null : () => _copy(list),
        icon: const Icon(Icons.copy),
        label: const Text('Copiar para Excel'),
      ),
    ],
  );

  Widget _filterBar(List<PanelEvent> all) {
    final sellers = [
      for (final u in widget.data.users)
        if (u.role == UserRole.seller) u,
    ];
    // Solo los locales con movimientos en estas fechas (más el elegido).
    final places = <String, String>{
      for (final e in all) ?e.placeId: e.placeName ?? 'Local sin nombre',
    };
    if (_place case final id?) {
      places[id] ??= widget.data.place(id)?.name ?? 'Local eliminado';
    }
    final sorted = places.entries.toList()
      ..sort((a, b) => plainText(a.value).compareTo(plainText(b.value)));
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<String?>(
          value: _seller,
          items: [
            const DropdownMenuItem(child: Text('Todos los vendedores')),
            for (final u in sellers)
              DropdownMenuItem(value: u.id, child: Text(_name(u.id))),
          ],
          onChanged: (v) => setState(() => _seller = v),
        ),
        DropdownButton<String?>(
          value: _place,
          items: [
            const DropdownMenuItem(child: Text('Todos los locales')),
            for (final p in sorted)
              DropdownMenuItem(value: p.key, child: Text(p.value)),
          ],
          onChanged: (v) => setState(() => _place = v),
        ),
        SizedBox(
          width: 240,
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar en los eventos',
              isDense: true,
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        FilterChip(
          label: const Text('Solo marcados'),
          selected: _onlyFlagged,
          onSelected: (v) => setState(() => _onlyFlagged = v),
        ),
      ],
    );
  }

  Widget _kindChips() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (final k in EventKind.values)
        FilterChip(
          avatar: Icon(_icon(k), size: 16),
          showCheckmark: false,
          label: Text(k.label),
          selected: _kinds.contains(k),
          onSelected: (v) =>
              setState(() => v ? _kinds.add(k) : _kinds.remove(k)),
        ),
    ],
  );

  Widget _groupBar(List<PanelEvent> list) => Wrap(
    spacing: 12,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      const Text('Agrupar por'),
      DropdownButton<EventGroup>(
        key: const ValueKey('group'),
        value: _group,
        items: [
          for (final g in EventGroup.values)
            DropdownMenuItem(value: g, child: Text(g.label)),
        ],
        onChanged: (g) => setState(() {
          _group = g!;
          if (_subgroup == g || g == EventGroup.none) {
            _subgroup = EventGroup.none;
          }
          _closed.clear();
        }),
      ),
      if (_group != EventGroup.none) ...[
        const Text('y dentro por'),
        DropdownButton<EventGroup>(
          key: const ValueKey('subgroup'),
          value: _subgroup,
          items: [
            for (final g in EventGroup.values)
              if (g != _group) DropdownMenuItem(value: g, child: Text(g.label)),
          ],
          onChanged: (g) => setState(() {
            _subgroup = g!;
            _closed.clear();
          }),
        ),
        TextButton.icon(
          onPressed: list.isEmpty ? null : () => _toggleAll(list),
          icon: Icon(_closed.isEmpty ? Icons.unfold_less : Icons.unfold_more),
          label: Text(_closed.isEmpty ? 'Cerrar grupos' : 'Abrir grupos'),
        ),
      ],
      TextButton.icon(
        onPressed: () => setState(() => _newest = !_newest),
        icon: Icon(_newest ? Icons.arrow_downward : Icons.arrow_upward),
        label: Text(_newest ? 'Lo más nuevo primero' : 'Lo más viejo primero'),
      ),
    ],
  );
}

/// Fila de la lista plana: encabezado de grupo o evento.
class _Row {
  _Row.header(EventSection this.section, this.path, this.level) : event = null;
  _Row.event(PanelEvent this.event) : section = null, path = '', level = 0;

  final EventSection? section;
  final String path;
  final int level;
  final PanelEvent? event;
}

IconData _icon(EventKind k) => switch (k) {
  EventKind.shiftStart => Icons.play_circle_outline,
  EventKind.placeCreated => Icons.add_business_outlined,
  EventKind.visitIn => Icons.login,
  EventKind.passedBy => Icons.directions_walk,
  EventKind.order => Icons.receipt_long_outlined,
  EventKind.photos => Icons.photo_camera_outlined,
  EventKind.tasks => Icons.checklist,
  EventKind.visitOut => Icons.logout,
  EventKind.shiftEnd => Icons.stop_circle_outlined,
};

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.section,
    required this.level,
    required this.open,
    required this.onTap,
  });

  final EventSection section;
  final int level;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = section.events.length;
    return Padding(
      padding: EdgeInsets.only(top: level == 0 ? 12 : 4, left: level * 16),
      child: Material(
        color: level == 0
            ? theme.colorScheme.surfaceContainerHighest
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Icon(open ? Icons.expand_more : Icons.chevron_right, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    section.title,
                    style: level == 0
                        ? theme.textTheme.titleMedium
                        : theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  '$n ${n == 1 ? 'evento' : 'eventos'}'
                  '${section.flagged == 0 ? '' : ' · ${section.flagged} con marcas'}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.sellerName,
    required this.showDay,
    this.onTap,
  });

  final PanelEvent event;
  final String sellerName;
  final bool showDay;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = event;
    final error = theme.colorScheme.error;
    return ListTile(
      dense: true,
      onTap: onTap,
      leading: Icon(
        _icon(e.kind),
        color: e.flags.isEmpty ? theme.colorScheme.primary : error,
      ),
      title: Text(
        [e.kind.label, sellerName, ?e.placeName].join(' · '),
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: e.detail.isEmpty && e.flags.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (e.detail.isNotEmpty) Text(e.detail),
                if (e.flags.isNotEmpty)
                  Text(e.flags.join(' · '), style: TextStyle(color: error)),
              ],
            ),
      trailing: Text(
        showDay
            ? '${formatDay(e.at).substring(0, 5)}  ${formatHour(e.at)}'
            : formatHour(e.at),
        style: theme.textTheme.bodyMedium,
      ),
    );
  }
}

class _OrderDetail extends StatelessWidget {
  const _OrderDetail({required this.item, required this.sellerName});

  final AdminOrder item;
  final String sellerName;

  @override
  Widget build(BuildContext context) {
    final o = item.order;
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pedido · ${o.placeName} · $sellerName',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final l in o.lines)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(l.product),
              subtitle: Text(l.code),
              trailing: Text('${l.quantity} u.'),
            ),
          if (o.comment case final c?) Text('Comentario: $c'),
          for (final f in item.flagLabels)
            Text(
              f,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}
