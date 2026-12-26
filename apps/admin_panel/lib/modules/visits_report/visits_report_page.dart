import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../home_page.dart';
import 'visit_answers_view.dart';
import 'visits_report_repository.dart';

/// Paso 10: todo lo que suben los vendedores en cada visita: llegada y
/// salida, tiempo en el local, fotos de antes y después, actividades,
/// pedido y las marcas de "sabidos".
class VisitsReportPage extends StatefulWidget {
  const VisitsReportPage({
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
  State<VisitsReportPage> createState() => _VisitsReportPageState();
}

class _VisitsReportPageState extends State<VisitsReportPage> {
  late DateTime _day;
  String? _seller;
  bool _onlyFlagged = false;
  bool _showPassedBy = false;
  List<AdminVisit>? _visits;
  String? _error;
  StreamSubscription<List<AdminVisit>>? _sub;

  @override
  void initState() {
    super.initState();
    _day = dayOf(widget.today ?? DateTime.now());
    _listen();
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    setState(() {
      _visits = null;
      _error = null;
    });
    _sub = widget.services.visits
        .watchDay(_day)
        .listen(
          (v) => setState(() => _visits = v),
          onError: (Object e) =>
              setState(() => _error = 'No se pudieron leer las visitas: $e'),
        );
  }

  List<AdminVisit> get _visible => [
    for (final v in _visits ?? const <AdminVisit>[])
      if ((_seller == null || v.visit.sellerId == _seller) &&
          (!_onlyFlagged || v.flagged) &&
          (_showPassedBy || !v.passedBy))
        v,
  ];

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    final flagged = list.where((v) => v.flagged).length;
    final open = list.where((v) => v.isOpen).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayBar(
          title: 'Visitas',
          day: _day,
          onDay: (d) {
            _day = dayOf(d);
            _listen();
          },
          users: widget.data.users,
          seller: _seller,
          onSeller: (v) => setState(() => _seller = v),
          extra: [
            FilterChip(
              label: const Text('Solo marcadas ("sabidos")'),
              selected: _onlyFlagged,
              onSelected: (v) => setState(() => _onlyFlagged = v),
            ),
            FilterChip(
              label: const Text('Ver "solo pasó"'),
              tooltip: 'Visitas que la app abrió sola y el vendedor no tocó',
              selected: _showPassedBy,
              onSelected: (v) => setState(() => _showPassedBy = v),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            '${list.length} ${list.length == 1 ? 'visita' : 'visitas'}'
            ' · $flagged marcadas · $open en curso',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!))
              : _visits == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
              ? const Center(child: Text('No hay visitas este día.'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: list.length,
                  itemBuilder: (context, i) => VisitCard(
                    key: ValueKey(list[i].id),
                    item: list[i],
                    data: widget.data,
                    services: widget.services,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Tarjeta de una visita. Al abrirla se descargan sus fotos.
class VisitCard extends StatelessWidget {
  const VisitCard({
    super.key,
    required this.item,
    required this.data,
    required this.services,
    this.initiallyExpanded = false,
  });

  final AdminVisit item;
  final AdminData data;
  final AdminServices services;

  /// Abierta desde el inicio (la usa el panel de eventos).
  final bool initiallyExpanded;

  String _taskTitle(String id) {
    for (final t in data.tasks) {
      if (t.task.id == id) return t.task.title;
    }
    return 'Actividad borrada';
  }

  @override
  Widget build(BuildContext context) {
    final v = item.visit;
    final scheme = Theme.of(context).colorScheme;
    final flags = item.flagLabels;
    final time = item.timeInPlace;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        leading: Icon(
          item.isOpen
              ? Icons.timelapse
              : flags.isEmpty
              ? Icons.check_circle_outline
              : Icons.flag,
          color: item.isOpen
              ? scheme.primary
              : flags.isEmpty
              ? null
              : scheme.error,
        ),
        title: Text('${v.placeName} · ${data.userName(v.sellerId)}'),
        subtitle: Text(
          [
            '${formatHour(item.start)}–'
                '${item.end == null ? 'en curso' : formatHour(item.end!)}',
            if (time != null) formatDuration(time),
            'fotos ${item.before}/${item.after}',
            if (item.orderUnits case final u?) 'pedido $u u.',
            if (item.forms.isNotEmpty)
              'formularios '
                  '${item.forms.where((f) => f.state == FormProgress.complete).length}'
                  '/${item.forms.length}',
            if (item.passedBy) 'solo pasó',
            if (flags.isNotEmpty) '${flags.length} marca(s)',
          ].join(' · '),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Times(item: item),
                if (item.tasksDone.isNotEmpty || item.tasksPending.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in item.tasksDone)
                          Chip(
                            avatar: const Icon(Icons.check, size: 16),
                            label: Text(_taskTitle(t)),
                          ),
                        for (final t in item.tasksPending)
                          Chip(
                            avatar: Icon(
                              Icons.close,
                              size: 16,
                              color: scheme.error,
                            ),
                            label: Text('${_taskTitle(t)} (sin hacer)'),
                          ),
                      ],
                    ),
                  ),
                if (v.comment case final c?)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('Comentario: $c'),
                  ),
                if (flags.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final f in flags)
                          Chip(
                            avatar: Icon(
                              Icons.flag,
                              size: 16,
                              color: scheme.error,
                            ),
                            label: Text(f),
                          ),
                      ],
                    ),
                  ),
                if (item.forms.isNotEmpty)
                  VisitAnswersView(
                    visitId: item.id,
                    statuses: item.forms,
                    services: services,
                  ),
                const SizedBox(height: 12),
                if (item.before + item.after > 0)
                  _Photos(
                    key: ValueKey(item.before + item.after),
                    visit: item,
                    services: services,
                  )
                else
                  const Text('Sin fotos.'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Times extends StatelessWidget {
  const _Times({required this.item});

  final AdminVisit item;

  @override
  Widget build(BuildContext context) {
    final v = item.visit;
    String? h(DateTime? t) => t == null ? null : formatHour(t);
    final rows = <(String, String?)>[
      ('Tocó "Entrar"', h(v.checkInAt)),
      ('Llegada por GPS', h(v.arrivedAt)),
      ('Salida por GPS', h(v.leftAt)),
      ('Terminó la visita', h(v.checkOutAt)),
      (
        'Distancia al entrar',
        v.checkInDistance == null
            ? 'sin GPS'
            : '${v.checkInDistance!.round()} m',
      ),
      (
        'Cómo terminó',
        switch (v.endReason) {
          null => null,
          VisitEndReason.manual => 'el vendedor',
          VisitEndReason.shiftEnded => 'al terminar la jornada',
          VisitEndReason.abandoned => 'quedó abierta (jornada cerrada)',
          VisitEndReason.leftPlace => 'se fue a otro local',
          VisitEndReason.passedBy => 'solo pasó por ahí',
        },
      ),
      ('Abierta por', v.auto ? 'la app (llegada por GPS)' : 'el vendedor'),
      if (item.orderLines case final n?)
        ('Pedido', '$n líneas · ${item.orderUnits ?? 0} unidades'),
      ('Enviado (hora celular)', h(item.sentAt)),
      ('Recibido (hora servidor)', h(item.receivedAt)),
    ];
    return Wrap(
      spacing: 24,
      runSpacing: 4,
      children: [
        for (final (label, value) in rows)
          if (value != null)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$label: ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: value),
                ],
              ),
            ),
      ],
    );
  }
}

