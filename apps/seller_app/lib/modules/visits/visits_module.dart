import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../forms/forms_module.dart';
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

  /// Formularios que tocan en la visita abierta, con lo ya respondido.
  Future<List<VisitForm>> forms();

  /// Guarda en el celular lo respondido (aunque falten respuestas). Se envía
  /// al terminar la visita.
  Future<void> saveForm(CustomForm form, FormValues values, {String? comment});

  /// Guarda la imagen de una foto de formulario. Si es de galería, solo
  /// entra si se tomó durante la visita; si no entró, la foto es null.
  Future<(GalleryPhotoResult, FormPhoto?)> addFormPhoto(
    CapturedPhoto photo, {
    GeoFix? fix,
    bool fromGallery = false,
  });
  Future<void> removeFormPhoto(String id);
  Future<Uint8List?> readFormPhoto(String id);

  /// Guarda una foto en el celular (aún no se envía: se puede borrar).
  Future<StoredPhoto> addPhoto(
    PhotoKind kind,
    CapturedPhoto photo,
    GeoFix? fix,
  );

  /// Agrega una foto de galería a la visita abierta o, con [visitId], a una
  /// ya terminada (ver [recentVisits]). Solo entra si se tomó entre la
  /// entrada y la salida del local; si no trae hora entra marcada para que
  /// la revise el administrador.
  Future<GalleryPhotoResult> addGalleryPhoto(
    PhotoKind kind,
    CapturedPhoto photo, {
    String? visitId,
  });

  /// Visitas terminadas a las que aún se les pueden agregar fotos de
  /// galería, la más reciente primero.
  Future<List<RecentVisit>> recentVisits();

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

/// Qué pasó con una foto de galería.
enum GalleryPhotoResult {
  added,

  /// Entró, pero no trae hora: el administrador la revisa.
  addedWithoutTime,

  /// Tomada antes de entrar o después de salir del local: no entró.
  outsideVisit,

  /// La misma foto ya está en esta visita o en otra: no entró.
  duplicate,

  /// La visita ya tiene [AppConfig.photosMaxPerKind] fotos de ese tipo.
  full;

  bool get isAdded => this == added || this == addedWithoutTime;
}

/// Visita ya terminada que todavía acepta fotos de galería.
class RecentVisit {
  const RecentVisit({
    required this.visit,
    this.counts = const {},
    this.lateCounts = const {},
    this.lateFlagged = 0,
    this.hashes = const {},
  });

  final Visit visit;

  /// Fotos por tipo, incluidas las que se agregaron después.
  final Map<PhotoKind, int> counts;

  /// Solo las que se agregaron después de terminar.
  final Map<PhotoKind, int> lateCounts;

  /// Cuántas de las agregadas después quedaron marcadas.
  final int lateFlagged;

  /// Huellas de sus fotos de galería.
  final Set<String> hashes;

  int count(PhotoKind kind) => counts[kind] ?? 0;

  RecentVisit withLatePhoto(
    PhotoKind kind, {
    required bool flagged,
    String? hash,
  }) => RecentVisit(
    visit: visit,
    counts: {...counts, kind: count(kind) + 1},
    lateCounts: {...lateCounts, kind: (lateCounts[kind] ?? 0) + 1},
    lateFlagged: lateFlagged + (flagged ? 1 : 0),
    hashes: {...hashes, ?hash},
  );

  Map<String, Object?> toMap() => {
    'id': visit.id,
    'visit': visit.toLocalMap(),
    'counts': _byName(counts),
    'late': _byName(lateCounts),
    'lateFlagged': lateFlagged,
    'hashes': hashes.toList(),
  };

  factory RecentVisit.fromMap(Map<String, Object?> m) => RecentVisit(
    visit: Visit.fromLocalMap(
      m['id'] as String,
      (m['visit'] as Map).cast<String, Object?>(),
    ),
    counts: _byKind(m['counts'] as Map),
    lateCounts: _byKind(m['late'] as Map),
    lateFlagged: m['lateFlagged'] as int,
    hashes: {for (final h in m['hashes'] as List) h as String},
  );

  static Map<String, int> _byName(Map<PhotoKind, int> m) => {
    for (final e in m.entries) e.key.name: e.value,
  };

  static Map<PhotoKind, int> _byKind(Map<Object?, Object?> m) => {
    for (final k in PhotoKind.values)
      if (m[k.name] case final int n) k: n,
  };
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
