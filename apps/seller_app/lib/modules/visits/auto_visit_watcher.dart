import 'dart:convert';

import 'package:inout_core/inout_core.dart';

import '../places/places_module.dart';
import '../tasks/tasks_module.dart';
import 'visit_notifier.dart';
import 'visits_module.dart';

/// Paso 8: llegada y salida automáticas.
///
/// Corre dentro del servicio "Jornada activa" (sigue con la app cerrada) y
/// recibe cada lectura del GPS (una por minuto):
///
/// 1. Mantiene en memoria los locales a 1 km (los pide a Firestore solo al
///    moverse 400 m o cada 30 min; sin señal usa la copia del celular).
/// 2. [PresenceTracker] decide la llegada (30 m) y la salida (50 m).
/// 3. Paso 8b (flujo de Jon): al pasar cerca (50 m) de locales con
///    actividades programadas suena UN aviso con cuántos son; cada local
///    avisa una vez por jornada. Los locales sin actividades no suenan (en
///    la pantalla salen en gris). El vendedor elige a cuál entra.
/// 4. Al LLEGAR al local de la visita abierta: anota la hora de llegada del
///    GPS. (Con [autoCheckIn] = true, además abre la visita sola.)
/// 5. Al SALIR: anota la hora de salida y, si quedan actividades o fotos,
///    avisa.
///
/// Nunca lanza errores: el rastreo de la jornada no se puede detener.
class AutoVisitWatcher {
  AutoVisitWatcher({
    required this.visits,
    required this.places,
    required this.notifier,
    this.tasks,
    this.autoCheckIn = AppConfig.autoCheckIn,
    required this.saveState,
    required this.loadState,
    PresenceTracker? tracker,
    DateTime Function()? clock,
  }) : _tracker = tracker ?? PresenceTracker(),
       _now = clock ?? DateTime.now;

  final VisitsService visits;
  final PlacesRepository places;
  final VisitNotifier notifier;

  /// Paso 8b: actividades guardadas en el celular (para el aviso).
  final TasksRepository? tasks;

  /// Abrir la visita sola al llegar (hoy no: ver [AppConfig.autoCheckIn]).
  final bool autoCheckIn;

  /// Guardan el estado (en qué local está) por si Android reinicia el
  /// servicio a mitad de una visita.
  final Future<void> Function(String json) saveState;
  final Future<String?> Function() loadState;

  final PresenceTracker _tracker;
  final DateTime Function() _now;

  List<Place> _places = const [];
  LatLng? _placesCenter;
  DateTime? _placesAt;
  String? _shiftId;
  bool _restored = false;
  final _alerted = <String>{};

  /// Locales que se están vigilando (para pruebas).
  List<Place> get watchedPlaces => _places;

  /// Procesa una lectura del GPS de la jornada [shiftId].
  Future<PresenceEvent?> onFix(GeoFix fix, String shiftId) async {
    try {
      await _restore(shiftId);
      await _refreshPlaces(fix.position);
      final event = _tracker.add(fix, _places);
      await _nearbyAlert(fix);
      await saveState(
        jsonEncode({
          'shift': _shiftId,
          'tracker': _tracker.toMap(),
          'alerted': _alerted.toList(),
        }),
      );
      if (event == null) return null;
      switch (event.type) {
        case PresenceEventType.arrived:
          await _arrived(event, fix, shiftId);
        case PresenceEventType.left:
          await _left(event);
      }
      return event;
    } catch (_) {
      return null;
    }
  }

  Future<void> _restore(String shiftId) async {
    if (_restored && _shiftId == shiftId) return;
    _restored = true;
    try {
      final raw = await loadState();
      final m = raw == null
          ? null
          : (jsonDecode(raw) as Map).cast<String, Object?>();
      _alerted.clear();
      if (m != null && m['shift'] == shiftId) {
        _tracker.restore((m['tracker'] as Map).cast<String, Object?>());
        _alerted.addAll([
          for (final id in (m['alerted'] as List?) ?? const []) '$id',
        ]);
      } else {
        _tracker.reset(); // jornada nueva: se empieza de cero
      }
    } catch (_) {
      _tracker.reset();
    }
    _shiftId = shiftId;
  }

