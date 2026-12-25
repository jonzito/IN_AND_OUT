import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

const _shop = LatLng(-2.170998, -79.922359);
final _t0 = DateTime(2026, 12, 15, 10);
DateTime _min(int m) => _t0.add(Duration(minutes: m));
LatLng _north(double meters) => LatLng(_shop.lat + meters / 111320, _shop.lng);

Visit _visit({DateTime? arrivedAt, DateTime? leftAt, int end = 60}) => Visit(
  id: 'v1_1',
  sellerId: 'v1',
  shiftId: 's1',
  placeId: 'p1',
  placeName: 'Tienda',
  placePosition: _shop,
  checkInAt: _t0,
  checkInFix: GeoFix(position: _shop, accuracyMeters: 5, time: _t0),
  arrivedAt: arrivedAt,
  leftAt: leftAt,
  checkOutAt: _min(end),
  endReason: VisitEndReason.manual,
);

VisitPhoto _photo(
  PhotoKind kind,
  DateTime at, {
  double? meters = 5,
  bool noTime = false,
}) => VisitPhoto(
  id: kind.name,
  visitId: 'v1_1',
  sellerId: 'v1',
  placeId: 'p1',
  kind: kind,
  capturedAt: at,
  fromGallery: true,
  noTime: noTime,
  addedAt: _min(55),
  hash: 'h',
  fix: meters == null
      ? null
      : GeoFix(position: _north(meters), accuracyMeters: 5, time: at),
);

TrackPoint _point(int minute, double meters, {double acc = 8}) => TrackPoint(
  time: _min(minute),
  lat: _north(meters).lat,
  lng: _shop.lng,
  accuracyMeters: acc,
);

void main() {
  group('PhotoWindow', () {
    test('de la llegada por GPS a la salida por GPS, con margen', () {
      final w = PhotoWindow.of(_visit(arrivedAt: _min(-5), leftAt: _min(30)));
      expect(w.contains(_min(-6)), isTrue);
      expect(w.contains(_min(-8)), isFalse);
      expect(w.contains(_min(31)), isTrue);
      expect(w.contains(_min(40)), isFalse);
    });

    test('sin salida por GPS vale la hora en que terminó', () {
      final w = PhotoWindow.of(_visit());
      expect((w.from, w.to), (_t0, _min(60)));
    });
  });

  group('auditVisit con galería', () {
    test('subidas al salir: visita limpia', () {
      final audit = auditVisit(_visit(leftAt: _min(30)), [
        _photo(PhotoKind.before, _min(20)),
        _photo(PhotoKind.after, _min(29)),
      ]);
      expect(audit.isClean, isTrue, reason: '${audit.visitFlags}');
    });

    test('sin hora: se marca y no cuenta como "casi a la vez"', () {
      final audit = auditVisit(_visit(), [
        _photo(PhotoKind.before, _min(55), noTime: true, meters: null),
        _photo(PhotoKind.after, _min(55), noTime: true, meters: null),
      ]);
      expect(audit.photoFlags['before'], [PhotoFlag.noTime]);
      expect(audit.visitFlags, [VisitFlag.photoFlags]);
    });

    test('lejos del local, fuera de hora y sin ubicación', () {
      final v = _visit(leftAt: _min(30));
      expect(auditPhoto(v, _photo(PhotoKind.after, _min(10), meters: 400)), [
        PhotoFlag.farFromPlace,
      ]);
      expect(auditPhoto(v, _photo(PhotoKind.after, _min(40))), [
        PhotoFlag.outsideVisit,
      ]);
      expect(auditPhoto(v, _photo(PhotoKind.after, _min(10), meters: null)), [
        PhotoFlag.noLocation,
      ]);
      // El GPS confirmó que estaba dentro a esa hora: basta.
      expect(
        auditPhoto(
          _visit(arrivedAt: _t0, leftAt: _min(30)),
          _photo(PhotoKind.after, _min(10), meters: null),
        ),
        isEmpty,
      );
    });
  });

  test('VisitPhoto de galería se guarda y se lee igual', () {
    final p = _photo(PhotoKind.after, _min(10), noTime: true);
    final back = VisitPhoto.fromMap(p.id, p.toMap());
    expect(back.toMap(), p.toMap());
    expect(back.fromGallery && back.noTime, isTrue);
    expect(back.addedAt!.isAtSameMomentAs(_min(55)), isTrue);
  });

  group('positionAt', () {
    test('quieto entre dos puntos cercanos aunque pase mucho rato', () {
      final fix = positionAt([_point(0, 0), _point(50, 20)], _min(25));
      expect(fix!.position.lat, _shop.lat);
    });

    test('en movimiento usa el más cercano en hora', () {
      final points = [_point(0, 0), _point(5, 900)];
      expect(positionAt(points, _min(4))!.position.lat, _north(900).lat);
      expect(positionAt(points, _min(1))!.position.lat, _shop.lat);
    });

    test('muy lejos en hora, impreciso o sin ruta: no se sabe', () {
      expect(positionAt([_point(0, 0)], _min(30)), isNull);
      expect(positionAt([_point(0, 0, acc: 200)], _min(1)), isNull);
      expect(positionAt(const [], _t0), isNull);
    });
  });
}
