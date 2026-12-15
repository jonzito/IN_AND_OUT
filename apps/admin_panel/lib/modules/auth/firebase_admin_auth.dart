import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:inout_core/inout_core.dart';

import 'admin_auth.dart';

/// Login del panel con Firebase Auth + perfil en `users/{uid}`.
///
/// Seguridad: aunque alguien entre con cualquier cuenta, si su perfil no es
/// de administrador activo se le cierra la sesión al instante. Y aunque
/// alguien modificara el panel en su navegador, las reglas de Firestore
/// revisan el rol en el servidor en cada lectura y escritura.
class FirebaseAdminAuth implements AdminAuth {
  FirebaseAdminAuth({FirebaseAuth? auth, FirebaseFirestore? db})
    : _auth = auth ?? FirebaseAuth.instance,
      _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Stream<AdminAuthState> watch() => _auth.authStateChanges().asyncMap(_check);

  Future<AdminAuthState> _check(User? user) async {
    if (user == null) return const AdminSignedOut();
    AppUser? profile;
    try {
      final doc = await _db.collection(Collections.users).doc(user.uid).get();
      final data = doc.data();
      if (data != null) profile = AppUser.fromMap(doc.id, data);
    } on FirebaseException catch (e) {
      await _auth.signOut();
      return AdminRejected('No se pudo leer tu perfil (${e.code}).');
    } on ArgumentError {
      profile = null; // rol desconocido
    }
    final why = adminRejection(profile);
    if (why != null) {
      await _auth.signOut();
      return AdminRejected(why);
    }
    return AdminSignedIn(profile!);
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
      throw AdminAuthFailure(_message(e));
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      await _auth.signInWithPopup(
        GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'}),
      );
    } on FirebaseAuthException catch (e) {
      throw AdminAuthFailure(_message(e));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  String _message(FirebaseAuthException e) => switch (e.code) {
    'invalid-credential' ||
    'wrong-password' ||
    'user-not-found' ||
    'invalid-email' => 'Correo o contraseña incorrectos.',
    'user-disabled' => 'Esta cuenta está desactivada.',
    'too-many-requests' => 'Demasiados intentos. Espera unos minutos.',
    'network-request-failed' => 'Sin conexión a internet.',
    'popup-closed-by-user' ||
    'cancelled-popup-request' => 'Se cerró la ventana de Google.',
    'popup-blocked' =>
      'El navegador bloqueó la ventana de Google. Permite ventanas emergentes.',
    'unauthorized-domain' =>
      'Este dominio no está autorizado en Firebase (Authentication > '
          'Configuración > Dominios autorizados).',
    _ => 'No se pudo iniciar sesión (${e.code}).',
  };
}
