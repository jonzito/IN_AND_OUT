import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:inout_core/inout_core.dart';

/// Resultado de comprimir una foto.
class CompressedPhoto {
  const CompressedPhoto({
    required this.jpeg,
    required this.width,
    required this.height,
    this.exifAt,
  });

  final Uint8List jpeg;
  final int width;
  final int height;
  final DateTime? exifAt;
}

/// Comprime en segundo plano (otro hilo) para no congelar la pantalla.
Future<CompressedPhoto> compressPhoto(Uint8List original) =>
    Isolate.run(() => compressPhotoSync(original));

/// Gira la foto según la cámara, la achica a [maxSide] píxeles y baja la
/// calidad hasta llegar a [targetBytes]. Quita los datos internos (EXIF)
/// del resultado, pero antes lee de ahí la hora en que se tomó.
CompressedPhoto compressPhotoSync(
  Uint8List original, {
  int maxSide = AppConfig.photoMaxSide,
  int targetBytes = AppConfig.photoTargetBytes,
  int maxBytes = AppConfig.photoMaxBytes,
}) {
  final decoded = img.decodeImage(original);
  if (decoded == null) {
    throw const FormatException('El archivo no es una foto');
  }
  return encodeWithin(
    _fit(img.bakeOrientation(decoded), maxSide),
    exifAt: exifDateTime(decoded.exif),
    targetBytes: targetBytes,
    maxBytes: maxBytes,
  );
}

/// Guarda como JPG una imagen ya girada y reducida, bajando la calidad hasta
/// llegar a [targetBytes].
CompressedPhoto encodeWithin(
  img.Image image, {
  DateTime? exifAt,
  int targetBytes = AppConfig.photoTargetBytes,
  int maxBytes = AppConfig.photoMaxBytes,
}) {
  image.exif = img.ExifData();

  Uint8List out = img.encodeJpg(image, quality: 80);
  for (final q in const [70, 60, 50, 42, 35]) {
    if (out.length <= targetBytes) break;
    out = img.encodeJpg(image, quality: q);
  }
  // Fotos con mucho detalle: se achican más hasta entrar en el tope.
  var side = math.max(image.width, image.height);
  while (out.length > maxBytes && side > 480) {
    side = (side * 0.8).round();
    image = _fit(image, side);
    out = img.encodeJpg(image, quality: 50);
  }
  return CompressedPhoto(
    jpeg: out,
    width: image.width,
    height: image.height,
    exifAt: exifAt,
  );
}

img.Image _fit(img.Image image, int maxSide) {
  if (math.max(image.width, image.height) <= maxSide) return image;
  return image.width >= image.height
      ? img.copyResize(
          image,
          width: maxSide,
          interpolation: img.Interpolation.average,
        )
      : img.copyResize(
          image,
          height: maxSide,
          interpolation: img.Interpolation.average,
        );
}

/// Hora de la foto según la cámara ("AAAA:MM:DD HH:MM:SS", hora local).
DateTime? exifDateTime(img.ExifData exif) {
  final raw =
      exif.exifIfd['DateTimeOriginal']?.toString() ??
      exif.imageIfd['DateTime']?.toString();
  if (raw == null) return null;
  final m = RegExp(r'(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})')
      .firstMatch(raw);
  if (m == null) return null;
  final p = [for (var i = 1; i <= 6; i++) int.parse(m.group(i)!)];
  if (p[0] < 2000) return null;
  return DateTime(p[0], p[1], p[2], p[3], p[4], p[5]);
}
