/// Validación básica del RUC (R07).
///
/// Por ahora solo exige 13 dígitos. Pendiente de confirmar con Jon si se
/// agrega la validación completa (código de provincia y dígito verificador).
abstract final class Ruc {
  static final _pattern = RegExp(r'^\d{13}$');

  /// Quita espacios y guiones que el vendedor pueda escribir.
  static String normalize(String input) =>
      input.replaceAll(RegExp(r'[\s-]'), '');

  static bool isValid(String input) => _pattern.hasMatch(normalize(input));
}
