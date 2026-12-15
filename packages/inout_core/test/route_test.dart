import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

final _t0 = DateTime.utc(2026, 12, 15, 8);

TrackPoint _p(int minute, double lat, double lng, {double acc = 5}) =>
    TrackPoint(
      time: _t0.add(Duration(minutes: minute)),
      lat: lat,
      lng: lng,
      accuracyMeters: acc,
    );

void main() {
  test(
    'ordena por hora y deja fuera pulsos, sin señal, falsos e imprecisos',
    () {
      final route = DayRoute.fromPoints([
        _p(2, -12.0010, -77.0),
        _p(0, -12.0000, -77.0),
        TrackPoint.pulse(
          _t0.add(const Duration(minutes: 1)),
          accuracyMeters: 4,
        ),
        TrackPoint.noFix(_t0.add(const Duration(minutes: 3))),
        TrackPoint(
          time: _t0.add(const Duration(minutes: 4)),
          lat: -12.5,
          lng: -77.5,
          accuracyMeters: 3,
          isMocked: true,
        ),
        _p(5, -12.0020, -77.0, acc: 80),
      ]);
      expect(route.points.length, 2);
      expect(route.first!.lat, -12.0000);
      expect(route.last!.lat, -12.0010);
      expect(route.duration, const Duration(minutes: 2));
      // 0.001° de latitud son unos 111 m.
      expect(route.distanceMeters, closeTo(111, 2));
    },
  );

  test('descarta saltos imposibles del GPS', () {
    final route = DayRoute.fromPoints([
      _p(0, -12.0000, -77.0),
      _p(1, -12.1000, -77.0), // 11 km en 1 minuto
      _p(2, -12.0010, -77.0),
    ]);
    expect(route.points.length, 2);
    expect(route.discarded, 1);
  });

  test('corta la ruta en tramos cuando hay un hueco largo sin datos', () {
    final route = DayRoute.fromPoints([
      _p(0, -12.0000, -77.0),
      _p(1, -12.0010, -77.0),
      _p(40, -12.0100, -77.0),
      _p(41, -12.0110, -77.0),
    ]);
    expect(route.segments.length, 2);
    expect(route.gaps.length, 1);
    // Solo suma dentro de los tramos: 2 x ~111 m.
    expect(route.distanceMeters, closeTo(222, 4));
  });

  test('sin puntos útiles la ruta queda vacía', () {
    final route = DayRoute.fromPoints([TrackPoint.noFix(_t0)]);
    expect(route.isEmpty, isTrue);
    expect(route.distanceMeters, 0);
    expect(route.first, isNull);
  });
}
