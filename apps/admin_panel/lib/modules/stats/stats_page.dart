import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../home_page.dart';
import 'stats.dart';

/// Paso 10: estadísticas por vendedor y por local en un período.
class StatsPage extends StatefulWidget {
  const StatsPage({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime? today;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

enum StatsPeriod {
  today('Hoy', 0, 1),
  yesterday('Ayer', -1, 0),
  week('Últimos 7 días', -6, 1),
  month('Últimos 30 días', -29, 1);

  const StatsPeriod(this.label, this.fromOffset, this.toOffset);
  final String label;
  final int fromOffset;
  final int toOffset;

  (DateTime, DateTime) range(DateTime today) {
    final d = dayOf(today);
    return (
      DateTime(d.year, d.month, d.day + fromOffset),
      DateTime(d.year, d.month, d.day + toOffset),
    );
  }
}

class _StatsPageState extends State<StatsPage> {
  StatsPeriod _period = StatsPeriod.today;
  StatsReport? _report;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final (from, to) = _period.range(widget.today ?? DateTime.now());
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final input = await widget.services.stats.load(from, to);
      if (!mounted) return;
      setState(
        () => _report = computeStats(
          input,
          now: widget.today,
          templates: widget.data.templates,
          from: from,
          to: to,
        ),
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo calcular: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setPeriod(StatsPeriod p) async {
    if (p == StatsPeriod.month) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('30 días'),
          content: const Text(
            'Con el plan gratis de Firebase hay 50 000 lecturas al día. '
            '30 días con muchos vendedores pueden gastar varios miles. '
            '¿Calcular igual?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Calcular'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    _period = p;
    await _load();
  }

  String _name(String id) => widget.data.userName(id);

  Future<void> _copy(StatsReport r) async {
    await Clipboard.setData(
      ClipboardData(text: statsToTsv(r, _name, _period.label)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copiado. Pégalo en Excel (Ctrl+V).')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final text = Theme.of(context).textTheme;
    String dur(Duration? d) => d == null ? '—' : formatDuration(d);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Estadísticas', style: text.titleLarge),
            SegmentedButton<StatsPeriod>(
              segments: [
                for (final p in StatsPeriod.values)
                  ButtonSegment(value: p, label: Text(p.label)),
              ],
              selected: {_period},
              onSelectionChanged: _loading
                  ? null
                  : (s) => unawaited(_setPeriod(s.first)),
            ),
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _loading ? null : () => unawaited(_load()),
              icon: const Icon(Icons.refresh),
            ),
            if (r != null)
              FilledButton.tonalIcon(
                onPressed: r.sellers.isEmpty ? null : () => _copy(r),
                icon: const Icon(Icons.copy),
                label: const Text('Copiar para Excel'),
              ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(_error!)),
        if (r != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _Tile('Visitas', '${r.visits}'),
              _Tile('Marcadas ("sabidos")', '${r.flagged}'),
              _Tile('Pedidos', '${r.orders}'),
              _Tile('Unidades pedidas', '${r.units}'),
            ],
          ),
          const SizedBox(height: 20),
          Text('Por vendedor', style: text.titleMedium),
          if (r.sellers.isEmpty)
            const Text('Sin datos en este período.')
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Vendedor')),
                  DataColumn(label: Text('Jornadas'), numeric: true),
                  DataColumn(label: Text('Horas trabajadas')),
                  DataColumn(label: Text('Km'), numeric: true),
                  DataColumn(label: Text('Visitas'), numeric: true),
                  DataColumn(label: Text('Marcadas'), numeric: true),
                  DataColumn(label: Text('Tiempo en locales')),
                  DataColumn(label: Text('Promedio por visita')),
                  DataColumn(label: Text('Pedidos'), numeric: true),
                  DataColumn(label: Text('Unidades'), numeric: true),
                  DataColumn(label: Text('Ruta planificada')),
                ],
                rows: [
                  for (final s in r.sellers)
                    DataRow(
                      cells: [
                        DataCell(Text(_name(s.sellerId))),
                        DataCell(Text('${s.shifts}')),
                        DataCell(Text(dur(s.worked))),
                        DataCell(
                          Tooltip(
                            message:
                                'De ${s.shiftsWithKm} jornada(s) cerrada(s); '
                                'aproximado (línea recta entre puntos GPS)',
                            child: Text(
                              s.shiftsWithKm == 0
                                  ? '—'
                                  : s.km.toStringAsFixed(1),
                            ),
                          ),
                        ),
                        DataCell(Text('${s.visits}')),
                        DataCell(Text('${s.flaggedVisits}')),
                        DataCell(Text(dur(s.inPlaces))),
                        DataCell(Text(dur(s.avgVisit))),
                        DataCell(Text('${s.orders}')),
                        DataCell(Text('${s.units}')),
                        DataCell(
                          Text(
                            s.plannedPercent == null
                                ? '—'
                                : '${s.plannedVisited}/${s.plannedStops} '
                                      '(${s.plannedPercent} %)',
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          Text('Por local (los 50 más visitados)', style: text.titleMedium),
          if (r.places.isEmpty)
            const Text('Sin visitas en este período.')
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [
                  DataColumn(label: Text('Local')),
                  DataColumn(label: Text('Visitas'), numeric: true),
                  DataColumn(label: Text('Marcadas'), numeric: true),
                  DataColumn(label: Text('Promedio por visita')),
                  DataColumn(label: Text('Vendedores'), numeric: true),
                  DataColumn(label: Text('Última visita')),
                ],
                rows: [
                  for (final p in r.places.take(50))
                    DataRow(
                      cells: [
                        DataCell(Text(p.name)),
                        DataCell(Text('${p.visits}')),
                        DataCell(Text('${p.flagged}')),
                        DataCell(Text(dur(p.avgVisit))),
                        DataCell(Text('${p.sellers.length}')),
                        DataCell(
                          Text(
                            p.last == null
                                ? '—'
                                : '${formatDay(p.last!)} ${formatHour(p.last!)}',
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

/// Tabla por vendedor en texto separado por tabulaciones (para Excel).
/// Los tiempos van en minutos para poder sumarlos.
String statsToTsv(StatsReport r, String Function(String) name, String period) {
  String clean(String s) => s.replaceAll(RegExp(r'[\t\r\n]+'), ' ');
  final rows = <String>[
    [
      'Período',
      'Vendedor',
      'Jornadas',
      'Minutos trabajados',
      'Km',
      'Visitas',
      'Marcadas',
      'Minutos en locales',
      'Promedio por visita (min)',
      'Pedidos',
      'Unidades',
      'Locales planificados',
      'Planificados visitados',
    ].join('\t'),
  ];
  for (final s in r.sellers) {
    rows.add(
      [
        period,
        clean(name(s.sellerId)),
        '${s.shifts}',
        '${s.worked.inMinutes}',
        s.shiftsWithKm == 0 ? '' : s.km.toStringAsFixed(1),
        '${s.visits}',
        '${s.flaggedVisits}',
        '${s.inPlaces.inMinutes}',
        '${s.avgVisit?.inMinutes ?? ''}',
        '${s.orders}',
        '${s.units}',
        '${s.plannedStops}',
        '${s.plannedVisited}',
      ].join('\t'),
    );
  }
  return '${rows.join('\n')}\n';
}
