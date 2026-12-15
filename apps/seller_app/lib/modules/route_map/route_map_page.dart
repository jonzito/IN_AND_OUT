import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:inout_core/inout_core.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../shift/shift_module.dart';
import 'route_map_module.dart';

/// Pantalla "Mi ruta de hoy" (Paso 6): dibuja la ruta de la jornada como
/// una línea que une los puntos GPS crudos, sobre un mapa de OpenStreetMap.
///
/// - Sin API de rutas ni cuotas: solo se descargan las imágenes del mapa
///   (y quedan guardadas en el celular para la próxima vez).
/// - Los puntos salen del celular ([RouteStore]): funciona sin señal.
/// - Con la jornada abierta se actualiza sola cada minuto.
class RouteMapPage extends StatefulWidget {
  const RouteMapPage({
    super.key,
    required this.openStore,
    required this.shiftService,
    this.showTiles = true,
  });

  final RouteStoreOpener openStore;
  final ShiftService shiftService;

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

  @override
  void initState() {
    super.initState();
    // Cada lectura del GPS (una por minuto) vuelve a leer la ruta.
    _sub = widget.shiftService.watch().listen((_) => unawaited(_load()));
    unawaited(_load());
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
      setState(() {
        _route = DayRoute.fromPoints(points);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo leer la ruta: $e');
    }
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
            onPressed: _load,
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
            _Summary(route: r),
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
  const _Summary({required this.route});

  final DayRoute route;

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
