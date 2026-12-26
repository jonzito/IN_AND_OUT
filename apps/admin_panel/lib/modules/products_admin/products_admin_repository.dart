import 'package:inout_core/inout_core.dart';

/// Lista de productos de la empresa.
abstract interface class ProductsAdminRepository {
  /// La lista completa (vacía si aún no se sube). Se actualiza sola.
  Stream<ProductList> watch();

  /// Reemplaza la lista. Los vendedores reciben solo los visibles.
  Future<void> save(List<CatalogItem> items, {required String adminId});
}

class ProductList {
  const ProductList({this.items = const [], this.updatedAt});

  final List<CatalogItem> items;
  final DateTime? updatedAt;
}

/// Lee los productos de las filas de un Excel ([rows], la primera con los
/// títulos). Lanza [FormatException] con el motivo si no se puede usar.
///
/// Acepta los títulos tal como salen del sistema de la empresa
/// (`TABLA[ItemCode]`) o escritos a mano (`Código`, `Nombre`).
({List<CatalogItem> items, int skipped}) catalogFromRows(
  List<List<String>> rows,
) {
  if (rows.isEmpty) throw const FormatException('El archivo está vacío');
  final titles = [
    for (final t in rows.first)
      normalizeText(RegExp(r'\[(.+)\]').firstMatch(t)?[1] ?? t)
          .replaceAll(' ', ''),
  ];
  int column(List<String> names) {
    for (final n in names) {
      final i = titles.indexOf(n);
      if (i >= 0) return i;
    }
    return -1;
  }

  final code = column(const ['itemcode', 'codigo', 'code']);
  final name = column(const [
    'itemname',
    'itemnombre',
    'nombre',
    'producto',
    'descripcion',
  ]);
  if (code < 0 || name < 0) {
    throw const FormatException(
      'Faltan las columnas ItemCode e ItemName (o Código y Nombre) en la '
      'primera fila',
    );
  }
  final barcode = column(const [
    'codebars',
    'itemcodigobarras',
    'codigodebarras',
    'codigobarras',
  ]);
  final line = column(const ['itemlineaproducto', 'lineaproducto', 'linea']);
  final brand = column(const ['marcanombre', 'marca']);
  final contractor = column(const [
    'contratantenombre',
    'contratante',
    'cliente',
  ]);
  final kind = column(const ['contratantetipo', 'tipo']);

  final items = <String, CatalogItem>{};
  var skipped = 0;
  for (final row in rows.skip(1)) {
    String at(int i) => i < 0 || i >= row.length
        ? ''
        : row[i].trim().replaceAll(RegExp(r'\s+'), ' ');
    if (row.every((c) => c.trim().isEmpty)) continue;
    final c = Product.normalizeCode(at(code));
    // Sin código, sin nombre o con el código repetido.
    if (c.isEmpty || at(name).isEmpty || items.containsKey(c)) {
      skipped++;
      continue;
    }
    items[c] = CatalogItem(
      code: c,
      name: at(name),
      barcode: at(barcode),
      line: at(line),
      brand: at(brand),
      contractor: at(contractor),
      kind: at(kind),
    );
  }
  if (items.isEmpty) throw const FormatException('No hay productos');
  if (items.length > AppConfig.catalogMaxItems) {
    throw const FormatException(
      'Son demasiados productos (máx. ${AppConfig.catalogMaxItems})',
    );
  }
  return (items: items.values.toList(), skipped: skipped);
}

/// [next] con los productos que ya estaban ocultos en [current].
List<CatalogItem> keepHidden(
  List<CatalogItem> next,
  List<CatalogItem> current,
) {
  final hidden = {
    for (final p in current)
      if (p.hidden) p.code,
  };
  return [
    for (final p in next) hidden.contains(p.code) ? p.withHidden(true) : p,
  ];
}
