import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/photos/device_gallery.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('la galería entrega las rutas que copió Android', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('inout/gallery'),
          (call) async => ['/tmp/a', '/tmp/b'],
        );
    expect(await DeviceGallery().pick(), ['/tmp/a', '/tmp/b']);
  });

  test('lee, gira, reduce y borra la copia temporal', () async {
    final dir = await Directory.systemTemp.createTemp();
    addTearDown(() => dir.delete(recursive: true));
    final image = img.Image(width: 2000, height: 1000);
    img.fill(image, color: img.ColorRgb8(200, 30, 30));
    image.exif.imageIfd.orientation = 6; // tomada con el celular parado
    image.exif.exifIfd['DateTimeOriginal'] = '2026:12:15 10:31:07';
    final file = File('${dir.path}/foto');
    await file.writeAsBytes(img.encodeJpg(image));

    final photo = await DeviceGallery().load(file.path);
    expect(photo.exifAt, DateTime(2026, 12, 15, 10, 31, 7));
    expect((photo.width, photo.height), (640, AppConfig.photoMaxSide));
    expect(photo.jpeg.length, lessThanOrEqualTo(AppConfig.photoTargetBytes));
    final pixel = img.decodeJpg(photo.jpeg)!.getPixel(300, 600);
    expect(pixel.r, greaterThan(180));
    expect(pixel.g, lessThan(60));
    expect(await file.exists(), isFalse);
  });
}
