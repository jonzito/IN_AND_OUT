import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:inout_core/inout_core.dart';

import '../../firebase_options.dart';
import '../forms/firestore_forms_repository.dart';
import '../places/firestore_places_repository.dart';
import '../route_map/route_map_module.dart';
import '../route_map/sqlite_route_store.dart';
import '../shift/active_shift_store.dart';
import '../shift/shift_module.dart';
import '../sync/file_outbox_inbox.dart';
import '../sync/sync_module.dart';
import '../tasks/firestore_tasks_repository.dart';
import '../visits/auto_visit_watcher.dart';
import '../visits/queue_visits_service.dart';
import '../visits/visit_local_store.dart';
import '../visits/visit_notifier.dart';
import 'geolocator_gps_source.dart';

/// Punto de entrada del servicio en primer plano ("Jornada activa").
/// Corre aparte de la pantalla: sigue aunque el vendedor cierre la app.
@pragma('vm:entry-point')
void startTrackingCallback() {
  FlutterForegroundTask.setTaskHandler(TrackingTaskHandler());
}

/// Mensajes entre la pantalla y el servicio.
abstract final class TrackingMsg {
  static const cmd = 'cmd';
  static const end = 'end';
  static const status = 'status';
  static const flush = 'flush';

  static const event = 'event';
  static const ended = 'ended';
}

/// Trabajo de cada minuto: leer GPS, guardar punto o pulso en la cola,
/// enviar todo cada [AppConfig.syncInterval] y cerrar la jornada si pasó
/// la hora de salida + horas extra.
class TrackingTaskHandler extends TaskHandler {
  static const _queuedKey = 'shiftStartQueued';
  static const _presenceKey = 'presence';

  final _gps = GeolocatorGpsSource();
  final _filter = MovementFilter();
  final _battery = Battery();

