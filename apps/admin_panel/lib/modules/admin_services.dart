import 'auth/admin_auth.dart';
import 'auth/firebase_admin_auth.dart';
import 'common/file_dialogs.dart';
import 'common/map_tiles.dart';
import 'events/events.dart';
import 'events/firestore_events_source.dart';
import 'forms_builder/firestore_forms_admin_repository.dart';
import 'forms_builder/forms_admin_repository.dart';
import 'live_map/firestore_live_repository.dart';
import 'live_map/live_repository.dart';
import 'orders_admin/firestore_orders_admin_repository.dart';
import 'orders_admin/orders_admin_repository.dart';
import 'places_admin/firestore_places_admin_repository.dart';
import 'places_admin/places_admin_repository.dart';
import 'planned_routes/firestore_planned_routes_repository.dart';
import 'planned_routes/planned_routes_repository.dart';
import 'products_admin/firestore_products_admin_repository.dart';
import 'products_admin/products_admin_repository.dart';
import 'routes_map/firestore_routes_repository.dart';
import 'routes_map/routes_repository.dart';
import 'stats/firestore_stats_source.dart';
import 'stats/stats.dart';
import 'tasks_admin/firestore_tasks_admin_repository.dart';
import 'tasks_admin/tasks_admin_repository.dart';
import 'users/firestore_users_repository.dart';
import 'users/users_repository.dart';
import 'visits_report/firestore_visits_report_repository.dart';
import 'visits_report/visits_report_repository.dart';

/// Servicios del panel. En las pruebas se reemplazan por falsos; para pasar
/// al servidor de la empresa basta con otras clases que cumplan los
/// mismos contratos (cada módulo cambia por separado).
class AdminServices {
  const AdminServices({
    required this.auth,
    required this.places,
    required this.tasks,
    required this.users,
    required this.orders,
    required this.visits,
    required this.routes,
    required this.plannedRoutes,
    required this.stats,
    required this.live,
    required this.events,
    required this.products,
    required this.forms,
    required this.formAnswers,
    this.files = const BrowserFileDialogs(),
    this.mapTiles,
  });

  factory AdminServices.firebase() {
    final visits = FirestoreVisitsReportRepository();
    final planned = FirestorePlannedRoutesRepository();
    return AdminServices(
      auth: FirebaseAdminAuth(),
      places: FirestorePlacesAdminRepository(),
      tasks: FirestoreTasksAdminRepository(),
      users: FirestoreUsersRepository(),
      orders: FirestoreOrdersAdminRepository(),
      visits: visits,
      routes: FirestoreRoutesRepository(),
      plannedRoutes: planned,
      stats: FirestoreStatsSource(visits: visits, planned: planned),
      live: FirestoreLiveRepository(),
      events: FirestoreEventsSource(),
      products: FirestoreProductsAdminRepository(),
      forms: FirestoreFormsAdminRepository(),
      formAnswers: FirestoreFormAnswersRepository(),
      // Proveedor del mapa: cambiar SOLO esta línea para usar otro.
      mapTiles: MapTiles.openStreetMap,
    );
  }

  final AdminAuth auth;
  final PlacesAdminRepository places;
  final TasksAdminRepository tasks;

  /// Paso 10: crear, editar y desactivar usuarios.
  final UsersRepository users;

  /// Paso 9: pedidos recibidos.
  final OrdersAdminRepository orders;

  /// Paso 10: visitas con fotos y marcas.
  final VisitsReportRepository visits;

  /// Paso 10: puntos GPS para el mapa de rutas.
  final RoutesRepository routes;

  /// Paso 10: rutas planificadas por el administrador.
  final PlannedRoutesRepository plannedRoutes;

  /// Paso 10: datos de las estadísticas.
  final StatsSource stats;

  /// Paso 10b: última posición de cada vendedor ("Ahora").
  final LiveRepository live;

  /// Panel de eventos: movimientos de todos los vendedores.
  final EventsSource events;

  /// Lista de productos de la empresa.
  final ProductsAdminRepository products;

  /// Formularios armados aquí y lo que respondieron los vendedores.
  final FormsAdminRepository forms;
  final FormAnswersRepository formAnswers;

  /// Subir y descargar archivos de Excel.
  final FileDialogs files;

  /// Imágenes del mapa (null = sin fondo, para las pruebas).
  final MapTiles? mapTiles;
}
