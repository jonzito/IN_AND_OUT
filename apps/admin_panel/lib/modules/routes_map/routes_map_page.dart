import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../common/map_tiles.dart';
import '../home_page.dart';
import '../visits_report/visits_report_repository.dart';

/// Paso 10: ruta recorrida por un vendedor en un día, sobre el mapa, con
/// sus visitas (tiempo en cada local) y la ruta planificada (números).
class RoutesMapPage extends StatefulWidget {
  const RoutesMapPage({
    super.key,
    required this.services,
    required this.data,
    this.today,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime? today;

  @override
  State<RoutesMapPage> createState() => _RoutesMapPageState();
}

class _RoutesMapPageState extends State<RoutesMapPage> {
  late DateTime _day;
  String? _seller;
  DayRoute? _route;
  List<AdminVisit> _visits = const [];
  PlannedRoute? _planned;
  String? _error;
  bool _loading = false;
  final _subs = <StreamSubscription<Object?>>[];

  @override
  void initState() {
    super.initState();
    _day = dayOf(widget.today ?? DateTime.now());
    final sellers = widget.data.sellers;
    if (sellers.isNotEmpty) {
      _seller = sellers.first.id;
      _load();
    }
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  void _cancel() {
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
  }

  void _load() {
    final seller = _seller;
    if (seller == null) return;
    _cancel();
    setState(() {
      _route = null;
      _visits = const [];
      _planned = null;
      _error = null;
    });
    final s = widget.services;
    _subs
      ..add(
        s.visits.watchDay(_day).listen((all) {
          setState(
            () => _visits = [
              for (final v in all)
                if (v.visit.sellerId == seller && !v.passedBy) v,
            ]..sort((a, b) => a.start.compareTo(b.start)),
          );
        }, onError: (_) {}),
      )
      ..add(
        s.plannedRoutes
            .watch(seller, _day)
            .listen((r) => setState(() => _planned = r), onError: (_) {}),
      );
    unawaited(_loadPoints());
  }

  Future<void> _loadPoints() async {
    final seller = _seller;
    if (seller == null) return;
    final day = _day;
    setState(() => _loading = true);
    try {
      final points = await widget.services.routes.dayPoints(seller, day);
      if (!mounted || seller != _seller || day != _day) return;
      setState(() {
        _route = DayRoute.fromPoints(points);
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      final text = '$e';
      setState(
        () => _error = text.contains('index')
            ? 'Falta publicar el índice de rutas en Firebase '
                  '(firebase deploy --only firestore). Si ya lo hiciste, '
                  'espera unos minutos a que termine de crearse.'
            : 'No se pudo leer la ruta: $e',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final route = _route;
    // Paso 10b: la ruta del día o, si no hay, la guardada programada.
    final planned = _seller == null
        ? null
        : widget.data.routeFor(_seller!, _day, _planned);
    final compliance = planned == null
        ? null
        : checkPlannedRoute(planned, [
            for (final v in _visits) (v.visit.placeId, v.start),
          ]);
    final side = _SidePanel(
      route: route,
      visits: _visits,
      compliance: compliance,
      data: widget.data,
      note: planned?.note,
      templateName: planned?.templateName,
    );
    final map = _seller == null
        ? const Center(child: Text('No hay vendedores activos.'))
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
          )
        : route == null
        ? const Center(child: CircularProgressIndicator())
        : _RouteMap(
            key: ValueKey('$_seller-$_day-${route.points.length}'),
            route: route,
            visits: _visits,
            compliance: compliance,
            tiles: widget.services.mapTiles,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DayBar(
          title: 'Mapa de rutas',
          day: _day,
          onDay: (d) {
            _day = dayOf(d);
            _load();
          },
          users: widget.data.users,
          seller: _seller,
          allSellers: false,
          onSeller: (v) {
            _seller = v;
            _load();
          },
          extra: [
            IconButton(
              tooltip: 'Actualizar',
              onPressed: _loading ? null : () => unawaited(_loadPoints()),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        Expanded(
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: map),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 380, child: side),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: map),
                    const Divider(height: 1),
                    Expanded(flex: 2, child: side),
                  ],
                ),
        ),
      ],
    );
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({
    super.key,
    required this.route,
    required this.visits,
    required this.compliance,
    required this.tiles,
  });

  final DayRoute route;
  final List<AdminVisit> visits;
  final RouteCompliance? compliance;
  final MapTiles? tiles;

  ll.LatLng _p(TrackPoint p) => ll.LatLng(p.lat!, p.lng!);

  /// Visitas en locales pegados (a menos de 25 m).
  List<AdminVisit> _near(AdminVisit v) => [
    for (final o in visits)
      if (distanceMeters(o.visit.placePosition, v.visit.placePosition) <= 25) o,
  ];

  void _showNear(BuildContext context, AdminVisit v) => unawaited(
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Visitas en este punto'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final o in _near(v))
                ListTile(
                  leading: Icon(
                    o.flagged ? Icons.flag : Icons.storefront,
                    color: o.flagged ? Colors.red.shade700 : null,
                  ),
                  title: Text(o.visit.placeName),
                  subtitle: Text(
                    '${formatHour(o.start)}–'
                    '${o.end == null ? 'en curso' : formatHour(o.end!)}'
                    '${o.flagged ? ' · ${o.flagLabels.join(', ')}' : ''}',
                  ),
                  trailing: Text(
                    o.timeInPlace == null ? '' : formatDuration(o.timeInPlace!),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final stops = compliance?.stops ?? const <StopProgress>[];
    final coords = [
      for (final p in route.points) _p(p),
      for (final v in visits) toLl(v.visit.placePosition),
      for (final s in stops) toLl(s.stop.position),
    ];
    return FlutterMap(
      options: MapOptions(
        initialCenter: coords.isEmpty
            ? const ll.LatLng(-2.17, -79.92)
            : coords.first,
        initialZoom: coords.isEmpty ? 12 : 16,
        initialCameraFit: coords.length < 2
            ? null
            : CameraFit.coordinates(
                coordinates: coords,
                padding: const EdgeInsets.all(48),
                maxZoom: 18,
              ),
        minZoom: 3,
        maxZoom: 19,
      ),
      children: [
        ...?tiles?.layers().take(1),
        PolylineLayer(
          polylines: [
            // Ruta planificada: línea fina punteada en el orden pedido.
            if (stops.length > 1)
              Polyline(
                points: [for (final s in stops) toLl(s.stop.position)],
                color: scheme.tertiary,
                strokeWidth: 2,
                pattern: StrokePattern.dashed(segments: const [6, 6]),
              ),
            // Huecos sin señal: no se sabe por dónde fue.
            for (final (a, b) in route.gaps)
              Polyline(
                points: [_p(a), _p(b)],
                color: scheme.outline,
                strokeWidth: 3,
                pattern: StrokePattern.dashed(segments: const [8, 8]),
              ),
            for (final s in route.segments)
              if (s.length > 1)
                Polyline(
                  points: [for (final p in s) _p(p)],
                  color: scheme.primary,
                  strokeWidth: 5,
                  borderColor: Colors.white,
                  borderStrokeWidth: 2,
                ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final s in stops)
              Marker(
                point: toLl(s.stop.position),
                width: 30,
                height: 30,
                child: MapPin(
                  color: s.visited
                      ? Colors.green.shade700
                      : Colors.blueGrey.shade700,
                  label: '${s.position}',
                  tooltip:
                      '${s.position}. ${s.stop.name} · '
                      '${s.visited ? 'visitado ${formatHour(s.visitedAt!)}' : 'sin visitar'}',
                ),
              ),
            for (final v in visits)
              Marker(
                point: toLl(v.visit.placePosition),
                width: 30,
                height: 30,
                alignment: Alignment.topRight,
                child: MapPin(
                  color: v.flagged ? Colors.red.shade700 : Colors.blue.shade700,
                  icon: Icons.storefront,
                  badge: _near(v).length,
                  onTap: () => _showNear(context, v),
                  tooltip:
                      '${v.visit.placeName} · ${formatHour(v.start)}'
                      '${v.timeInPlace == null ? ' (en curso)' : ' · ${formatDuration(v.timeInPlace!)}'}',
                ),
              ),
            if (route.first case final f?)
              Marker(
                point: _p(f),
                width: 30,
                height: 30,
                child: Tooltip(
                  message: 'Inicio ${formatHour(f.time)}',
                  child: const Icon(Icons.flag, color: Colors.green, size: 30),
                ),
              ),
            if (route.last case final l?)
              Marker(
                point: _p(l),
                width: 20,
                height: 20,
                child: Tooltip(
                  message: 'Último punto ${formatHour(l.time)}',
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                  ),
                ),
              ),
          ],
        ),
        ...?tiles?.layers().skip(1),
      ],
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.route,
    required this.visits,
    required this.compliance,
    required this.data,
    this.note,
    this.templateName,
  });

  final DayRoute? route;
  final List<AdminVisit> visits;
  final RouteCompliance? compliance;
  final AdminData data;
  final String? note;
  final String? templateName;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = route;
    final inPlaces = visits.fold(
      Duration.zero,
      (sum, v) => sum + (v.timeInPlace ?? Duration.zero),
    );
    final c = compliance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Recorrido', style: text.titleMedium),
        if (r == null)
          const Text('Cargando...')
        else if (r.isEmpty)
          const Text('No llegaron puntos GPS este día.')
        else ...[
          Text(
            '${(r.distanceMeters / 1000).toStringAsFixed(2)} km · '
            '${formatHour(r.first!.time)} a ${formatHour(r.last!.time)} '
            '(${formatDuration(r.duration)})',
          ),
          if (r.gaps.isNotEmpty)
            Text('${r.gaps.length} tramo(s) sin señal (línea punteada gris)'),
          if (r.discarded > 0)
            Text('${r.discarded} punto(s) descartados por saltos del GPS'),
        ],
        const SizedBox(height: 16),
        Text('Tiempos por local', style: text.titleMedium),
        if (visits.isEmpty) const Text('Sin visitas este día.'),
        for (final v in visits)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              v.flagged ? Icons.flag : Icons.storefront_outlined,
              color: v.flagged ? Theme.of(context).colorScheme.error : null,
            ),
            title: Text(v.visit.placeName),
            subtitle: Text(
              '${formatHour(v.start)}–'
              '${v.end == null ? 'en curso' : formatHour(v.end!)}'
              '${v.flagged ? ' · ${v.flagLabels.join(', ')}' : ''}',
            ),
            trailing: Text(
              v.timeInPlace == null ? '' : formatDuration(v.timeInPlace!),
            ),
          ),
        if (visits.isNotEmpty)
          Text(
            'Total en locales: ${formatDuration(inPlaces)}',
            style: text.bodySmall,
          ),
        const SizedBox(height: 16),
        Text('Ruta planificada', style: text.titleMedium),
        if (c == null)
          const Text('No tiene ruta planificada este día.')
        else ...[
          Text(
            '${c.visited} de ${c.total} locales (${c.percent} %)'
            '${c.outOfOrder > 0 ? ' · ${c.outOfOrder} fuera de orden' : ''}',
          ),
          if (templateName case final t?)
            Text('Ruta guardada: $t', style: text.bodySmall),
          if (note case final n?) Text('Indicación: $n', style: text.bodySmall),
          for (final s in c.stops)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 12,
                backgroundColor: s.visited
                    ? Colors.green.shade700
                    : Colors.grey,
                child: Text(
                  '${s.position}',
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
              title: Text(s.stop.name),
              subtitle: Text(
                s.visited
                    ? 'Visitado ${formatHour(s.visitedAt!)}'
                          '${s.outOfOrder ? ' · fuera de orden' : ''}'
                    : 'Sin visitar',
              ),
            ),
          if (c.unplanned.isNotEmpty)
            Text(
              'Además visitó ${c.unplanned.length} local(es) fuera de la ruta.',
              style: text.bodySmall,
            ),
        ],
      ],
    );
  }
}
