import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import '../orders_admin/orders_admin_repository.dart';
import '../planned_routes/planned_routes_repository.dart';
import '../visits_report/visits_report_repository.dart';
import 'stats.dart';

/// Estadísticas desde Firestore: 4 consultas por un solo campo cada una
/// (no necesitan índices). Cada documento leído cuenta para el límite
/// diario del plan gratis (50 000): un mes con 40 vendedores puede leer
/// varios miles, por eso la pantalla avisa antes de pedir 30 días.
class FirestoreStatsSource implements StatsSource {
  FirestoreStatsSource({
    required this.visits,
    required this.planned,
    FirebaseFirestore? db,
  }) : _db = db ?? FirebaseFirestore.instance;

  final VisitsReportRepository visits;
  final PlannedRoutesRepository planned;
  final FirebaseFirestore _db;

  static const _max = 4000;

  @override
  Future<StatsInput> load(DateTime from, DateTime to) async {
    final f = from.toUtc().toIso8601String();
    final t = to.toUtc().toIso8601String();
    Future<QuerySnapshot<Map<String, dynamic>>> q(String col, String field) =>
        _db
            .collection(col)
            .where(field, isGreaterThanOrEqualTo: f)
            .where(field, isLessThan: t)
            .limit(_max)
            .get();
    final results = await Future.wait([
      q(Collections.shifts, 'startedAt'),
      q(Collections.orders, 'savedAt'),
      visits.range(from, to),
      planned.range(from, to.subtract(const Duration(milliseconds: 1))),
    ]);
    final shiftsSnap = results[0] as QuerySnapshot<Map<String, dynamic>>;
    final ordersSnap = results[1] as QuerySnapshot<Map<String, dynamic>>;
    return StatsInput(
      shifts: [
        for (final d in shiftsSnap.docs)
          ?_try(() => Shift.fromMap(d.id, d.data())),
      ],
      orders: [
        for (final d in ordersSnap.docs)
          ?_try(() => AdminOrder.fromMap(d.id, d.data())),
      ],
      visits: results[2] as List<AdminVisit>,
      planned: results[3] as List<PlannedRoute>,
    );
  }

  static T? _try<T>(T Function() f) {
    try {
      return f();
    } catch (_) {
      return null;
    }
  }
}
