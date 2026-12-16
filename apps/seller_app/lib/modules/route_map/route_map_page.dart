import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../places/places_module.dart';
import '../places/places_page.dart' show formatDistance;
import '../shift/shift_module.dart';
import 'route_map_module.dart';

/// Pantalla "Mi ruta de hoy" (Paso 6): dibuja la ruta de la jornada como
/// una línea que une los puntos GPS crudos, sobre un mapa de OpenStreetMap.
///
/// - Sin API de rutas ni cuotas: solo se descargan las imágenes del mapa
///   (y quedan guardadas en el celular para la próxima vez).
/// - Los puntos salen del celular ([RouteStore]): funciona sin señal.
/// - Con la jornada abierta se actualiza sola cada minuto.
/// - Paso 8: muestra los locales cercanos al último punto (se tocan para
///   ver sus datos y entrar).
class RouteMapPage extends StatefulWidget {
  const RouteMapPage({
    super.key,
    required this.openStore,
    required this.shiftService,
    this.showTiles = true,
    this.places,
    this.onEnter,
    this.loadTasks,
    this.loadPlanned,
  });

  final RouteStoreOpener openStore;
  final ShiftService shiftService;

  /// Paso 8: de dónde salen los locales cercanos (null = no se muestran).
  final PlacesRepository? places;

  /// Paso 8: "Entrar" desde el mapa.
  final void Function(Place place)? onEnter;

  /// Paso 8b: actividades guardadas (los locales sin actividades se ven
  /// en gris).
  final Future<List<VisitTask>> Function()? loadTasks;

  /// Paso 10: ruta planificada por el administrador (números en el mapa).
  final Future<PlannedRoute?> Function()? loadPlanned;

  /// En pruebas se apaga para no descargar mapas.
  final bool showTiles;

  @override
  State<RouteMapPage> createState() => _RouteMapPageState();
}

class _RouteMapPageState extends State<RouteMapPage> {
  final _map = MapController();
  RouteStore? _store;
  DayRoute? _route;
  String? _error;
  bool _mapReady = false;
  StreamSubscription<ShiftStatus>? _sub;
  List<Nearby<Place>> _nearby = const [];
  Map<String, int> _counts = const {};
  LatLng? _placesCenter;
  bool _loadingPlaces = false;
  PlannedRoute? _planned;

  @override
  void initState() {
    super.initState();
    // Cada lectura del GPS (una por minuto) vuelve a leer la ruta.
    _sub = widget.shiftService.watch().listen((_) => unawaited(_load()));
    unawaited(_load());
    unawaited(_loadPlanned());
  }

  Future<void> _loadPlanned() async {
    try {
      final r = await widget.loadPlanned?.call();
      if (mounted && r != null) setState(() => _planned = r);
    } catch (_) {
      // Sin ruta planificada el mapa sigue igual.
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _map.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final store = _store ??= await widget.openStore();
      final status = await widget.shiftService.load();
      final shiftId = status.shift?.id ?? await store.latestShiftId();
      final points = shiftId == null
          ? const <TrackPoint>[]
          : await store.points(shiftId);
      if (!mounted) return;
      final route = DayRoute.fromPoints(points);
      setState(() {
        _route = route;
        _error = null;
      });
      if (route.last case final last?) unawaited(_loadPlaces(last));
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo leer la ruta: $e');
    }
  }

