import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/photos/photo_compressor.dart';

void main() {
  test('achica, comprime, lee la hora interna y la quita', () {
    // Foto "de cámara" grande y con ruido (difícil de comprimir).
    final rnd = Random(1);
    final big = img.Image(width: 3000, height: 2000);
    for (final p in big) {
      p
        ..r = rnd.nextInt(256)
        ..g = rnd.nextInt(256)
        ..b = rnd.nextInt(256);
    }
    big.exif.exifIfd['DateTimeOriginal'] = '2026:12:15 10:31:07';
    final original = Uint8List.fromList(img.encodeJpg(big, quality: 95));

    final c = compressPhotoSync(original);
    expect(c.width, AppConfig.photoMaxSide);
    expect(c.jpeg.length, lessThanOrEqualTo(AppConfig.photoMaxBytes));
    expect(c.exifAt, DateTime(2026, 12, 15, 10, 31, 7));
    final back = img.decodeJpg(c.jpeg)!;
    expect(back.exif.exifIfd['DateTimeOriginal'], isNull);
  });

  test('foto normal llega al tamaño objetivo', () {
    final smooth = img.Image(width: 2000, height: 1500);
    for (final p in smooth) {
      p
        ..r = p.x * 255 ~/ 2000
        ..g = p.y * 255 ~/ 1500
        ..b = 120;
    }
    final c = compressPhotoSync(
      Uint8List.fromList(img.encodeJpg(smooth, quality: 95)),
    );
    expect(c.jpeg.length, lessThanOrEqualTo(AppConfig.photoTargetBytes));
    expect(c.exifAt, isNull);
  });

  test('un archivo que no es foto da error claro', () {
    expect(
      () => compressPhotoSync(Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
  });
}
