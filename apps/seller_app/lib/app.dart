import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'modules/auth/auth_module.dart';
import 'modules/auth/firebase_auth_service.dart';
import 'modules/auth/login_page.dart';
import 'modules/modules.dart';
import 'modules/route_map/route_map_module.dart';
import 'modules/route_map/route_map_page.dart';
import 'modules/route_map/sqlite_route_store.dart';
import 'modules/shift/foreground_shift_service.dart';
import 'modules/shift/shift_module.dart';
import 'modules/shift/shift_panel.dart';

/// Crea el servicio de jornada de un vendedor (en pruebas se usa uno falso).
typedef ShiftServiceFactory = ShiftService Function(AppUser user);

/// App del vendedor. Decide qué pantalla mostrar según la sesión y el perfil.
class SellerApp extends StatelessWidget {
  const SellerApp({
    super.key,
    this.auth,
    this.shiftFactory,
    this.openRouteStore,
    this.showMapTiles = true,
  });

  /// Se puede cambiar en las pruebas. En la app real usa Firebase.
  final AuthService? auth;

  /// Se puede cambiar en las pruebas. En la app real usa GPS de Android.
  final ShiftServiceFactory? shiftFactory;

  /// Se puede cambiar en las pruebas. En la app real usa SQLite.
  final RouteStoreOpener? openRouteStore;

  /// En pruebas se apaga para no descargar mapas.
  final bool showMapTiles;

  @override
  Widget build(BuildContext context) {
    final service = auth ?? FirebaseAuthService();
    return MaterialApp(
      title: 'in and out',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F)),
      home: AuthGate(
        auth: service,
        shiftFactory: shiftFactory ?? ForegroundShiftService.new,
        openRouteStore: openRouteStore ?? SqliteRouteStore.open,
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
    this.showMapTiles = true,
  });

  final AuthService auth;
  final ShiftServiceFactory shiftFactory;
  final RouteStoreOpener openRouteStore;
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
    this.showMapTiles = true,
  });

  final AuthService auth;
  final AppUser user;
  final ShiftServiceFactory shiftFactory;
  final RouteStoreOpener openRouteStore;
  final bool showMapTiles;

  @override
  State<SellerHomePage> createState() => _SellerHomePageState();
}

class _SellerHomePageState extends State<SellerHomePage> {
  late final ShiftService _shift = widget.shiftFactory(widget.user);

  @override
  void dispose() {
    _shift.dispose();
    super.dispose();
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
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('in and out · Vendedor'),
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
            child: Text('Hola ${widget.user.name}.'),
          ),
          ShiftPanel(service: _shift),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: FilledButton.tonalIcon(
              onPressed: _openMap,
              icon: const Icon(Icons.map_outlined),
              label: const Text('Ver mi ruta de hoy'),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('Módulos que se construyen paso a paso:'),
          ),
          for (final m in sellerModules)
            ListTile(
              leading: const Icon(Icons.extension_outlined),
              title: Text(m.id),
              subtitle: Text(m.description),
              trailing: Text(m.step),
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
        title: const Text('in and out · Administrador'),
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
