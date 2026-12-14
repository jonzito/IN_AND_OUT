/// Perfiles del sistema (R06). Para agregar uno nuevo (R15, por ejemplo
/// supervisor de zona) basta con sumarlo aquí y en las reglas de Firebase.
enum UserRole {
  seller('seller'),
  admin('admin');

  const UserRole(this.id);

  /// Valor que se guarda en Firestore.
  final String id;

  static UserRole fromId(String value) => UserRole.values.firstWhere(
    (r) => r.id == value,
    orElse: () => throw ArgumentError.value(value, 'value', 'Rol desconocido'),
  );
}
