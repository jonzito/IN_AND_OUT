import 'package:inout_core/inout_core.dart';

/// Contrato del módulo de login. La implementación con Firebase Auth llega en el Paso 3.
abstract interface class AuthService {
  /// Usuario con sesión iniciada, o null.
  Future<AppUser?> currentUser();

  Future<AppUser> signIn({required String email, required String password});

  Future<void> signOut();
}
