import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:inout_core/inout_core.dart';

import 'users_repository.dart';

/// Usuarios en Firebase: la cuenta en Authentication y el perfil en
/// `users/{uid}`.
///
/// Crear una cuenta desde el navegador normalmente deja ADENTRO al usuario
/// nuevo (y saca al administrador). Para evitarlo, la cuenta se crea con una
/// segunda conexión a Firebase ("altas") que se cierra enseguida; la sesión
/// del administrador no se toca. Así no hace falta Cloud Functions (que
/// exige el plan con tarjeta).
class FirestoreUsersRepository implements UsersRepository {
  FirestoreUsersRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection(Collections.users);

  @override
  Stream<List<AppUser>> watchUsers() => _users.snapshots().map((snap) {
    final out = <AppUser>[];
    for (final d in snap.docs) {
      try {
        out.add(AppUser.fromMap(d.id, d.data()));
      } catch (_) {
        // rol desconocido: se omite
      }
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  });

  Future<FirebaseApp> _creatorApp() async {
    const name = 'altas';
    for (final a in Firebase.apps) {
      if (a.name == name) return a;
    }
    return Firebase.initializeApp(name: name, options: Firebase.app().options);
  }

  @override
  Future<String> create({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String adminId,
  }) async {
    final auth = FirebaseAuth.instanceFor(app: await _creatorApp());
    final String uid;
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      uid = cred.user!.uid;
    } on FirebaseAuthException catch (e) {
      throw UserAdminFailure(switch (e.code) {
        'email-already-in-use' =>
          'Ese correo ya tiene cuenta. Si es de alguien que ya estaba, '
              'búscalo en la lista y actívalo.',
        'invalid-email' => 'Correo no válido.',
        'weak-password' => 'Contraseña muy débil.',
        'operation-not-allowed' =>
          'El acceso con correo y contraseña está apagado en Firebase.',
        _ => 'No se pudo crear la cuenta (${e.code}).',
      });
    } finally {
      await auth.signOut();
    }
    final user = AppUser(
      id: uid,
      name: name.trim(),
      email: email.trim().toLowerCase(),
      role: role,
    );
    await _users.doc(uid).set({
      ...user.toMap()..remove('deviceId'),
      'createdBy': adminId,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
    return uid;
  }

  @override
  Future<void> update(
    AppUser user, {
    required String adminId,
    String? name,
    UserRole? role,
    bool? active,
  }) => _users.doc(user.id).update({
    if (name != null) 'name': name.trim(),
    'role': ?role?.id,
    'active': ?active,
    'updatedBy': adminId,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
  });

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw UserAdminFailure('No se pudo enviar el correo (${e.code}).');
    }
  }
}
