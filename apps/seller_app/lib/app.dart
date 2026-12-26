import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

import 'field_services.dart';
import 'modules/auth/auth_module.dart';
import 'modules/auth/firebase_auth_service.dart';
import 'modules/auth/login_page.dart';

import 'modules/places/nearby_places_panel.dart';
import 'modules/places/places_page.dart';
import 'modules/planned_route/planned_route_card.dart';
import 'modules/route_map/route_map_module.dart';
import 'modules/route_map/route_map_page.dart';
import 'modules/route_map/sqlite_route_store.dart';
import 'modules/shift/foreground_shift_service.dart';
import 'modules/shift/shift_module.dart';
import 'modules/shift/shift_panel.dart';
import 'modules/visits/late_photos_page.dart';
import 'modules/visits/visit_aware_shift_service.dart';
import 'modules/visits/visit_page.dart';
import 'modules/visits/visits_module.dart';

/// Crea el servicio de jornada de un vendedor (en pruebas se usa uno falso).
typedef ShiftServiceFactory = ShiftService Function(AppUser user);

/// App del vendedor. Decide qué pantalla mostrar según la sesión y el perfil.
class SellerApp extends StatelessWidget {
  const SellerApp({
    super.key,
    this.auth,
    this.shiftFactory,
    this.openRouteStore,
    this.fieldFactory,
    this.showMapTiles = true,
  });

  /// Se puede cambiar en las pruebas. En la app real usa Firebase.
  final AuthService? auth;

  /// Se puede cambiar en las pruebas. En la app real usa GPS de Android.
  final ShiftServiceFactory? shiftFactory;

  /// Se puede cambiar en las pruebas. En la app real usa SQLite.
  final RouteStoreOpener? openRouteStore;

  /// Se puede cambiar en las pruebas. En la app real: GPS, cámara, SQLite.
  final FieldServicesFactory? fieldFactory;

  /// En pruebas se apaga para no descargar mapas.
  final bool showMapTiles;

  @override
  Widget build(BuildContext context) {
    final service = auth ?? FirebaseAuthService();
    return MaterialApp(
      title: 'in and out',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: AuthGate(
        auth: service,
        shiftFactory: shiftFactory ?? ForegroundShiftService.new,
        openRouteStore: openRouteStore ?? SqliteRouteStore.open,
        fieldFactory: fieldFactory ?? FieldServices.real,
        showMapTiles: showMapTiles,
      ),
    );
  }
}

/// Puerta de entrada: sin sesión -> login; con sesión -> pantalla según el rol.
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.shiftFactory,
    required this.openRouteStore,
    required this.fieldFactory,
    this.showMapTiles = true,
  });

  final AuthService auth;
  final ShiftServiceFactory shiftFactory;
  final RouteStoreOpener openRouteStore;
  final FieldServicesFactory fieldFactory;
  final bool showMapTiles;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Se crea una sola vez para no reiniciar la escucha en cada redibujado.
  late final Stream<AuthState> _states = widget.auth.watch();

  @override
  Widget build(BuildContext context) {
    final auth = widget.auth;
    return StreamBuilder<AuthState>(
      stream: _states,
      builder: (context, snapshot) {
        final state = snapshot.data;
        if (state == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return switch (state) {
          SignedOut() => LoginPage(auth: auth),
          NoAccess(:final email) => NoAccessPage(auth: auth, email: email),
          SignedIn(:final user) => switch (user.role) {
            UserRole.seller => SellerHomePage(
              key: ValueKey(user.id),
              auth: auth,
              user: user,
              shiftFactory: widget.shiftFactory,
              openRouteStore: widget.openRouteStore,
              fieldFactory: widget.fieldFactory,
              showMapTiles: widget.showMapTiles,
            ),
            UserRole.admin => AdminHomePage(auth: auth, user: user),
          },
        };
      },
    );
  }
}

/// Inicio del vendedor: jornada arriba y, debajo, los módulos que se irán
/// construyendo.
class SellerHomePage extends StatefulWidget {
  const SellerHomePage({
    super.key,
    required this.auth,
    required this.user,
    required this.shiftFactory,
    required this.openRouteStore,
    required this.fieldFactory,
    this.showMapTiles = true,
  });

  final AuthService auth;
  final AppUser user;
  final ShiftServiceFactory shiftFactory;
  final RouteStoreOpener openRouteStore;
  final FieldServicesFactory fieldFactory;
  final bool showMapTiles;

  @override
  State<SellerHomePage> createState() => _SellerHomePageState();
}

class _SellerHomePageState extends State<SellerHomePage> {
  late final FieldServices _field = widget.fieldFactory(widget.user);

