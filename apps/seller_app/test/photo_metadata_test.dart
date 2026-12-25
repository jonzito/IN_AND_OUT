import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:seller_app/modules/photos/photo_metadata.dart';

void main() {
  Uint8List jpg(void Function(img.ExifData exif) edit) {
    final image = img.Image(width: 8, height: 8);
    edit(image.exif);
    return img.encodeJpg(image);
  }

  img.IfdValueRational dms(int d, int m, int s) => img.IfdValueRational.list([
    img.Rational(d, 1),
    img.Rational(m, 1),
    img.Rational(s, 1),
  ]);

  test('lee hora de toma y ubicación (sur y oeste en negativo)', () {
    final m = readPhotoMetadata(
      jpg((e) {
        e.exifIfd['DateTimeOriginal'] = '2026:12:15 10:31:07';
        e.gpsIfd[0x0001] = img.IfdValueAscii('S');
        e.gpsIfd[0x0002] = dms(2, 10, 15);
        e.gpsIfd[0x0003] = img.IfdValueAscii('W');
        e.gpsIfd[0x0004] = dms(79, 55, 20);
      }),
    );
    expect(m.takenAt, DateTime(2026, 12, 15, 10, 31, 7));
    expect(m.fix!.position.lat, closeTo(-2.170833, 1e-5));
    expect(m.fix!.position.lng, closeTo(-79.922222, 1e-5));
  });

  test('respeta la zona horaria si la trae', () {
    final m = readPhotoMetadata(
      jpg((e) {
        e.exifIfd['DateTimeOriginal'] = '2026:12:15 10:31:07';
        e.exifIfd[0x9011] = img.IfdValueAscii('-05:00');
      }),
    );
    expect(m.takenAt!.toUtc(), DateTime.utc(2026, 12, 15, 15, 31, 7));
  });

  test('la hora de edición no cuenta como hora de toma', () {
    final m = readPhotoMetadata(
      jpg((e) => e.imageIfd['DateTime'] = '2026:12:15 10:31:07'),
    );
    expect(m.takenAt, isNull);
  });

  test('ubicación en ceros (borrada por Android) = sin ubicación', () {
    final m = readPhotoMetadata(
      jpg((e) {
        e.gpsIfd[0x0002] = dms(0, 0, 0);
        e.gpsIfd[0x0004] = dms(0, 0, 0);
      }),
    );
    expect(m.fix, isNull);
  });

  test('encuentra el EXIF aunque el archivo no sea JPG (HEIC)', () {
    final file = jpg(
      (e) => e.exifIfd['DateTimeOriginal'] = '2026:12:15 10:31:07',
    );
    final heic = Uint8List.fromList([
      0, 0, 0, 24, ...'ftypheic'.codeUnits, //
      ...'infe Exif'.codeUnits, 0, 0, 1, 2, ...file.skip(2),
    ]);
    expect(readPhotoMetadata(heic).takenAt, DateTime(2026, 12, 15, 10, 31, 7));
  });

  test('sin datos internos o archivo raro: solo la huella', () {
    final a = readPhotoMetadata(Uint8List.fromList([1, 2, 3]));
    final b = readPhotoMetadata(jpg((_) {}));
    expect(a.takenAt, isNull);
    expect(b.fix, isNull);
    expect(a.hash, isNot(b.hash));
  });
}
