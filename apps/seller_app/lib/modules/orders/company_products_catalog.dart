import 'dart:convert';

import 'package:inout_core/inout_core.dart';

import 'product_catalog.dart';

/// Lista de productos de la empresa: el administrador la sube en el panel y
/// el celular guarda una copia, así se busca sin internet.
///
/// Un código que no está en la lista se puede escribir igual (producto nuevo
/// que aún no se sube): para eso sigue [remembered], lo que el vendedor ya
/// usó en pedidos anteriores.
class CompanyProductsCatalog implements ProductCatalog {
  CompanyProductsCatalog({
    required this.fetch,
    required this.load,
    required this.save,
    required this.remembered,
  });

  /// Trae la lista del servidor (null = el administrador aún no la sube).
  final Future<List<Product>?> Function() fetch;

  /// Copia en el celular, en texto JSON.
  final Future<String?> Function() load;
  final Future<void> Function(String json) save;
  final ProductCatalog remembered;

  Future<(Map<String, Product>, ProductSearch)>? _index;

  static (Map<String, Product>, ProductSearch) _build(List<Product> items) => (
    {for (final p in items) Product.normalizeCode(p.code): p},
    ProductSearch(items),
  );

  Future<(Map<String, Product>, ProductSearch)> _ready() =>
      _index ??= _fromPhone();

  Future<(Map<String, Product>, ProductSearch)> _fromPhone() async {
    try {
      final raw = await load();
      if (raw == null) return _build(const []);
      return _build([
        for (final m in jsonDecode(raw) as List)
          Product.fromMap((m as Map).cast<String, Object?>()),
      ]);
    } catch (_) {
      return _build(const []);
    }
  }

  @override
  Future<void> refresh() async {
    final items = await fetch();
    if (items == null) return;
    await save(jsonEncode([for (final p in items) p.toMap()]));
    _index = Future.value(_build(items));
  }

  @override
  bool get allowsFreeText => true;

  @override
  Future<Product?> byCode(String code) async {
    final (byCode, _) = await _ready();
    return byCode[Product.normalizeCode(code)] ?? await remembered.byCode(code);
  }

  @override
  Future<List<Product>> search(String text, {int limit = 8}) async {
    final (byCode, search) = await _ready();
    return byCode.isEmpty
        ? remembered.search(text, limit: limit)
        : search.find(text, limit: limit);
  }

  @override
  Future<void> remember(List<OrderLine> lines) => remembered.remember(lines);
}
