import 'dart:convert';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../photos/photos_module.dart';
import '../sync/sync_module.dart';
import 'visit_local_store.dart';
import 'visits_module.dart';

/// Visitas reales: guarda todo en el celular mientras la visita está abierta
/// y, al terminar, deja la visita y cada foto en la cola única de envío.
class QueueVisitsService implements VisitsService {
  QueueVisitsService({
    required this.sellerId,
    required this.store,
    required this.queue,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final String sellerId;
  final VisitLocalStore store;
  final DocQueue queue;
  final DateTime Function() _now;

  static const _pendingKindKey = 'pendingKind';
  int _seq = 0;

  @override
  Future<OpenVisit?> current() async {
    final v = await store.openVisit();
    if (v == null) return null;
    return OpenVisit(v, await store.photos(v.id));
  }

  @override
  Future<OpenVisit> checkIn({
    required Place place,
    required String shiftId,
    required GeoFix? fix,
  }) async {
    final open = await store.openVisit();
    if (open != null) {
      throw StateError('Primero termina la visita en ${open.placeName}');
    }
    final visit = Visit.checkIn(
      sellerId: sellerId,
      shiftId: shiftId,
      place: place,
      fix: fix,
      now: _now(),
    );
    await store.saveOpen(visit);
    // La entrada se envía ya (en el próximo envío), sin esperar al final:
    // así el administrador ve dónde está el vendedor.
    await queue.put(
      collection: Collections.visits,
      docId: visit.id,
      data: visit.toCheckInMap(),
    );
    return OpenVisit(visit, const []);
  }

  Future<Visit> _requireOpen() async {
    final v = await store.openVisit();
    if (v == null) throw StateError('No hay una visita abierta');
    return v;
  }

  @override
  Future<StoredPhoto> addPhoto(
    PhotoKind kind,
    CapturedPhoto photo,
    GeoFix? fix,
  ) async {
    final visit = await _requireOpen();
    final existing = (await store.photos(visit.id))
        .where((p) => p.meta.kind == kind)
        .length;
    if (existing >= AppConfig.photosMaxPerKind) {
      throw StateError('Máximo ${AppConfig.photosMaxPerKind} fotos');
    }
    // Id local ordenable: hora de toma + contador.
    final localId =
        '${photo.capturedAt.microsecondsSinceEpoch}_${kind.name}_${_seq++}';
    final stored = StoredPhoto(
      localId: localId,
      meta: VisitPhoto(
        id: localId,
        visitId: visit.id,
        sellerId: sellerId,
        placeId: visit.placeId,
        kind: kind,
        capturedAt: photo.capturedAt,
        exifAt: photo.exifAt,
        fix: fix,
        width: photo.width,
        height: photo.height,
        bytes: photo.jpeg.length,
      ),
    );
    await store.addPhoto(stored, photo.jpeg);
    return stored;
  }

  @override
  Future<void> removePhoto(StoredPhoto photo) =>
      store.removePhoto(photo.localId);

  @override
  Future<Uint8List?> readPhoto(StoredPhoto photo) =>
      store.readJpeg(photo.localId);

  @override
  Future<void> setPendingKind(PhotoKind? kind) =>
      store.setValue(_pendingKindKey, kind?.name);

  @override
  Future<PhotoKind?> pendingKind() async {
    final v = await store.value(_pendingKindKey);
    return PhotoKind.values.where((k) => k.name == v).firstOrNull;
  }

  @override
  Future<VisitAudit> finish({
    String? comment,
    VisitEndReason reason = VisitEndReason.manual,
  }) async {
    final open = await _requireOpen();
    final closed = open.close(now: _now(), reason: reason, comment: comment);
    final stored = await store.photos(open.id);

    // Ids finales: <visita>_before_1, <visita>_after_1, ... por hora de toma.
    final named = <(StoredPhoto, VisitPhoto)>[];
    for (final kind in PhotoKind.values) {
      final ofKind = stored.where((p) => p.meta.kind == kind).toList()
        ..sort((a, b) => a.meta.capturedAt.compareTo(b.meta.capturedAt));
      for (var i = 0; i < ofKind.length; i++) {
        final p = ofKind[i];
        named.add((p, p.meta.withId(VisitPhoto.idFor(open.id, kind, i + 1))));
      }
    }
    final audit = auditVisit(closed, [for (final (_, m) in named) m]);

    // Fotos primero y la visita al final: si el panel ve la visita cerrada,
    // sus fotos ya llegaron en la misma tanda o antes.
    for (final (local, meta) in named) {
      final jpeg = await store.readJpeg(local.localId);
      await queue.put(
        collection: Collections.photos,
        docId: meta.id,
        merge: false,
        data: {
          ...meta.toMap(),
          'flags': audit.photoFlagIds(meta.id),
          if (jpeg != null) 'jpg': base64Encode(jpeg) else 'missing': true,
        },
      );
    }
    await queue.put(
      collection: Collections.visits,
      docId: closed.id,
      data: closed.toCheckOutMap(
        photoCounts: {
          for (final k in PhotoKind.values)
            k.name: named.where((n) => n.$2.kind == k).length,
        },
        flags: audit.visitFlagIds,
      ),
    );
    await store.clear();
    await setPendingKind(null);
    return audit;
  }

  @override
  Future<void> closeIfShiftChanged(String? activeShiftId) async {
    final open = await store.openVisit();
    if (open == null || open.shiftId == activeShiftId) return;
    await finish(reason: VisitEndReason.abandoned);
  }
}
