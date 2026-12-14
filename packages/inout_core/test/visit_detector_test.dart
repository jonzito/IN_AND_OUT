import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

/// Punto a [meters] metros al norte del local (aprox.).
LatLng north(LatLng base, double meters) =>
    LatLng(base.lat + meters / 111195, base.lng);

void main() {
  const local = LatLng(-2.17, -79.92);
  DateTime t(int min) => DateTime.utc(2026, 12, 14, 10, min);

  test('llegada necesita 2 lecturas seguidas dentro de 30 m', () {
    final d = VisitDetector(place: local);
    expect(d.add(north(local, 10), t(0)), isNull);
    final e = d.add(north(local, 12), t(1));
    expect(e?.type, VisitEventType.arrived);
    expect(e?.time, t(0));
    expect(d.isInside, isTrue);
  });

  test('un salto suelto del GPS no marca salida', () {
    final d = VisitDetector(place: local)
      ..add(north(local, 5), t(0))
      ..add(north(local, 5), t(1));
    expect(d.add(north(local, 80), t(2)), isNull); // salto
    expect(d.add(north(local, 5), t(3)), isNull); // vuelve
    expect(d.isInside, isTrue);
  });

  test('entre 30 y 50 m sigue dentro (no hay salida)', () {
    final d = VisitDetector(place: local)
      ..add(north(local, 5), t(0))
      ..add(north(local, 5), t(1));
    expect(d.add(north(local, 40), t(2)), isNull);
    expect(d.add(north(local, 45), t(3)), isNull);
    expect(d.isInside, isTrue);
  });

  test('salida con 2 lecturas seguidas a más de 50 m', () {
    final d = VisitDetector(place: local)
      ..add(north(local, 5), t(0))
      ..add(north(local, 5), t(1));
    expect(d.add(north(local, 60), t(20)), isNull);
    final e = d.add(north(local, 90), t(21));
    expect(e?.type, VisitEventType.left);
    expect(e?.time, t(20));
    expect(d.isInside, isFalse);
  });
}
