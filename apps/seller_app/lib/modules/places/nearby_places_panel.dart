import 'dart:async';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../photos/photos_module.dart';
import '../tasks/tasks_module.dart';
import 'places_module.dart';
import 'places_page.dart' show formatDistance;

/// Paso 8b: "Locales cerca" en la pantalla principal (flujo de Jon).
///
/// Cada tarjeta: foto de la fachada, nombre y cuántas actividades programó
/// el administrador para ese local. Los que no tienen actividades salen en
/// gris, pero también se puede entrar (visita no programada).
///
/// Panel admin: si el administrador borró la foto de la fachada, la tarjeta
/// avisa "Falta la foto de la fachada" con un botón para tomarla de nuevo.
class NearbyPlacesPanel extends StatefulWidget {
  const NearbyPlacesPanel({
    super.key,
    required this.places,
    required this.location,
    required this.tasks,
    required this.camera,
    required this.onEnter,
    required this.onSeeAll,
    this.positions,
    this.refreshToken = 0,
  });

  final PlacesRepository places;
  final LocationProbe location;
  final TasksRepository tasks;
  final PhotoCapture camera;
  final void Function(Place place, GeoFix? fix) onEnter;
  final VoidCallback onSeeAll;

  /// Posiciones de la jornada (una por minuto): la lista se actualiza sola
  /// al caminar, sin prender otra vez el GPS.
  final Stream<LatLng>? positions;

  /// Cambiarlo vuelve a contar las actividades (por ejemplo, al terminar
  /// una visita).
  final int refreshToken;

  @override
  State<NearbyPlacesPanel> createState() => _NearbyPlacesPanelState();
}

class _NearbyPlacesPanelState extends State<NearbyPlacesPanel> {
  static const _maxShown = 8;

  List<Nearby<Place>> _near = const [];
  Map<String, int> _counts = const {};
  LatLng? _center;
  GeoFix? _fix;
  bool _loading = true;
  String? _message;
  StreamSubscription<LatLng>? _sub;
  final _photos = <String, Future<Uint8List?>>{};
  String? _retaking; // id del local cuya fachada se está fotografiando

  @override
  void initState() {
    super.initState();
    _sub = widget.positions?.listen((p) => unawaited(_loadAt(p)));
    unawaited(_refresh());
  }

  @override
  void didUpdateWidget(NearbyPlacesPanel old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) unawaited(_recount());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /// Lectura nueva del GPS (al abrir o al tocar actualizar).
  Future<void> _refresh() async {
    setState(() => _loading = true);
    final fix = await widget.location.current();
    if (!mounted) return;
    if (fix == null) {
      setState(() {
        _loading = false;
        _message = _near.isEmpty ? 'Sin señal GPS. Toca actualizar.' : null;
      });
      return;
    }
    _fix = fix;
    await _loadAt(fix.position, force: true);
  }

