import 'dart:typed_data';

/// Contrato del módulo de fotos: tomar una foto con la cámara (nunca de la
/// galería, para que no suban fotos viejas) y entregarla ya comprimida.
abstract interface class PhotoCapture {
  /// Abre la cámara. Devuelve null si el vendedor la cerró sin tomar foto.
  Future<CapturedPhoto?> take();

  /// Android a veces cierra la app mientras la cámara está abierta (poca
  /// memoria). Al volver, esto recupera la foto que se había tomado.
  Future<CapturedPhoto?> recoverLost();
}

/// Foto lista para guardar.
class CapturedPhoto {
  const CapturedPhoto({
    required this.jpeg,
    required this.capturedAt,
    required this.width,
    required this.height,
    this.exifAt,
  });

  /// JPG comprimido (unos 150 KB), sin datos internos (EXIF).
  final Uint8List jpeg;

  /// Hora del celular cuando la cámara entregó la foto.
  final DateTime capturedAt;

  /// Hora que la cámara grabó dentro de la foto original (si la trae).
  final DateTime? exifAt;
  final int width;
  final int height;
}
