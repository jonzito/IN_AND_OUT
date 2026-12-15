import 'package:inout_core/inout_core.dart';

/// Contrato del login del panel. Las pantallas solo conocen esto; así se
/// puede cambiar Firebase por el servidor de la empresa sin tocarlas.
abstract interface class AdminAuth {
  /// Avisa cada vez que cambia la sesión.
  Stream<AdminAuthState> watch();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  /// Ventana de Google del navegador.
  Future<void> signInWithGoogle();

  Future<void> signOut();
}

sealed class AdminAuthState {
  const AdminAuthState();
}

/// Nadie ha iniciado sesión.
final class AdminSignedOut extends AdminAuthState {
  const AdminSignedOut();
}

/// Entró una cuenta que no es de administrador activo: se cierra la sesión
/// y se muestra el motivo en el login.
final class AdminRejected extends AdminAuthState {
  const AdminRejected(this.message);
  final String message;
}

/// Administrador activo (perfil `users/{uid}` con role = admin).
final class AdminSignedIn extends AdminAuthState {
  const AdminSignedIn(this.user);
  final AppUser user;
}

/// Error que se muestra tal cual.
class AdminAuthFailure implements Exception {
  const AdminAuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Decide si un perfil puede usar el panel. Devuelve el motivo del rechazo
/// o null si puede entrar.
String? adminRejection(AppUser? profile) {
  if (profile == null) return 'Esta cuenta no tiene perfil en el sistema.';
  if (!profile.active) return 'Esta cuenta está desactivada.';
  if (!profile.isAdmin) {
    return 'Esta cuenta es de vendedor. El panel es solo para administradores.';
  }
  return null;
}