  Future<void> _refreshPlaces(LatLng here) async {
    final center = _placesCenter;
    final at = _placesAt;
    final fresh =
        center != null &&
        at != null &&
        distanceMeters(center, here) < AppConfig.presencePlacesRefreshMeters &&
        _now().difference(at) < AppConfig.presencePlacesRefresh;
    if (fresh) return;
    try {
      final found = await places.nearbyPlaces(
        here,
        radiusMeters: AppConfig.presencePlacesRadiusMeters,
      );
      _places = [for (final n in found) n.item];
      _placesCenter = here;
      _placesAt = _now();
    } catch (_) {
      // Sin señal ni copia: se sigue con la lista anterior.
    }
  }

  /// Paso 8b: un solo aviso con los locales cercanos que tienen
  /// actividades y aún no avisaron en esta jornada.
  Future<void> _nearbyAlert(GeoFix fix) async {
    final repo = tasks;
    if (repo == null) return;
    if (fix.isMocked || fix.accuracyMeters > AppConfig.maxAccuracyMeters) {
      return;
    }
    final close = nearby(
      fix.position,
      _places,
      (p) => p.position,
      radiusMeters: AppConfig.nearbyAlertRadiusMeters,
    );
    if (close.isEmpty) return;
    final all = await repo.cached();
    final fresh = <(Place, int)>[
      for (final n in close)
        if (!_alerted.contains(n.item.id))
          (n.item, VisitTask.countFor(n.item.id, all)),
    ].where((e) => e.$2 > 0).toList();
    if (fresh.isEmpty) return;
    _alerted.addAll([for (final (p, _) in fresh) p.id]);
    final total = fresh.fold<int>(0, (a, e) => a + e.$2);
    await notifier.nearby(
      fresh.length == 1
          ? '${fresh.first.$1.name}: ${_acts(total)}'
          : 'Tienes ${fresh.length} locales cerca con actividades',
      fresh.length == 1
          ? 'Estás cerca. Abre la app y toca Entrar.'
          : [for (final (p, n) in fresh) '${p.name} (${_acts(n)})'].join(', '),
    );
  }

  static String _acts(int n) => n == 1 ? '1 actividad' : '$n actividades';

  Place? _place(String id) => _places.where((p) => p.id == id).firstOrNull;

  Future<void> _arrived(PresenceEvent e, GeoFix fix, String shiftId) async {
    final place = _place(e.placeId);
    if (place == null) return;
    final open = await visits.current();
    if (open != null && open.visit.placeId == place.id) {
      // Ya había entrado a mano (o volvió): solo se anota la llegada.
      await visits.markPresence(arrivedAt: e.time, returned: true);
      return;
    }
    // Paso 8b: el vendedor elige a qué local entra (no se abre sola).
    if (!autoCheckIn) return;
    String? closedName;
    if (open != null) {
      // Llegó a otro local con una visita abierta: se fue sin terminarla.
      await visits.finish(reason: VisitEndReason.leftPlace);
      closedName = open.visit.placeName;
    }
    await visits.checkIn(
      place: place,
      shiftId: shiftId,
      fix: fix,
      auto: true,
      arrivedAt: e.time,
    );
    final tasks = await visits.tasks();
    await notifier.arrived(
      'Llegaste a ${place.name}',
      [
        'Visita abierta a las ${_hhmm(e.time)}. Toma las fotos de antes.',
        if (tasks.isNotEmpty)
          'Tienes ${tasks.length} actividad${tasks.length == 1 ? '' : 'es'}.',
        if (closedName != null) 'La visita en $closedName se cerró sola.',
      ].join(' '),
    );
  }

  Future<void> _left(PresenceEvent e) async {
    final open = await visits.current();
    if (open == null || open.visit.placeId != e.placeId) return;
    await visits.markPresence(leftAt: e.time);
    final v = open.visit;
    final untouched =
        v.auto && open.photos.isEmpty && (await visits.doneTasks()).isEmpty;
    if (untouched &&
        e.time.difference(v.checkInAt) <= AppConfig.passedByMaxStay) {
      await visits.finish(reason: VisitEndReason.passedBy);
      return;
    }
    final pending = await visits.pending();
    if (pending != null && !pending.isEmpty) {
      await notifier.left(
        'Saliste de ${v.placeName} con pendientes',
        'Falta: ${pending.describe()}. Vuelve o termina la visita.',
      );
    } else {
      await notifier.left(
        'Saliste de ${v.placeName}',
        'Todo listo. Abre la app y toca "Terminar visita".',
      );
    }
  }
}

String _hhmm(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}
