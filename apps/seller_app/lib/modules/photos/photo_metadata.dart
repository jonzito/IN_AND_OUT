import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:inout_core/inout_core.dart';

/// Lo que la cámara dejó escrito dentro de la foto original.
class PhotoMetadata {
  const PhotoMetadata({required this.hash, this.takenAt, this.fix});

  /// SHA-256 del archivo.
  final String hash;

  /// Hora de la toma, o null si el archivo no la trae.
  final DateTime? takenAt;

  /// Ubicación de la toma, o null si el archivo no la trae (cámara sin
  /// "etiquetas de ubicación" o Android la quitó).
  final GeoFix? fix;
}

/// Error que se supone cuando la foto trae ubicación pero no su precisión.
const _unknownAccuracyMeters = 30.0;

PhotoMetadata readPhotoMetadata(Uint8List file) {
  final hash = sha256.convert(file).toString();
  try {
    final exif = _findExif(file);
    if (exif == null) return PhotoMetadata(hash: hash);
    final takenAt = _takenAt(exif.exifIfd);
    return PhotoMetadata(
      hash: hash,
      takenAt: takenAt,
      fix: _fix(exif.gpsIfd, takenAt ?? DateTime.now()),
    );
  } catch (_) {
    return PhotoMetadata(hash: hash); // datos internos dañados = sin datos
  }
}

/// Busca el bloque EXIF ("Exif", dos ceros y la cabecera TIFF). Está igual
/// en JPG y en HEIC (fotos "de alta eficiencia" de Samsung), que el paquete
/// `image` no sabe abrir.
img.ExifData? _findExif(Uint8List b) {
  for (var i = 0; i + 14 < b.length; i++) {
    if (b[i] != 0x45 || b[i + 1] != 0x78 || b[i + 2] != 0x69) continue;
    if (b[i + 3] != 0x66 || b[i + 4] != 0 || b[i + 5] != 0) continue;
    final t = i + 6;
    final intel = b[t] == 0x49 && b[t + 1] == 0x49 && b[t + 2] == 0x2a;
    final motorola = b[t] == 0x4d && b[t + 1] == 0x4d && b[t + 3] == 0x2a;
    if (!intel && !motorola) continue;
    return img.ExifData.fromInputBuffer(
      img.InputBuffer(Uint8List.sublistView(b, t)),
    );
  }
  return null;
}

const _dateTimeOriginal = 0x9003;
const _offsetTimeOriginal = 0x9011;

/// Solo cuenta la hora de la TOMA. El campo general "DateTime" no sirve: los
/// editores lo cambian al guardar.
DateTime? _takenAt(img.IfdDirectory exif) {
  final m = RegExp(r'(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})')
      .firstMatch(exif[_dateTimeOriginal]?.toString() ?? '');
  if (m == null) return null;
  final p = [for (var i = 1; i <= 6; i++) int.parse(m.group(i)!)];
  if (p[0] < 2000) return null;
  final zone = RegExp(r'([+-])(\d{2}):(\d{2})')
      .firstMatch(exif[_offsetTimeOriginal]?.toString() ?? '');
  // Sin zona horaria: es la hora local del celular.
  if (zone == null) return DateTime(p[0], p[1], p[2], p[3], p[4], p[5]);
  final offset = Duration(
    hours: int.parse(zone.group(2)!),
    minutes: int.parse(zone.group(3)!),
  );
  final utc = DateTime.utc(p[0], p[1], p[2], p[3], p[4], p[5]);
  return (zone.group(1) == '-' ? utc.add(offset) : utc.subtract(offset))
      .toLocal();
}

GeoFix? _fix(img.IfdDirectory gps, DateTime time) {
  final lat = _degrees(gps[0x0002], gps[0x0001]);
  final lng = _degrees(gps[0x0004], gps[0x0003]);
  if (lat == null || lng == null || (lat == 0 && lng == 0)) return null;
  if (lat.abs() > 90 || lng.abs() > 180) return null;
  final error = gps[0x001f]?.toDouble();
  return GeoFix(
    position: LatLng(lat, lng),
    accuracyMeters: error != null && error.isFinite && error > 0
        ? error
        : _unknownAccuracyMeters,
    time: time,
  );
}

/// Grados, minutos y segundos a decimal (sur y oeste, negativo).
double? _degrees(img.IfdValue? value, img.IfdValue? ref) {
  if (value == null || value.length < 3) return null;
  final d =
      value.toDouble() + value.toDouble(1) / 60 + value.toDouble(2) / 3600;
  if (!d.isFinite) return null;
  final r = ref?.toString().toUpperCase() ?? '';
  return r.startsWith('S') || r.startsWith('W') ? -d : d;
}
