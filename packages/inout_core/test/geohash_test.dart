import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('codifica igual que la referencia conocida', () {
    // Ejemplo clásico de geohash: 57.64911, 10.40744 -> u4pruydqqvj
    expect(
      Geohash.encode(const LatLng(57.64911, 10.40744), precision: 11),
      'u4pruydqqvj',
    );
  });

  test('puntos a pocos metros comparten la celda de 6 letras', () {
    const a = LatLng(-2.170998, -79.922359);
    const b = LatLng(-2.171050, -79.922300);
    expect(Geohash.encode(a), Geohash.encode(b));
    expect(Geohash.encode(a), hasLength(6));
  });

  test('las vecinas cubren un local al otro lado del borde', () {
    const here = LatLng(-2.170998, -79.922359);
    final (dLat, _) = Geohash.cellSize(6);
    final across = LatLng(here.lat + dLat * 0.9, here.lng);
    final cells = Geohash.cellAndNeighbors(here);
    expect(cells, hasLength(9));
    expect(cells, contains(Geohash.encode(across)));
  });
}
