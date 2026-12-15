import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

/// Contrato de los locales en el panel.
abstract interface class PlacesAdminRepository {
  /// Todos los locales no eliminados, del más nuevo al más viejo. Se
  /// actualiza solo cuando un vendedor registra uno nuevo.
  Stream<List<Place>> watchPlaces();

  /// Foto de la fachada (null si no hay).
  Future<FacadePhoto?> facadePhoto(String placeId);

  /// Borra la foto de la fachada y marca el local para que el vendedor la
  /// vuelva a tomar (le sale "Falta la foto de la fachada").
  Future<void> removePhoto(Place place, {required String adminId});

  /// Elimina el local: deja de verse en la app y en el panel, se borra su
  /// foto y sus actividades. Las visitas que ya se hicieron se conservan.
  Future<void> deletePlace(Place place, {required String adminId});
}

/// Foto de fachada con sus datos de revisión.
class FacadePhoto {
  const FacadePhoto({
    required this.jpeg,
    this.capturedAt,
    this.sellerId,
    this.flags = const [],
    this.retake = false,
  });

  final Uint8List jpeg;
  final DateTime? capturedAt;
  final String? sellerId;

  /// Marcas de revisión (foto lejos del local, hora rara, etc.).
  final List<String> flags;

  /// Se volvió a tomar después de que el administrador la borró.
  final bool retake;
}

/// Texto en español de cada marca de revisión de una foto.
String flagLabel(String flag) => switch (flag) {
  'outsideVisit' => 'hora fuera del registro',
  'farFromForm' => 'tomada mucho antes del registro',
  'exifMismatch' => 'hora de la cámara distinta',
  'noLocation' => 'sin ubicación',
  'mockLocation' => 'ubicación falsa',
  'farFromPlace' => 'lejos del local',
  _ => flag,
};
