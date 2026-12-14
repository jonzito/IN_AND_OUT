import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('distancia de un punto a sí mismo es 0', () {
    const p = LatLng(-2.170998, -79.922359);
    expect(distanceMeters(p, p), 0);
  });

  test('0.0001 grados de latitud son unos 11 metros', () {
    const a = LatLng(-0.180653, -78.467834);
    const b = LatLng(-0.180553, -78.467834);
    expect(distanceMeters(a, b), closeTo(11.1, 0.2));
  });

  test('nearby filtra por radio y ordena por distancia', () {
    const here = LatLng(0, 0);
    final places = {
      'lejos': const LatLng(0.001, 0), // ~111 m
      'medio': const LatLng(0.0002, 0), // ~22 m
      'cerca': const LatLng(0.00005, 0), // ~5.5 m
    };
    final result = nearby(
      here,
      places.keys,
      (k) => places[k]!,
      radiusMeters: 30,
    );
    expect(result.map((n) => n.item), ['cerca', 'medio']);
  });
}
