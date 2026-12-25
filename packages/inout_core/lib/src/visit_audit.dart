import 'collections.dart';
import 'config.dart';
import 'geo.dart';
import 'models/place.dart';
import 'models/visit.dart';
import 'models/visit_photo.dart';
import 'photo_window.dart';

/// Marcas de una foto. No bloquean nada: avisan al administrador.
enum PhotoFlag {
  outsideVisit('Foto fuera del horario de la visita'),
  farFromForm('La hora de la foto está lejos de la del formulario'),
  exifMismatch('La hora guardada dentro de la foto no coincide'),
  farFromPlace('Foto tomada lejos del local'),
  noLocation('Sin ubicación al tomar la foto'),
  mockLocation('Ubicación falsa al tomar la foto'),
  noTime('Foto de galería sin hora: revisar a mano');

  const PhotoFlag(this.label);

  /// Texto para el panel.
  final String label;
}

/// Marcas de la visita completa.
enum VisitFlag {
  checkInFar('Entró lejos del local'),
  checkInNoLocation('Entró sin ubicación'),
  mockLocation('Ubicación falsa al entrar'),
  tooShort('Visita muy corta'),
  photosTooClose('Fotos de antes y después tomadas casi a la vez'),
  missingPhotos('Faltan fotos de antes o de después'),
  photoFlags('Alguna foto quedó marcada'),
  notClosedBySeller('La visita no la cerró el vendedor'),
  finishedAway('Terminó la visita después de irse del local'),
  pendingTasks('Quedaron actividades sin hacer');

  const VisitFlag(this.label);
  final String label;
}

/// Resultado de revisar una visita.
class VisitAudit {
  const VisitAudit({required this.visitFlags, required this.photoFlags});

  final List<VisitFlag> visitFlags;

  /// Por id de foto.
  final Map<String, List<PhotoFlag>> photoFlags;

  bool get isClean =>
      visitFlags.isEmpty && photoFlags.values.every((f) => f.isEmpty);

  List<String> get visitFlagIds => [for (final f in visitFlags) f.name];

  List<String> photoFlagIds(String photoId) => [
    for (final f in photoFlags[photoId] ?? const <PhotoFlag>[]) f.name,
  ];
}

/// Revisa las horas y lugares de una visita CERRADA y sus fotos.
///
/// Reglas (los márgenes están en [AppConfig]):
/// - Toda foto debe caer dentro de la visita (entrada - margen hasta
///   formulario + margen).
/// - Fotos de "antes": cerca de la hora de entrada.
///   Fotos de "después": cerca de la hora del formulario.
/// - La hora interna de la foto (EXIF), si viene, debe coincidir con la hora
///   en que la app la recibió (si no, puede ser una foto vieja).
/// - La foto debe tomarse cerca del local.
/// - Antes y después no pueden tomarse todas seguidas, y la visita no puede
///   durar casi nada.
VisitAudit auditVisit(
  Visit visit,
  List<VisitPhoto> photos, {
  int pendingTasks = 0,
}) {
  assert(!visit.isOpen, 'Solo se revisan visitas cerradas');
  // Paso 8: solo pasó por ahí (la app abrió la visita sola y no hizo nada).
  if (visit.endReason == VisitEndReason.passedBy) {
    return const VisitAudit(visitFlags: [], photoFlags: {});
  }
  final formAt = visit.checkOutAt ?? DateTime.now();
  final photoFlags = <String, List<PhotoFlag>>{};

  for (final p in photos) {
    photoFlags[p.id] = auditPhoto(visit, p);
  }

  final visitFlags = <VisitFlag>[];
  final inFix = visit.checkInFix;
  if (inFix == null) {
    visitFlags.add(VisitFlag.checkInNoLocation);
  } else {
    if (inFix.isMocked) visitFlags.add(VisitFlag.mockLocation);
    if (!isCloseEnoughToEnter(inFix, visit.placePosition)) {
      visitFlags.add(VisitFlag.checkInFar);
    }
  }
  if (formAt.difference(visit.checkInAt) < AppConfig.minVisitDuration) {
    visitFlags.add(VisitFlag.tooShort);
  }
  final before = [
    for (final p in photos)
      if (p.kind == PhotoKind.before && !p.noTime) p.capturedAt,
  ]..sort();
  final after = [
    for (final p in photos)
      if (p.kind == PhotoKind.after && !p.noTime) p.capturedAt,
  ]..sort();
  int count(PhotoKind k) => photos.where((p) => p.kind == k).length;
  if (count(PhotoKind.before) < AppConfig.photosMinPerKind ||
      count(PhotoKind.after) < AppConfig.photosMinPerKind) {
    visitFlags.add(VisitFlag.missingPhotos);
  } else if (before.isNotEmpty &&
      after.isNotEmpty &&
      after.last.difference(before.first) < AppConfig.minBeforeAfterGap) {
    visitFlags.add(VisitFlag.photosTooClose);
  }
  if (photoFlags.values.any((f) => f.isNotEmpty)) {
    visitFlags.add(VisitFlag.photoFlags);
  }
  if (visit.endReason != null && visit.endReason != VisitEndReason.manual) {
    visitFlags.add(VisitFlag.notClosedBySeller);
  }
  // Paso 8: se fue del local (GPS) y llenó el formulario mucho después.
  // Con fotos de galería es lo normal (las sube al salir): no se marca.
  final left = visit.leftAt;
  if (left != null &&
      !photos.any((p) => p.fromGallery) &&
      formAt.difference(left) > AppConfig.photoFormMaxGap) {
    visitFlags.add(VisitFlag.finishedAway);
  }
  if (pendingTasks > 0) visitFlags.add(VisitFlag.pendingTasks);
  return VisitAudit(visitFlags: visitFlags, photoFlags: photoFlags);
}

