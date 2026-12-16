import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'orders_admin_repository.dart';

class FirestoreOrdersAdminRepository implements OrdersAdminRepository {
  FirestoreOrdersAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Un solo campo en el filtro y el orden (`savedAt`): no necesita índice
  /// compuesto. Tope de 500 pedidos por día para cuidar las lecturas del
  /// plan gratis.
  @override
  Stream<List<AdminOrder>> watchDay(DateTime day) {
    final (from, to) = dayRangeIso(day);
    return _db
        .collection(Collections.orders)
        .where('savedAt', isGreaterThanOrEqualTo: from)
        .where('savedAt', isLessThan: to)
        .orderBy('savedAt', descending: true)
        .limit(500)
        .snapshots()
        .map((snap) {
          final out = <AdminOrder>[];
          for (final d in snap.docs) {
            final m = d.data();
            try {
              out.add(
                AdminOrder.fromMap(
                  d.id,
                  m,
                  receivedAt: (m['receivedAt'] as Timestamp?)?.toDate(),
                ),
              );
            } catch (_) {
              // documento incompleto (creado a mano): se omite
            }
          }
          return out;
        });
  }
}
