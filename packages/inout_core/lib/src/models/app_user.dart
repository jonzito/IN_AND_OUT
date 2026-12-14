import '../roles.dart';

/// Usuario del sistema (colección `users`).
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.active = true,
    this.deviceId,
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final bool active;

  /// Celular registrado del vendedor (seguridad: ver si entra desde otro).
  final String? deviceId;

  bool get isAdmin => role == UserRole.admin;

  Map<String, Object?> toMap() => {
    'name': name,
    'email': email,
    'role': role.id,
    'active': active,
    'deviceId': deviceId,
  };

  factory AppUser.fromMap(String id, Map<String, Object?> map) => AppUser(
    id: id,
    name: map['name'] as String? ?? '',
    email: map['email'] as String? ?? '',
    role: UserRole.fromId(map['role'] as String? ?? UserRole.seller.id),
    active: map['active'] as bool? ?? true,
    deviceId: map['deviceId'] as String?,
  );
}
