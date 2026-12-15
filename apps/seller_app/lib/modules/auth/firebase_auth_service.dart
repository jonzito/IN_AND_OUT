import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:inout_core/inout_core.dart';

import 'auth_module.dart';

/// Implementación del login con Firebase Auth + perfil en Firestore (`users/{uid}`).
///
/// Seguridad: el perfil lo crea solo el administrador. Aunque alguien entre con
/// cualquier cuenta de Google, sin documento en `users` queda en [NoAccess] y las
/// reglas de Firestore le bloquean todo lo demás.
class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuth? auth, FirebaseFirestore? db})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Stream<AuthState> watch() => _auth.authStateChanges().asyncMap(_loadProfile);

  Future<AuthState> _loadProfile(User? user) async {
    if (user == null) return const SignedOut();
    final email = user.email ?? '';
    try {
      final doc = await _db.collection(Collections.users).doc(user.uid).get();
      final data = doc.data();
      if (data == null) return NoAccess(email);
      final profile = AppUser.fromMap(doc.id, data);
      if (!profile.active) return NoAccess(email);
      return SignedIn(profile);
    } on FirebaseException {
      // Sin permiso o sin conexión al leer el perfil: no se deja entrar.
      return NoAccess(email);
    } on ArgumentError {
      // Rol desconocido en el documento.
      return NoAccess(email);
    }
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  bool _googleReady = false;

  /// Login con Google nativo de Android (selector de cuentas del celular).
  /// Toma su configuración de `google-services.json` (requiere la huella SHA-1).
  @override
  Future<void> signInWithGoogle() async {
    final google = GoogleSignIn.instance;
    try {
      if (!_googleReady) {
        await google.initialize();
        _googleReady = true;
      }
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure('Google no devolvió la credencial.');
      }
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure('Se canceló el inicio de sesión con Google.');
      }
      throw AuthFailure('No se pudo entrar con Google (${e.code.name}).');
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_message(e));
    }
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    // Para que la próxima vez vuelva a preguntar qué cuenta de Google usar.
    if (_googleReady) await GoogleSignIn.instance.signOut();
  }

  String _message(FirebaseAuthException e) => switch (e.code) {
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' ||
    'invalid-email' => 'Correo o contraseña incorrectos.',
    'user-disabled' => 'Esta cuenta está desactivada.',
    'too-many-requests' => 'Demasiados intentos. Espera unos minutos.',
    'network-request-failed' => 'Sin conexión a internet.',
    'web-context-canceled' || 'canceled' => 'Se canceló el inicio de sesión.',
    _ => 'No se pudo iniciar sesión (${e.code}).',
  };
}