  /// Locales cerca del último punto. Solo se vuelven a pedir al moverse
  /// [AppConfig.mapPlacesRefreshMeters] (pocas lecturas del plan gratis).
  Future<void> _loadPlaces(TrackPoint last, {bool force = false}) async {
    final repo = widget.places;
    if (repo == null || _loadingPlaces) return;
    final here = LatLng(last.lat!, last.lng!);
    final center = _placesCenter;
    if (!force &&
        center != null &&
        distanceMeters(center, here) < AppConfig.mapPlacesRefreshMeters) {
      return;
    }
    _loadingPlaces = true;
    try {
      final found = await repo.nearbyPlaces(
        here,
        radiusMeters: AppConfig.mapPlacesRadiusMeters,
      );
      var tasks = const <VisitTask>[];
      try {
        tasks = await widget.loadTasks?.call() ?? const [];
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _nearby = found;
        _placesCenter = here;
        _counts = {
          for (final n in found)
            n.item.id: VisitTask.countFor(n.item.id, tasks),
        };
      });
    } catch (_) {
      // Sin locales el mapa sigue sirviendo para la ruta.
    } finally {
      _loadingPlaces = false;
    }
  }

  /// Paso 8c: locales "pegados" (a menos de [_clusterMeters] del tocado).
  static const _clusterMeters = 25.0;

  List<Nearby<Place>> _groupOf(Nearby<Place> n) => [
    for (final o in _nearby)
      if (distanceMeters(o.item.position, n.item.position) <= _clusterMeters) o,
  ]..sort((a, b) => a.meters.compareTo(b.meters));

  String _acts(String id) => switch (_counts[id] ?? 0) {
    0 => 'Sin actividades',
    1 => '1 actividad',
    final c => '$c actividades',
  };

  /// Paso 8c (pedido de Jon): si hay varios locales pegados, se muestra la
  /// lista de todos para elegir.
  Future<void> _showGroup(List<Nearby<Place>> group) async {
    final onEnter = widget.onEnter;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  '${group.length} locales aquí',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final g in group)
                      ListTile(
                        leading: Icon(
                          Icons.storefront,
                          color: (_counts[g.item.id] ?? 0) > 0
                              ? Theme.of(context).colorScheme.tertiary
                              : Colors.grey,
                        ),
                        title: Text(g.item.name),
                        subtitle: Text(
                          '${_acts(g.item.id)} · a ${formatDistance(g.meters)}',
                        ),
                        trailing: onEnter == null
                            ? null
                            : TextButton(
                                onPressed: () {
                                  Navigator.pop(context);
                                  onEnter(g.item);
                                },
                                child: const Text('Entrar'),
                              ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPlace(Nearby<Place> n) async {
    final group = _groupOf(n);
    if (group.length > 1) return _showGroup(group);
    final place = n.item;
    final onEnter = widget.onEnter;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(place.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('RUC ${place.ruc}'),
              if (place.address != null) Text(place.address!),
              Text(_acts(place.id)),
              Text('A ${formatDistance(n.meters)} de tu último punto'),
              if (onEnter != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    onEnter(place);
                  },
                  icon: const Icon(Icons.login),
                  label: const Text('Entrar'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _fit() {
    final route = _route;
    if (route == null || route.isEmpty || !_mapReady) return;
    _map.fitCamera(_fitFor(route));
  }

  @override
  Widget build(BuildContext context) {
    final route = _route;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi ruta de hoy'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await _load();
              if (_route?.last case final last?) {
                await _loadPlaces(last, force: true);
              }
            },
          ),
        ],
      ),
      floatingActionButton: route == null || route.isEmpty
          ? null
          : FloatingActionButton.small(
              tooltip: 'Ver toda la ruta',
              onPressed: _fit,
              child: const Icon(Icons.zoom_out_map),
            ),
      body: switch ((route, _error)) {
        (_, final String error) => _Message(error),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final DayRoute r, _) when r.isEmpty => const _Message(
          'Aún no hay puntos para dibujar.\n'
          'Inicia la jornada y camina unos minutos: '
          'la ruta aparece sola cada minuto.',
        ),
        (final DayRoute r, _) => Column(
          children: [
            _Summary(
              route: r,
              places: widget.places == null ? null : _nearby.length,
            ),
            Expanded(child: _buildMap(context, r)),
          ],
        ),
      },
    );
  }

  Widget _buildMap(BuildContext context, DayRoute route) {
    final scheme = Theme.of(context).colorScheme;
    final last = route.last!;
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: _fitFor(route),
        minZoom: 3,
        maxZoom: 19,
        onMapReady: () => _mapReady = true,
      ),
      children: [
        if (widget.showTiles)
          TileLayer(
            urlTemplate: AppConfig.mapTileUrl,
            // OpenStreetMap exige identificar la app que pide los mapas.
            userAgentPackageName: 'com.inandout.seller_app',
            maxNativeZoom: 19,
          ),
        PolylineLayer(
          polylines: [
            // Paso 10: ruta planificada, punteada, en el orden pedido.
            if ((_planned?.stops.length ?? 0) > 1)
              Polyline(
                points: [
                  for (final st in _planned!.stops)
                    ll.LatLng(st.position.lat, st.position.lng),
                ],
                color: scheme.tertiary,
                strokeWidth: 3,
                pattern: StrokePattern.dashed(segments: const [6, 6]),
              ),
            for (final (a, b) in route.gaps)
              Polyline(
                points: [_ll(a), _ll(b)],
                color: scheme.outline,
                strokeWidth: 3,
                pattern: StrokePattern.dashed(segments: const [8, 8]),
              ),
            for (final s in route.segments)
              if (s.length > 1)
                Polyline(
                  points: [for (final p in s) _ll(p)],
                  color: scheme.primary,
                  strokeWidth: 5,
                  borderColor: Colors.white,
                  borderStrokeWidth: 2,
                ),
          ],
        ),
        // Círculo de error del último punto (el GPS no es exacto).
        CircleLayer(
          circles: [
            CircleMarker(
              point: _ll(last),
              radius: last.accuracyMeters ?? 0,
              useRadiusInMeter: true,
              color: scheme.primary.withValues(alpha: 0.15),
              borderColor: scheme.primary.withValues(alpha: 0.5),
              borderStrokeWidth: 1,
            ),
          ],
        ),
        // Paso 8: locales cercanos (se tocan para ver datos y entrar).
        MarkerLayer(
          markers: [
            for (final n in _nearby)
              Marker(
                point: ll.LatLng(n.item.position.lat, n.item.position.lng),
                width: 40,
                height: 40,
                child: Semantics(
                  button: true,
                  label: 'Local ${n.item.name}',
                  child: GestureDetector(
                    onTap: () => _showPlace(n),
                    // Paso 8c: número de locales pegados en ese punto.
                    child: Badge.count(
                      count: _groupOf(n).length,
                      isLabelVisible: _groupOf(n).length > 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          // Paso 8b: en gris si no tiene actividades.
                          color: (_counts[n.item.id] ?? 0) > 0
                              ? scheme.tertiary
                              : Colors.grey,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Icon(
                          Icons.storefront,
                          color: scheme.onTertiary,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        // Paso 10: números de la ruta planificada.
        if (_planned case final planned?)
          MarkerLayer(
            markers: [
              for (var i = 0; i < planned.stops.length; i++)
                Marker(
                  point: ll.LatLng(
                    planned.stops[i].position.lat,
                    planned.stops[i].position.lng,
                  ),
                  width: 24,
                  height: 24,
                  alignment: Alignment.bottomLeft,
                  child: Tooltip(
                    message: '${i + 1}. ${planned.stops[i].name}',
                    child: CircleAvatar(
                      backgroundColor: scheme.tertiary,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: scheme.onTertiary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        MarkerLayer(
          markers: [
            Marker(
              point: _ll(route.first!),
              width: 32,
              height: 32,
              child: const Tooltip(
                message: 'Inicio',
                child: Icon(Icons.flag, color: Colors.green, size: 32),
              ),
            ),
            Marker(
              point: _ll(last),
              width: 22,
              height: 22,
              child: Tooltip(
                message: 'Último punto ${_hhmm(last.time)}',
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
        SimpleAttributionLayer.singleLink(text: AppConfig.mapAttribution),
      ],
    );
  }
}

/// Datos de la ruta arriba del mapa.
class _Summary extends StatelessWidget {
  const _Summary({required this.route, this.places});

  final DayRoute route;

  /// Paso 8: locales cercanos en el mapa (null = no se muestran).
  final int? places;

  @override
  Widget build(BuildContext context) {
    final km = (route.distanceMeters / 1000).toStringAsFixed(2);
    final d = route.duration;
    final time =
        '${d.inHours} h ${(d.inMinutes % 60).toString().padLeft(2, '0')} min';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          Text('$km km'),
          Text(time),
          Text('${route.points.length} puntos'),
          Text('${_hhmm(route.first!.time)} a ${_hhmm(route.last!.time)}'),
          if (route.gaps.isNotEmpty)
            Text('${route.gaps.length} tramo(s) sin datos (punteado)'),
          if (places != null)
            Text(places == 1 ? '1 local cerca' : '$places locales cerca'),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

CameraFit _fitFor(DayRoute route) => route.points.length == 1
    ? CameraFit.coordinates(coordinates: [_ll(route.first!)], maxZoom: 17)
    : CameraFit.coordinates(
        coordinates: [for (final p in route.points) _ll(p)],
        padding: const EdgeInsets.all(48),
        maxZoom: 18,
      );

ll.LatLng _ll(TrackPoint p) => ll.LatLng(p.lat!, p.lng!);

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}
