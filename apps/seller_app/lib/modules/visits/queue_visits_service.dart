import 'dart:convert';
import 'dart:typed_data';

import 'package:inout_core/inout_core.dart';

import '../forms/forms_module.dart';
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
    this.formsRepo,
    this.route,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final String sellerId;
  final VisitLocalStore store;
  final DocQueue queue;

  /// Paso 8: actividades precargadas (null = sin actividades).
  final TasksRepository? taskRepo;

  /// Formularios armados en el panel (null = sin formularios).
  final FormsRepository? formsRepo;

  /// Puntos de la ruta de una jornada, para ubicar las fotos de galería que
  /// no traen ubicación (null = no se busca).
  final Future<List<TrackPoint>> Function(String shiftId)? route;
  final DateTime Function() _now;

  static const _pendingKindKey = 'pendingKind';
  static const _recentKey = 'recentVisits';
  static String _doneKey(String visitId) => 'tasksDone:$visitId';
  static String _orderKey(String visitId) => 'order:$visitId';
  static String _formsKey(String visitId) => 'forms:$visitId';
  int _seq = 0;

  /// Guardados de formularios en curso: van uno tras otro, para que el último
  /// cambio sea el que queda, y quien lee espera a que terminen.
  Future<void>? _formSaves;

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
      forms: (await _forms(open))
          .where((f) => f.progress != FormProgress.complete)
          .length,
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
    return order;
  }

  @override
  Future<void> removeOrder() async {
    final open = await store.openVisit();
    if (open != null) await store.setValue(_orderKey(open.id), null);
  }

  // -------------------------------------------------------------------
  // Formularios.
  // -------------------------------------------------------------------

  /// Lo respondido en la visita, por id de formulario.
  Future<Map<String, VisitForm>> _savedForms(String visitId) async {
    final raw = await store.value(_formsKey(visitId));
    if (raw == null) return {};
    return {
      for (final m in jsonDecode(raw) as List)
        if (VisitForm.fromMap((m as Map).cast<String, Object?>()) case final f)
          f.form.id: f,
    };
  }

  /// Los que tocan en este local más los que ya empezó, estos últimos con la
  /// versión del formulario con la que empezó.
  Future<List<VisitForm>> _forms(Visit visit) async {
    final saved = await _savedForms(visit.id);
    var current = const <CustomForm>[];
    try {
      current = await formsRepo?.cached() ?? const [];
    } catch (_) {
      // Sin copia de formularios no se frena la visita.
    }
    return [
      ...saved.values,
      for (final f in current)
        if (!saved.containsKey(f.id) &&
            f.appliesTo(sellerId: sellerId, placeId: visit.placeId))
          VisitForm(form: f),
    ]..sort((a, b) => a.form.title.compareTo(b.form.title));
  }

  @override
  Future<List<VisitForm>> forms() async {
    await _formSaves;
    final open = await store.openVisit();
    return open == null ? const [] : _forms(open);
  }

  @override
  Future<void> saveForm(CustomForm form, FormValues values, {String? comment}) {
    final previous = _formSaves;
    final save = previous == null
        ? _saveForm(form, values, comment)
        : previous.then((_) => _saveForm(form, values, comment));
    _formSaves = save.then((_) {}, onError: (_) {});
    return save;
  }

  Future<void> _saveForm(
    CustomForm form,
    FormValues values,
    String? comment,
  ) async {
    final open = await _requireOpen();
    final saved = await _savedForms(open.id);
    final next = VisitForm(
      form: form,
      values: values,
      comment: comment,
      savedAt: _now(),
    );
    next.isEmpty ? saved.remove(form.id) : saved[form.id] = next;
    await store.setValue(
      _formsKey(open.id),
      saved.isEmpty
          ? null
          : jsonEncode([for (final f in saved.values) f.toMap()]),
    );
  }

  @override
  Future<(GalleryPhotoResult, FormPhoto?)> addFormPhoto(
    CapturedPhoto photo, {
    GeoFix? fix,
    bool fromGallery = false,
  }) async {
    final visit = await _requireOpen();
    final takenAt = photo.exifAt;
    if (fromGallery &&
        takenAt != null &&
        !PhotoWindow.of(visit, now: _now()).contains(takenAt)) {
      return (GalleryPhotoResult.outsideVisit, null);
    }
    final noTime = fromGallery && takenAt == null;
    final at = fromGallery ? takenAt ?? _now() : photo.capturedAt;
    final added = FormPhoto(
      id: '${visit.id}_form_${_now().microsecondsSinceEpoch}_${_seq++}',
      capturedAt: at,
      fix:
          fix ??
          photo.exifFix ??
          (noTime ? null : await _routeFix(visit.shiftId, at)),
      fromGallery: fromGallery,
      noTime: noTime,
      hash: photo.hash,
    );
    await store.writeJpeg(added.id, photo.jpeg);
    return (
      noTime ? GalleryPhotoResult.addedWithoutTime : GalleryPhotoResult.added,
      added,
    );
  }

  @override
  Future<void> removeFormPhoto(String id) => store.removePhoto(id);

  @override
  Future<Uint8List?> readFormPhoto(String id) => store.readJpeg(id);

  Future<void> _sendFormPhotos(Visit visit, FormAnswer answer) async {
    for (final a in answer.answers) {
      for (final p in a.photos) {
        final jpeg = await store.readJpeg(p.id);
        await queue.put(
          collection: Collections.formPhotos,
          docId: p.id,
          merge: false,
          data: {
            ...p.toMap(),
            'sellerId': sellerId,
            'visitId': visit.id,
            'formId': answer.formId,
            'questionId': a.id,
            if (jpeg != null) 'jpg': base64Encode(jpeg) else 'missing': true,
          },
        );
      }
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
    final localId = _localId(kind, photo);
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

  /// Id local ordenable: hora de toma + contador.
  String _localId(PhotoKind kind, CapturedPhoto photo) =>
      '${photo.capturedAt.microsecondsSinceEpoch}_${kind.name}_${_seq++}';

  // -------------------------------------------------------------------
  // Fotos de galería.
  // -------------------------------------------------------------------

  @override
  Future<GalleryPhotoResult> addGalleryPhoto(
    PhotoKind kind,
    CapturedPhoto photo, {
    String? visitId,
  }) async {
    final recents = await recentVisits();
    final RecentVisit? closed;
    final Visit visit;
    final List<StoredPhoto> stored;
    if (visitId == null) {
      closed = null;
      visit = await _requireOpen();
      stored = await store.photos(visit.id);
    } else {
      closed = recents.where((r) => r.visit.id == visitId).firstOrNull;
      if (closed == null) {
        throw StateError('Esta visita ya no acepta más fotos');
      }
      visit = closed.visit;
      final open = await store.openVisit();
      stored = open == null ? const [] : await store.photos(open.id);
    }

    final takenAt = photo.exifAt;
    if (takenAt != null &&
        !PhotoWindow.of(visit, now: _now()).contains(takenAt)) {
      return GalleryPhotoResult.outsideVisit;
    }
    final hash = photo.hash;
    if (hash != null &&
        (stored.any((p) => p.meta.hash == hash) ||
            recents.any((r) => r.hashes.contains(hash)))) {
      return GalleryPhotoResult.duplicate;
    }
    final count =
        closed?.count(kind) ?? stored.where((p) => p.meta.kind == kind).length;
    if (count >= AppConfig.photosMaxPerKind) return GalleryPhotoResult.full;

    final routeFix = photo.exifFix == null && takenAt != null
        ? await _routeFix(visit.shiftId, takenAt)
        : null;
    final localId = _localId(kind, photo);
    final meta = VisitPhoto(
      id: localId,
      visitId: visit.id,
      sellerId: sellerId,
      placeId: visit.placeId,
      kind: kind,
      capturedAt: takenAt ?? _now(),
      exifAt: takenAt,
      fix: photo.exifFix ?? routeFix,
      fixFromRoute: routeFix != null,
      width: photo.width,
      height: photo.height,
      bytes: photo.jpeg.length,
      fromGallery: true,
      addedAt: _now(),
      noTime: takenAt == null,
      hash: hash,
    );
    if (closed == null) {
      await store.addPhoto(
        StoredPhoto(localId: localId, meta: meta),
        photo.jpeg,
      );
    } else {
      await _sendLatePhoto(closed, meta, photo.jpeg, recents);
    }
    return takenAt == null
        ? GalleryPhotoResult.addedWithoutTime
        : GalleryPhotoResult.added;
  }

  Future<GeoFix?> _routeFix(String shiftId, DateTime t) async {
    try {
      final points = await route?.call(shiftId);
      return points == null ? null : positionAt(points, t);
    } catch (_) {
      return null; // sin ruta la foto entra igual, marcada "sin ubicación"
    }
  }

  /// La visita ya se envió: la foto va directo a la cola y en la visita solo
  /// se actualiza el resumen de fotos agregadas después (las reglas no dejan
  /// tocar nada más de una visita cerrada).
  Future<void> _sendLatePhoto(
    RecentVisit closed,
    VisitPhoto meta,
    Uint8List jpeg,
    List<RecentVisit> recents,
  ) async {
    final visit = closed.visit;
    final kind = meta.kind;
    final named = meta.withId(
      VisitPhoto.idFor(visit.id, kind, closed.count(kind) + 1),
    );
    final flags = auditPhoto(visit, named);
    final updated = closed.withLatePhoto(
      kind,
      flagged: flags.isNotEmpty,
      hash: meta.hash,
    );
    await queue.put(
      collection: Collections.photos,
      docId: named.id,
      merge: false,
      data: {
        ...named.toMap(),
        'flags': [for (final f in flags) f.name],
        'jpg': base64Encode(jpeg),
      },
    );
    await _saveRecents([
      for (final r in recents) r.visit.id == visit.id ? updated : r,
    ]);
    await queue.put(
      collection: Collections.visits,
      docId: visit.id,
      data: {
        'sellerId': sellerId,
        'latePhotos': {
          for (final k in PhotoKind.values) k.name: updated.lateCounts[k] ?? 0,
        },
        'latePhotosFlagged': updated.lateFlagged,
        'latePhotosAt': meta.addedAt!.toUtc().toIso8601String(),
      },
    );
  }

  @override
  Future<List<RecentVisit>> recentVisits() async {
    final raw = await store.value(_recentKey);
    if (raw == null) return const [];
    final limit = _now().subtract(AppConfig.latePhotosWindow);
    try {
      return [
        for (final m in jsonDecode(raw) as List)
          if (RecentVisit.fromMap((m as Map).cast<String, Object?>())
              case final r
              when r.visit.sellerId == sellerId &&
                  r.visit.checkOutAt!.isAfter(limit))
            r,
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveRecents(List<RecentVisit> recents) => store.setValue(
    _recentKey,
    jsonEncode([for (final r in recents) r.toMap()]),
  );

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
    await _formSaves;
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
    final forms = reason == VisitEndReason.passedBy
        ? const <VisitForm>[]
        : await _forms(open);
    final answers = [
      for (final f in forms)
        if (!f.isEmpty)
          FormAnswer.of(
            visit: closed,
            form: f.form,
            values: f.values,
            comment: f.comment,
            savedAt: f.savedAt ?? _now(),
          ),
    ];
    for (final a in answers) {
      await _sendFormPhotos(closed, a);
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
        if (forms.isNotEmpty)
          'forms': [for (final f in forms) f.status.toMap()],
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
    for (final a in answers) {
      await queue.put(
        collection: Collections.formAnswers,
        docId: a.id,
        merge: false,
        data: a.toMap(),
      );
    }
    for (final t in tasksDone) {
      try {
        await taskRepo?.markDone(t, visitId: closed.id, at: closed.checkOutAt!);
      } catch (_) {
        // La visita ya quedó guardada; la actividad se ve en el panel igual.
      }
    }
    // Queda anotada unas horas para poder agregarle fotos de galería.
    if (reason != VisitEndReason.passedBy) {
      await _saveRecents([
        RecentVisit(
          visit: closed,
          counts: {
            for (final k in PhotoKind.values)
              k: named.where((n) => n.$2.kind == k).length,
          },
          hashes: {for (final (_, m) in named) ?m.hash},
        ),
        ...await recentVisits(),
      ]);
    }
    await store.setValue(_doneKey(open.id), null);
    await store.setValue(_orderKey(open.id), null);
    await store.setValue(_formsKey(open.id), null);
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
