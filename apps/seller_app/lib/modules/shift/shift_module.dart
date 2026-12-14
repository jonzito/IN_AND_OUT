/// Contrato del módulo de jornada.
abstract interface class ShiftService {
  /// Revisa permisos y batería; si falta algo, devuelve qué falta.
  Future<List<String>> missingRequirements();

  Future<void> start();

  Future<void> end();

  bool get isActive;
}
