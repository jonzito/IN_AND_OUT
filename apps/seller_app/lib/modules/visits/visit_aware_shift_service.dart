import 'package:inout_core/inout_core.dart';

import '../shift/shift_module.dart';
import 'visits_module.dart';

/// Envuelve la jornada: al terminarla, si quedó una visita abierta, la
/// cierra primero (marcada "la cerró la jornada") para que viaje en el
/// mismo envío final. El resto lo hace la jornada de siempre.
class VisitAwareShiftService implements ShiftService {
  VisitAwareShiftService(this.inner, this.visits);

  final ShiftService inner;
  final VisitsService visits;

  @override
  Future<int> end() async {
    try {
      if (await visits.current() != null) {
        await visits.finish(reason: VisitEndReason.shiftEnded);
      }
    } catch (_) {
      // Nunca impedir que se cierre la jornada.
    }
    return inner.end();
  }

  @override
  Future<List<ShiftRequirement>> missingRequirements() =>
      inner.missingRequirements();

  @override
  Future<void> fix(ShiftRequirement r) => inner.fix(r);

  @override
  Future<ShiftStatus> load() => inner.load();

  @override
  Stream<ShiftStatus> watch() => inner.watch();

  @override
  Future<void> start() => inner.start();

  @override
  Future<int> sendPendingNow() => inner.sendPendingNow();

  @override
  void dispose() => inner.dispose();
}
