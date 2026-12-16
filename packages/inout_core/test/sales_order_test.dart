import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

const _shop = LatLng(-2.170998, -79.922359);
final _t0 = DateTime.utc(2026, 12, 15, 15);

Place _place() => Place.create(
  sellerId: 'v1',
  name: 'Tienda Don Pepe',
  ruc: '0912345678001',
  fix: GeoFix(position: _shop, accuracyMeters: 5, time: _t0),
  now: _t0,
);

Visit _open() => Visit.checkIn(
  sellerId: 'v1',
  shiftId: 's1',
  place: _place(),
  fix: GeoFix(position: _shop, accuracyMeters: 5, time: _t0),
  now: _t0,
);

Visit _closed({Duration length = const Duration(minutes: 20)}) =>
    _open().close(now: _t0.add(length), reason: VisitEndReason.manual);

OrderLine _line(String code, int qty, [String product = 'Arroz 1 kg']) =>
    OrderLine.clean(code: code, product: product, quantity: qty);

void main() {
  group('líneas', () {
    test('limpia código y producto', () {
      final l = OrderLine.clean(
        code: '  ab-12 ',
        product: ' Aceite   girasol  1 L ',
        quantity: 3,
      );
      expect(l.code, 'AB-12');
      expect(l.product, 'Aceite girasol 1 L');
      expect(l.error, isNull);
    });

    test('errores por línea', () {
      expect(_line('', 1).error, 'Falta el código');
      expect(_line('A1', 1, ' ').error, 'Falta el producto');
      expect(_line('A1', 0).error, contains('1 o más'));
      expect(_line('A1', AppConfig.orderMaxQuantity + 1).error, isNotNull);
      expect(_line('X' * 31, 1).error, contains('Código muy largo'));
    });

    test('pedido vacío o con líneas malas', () {
      expect(validateOrder(const []), ['Agrega al menos una línea']);
      expect(validateOrder([_line('A1', 2), _line('', 1)]), [
        'Línea 2: falta el código',
      ]);
      expect(validateOrder([_line('A1', 2)], comment: 'x' * 501), hasLength(1));
      expect(validateOrder([_line('A1', 2)]), isEmpty);
      expect(
        validateOrder([
          for (var i = 0; i <= AppConfig.orderMaxLines; i++) _line('C$i', 1),
        ]),
        contains(contains('Máximo')),
      );
    });
  });

  group('pedido', () {
    test('id = visita, total de unidades y ida y vuelta', () {
      final v = _open();
      final o = SalesOrder.create(
        visit: v,
        lines: [_line('A1', 2), _line('B2', 5, 'Azúcar')],
        comment: '  entregar el lunes ',
        now: _t0.add(const Duration(minutes: 5)),
      );
      expect(o.id, v.id);
      expect(o.units, 7);
      expect(o.comment, 'entregar el lunes');
      final m = o.toMap(flags: ['outsideVisit']);
      expect(m['lineCount'], 2);
      expect(m['units'], 7);
      expect(m['flagCount'], 1);
      expect(m['placeName'], 'Tienda Don Pepe');
      final back = SalesOrder.fromMap(o.id, m);
      expect(back.lines, o.lines);
      expect(back.createdAt, o.createdAt);
      expect(back.comment, o.comment);
    });

    test('corregir conserva la primera hora', () {
      final o = SalesOrder.create(
        visit: _open(),
        lines: [_line('A1', 2)],
        now: _t0.add(const Duration(minutes: 5)),
      );
      final e = o.edit(
        lines: [_line('A1', 3)],
        comment: '',
        now: _t0.add(const Duration(minutes: 9)),
      );
      expect(e.createdAt, o.createdAt);
      expect(e.savedAt, _t0.add(const Duration(minutes: 9)));
      expect(e.comment, isNull);
      expect(e.units, 3);
    });
  });

  group('revisión de horas (los sabidos)', () {
    SalesOrder order(Duration created, Duration saved) => SalesOrder.create(
      visit: _open(),
      lines: [_line('A1', 1)],
      now: _t0.add(created),
    ).edit(lines: [_line('A1', 1)], now: _t0.add(saved));

    test('dentro de la visita: sin marcas', () {
      expect(
        auditOrder(
          _closed(),
          order(const Duration(minutes: 3), const Duration(minutes: 10)),
        ),
        isEmpty,
      );
    });

    test('guardado después de terminar la visita: marcado', () {
      expect(
        auditOrder(
          _closed(),
          order(const Duration(minutes: 3), const Duration(minutes: 40)),
        ),
        [OrderFlag.outsideVisit],
      );
    });

    test('hora del celular antes de entrar: marcado', () {
      expect(
        auditOrder(
          _closed(),
          order(const Duration(minutes: -30), const Duration(minutes: 5)),
        ),
        [OrderFlag.outsideVisit],
      );
    });

    test('lo guardó mucho después de salir del local', () {
      final v = _open()
          .withPresence(leftAt: _t0.add(const Duration(minutes: 10)))
          .close(
            now: _t0.add(const Duration(minutes: 40)),
            reason: VisitEndReason.manual,
          );
      expect(
        auditOrder(
          v,
          order(const Duration(minutes: 3), const Duration(minutes: 35)),
        ),
        [OrderFlag.savedAfterLeaving],
      );
      expect(
        auditOrder(
          v,
          order(const Duration(minutes: 3), const Duration(minutes: 15)),
        ),
        isEmpty,
      );
    });
  });

  test('recuerda ítems usados (el más nuevo al final, con tope)', () {
    var known = rememberItems(const {}, [_line('A1', 1, 'Arroz')], max: 2);
    known = rememberItems(known, [_line('B2', 1, 'Azúcar')], max: 2);
    known = rememberItems(known, [_line('A1', 1, 'Arroz 2 kg')], max: 2);
    expect(known, {'B2': 'Azúcar', 'A1': 'Arroz 2 kg'});
    known = rememberItems(known, [_line('C3', 1, 'Sal')], max: 2);
    expect(known.keys, ['A1', 'C3']);
  });
}
