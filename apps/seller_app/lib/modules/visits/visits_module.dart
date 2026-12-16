import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../photos/photos_module.dart';

/// Contrato de visitas (Paso 7): entrar a un local, tomar fotos de antes y
/// después y terminar la visita (formulario).
///
/// Paso 8: el servicio de la jornada detecta la llegada y la salida por GPS
/// (ver `AutoVisitWatcher`): abre la visita solo, anota llegada y salida y
/// avisa si al salir quedan actividades o fotos pendientes.
abstract interface class VisitsService {
  /// Visita abierta (se retoma si se cerró la app), o null.
  Future<OpenVisit?> current();

  /// Abre una visita en [place]. Falla si ya hay otra abierta.
  /// Paso 8: [auto] = la abre la app al detectar la llegada; [arrivedAt] =
  /// hora de llegada del GPS (también es la hora de entrada).
  Future<OpenVisit> checkIn({
    required Place place,
    required String shiftId,
    required GeoFix? fix,
    bool auto = false,
    DateTime? arrivedAt,
  });

  /// Paso 8: anota en la visita abierta la llegada o la salida que detectó
  /// el GPS. [returned] = volvió al local después de salir.
  Future<void> markPresence({
    DateTime? arrivedAt,
    DateTime? leftAt,
    bool returned = false,
  });

  /// Paso 8: actividades que tocan en la visita abierta.
  Future<List<VisitTask>> tasks();

  /// Paso 8: ids de las actividades ya hechas en la visita abierta.
  Future<Set<String>> doneTasks();

  Future<void> setTaskDone(String taskId, bool done);

  /// Paso 8: lo que falta en la visita abierta (null si no hay visita).
  Future<VisitPending?> pending();

  /// Paso 9: pedido de la visita abierta (null si aún no tiene).
  Future<SalesOrder?> order();

  /// Paso 9: guarda (o corrige) el pedido de la visita abierta en el
  /// celular. Se envía al terminar la visita, junto con todo lo demás.
  /// Lanza [OrderInvalid] si alguna línea está mal.
  Future<SalesOrder> saveOrder(List<OrderLine> lines, {String? comment});

  /// Paso 9: quita el pedido de la visita abierta (aún no se envió).
  Future<void> removeOrder();

  /// Paso 9: ítems usados antes (código -> producto) para llenar solo el
  /// producto al escribir un código conocido.
  Future<Map<String, String>> knownItems();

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

/// Paso 9: el pedido tiene errores (texto listo para mostrar).
class OrderInvalid implements Exception {
  const OrderInvalid(this.errors);
  final List<String> errors;

  @override
  String toString() => errors.join('\n');
}
