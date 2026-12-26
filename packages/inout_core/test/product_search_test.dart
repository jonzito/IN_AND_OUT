import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

/// Lista inventada (la real no va en el repositorio).
const _items = [
  Product(code: '100', name: 'SHAMPOO MANZANILLA 250ML'),
  Product(code: '100-A', name: 'SHAMPOO MANZANILLA 250ML'),
  Product(code: '1002', name: 'SHAMPOO MANZANILLA 400 ML'),
  Product(code: '205', name: 'ACONDICIONADOR COCO 250ML'),
  Product(code: '310', name: 'TOALLITAS HÚMEDAS BEBÉ X 72 UN'),
  Product(code: '311', name: 'FLOWPACK TOALLITAS X 100 UN'),
  Product(code: '420', name: 'JABÓN LÍQUIDO AVENA'),
];

void main() {
  final search = ProductSearch(_items);
  List<String> codes(String q) => [for (final p in search.find(q)) p.code];

  test('por código: exacto primero, luego los que empiezan igual', () {
    expect(codes('100'), ['100', '100-A', '1002', '311']);
    expect(codes('100a').first, '100-A');
    expect(codes('100-a').first, '100-A');
    expect(codes(' 205 ').first, '205');
  });

  test('por nombre: incompleto, sin tildes y en otro orden', () {
    expect(codes('toall bebe'), contains('310'));
    expect(codes('toall bebe').first, '310');
    expect(codes('avena jabon'), ['420']);
    expect(codes('flow pack').first, '311');
  });

  test('con errores de escritura', () {
    expect(codes('champoo mansanila').take(3), {'100', '100-A', '1002'});
    expect(codes('acondisionador'), ['205']);
    expect(codes('toalitas humeda').first, '310');
    expect(codes('jabno'), ['420']);
    expect(codes('champu manzanila').take(3), {'100', '100-A', '1002'});
    expect(codes('javon likido').first, '420');
  });

  test('el tamaño separa presentaciones y no se adivina', () {
    expect(codes('manzanilla 400ml').first, '1002');
    expect(codes('manzanilla 250').first, '100');
  });

  test('sin parecido o vacío no devuelve nada', () {
    expect(codes('detergente'), isEmpty);
    expect(codes('  '), isEmpty);
    expect(search.find('ml', limit: 2), hasLength(2));
  });

  test('una lista grande responde al instante', () {
    final big = ProductSearch([
      for (var i = 0; i < 5000; i++)
        Product(code: '$i', name: 'PRODUCTO DE PRUEBA NUMERO $i COLOR AZUL'),
    ]);
    final watch = Stopwatch()..start();
    expect(big.find('prodcto asul 4321').first.code, '4321');
    expect(watch.elapsedMilliseconds, lessThan(1000));
  });
}
