import 'dart:async';

import 'package:inout_core/inout_core.dart';
import 'package:seller_app/modules/route_map/route_map_module.dart';
import 'package:seller_app/modules/shift/shift_module.dart';

/// Jornada falsa: sin GPS ni Android, para probar las pantallas.
class FakeShiftService implements ShiftService {
  FakeShiftService(this.user);

  final AppUser user;
  final _states = StreamController<ShiftStatus>.broadcast();
  List<ShiftRequirement> missing = [];
  Shift? shift;
  int pending = 0;
  int pendingAfterEnd = 0;

  @override
  Future<List<ShiftRequirement>> missingRequirements() async => missing;

  @override
  Future<void> fix(ShiftRequirement r) async => missing.remove(r);

  @override
  Future<ShiftStatus> load() async =>
      ShiftStatus(shift: shift, pending: pending);

  @override
  Stream<ShiftStatus> watch() => _states.stream;

  @override
  Future<void> start() async {
    shift = Shift.start(sellerId: user.id, now: DateTime(2026, 12, 15, 8));
  }

  @override
  Future<int> end() async {
    shift = null;
    pending = pendingAfterEnd;
    return pendingAfterEnd;
  }

  @override
  Future<int> sendPendingNow() async => pending = 0;

  @override
  void dispose() => _states.close();
}

/// Ruta falsa en memoria (sin SQLite) para probar el mapa.
class FakeRouteStore implements RouteStore {
  final Map<String, List<TrackPoint>> byShift = {};

  @override
  Future<void> add(String shiftId, TrackPoint point) async =>
      (byShift[shiftId] ??= []).add(point);

  @override
  Future<List<TrackPoint>> points(String shiftId) async =>
      List.of(byShift[shiftId] ?? const []);

  @override
  Future<String?> latestShiftId() async =>
      byShift.isEmpty ? null : byShift.keys.last;

  @override
  Future<void> deleteBefore(DateTime time) async {}
}