  /// La jornada, envuelta para cerrar la visita abierta al terminarla.
  late final ShiftService _shift = VisitAwareShiftService(
    widget.shiftFactory(widget.user),
    _field.visits,
  );
  OpenVisit? _openVisit;
  StreamSubscription<ShiftStatus>? _statusSub;
  int _visitsDone = 0;

  /// Paso 8b: posiciones de la jornada para "Locales cerca".
  late final Stream<LatLng> _positions = _shift.watch().expand(
    (s) => [
      if (s.lastPoint case TrackPoint(:final lat?, :final lng?))
        LatLng(lat, lng),
    ],
  );

  @override
  void initState() {
    super.initState();
    unawaited(_checkOpenVisit());
    // Paso 8: el servicio de la jornada abre y cierra visitas solo (llegada
    // y salida por GPS): con cada lectura se refresca la tarjeta.
    _statusSub = _shift.watch().listen((_) => unawaited(_refreshVisit()));
    // Paso 8: actividades al día (sin señal se usa la copia guardada).
    unawaited(
      _field.tasks.download().then((_) {
        if (mounted) setState(() => _visitsDone++);
      }, onError: (_) {}),
    );
    // Lista de productos: una lectura al abrir la app.
    unawaited(_field.products.refresh().then((_) {}, onError: (_) {}));
    _refreshForms();
  }

  @override
  void dispose() {
    _statusSub?.cancel();
    _shift.dispose();
    super.dispose();
  }

  /// Formularios al día, sin hacer esperar al vendedor.
  void _refreshForms() =>
      unawaited(_field.forms.download().then((_) {}, onError: (_) {}));

  Future<void> _refreshVisit() async {
    try {
      final open = await _field.visits.current();
      if (mounted) setState(() => _openVisit = open);
    } catch (_) {}
  }

  /// Si quedó una visita abierta de una jornada que ya terminó (por ejemplo,
  /// se cerró sola por la hora), se cierra marcada. Si no, se muestra.
  Future<void> _checkOpenVisit() async {
    try {
      final status = await _shift.load();
      await _field.visits.closeIfShiftChanged(status.shift?.id);
      final open = await _field.visits.current();
      if (mounted) setState(() => _openVisit = open);
    } catch (_) {
      // La pantalla de inicio no debe fallar por esto.
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _openPlaces() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PlacesPage(
        repository: _field.places,
        location: _field.location,
        camera: _field.camera,
        onEnter: _enter,
      ),
    ),
  );

