/// Contrato de actividades.
abstract interface class TasksRepository {
  /// Descarga las actividades del vendedor para trabajar sin internet.
  Future<void> downloadForToday();

  Future<void> markDone(String taskId);
}
