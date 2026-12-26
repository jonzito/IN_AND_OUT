import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

/// Contrato de la cámara: tomar una foto y entregarla ya comprimida. Para
/// elegir fotos ya tomadas ver [PhotoGallery].
abstract interface class PhotoCapture {
  /// Abre la cámara. Devuelve null si el vendedor la cerró sin tomar foto.
  Future<CapturedPhoto?> take();

  /// Android a veces cierra la app mientras la cámara está abierta (poca
  /// memoria). Al volver, esto recupera la foto que se había tomado.
  Future<CapturedPhoto?> recoverLost();
}

/// Fotos que el vendedor ya tomó con la cámara del celular. Quien las recibe
/// debe comparar su hora con la visita (ver `PhotoWindow` en inout_core).
abstract interface class PhotoGallery {
  /// Abre el selector del celular (varias a la vez). Devuelve copias
  /// temporales de las fotos elegidas; vacío si el vendedor no eligió.
  Future<List<String>> pick();

  /// Lee hora, ubicación y huella de una foto elegida, la comprime y borra
  /// la copia temporal. En la foto devuelta, `capturedAt` es la hora interna
  /// o, si no trae (`exifAt` null), la hora actual.
  Future<CapturedPhoto> load(String path);
}

/// Foto lista para guardar.
class CapturedPhoto {
  const CapturedPhoto({
    required this.jpeg,
    required this.capturedAt,
    required this.width,
    required this.height,
    this.exifAt,
    this.exifFix,
    this.hash,
  });

  /// JPG comprimido (unos 150 KB), sin datos internos (EXIF).
  final Uint8List jpeg;

  /// Hora del celular cuando la cámara entregó la foto.
  final DateTime capturedAt;

  /// Hora que la cámara grabó dentro de la foto original (si la trae).
  final DateTime? exifAt;

  /// Ubicación guardada dentro de la foto (solo galería, si la trae).
  final GeoFix? exifFix;

  /// Huella del archivo original (solo galería).
  final String? hash;
  final int width;
  final int height;
}
