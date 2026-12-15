import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../photos/photos_module.dart';

/// Contrato de visitas (Paso 7): entrar a un local, tomar fotos de antes y
/// después y terminar la visita (formulario). La detección automática de
/// llegada y salida por GPS (VisitDetector) se conecta en el Paso 8.
abstract interface class VisitsService {
  /// Visita abierta (se retoma si se cerró la app), o null.
  Future<OpenVisit?> current();

  /// Abre una visita en [place]. Falla si ya hay otra abierta.
  Future<OpenVisit> checkIn({
    required Place place,
    required String shiftId,
    required GeoFix? fix,
  });

  /// Guarda una foto en el celular (aún no se envía: se puede borrar).
  Future<StoredPhoto> addPhoto(
    PhotoKind kind,
    CapturedPhoto photo,
    GeoFix? fix,
  );

  Future<void> removePhoto(StoredPhoto photo);

  /// Lee la imagen guardada (para mostrarla).
  Future<Uint8List?> readPhoto(StoredPhoto photo);

  /// Antes de abrir la cámara se anota qué foto se está tomando, por si
  /// Android cierra la app (ver [PhotoCapture.recoverLost]).
  Future<void> setPendingKind(PhotoKind? kind);
  Future<PhotoKind?> pendingKind();

  /// Termina la visita: revisa horas y lugares y deja la visita y sus fotos
  /// en la cola de envío. Devuelve la revisión (para el panel).
  Future<VisitAudit> finish({
    String? comment,
    VisitEndReason reason = VisitEndReason.manual,
  });

  /// Cierra la visita abierta si su jornada ya no está activa
  /// ([activeShiftId] null = no hay jornada).
  Future<void> closeIfShiftChanged(String? activeShiftId);
}

/// Visita abierta con sus fotos guardadas en el celular.
class OpenVisit {
  const OpenVisit(this.visit, this.photos);
  final Visit visit;
  final List<StoredPhoto> photos;

  List<StoredPhoto> of(PhotoKind kind) => [
    for (final p in photos)
      if (p.meta.kind == kind) p,
  ];
}

/// Foto guardada en el celular mientras la visita está abierta.
class StoredPhoto {
  const StoredPhoto({required this.localId, required this.meta});

  final String localId;
  final VisitPhoto meta;
}
