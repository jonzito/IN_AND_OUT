import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

const _a = LatLng(-2.170998, -79.922359);
final _t0 = DateTime.utc(2026, 12, 15, 10);

/// Punto a [meters] al norte de [base].
LatLng _north(LatLng base, double meters) =>
    LatLng(base.lat + meters / 111195, base.lng);

Place _place(String id, LatLng at) => Place(
  id: id,
  name: id,
  ruc: '0912345678001',
  position: at,
  createdBy: 'v1',
  createdAt: _t0,
);

GeoFix _fix(LatLng p, int minute, {double acc = 5, bool mock = false}) =>
    GeoFix(
      position: p,
      accuracyMeters: acc,
      time: _t0.add(Duration(minutes: minute)),
      isMocked: mock,
    );

void main() {
  final a = _place('A', _a);
  // B a 25 m de A (locales pegados).
  final b = _place('B', _north(_a, 25));
  final far = _place('C', _north(_a, 400));

  test(
    'llegada: 2 lecturas seguidas a menos de 30 m, con la hora de la 1.ª',
    () {
      final t = PresenceTracker();
      expect(t.add(_fix(_north(_a, -10), 0), [a, far]), isNull);
      final e = t.add(_fix(_north(_a, -8), 1), [a, far]);
      expect(e?.type, PresenceEventType.arrived);
      expect(e?.placeId, 'A');
      expect(e?.time, _t0);
      expect(t.insidePlaceId, 'A');
    },
  );

  test('pasar caminando (1 lectura) no es llegada', () {
    final t = PresenceTracker();
    expect(t.add(_fix(_a, 0), [a]), isNull);
    expect(t.add(_fix(_north(_a, 120), 1), [a]), isNull);
    expect(t.add(_fix(_north(_a, 250), 2), [a]), isNull);
    expect(t.insidePlaceId, isNull);
  });

  test('locales pegados: gana el más cercano y la cuenta se reinicia', () {
    final t = PresenceTracker();
    // Cerca de A, luego cerca de B: no confirma ninguno.
    expect(t.add(_fix(_north(_a, -5), 0), [a, b]), isNull);
    expect(t.add(_fix(_north(_a, 30), 1), [a, b]), isNull);
    final e = t.add(_fix(_north(_a, 28), 2), [a, b]);
    expect(e?.placeId, 'B');
    expect(e?.time, _t0.add(const Duration(minutes: 1)));
  });

  test('salida: 2 lecturas seguidas a más de 50 m; un salto no cuenta', () {
    final t = PresenceTracker()
      ..add(_fix(_a, 0), [a])
      ..add(_fix(_a, 1), [a]);
    expect(t.add(_fix(_north(_a, 80), 2), [a]), isNull); // salto
    expect(t.add(_fix(_north(_a, 40), 3), [a]), isNull); // 40 m: sigue dentro
    expect(t.add(_fix(_north(_a, 70), 4), [a]), isNull);
    final e = t.add(_fix(_north(_a, 90), 5), [a]);
    expect(e?.type, PresenceEventType.left);
    expect(e?.placeId, 'A');
    expect(e?.time, _t0.add(const Duration(minutes: 4)));
    expect(t.insidePlaceId, isNull);
  });

  test('lecturas con mucho error o falsas no cuentan', () {
    final t = PresenceTracker();
    expect(t.add(_fix(_a, 0), [a]), isNull);
    expect(t.add(_fix(_a, 1, acc: 60), [a]), isNull); // ignorada
    expect(t.add(_fix(_a, 2, mock: true), [a]), isNull); // ignorada
    expect(t.add(_fix(_a, 3), [a])?.type, PresenceEventType.arrived);
  });

  test('si el local ya no está en la lista, la salida usa su posición', () {
    final t = PresenceTracker()
      ..add(_fix(_a, 0), [a])
      ..add(_fix(_a, 1), [a]);
    expect(t.add(_fix(_north(_a, 100), 2), const []), isNull);
    expect(
      t.add(_fix(_north(_a, 100), 3), const [])?.type,
      PresenceEventType.left,
    );
  });

  test('el estado se guarda y se retoma (Android reinicia el servicio)', () {
    final t = PresenceTracker()
      ..add(_fix(_a, 0), [a])
      ..add(_fix(_a, 1), [a])
      ..add(_fix(_north(_a, 90), 2), [a]);
    final copy = PresenceTracker()..restore(t.toMap());
    expect(copy.insidePlaceId, 'A');
    final e = copy.add(_fix(_north(_a, 90), 3), [a]);
    expect(e?.type, PresenceEventType.left);
    expect(e?.time, _t0.add(const Duration(minutes: 2)));
  });

  test('estado dañado: empieza de cero', () {
    final t = PresenceTracker()..restore({'in': 'A', 'streak': 'x'});
    expect(t.insidePlaceId, isNull);
  });
}
