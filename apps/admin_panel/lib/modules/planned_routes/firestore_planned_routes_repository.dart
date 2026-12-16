import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'planned_routes_repository.dart';

class FirestorePlannedRoutesRepository implements PlannedRoutesRepository {
  FirestorePlannedRoutesRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection(Collections.plannedRoutes);

  static PlannedRoute? _parse(Map<String, dynamic>? m) {
    if (m == null) return null;
    try {
      return PlannedRoute.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  @override
  Stream<PlannedRoute?> watch(String sellerId, DateTime day) => _col
      .doc(PlannedRoute.idFor(sellerId, day))
      .snapshots()
      .map((s) => _parse(s.data()));

  // Un solo campo (`date`, texto AAAA-MM-DD): no necesita índice.
  @override
  Future<List<PlannedRoute>> range(DateTime from, DateTime to) async {
    final snap = await _col
        .where('date', isGreaterThanOrEqualTo: PlannedRoute.dayKey(from))
        .where('date', isLessThanOrEqualTo: PlannedRoute.dayKey(to))
        .limit(2000)
        .get();
    return [for (final d in snap.docs) ?_parse(d.data())];
  }

  @override
  Future<void> save(PlannedRoute route, {required String adminId}) =>
      _col.doc(route.id).set(route.toMap(adminId: adminId, at: DateTime.now()));

  @override
  Future<void> delete(String sellerId, DateTime day) =>
      _col.doc(PlannedRoute.idFor(sellerId, day)).delete();
}
