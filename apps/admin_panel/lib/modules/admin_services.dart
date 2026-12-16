import 'auth/admin_auth.dart';
import 'auth/firebase_admin_auth.dart';
import 'orders_admin/firestore_orders_admin_repository.dart';
import 'orders_admin/orders_admin_repository.dart';
import 'places_admin/firestore_places_admin_repository.dart';
import 'places_admin/places_admin_repository.dart';
import 'tasks_admin/firestore_tasks_admin_repository.dart';
import 'tasks_admin/tasks_admin_repository.dart';
import 'users/users_repository.dart';

/// Servicios del panel. En las pruebas se reemplazan por falsos; para pasar
/// al servidor de la empresa basta con otras clases que cumplan los
/// mismos contratos.
class AdminServices {
  const AdminServices({
    required this.auth,
    required this.places,
    required this.tasks,
    required this.users,
    required this.orders,
  });

  factory AdminServices.firebase() => AdminServices(
    auth: FirebaseAdminAuth(),
    places: FirestorePlacesAdminRepository(),
    tasks: FirestoreTasksAdminRepository(),
    users: FirestoreUsersRepository(),
    orders: FirestoreOrdersAdminRepository(),
  );

  final AdminAuth auth;
  final PlacesAdminRepository places;
  final TasksAdminRepository tasks;
  final UsersRepository users;

  /// Paso 9: pedidos recibidos.
  final OrdersAdminRepository orders;
}
