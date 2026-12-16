import 'package:inout_core/inout_core.dart';

import 'modules/orders/orders_module.dart';
import 'modules/photos/image_picker_capture.dart';
import 'modules/photos/photos_module.dart';
import 'modules/places/firestore_places_repository.dart';
import 'modules/places/geolocator_location_probe.dart';
import 'modules/places/places_module.dart';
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
    required this.tasks,
    required this.products,
  });

  /// Versión real para el vendedor [user].
  factory FieldServices.real(AppUser user) {
    final queue = LazyDocQueue();
    final tasks = FirestoreTasksRepository(sellerId: user.id, queue: queue);
    final visitStore = SqliteVisitLocalStore();
    return FieldServices(
      places: FirestorePlacesRepository(sellerId: user.id, queue: queue),
      location: GeolocatorLocationProbe(),
      visits: QueueVisitsService(
        sellerId: user.id,
        store: visitStore,
        queue: queue,
        taskRepo: tasks,
      ),
      camera: ImagePickerCapture(),
      tasks: tasks,
      // Paso 9: catálogo de productos. Para usar otra fuente (por ejemplo
      // el servidor de la empresa), cambiar SOLO esta línea por otra clase
      // que cumpla ProductCatalog.
      products: RememberedProductsCatalog(
        load: () => visitStore.value(_productsKey),
        save: (json) => visitStore.setValue(_productsKey, json),
      ),
    );
  }

  static const _productsKey = 'orderItems';

  final PlacesRepository places;
  final LocationProbe location;
  final VisitsService visits;
  final PhotoCapture camera;
  final TasksRepository tasks;
  final ProductCatalog products;
}

typedef FieldServicesFactory = FieldServices Function(AppUser user);
