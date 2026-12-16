import 'package:inout_core/inout_core.dart';

/// Contrato de usuarios del panel (Paso 10: crear, editar y desactivar).
///
/// Las pantallas solo conocen esto. Hoy lo cumple Firebase
/// ([FirestoreUsersRepository]); en producción puede ser el servidor de la
/// empresa sin tocar las pantallas.
abstract interface class UsersRepository {
  /// Todos los usuarios, por nombre. Se actualiza solo.
  Stream<List<AppUser>> watchUsers();

  /// Crea la cuenta (correo + contraseña inicial) y su perfil. Devuelve el
  /// id del usuario nuevo. Lanza [UserAdminFailure] con el motivo.
  Future<String> create({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    required String adminId,
  });

  /// Cambia nombre, rol o estado. Desactivar = ya no entra a la app ni al
  /// panel y las reglas le niegan todo; sus datos se conservan.
  Future<void> update(
    AppUser user, {
    required String adminId,
    String? name,
    UserRole? role,
    bool? active,
  });

  /// Manda al correo del usuario un enlace para poner otra contraseña.
  Future<void> sendPasswordReset(String email);
}

/// Error que se muestra tal cual al administrador.
class UserAdminFailure implements Exception {
  const UserAdminFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Revisa el formulario de alta. Devuelve el error o null.
String? newUserError({
  required String name,
  required String email,
  required String password,
}) {
  final n = name.trim();
  if (n.length < 2) return 'Escribe el nombre (mínimo 2 letras)';
  if (n.length > 80) return 'Nombre muy largo (máx. 80)';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim())) {
    return 'Correo no válido';
  }
  if (password.length < 8) return 'La contraseña debe tener 8 o más caracteres';
  return null;
}

/// ¿Puede el administrador [me] hacer este cambio sobre [user]? No se
/// puede quitar a sí mismo el rol ni desactivarse (se quedaría fuera).
String? selfChangeError(
  AppUser me,
  AppUser user, {
  UserRole? role,
  bool? active,
}) {
  if (me.id != user.id) return null;
  if (active == false) return 'No puedes desactivar tu propia cuenta.';
  if (role != null && role != user.role) {
    return 'No puedes cambiar tu propio rol.';
  }
  return null;
}
