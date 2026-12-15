import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';

import 'modules/auth/auth_module.dart';
import 'modules/auth/firebase_auth_service.dart';
import 'modules/auth/login_page.dart';
import 'modules/modules.dart';

/// App del vendedor. Decide qué pantalla mostrar según la sesión y el perfil.
class SellerApp extends StatelessWidget {
  const SellerApp({super.key, this.auth});

  /// Se puede cambiar en las pruebas. En la app real usa Firebase.
  final AuthService? auth;

  @override
  Widget build(BuildContext context) {
    final service = auth ?? FirebaseAuthService();
    return MaterialApp(
      title: 'in and out',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF0B6E4F)),
      home: AuthGate(auth: service),
    );
  }
}

/// Puerta de entrada: sin sesión -> login; con sesión -> pantalla según el rol.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth});

  final AuthService auth;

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
            UserRole.seller => SellerHomePage(auth: auth, user: user),
            UserRole.admin => AdminHomePage(auth: auth, user: user),
          },
        };
      },
    );
  }
}

/// Inicio del vendedor: por ahora lista los módulos que se irán construyendo.
class SellerHomePage extends StatelessWidget {
  const SellerHomePage({super.key, required this.auth, required this.user});

  final AuthService auth;
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('in and out · Vendedor'),
        actions: [_SignOutButton(auth: auth)],
      ),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Hola ${user.name}. Perfil: vendedor.\n'
              'Módulos que se construyen paso a paso:',
            ),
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
