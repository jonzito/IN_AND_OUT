import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:inout_core/inout_core.dart';

import 'tasks_admin_repository.dart';

class FirestoreTasksAdminRepository implements TasksAdminRepository {
  FirestoreTasksAdminRepository({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  @override
  Stream<List<AdminTask>> watchTasks() =>
      _db.collection(Collections.tasks).limit(2000).snapshots().map((snap) {
        final list = [
          for (final d in snap.docs) AdminTask.fromMap(d.id, d.data()),
        ];
        // Las creadas a mano en la consola pueden no tener createdAt.
        final old = DateTime.utc(2000);
        list.sort((a, b) => (b.createdAt ?? old).compareTo(a.createdAt ?? old));
        return list;
      });

  @override
  Future<void> create({
    required String title,
    required String assignedTo,
    required String adminId,
    String? placeId,
    bool everyVisit = false,
    bool required = true,
  }) => _db
      .collection(Collections.tasks)
      .add(
        VisitTask.newDoc(
          title: title,
          assignedTo: assignedTo,
          createdBy: adminId,
          at: DateTime.now(),
          placeId: placeId,
          everyVisit: everyVisit,
          required: required,
        ),
      );

  @override
  Future<void> delete(String taskId) =>
      _db.collection(Collections.tasks).doc(taskId).delete();
}
