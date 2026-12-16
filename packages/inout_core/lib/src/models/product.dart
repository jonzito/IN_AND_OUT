/// Paso 9: un producto del catálogo (código y nombre).
///
/// El pedido NO guarda una referencia al catálogo: copia el código y el
/// nombre en cada línea. Así, si el catálogo cambia de fuente (lista
/// escrita por el vendedor, panel, o el servidor de la empresa), los
/// pedidos viejos siguen iguales.
class Product {
  const Product({required this.code, required this.name, this.unit});

  /// Normaliza el código igual que las líneas del pedido.
  static String normalizeCode(String code) => code.trim().toUpperCase();

  final String code;
  final String name;

  /// Unidad de venta (caja, unidad, kg...), si la fuente la trae.
  final String? unit;

  Map<String, Object?> toMap() => {
    'code': code,
    'name': name,
    if (unit != null) 'unit': unit,
  };

  factory Product.fromMap(Map<String, Object?> m) => Product(
    code: normalizeCode(m['code'] as String? ?? ''),
    name: (m['name'] as String? ?? '').trim(),
    unit: m['unit'] as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is Product && other.code == code && other.name == name;

  @override
  int get hashCode => Object.hash(code, name);
}
