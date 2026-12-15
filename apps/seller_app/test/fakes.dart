import 'dart:async';

import 'package:inout_core/inout_core.dart';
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
