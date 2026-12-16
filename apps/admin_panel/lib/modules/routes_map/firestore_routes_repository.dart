import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import '../orders_admin/orders_admin_repository.dart' show dayRangeIso;
import 'routes_repository.dart';

class FirestoreRoutesRepository implements RoutesRepository {
  FirestoreRoutesRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Un paquete cada 5 min durante 12 h = 144. Con 300 sobra.
  static const maxBatches = 300;

  /// Vendedor + rango de hora: usa el índice compuesto
  /// `trackBatches (sellerId, from)` de `firebase/firestore.indexes.json`
  /// (se publica con `firebase deploy --only firestore`).
  @override
  Future<List<TrackPoint>> dayPoints(String sellerId, DateTime day) async {
    final (from, to) = dayRangeIso(day);
    final snap = await _db
        .collection(Collections.trackBatches)
        .where('sellerId', isEqualTo: sellerId)
        .where('from', isGreaterThanOrEqualTo: from)
        .where('from', isLessThan: to)
        .orderBy('from')
        .limit(maxBatches)
        .get();
    final out = <TrackPoint>[];
    for (final d in snap.docs) {
      for (final p in (d.data()['points'] as List? ?? const [])) {
        try {
          out.add(TrackPoint.fromMap((p as Map).cast<String, Object?>()));
        } catch (_) {
          // punto mal formado: se omite
        }
      }
    }
    return out;
  }
}