class _Photos extends StatefulWidget {
  const _Photos({super.key, required this.visit, required this.services});

  final AdminVisit visit;
  final AdminServices services;

  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  late final Future<List<AdminPhoto>> _future = widget.services.visits.photos(
    widget.visit.id,
  );

  void _open(AdminPhoto p) => unawaited(
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Image.memory(p.jpeg!, fit: BoxFit.contain)),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_caption(p)),
            ),
          ],
        ),
      ),
    ),
  );

  String _caption(AdminPhoto p) {
    final ph = p.photo;
    final d = ph.fix == null
        ? null
        : distanceMeters(ph.fix!.position, widget.visit.visit.placePosition);
    return [
      ph.kind == PhotoKind.before ? 'Antes' : 'Después',
      if (!ph.noTime) formatHour(ph.capturedAt),
      if (ph.fromGallery)
        ph.addedAt == null
            ? 'de galería'
            : 'de galería, subida ${formatHour(ph.addedAt!)}',
      if (d != null)
        'a ${d.round()} m del local${ph.fixFromRoute ? ' según su ruta' : ''}',
      for (final f in p.flags) f.label,
    ].join(' · ');
  }

  Widget _column(String title, List<AdminPhoto> photos) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 4),
        if (photos.isEmpty) const Text('Falta.'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in photos)
              SizedBox(
                width: 180,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: p.jpeg == null ? null : () => _open(p),
                      child: Container(
                        height: 135,
                        width: 180,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: p.flags.isEmpty
                                ? scheme.outlineVariant
                                : scheme.error,
                            width: p.flags.isEmpty ? 1 : 3,
                          ),
                        ),
                        child: p.jpeg == null
                            ? const Center(child: Text('Sin imagen'))
                            : Image.memory(p.jpeg!, fit: BoxFit.cover),
                      ),
                    ),
                    Text(
                      _caption(p),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _future,
    builder: (context, snap) {
      if (snap.hasError) return Text('No se pudieron leer las fotos.');
      final photos = snap.data;
      if (photos == null) return const LinearProgressIndicator();
      final before = [
        for (final p in photos)
          if (p.photo.kind == PhotoKind.before) p,
      ];
      final after = [
        for (final p in photos)
          if (p.photo.kind == PhotoKind.after) p,
      ];
      return Wrap(
        spacing: 32,
        runSpacing: 16,
        children: [_column('Antes', before), _column('Después', after)],
      );
    },
  );
}
