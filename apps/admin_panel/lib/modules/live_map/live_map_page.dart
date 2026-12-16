import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';

import '../admin_services.dart';
import '../common/day_bar.dart';
import '../common/map_tiles.dart';
import '../home_page.dart';
import 'live_repository.dart';

/// Paso 10b: "Ahora": dónde está cada vendedor (última posición recibida).
///
/// El celular envía cada 5 minutos: la posición puede tener unos minutos
/// de atraso. Colores: verde = hace menos de 15 min, naranja = menos de
/// 1 hora, rojo = más (sin señal, celular apagado o sin enviar).
class LiveMapPage extends StatefulWidget {
  const LiveMapPage({
    super.key,
    required this.services,
    required this.data,
    this.now,
  });

  final AdminServices services;
  final AdminData data;
  final DateTime Function()? now;

  @override
  State<LiveMapPage> createState() => _LiveMapPageState();
}

class _LiveMapPageState extends State<LiveMapPage> {
  LiveSnapshot? _snap;
  String? _error;
  StreamSubscription<LiveSnapshot>? _sub;
  Timer? _tick;
  final _map = MapController();
  bool _ready = false;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _listen();
    // Repinta cada minuto para que "hace X min" no se quede quieto.
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _tick?.cancel();
    _map.dispose();
    super.dispose();
  }

  void _listen() {
    unawaited(_sub?.cancel());
    _sub = widget.services.live.watch().listen(
      (s) => setState(() {
        _snap = s;
        _error = null;
      }),
      onError: (Object e) =>
          setState(() => _error = 'No se pudo leer la ubicación: $e'),
    );
  }

  static String ago(Duration d) {
    if (d.inMinutes < 1) return 'hace menos de 1 min';
    if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
    return 'hace ${formatDuration(d)}';
  }

  String _initials(String id) {
    final n = widget.data.userName(id).trim();
    final parts = n.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  void _focus(LivePosition p) {
    if (!_ready) return;
    _map.move(ll.LatLng(p.point.lat!, p.point.lng!), 17);
  }

  @override
  Widget build(BuildContext context) {
    final snap = _snap;
    final text = Theme.of(context).textTheme;
    final positions = snap?.positions ?? const <String, LivePosition>{};
    final active = snap?.activeShifts ?? const <String, DateTime>{};
    // En la lista: los de jornada abierta primero, luego los que enviaron.
    final ids = <String>{...active.keys, ...positions.keys}.toList()
      ..sort((a, b) {
        final ka = active.containsKey(a) ? 0 : 1;
        final kb = active.containsKey(b) ? 0 : 1;
        if (ka != kb) return ka.compareTo(kb);
        return widget.data.userName(a).compareTo(widget.data.userName(b));
      });
    final coords = [
      for (final p in positions.values) ll.LatLng(p.point.lat!, p.point.lng!),
    ];
    final map = FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: coords.isEmpty
            ? const ll.LatLng(-2.17, -79.92)
            : coords.first,
        initialZoom: 13,
        initialCameraFit: coords.length < 2
            ? null
            : CameraFit.coordinates(
                coordinates: coords,
                padding: const EdgeInsets.all(60),
                maxZoom: 16,
              ),
        onMapReady: () => _ready = true,
      ),
      children: [
        ...?widget.services.mapTiles?.layers().take(1),
        MarkerLayer(
          markers: [
            for (final p in positions.values)
              Marker(
                point: ll.LatLng(p.point.lat!, p.point.lng!),
                width: 38,
                height: 38,
                child: MapPin(
                  color: liveColor(_now.difference(p.point.time)),
                  label: _initials(p.sellerId),
                  tooltip:
                      '${widget.data.userName(p.sellerId)} · '
                      '${formatHour(p.point.time)} '
                      '(${ago(_now.difference(p.point.time))})'
                      '${p.battery == null ? '' : ' · batería ${p.battery} %'}',
                ),
              ),
          ],
        ),
        ...?widget.services.mapTiles?.layers().skip(1),
      ],
    );
    final side = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Vendedores', style: text.titleMedium),
        Text(
          'El celular envía cada 5 min: la posición puede tener unos '
          'minutos de atraso.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 8),
        if (ids.isEmpty)
          const Text(
            'Nadie tiene la jornada abierta ni envió ubicación en '
            'las últimas 12 horas.',
          ),
        for (final id in ids)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: positions[id] == null
                  ? Colors.grey
                  : liveColor(_now.difference(positions[id]!.point.time)),
              child: Text(
                _initials(id),
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
            title: Text(widget.data.userName(id)),
            subtitle: Text(
              [
                if (active[id] case final s?)
                  'Jornada desde ${formatHour(s)}'
                else
                  'Sin jornada abierta',
                if (positions[id] case final p?)
                  'visto ${formatHour(p.point.time)} '
                      '(${ago(_now.difference(p.point.time))})'
                else
                  'aún sin ubicación',
                if (positions[id]?.battery case final b?) 'batería $b %',
              ].join(' · '),
            ),
            onTap: positions[id] == null ? null : () => _focus(positions[id]!),
          ),
      ],
    );
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Ahora', style: text.titleLarge),
              Text(
                '${active.length} con jornada abierta · '
                '${positions.length} con ubicación',
                style: text.bodySmall,
              ),
              IconButton(
                tooltip: 'Actualizar',
                onPressed: _listen,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!))
              : snap == null
              ? const Center(child: CircularProgressIndicator())
              : wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: map),
                    const VerticalDivider(width: 1),
                    SizedBox(width: 360, child: side),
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

/// Color según hace cuánto se le vio: verde < 15 min, naranja < 1 h, rojo.
Color liveColor(Duration age) => age < const Duration(minutes: 15)
    ? Colors.green.shade700
    : age < const Duration(hours: 1)
    ? Colors.orange.shade800
    : Colors.red.shade700;
