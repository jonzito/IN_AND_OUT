import 'dart:async';

import 'package:flutter/services.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import '../photos/photos_module.dart';
import 'places_module.dart';

/// Qué hacer cuando el vendedor toca "Entrar" en un local. Lo decide la app
/// (módulo de visitas); esta pantalla solo avisa.
typedef EnterPlace = Future<void> Function(Place place, GeoFix? fix);

/// Lista de locales cercanos con buscador y botón "Nuevo local".
class PlacesPage extends StatefulWidget {
  const PlacesPage({
    super.key,
    required this.repository,
    required this.location,
    required this.camera,
    required this.onEnter,
  });

  final PlacesRepository repository;
  final LocationProbe location;
  final PhotoCapture camera;
  final EnterPlace onEnter;

  @override
  State<PlacesPage> createState() => _PlacesPageState();
}

class _PlacesPageState extends State<PlacesPage> {
  GeoFix? _fix;
  LatLng? _loadedAt;
  List<Place> _places = const [];
  bool _loading = false;
  bool _waitingGps = true;
  String _query = '';
  StreamSubscription<GeoFix>? _sub;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _sub = widget.location.watch().listen(_onFix, onError: (_) {});
    final first = await widget.location.current();
    if (!mounted) return;
    if (first != null) {
      _onFix(first);
    } else {
      setState(() => _waitingGps = false);
    }
  }

  void _onFix(GeoFix fix) {
    if (!mounted) return;
    setState(() {
      _fix = fix;
      _waitingGps = false;
    });
    final loaded = _loadedAt;
    // Se vuelve a pedir la lista solo si se movió bastante (ahorra lecturas).
    if (loaded == null || distanceMeters(loaded, fix.position) > 100) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final fix = _fix;
    if (fix == null || _loading) return;
    setState(() => _loading = true);
    try {
      final found = await widget.repository.nearbyPlaces(fix.position);
      if (!mounted) return;
      setState(() {
        _places = [for (final n in found) n.item];
        _loadedAt = fix.position;
      });
    } catch (e) {
      _snack('No se pudo cargar la lista: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    final fix = await widget.location.current();
    if (fix != null) _fix = fix;
    _loadedAt = null;
    await _load();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _newPlace() async {
    final created = await Navigator.of(context).push<Place>(
      MaterialPageRoute(
        builder: (_) => RegisterPlacePage(
          repository: widget.repository,
          location: widget.location,
          camera: widget.camera,
          existing: _places,
        ),
      ),
    );
    if (created == null || !mounted) return;
    setState(() => _places = [created, ..._places]);
    _snack(
      'Local "${created.name}" guardado. Se enviará con el próximo envío.',
    );
  }

  /// Locales filtrados por el buscador y ordenados por distancia actual.
  List<(Place, double?)> get _visible {
    final fix = _fix;
    final list = [
      for (final p in _places)
        if (p.matches(_query))
          (p, fix == null ? null : distanceMeters(fix.position, p.position)),
    ];
    list.sort((a, b) => (a.$2 ?? 1e9).compareTo(b.$2 ?? 1e9));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Locales cercanos'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _refresh,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newPlace,
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Nuevo local'),
      ),
      body: Column(
        children: [
          GpsStatusBanner(fix: _fix, waiting: _waitingGps),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Buscar por nombre o RUC',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: visible.isEmpty
                ? _EmptyState(
                    waitingGps: _waitingGps,
                    hasFix: _fix != null,
                    searching: _query.isNotEmpty,
                  )
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView.builder(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final (place, meters) = visible[i];
                        return _PlaceTile(
                          place: place,
                          meters: meters,
                          inRange:
                              _fix != null &&
                              isCloseEnoughToEnter(_fix!, place.position),
                          onEnter: () => widget.onEnter(place, _fix),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.place,
    required this.meters,
    required this.inRange,
    required this.onEnter,
  });

  final Place place;
  final double? meters;
  final bool inRange;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: inRange ? scheme.primaryContainer : null,
      child: ListTile(
        onTap: onEnter,
        leading: CircleAvatar(
          backgroundColor: inRange ? scheme.primary : scheme.surfaceContainer,
          foregroundColor: inRange ? scheme.onPrimary : scheme.onSurface,
          child: const Icon(Icons.storefront_outlined),
        ),
        title: Text(place.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'RUC ${place.ruc}'
          '${meters == null ? '' : ' · a ${formatDistance(meters!)}'}'
          '${inRange ? '\nEstás aquí' : ''}',
        ),
        isThreeLine: inRange,
        trailing: inRange
            ? FilledButton(onPressed: onEnter, child: const Text('Entrar'))
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.waitingGps,
    required this.hasFix,
    required this.searching,
  });

  final bool waitingGps;
  final bool hasFix;
  final bool searching;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = waitingGps
        ? (Icons.gps_not_fixed, 'Buscando tu ubicación…')
        : !hasFix
        ? (
            Icons.gps_off,
            'No hay señal GPS. Activa la ubicación o sal al aire libre y '
                'toca Actualizar.',
          )
        : searching
        ? (Icons.search_off, 'Ningún local cercano coincide con la búsqueda.')
        : (
            Icons.storefront_outlined,
            'No hay locales registrados cerca.\n'
                'Toca "Nuevo local" para crear el primero.',
          );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

/// Franja con el estado del GPS: verde (bien), naranja (débil), gris.
class GpsStatusBanner extends StatelessWidget {
  const GpsStatusBanner({super.key, required this.fix, this.waiting = false});

  final GeoFix? fix;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final f = fix;
    final good =
        f != null && f.accuracyMeters <= AppConfig.placeMaxAccuracyMeters;
    final (color, icon, text) = f == null
        ? (
            Theme.of(context).colorScheme.onSurfaceVariant,
            Icons.gps_not_fixed,
            waiting ? 'Buscando ubicación…' : 'Sin ubicación',
          )
        : good
        ? (
            Theme.of(context).colorScheme.primary,
            Icons.gps_fixed,
            'Ubicación precisa ±${f.accuracyMeters.round()} m',
          )
        : (
            Theme.of(context).colorScheme.tertiary,
            Icons.gps_not_fixed,
            'Señal débil ±${f.accuracyMeters.round()} m · acércate a la puerta',
          );
    return Container(
      width: double.infinity,
      color: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );
  }
}

String formatDistance(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

/// Formulario "Nuevo local": nombre, RUC, referencia y ubicación automática.
class RegisterPlacePage extends StatefulWidget {
  const RegisterPlacePage({
    super.key,
    required this.repository,
    required this.location,
    required this.camera,
    this.existing = const [],
  });

  final PlacesRepository repository;
  final LocationProbe location;

  /// Foto obligatoria de la fachada (decisión de Jon).
  final PhotoCapture camera;

  /// Locales ya cargados alrededor (para avisar si se repite).
  final List<Place> existing;

  @override
  State<RegisterPlacePage> createState() => _RegisterPlacePageState();
}

class _RegisterPlacePageState extends State<RegisterPlacePage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _ruc = TextEditingController();
  final _address = TextEditingController();
  GeoFix? _fix;
  bool _waiting = true;
  bool _saving = false;
  bool _takingPhoto = false;
  CapturedPhoto? _photo;
  GeoFix? _photoFix;
  StreamSubscription<GeoFix>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.location.watch().listen(_onFix, onError: (_) {});
    unawaited(
      widget.location.current().then((f) {
        if (f != null) {
          _onFix(f);
        } else if (mounted) {
          setState(() => _waiting = false);
        }
      }),
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _name.dispose();
    _ruc.dispose();
    _address.dispose();
    super.dispose();
  }

  void _onFix(GeoFix f) {
    if (!mounted) return;
    setState(() {
      // Se queda con la lectura más precisa de las recientes.
      final old = _fix;
      if (old == null ||
          f.accuracyMeters <= old.accuracyMeters ||
          f.time.difference(old.time) > const Duration(seconds: 20)) {
        _fix = f;
      }
      _waiting = false;
    });
  }

  bool get _gpsOk =>
      _fix != null && _fix!.accuracyMeters <= AppConfig.placeMaxAccuracyMeters;

  Future<void> _takePhoto() async {
    setState(() => _takingPhoto = true);
    try {
      final fixFuture = widget.location.current(
        timeout: const Duration(seconds: 20),
      );
      final photo = await widget.camera.take();
      if (photo == null) return;
      final fix = await fixFuture;
      if (mounted) {
        setState(() {
          _photo = photo;
          _photoFix = fix;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('No se pudo tomar la foto: $e')));
      }
    } finally {
      if (mounted) setState(() => _takingPhoto = false);
    }
  }

  /// Local muy cercano con el mismo RUC o nombre: probablemente repetido.
  Place? _duplicate(GeoFix fix) {
    final ruc = Ruc.normalize(_ruc.text);
    final name = Place.cleanName(_name.text).toLowerCase();
    for (final p in widget.existing) {
      if (distanceMeters(p.position, fix.position) > 50) continue;
      if (p.ruc == ruc || p.name.toLowerCase() == name) return p;
    }
    return null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final fix = _fix;
    final photo = _photo;
    if (fix == null || !_gpsOk || photo == null) return;
    final dup = _duplicate(fix);
    if (dup != null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Local repetido?'),
          content: Text(
            'Ya existe "${dup.name}" (RUC ${dup.ruc}) a '
            '${formatDistance(distanceMeters(dup.position, fix.position))}. '
            '¿Crear otro de todas formas?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('No'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Crear otro'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    setState(() => _saving = true);
    try {
      final place = await widget.repository.register(
        name: _name.text,
        ruc: _ruc.text,
        address: _address.text,
        fix: fix,
        photo: photo,
        photoFix: _photoFix,
      );
      if (mounted) Navigator.of(context).pop(place);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo local')),
      // SingleChildScrollView (no ListView): todos los campos siguen vivos
      // aunque no se vean, así la validación los revisa todos.
      body: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del local',
                  prefixIcon: Icon(Icons.storefront_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (v) => Place.validateName(v ?? ''),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _ruc,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(13),
                ],
                decoration: const InputDecoration(
                  labelText: 'RUC (13 números)',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (v) => Place.validateRuc(v ?? ''),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _address,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Referencia (opcional)',
                  hintText: 'Calle, esquina, frente a…',
                  prefixIcon: Icon(Icons.signpost_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GpsStatusBanner(fix: _fix, waiting: _waiting),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _gpsOk
                            ? 'El local se guarda en el punto donde estás ahora. '
                                  'Párate en la puerta del local.'
                            : 'Para guardar el local se necesita una ubicación '
                                  'de ±${AppConfig.placeMaxAccuracyMeters.round()} m '
                                  'o mejor. Sal a la puerta y espera unos segundos.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _FacadePhoto(
                photo: _photo,
                busy: _takingPhoto,
                onTake: _saving ? null : _takePhoto,
              ),
              const SizedBox(height: 24),
              if (_photo == null)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Falta la foto de la fachada.',
                    textAlign: TextAlign.center,
                  ),
                ),
              FilledButton.icon(
                onPressed: _saving || !_gpsOk || _photo == null ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Guardar local'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Foto obligatoria de la fachada en el formulario "Nuevo local".
class _FacadePhoto extends StatelessWidget {
  const _FacadePhoto({
    required this.photo,
    required this.busy,
    required this.onTake,
  });

  final CapturedPhoto? photo;
  final bool busy;
  final VoidCallback? onTake;

  @override
  Widget build(BuildContext context) {
    final p = photo;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (p != null)
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.memory(p.jpeg, fit: BoxFit.cover, cacheWidth: 800),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    p == null
                        ? 'Foto de la fachada (obligatoria). Que se vea el '
                              'letrero o la entrada del local.'
                        : 'Foto de la fachada lista.',
                  ),
                ),
                const SizedBox(width: 8),
                busy
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : (p == null
                          ? FilledButton.tonalIcon(
                              onPressed: onTake,
                              icon: const Icon(Icons.photo_camera_outlined),
                              label: const Text('Tomar foto'),
                            )
                          : TextButton.icon(
                              onPressed: onTake,
                              icon: const Icon(Icons.refresh),
                              label: const Text('Repetir'),
                            )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
