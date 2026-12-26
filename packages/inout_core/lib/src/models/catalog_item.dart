import 'product.dart';

/// Producto de la lista de la empresa con las columnas que solo ve el
/// administrador (para filtrar). Al celular llegan únicamente [code] y
/// [name] (ver [Product]).
class CatalogItem {
  const CatalogItem({
    required this.code,
    required this.name,
    this.barcode = '',
    this.line = '',
    this.brand = '',
    this.contractor = '',
    this.kind = '',
    this.hidden = false,
  });

  final String code;
  final String name;
  final String barcode;

  /// Línea de producto.
  final String line;
  final String brand;

  /// Para quién se fabrica y de qué tipo es (marca propia, maquila...).
  final String contractor;
  final String kind;

  /// El administrador lo ocultó: los vendedores no lo ven.
  final bool hidden;

  Product get product => Product(code: code, name: name);

  CatalogItem withHidden(bool value) => CatalogItem(
    code: code,
    name: name,
    barcode: barcode,
    line: line,
    brand: brand,
    contractor: contractor,
    kind: kind,
    hidden: value,
  );

  Map<String, Object?> toMap() => {
    'code': code,
    'name': name,
    if (barcode.isNotEmpty) 'barcode': barcode,
    if (line.isNotEmpty) 'line': line,
    if (brand.isNotEmpty) 'brand': brand,
    if (contractor.isNotEmpty) 'contractor': contractor,
    if (kind.isNotEmpty) 'kind': kind,
    if (hidden) 'hidden': true,
  };

  factory CatalogItem.fromMap(Map<String, Object?> m) => CatalogItem(
    code: m['code'] as String? ?? '',
    name: m['name'] as String? ?? '',
    barcode: m['barcode'] as String? ?? '',
    line: m['line'] as String? ?? '',
    brand: m['brand'] as String? ?? '',
    contractor: m['contractor'] as String? ?? '',
    kind: m['kind'] as String? ?? '',
    hidden: m['hidden'] == true,
  );
}