  Future<void> _loadAt(LatLng here, {bool force = false}) async {
    final c = _center;
    if (!force &&
        c != null &&
        distanceMeters(c, here) < AppConfig.homePlacesRefreshMeters) {
      return;
    }
    try {
      final found = await widget.places.nearbyPlaces(
        here,
        radiusMeters: AppConfig.homePlacesRadiusMeters,
      );
      _center = here;
      _near = found;
      _message = found.isEmpty
          ? 'No hay locales registrados a menos de '
                '${AppConfig.homePlacesRadiusMeters.round()} m.'
          : null;
      await _recount();
    } catch (_) {
      _message = 'No se pudieron leer los locales.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _recount() async {
    List<VisitTask> tasks;
    try {
      tasks = await widget.tasks.cached();
    } catch (_) {
      tasks = const [];
    }
    if (!mounted) return;
    setState(() {
      _counts = {
        for (final n in _near) n.item.id: VisitTask.countFor(n.item.id, tasks),
      };
    });
  }

  /// Foto de fachada que el administrador pidió volver a tomar.
  Future<void> _retake(Place place) async {
    if (_retaking != null) return;
    setState(() => _retaking = place.id);
    try {
      final photo = await widget.camera.take();
      if (photo == null || !mounted) return;
      final fix = await widget.location.current();
      final updated = await widget.places.retakeFacade(
        place: place,
        photo: photo,
        photoFix: fix,
      );
      if (!mounted) return;
      setState(() {
        _near = [
          for (final n in _near)
            n.item.id == place.id ? Nearby(updated, n.meters) : n,
        ];
        _photos[place.id] = Future.value(photo.jpeg);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto de la fachada guardada. Se envía con la cola.'),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la foto.')),
        );
      }
    } finally {
      if (mounted) setState(() => _retaking = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Primero los que tienen actividades; luego por distancia.
    final sorted = [..._near]
      ..sort((a, b) {
        final ca = (_counts[a.item.id] ?? 0) > 0 ? 0 : 1;
        final cb = (_counts[b.item.id] ?? 0) > 0 ? 0 : 1;
        return ca != cb ? ca - cb : a.meters.compareTo(b.meters);
      });
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Locales cerca', style: text.titleMedium)),
              if (_loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  tooltip: 'Actualizar locales cerca',
                  icon: const Icon(Icons.refresh),
                  onPressed: _refresh,
                ),
            ],
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_message!, style: text.bodyMedium),
            ),
          for (final n in sorted.take(_maxShown))
            _PlaceCard(
              near: n,
              count: _counts[n.item.id] ?? 0,
              photo: _photos[n.item.id] ??= widget.places.facadePhoto(n.item),
              onEnter: () => widget.onEnter(n.item, _fix),
              onRetake: n.item.hasPhoto || _retaking != null
                  ? null
                  : () => unawaited(_retake(n.item)),
              retaking: _retaking == n.item.id,
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: widget.onSeeAll,
              child: const Text('Ver todos y crear locales'),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.near,
    required this.count,
    required this.photo,
    required this.onEnter,
    this.onRetake,
    this.retaking = false,
  });

  final Nearby<Place> near;
  final int count;
  final Future<Uint8List?> photo;
  final VoidCallback onEnter;

  /// Solo si falta la foto de la fachada (la borró el administrador).
  final VoidCallback? onRetake;
  final bool retaking;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final active = count > 0;
    final muted = scheme.onSurfaceVariant;
    Widget thumb = SizedBox(
      width: 76,
      height: 76,
      child: FutureBuilder<Uint8List?>(
        future: photo,
        builder: (context, snap) => snap.data == null
            ? ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Icon(Icons.storefront, color: muted),
              )
            : Image.memory(snap.data!, fit: BoxFit.cover, cacheWidth: 160),
      ),
    );
    if (!active) {
      // En gris: sin actividades programadas.
      thumb = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0, 0, 0, 0.6, 0,
        ]),
        child: thumb,
      );
    }
    return Card(
      color: active ? null : scheme.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEnter,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.all(6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: thumb,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    near.item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                      color: active ? null : muted,
                    ),
                  ),
                  Text(
                    active
                        ? (count == 1 ? '1 actividad' : '$count actividades')
                        : 'Sin actividades',
                    style: text.bodyMedium?.copyWith(
                      color: active ? scheme.primary : muted,
                      fontWeight: active ? FontWeight.w600 : null,
                    ),
                  ),
                  Text(
                    'A ${formatDistance(near.meters)}',
                    style: text.bodySmall?.copyWith(color: muted),
                  ),
                  if (!near.item.hasPhoto)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: retaking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.error,
                                padding: EdgeInsets.zero,
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: onRetake,
                              icon: const Icon(
                                Icons.add_a_photo_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Falta la foto de la fachada: tomar foto',
                              ),
                            ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: active
                  ? FilledButton(
                      onPressed: onEnter,
                      child: const Text('Entrar'),
                    )
                  : OutlinedButton(
                      onPressed: onEnter,
                      child: const Text('Entrar'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
