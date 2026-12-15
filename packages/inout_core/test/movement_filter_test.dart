import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

GpsFix fix(int minute, double lat, double lng, {double acc = 5}) => GpsFix(
  time: DateTime.utc(2026, 12, 15, 9, minute),
  lat: lat,
  lng: lng,
  accuracyMeters: acc,
);

void main() {
  test('la primera lectura siempre es punto', () {
    final f = MovementFilter();
    final p = f.classify(fix(0, -2.17, -79.92));
    expect(p.isPulse, isFalse);
    expect(p.accuracyMeters, 5);
  });

  test('si no se movió guarda pulso con su precisión', () {
    final f = MovementFilter()..classify(fix(0, -2.17, -79.92));
    // unos 5 metros: menos que el mínimo de 15 m
    final p = f.classify(fix(1, -2.17004, -79.92, acc: 6));
    expect(p.isPulse, isTrue);
    expect(p.lat, isNull);
    expect(p.accuracyMeters, 6);
  });

  test('si se movió más del umbral guarda punto', () {
    final f = MovementFilter()..classify(fix(0, -2.17, -79.92));
    // unos 55 metros
    final p = f.classify(fix(1, -2.1705, -79.92));
    expect(p.isPulse, isFalse);
    expect(p.lat, -2.1705);
  });

  test('el temblor del GPS impreciso no cuenta como movimiento', () {
    final f = MovementFilter()..classify(fix(0, -2.17, -79.92));
    // unos 22 metros pero con error de 40 m: sigue siendo pulso
    final p = f.classify(fix(1, -2.1702, -79.92, acc: 40));
    expect(p.isPulse, isTrue);
  });

  test('bestFix elige la lectura con menor error', () {
    final best = bestFix([
      fix(0, 1, 1, acc: 20),
      fix(0, 2, 2, acc: 4),
      fix(0, 3, 3, acc: 9),
    ]);
    expect(best!.lat, 2);
    expect(bestFix(const []), isNull);
  });
}
