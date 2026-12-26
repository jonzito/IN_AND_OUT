import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../common/xlsx.dart';
import '../home_page.dart';
import '../visits_report/visits_report_page.dart';
import '../visits_report/visits_report_repository.dart';
import 'progress.dart';
import 'results_workbook.dart';

/// "Avance": qué hicieron y qué falta en el día, con descarga a Excel.
class ProgressPage extends StatefulWidget {
  const ProgressPage({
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
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  late DateTime _day = dayOf(widget.today ?? DateTime.now());
  String? _seller;
  bool _onlyMissing = false;
  List<AdminVisit>? _visits;
  List<PlannedRoute>? _dayRoutes;
  String? _error;
  bool _exporting = false;
  StreamSubscription<List<AdminVisit>>? _sub;

  /// Más días a la vez gastarían muchas lecturas del plan gratis.
  static const _maxDays = 31;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _load() {
    unawaited(_sub?.cancel());
    final day = _day;
    setState(() {
      _visits = null;
      _dayRoutes = null;
      _error = null;
    });
    void failed(Object e) {
      if (mounted && day == _day) {
        setState(() => _error = 'No se pudo leer el avance: $e');
      }
    }

    _sub = widget.services.visits
        .watchDay(day)
        .listen((v) => setState(() => _visits = v), onError: failed);
    unawaited(
      widget.services.plannedRoutes.range(day, day).then((r) {
        if (mounted && day == _day) setState(() => _dayRoutes = r);
      }, onError: failed),
    );
  }

  /// Filas de un día: la ruta de cada vendedor es la de ese día o la
  /// guardada que le toque.
  List<ProgressRow> _rows(
    DateTime day,
    List<PlannedRoute> dayRoutes,
    List<AdminVisit> visits,
  ) {
    bool mine(String id) => _seller == null || id == _seller;
    final own = {
      for (final r in dayRoutes)
        if (r.dateKey == PlannedRoute.dayKey(day)) r.sellerId: r,
    };
    final sellers = {for (final s in widget.data.sellers) s.id, ...own.keys};
    final rows = progressOfDay(
      day: day,
      routes: [
        for (final id in sellers)
          if (mine(id)) ?widget.data.routeFor(id, day, own[id]),
      ],
      visits: visits.where((v) => mine(v.visit.sellerId)),
    );
    final names = {
      for (final r in rows)
        r.sellerId: widget.data.userName(r.sellerId).toLowerCase(),
    };
    final order = names.keys.toList()
      ..sort((a, b) => names[a]!.compareTo(names[b]!));
    return [for (final id in order) ...rows.where((r) => r.sellerId == id)];
  }

  void _toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _export() async {
    final range = await showDateRangePicker(
      context: context,
      helpText: 'Días que quieres descargar',
      saveText: 'Descargar',
      initialDateRange: DateTimeRange(start: _day, end: _day),
      firstDate: DateTime(2026),
      lastDate: DateTime.now().isAfter(_day) ? DateTime.now() : _day,
    );
    if (range == null || !mounted) return;
    final days = [
      for (
        var d = dayOf(range.start);
        !d.isAfter(range.end);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
    if (days.length > _maxDays) {
      _toast('Descarga como máximo $_maxDays días a la vez.');
      return;
    }
    setState(() => _exporting = true);
    try {
      final s = widget.services;
      final end = DateTime(days.last.year, days.last.month, days.last.day + 1);
      final (visits, planned, answers, forms) = await (
        s.visits.range(days.first, end),
        s.plannedRoutes.range(days.first, days.last),
        s.formAnswers.range(days.first, end),
        s.forms.watchForms().first,
      ).wait;
      final bytes = writeXlsx(
        resultsWorkbook(
          rows: [
            for (final d in days)
              ..._rows(d, planned, [
                for (final v in visits)
                  if (dayOf(v.visit.checkInAt.toLocal()) == d) v,
              ]),
          ],
          answers: [
            for (final a in answers)
              if (_seller == null || a.sellerId == _seller) a,
          ],
          forms: forms,
          sellerName: widget.data.userName,
        ),
      );
      final first = PlannedRoute.dayKey(days.first);
      final last = PlannedRoute.dayKey(days.last);
      await s.files.saveXlsx(
        'avance-$first${first == last ? '' : '-a-$last'}.xlsx',
        bytes,
      );
    } catch (e) {
      if (mounted) _toast('No se pudo descargar: $e');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  void _openVisit(AdminVisit v) => unawaited(
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: VisitCard(
              item: v,
              data: widget.data,
              services: widget.services,
              initiallyExpanded: true,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final visits = _visits, routes = _dayRoutes;
    final all = visits == null || routes == null
        ? null
        : _rows(_day, routes, visits);
    final rows = [
      for (final r in all ?? const <ProgressRow>[])
        if (!_onlyMissing || r.missing.isNotEmpty) r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayBar(
          title: 'Avance',
          day: _day,
          onDay: (d) {
            _day = dayOf(d);
            _load();
          },
          users: widget.data.users,
          seller: _seller,
          onSeller: (v) => setState(() => _seller = v),
          extra: [
            FilterChip(
              label: const Text('Solo lo que falta'),
              selected: _onlyMissing,
              onSelected: (v) => setState(() => _onlyMissing = v),
            ),
            FilledButton.tonalIcon(
              onPressed: _exporting ? null : _export,
              icon: const Icon(Icons.download),
              label: Text(_exporting ? 'Preparando…' : 'Descargar Excel'),
            ),
          ],
        ),
        if (all != null) _Summary(rows: all),
        const SizedBox(height: 8),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!))
              : all == null
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
              ? Center(
                  child: Text(
                    all.isEmpty
                        ? 'No hay rutas ni visitas este día.'
                        : 'No falta nada.',
                  ),
                )
              : _Table(rows: rows, data: widget.data, onOpen: _openVisit),
        ),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.rows});

  final List<ProgressRow> rows;

  @override
  Widget build(BuildContext context) {
    final visited = rows.where((r) => r.visit != null).length;
    final complete = rows.where((r) => r.isComplete).length;
    final open = rows.where((r) => r.inProgress).length;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        [
          '$complete completos',
          '${visited - complete - open} incompletos',
          '${rows.length - visited} sin visitar',
          if (open > 0) '$open en curso',
        ].join(' · '),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.rows, required this.data, required this.onOpen});

  final List<ProgressRow> rows;
  final AdminData data;
  final ValueChanged<AdminVisit> onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    DataRow row(ProgressRow r) {
      final v = r.visit;
      final missing = r.missing;
      String part(int done, int total) => total == 0 ? '—' : '$done de $total';
      return DataRow(
        color: missing.isEmpty
            ? null
            : WidgetStatePropertyAll(
                scheme.errorContainer.withValues(alpha: v == null ? 0.6 : 0.3),
              ),
        cells: [
          DataCell(Text(data.userName(r.sellerId))),
          DataCell(
            Text(r.planned ? r.placeName : '${r.placeName} (fuera de ruta)'),
          ),
          DataCell(
            Text(
              v == null
                  ? 'No'
                  : '${formatHour(v.start)}–'
                        '${v.end == null ? 'en curso' : formatHour(v.end!)}',
            ),
          ),
          // Junto al local: lo que falta se ve sin desplazar la tabla.
          DataCell(
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Tooltip(
                message: missing.join(', '),
                child: Text(
                  r.inProgress
                      ? 'En curso'
                      : missing.isEmpty
                      ? 'Nada'
                      : missing.join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: missing.isEmpty
                      ? null
                      : TextStyle(
                          color: scheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                ),
              ),
            ),
          ),
          DataCell(
            v == null
                ? const SizedBox.shrink()
                : TextButton(
                    onPressed: () => onOpen(v),
                    child: const Text('Ver'),
                  ),
          ),
          DataCell(Text(v == null ? '—' : '${v.before} / ${v.after}')),
          DataCell(
            Text(
              v == null
                  ? '—'
                  : part(
                      v.tasksDone.length,
                      v.tasksDone.length + v.tasksPending.length,
                    ),
            ),
          ),
          DataCell(
            Text(
              v == null
                  ? '—'
                  : part(
                      v.forms
                          .where((f) => f.state == FormProgress.complete)
                          .length,
                      v.forms.length,
                    ),
            ),
          ),
          DataCell(
            Text(switch (v?.orderUnits) {
              null || 0 => '—',
              final n => '$n u.',
            }),
          ),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 24),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: DataTable(
              columnSpacing: 24,
              columns: const [
                DataColumn(label: Text('Vendedor')),
                DataColumn(label: Text('Local')),
                DataColumn(label: Text('Visita')),
                DataColumn(label: Text('Falta')),
                DataColumn(label: SizedBox.shrink()),
                DataColumn(label: Text('Fotos antes / después')),
                DataColumn(label: Text('Actividades')),
                DataColumn(label: Text('Formularios')),
                DataColumn(label: Text('Pedido')),
              ],
              rows: [for (final r in rows) row(r)],
            ),
          ),
        ),
      ),
    );
  }
}
