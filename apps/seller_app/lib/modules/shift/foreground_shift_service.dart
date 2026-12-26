import 'dart:async';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:inout_core/inout_core.dart';
import 'package:permission_handler/permission_handler.dart';

import '../route_map/route_map_module.dart';
import '../route_map/sqlite_route_store.dart';
import '../sync/file_outbox_inbox.dart';
import '../sync/sync_module.dart';
import '../tracking/tracking_task.dart';
import 'active_shift_store.dart';
import 'shift_module.dart';

/// Jornada real: servicio en primer plano de Android con notificación
/// "Jornada activa" que lee el GPS cada minuto aunque la app esté cerrada.
class ForegroundShiftService implements ShiftService {
  ForegroundShiftService(this.user) {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'jornada',
        channelName: 'Jornada activa',
        channelDescription: 'Aviso fijo mientras la jornada está abierta.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          AppConfig.gpsInterval.inMilliseconds,
        ),
        // Si el celular se reinicia o se actualiza la app, la jornada sigue.
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: true,
        allowAutoRestart: true,
        // Sigue aunque el vendedor quite la app de "recientes".
        stopWithTask: false,
      ),
    );
    FlutterForegroundTask.addTaskDataCallback(_onTaskData);
  }

  final AppUser user;
  final _states = StreamController<ShiftStatus>.broadcast();
  Completer<int>? _endWaiter;
  OutboxSync? _localSync;

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    _states.close();
  }

  void _onTaskData(Object data) {
    if (data is! Map) return;
    final m = data.cast<String, Object?>();
    switch (m[TrackingMsg.event]) {
      case TrackingMsg.status:
        _states.add(ShiftStatus.fromMap(m));
      case TrackingMsg.ended:
        final pending = (m['pending'] as num?)?.toInt() ?? 0;
        _endWaiter?.complete(pending);
        _endWaiter = null;
        _states.add(ShiftStatus(pending: pending));
    }
  }

  /// Cola usada desde la pantalla, solo cuando el servicio NO está corriendo
  /// (así nunca escriben dos a la vez).
  Future<OutboxSync> _sync() async =>
      _localSync ??= await openOutboxSync(user.id);

  @override
  Future<List<ShiftRequirement>> missingRequirements() async {
    final missing = <ShiftRequirement>[];
    if (!await Geolocator.isLocationServiceEnabled()) {
      missing.add(ShiftRequirement.gpsOn);
    }
    final whenInUse = await Permission.locationWhenInUse.isGranted;
    final precise =
        whenInUse &&
        await Geolocator.getLocationAccuracy() ==
            LocationAccuracyStatus.precise;
    if (!precise) {
      missing.add(ShiftRequirement.locationPermission);
    } else if (!await Permission.locationAlways.isGranted) {
      missing.add(ShiftRequirement.locationAlways);
    }
    if (await FlutterForegroundTask.checkNotificationPermission() !=
        NotificationPermission.granted) {
      missing.add(ShiftRequirement.notifications);
    }
    if (!await FlutterForegroundTask.isIgnoringBatteryOptimizations) {
      missing.add(ShiftRequirement.batteryUnrestricted);
    }
    return missing;
  }

  @override
  Future<void> fix(ShiftRequirement r) async {
    switch (r) {
      case ShiftRequirement.gpsOn:
        await Geolocator.openLocationSettings();
      case ShiftRequirement.locationPermission:
        final s = await Permission.locationWhenInUse.request();
        if (s.isPermanentlyDenied || s.isGranted) {
          // Si ya está concedido pero "aproximado", se cambia a "preciso"
          // en los ajustes de la app.
          if (await Geolocator.getLocationAccuracy() !=
              LocationAccuracyStatus.precise) {
            await openAppSettings();
          }
        }
      case ShiftRequirement.locationAlways:
        // Android abre los ajustes: elegir "Permitir todo el tiempo".
        final s = await Permission.locationAlways.request();
        if (s.isPermanentlyDenied) await openAppSettings();
      case ShiftRequirement.notifications:
        final s = await FlutterForegroundTask.requestNotificationPermission();
        if (s == NotificationPermission.permanently_denied) {
          await openAppSettings();
        }
      case ShiftRequirement.batteryUnrestricted:
        await FlutterForegroundTask.requestIgnoreBatteryOptimization();
    }
  }

  @override
  Future<ShiftStatus> load() async {
    final shift = await ActiveShiftStore.load();
    final running = await FlutterForegroundTask.isRunningService;
    if (shift == null) {
      if (running) await FlutterForegroundTask.stopService();
      return ShiftStatus(pending: await (await _sync()).pendingCount());
    }
    if (running) {
      // El servicio responde con su estado por _onTaskData.
      FlutterForegroundTask.sendDataToTask({
        TrackingMsg.cmd: TrackingMsg.status,
      });
      return ShiftStatus(shift: shift);
    }
    // Recién iniciada: el servicio aún está arrancando, no se duplica.
    if (DateTime.now().difference(shift.startedAt) <
        const Duration(seconds: 30)) {
      return ShiftStatus(shift: shift);
    }
    // Quedó una jornada abierta pero Android detuvo el servicio.
    if (!DateTime.now().isBefore(shift.autoCloseAt)) {
      final pending = await _endLocally(shift, ShiftEndReason.auto);
      return ShiftStatus(pending: pending);
    }
    await _startService();
    return ShiftStatus(shift: shift);
  }

  @override
  Stream<ShiftStatus> watch() => _states.stream;

  @override
  Future<void> start() async {
    final existing = await ActiveShiftStore.load();
    if (existing != null && (await load()).isActive) return;
    // Android puede seguir desmontando el servicio de una jornada cerrada.
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
      for (
        var i = 0;
        i < 20 && await FlutterForegroundTask.isRunningService;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
      if (await FlutterForegroundTask.isRunningService) {
        throw Exception('El GPS todavía está cerrando la jornada anterior.');
      }
    }
    final shift = Shift.start(
      sellerId: user.id,
      now: DateTime.now(),
      battery: await _batteryLevel(),
    );
    // El servicio lee esta jornada al arrancar y él mismo pone el inicio en
    // la cola (así nunca escriben dos a la vez en ella).
    await ActiveShiftStore.save(shift);
    // A veces Android tarda en levantar el servicio la primera vez: se
    // reintenta antes de dar error (antes había que tocar dos veces).
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _startService();
        return;
      } catch (e) {
        lastError = e;
        await Future<void>.delayed(const Duration(seconds: 2));
        if (await FlutterForegroundTask.isRunningService) return;
      }
    }
    await ActiveShiftStore.clear();
    throw Exception(
      'No se pudo iniciar el GPS. Intenta de nuevo. ($lastError)',
    );
  }

  Future<void> _startService() async {
    final result = await FlutterForegroundTask.startService(
      serviceId: 401,
      serviceTypes: const [ForegroundServiceTypes.location],
      notificationTitle: 'Jornada activa',
      notificationText: 'Buscando GPS…',
      callback: startTrackingCallback,
    );
    if (result is ServiceRequestFailure &&
        result.error is! ServiceAlreadyStartedException) {
      throw Exception(result.error);
    }
  }

  @override
  Future<int> end() async {
    final shift = await ActiveShiftStore.load();
    if (await FlutterForegroundTask.isRunningService) {
      final waiter = _endWaiter = Completer<int>();
      FlutterForegroundTask.sendDataToTask({TrackingMsg.cmd: TrackingMsg.end});
      try {
        return await waiter.future.timeout(const Duration(seconds: 90));
      } on TimeoutException {
        // El servicio no respondió: se cierra desde aquí.
        await FlutterForegroundTask.stopService();
      }
    }
    if (shift == null) return (await _sync()).pendingCount();
    return _endLocally(shift, ShiftEndReason.manual);
  }

  /// Cierra la jornada sin el servicio (servicio detenido o sin respuesta).
  Future<int> _endLocally(Shift shift, ShiftEndReason reason) async {
    final sync = await _sync();
    RouteStore? route;
    try {
      route = await SqliteRouteStore.open();
    } catch (_) {}
    final ended = shift.end(
      now: DateTime.now(),
      reason: reason,
      battery: await _batteryLevel(),
      meters: await shiftMeters(route, shift.id),
    );
    await sync.enqueueDoc(
      collection: Collections.shifts,
      docId: ended.id,
      data: ended.toMap(),
    );
    await ActiveShiftStore.clear();
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
    return sendPendingNow();
  }

  @override
  Future<int> sendPendingNow() async {
    if (await FlutterForegroundTask.isRunningService) {
      FlutterForegroundTask.sendDataToTask({
        TrackingMsg.cmd: TrackingMsg.flush,
      });
      return 0;
    }
    final sync = await _sync();
    try {
      await sync.flush();
    } on SyncFailure {
      // Sin señal: queda en la cola para el próximo intento.
    }
    return sync.pendingCount();
  }

  Future<int?> _batteryLevel() async {
    try {
      return await Battery().batteryLevel;
    } catch (_) {
      return null;
    }
  }
}
