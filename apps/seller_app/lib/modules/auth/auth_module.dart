import 'package:inout_core/inout_core.dart';

/// Contrato del módulo de login. El resto de la app solo conoce esto,
/// así se puede cambiar Firebase por otro sistema sin tocar las pantallas.
abstract interface class AuthService {
  /// Avisa cada vez que cambia la sesión (entrar, salir, perfil no válido).
  Stream<AuthState> watch();

  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  Future<void> signInWithGoogle();

  Future<void> signOut();
}

/// Estado de la sesión.
sealed class AuthState {
  const AuthState();
}

/// Nadie ha iniciado sesión.
final class SignedOut extends AuthState {
  const SignedOut();
}

/// La cuenta existe pero no tiene perfil activo en `users` (o el rol es desconocido).
final class NoAccess extends AuthState {
  const NoAccess(this.email);
  final String email;
}

/// Sesión válida con su perfil (vendedor o administrador).
final class SignedIn extends AuthState {
  const SignedIn(this.user);
  final AppUser user;
}

/// Error que se muestra tal cual al usuario.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}
