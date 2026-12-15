import 'package:inout_core/inout_core.dart';

/// Contrato de las actividades en el panel (colección `tasks`).
abstract interface class TasksAdminRepository {
  /// Todas las actividades, de la más nueva a la más vieja.
  Stream<List<AdminTask>> watchTasks();

  /// Crea una actividad. [placeId] null = en cualquier local;
  /// [assignedTo] = uid del vendedor o [VisitTask.everyone].
  Future<void> create({
    required String title,
    required String assignedTo,
    required String adminId,
    String? placeId,
    bool everyVisit = false,
    bool required = true,
  });

  Future<void> delete(String taskId);
}

/// Actividad con los datos que solo ve el panel.
class AdminTask {
  const AdminTask({required this.task, this.createdAt, this.doneAt});

  factory AdminTask.fromMap(String id, Map<String, Object?> m) => AdminTask(
    task: VisitTask.fromMap(id, m),
    createdAt: DateTime.tryParse(m['createdAt'] as String? ?? ''),
    doneAt: DateTime.tryParse(m['doneAt'] as String? ?? ''),
  );

  final VisitTask task;
  final DateTime? createdAt;
  final DateTime? doneAt;
}
