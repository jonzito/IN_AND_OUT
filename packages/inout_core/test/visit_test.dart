import 'package:inout_core/inout_core.dart';
import 'package:test/test.dart';

const _shop = LatLng(-2.170998, -79.922359);
final _t0 = DateTime(2026, 12, 15, 10);

GeoFix _at(LatLng p, {double acc = 5, bool mock = false}) =>
    GeoFix(position: p, accuracyMeters: acc, time: _t0, isMocked: mock);

/// Punto a [meters] al norte del local.
LatLng _north(double meters) => LatLng(_shop.lat + meters / 111195, _shop.lng);

Place _place() => Place.create(
  sellerId: 'v1',
  name: '  Tienda   Don Pepe ',
  ruc: '0912345678-001',
  fix: _at(_shop),
  now: _t0,
);

Visit _visit({GeoFix? fix, Duration length = const Duration(minutes: 20)}) =>
    Visit.checkIn(
      sellerId: 'v1',
      shiftId: 's1',
      place: _place(),
      fix: fix ?? _at(_north(5)),
      now: _t0,
    ).close(now: _t0.add(length), reason: VisitEndReason.manual);

VisitPhoto _photo(
  PhotoKind kind,
  Duration at, {
  int n = 1,
  GeoFix? fix,
  Duration? exifShift,
}) {
  final t = _t0.add(at);
  return VisitPhoto(
    id: 'p_${kind.name}_$n',
    visitId: 'v',
    sellerId: 'v1',
    placeId: 'pl',
    kind: kind,
    capturedAt: t,
    exifAt: exifShift == null ? null : t.add(exifShift),
    fix: fix ?? _at(_north(10)),
  );
}