  /// "Entrar" en un local: exige jornada activa y una sola visita a la vez.
  /// Si está lejos o sin GPS puede entrar igual, pero queda marcado.
  Future<void> _enter(Place place, GeoFix? lastFix) async {
    final status = await _shift.load();
    final shift = status.shift;
    if (shift == null) {
      _snack('Inicia la jornada para registrar visitas.');
      return;
    }
    final open = await _field.visits.current();
    if (open != null) {
      if (open.visit.placeId == place.id) {
        await _openVisitPage();
      } else {
        _snack('Primero termina la visita en ${open.visit.placeName}.');
      }
      return;
    }
    final fix = await _field.location.current() ?? lastFix;
    if (!mounted) return;
    final warning = fix == null
        ? 'No hay señal GPS.'
        : isCloseEnoughToEnter(fix, place.position)
        ? null
        : 'Estás a ${formatDistance(distanceMeters(fix.position, place.position))} '
              'de "${place.name}".';
    if (warning != null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Entrar igual?'),
          content: Text(
            '$warning Si entras desde aquí, la visita quedará marcada para '
            'revisión.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Entrar igual'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    try {
      await _field.visits.checkIn(place: place, shiftId: shift.id, fix: fix);
    } catch (e) {
      _snack('$e');
      return;
    }
    // Paso 10: visto en "Ruta de hoy" (si el local está en la ruta).
    try {
      await _field.plannedRoute?.markVisited(place.id);
    } catch (_) {}
    _refreshForms();
    await _openVisitPage();
  }

  /// "Cómo llegar": abre Google Maps con el camino hasta el local.
  Future<void> _openDirections(PlannedStop stop) async {
    final opened = await _field.directions.open(stop.position);
    if (!opened && mounted) _snack('No se pudo abrir Google Maps.');
  }

  Future<void> _openVisitPage() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => VisitPage(
          places: _field.places,
          visits: _field.visits,
          camera: _field.camera,
          gallery: _field.gallery,
          location: _field.location,
          products: _field.products,
        ),
      ),
    );
    if (done == true) {
      _snack('Visita guardada. Se enviará con el próximo envío.');
    }
    final open = await _field.visits.current();
    if (mounted) {
      setState(() {
        _openVisit = open;
        _visitsDone++; // vuelve a contar actividades en "Locales cerca"
      });
    }
  }

  /// Fotos de galería para visitas ya terminadas.
  Future<void> _openLatePhotos() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            LatePhotosPage(visits: _field.visits, gallery: _field.gallery),
      ),
    );
    // Con la jornada abierta salen en el próximo envío; sin jornada nadie
    // más vacía la cola.
    try {
      if (!(await _shift.load()).isActive) await _shift.sendPendingNow();
    } catch (_) {} // quedan en la cola para el próximo intento
  }

  /// No se puede cerrar sesión con la jornada abierta: el GPS seguiría
  /// enviando datos sin dueño.
  Future<void> _signOut() async {
    final status = await _shift.load();
    if (status.isActive) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero termina la jornada para cerrar sesión.'),
        ),
      );
      return;
    }
    await widget.auth.signOut();
  }

  void _openMap() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RouteMapPage(
        openStore: widget.openRouteStore,
        shiftService: _shift,
        showTiles: widget.showMapTiles,
        places: _field.places,
        loadTasks: _field.tasks.cached,
        loadPlanned: _field.plannedRoute?.today,
        onEnter: (place) {
          Navigator.of(context).pop();
          unawaited(_enter(place, null));
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/operfel.png',
                height: 42,
                semanticLabel: 'Operfel',
              ),
              const SizedBox(height: 26, child: VerticalDivider(width: 20)),
              const Text(
                'in and out · Vendedor',
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: _signOut,
          ),
        ],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Hola ${widget.user.name}.',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          ShiftPanel(service: _shift),
          if (_openVisit case final open?)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              color: Theme.of(context).colorScheme.tertiaryContainer,
              child: ListTile(
                titleTextStyle: Theme.of(context).textTheme.titleMedium,
                leading: const Icon(Icons.storefront_outlined),
                title: Text('Visita en curso: ${open.visit.placeName}'),
                subtitle: Text(
                  [
                    if (open.visit.auto)
                      'Llegada automática ${_hhmm(open.visit.checkInAt)}',
                    if (open.visit.leftAt case final left?)
                      'Saliste del local ${_hhmm(left)}',
                    'Fotos: ${open.of(PhotoKind.before).length} de antes, '
                        '${open.of(PhotoKind.after).length} de después',
                  ].join('\n'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: _openVisitPage,
              ),
            ),
          // Paso 10: ruta del día que armó el administrador.
          if (_field.plannedRoute case final planned?)
            PlannedRouteCard(
              source: planned,
              places: _field.places,
              refreshToken: _visitsDone,
              onEnter: (place) => unawaited(_enter(place, null)),
              onDirections: (stop) => unawaited(_openDirections(stop)),
            ),
          // Paso 8b: panel principal con los locales cercanos.
          NearbyPlacesPanel(
            places: _field.places,
            location: _field.location,
            tasks: _field.tasks,
            camera: _field.camera,
            positions: _positions,
            refreshToken: _visitsDone,
            onEnter: (place, fix) => unawaited(_enter(place, fix)),
            onSeeAll: _openPlaces,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FilledButton.tonalIcon(
              onPressed: _openPlaces,
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('Locales y visitas'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FilledButton.tonalIcon(
              onPressed: _openLatePhotos,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Agregar fotos a visitas terminadas'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: FilledButton.tonalIcon(
              onPressed: _openMap,
              icon: const Icon(Icons.map_outlined),
              label: const Text('Ver mi ruta de hoy'),
            ),
          ),
        ],
      ),
    );
  }
}

/// El administrador trabaja en el panel web; aquí solo se confirma su perfil.
class AdminHomePage extends StatelessWidget {
  const AdminHomePage({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/operfel.png',
                height: 42,
                semanticLabel: 'Operfel',
              ),
              const SizedBox(height: 26, child: VerticalDivider(width: 20)),
              const Text(
                'in and out · Administrador',
                style: TextStyle(fontSize: 14),
              ),
            ],
          ),
        ),
        actions: [_SignOutButton(auth: auth)],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Hola ${user.name}. Perfil: administrador.\n\n'
            'Las rutas, visitas y reportes se verán en el panel web.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// Entró con una cuenta válida pero sin perfil activo en `users`.
class NoAccessPage extends StatelessWidget {
  const NoAccessPage({super.key, required this.auth, required this.email});

  final AuthService auth;
  final String email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('in and out')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 48),
              const SizedBox(height: 16),
              Text(
                'La cuenta $email no tiene acceso.\n'
                'Pide al administrador que te dé de alta.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: auth.signOut, child: const Text('Salir')),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.auth});

  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Cerrar sesión',
      icon: const Icon(Icons.logout),
      onPressed: auth.signOut,
    );
  }
}

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}
