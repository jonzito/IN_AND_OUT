import 'dart:convert';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../photos/photos_module.dart';
import '../sync/sync_module.dart';
import '../tasks/tasks_module.dart';
import 'visit_local_store.dart';
import 'visits_module.dart';

/// Visitas reales: guarda todo en el celular mientras la visita está abierta
/// y, al terminar, deja la visita y cada foto en la cola única de envío.
class QueueVisitsService implements VisitsService {
  QueueVisitsService({
    required this.sellerId,
    required this.store,
    required this.queue,
    this.taskRepo,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final String sellerId;
  final VisitLocalStore store;
  final DocQueue queue;

  /// Paso 8: actividades precargadas (null = sin actividades).
  final TasksRepository? taskRepo;
  final DateTime Function() _now;

  static const _pendingKindKey = 'pendingKind';
  static String _doneKey(String visitId) => 'tasksDone:$visitId';
  static String _orderKey(String visitId) => 'order:$visitId';
  static const _itemsKey = 'orderItems';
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
    bool auto = false,
    DateTime? arrivedAt,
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
      // La visita automática empieza a la hora en que llegó (GPS).
      now: auto && arrivedAt != null ? arrivedAt : _now(),
      auto: auto,
      arrivedAt: arrivedAt,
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

  @override
  Future<void> markPresence({
    DateTime? arrivedAt,
    DateTime? leftAt,
    bool returned = false,
  }) async {
    final open = await store.openVisit();
    if (open == null) return;
    await store.saveOpen(
      open.withPresence(
        arrivedAt: open.arrivedAt ?? arrivedAt,
        leftAt: leftAt,
        clearLeft: returned,
      ),
    );
  }

  Future<List<VisitTask>> _tasksFor(String placeId) async {
    final repo = taskRepo;
    if (repo == null) return const [];
    try {
      return [
        for (final t in await repo.cached())
          if (t.appliesTo(placeId)) t,
      ];
    } catch (_) {
      return const []; // sin copia de actividades no se frena la visita
    }
  }

  @override
  Future<List<VisitTask>> tasks() async {
    final open = await store.openVisit();
    return open == null ? const [] : _tasksFor(open.placeId);
  }

  @override
  Future<Set<String>> doneTasks() async {
    final open = await store.openVisit();
    return open == null ? <String>{} : _done(open.id);
  }

  Future<Set<String>> _done(String visitId) async {
    final raw = await store.value(_doneKey(visitId));
    if (raw == null) return <String>{};
    try {
      return {for (final id in jsonDecode(raw) as List) id as String};
    } catch (_) {
      return <String>{};
    }
  }

  @override
  Future<void> setTaskDone(String taskId, bool done) async {
    final open = await _requireOpen();
    final ids = await _done(open.id);
    done ? ids.add(taskId) : ids.remove(taskId);
    await store.setValue(_doneKey(open.id), jsonEncode(ids.toList()..sort()));
  }

  @override
  Future<VisitPending?> pending() async {
    final open = await store.openVisit();
    if (open == null) return null;
    final photos = await store.photos(open.id);
    return VisitPending.of(
      placeId: open.placeId,
      beforePhotos: photos.where((p) => p.meta.kind == PhotoKind.before).length,
      afterPhotos: photos.where((p) => p.meta.kind == PhotoKind.after).length,
      tasks: await _tasksFor(open.placeId),
      doneIds: await _done(open.id),
    );
  }

  Future<Visit> _requireOpen() async {
    final v = await store.openVisit();
    if (v == null) throw StateError('No hay una visita abierta');
    return v;
  }

  // -------------------------------------------------------------------
  // Paso 9: pedido.
  // -------------------------------------------------------------------

  Future<SalesOrder?> _order(String visitId) async {
    final raw = await store.value(_orderKey(visitId));
    if (raw == null) return null;
    try {
      return SalesOrder.fromMap(
        visitId,
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<SalesOrder?> order() async {
    final open = await store.openVisit();
    return open == null ? null : _order(open.id);
  }

  @override
  Future<SalesOrder> saveOrder(List<OrderLine> lines, {String? comment}) async {
    final open = await _requireOpen();
    final errors = validateOrder(lines, comment: comment);
    if (errors.isNotEmpty) throw OrderInvalid(errors);
    final prev = await _order(open.id);
    final order = prev == null
        ? SalesOrder.create(
            visit: open,
            lines: lines,
            comment: comment,
            now: _now(),
          )
        : prev.edit(lines: lines, comment: comment, now: _now());
    await store.setValue(_orderKey(open.id), jsonEncode(order.toMap()));
    await store.setValue(
      _itemsKey,
      jsonEncode(rememberItems(await knownItems(), lines)),
    );
    return order;
  }

  @override
  Future<void> removeOrder() async {
    final open = await store.openVisit();
    if (open != null) await store.setValue(_orderKey(open.id), null);
  }

  @override
  Future<Map<String, String>> knownItems() async {
    final raw = await store.value(_itemsKey);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map).cast<String, String>();
    } catch (_) {
      return {};
    }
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
    // Paso 8: actividades hechas y pendientes de esta visita.
    final tasks = await _tasksFor(open.placeId);
    final done = await _done(open.id);
    final tasksDone = [
      for (final t in tasks)
        if (done.contains(t.id)) t,
    ];
    final tasksPending = [
      for (final t in tasks)
        if (t.required && !done.contains(t.id)) t.id,
    ];
    final audit = auditVisit(
      closed,
      [for (final (_, m) in named) m],
      pendingTasks: reason == VisitEndReason.passedBy ? 0 : tasksPending.length,
    );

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
    // Paso 9: el pedido se revisa contra las horas de la visita.
    final order = await _order(open.id);
    final orderFlags = order == null
        ? const <String>[]
        : [for (final f in auditOrder(closed, order)) f.name];
    await queue.put(
      collection: Collections.visits,
      docId: closed.id,
      data: {
        ...closed.toCheckOutMap(
          photoCounts: {
            for (final k in PhotoKind.values)
              k.name: named.where((n) => n.$2.kind == k).length,
          },
          flags: audit.visitFlagIds,
          tasksDone: [for (final t in tasksDone) t.id],
          tasksPending: tasksPending,
        ),
        // Resumen del pedido en la visita (el detalle va en `orders`).
        'orderLines': order?.lines.length ?? 0,
        'orderUnits': order?.units ?? 0,
      },
    );
    // El pedido va DESPUÉS de la visita: las reglas comprueban que la
    // visita sea de este vendedor (ya guardada o en la misma tanda).
    if (order != null) {
      await queue.put(
        collection: Collections.orders,
        docId: order.id,
        merge: false,
        data: order.toMap(flags: orderFlags),
      );
    }
    for (final t in tasksDone) {
      try {
        await taskRepo?.markDone(t, visitId: closed.id, at: closed.checkOutAt!);
      } catch (_) {
        // La visita ya quedó guardada; la actividad se ve en el panel igual.
      }
    }
    await store.setValue(_doneKey(open.id), null);
    await store.setValue(_orderKey(open.id), null);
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
