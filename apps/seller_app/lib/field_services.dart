import 'package:inout_core/inout_core.dart';

import 'modules/directions/directions_module.dart';
import 'modules/directions/google_maps_directions.dart';
import 'modules/forms/firestore_forms_repository.dart';
import 'modules/forms/forms_module.dart';
import 'modules/orders/firestore_products.dart';
import 'modules/orders/orders_module.dart';
import 'modules/photos/device_gallery.dart';
import 'modules/photos/image_picker_capture.dart';
import 'modules/photos/photos_module.dart';
import 'modules/places/firestore_places_repository.dart';
import 'modules/places/geolocator_location_probe.dart';
import 'modules/places/places_module.dart';
import 'modules/planned_route/firestore_planned_route_source.dart';
import 'modules/planned_route/planned_route_module.dart';
import 'modules/route_map/sqlite_route_store.dart';
import 'modules/sync/file_outbox_inbox.dart';
import 'modules/tasks/firestore_tasks_repository.dart';
import 'modules/tasks/tasks_module.dart';
import 'modules/visits/queue_visits_service.dart';
import 'modules/visits/visit_local_store.dart';
import 'modules/visits/visits_module.dart';

/// Servicios del trabajo en campo (Pasos 7 y 8): locales, ubicación,
/// visitas, cámara y actividades. En pruebas se reemplazan por falsos.
class FieldServices {
  const FieldServices({
    required this.places,
    required this.location,
    required this.visits,
    required this.camera,
    required this.gallery,
    required this.tasks,
    required this.products,
    required this.forms,
    this.plannedRoute,
    this.directions = const GoogleMapsDirections(),
  });

  /// Versión real para el vendedor [user].
  factory FieldServices.real(AppUser user) {
    final queue = LazyDocQueue();
    final tasks = FirestoreTasksRepository(sellerId: user.id, queue: queue);
    final visitStore = SqliteVisitLocalStore();
    final forms = FirestoreFormsRepository(
      sellerId: user.id,
      loadValue: visitStore.value,
      saveValue: visitStore.setValue,
    );
    Future<SqliteRouteStore>? routeStore;
    return FieldServices(
      places: FirestorePlacesRepository(sellerId: user.id, queue: queue),
      location: GeolocatorLocationProbe(),
      visits: QueueVisitsService(
        sellerId: user.id,
        store: visitStore,
        queue: queue,
        taskRepo: tasks,
        formsRepo: forms,
        // Para ubicar las fotos de galería que no traen ubicación.
        route: (shiftId) async =>
            (await (routeStore ??= SqliteRouteStore.open())).points(shiftId),
      ),
      camera: ImagePickerCapture(),
      gallery: DeviceGallery(),
      tasks: tasks,
      // Paso 9: catálogo de productos. Para usar otra fuente (por ejemplo
      // el servidor de la empresa), cambiar SOLO esta línea por otra clase
      // que cumpla ProductCatalog.
      products: CompanyProductsCatalog(
        fetch: fetchCompanyProducts,
        load: () => visitStore.value(_catalogKey),
        save: (json) => visitStore.setValue(_catalogKey, json),
        remembered: RememberedProductsCatalog(
          load: () => visitStore.value(_productsKey),
          save: (json) => visitStore.setValue(_productsKey, json),
        ),
      ),
      forms: forms,
      // Paso 10: ruta del día que arma el administrador en el panel.
      plannedRoute: FirestorePlannedRouteSource(
        sellerId: user.id,
        loadValue: visitStore.value,
        saveValue: visitStore.setValue,
      ),
    );
  }

  static const _productsKey = 'orderItems';
  static const _catalogKey = 'companyProducts';

  final PlacesRepository places;
  final LocationProbe location;
  final VisitsService visits;
  final PhotoCapture camera;
  final PhotoGallery gallery;
  final TasksRepository tasks;
  final ProductCatalog products;

  /// Formularios armados en el panel.
  final FormsRepository forms;

  /// Paso 10: ruta planificada (null = no se muestra).
  final PlannedRouteSource? plannedRoute;

  /// "Cómo llegar" a cada local de la ruta.
  final DirectionsLauncher directions;
}

typedef FieldServicesFactory = FieldServices Function(AppUser user);