  Shift? _shift;
  OutboxSync? _sync;
  RouteStore? _route;
  AutoVisitWatcher? _watcher;
  TrackPoint? _lastPoint;
  DateTime _nextFlush = DateTime.now();
  DateTime? _lastSyncOk;
  String? _lastError;
  bool _sampling = false;
  bool _ending = false;
  Future<void>? _flushing;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    final shift = await ActiveShiftStore.load();
    if (shift == null) {
      // No hay jornada abierta (por ejemplo, se reinició el celular después
      // de cerrarla): no hay nada que rastrear.
      await FlutterForegroundTask.stopService();
      return;
    }
    _shift = shift;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? shift.sellerId;
    _sync = await openOutboxSync(uid);
    _route = await _openRoute();
    _watcher = _openWatcher(uid);
    // El inicio de jornada entra a la cola una sola vez (aunque Android
    // reinicie el servicio).
    final queued = await FlutterForegroundTask.getData<String>(key: _queuedKey);
    if (queued != shift.id) {
      await _sync!.enqueueDoc(
        collection: Collections.shifts,
        docId: shift.id,
        data: shift.toMap(),
      );
      await FlutterForegroundTask.saveData(key: _queuedKey, value: shift.id);
    }
    await _publish();
    await _tick();
  }

  @override
  void onRepeatEvent(DateTime timestamp) => unawaited(_tick());

  @override
  void onReceiveData(Object data) {
    if (data is! Map) return;
    switch (data[TrackingMsg.cmd]) {
      case TrackingMsg.end:
        unawaited(_end(ShiftEndReason.manual));
      case TrackingMsg.flush:
        unawaited(_flush());
      case TrackingMsg.status:
        unawaited(_publish());
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}

  Future<void> _tick() async {
    final shift = _shift;
    if (shift == null || _ending) return;
    final now = DateTime.now();
    if (!now.isBefore(shift.autoCloseAt)) {
      await _end(ShiftEndReason.auto);
      return;
    }
    await _samplePoint(shift);
    if (!DateTime.now().isBefore(_nextFlush)) await _flush();
    await _publish();
  }

  Future<void> _samplePoint(Shift shift) async {
    if (_sampling) return; // la lectura anterior aún no termina
    _sampling = true;
    try {
      final fix = await _gps.sample();
      final battery = await _batteryLevel();
      final point = fix == null
          ? TrackPoint.noFix(DateTime.now(), battery: battery)
          : _filter.classify(fix).withBattery(battery);
      _lastPoint = point;
      await _sync?.enqueuePoint(shift.id, point);
      await _saveForMap(shift.id, point);
      if (fix != null) await _watchPresence(shift.id, fix);
    } finally {
      _sampling = false;
    }
  }

  /// Envía todo lo pendiente. Si falla (sin señal), reintenta cada
  /// [AppConfig.syncRetryInterval] hasta que vuelva la conexión.
  Future<void> _flush() {
    final running = _flushing;
    if (running != null) return running;
    final f = _doFlush();
    _flushing = f;
    f.whenComplete(() {
      if (identical(_flushing, f)) _flushing = null;
    });
    return f;
  }

  Future<void> _doFlush() async {
    final sync = _sync;
    if (sync == null) return;
    try {
      await sync.flush();
      _lastSyncOk = DateTime.now();
      _lastError = null;
      _nextFlush = DateTime.now().add(AppConfig.syncInterval);
    } catch (e) {
      _lastError = e.toString();
      _nextFlush = DateTime.now().add(AppConfig.syncRetryInterval);
    }
  }

  Future<void> _end(ShiftEndReason reason) async {
    final shift = _shift;
    final sync = _sync;
    if (shift == null || sync == null || _ending) return;
    _ending = true;
    // Paso 8: si quedó una visita abierta, viaja cerrada en el envío final
    // (también cuando la jornada se cierra sola por la hora).
    try {
      final visits = _watcher?.visits;
      if (visits != null && await visits.current() != null) {
        await visits.finish(reason: VisitEndReason.shiftEnded);
      }
    } catch (_) {}
    final ended = shift.end(
      now: DateTime.now(),
      reason: reason,
      battery: await _batteryLevel(),
      meters: await shiftMeters(_route, shift.id),
    );
    await sync.enqueueDoc(
      collection: Collections.shifts,
      docId: ended.id,
      data: ended.toMap(),
    );
    // Si había un envío a medias, se espera y luego se envía todo junto.
    await _flushing;
    await _flush();
    final pending = await sync.pendingCount();
    await ActiveShiftStore.clear();
    FlutterForegroundTask.sendDataToMain({
      TrackingMsg.event: TrackingMsg.ended,
      'reason': reason.name,
      'pending': pending,
    });
    await FlutterForegroundTask.stopService();
  }

  Future<void> _publish() async {
    // Una consulta de la pantalla puede llegar antes de que termine onStart.
    if (_shift == null || _sync == null || _ending) return;
    final status = ShiftStatus(
      shift: _shift,
      lastPoint: _lastPoint,
      pending: await _sync?.pendingCount() ?? 0,
      lastSyncOk: _lastSyncOk,
      lastError: _lastError,
    );
    if (_ending) return;
    FlutterForegroundTask.sendDataToMain({
      TrackingMsg.event: TrackingMsg.status,
      ...status.toMap(),
    });
    final p = _lastPoint;
    final gps = p == null
        ? 'Buscando GPS…'
        : p.noFix
        ? 'Sin señal GPS'
        : 'GPS ±${p.accuracyMeters?.round()} m';
    await FlutterForegroundTask.updateService(
      notificationTitle: 'Jornada activa',
      notificationText:
          '$gps · ${status.pending} por enviar'
          '${_lastError != null ? ' · sin conexión' : ''}',
    );
  }

  /// Paso 6: copia local de la ruta para el mapa. Si falla, el rastreo y
  /// el envío siguen igual (el mapa no es crítico).
  Future<RouteStore?> _openRoute() async {
    try {
      final store = await SqliteRouteStore.open();
      await store.deleteBefore(
        DateTime.now().subtract(const Duration(days: AppConfig.routeKeepDays)),
      );
      return store;
    } catch (_) {
      return null;
    }
  }

  /// Paso 8: llegada y salida automáticas de los locales. Las pantallas y
  /// este servicio dejan los datos en el mismo buzón de la cola.
  AutoVisitWatcher? _openWatcher(String uid) {
    try {
      final queue = LazyDocQueue();
      final tasks = FirestoreTasksRepository(sellerId: uid, queue: queue);
      // Actividades al día al empezar (si no hay señal, se usa la copia).
      unawaited(tasks.download().then((_) {}, onError: (_) {}));
      final store = SqliteVisitLocalStore();
      return AutoVisitWatcher(
        visits: QueueVisitsService(
          sellerId: uid,
          store: store,
          queue: queue,
          taskRepo: tasks,
          // Solo la copia guardada, para avisar si al salir falta alguno.
          formsRepo: FirestoreFormsRepository(
            sellerId: uid,
            loadValue: store.value,
            saveValue: store.setValue,
          ),
        ),
        places: FirestorePlacesRepository(sellerId: uid, queue: queue),
        notifier: LocalVisitNotifier(),
        tasks: tasks,
        saveState: (json) =>
            FlutterForegroundTask.saveData(key: _presenceKey, value: json),
        loadState: () =>
            FlutterForegroundTask.getData<String>(key: _presenceKey),
      );
    } catch (_) {
      return null; // sin detección automática, el resto sigue igual
    }
  }

  Future<void> _watchPresence(String shiftId, GpsFix fix) async {
    try {
      await _watcher?.onFix(
        GeoFix(
          position: LatLng(fix.lat, fix.lng),
          accuracyMeters: fix.accuracyMeters,
          time: fix.time,
          isMocked: fix.isMocked,
        ),
        shiftId,
      );
    } catch (_) {
      // Nunca detiene el rastreo.
    }
  }

  Future<void> _saveForMap(String shiftId, TrackPoint point) async {
    if (point.position == null) return;
    try {
      await _route?.add(shiftId, point);
    } catch (_) {
      // Ver _openRoute: nunca detiene el rastreo.
    }
  }

  Future<int?> _batteryLevel() async {
    try {
      return await _battery.batteryLevel;
    } catch (_) {
      return null;
    }
  }
}

/// Paso 10b: metros recorridos en la jornada, con la misma regla del mapa
/// (sin pulsos, saltos ni puntos imprecisos). Null si no se puede calcular.
Future<double?> shiftMeters(RouteStore? store, String shiftId) async {
  if (store == null) return null;
  try {
    final route = DayRoute.fromPoints(await store.points(shiftId));
    return route.isEmpty ? null : route.distanceMeters;
  } catch (_) {
    return null;
  }
}
