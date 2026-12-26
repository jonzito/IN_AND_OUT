import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:inout_core/inout_core.dart';
import 'package:permission_handler/permission_handler.dart';

import 'photo_compressor.dart';
import 'photo_metadata.dart';
import 'photos_module.dart';

/// Galería real del celular.
///
/// No usa image_picker: el selector de fotos de Android entrega las fotos
/// SIN ubicación. `MainActivity` abre el selector de archivos del sistema
/// (ACTION_OPEN_DOCUMENT), que entrega el archivo original.
class DeviceGallery implements PhotoGallery {
  static const _channel = MethodChannel('inout/gallery');

  @override
  Future<List<String>> pick() async {
    try {
      // Permiso para leer la ubicación de las fotos. Si lo niega se sigue
      // igual: se usa la ruta del GPS.
      await Permission.accessMediaLocation.request();
    } catch (_) {}
    return await _channel.invokeListMethod<String>('pick') ?? const [];
  }

  @override
  Future<CapturedPhoto> load(String path) async {
    final file = File(path);
    try {
      final bytes = await file.readAsBytes();
      final meta = await Isolate.run(() => readPhotoMetadata(bytes));
      final c = await _compress(bytes);
      return CapturedPhoto(
        jpeg: c.jpeg,
        capturedAt: meta.takenAt ?? DateTime.now(),
        exifAt: meta.takenAt,
        exifFix: meta.fix,
        hash: meta.hash,
        width: c.width,
        height: c.height,
      );
    } finally {
      try {
        await file.delete();
      } catch (_) {}
    }
  }
}

/// Reduce la foto con el decodificador de Android: abre también HEIC y no
/// carga en memoria la foto completa (las de 50 MP no caben en un A17).
Future<CompressedPhoto> _compress(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodecWithSize(
    await ui.ImmutableBuffer.fromUint8List(bytes),
    getTargetSize: (w, h) {
      final scale = AppConfig.photoMaxSide / math.max(w, h);
      return scale >= 1
          ? const ui.TargetImageSize()
          : ui.TargetImageSize(
              width: math.max(1, (w * scale).round()),
              height: math.max(1, (h * scale).round()),
            );
    },
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final width = image.width, height = image.height;
      final rgba = (await image.toByteData())!.buffer.asUint8List();
      return await Isolate.run(
        () => encodeWithin(
          img.Image.fromBytes(
            width: width,
            height: height,
            bytes: rgba.buffer,
            numChannels: 4,
          ),
        ),
      );
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}
