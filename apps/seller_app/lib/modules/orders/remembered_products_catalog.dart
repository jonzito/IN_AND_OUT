import 'dart:convert';

import 'package:inout_core/inout_core.dart';

import 'product_catalog.dart';

/// Catálogo de respaldo: los productos que el vendedor ya escribió en pedidos
/// anteriores (se guardan en el celular, hasta [AppConfig.orderRememberItems]).
/// Permite escribir productos nuevos.
class RememberedProductsCatalog implements ProductCatalog {
  RememberedProductsCatalog({required this.load, required this.save});

  /// Lee y guarda la lista en el celular (texto JSON código -> nombre).
  final Future<String?> Function() load;
  final Future<void> Function(String json) save;

  Future<Map<String, String>> _known() async {
    final raw = await load();
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> refresh() async {}

  @override
  bool get allowsFreeText => true;

  @override
  Future<Product?> byCode(String code) async {
    final c = Product.normalizeCode(code);
    final name = (await _known())[c];
    return name == null ? null : Product(code: c, name: name);
  }

  @override
  Future<List<Product>> search(String text, {int limit = 8}) async {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final known = await _known();
    return [
      for (final MapEntry(key: code, value: name)
          in known.entries.toList().reversed)
        if (code.toLowerCase().contains(q) || name.toLowerCase().contains(q))
          Product(code: code, name: name),
    ].take(limit).toList();
  }

  @override
  Future<void> remember(List<OrderLine> lines) async =>
      save(jsonEncode(rememberItems(await _known(), lines)));
}
