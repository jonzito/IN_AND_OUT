import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

void main() {
  test('TrackPoint ida y vuelta por mapa', () {
    final p = TrackPoint(
      time: DateTime.utc(2026, 12, 14, 9),
      lat: -2.17,
      lng: -79.92,
      accuracyMeters: 8,
    );
    final back = TrackPoint.fromMap(p.toMap());
    expect(back.lat, p.lat);
    expect(back.accuracyMeters, 8);
    expect(back.time, p.time);
    expect(back.isUsableForRoute, isTrue);
  });

  test('pulso y puntos imprecisos o falsos no sirven para la ruta', () {
    expect(TrackPoint.pulse(DateTime.utc(2026)).isUsableForRoute, isFalse);
    final impreciso = TrackPoint(
      time: DateTime.utc(2026),
      lat: 0,
      lng: 0,
      accuracyMeters: 45,
    );
    expect(impreciso.isUsableForRoute, isFalse);
    final falso = TrackPoint(
      time: DateTime.utc(2026),
      lat: 0,
      lng: 0,
      accuracyMeters: 5,
      isMocked: true,
    );
    expect(falso.isUsableForRoute, isFalse);
  });

  test('pulso y sin señal guardan precisión y batería', () {
    final p = TrackPoint.pulse(
      DateTime.utc(2026),
      accuracyMeters: 6.04,
      battery: 77,
    );
    final back = TrackPoint.fromMap(p.toMap());
    expect(back.isPulse, isTrue);
    expect(back.accuracyMeters, 6.0);
    expect(back.battery, 77);
    final nf = TrackPoint.fromMap(TrackPoint.noFix(DateTime.utc(2026)).toMap());
    expect(nf.noFix, isTrue);
    expect(nf.isUsableForRoute, isFalse);
  });

  test('AppUser guarda el rol como texto', () {
    const u = AppUser(
      id: 'u1',
      name: 'Ana',
      email: 'a@x.com',
      role: UserRole.admin,
    );
    expect(u.toMap()['role'], 'admin');
    expect(AppUser.fromMap('u1', u.toMap()).isAdmin, isTrue);
  });

  test('rol desconocido falla', () {
    expect(() => UserRole.fromId('jefe'), throwsArgumentError);
  });

  test('ruta de foto en Storage', () {
    final path = StoragePaths.photo(
      sellerId: 's1',
      day: DateTime(2026, 1, 5),
      visitId: 'v9',
      kind: PhotoKind.before,
    );
    expect(path, 'photos/s1/2026-01-05/v9_before.jpg');
  });
}