void main() {
  group('Place', () {
    test('limpia nombre y RUC y calcula la celda', () {
      final p = _place();
      expect(p.name, 'Tienda Don Pepe');
      expect(p.ruc, '0912345678001');
      expect(p.toMap()['gh6'], Geohash.encode(_shop));
      expect(p.id, 'v1_${_t0.millisecondsSinceEpoch}');
      final back = Place.fromMap(p.id, p.toMap());
      expect(back.name, p.name);
      expect(back.accuracyMeters, 5);
    });

    test('foto de fachada y eliminado (panel)', () {
      final p = _place();
      expect(p.toMap()['hasPhoto'], isTrue);
      expect(p.toMap().containsKey('deleted'), isFalse);
      // Locales viejos sin el campo: se asume que tienen foto.
      final old = {...p.toMap()}..remove('hasPhoto');
      expect(Place.fromMap(p.id, old).hasPhoto, isTrue);
      final removed = Place.fromMap(p.id, {
        ...p.toMap(),
        ...Place.photoRemovedUpdate(adminId: 'a', at: _t0),
      });
      expect(removed.hasPhoto, isFalse);
      final retaken = removed.withNewPhoto(_t0);
      expect(retaken.hasPhoto, isTrue);
      expect(retaken.photoAt, _t0.toUtc().toIso8601String());
      expect(Place.photoRetakenUpdate(_t0)['photoAt'], retaken.photoAt);
      final gone = Place.fromMap(p.id, {
        ...p.toMap(),
        ...Place.deletedUpdate(adminId: 'a', at: _t0),
      });
      expect(gone.deleted, isTrue);
    });

    test('valida el formulario', () {
      expect(Place.validateName(' a '), isNotNull);
      expect(Place.validateName('Tienda'), isNull);
      expect(Place.validateRuc('123'), isNotNull);
      expect(Place.validateRuc('0912345678 001'), isNull);
    });

    test('busca por nombre o RUC', () {
      final p = _place();
      expect(p.matches('don pe'), isTrue);
      expect(p.matches('0912345'), isTrue);
      expect(p.matches('farmacia'), isFalse);
    });
  });

  group('Visit', () {
    test('se guarda y se retoma igual en el celular', () {
      final open = Visit.checkIn(
        sellerId: 'v1',
        shiftId: 's1',
        place: _place(),
        fix: _at(_north(5)),
        now: _t0,
      );
      final back = Visit.fromLocalMap(open.id, open.toLocalMap());
      expect(back.isOpen, isTrue);
      expect(back.checkInDistance, closeTo(5, 0.5));
      expect(open.toCheckInMap()['status'], 'open');
    });

    test('al cerrar solo envía campos de cierre', () {
      final v = _visit();
      final m = v.toCheckOutMap(photoCounts: {'before': 1}, flags: []);
      expect(m.keys, isNot(contains('checkInAt')));
      expect(m['status'], 'closed');
      expect(m['endReason'], 'manual');
    });
  });

  group('auditVisit', () {
    test('Paso 8: llenó el formulario mucho después de irse', () {
      final v = Visit.checkIn(
        sellerId: 'v1',
        shiftId: 's1',
        place: _place(),
        fix: _at(_north(5)),
        now: _t0,
      ).withPresence(leftAt: _t0.add(const Duration(minutes: 10)));
      final closed = v.close(
        now: _t0.add(const Duration(minutes: 40)),
        reason: VisitEndReason.manual,
      );
      final audit = auditVisit(closed, [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
        _photo(PhotoKind.after, const Duration(minutes: 39)),
      ], pendingTasks: 1);
      expect(audit.visitFlags, contains(VisitFlag.finishedAway));
      expect(audit.visitFlags, contains(VisitFlag.pendingTasks));
      expect(
        closed.toCheckOutMap(photoCounts: {}, flags: [])['leftAt'],
        isNotNull,
      );
    });

    test('Paso 8: solo pasaba por ahí: sin marcas', () {
      final v =
          Visit.checkIn(
            sellerId: 'v1',
            shiftId: 's1',
            place: _place(),
            fix: _at(_north(5)),
            now: _t0,
            auto: true,
            arrivedAt: _t0,
          ).close(
            now: _t0.add(const Duration(minutes: 3)),
            reason: VisitEndReason.passedBy,
          );
      expect(auditVisit(v, const []).isClean, isTrue);
      expect(v.toCheckInMap()['auto'], isTrue);
      final back = Visit.fromLocalMap(v.id, v.toLocalMap());
      expect(back.auto, isTrue);
      expect(back.arrivedAt, isNotNull);
    });

    test('visita normal no queda marcada', () {
      final audit = auditVisit(_visit(), [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
        _photo(PhotoKind.after, const Duration(minutes: 18)),
      ]);
      expect(audit.isClean, isTrue, reason: '${audit.visitFlags}');
    });

    test('foto de después muy anterior al formulario', () {
      final v = _visit(length: const Duration(minutes: 40));
      final audit = auditVisit(v, [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
        _photo(PhotoKind.after, const Duration(minutes: 5)),
      ]);
      expect(audit.photoFlags['p_after_1'], [PhotoFlag.farFromForm]);
      expect(audit.visitFlags, contains(VisitFlag.photoFlags));
    });

    test('foto de antes tomada mucho después de entrar', () {
      final audit = auditVisit(_visit(length: const Duration(minutes: 40)), [
        _photo(PhotoKind.before, const Duration(minutes: 30)),
        _photo(PhotoKind.after, const Duration(minutes: 39)),
      ]);
      expect(audit.photoFlags['p_before_1'], [PhotoFlag.farFromForm]);
    });

    test('hora interna de la foto distinta (foto vieja)', () {
      final audit = auditVisit(_visit(), [
        _photo(
          PhotoKind.before,
          const Duration(minutes: 1),
          exifShift: const Duration(hours: -3),
        ),
        _photo(PhotoKind.after, const Duration(minutes: 18)),
      ]);
      expect(audit.photoFlags['p_before_1'], [PhotoFlag.exifMismatch]);
    });

    test('foto lejos del local y entrada lejos', () {
      final audit = auditVisit(_visit(fix: _at(_north(200))), [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
        _photo(
          PhotoKind.after,
          const Duration(minutes: 18),
          fix: _at(_north(400)),
        ),
      ]);
      expect(audit.photoFlags['p_after_1'], [PhotoFlag.farFromPlace]);
      expect(audit.visitFlags, contains(VisitFlag.checkInFar));
    });

    test('mala señal no castiga: se descuenta el error del GPS', () {
      final audit = auditVisit(_visit(fix: _at(_north(50), acc: 25)), [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
        _photo(
          PhotoKind.after,
          const Duration(minutes: 18),
          fix: _at(_north(130), acc: 40),
        ),
      ]);
      expect(audit.isClean, isTrue, reason: '${audit.visitFlags}');
    });

    test('fotos seguidas y visita relámpago', () {
      final audit = auditVisit(_visit(length: const Duration(seconds: 50)), [
        _photo(PhotoKind.before, const Duration(seconds: 10)),
        _photo(PhotoKind.after, const Duration(seconds: 30)),
      ]);
      expect(
        audit.visitFlags,
        containsAll([VisitFlag.tooShort, VisitFlag.photosTooClose]),
      );
    });

    test('sin fotos de después y cerrada al terminar la jornada', () {
      final v =
          Visit.checkIn(
            sellerId: 'v1',
            shiftId: 's1',
            place: _place(),
            fix: _at(_north(5), mock: true),
            now: _t0,
          ).close(
            now: _t0.add(const Duration(minutes: 30)),
            reason: VisitEndReason.shiftEnded,
          );
      final audit = auditVisit(v, [
        _photo(PhotoKind.before, const Duration(minutes: 1)),
      ]);
      expect(
        audit.visitFlags,
        containsAll([
          VisitFlag.missingPhotos,
          VisitFlag.notClosedBySeller,
          VisitFlag.mockLocation,
        ]),
      );
    });

    test('foto fuera del horario de la visita', () {
      final audit = auditVisit(_visit(), [
        _photo(PhotoKind.before, const Duration(minutes: -10)),
        _photo(PhotoKind.after, const Duration(minutes: 18)),
      ]);
      expect(audit.photoFlags['p_before_1'], [PhotoFlag.outsideVisit]);
    });

    test('hora del celular cambiada', () {
      expect(hasClockSkew(_t0, _t0.add(const Duration(minutes: 1))), isFalse);
      expect(hasClockSkew(_t0, _t0.add(const Duration(hours: 1))), isTrue);
    });
  });

  group('auditPlacePhoto', () {
    test('foto de fachada recién tomada en el sitio: sin marcas', () {
      final p = _place();
      expect(
        auditPlacePhoto(
          place: p,
          capturedAt: _t0.subtract(const Duration(minutes: 1)),
          fix: _at(_north(8)),
        ),
        isEmpty,
      );
    });

    test('foto vieja y lejos del local', () {
      final p = _place();
      expect(
        auditPlacePhoto(
          place: p,
          capturedAt: _t0.subtract(const Duration(minutes: 30)),
          exifAt: _t0.subtract(const Duration(days: 2)),
          fix: _at(_north(500)),
        ),
        [PhotoFlag.farFromForm, PhotoFlag.exifMismatch, PhotoFlag.farFromPlace],
      );
    });

    test('foto vuelta a tomar días después: solo se revisa el lugar', () {
      final p = _place();
      final later = _t0.add(const Duration(days: 3));
      expect(
        auditPlacePhoto(
          place: p,
          capturedAt: later,
          fix: _at(_north(8)),
          retake: true,
        ),
        isEmpty,
      );
      expect(
        auditPlacePhoto(
          place: p,
          capturedAt: later,
          fix: _at(_north(500)),
          retake: true,
        ),
        [PhotoFlag.farFromPlace],
      );
    });
  });
}
