import 'package:flutter_test/flutter_test.dart';
import 'package:inout_core/inout_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:seller_app/modules/orders/orders_module.dart';

import 'fakes.dart';

/// Catálogo "oficial" de prueba (como sería uno que viene del servidor de
/// la empresa): no admite productos escritos a mano.
class _OfficialCatalog implements ProductCatalog {
  static const _items = [
    Product(code: 'A1', name: 'Arroz 1 kg'),
    Product(code: 'B2', name: 'Azúcar 2 kg'),
  ];

  @override
  bool get allowsFreeText => false;

  @override
  Future<Product?> byCode(String code) async {
    final c = Product.normalizeCode(code);
    return _items.where((p) => p.code == c).firstOrNull;
  }

  @override
  Future<List<Product>> search(String text, {int limit = 8}) async => [
    for (final p in _items)
      if (p.name.toLowerCase().contains(text.toLowerCase())) p,
  ];

  @override
  Future<void> refresh() async {}

  @override
  Future<void> remember(List<OrderLine> lines) async {}
}

OrderLine _l(String code, String product) =>
    OrderLine.clean(code: code, product: product, quantity: 1);

void main() {
  test('catálogo local: recuerda, busca por código y por nombre', () async {
    final c = memoryCatalog();
    expect(await c.byCode('a1'), isNull);
    await c.remember([_l('a1', 'Arroz 1 kg'), _l('B2', 'Azúcar')]);
    expect(
      await c.byCode(' a1 '),
      const Product(code: 'A1', name: 'Arroz 1 kg'),
    );
    expect((await c.search('azú')).single.code, 'B2');
    expect(await c.search(''), isEmpty);
    expect(c.allowsFreeText, isTrue);
  });

  Future<List<OrderLine>?> openPage(
    WidgetTester tester,
    ProductCatalog catalog,
  ) async {
    List<OrderLine>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: OrderPage(
          placeName: 'Tienda',
          initial: null,
          catalog: catalog,
          onSave: (lines, _) async => saved = lines,
          onRemove: () async {},
        ),
      ),
    );
    return saved;
  }

  testWidgets('el código conocido llena solo el producto', (tester) async {
    final c = memoryCatalog();
    await c.remember([_l('A1', 'Arroz 1 kg')]);
    await openPage(tester, c);
    await tester.enterText(find.byKey(const Key('code0')), 'a1');
    await tester.pumpAndSettle();
    expect(find.text('Arroz 1 kg'), findsOneWidget);
  });

  testWidgets('catálogo oficial: rechaza códigos que no existen', (
    tester,
  ) async {
    await openPage(tester, _OfficialCatalog());
    await tester.enterText(find.byKey(const Key('code0')), 'Z9');
    await tester.enterText(find.byKey(const Key('product0')), 'Inventado');
    await tester.tap(find.text('Guardar pedido'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('el código no está en el catálogo'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('code0')), 'b2');
    await tester.pumpAndSettle();
    expect(
      find.text('Inventado'),
      findsOneWidget,
      reason: 'no pisa lo escrito',
    );
  });
}
