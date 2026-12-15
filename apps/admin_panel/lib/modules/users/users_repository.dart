import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

/// Usuarios (para mostrar nombres y elegir a quién asignar actividades).
/// Crear y desactivar usuarios desde el panel queda para más adelante.
abstract interface class UsersRepository {
  Stream<List<AppUser>> watchUsers();
}

class FirestoreUsersRepository implements UsersRepository {
  FirestoreUsersRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<List<AppUser>> watchUsers() =>
      _db.collection(Collections.users).snapshots().map((snap) {
        final out = <AppUser>[];
        for (final d in snap.docs) {
          try {
            out.add(AppUser.fromMap(d.id, d.data()));
          } catch (_) {
            // rol desconocido: se omite
          }
        }
        out.sort((a, b) => a.name.compareTo(b.name));
        return out;
      });
}
