import 'geo.dart';

/// Geohash: convierte una posición en un código corto de letras. Puntos
/// cercanos comparten el comienzo del código. Sirve para pedir a Firestore
/// solo los locales de la zona (Firestore no sabe buscar por distancia).
///
/// Con 6 letras cada celda mide unos 1.2 km x 0.6 km.
abstract final class Geohash {
  static const _alphabet = '0123456789bcdefghjkmnpqrstuvwxyz';

  /// Precisión usada para los locales (campo `gh6`).
  static const placePrecision = 6;

  static String encode(LatLng p, {int precision = placePrecision}) {
    var latMin = -90.0, latMax = 90.0;
    var lngMin = -180.0, lngMax = 180.0;
    final out = StringBuffer();
    var bit = 0, ch = 0;
    var even = true; // los bits pares son longitud
    while (out.length < precision) {
      if (even) {
        final mid = (lngMin + lngMax) / 2;
        if (p.lng >= mid) {
          ch = (ch << 1) | 1;
          lngMin = mid;
        } else {
          ch <<= 1;
          lngMax = mid;
        }
      } else {
        final mid = (latMin + latMax) / 2;
        if (p.lat >= mid) {
          ch = (ch << 1) | 1;
          latMin = mid;
        } else {
          ch <<= 1;
          latMax = mid;
        }
      }
      even = !even;
      if (++bit == 5) {
        out.write(_alphabet[ch]);
        bit = 0;
        ch = 0;
      }
    }
    return out.toString();
  }

  /// Tamaño de la celda en grados (alto, ancho) para una precisión.
  static (double, double) cellSize(int precision) {
    final bits = precision * 5;
    final lngBits = (bits + 1) ~/ 2;
    final latBits = bits ~/ 2;
    return (180 / (1 << latBits), 360 / (1 << lngBits));
  }

  /// La celda de [p] y sus 8 vecinas (sin repetir). Así un local al borde
  /// de la celda también aparece.
  static List<String> cellAndNeighbors(
    LatLng p, {
    int precision = placePrecision,
  }) {
    final (dLat, dLng) = cellSize(precision);
    final cells = <String>{};
    for (final i in const [-1, 0, 1]) {
      for (final j in const [-1, 0, 1]) {
        final lat = (p.lat + i * dLat).clamp(-89.999999, 89.999999);
        var lng = p.lng + j * dLng;
        if (lng >= 180) lng -= 360;
        if (lng < -180) lng += 360;
        cells.add(encode(LatLng(lat, lng), precision: precision));
      }
    }
    return cells.toList();
  }
}