/// Marcas de una foto de la visita CERRADA [visit].
///
/// Las de galería se comparan con la estadía en el local (entrada y salida),
/// no con la hora en que se llenó el formulario.
List<PhotoFlag> auditPhoto(Visit visit, VisitPhoto p) {
  final flags = <PhotoFlag>[];
  final formAt = visit.checkOutAt ?? DateTime.now();
  final tol = AppConfig.photoClockTolerance;
  final t = p.capturedAt;
  if (p.fromGallery) {
    if (p.noTime) {
      flags.add(PhotoFlag.noTime);
    } else if (!PhotoWindow.of(visit).contains(t)) {
      flags.add(PhotoFlag.outsideVisit);
    }
  } else {
    if (t.isBefore(visit.checkInAt.subtract(tol)) ||
        t.isAfter(formAt.add(tol))) {
      flags.add(PhotoFlag.outsideVisit);
    }
    final gap = p.kind == PhotoKind.before
        ? t.difference(visit.checkInAt)
        : formAt.difference(t);
    if (gap > AppConfig.photoFormMaxGap) flags.add(PhotoFlag.farFromForm);
    final exif = p.exifAt;
    if (exif != null && exif.difference(t).abs() > AppConfig.exifMaxGap) {
      flags.add(PhotoFlag.exifMismatch);
    }
  }
  final fix = p.fix;
  if (fix == null) {
    // Sin hora no hay con qué ubicarla, y ya queda marcada por eso. Con hora
    // basta que el GPS haya confirmado que estaba en el local.
    final located =
        p.fromGallery && (p.noTime || visit.gpsConfirmsPresenceAt(t));
    if (!located) flags.add(PhotoFlag.noLocation);
  } else {
    if (fix.isMocked) flags.add(PhotoFlag.mockLocation);
    final d = distanceMeters(fix.position, visit.placePosition);
    // Se descuenta el error del GPS (hasta 50 m) para no castigar
    // una mala señal dentro del local.
    final margin = fix.accuracyMeters.clamp(0, 50);
    if (d - margin > AppConfig.photoMaxDistanceMeters) {
      flags.add(PhotoFlag.farFromPlace);
    }
  }
  return flags;
}

/// Revisa la foto de la fachada tomada al registrar [place]: debe tomarse
/// poco antes de guardar el formulario, en el mismo sitio, y su hora interna
/// (EXIF) debe coincidir. Mismas marcas que las fotos de visita.
List<PhotoFlag> auditPlacePhoto({
  required Place place,
  required DateTime capturedAt,
  DateTime? exifAt,
  GeoFix? fix,
  bool retake = false,
}) {
  final flags = <PhotoFlag>[];
  final tol = AppConfig.photoClockTolerance;
  // Panel admin: una foto que se vuelve a tomar no se compara con la hora
  // del registro (puede ser días después); sí con la cámara y el lugar.
  if (!retake && capturedAt.isAfter(place.createdAt.add(tol))) {
    flags.add(PhotoFlag.outsideVisit);
  }
  if (!retake &&
      place.createdAt.difference(capturedAt) > AppConfig.placePhotoMaxGap) {
    flags.add(PhotoFlag.farFromForm);
  }
  if (exifAt != null &&
      exifAt.difference(capturedAt).abs() > AppConfig.exifMaxGap) {
    flags.add(PhotoFlag.exifMismatch);
  }
  if (fix == null) {
    flags.add(PhotoFlag.noLocation);
  } else {
    if (fix.isMocked) flags.add(PhotoFlag.mockLocation);
    final margin = fix.accuracyMeters.clamp(0, 50);
    if (distanceMeters(fix.position, place.position) - margin >
        AppConfig.photoMaxDistanceMeters) {
      flags.add(PhotoFlag.farFromPlace);
    }
  }
  return flags;
}

/// ¿Está lo bastante cerca para entrar al local? Radio de llegada más el
/// error del GPS (hasta [AppConfig.placeMaxAccuracyMeters]).
bool isCloseEnoughToEnter(GeoFix fix, LatLng place) {
  final margin = fix.accuracyMeters.clamp(0, AppConfig.placeMaxAccuracyMeters);
  return distanceMeters(fix.position, place) <=
      AppConfig.nearbyRadiusMeters + margin;
}

/// Diferencia entre la hora del celular al enviar y la del servidor al
/// recibir. Mayor que [AppConfig.maxClockSkew] = hora del celular cambiada.
/// La usa el panel con los campos `sentAt` y `receivedAt`.
bool hasClockSkew(DateTime deviceSentAt, DateTime serverReceivedAt) =>
    serverReceivedAt.difference(deviceSentAt).abs() > AppConfig.maxClockSkew;
