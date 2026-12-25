import 'dart:io';

import 'package:image_picker/image_picker.dart';

import 'photo_compressor.dart';
import 'photos_module.dart';

/// Cámara real del celular (paquete image_picker). La galería va
/// aparte, en `device_gallery.dart`.
class ImagePickerCapture implements PhotoCapture {
  ImagePickerCapture({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<CapturedPhoto?> take() async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      // La cámara entrega una foto ya reducida (más rápido y menos memoria);
      // la compresión final se hace en compressPhoto.
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 92,
    );
    if (file == null) return null;
    return _process(file, DateTime.now());
  }

  @override
  Future<CapturedPhoto?> recoverLost() async {
    final lost = await _picker.retrieveLostData();
    final file = lost.file;
    if (lost.isEmpty || file == null) return null;
    // La hora real de la toma es la del archivo, no la de ahora.
    final when = await File(file.path).lastModified();
    return _process(file, when);
  }

  Future<CapturedPhoto> _process(XFile file, DateTime capturedAt) async {
    final c = await compressPhoto(await file.readAsBytes());
    try {
      await File(file.path).delete(); // no dejar la foto grande en el celular
    } catch (_) {}
    return CapturedPhoto(
      jpeg: c.jpeg,
      capturedAt: capturedAt,
      exifAt: c.exifAt,
      width: c.width,
      height: c.height,
    );
  }
}
